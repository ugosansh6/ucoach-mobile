#!/usr/bin/env node
'use strict';
// Uses actual compiler outputs from composer_shared_wod_v2_rollback.sql when supplied.
// Generates rollback SQL to replay Player actuals through the real completion/history RPC.
const fs=require('node:fs');
const assert=require('node:assert/strict');
function load(file,names) { return new Function(fs.readFileSync(file,'utf8').replaceAll('export function ','function ')+`\nreturn {${names}};`)(); }
const {buildWodProtocolCompletion,confirmedWodPartialSides,wodExerciseAtOccurrence}=load('src/services/wodProtocolOutcome.js','buildWodProtocolCompletion,confirmedWodPartialSides,wodExerciseAtOccurrence');
const {deriveWodExerciseStatuses}=new Function('confirmedWodPartialSides',fs.readFileSync('src/services/wodRuntimeStatus.js','utf8').replace(/^import[^\n]*\n/m,'').replaceAll('export function ','function ')+';return {deriveWodExerciseStatuses};')(confirmedWodPartialSides);
const present=load('src/utils/composerPresentation.js','formatComposerDose,composerWodProtocol,composerWodTimeSummary,composerMechanicIdentity,composerPreviewIssue,composerMechanicAdjustmentReason,composerWodRegionAdvisory,composerWodDurationAdvisory');
assert.notEqual(present.composerMechanicIdentity({key:'COUPLET'}),present.composerMechanicIdentity({key:'COUPLET',variant_key:'DESCENDING_COUPLET'}));
assert.match(present.composerPreviewIssue({block_type:'WOD',reason:'EXERCISE_COUNT'}),/nombre de mouvements.*mécanique/);
assert.match(present.composerPreviewIssue({block_type:'WOD',reason:'PREMIUM_REQUIRED'}),/mécanique.*Premium/);
assert.doesNotMatch(present.composerPreviewIssue({block_type:'WOD'}),/Musculation|Renforcement/);
assert.match(present.composerWodTimeSummary({minutes:40,time:{budget_minutes:40,prescribed_seconds:900,duration_semantic:'time_cap'},parameters:{cap_seconds:2400}}),/limite 40 min.*15 min.*avant/);
assert.match(present.formatComposerDose({prescription_json:{reps_min:3,mechanic_overlay:{base_reps:3,increment_reps:2}}},'WOD',{mechanic:'COUPLET',variant_key:'DESCENDING_COUPLET',parameters:{rungs:4}}),/9 → 3 reps · −2/);
assert.match(present.composerMechanicAdjustmentReason({reason_code:'EXERCISE_COUNT',contract:{min_exercises:4,max_exercises:7}}),/4 et 7 mouvements/);
assert.match(present.composerMechanicAdjustmentReason({reason_code:'C4_PROTOCOL_REJECTED',details:['ATHLETE_WORKLOAD_ENVELOPE_EXCEEDED']}),/charge de travail/);
assert.match(present.composerWodRegionAdvisory({time:{advisories:['EXPLICIT_TARGET_REGION_COHERENCE_60']}}),/conserver/);
assert.equal(present.composerWodRegionAdvisory({time:{advisories:[]}}),null);
assert.match(present.composerWodDurationAdvisory({time:{advisories:['LADDER_ATHLETE_VOLUME_TOO_SHORT_FOR_BUDGET']}}),/avant la durée/);
assert.match(present.composerWodDurationAdvisory({time:{advisories:['PROGRESSIVE_EXPECTED_FAILURE_TOO_EARLY_FOR_BUDGET']}}),/sans augmenter le volume/);
assert.equal(present.composerWodDurationAdvisory({time:{advisories:['PYRAMID_NO_COMPLETE_CYCLE']}}),null);

