const assert=require('node:assert/strict'),fs=require('node:fs');
const src=fs.readFileSync('src/utils/composerSkillExecution.js','utf8')+'\n'+fs.readFileSync('src/services/routineContract.js','utf8').replace(/^import[^\n]*\n/m,'');
const c=new Function(src.replace(/export /g,'')+';return {normalizeRoutineDraft,routineExecutionUnits,initialRoutineStep,advanceRoutinePhase,validRoutineCheckpoint,localRoutineDate,routineKnownSeconds,skillExecutionUnits,routineCountUnits};')();
const base={name:'QA',category:'MOBILITY',mechanic:'SETS_REPS',planned_minutes:10,parameters:{},recurrence_days:[]};
for(const [id,unit] of [['EX583','barreaux'],['EX583','traversées'],['EXW011','cycles'],['EX432','pas'],['EXW026','pas']]){
 const e={name:'Test',exercise_id:id,sets:3,execution_target_count:6,count_unit:unit};
 for(const mechanic of ['SETS_REPS','CIRCUIT']){
  const r=c.normalizeRoutineDraft({...base,mechanic,parameters:mechanic==='CIRCUIT'?{rounds:3,rest_seconds:10}:{},exercises:[e]});
  assert.equal(r.exercises[0].execution_target_count,6);assert.equal(r.exercises[0].count_unit,unit);
  assert.equal(r.exercises[0].reps,undefined);assert.equal(r.exercises[0].distance_meters,undefined);
  assert.equal(c.routineExecutionUnits(r.exercises[0])[0].count,6);assert.equal(c.routineExecutionUnits(r.exercises[0])[0].countUnit,unit);
  let s=c.initialRoutineStep(r),n=0;
  while(s.phase!=='done'){assert.ok(c.validRoutineCheckpoint({version:2,local_date:c.localRoutineDate(),routine:{...r,id:'qa'},step:s}));if(s.phase==='work'){assert.equal(s.remaining,null);n++;}s=c.advanceRoutinePhase(r,s);}
  assert.equal(n,3);assert.equal(c.routineKnownSeconds(r),mechanic==='CIRCUIT'?20:0);
 }
 assert.throws(()=>c.normalizeRoutineDraft({...base,exercises:[{...e,count_unit:'invalid'}]}));
 assert.throws(()=>c.normalizeRoutineDraft({...base,exercises:[{...e,execution_side_mode:'successive'}]}));
 assert.throws(()=>c.normalizeRoutineDraft({...base,mechanic:'HIIT',parameters:{rounds:2,work_seconds:20,rest_seconds:10},exercises:[e]}));
}
assert.deepEqual(c.routineCountUnits('constructor'),[]);
assert.equal(c.skillExecutionUnits([{sessionExerciseId:'a',name:'Legacy',prescriptionJson:{sets:1,execution_target_count:4,count_unit:'barreaux'}}])[0].count,4);
console.log('PASS 10 count routine paths, legacy main Player, invalid units/modes and fixed interval refusal');


// #48: explicit steps per arm only for the reviewed overhead reach march.
// Other specialized counts and existing total-count routines are unchanged.
let combinedChecks=0;
for(const mechanic of ['SETS_REPS','CIRCUIT']) {
 const e={name:'Marche bras levé',exercise_id:'EXW026',sets:3,execution_target_count:7,count_unit:'pas',count_semantics:'per_side',execution_side_mode:'successive',rest_between_sides_seconds:5};
 const r=c.normalizeRoutineDraft({...base,mechanic,parameters:mechanic==='CIRCUIT'?{rounds:3,rest_seconds:10}:{},exercises:[e]});
 assert.equal(r.exercises[0].count_semantics,'per_side');
 assert.equal(r.exercises[0].execution_target_count,7);
 const plan=c.routineExecutionUnits(r.exercises[0]);
 assert.deepEqual(plan.map(u=>[u.side,u.count,u.reps,u.restSeconds]),[['left',7,null,5],['right',7,null,0]]);
 let s=c.initialRoutineStep(r),work=[],rests=[];
 while(s.phase!=='done'){
  assert.ok(c.validRoutineCheckpoint({version:2,local_date:c.localRoutineDate(),routine:{...r,id:'qa'},step:s}));
  if(s.phase==='work')work.push(s.side);else rests.push(s.remaining);
  s=c.advanceRoutinePhase(r,s);combinedChecks++;
 }
 assert.deepEqual(work,['left','right','left','right','left','right']);
 assert.equal(rests.reduce((n,x)=>n+x,0),mechanic==='CIRCUIT'?35:15);
 assert.equal(c.routineKnownSeconds(r),mechanic==='CIRCUIT'?35:15);
 for(const patch of [{exercise_id:'EX432'},{count_semantics:'total'},{execution_side_mode:'alternating'},{count_unit:'barreaux'}]){
  assert.throws(()=>c.normalizeRoutineDraft({...base,exercises:[{...e,...patch}]}));combinedChecks++;
 }
}
console.log('PASS #48 explicit steps per arm, '+combinedChecks+' routine phase and refusal checks');
