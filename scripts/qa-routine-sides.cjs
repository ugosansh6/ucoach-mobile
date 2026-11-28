const assert=require('node:assert/strict'),fs=require('node:fs');
const c=new Function((fs.readFileSync('src/utils/composerSkillExecution.js','utf8')+'\n'+fs.readFileSync('src/services/routineContract.js','utf8').replace(/^import[^\n]*\n/m,'')).replace(/export /g,'')+';return {normalizeRoutineDraft,routineKnownSeconds,initialRoutineStep,advanceRoutinePhase,consumeRoutineSeconds,validRoutineCheckpoint,localRoutineDate,routineStepReps,routineSideChoice,routineSideChoiceValue,routineExecutionUnits,tabataCycleExerciseIndices};')();
const base={name:'QA',category:'PHYSIO',planned_minutes:10,mechanic:'SETS_REPS',recurrence_days:[],parameters:{},exercises:[]};
const hold={name:'Side plank',exercise_id:'EX098',sets:3,duration_seconds:30,execution_side_mode:'successive',duration_semantics:'per_side',rest_between_sides_seconds:5};
const r=c.normalizeRoutineDraft({...base,exercises:[hold]});
assert.equal(c.routineKnownSeconds(r),195);
let s=c.initialRoutineStep(r);assert.equal(s.side,'left');assert.equal(s.remaining,30);
s=c.consumeRoutineSeconds(r,s,30);assert.equal(s.phase,'rest');assert.equal(s.restKind,'side');assert.equal(s.remaining,5);
const cp=step=>({version:2,local_date:c.localRoutineDate(),routine:{...r,id:'qa'},step});
assert.ok(c.validRoutineCheckpoint(cp(s)));
s=c.consumeRoutineSeconds(r,s,90);assert.equal(s.side,'right');assert.equal(s.remaining,30);assert.equal(s.setNumber,1);
assert.ok(c.validRoutineCheckpoint(cp(s)));
s=c.consumeRoutineSeconds(r,s,30);assert.equal(s.side,'left');assert.equal(s.setNumber,2);
assert.equal(c.validRoutineCheckpoint(cp({...s,side:null})),null);
const single=c.normalizeRoutineDraft({...base,exercises:[{...hold,execution_side_mode:'single_side',execution_side:'right',duration_semantics:'total'}]});
assert.equal(c.routineKnownSeconds(single),90);assert.equal(c.initialRoutineStep(single).side,'right');assert.equal(c.advanceRoutinePhase(single,c.initialRoutineStep(single)).setNumber,2);
const alt=c.normalizeRoutineDraft({...base,exercises:[{name:'Alterné',sets:3,reps:6,execution_side_mode:'alternating',reps_semantics:'per_side'}]});
assert.equal(c.routineStepReps(alt.exercises[0]),12);assert.equal(c.advanceRoutinePhase(alt,c.initialRoutineStep(alt)).setNumber,2);
const circ=c.normalizeRoutineDraft({...base,mechanic:'CIRCUIT',parameters:{rounds:2,rest_seconds:15},exercises:[hold]});
assert.equal(c.routineKnownSeconds(circ),145);let x=c.initialRoutineStep(circ);for(let i=0;i<7;i++)x=c.advanceRoutinePhase(circ,x);assert.equal(x.phase,'done');
assert.throws(()=>c.normalizeRoutineDraft({...base,planned_minutes:1,exercises:[hold]}));
assert.throws(()=>c.normalizeRoutineDraft({...base,exercises:[{...hold,execution_side_mode:'single_side',execution_side:'left'}]}));
assert.throws(()=>c.normalizeRoutineDraft({...base,exercises:[{...hold,execution_side_mode:'alternating'}]}));
const old=c.normalizeRoutineDraft({...base,exercises:[{name:'Old',sets:2,reps:5}]});assert.deepEqual(old.exercises,[{name:'Old',exercise_id:null,sets:2,reps:5}]);assert.ok(c.validRoutineCheckpoint({...cp(c.initialRoutineStep(old)),routine:{...old,id:'qa'}}));
assert.throws(()=>c.normalizeRoutineDraft({...base,mechanic:'TABATA',parameters:{blocks:1},exercises:[hold]}));
const tab=c.normalizeRoutineDraft({...base,mechanic:'TABATA',parameters:{blocks:1},exercises:[{name:'Side plank',exercise_id:'EX098'}]});assert.equal(c.routineKnownSeconds(tab),240);assert.equal(tab.exercises[0].execution_side_mode,undefined);
assert.equal(c.routineSideChoiceValue({...c.routineSideChoice({doseMode:'REPS'},'alternating_per_side'),doseMode:'REPS',duration_seconds:''}),'alternating_per_side');
const pair=c.normalizeRoutineDraft({...base,exercises:[{name:'Reps',sets:2,reps:6,execution_side_mode:'successive',reps_semantics:'per_side',rest_between_sides_seconds:0}]});
let p=c.initialRoutineStep(pair);assert.equal(p.side,'left');p=c.advanceRoutinePhase(pair,p);assert.equal(p.side,'right');assert.equal(p.setNumber,1);p=c.advanceRoutinePhase(pair,p);assert.equal(p.side,'left');assert.equal(p.setNumber,2);
assert.equal(c.routineKnownSeconds({...base,exercises:[{name:'Draft',sets:'3',doseMode:'REPS',duration_seconds:'30',reps:'6'}]}),0);
console.log('PASS routine side scope, duration/rest, side-specific resume, legacy, fixed Tabata');

