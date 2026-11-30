const assert=require('node:assert/strict'),fs=require('node:fs');
const load=(path,names)=>new Function(fs.readFileSync(path,'utf8').replaceAll('export function ','function ')+';return {'+names+'};')();
const {buildWodProtocolCompletion:complete}=load('src/services/wodProtocolOutcome.js','buildWodProtocolCompletion');
const {skillExecutionUnits:units,skillExecutionUpdates:updates}=load('src/utils/composerSkillExecution.js','skillExecutionUnits,skillExecutionUpdates');
const make=(p,id='a')=>({id,sessionExerciseId:id,blockKey:'wod',name:id,prescriptionJson:p});
const run=(mechanic,exercises,extra={})=>complete({workout:{wodRuntime:{started:true,mechanic,finishReason:'manual_stop',elapsedSeconds:60,completedRounds:2,manualStep:3,currentItemIndex:1,parameters:{rounds:3,rungs:3,sets:3},...extra}},exercises});
for(const mechanic of ['AMRAP','CIRCUIT','FOR_TIME']){
 for(const [unit,p,metric,cap,quantity] of [
  ['reps',{execution_target_reps:6},'repsCompleted','capability_reps',6],
  ['duration',{execution_target_duration_seconds:30},'durationSeconds','capability_duration_seconds',30],
  ['distance',{execution_target_distance_meters:20},'distanceMeters','capability_distance_meters',20],
 ]){
  for(const scope of ['per_side','total',undefined]){
   const ex=make({...p,[unit+'_semantics']:scope});
   const r=run(mechanic,[ex]).exercises[0];
   assert.equal(r[metric],quantity*2*(scope==='per_side'?2:1));
   assert.equal(r.performanceActualJson[cap],quantity);
   assert.equal(r.prescriptionJson,ex.prescriptionJson);
  }
 }
}
for(const mechanic of ['LADDER','COUPLET','PYRAMID']){
 const ex=make({reps_min:3,reps_max:3,reps_semantics:'per_side',mechanic_overlay:{start_reps:3,increment_reps:1,base_reps:3}});
 const total=run(mechanic,[ex]).exercises[0],base=run(mechanic,[make({...ex.prescriptionJson,reps_semantics:'total'})]).exercises[0];
 assert.equal(total.repsCompleted,base.repsCompleted*2);
 assert.equal(total.performanceActualJson.capability_reps,base.performanceActualJson.capability_reps);
}
for(const [unit,p,metric,cap,n] of [['reps',{execution_target_reps:6},'repsCompleted','capability_reps',6],['duration',{execution_target_duration_seconds:30},'durationSeconds','capability_duration_seconds',30],['distance',{execution_target_distance_meters:20},'distanceMeters','capability_distance_meters',20]]){
 const ex=make({...p,[unit+'_semantics']:'per_side'});
 const r=run('SETS_REPS',[ex]).exercises[0];
 assert.equal(r[metric],n*4);assert.equal(r.performanceActualJson[cap],n);
}
const global=[make({execution_target_reps:6,reps_semantics:'per_side'}),make({execution_target_reps:10,reps_semantics:'total'},'b')];
for(const [target,expected] of [[22,12],[16,6]]){
 const r=run('REP_TARGET',global,{parameters:{total_rep_target:target}});
 assert.equal(r.exercises[0].repsCompleted,expected);assert.equal(r.outcome.reps_completed,expected);assert.equal(r.outcome.completion_ratio,expected/target);
}
assert.equal(run('DECK',global,{parameters:{deck_order:[{suit_index:1,reps:5}]}}).exercises[0].repsCompleted,5);
assert.equal(run('HIIT',global,{parameters:{work_seconds:40,rest_seconds:20,rounds:2,exercise_count:2}}).exercises[0].repsCompleted,undefined);
assert.equal(run('AMRAP',global,{completedRounds:0}).exercises[0].repsCompleted,undefined);
const altern=make({sets:3,execution_target_reps:6,reps_semantics:'per_side',execution_side_mode:'alternating',rest_seconds:30});
const a=units([altern]);assert.equal(a.length,3);assert.equal(a[0].reps,12);assert.equal(a[0].key,'a:1:both');
const partial=updates([altern],a,{[a[0].key]:{reps:9}},false).a;
assert.equal(partial.repsCompleted,9);assert.equal(partial.status,'adapted');assert.equal(partial.performanceActualJson.skill_sets[0].reps_semantics,'total');
for(const side of ['left','right']){
 const ex=make({sets:3,execution_target_duration_seconds:20,duration_semantics:'total',execution_side_mode:'single_side',execution_side:side});
 const plan=units([ex]);assert.equal(plan.length,3);assert.ok(plan.every(u=>u.side===side&&u.seconds===20));
 assert.equal(updates([ex],plan,Object.fromEntries(plan.map(u=>[u.key,{duration_seconds:20}])),true).a.durationSeconds,60);
}
assert.throws(()=>units([make({sets:3,execution_target_duration_seconds:20,duration_semantics:'per_side',execution_side_mode:'single_side',execution_side:'left'})]),/Côté imposé/);
assert.throws(()=>units([make({sets:3,execution_target_duration_seconds:20,duration_semantics:'per_side',execution_side_mode:'alternating'})]),/Alternance continue/);
console.log('PASS #48 WOD physical totals vs capability, partial global target and legacy, fixed protocols, explicit alternating and fixed side');