// HIIT is prescribed by the work interval, not the retained C2 rep reference.
const hiitDose = { reps: 10, duration_seconds: 40, prescription_json: {
  mechanic: 'HIIT', execution_target_reps: 10, execution_target_duration_seconds: 40,
  mechanic_overlay: { type: 'hiit_station', work_seconds: 40 }
} };
const hiitBlock = { mechanic: 'HIIT', parameters: { rounds: 4, work_seconds: 40, rest_seconds: 15 } };
assert.equal(present.formatComposerDose(hiitDose, 'WOD', hiitBlock), '40 s effort');
assert.equal(present.formatComposerDose({ ...hiitDose, prescription_json: { ...hiitDose.prescription_json, execution_side_mode: 'alternating' } }, 'WOD', hiitBlock), '40 s effort · alterner les côtés');
assert.equal(present.formatComposerDose({ ...hiitDose, prescription_json: { ...hiitDose.prescription_json, execution_side_mode: 'successive' } }, 'WOD', hiitBlock), '40 s effort · un côté puis l’autre');

console.log('PASS: variant identities, progression dose, WOD errors and honest duration semantics');

// A → B → A on one station. The first and last exercise IDs coincide but
// represent distinct assignments, and only performed slots feed each result.
for (const mechanic of ['SETS_REPS', 'DECK']) {
  const scopes = [
    { archive_id: 'old-a', exercise_id: 'EX-A', first_slot: 0, until_slot: 2,
      prescription: { execution_target_reps: 8, reps_semantics: 'per_side' } },
    { archive_id: 'old-b', exercise_id: 'EX-B', first_slot: 2, until_slot: 4,
      prescription: { execution_target_reps: 5 } },
  ];
  const exercises = [
    { sessionExerciseId: 'a', blockKey: 'wod', id: 'EX-A',
      prescriptionJson: { execution_target_reps: 12, wod_occurrence_assignments: scopes } },
    { sessionExerciseId: 'b', blockKey: 'wod', id: 'EX-C', prescriptionJson: { execution_target_reps: 4 } },
  ];
  const parameters = { sets: 3, deck_order: [8, 4, 5, 4, 12, 4].map((reps,i) => ({ reps, suit_index: i%2+1 })) };
  const runtime = { mechanic, started: true, finished: true, finishReason: 'manual_stop', parameters };
  const before = { ...runtime, manualStep: 5, currentItemIndex: 4 };
  const initial = buildWodProtocolCompletion({ workout: { wodRuntime: before }, exercises });
  assert.equal(initial.exercises[0].repsCompleted, undefined);
  assert.equal(deriveWodExerciseStatuses({ exercises }, before).get('a'), 'not_completed');
  const after = { ...runtime, manualStep: 6, currentItemIndex: 5 };
  const result = buildWodProtocolCompletion({ workout: { wodRuntime: after }, exercises });
  const byInstance = new Map(result.outcome.exercise_actuals.map(actual => [actual.session_exercise_id, actual]));
  assert.deepEqual(result.outcome.manual_occurrence_scopes, [{ session_exercise_id: 'a', archive_ids: ['old-a','old-b'] }]);
  assert.equal(byInstance.get('old-a').session_total_reps, mechanic === 'SETS_REPS' ? 16 : 8);
  assert.equal(byInstance.get('old-a').capability_reps, 8);
  assert.equal(byInstance.get('old-b').exercise_id, 'EX-B');
  assert.equal(byInstance.get('old-b').session_total_reps, 5);
  assert.equal(byInstance.get('a').session_total_reps, 12);
  assert.equal(result.exercises[0].repsCompleted, 12);
}
console.log('PASS: DECK/SETS_REPS preserve three assignments, units and state across a late Undo');
const circuitExercises = [{ sessionExerciseId: 'a', id: 'EX-B', blockKey: 'wod',
  prescriptionJson: { execution_target_reps: 5, wod_occurrence_assignments: [{
    archive_id: 'circuit-old-a', exercise_id: 'EX-A', first_slot: 0, until_slot: 1,
    prescription: { execution_target_reps: 8, reps_semantics: 'per_side' },
  }] },
}];
const circuitRuntime = { started: true, mechanic: 'CIRCUIT', parameters: { rounds: 3 },
  finishReason: 'manual_stop', finished: true, completedRounds: 1, restRemaining: 10 };