const distance=c.normalizeRoutineDraft({...base,exercises:[{name:'Déplacement',sets:3,distance_meters:20,execution_side_mode:'successive',distance_semantics:'per_side',rest_between_sides_seconds:5}]});
assert.equal(c.routineKnownSeconds(distance),15);
assert.deepEqual(c.routineExecutionUnits(distance.exercises[0]).map(u=>[u.side,u.distance]),[['left',20],['right',20]]);
let ds=c.initialRoutineStep(distance),volume=0;
while(ds.phase!=='done'){
 if(ds.phase==='work')volume+=distance.exercises[0].distance_meters;
 ds=c.advanceRoutinePhase(distance,ds);
 assert.ok(c.validRoutineCheckpoint({...cp(ds),routine:{...distance,id:'qa'}}));
}
assert.equal(volume,120);
const series=c.normalizeRoutineDraft({...base,exercises:[{name:'L-sit',sets:3,duration_seconds:20,duration_semantics:'total',execution_side_mode:'alternate_sets'}]});
let ls=c.initialRoutineStep(series),seen=[];
while(ls.phase!=='done'){seen.push(ls.side);ls=c.advanceRoutinePhase(series,ls);}
assert.deepEqual(seen,['left','right','left']);assert.equal(c.routineKnownSeconds(series),60);
const fixed=c.normalizeRoutineDraft({...base,planned_minutes:10,mechanic:'TABATA',parameters:{blocks:2},exercises:[{name:'A',tabata_block:1,execution_side_mode:'alternate_sets',duration_semantics:'total'},{name:'B',tabata_block:1},{name:'C',tabata_block:1},{name:'D',tabata_block:2,execution_side_mode:'single_side',execution_side:'right',duration_semantics:'total'}]});
let ft=c.initialRoutineStep(fixed),a=[],d=[],elapsed=0;
while(ft.phase!=='done'){
 if(ft.phase==='work'){if(ft.index===0)a.push(ft.side);if(ft.index===3)d.push(ft.side);assert.equal(ft.remaining,20);}
 else assert.equal(ft.remaining,10);
 assert.ok(c.validRoutineCheckpoint({...cp(ft),routine:{...fixed,id:'qa'}}));
 elapsed+=ft.remaining;ft=c.advanceRoutinePhase(fixed,ft);
}
assert.deepEqual(a,['left','right','left']);assert.deepEqual(d,Array(8).fill('right'));assert.equal(elapsed,480);assert.equal(c.routineKnownSeconds(fixed),480);
assert.ok(c.validRoutineCheckpoint({...cp(ft),routine:{...fixed,id:'qa'}}));
const hiit=c.normalizeRoutineDraft({...base,mechanic:'HIIT',parameters:{rounds:3,work_seconds:40,rest_seconds:20},exercises:[{name:'A',execution_side_mode:'alternate_sets',duration_semantics:'total'}]});
let ht=c.initialRoutineStep(hiit),hs=[];while(ht.phase!=='done'){if(ht.phase==='work')hs.push(ht.side);ht=c.advanceRoutinePhase(hiit,ht);}
assert.deepEqual(hs,['left','right','left']);assert.equal(c.routineKnownSeconds(hiit),180);
assert.throws(()=>c.normalizeRoutineDraft({...base,exercises:[{name:'Bad',sets:2,distance_meters:20,distance_semantics:'per_side',execution_side_mode:'alternating'}]}));
assert.equal(c.validRoutineCheckpoint({...cp({...c.initialRoutineStep(hiit),side:'right'}),routine:{...hiit,id:'qa'}}),null);
console.log('PASS shared main Player units: distance, alternate series, per-movement Tabata passages, HIIT, checkpoint guards');
