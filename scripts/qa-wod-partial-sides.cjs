const assert=require('node:assert/strict'),fs=require('node:fs');
const {buildWodProtocolCompletion:complete,wodSideContext:context,wodPartialSideDose:dose,toggleWodSideConfirmation:toggle,confirmedWodPartialSides}=new Function(fs.readFileSync('src/services/wodProtocolOutcome.js','utf8').replaceAll('export function ','function ')+';return {buildWodProtocolCompletion,wodSideContext,wodPartialSideDose,toggleWodSideConfirmation,confirmedWodPartialSides};')();
const make=(p,id='a')=>({id,sessionExerciseId:id,blockKey:'wod',name:id,prescriptionJson:p,status:'not_completed',userExecutionStatus:'not_completed'});
for(const mechanic of ['AMRAP','CIRCUIT','FOR_TIME','CHIPPER','SETS_REPS']){
 for(const [unit,p,metric,quantity] of [['reps',{execution_target_reps:6},'repsCompleted',6],['duration',{execution_target_duration_seconds:30},'durationSeconds',30],['distance',{execution_target_distance_meters:20},'distanceMeters',20]]){
  const ex=make({...p,[unit+'_semantics']:'per_side'});
  const rt={started:true,finished:true,finishReason:'manual_stop',mechanic,completedRounds:0,manualStep:1,currentItemIndex:0,parameters:{sets:3,rounds:3},elapsedSeconds:60};
  assert.equal(dose(ex,rt,[ex]).value,quantity);
  rt.sideConfirmations=toggle(null,context(rt),'a','left');
  let r=complete({workout:{wodRuntime:rt},exercises:[ex]}).exercises[0];
  assert.equal(r[metric],quantity);assert.equal(r.status,'adapted');assert.equal(r.performanceActualJson.wod_partial_side_only,true);
  assert.deepEqual(r.performanceActualJson.wod_partial_sides.sides,['left']);
  assert.equal(r.performanceActualJson.capability_observation_unit,undefined);
  rt.sideConfirmations=toggle(rt.sideConfirmations,context(rt),'a','left');
  assert.equal(complete({workout:{wodRuntime:rt},exercises:[ex]}).exercises[0][metric],undefined);
  rt.sideConfirmations=toggle(toggle(null,context(rt),'a','left'),context(rt),'a','right');
  assert.equal(complete({workout:{wodRuntime:rt},exercises:[ex]}).exercises[0][metric],quantity*2);
  const advanced={...rt,completedRounds:1,manualStep:2,currentItemIndex:1};
  assert.equal(complete({workout:{wodRuntime:advanced},exercises:[ex]}).exercises[0][metric],quantity*2);
  const terminal={...rt,finishReason:mechanic==='CHIPPER'?'sequence_complete':mechanic==='SETS_REPS'?'sets_complete':'rounds_complete',completedRounds:1};
  assert.equal(complete({workout:{wodRuntime:terminal},exercises:[ex]}).exercises[0][metric],quantity*2);
 }
}
for(const mechanic of ['LADDER','COUPLET','PYRAMID']){
 const ex=make({execution_target_reps:3,reps_semantics:'per_side',mechanic_overlay:{start_reps:3,increment_reps:1,base_reps:3}});
 const rt={started:true,finishReason:'manual_stop',mechanic,manualStep:2,parameters:{rungs:4,multipliers:[1,2,3,2,1],cycles:1}};
 rt.sideConfirmations=toggle(null,context(rt),'a','right');
 const result=complete({workout:{wodRuntime:rt},exercises:[ex]}).exercises[0];
 assert.equal(result.repsCompleted,6+(mechanic==='PYRAMID'?6:4));assert.equal(result.performanceActualJson.capability_reps,3);
 assert.equal(result.performanceActualJson.wod_partial_side_only,false);
}
const ex=make({execution_target_reps:6,reps_semantics:'per_side'});
for(const mechanic of ['EMOM','HIIT','ODD_EVEN','DECK','EVERY_X_MINUTES','PROGRESSIVE_INTERVAL'])assert.equal(dose(ex,{mechanic},[ex]),null);
for(const p of [{reps_semantics:'total'},{execution_side_mode:'alternating'},{execution_target_reps:null,reps_min:5,reps_max:8}])assert.equal(dose(make({...ex.prescriptionJson,...p}),{mechanic:'AMRAP'},[ex]),null);
const rt={started:true,mechanic:'AMRAP',completedRounds:0,finishReason:'manual_stop',holdTimers:{entries:{'a:left':{offset:30}}}};
assert.equal(complete({workout:{wodRuntime:rt},exercises:[ex]}).exercises[0].repsCompleted,undefined);
const snap=JSON.parse(JSON.stringify({...rt,sideConfirmations:toggle(null,context(rt),'a','left')}));
assert.equal(complete({workout:{wodRuntime:snap},exercises:[ex]}).exercises[0].repsCompleted,6);
console.log('PASS #48 WOD partial side confirmation, undo, resume, no double count, progressive units, fixed protocols excluded');

const statusApi=new Function('confirmedWodPartialSides',fs.readFileSync('src/services/wodRuntimeStatus.js','utf8').replace(/^import[^\n]*\n/m,'').replaceAll('export function ','function ')+';return {deriveWodExerciseStatuses,applyWodRuntimeStatuses,executionFeedbackKind};')(confirmedWodPartialSides);
const confirmed={...rt,sideConfirmations:toggle(null,context(rt),'a','left')};
const patched=statusApi.applyWodRuntimeStatuses([ex],{exercises:[ex]},confirmed)[0];
assert.equal(patched.status,'adapted');assert.equal(statusApi.executionFeedbackKind(patched),'partial');
assert.equal(statusApi.executionFeedbackKind(complete({workout:{wodRuntime:confirmed},exercises:[ex]}).exercises[0]),'partial');
const noSide=statusApi.applyWodRuntimeStatuses([ex],{exercises:[ex]},rt)[0];
assert.equal(statusApi.executionFeedbackKind(noSide),'not_reached');
console.log('PASS partial side status agrees with completion summary and history');

const expired={...confirmed,finished:true,finishReason:'timer_complete'};
assert.equal(statusApi.executionFeedbackKind(statusApi.applyWodRuntimeStatuses([ex],{exercises:[ex]},expired)[0]),'partial');
const oneRound={...confirmed,completedRounds:1};
oneRound.sideConfirmations=toggle(null,context(oneRound),'a','left');
const withRound=complete({workout:{wodRuntime:oneRound},exercises:[ex]}).exercises[0];
assert.equal(withRound.repsCompleted,18);
assert.equal(withRound.performanceActualJson.capability_reps,6);
assert.equal(withRound.performanceActualJson.wod_partial_side_only,false);
console.log('PASS AMRAP expiry with one side and next-round confirmation');