const beforeRound = buildWodProtocolCompletion({ workout: { wodRuntime: circuitRuntime }, exercises: circuitExercises });
assert.equal(beforeRound.exercises[0].repsCompleted, undefined);
assert.equal(deriveWodExerciseStatuses({ exercises: circuitExercises }, circuitRuntime).get('a'), 'not_completed');
assert.deepEqual(beforeRound.outcome.exercise_actuals.map(x => [x.exercise_id, x.session_total_reps]), [['EX-A', 16]]);
const afterRound = buildWodProtocolCompletion({
  workout: { wodRuntime: { ...circuitRuntime, completedRounds: 2 } }, exercises: circuitExercises,
});
assert.deepEqual(afterRound.outcome.exercise_actuals.map(x => [x.exercise_id, x.session_total_reps]), [['EX-A', 16], ['EX-B', 5]]);
console.log('PASS: circuit recovery keeps the completed round with its original movement');
const deferred = [{ sessionExerciseId: 'a', id: 'EX-B', name: 'Nouveau', blockKey: 'wod',
  prescriptionJson: { execution_target_reps: 5, wod_occurrence_assignments: [{
    archive_id: 'prior-a', exercise_id: 'EX-A', exercise_name: 'Initial', first_slot: 0, until_slot: 1,
    prescription: { execution_target_reps: 8, reps_semantics: 'per_side', execution_side_mode: 'successive' },
  }] },
}];
assert.deepEqual([wodExerciseAtOccurrence(deferred[0],0).name,wodExerciseAtOccurrence(deferred[0],0).sessionExerciseId],['Initial','a']);
assert.equal(wodExerciseAtOccurrence(deferred[0],1).name,'Nouveau');
const partialAmrap = { started:true, finished:true, mechanic:'AMRAP', finishReason:'manual_stop',completedRounds:0,
  sideConfirmations:{ context:'AMRAP:0',entries:{ a:{ left:true } } } };
const amrap = buildWodProtocolCompletion({ workout:{wodRuntime:partialAmrap},exercises:deferred });
assert.equal(deriveWodExerciseStatuses({exercises:deferred},partialAmrap).get('a'),'not_completed');
assert.deepEqual(amrap.outcome.exercise_actuals.map(a=>[a.session_exercise_id,a.session_total_reps,a.wod_partial_side_only]),
  [['prior-a',8,true]]);
const stage = {started:true,finished:true,mechanic:'LADDER',finishReason:'manual_stop',manualStep:3,parameters:{rungs:4}};
const ladder = buildWodProtocolCompletion({workout:{wodRuntime:stage},exercises:deferred});
assert.deepEqual(ladder.outcome.exercise_actuals.map(a=>[a.exercise_id,a.session_total_reps]),[['EX-A',16],['EX-B',5]]);
console.log('PASS: deferred round and stage keep their effective exercise and scoped partial side');

 
// #48: partial side on the current group belongs to the assignment actually
// performed. A confirmed old unit and a partial new unit must not be fused.
for (const mechanic of ['AMRAP','CIRCUIT','FOR_TIME','LADDER','COUPLET','PYRAMID']) {
  const round=['AMRAP','CIRCUIT','FOR_TIME'].includes(mechanic);
  for (const unit of round?['reps','duration','distance']:['reps']) {
    const field={reps:'execution_target_reps',duration:'execution_target_duration_seconds',distance:'execution_target_distance_meters'}[unit];
    const total={reps:'session_total_reps',duration:'session_total_duration_seconds',distance:'session_total_distance_meters'}[unit];
    const cap={reps:'capability_reps',duration:'capability_duration_seconds',distance:'capability_distance_meters'}[unit];
    const dose=v=>({[field]:v,[unit+'_semantics']:'per_side',execution_side_mode:'successive'});
    const exercises=[{sessionExerciseId:'a',id:'EX-B',blockKey:'wod',
      prescriptionJson:{...dose(5),wod_occurrence_assignments:[{
        archive_id:'old-a',exercise_id:'EX-A',first_slot:0,until_slot:2,prescription:dose(8),
      }]}}];
    for (const cursor of [0,1,2]) {
      const runtime={started:true,finished:true,finishReason:'manual_stop',mechanic,elapsedSeconds:35,
        parameters:{rounds:4,rungs:4,multipliers:[1,2,1],cycles:2},
        ...(round?{completedRounds:cursor}:{manualStep:cursor+1})};
      runtime.sideConfirmations={context:mechanic+':'+(round?cursor:cursor+1),entries:{a:{left:true}}};
      const {outcome}=buildWodProtocolCompletion({workout:{wodRuntime:runtime},exercises});
      const rows=outcome.exercise_actuals??[];
      const old=rows.find(x=>x.session_exercise_id==='old-a'),current=rows.find(x=>x.session_exercise_id==='a');
      assert.equal(old?.[total],(mechanic==='PYRAMID'?[8,32,48]:[8,24,32])[cursor]);
      assert.equal(current?.[total],cursor===2?5:undefined);
      assert.equal(old?.exercise_id,'EX-A');
      assert.equal(current?.exercise_id,cursor===2?'EX-B':undefined);
      assert.equal(old?.[cap],cursor===0?undefined:mechanic==='PYRAMID'&&cursor===2?16:8);
      assert.equal(current?.[cap],undefined);
      assert.equal((cursor<2?old:current)?.wod_partial_sides?.sides?.[0],'left');
    }
  }
}
console.log('PASS: 36 group partial-side cases preserve the active assignment and no partial-only capacity proof');