assert.throws(()=>units([make({sets:3,execution_target_reps:6,reps_semantics:'per_side',execution_side_mode:'alternate_sets'})]),/dose totale/);
assert.throws(()=>units([make({sets:3,execution_target_reps:6,reps_semantics:'per_side',execution_side_mode:'alternating',rest_between_sides_seconds:5})]),/repos entre côtés/);
assert.throws(()=>units([make({sets:3,execution_target_reps:6,reps_semantics:'total',execution_side_mode:'successive'})]),/dose par côté/);
assert.equal(units([make({sets:3,execution_target_reps:6,reps_semantics:'per_side',execution_side_mode:'successive'})]).length,6);


// #48: automatic one-leg L-sit practice uses the same canonical set units as authored programs.
let alternateSetChecks=0;
for(const id of ['EX474','EX481']) for(const seconds of [16,35]) for(const sets of [1,2,3,4]){
 const e={...make({sets,execution_target_duration_seconds:seconds,duration_semantics:'total',execution_side_mode:'alternate_sets',rest_seconds:60},id),blockKey:'skill'};
 const plan=units([e]);
 assert.equal(plan.length,sets);
 assert.ok(plan.every((x,i)=>x.seconds===seconds&&x.side===(i%2?'right':'left')&&x.key===id+':'+(i+1)+':both'));
 for(let done=0;done<=sets;done++){
  const result=updates([e],plan,Object.fromEntries(plan.slice(0,done).map(x=>[x.key,{duration_seconds:seconds}])),done===sets)[id];
  assert.equal(result.durationSeconds??0,done*seconds);
  assert.equal(result.performanceActualJson.skill_sets.length,done);
  assert.deepEqual(result.performanceActualJson.skill_sets.map(x=>x.side),plan.slice(0,done).map(x=>x.side));
  alternateSetChecks++;
 }
}
assert.equal(alternateSetChecks,56);
console.log('PASS #48 automatic one-leg L-sit, alternating series, 56 full/partial outcome checks, no doubled holds');


// #48: preserve the scope of each newly confirmed series, never infer it on resume.
const {confirmedSeriesLoad}=load('src/utils/composerSkillExecution.js','confirmedSeriesLoad');
let alternatingLoadChecks=0;
for(const id of ['EX586','EX587','EX588']) for(const scope of ['per_side','total']) for(const reps of [5,6]) for(const weight of [null,0,8,10]){
 const e={...make({sets:3,reps_min:reps,reps_max:reps,reps_semantics:scope,execution_side_mode:'alternating',rest_seconds:75,...(id==='EX588'?{}:{load_scope:'per_implement'})},id),blockKey:id==='EX588'?'warmup':'strength'};
 const plan=units([e]);const physical=scope==='per_side'?2*reps:reps;
 assert.equal(plan.length,3);assert.ok(plan.every(u=>u.reps===physical&&!u.paired&&u.alternating));
 for(let done=0;done<=3;done++){
  const results=Object.fromEntries(plan.slice(0,done).map(u=>[u.key,{reps:physical,...confirmedSeriesLoad(u,weight)}]));
  const v=updates([e],plan,results,done===3,e.blockKey)[id];
  const rows=v.performanceActualJson[id==='EX588'?'warmup_sets':'gym_sets'];
  assert.equal(v.repsCompleted??0,physical*done);assert.equal(rows.length,done);
  assert.ok(rows.every(z=>z.reps_semantics==='total'&&z.load_kg===weight&&z.load_scope===(id!=='EX588'&&weight!==null?'per_implement':undefined)));
  alternatingLoadChecks++;
 }
}
assert.equal(alternatingLoadChecks,192);
for(const scope of ['single_implement','total_external','per_implement',undefined,'unknown']){
 const row=confirmedSeriesLoad({exercise:{prescriptionJson:{load_scope:scope}}},12);
 assert.equal(row.load_kg,12);
 assert.equal(row.load_scope,['single_implement','total_external','per_implement'].includes(scope)?scope:undefined);
}
const scopeResume=make({sets:2,reps_min:5,reps_semantics:'per_side',execution_side_mode:'alternating',load_scope:'per_implement'},'resume');
const scopeResumeUnits=units([scopeResume]);
const resumed=updates([scopeResume],scopeResumeUnits,{[scopeResumeUnits[0].key]:{reps:10,load_kg:8},[scopeResumeUnits[1].key]:{reps:10,...confirmedSeriesLoad(scopeResumeUnits[1],10)}},true,'strength').resume.performanceActualJson.gym_sets;
assert.equal(resumed[0].load_scope,undefined);assert.equal(resumed[1].load_scope,'per_implement');
const skillPlayerScopeSource=require('node:fs').readFileSync('src/components/workout/ComposerSkillPlayer.js','utf8');
assert.ok(skillPlayerScopeSource.includes('...confirmedSeriesLoad(unit, load)'));
require('@babel/parser').parse(skillPlayerScopeSource,{sourceType:'module',plugins:['jsx']});
console.log('PASS #48 192 alternating series full/partial comparisons, explicit per-set load scope, no retroactive scope on resumed rows');


