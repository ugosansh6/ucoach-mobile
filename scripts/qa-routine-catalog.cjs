
const assert=require('node:assert/strict'),fs=require('node:fs');
const src=fs.readFileSync('src/utils/composerSkillExecution.js','utf8')+'\n'+fs.readFileSync('src/services/routineContract.js','utf8').replace(/^import[^\n]*\n/m,'');
const c=new Function(src.replace(/export /g,'')+';return {normalizeRoutineDraft,routineKnownSeconds,initialRoutineStep,advanceRoutinePhase,validRoutineCheckpoint,localRoutineDate,routineCatalogGuidance};')();
const ids=fs.readFileSync('docs/backend/TICKET48_P2_V6_DISPOSITIONS.md','utf8').split('\n').filter(l=>l.includes('| CONSERVE_CONDITION |')).map(l=>l.split('|')[1].trim()).concat(['EX160','EX162','EX474','EX583']);
assert.equal(new Set(ids).size,30);
const base={name:'QA',category:'MOBILITY',planned_minutes:15,recurrence_days:[],mechanic:'SETS_REPS',parameters:{}};
for(const id of ids){
 assert.ok(c.routineCatalogGuidance(id));
 const ex={name:'Test',exercise_id:id,sets:3,reps:6};
 const r=c.normalizeRoutineDraft({...base,exercises:[ex]});
 assert.deepEqual(r.exercises,[ex]); // no inferred units, scopes, prescriptions.
}
assert.equal(c.routineCatalogGuidance(null),'');
assert.equal(c.routineCatalogGuidance('unknown'),'');
assert.equal(c.routineCatalogGuidance('constructor'),'');
let scenarios=0;
for(const mechanic of ['SETS_REPS','CIRCUIT','HIIT','TABATA']){
 const interval=['HIIT','TABATA'].includes(mechanic);
 for(const unit of interval?['duration']:['reps','duration','distance']){
  for(const mode of interval?['legacy','alternating','single_side','alternate_sets']:['legacy','successive','alternating','single_side','alternate_sets']){
   for(const count of [1,2,3]){
    const field=unit==='reps'?'reps':unit==='duration'?'duration_seconds':'distance_meters';
    const exercise={name:'Fixture',exercise_id:'EX160',...(interval?{}:{sets:count,[field]:unit==='duration'?15:6}),...(mechanic==='TABATA'?{tabata_block:1}:{})};
    if(mode!=='legacy'){exercise.execution_side_mode=mode;exercise[unit+'_semantics']=mode==='successive'?'per_side':'total';}
    if(mode==='single_side')exercise.execution_side='right';
    if(mode==='successive')exercise.rest_between_sides_seconds=5;
    const params=mechanic==='SETS_REPS'?{}:mechanic==='TABATA'?{blocks:count}:mechanic==='HIIT'?{rounds:count,work_seconds:20,rest_seconds:10}:{rounds:count,rest_seconds:10};
    const extras=mechanic==='TABATA'?Array.from({length:count-1},(_,i)=>({name:'Other block',tabata_block:i+2})):[]; 
    const r=c.normalizeRoutineDraft({...base,mechanic,parameters:params,exercises:[exercise,...extras]});
    let step=c.initialRoutineStep(r),seen=[],elapsed=0,n=0;
    while(step.phase!=='done'){
      assert.ok(++n<1000);
      assert.ok(c.validRoutineCheckpoint({version:2,local_date:c.localRoutineDate(),routine:{...r,id:'qa'},step:JSON.parse(JSON.stringify(step))}));
      if(step.index===0&&step.phase==='work')seen.push(step.side??null);
      elapsed+=step.remaining??0;step=c.advanceRoutinePhase(r,step);
    }
    const passages=mechanic==='TABATA'?8:count;
    const expected=Array.from({length:passages},(_,i)=>mode==='successive'?['left','right']:mode==='single_side'?['right']:mode==='alternate_sets'?[i%2?'right':'left']:[null]).flat();
    assert.deepEqual(seen,expected);
    assert.equal(elapsed,c.routineKnownSeconds(r));
    assert.ok(c.validRoutineCheckpoint({version:2,local_date:c.localRoutineDate(),routine:{...r,id:'qa'},step}));
    scenarios++;
   }
  }
 }
}
assert.equal(scenarios,114);
console.log('PASS 30 catalog dispositions without inferred dose + '+scenarios+' routine execution/checkpoint scenarios');