const progressive = { started:true,finished:true,mechanic:'PROGRESSIVE_INTERVAL',finishReason:'observed_failure',
  currentStage:1,elapsedSeconds:20,parameters:{interval_seconds:60,time_limit_seconds:120} };
const earlyFailure = buildWodProtocolCompletion({workout:{wodRuntime:progressive},exercises:deferred,
  protocolFeedback:{partialRepsByExercise:{'EX-A':3}}});
assert.deepEqual(earlyFailure.outcome.partial_reps_by_exercise,{'EX-A':3});
assert.deepEqual(earlyFailure.outcome.exercise_actuals.map(a=>[a.session_exercise_id,a.session_total_reps,a.capability_reps]),
  [['prior-a',3,undefined]]);
assert.equal(earlyFailure.exercises[0].repsCompleted,undefined);
const laterFailure = buildWodProtocolCompletion({workout:{wodRuntime:{...progressive,currentStage:2,elapsedSeconds:61}},
  exercises:deferred,protocolFeedback:{partialRepsByExercise:{'EX-B':4}}});
assert.equal(laterFailure.exercises[0].repsCompleted,4);
assert.equal(laterFailure.exercises[0].userExecutionStatus,'adapted');
const onlyClock=buildWodProtocolCompletion({workout:{wodRuntime:{...progressive,finishReason:'time_cap',elapsedSeconds:120}},exercises:deferred});
assert.equal(onlyClock.outcome.exercise_actuals,undefined);
console.log('PASS: timed group preserves explicit failed-stage reps and never derives reps from elapsed time');
if (!process.argv[2]) process.exit(0);
const data=JSON.parse(fs.readFileSync(process.argv[2],'utf8'));
const player=fs.readFileSync('src/components/workout/WodProtocolPlayerV3.js','utf8');
const duration=new Function('numberOr',player.slice(player.indexOf('function totalSecondsForMechanic('),player.indexOf('\nfunction protocolSummary('))+'\nreturn totalSecondsForMechanic;')((n,f=0)=>Number.isFinite(Number(n))?Number(n):f);
const cases=[];
for(const [identity,b] of Object.entries(data.examples)) for(const full of [false,true]) {
 const mechanic=b.mechanic,params=b.mechanic_json.parameters;
 const ex=b.exercises.map(x=>({id:x.exercise_id,name:x.name,sessionExerciseId:x.session_exercise_id,blockKey:'wod',prescriptionJson:x.prescription_json}));
 const maxSeconds=duration({mechanic,params,durationMinutes:b.duration_minutes,exerciseCount:ex.length});
 const finish={AMRAP:'timer_complete',EMOM:'timer_complete',HIIT:'timer_complete',FOR_TIME:'rounds_complete',CIRCUIT:'rounds_complete',LADDER:'steps_complete',COUPLET:'steps_complete',PYRAMID:'steps_complete',CHIPPER:'sequence_complete',REP_TARGET:'sequence_complete',EVERY_X_MINUTES:'timer_complete',ODD_EVEN:'timer_complete',PROGRESSIVE_INTERVAL:'time_cap',SETS_REPS:'sets_complete',DECK:'deck_complete'}[mechanic];
 const steps=mechanic==='PYRAMID' ? params.cycles*params.multipliers.length : params.rungs ?? params.sets ?? 1;
 const runtime={started:true,finished:true,mechanic,variant:b.mechanic_json.variant_key,parameters:params,
  finishReason:full?finish:'manual_stop',elapsedSeconds:full?(maxSeconds??480):90,
  completedRounds:full?(params.rounds??params.cycles??3):1,manualStep:full?steps:1,
  currentItemIndex:full?(mechanic==='DECK'?params.deck_order.length-1:ex.length-1):0,
  currentStage:full?Math.floor((maxSeconds??480)/(params.interval_seconds??60)):2,controlledWindow:true};
 const result=buildWodProtocolCompletion({workout:{durationMinutes:b.duration_minutes,wodRuntime:runtime},exercises:ex});
 const states=deriveWodExerciseStatuses({mechanic,exercises:ex},runtime);
 assert.equal(result.outcome.protocol_completed,full,identity);
 assert.equal(result.outcome.variant_key,b.mechanic_json.variant_key??null,identity);
 assert.equal(result.exercises.length,ex.length);
 const previewBlock={mechanic,variant_key:b.mechanic_json.variant_key,parameters:params};
 assert.doesNotMatch(present.composerWodProtocol(previewBlock),/undefined|NaN/);
 for(const e of b.exercises) assert.doesNotMatch(present.formatComposerDose({reps:e.prescription_json.execution_target_reps,prescription_json:e.prescription_json},'WOD',previewBlock),/undefined|NaN/);
 const actuals=result.exercises.map(e=>({session_exercise_id:e.sessionExerciseId,exercise_id:e.id,
   user_execution_status:states.get(e.sessionExerciseId)??states.get(e.id)??(full?'completed':'adapted'),
   execution_reason_code:full?null:'TIME',reps_completed:e.repsCompleted??null,duration_seconds:e.durationSeconds??null,distance_meters:e.distanceMeters??null,
   performance_actual_json:e.performanceActualJson??null}));
 cases.push({identity,full,block:b,actuals,outcome:result.outcome});
}
const json=JSON.stringify(cases).replaceAll("'","''");
const sql=`-- Generated by qa-composer-wod-runtime.cjs from real DEV compiler outputs. Synthetic replay, not device UI.
BEGIN;
SET LOCAL statement_timeout='120s';
INSERT INTO auth.users(id,instance_id,aud,role,email,created_at,updated_at) VALUES
('00000000-0000-0000-0000-000000938003','00000000-0000-0000-0000-000000000000','authenticated','authenticated','qa-runtime-history-v2@example.invalid',now(),now());
INSERT INTO profiles(id,weight) VALUES('00000000-0000-0000-0000-000000938003',80) ON CONFLICT DO NOTHING;
SET LOCAL request.jwt.claim.sub='00000000-0000-0000-0000-000000938003';
DO $qa$
DECLARE c jsonb; e jsonb; sid uuid; r jsonb; actual jsonb; n int:=0; pos int; result jsonb:='[]';
BEGIN
 FOR c IN SELECT value FROM jsonb_array_elements('${json}'::jsonb) LOOP
  BEGIN
   sid:=gen_random_uuid();
   INSERT INTO workout_sessions(id,user_id,status,duration_minutes,readiness,focus,target_region,generated_at,generation_local_date,planned_environment_code,progression_intent,mechanic_json,generated_workout)
   VALUES(sid,auth.uid(),'generated',60,'6','General Fitness','Full Body',now(),current_date,'HOME','MAINTAIN',c#>'{block,mechanic_json}',jsonb_build_object('blocks',jsonb_build_array(c->'block')));
   pos:=0;
   FOR e IN SELECT value FROM jsonb_array_elements(c#>'{block,exercises}') LOOP
    pos:=pos+1;
    INSERT INTO workout_session_exercises(id,session_id,exercise_id,exercise_name,block_key,position,status,prescription_json,expected_outcome_json,user_execution_status)
    VALUES((e->>'session_exercise_id')::uuid,sid,e->>'exercise_id',e->>'name','wod',pos,'pending',e->'prescription_json',e->'prescription_json','pending');
   END LOOP;
   PERFORM public.e_mark_session_started(sid,current_date);
   PERFORM public.mark_wod_revealed(sid);
   PERFORM public.mark_wod_started(sid);
   r:=public.complete_workout_session_v2(sid,6,7,'Synthetic QA replay',c->'actuals',c->'outcome');
   IF r->>'status'<>'COMPLETED' THEN RAISE EXCEPTION 'Completion failed: %',r; END IF;
   SELECT actual_protocol_outcome_json INTO actual FROM workout_sessions WHERE id=sid AND status='completed';
   IF actual->'protocol_completed' IS DISTINCT FROM c->'full' OR actual->>'mechanic_key'<>c#>>'{block,mechanic}'
    OR actual->'completion_ratio' IS DISTINCT FROM c#>'{outcome,completion_ratio}' THEN RAISE EXCEPTION 'History outcome mismatch for %',c->>'identity'; END IF;
   IF (SELECT count(*) FROM exercise_logs WHERE session_id=sid)<>jsonb_array_length(c->'actuals') THEN RAISE EXCEPTION 'History logs missing'; END IF;
   IF EXISTS(SELECT 1 FROM jsonb_array_elements(c->'actuals') a JOIN exercise_logs el ON el.session_exercise_id=(a->>'session_exercise_id')::uuid
     WHERE el.session_id=sid AND (el.reps_completed IS DISTINCT FROM (a->>'reps_completed')::int
      OR el.user_execution_status IS DISTINCT FROM a->>'user_execution_status')) THEN RAISE EXCEPTION 'Actual reps/status lost'; END IF;
   IF EXISTS(SELECT 1 FROM workout_session_exercises WHERE session_id=sid AND user_execution_status='pending') THEN RAISE EXCEPTION 'Pending exercises after completion'; END IF;
   IF public.complete_workout_session_v2(sid,6,7,NULL,c->'actuals',c->'outcome')->>'status'<>'ALREADY_COMPLETED' THEN RAISE EXCEPTION 'Completion not idempotent'; END IF;
   n:=n+1; result:=result||jsonb_build_array(jsonb_build_object('identity',c->>'identity','full',c->'full','status','PASS'));
   RAISE SQLSTATE 'Z0001' USING MESSAGE='CASE_ROLLBACK';
  EXCEPTION WHEN SQLSTATE 'Z0001' THEN NULL; END;
 END LOOP;
 PERFORM set_config('ugerod.qa_runtime_history',jsonb_build_object('cases',n,'results',result)::text,true);
END $qa$;
SELECT current_setting('ugerod.qa_runtime_history')::jsonb AS audit;
ROLLBACK;
`;
assert.ok(process.argv[3], 'Provide output SQL path');fs.writeFileSync(process.argv[3],sql);
console.log('PASS: '+cases.length+' partial/full real protocol replays generated for completion/history QA');

assert.match(present.composerWodDurationAdvisory({time:{advisories:['DOSE_ADAPTED_TO_CONTEXT']}}),/réduit le dosage/);
assert.match(present.composerWodDurationAdvisory({time:{advisories:['DECK_TOO_SHORT_FOR_WOD_BUDGET']}}),/Paquet réduit/);