// #48: replacing a future repetition station must preserve the stable Player keys,
// previous execution results and the active index, including a bilateral -> alternating swap.
let futureStrengthChecks=0;
for(const sets of [2,3,4]) for(const sideScope of ['per_side','total']) {
 const base=[
  {...make({sets,reps_min:5,reps_semantics:'total',rest_seconds:75},'first'),blockKey:'strength'},
  {...make({sets,reps_min:6,reps_semantics:'total',rest_seconds:75},'second'),blockKey:'strength'},
  {...make({sets,reps_min:5,reps_semantics:'total',rest_seconds:75},'future'),blockKey:'strength'},
 ];
 const replacement=base.map(e=>e.sessionExerciseId==='future'?{...e,id:'EX586',exerciseId:'EX586',prescriptionJson:{...e.prescriptionJson,reps_min:8,reps_semantics:sideScope,execution_side_mode:'alternating',load_scope:'per_implement'}}:e);
 const oldPlan=units(base),newPlan=units(replacement);
 assert.deepEqual(oldPlan.map(u=>u.key),newPlan.map(u=>u.key));
 for(let index=0;index<2*sets;index++){
  const results=Object.fromEntries(oldPlan.slice(0,index).map(u=>[u.key,{reps:u.reps,load_kg:8}]));
  const before=updates(base,oldPlan,results,false,'strength'),after=updates(replacement,newPlan,results,false,'strength');
  assert.deepEqual(before,after);
  assert.deepEqual(oldPlan[index],newPlan[index]);
  assert.equal(newPlan[2*sets].reps,sideScope==='per_side'?16:8);
  futureStrengthChecks++;
 }
}
assert.equal(futureStrengthChecks,36);
console.log('PASS #48 36 future strength swaps preserve unit keys, current index and previous results');


// #48: preserve the realized prefix of a paused single-pass WOD and its
// execution clock, while only the untouched future station can be replaced.
const {composerCanSwapFutureWodStation,composerSwapProtectedInstanceIds,composerRecordedInstanceIds,timedWodNextOccurrence}=new Function(fs.readFileSync('src/utils/composerPlayerProgress.js','utf8').replaceAll('export const ','const ').replaceAll('export function ','function ')+';return {composerCanSwapFutureWodStation,composerSwapProtectedInstanceIds,composerRecordedInstanceIds,timedWodNextOccurrence};')();
let finiteSwapChecks=0;
for(const mechanic of ['CHIPPER','REP_TARGET']){
 const reps=mechanic==='CHIPPER'?37:50;
 const base=['a','b','c','d'].map(id=>({...make({execution_target_reps:reps,reps_min:reps,reps_max:reps,reps_semantics:'total'},id),status:'pending',userExecutionStatus:'pending'}));
 const wodRuntime={version:'play-013-wod-player-v3',mechanic,started:true,paused:true,finished:false,finishReason:null,elapsedSeconds:60,currentItemIndex:1,parameters:mechanic==='REP_TARGET'?{total_rep_target:200}:{single_pass:true},executionEvents:[{event_type:'WOD_STARTED',payload:{elapsed_seconds:0}},{event_type:'ITEM_COMPLETED',payload:{item_index:0,elapsed_seconds:40}}]};
 const workout={meta:{source:'w11_composer'},exercises:base,wodRuntime};
 assert.deepEqual(composerRecordedInstanceIds(workout),['a','b','c','d']);
 assert.deepEqual(composerSwapProtectedInstanceIds(workout),['a','b']);
 for(const id of ['a','b','c','d']) {assert.equal(composerCanSwapFutureWodStation(workout,id),['c','d'].includes(id));finiteSwapChecks++;}
 for(const patch of [
  {paused:false},{finished:true},{finishReason:'manual_stop'},{mechanic:'AMRAP'},{version:'other'},
  {currentItemIndex:3},{currentItemIndex:1.5},{executionEvents:[{event_type:'WOD_STARTED'}]},
  {sideConfirmations:{entries:{d:{left:true}}}},{holdTimers:{entries:{'d:both':{completedAt:60}}}},
 ]) {assert.equal(composerCanSwapFutureWodStation({...workout,wodRuntime:{...wodRuntime,...patch}},'d'),false);finiteSwapChecks++;}
 for(const patch of [{status:'completed'},{userExecutionStatus:'adapted'},{repsCompleted:1},{performanceActualJson:{reps:1}}]) {
  assert.equal(composerCanSwapFutureWodStation({...workout,exercises:base.map(e=>e.id==='d'?{...e,...patch}:e)},'d'),false);finiteSwapChecks++;
 }
 assert.equal(composerCanSwapFutureWodStation({...workout,meta:{source:'other'}},'d'),false);finiteSwapChecks++;
 assert.equal(composerCanSwapFutureWodStation({...workout,environmentPartialProgress:{sessionExerciseIds:['d']}},'d'),false);finiteSwapChecks++;
 const newReps=mechanic==='CHIPPER'?11:50;
 const replacement=base.map(e=>e.id==='d'?{...e,id:'EX051',exerciseId:'EX051',prescriptionJson:{...e.prescriptionJson,execution_target_reps:newReps,reps_min:newReps,reps_max:newReps,execution_side_mode:'alternating'}}:e);
 const before=complete({workout:{...workout,wodRuntime:{...wodRuntime,finishReason:'manual_stop'}},exercises:base});
 const after=complete({workout:{...workout,wodRuntime:{...wodRuntime,finishReason:'manual_stop'}},exercises:replacement});
 assert.deepEqual(before.exercises.slice(0,3),after.exercises.slice(0,3));
 assert.equal(before.exercises[0].repsCompleted,reps);
 assert.equal(after.exercises[3].repsCompleted??0,0);
 const finished=complete({workout:{...workout,wodRuntime:{...wodRuntime,finished:true,finishReason:'sequence_complete',currentItemIndex:3}},exercises:replacement});
 assert.equal(finished.exercises[0].repsCompleted,reps);
 assert.equal(finished.exercises[3].repsCompleted,newReps);
 finiteSwapChecks+=5;
}
assert.equal(finiteSwapChecks,50);
console.log('PASS #48 50 paused single-pass WOD swap protections and realized-prefix outcome checks');

{
 const exercises = ['a', 'b', 'c'].map((id) => ({ ...make({ execution_target_reps: 8, reps_semantics: 'total' }, id), status: 'pending' }));
 const wodRuntime = { version: 'play-013-wod-player-v3', mechanic: 'EMOM', started: true, paused: true, finished: false, totalSeconds: 720,
  elapsedSeconds: 65, currentItemIndex: 0, parameters: { station_seconds: 60, cycles: 4 }, executionEvents: [{event_type: 'WOD_STARTED'}] };
 const workout = { meta: { source: 'w11_composer' }, exercises, wodRuntime };
 assert.deepEqual(composerSwapProtectedInstanceIds(workout), ['a', 'b']);
 for (const elapsedSeconds of [120, 180, 195, 359]) {
  assert.equal(composerCanSwapFutureWodStation({ ...workout, wodRuntime: { ...wodRuntime, elapsedSeconds } }, 'c'), false);
 }
 for (const patch of [{ paused: false }, { parameters: { station_seconds: 60, cycles: 1 } },
  { parameters: { station_seconds: '60', cycles: 4 } }, { holdTimers: { entries: { 'c:timer': {} } } }]) {
  assert.equal(composerCanSwapFutureWodStation({ ...workout, wodRuntime: { ...wodRuntime, ...patch } }, 'c'), false);
 }
 const replacement = exercises.map(e => e.id === 'c' ? { ...e, id: 'EX051', exerciseId: 'EX051',
  prescriptionJson: { execution_target_reps: 11, reps_semantics: 'total' } } : e);
 const partial = { ...wodRuntime, finished: true, finishReason: 'manual_stop' };
 const before = complete({ workout: { ...workout, wodRuntime: partial }, exercises });
 const after = complete({ workout: { ...workout, wodRuntime: partial }, exercises: replacement });
 assert.deepEqual(after.exercises.slice(0, 2), before.exercises.slice(0, 2));
 assert.equal(after.exercises[2].repsCompleted ?? 0, 0);
 const finished = complete({ workout: { ...workout, wodRuntime: { ...partial, elapsedSeconds: 720, finishReason: 'timer_complete' } },
  exercises: replacement });
 assert.equal(finished.outcome.intervals_completed, 12);
 assert.equal(finished.outcome.protocol_completed, true);
 assert.equal(finished.exercises[0].repsCompleted ?? null, null);
 assert.equal(finished.exercises[2].repsCompleted ?? null, null);
 console.log('PASS paused EMOM future station, protected occurrences and unchanged realized prefix');
}

for (const [mechanic, parameters, order, seconds] of [
 ['EMOM', {station_seconds:60,cycles:4}, [0,1,2], 60],
 ['ODD_EVEN', {station_seconds:90,cycles:4,odd_position:2,even_position:1}, [1,0], 90],
 ['HIIT', {work_seconds:40,rest_seconds:20,rounds:4,exercise_count:3}, [0,1,2], 60],
]) {
 const exercises = order.map((_, i) => ({...make({execution_target_reps:8}, String(i)), status:'pending'}));
 const slots = Array.from({length:order.length*4}, (_, slot) => order[slot % order.length]);
 for (let current = 0; current <= slots.length; current++) {
  const runtime = {version:'play-013-wod-player-v3', occurrenceVersion:'wod-occurrences-v1', mechanic, parameters,
    started:true, paused:true, finished:false, currentItemIndex:0,
    elapsedSeconds:current*seconds, executionEvents:[{event_type:'WOD_STARTED'}]};
  const workout = {meta:{source:'w11_composer'}, exercises, wodRuntime:runtime};
  for (const target of order) {
   const next = slots.findIndex((position, slot) => slot>current && position===target);
   const expected = slots[current] === target || next<0 ? null : next;
   assert.equal(timedWodNextOccurrence(runtime, exercises.length, target), expected);
   assert.equal(composerCanSwapFutureWodStation(workout, String(target)), expected!=null);
   assert.equal(composerCanSwapFutureWodStation({ ...workout,wodRuntime:{...runtime,paused:false}}, String(target)), false);
  }
 }
}
console.log('PASS ordinal occurrences for EMOM, ODD_EVEN and HIIT, active and exhausted slots protected');

// #48: direction is not an anatomical side. Confirm only the real total once.
{
 const {formatComposerDose}=load('src/utils/composerPresentation.js','formatComposerDose');
 const {prescriptionScopeSuffix,executionModeLabel}=load('src/utils/prescriptionDisplay.js','prescriptionScopeSuffix,executionModeLabel');
 let checks=0;
 for(const [id,directions,instruction] of [
  ['EXW034',['clockwise','counterclockwise'],'Répartir les répétitions dans les deux sens.'],
  ['EXW035',['forward','backward'],'Répartir les répétitions vers l’avant et vers l’arrière.'],
  ['EXW039',['clockwise','counterclockwise'],'Répartir les répétitions dans les deux sens.'],
 ]) for(const reps of [7,16,24]) for(const sets of [1,3]){
  const p={sets,reps_min:reps,reps_max:reps,reps_semantics:'total',direction_semantics:'total',execution_directions:directions,direction_instruction:instruction};
  const e=make(p,id), plan=units([e],{rounds:true});
  assert.equal(plan.length,sets);
  assert.ok(plan.every(u=>u.reps===reps&&u.side===null&&u.directionInstruction===instruction));
  assert.deepEqual(plan.map(u=>u.key),Array.from({length:sets},(_,i)=>id+':'+(i+1)+':both'));
  for(let n=0;n<=sets;n++){
   const result=updates([e],plan,Object.fromEntries(plan.slice(0,n).map(u=>[u.key,{reps:u.reps}])),n===sets,'warmup')[id];
   assert.equal(result.repsCompleted,n?reps*n:null);
   assert.equal(result.status,n===sets?'completed':n?'adapted':'not_completed');
   assert.equal(result.performanceActualJson.warmup_sets.length,n);
   checks++;
  }
  for(const dose of [{...p,reps},{reps,sets,prescription_json:p}]){
   const label=formatComposerDose(dose,'WARMUP');
   assert.ok(label.includes(reps+' reps au total')&&label.includes(instruction)&&!label.includes('/ côté'));
  }
  assert.equal(prescriptionScopeSuffix(p,'reps'),' au total');
  assert.equal(executionModeLabel(p),instruction);
 }
 assert.equal(checks,54);
 console.log('PASS #48 54 rotation direction outcomes with total physical reps and unchanged legacy keys');
}


// #48: explicit counts do not create fake rep or time results. Direction stays
// independent of the side, and a count per arm uses the ordinary side keys.
{
 const {formatComposerDose}=load('src/utils/composerPresentation.js','formatComposerDose');
 let checks=0;
 for(const sets of [1,2,3])for(const amount of [5,7,16]){
  for(const [id,p,paired] of [
   ['EX426',{reps_min:amount*2,reps_semantics:'per_side',direction_semantics:'total',execution_directions:['clockwise','counterclockwise'],direction_instruction:amount+' rotations dans chaque sens, pour la hanche indiquée.'},true],
   ['EX432',{execution_target_count:amount,count_unit:'pas',count_semantics:'total',direction_semantics:'total',execution_directions:['left','right'],direction_instruction:'Répartir les pas vers la gauche et vers la droite.'},false],
   ['EXW026',{execution_target_count:amount,count_unit:'pas',count_semantics:'total',movement_instruction:'Changer de bras pendant le comptage des pas.'},false],
   ['EXW026',{execution_target_count:amount,count_unit:'pas',count_semantics:'per_side',execution_side_mode:'successive',movement_instruction:'Effectuer les pas avec le bras indiqué, puis changer de bras.'},true],
  ]){
   const ex=make({...p,sets},id), plan=units([ex],{rounds:true});
   assert.equal(plan.length,sets*(paired?2:1));
   assert.deepEqual(plan.map(u=>u.key),Array.from({length:sets},(_,i)=>(paired?['left','right']:['both']).map(s=>id+':'+(i+1)+':'+s)).flat());
   if(p.execution_target_count){assert.ok(plan.every(u=>u.count===amount&&u.reps===null&&u.seconds===null&&u.distance===null));}
   else assert.ok(plan.every(u=>u.reps===amount*2&&u.directionInstruction===p.direction_instruction));
   for(let n=0;n<=plan.length;n++){
    const result=updates([ex],plan,Object.fromEntries(plan.slice(0,n).map(u=>[u.key,u.count?{count_actual:u.count,count_unit:u.countUnit}:{reps:u.reps}])),n===plan.length,'warmup')[id];
    assert.equal(result.status,n===plan.length?'completed':n?'adapted':'not_completed');
    assert.equal(result.repsCompleted,p.execution_target_count||!n?null:amount*2*n);
    assert.equal(result.durationSeconds,null);assert.equal(result.distanceMeters,null);
    assert.equal(result.performanceActualJson.warmup_sets.length,n);
    if(p.execution_target_count)assert.ok(result.performanceActualJson.warmup_sets.every(row=>row.count_actual===amount&&row.count_unit==='pas'&&row.reps==null));
    checks++;
   }
   for(const dose of [{...p,sets,reps:p.reps_min},{sets,reps:p.reps_min,prescription_json:p}]){
    const label=formatComposerDose(dose,'WARMUP');
    assert.ok(label.includes(p.execution_target_count?amount+' pas':amount*2+' reps'));
    if(p.execution_target_count)assert.ok(!label.includes(' reps'));
   }
  }
 }
 for(const p of [
  {sets:1,execution_target_count:7,count_unit:'pas',count_semantics:'total',reps_min:7},
  {sets:1,execution_target_count:7,count_unit:'pas',count_semantics:'per_side',execution_side_mode:'successive'},
  {sets:1,execution_target_count:7.5,count_unit:'pas',count_semantics:'total'},
 ]) assert.throws(()=>units([make(p,'EX432')]));
 assert.equal(checks,144);
 console.log('PASS #48 144 combined direction/count outcomes and 3 invalid dose refusals');
}
