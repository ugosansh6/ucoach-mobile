const assert = require('node:assert/strict');
const fs = require('node:fs');
const load = path => fs.readFileSync(path,'utf8').replace(/^import[^\n]*\n/gm,'').replace(/export /g,'');
const contract = new Function('profiles',
  load('src/utils/composerSkillExecution.js') + '\n' +
  load('src/services/routineContract.js') + '\n' +
  load('src/services/routineCatalogue.js') + '\n' +
  load('src/components/routines/routinePickerSelection.js') +
  ';return {normalizeRoutineDraft,normalizePersonalExerciseTraits,validRoutineCheckpoint,localRoutineDate,initialRoutineStep,routineSideChoice,personalRoutineOccurrence,editSetDefaults,advanceRoutinePhase,routineKnownSeconds,consumeRoutineSeconds,routineStepReps,adaptRoutineExerciseFormat,initialRoutineSelection,toggleRoutineSelection,applyRoutineSelection};'
)(require('../src/services/routinePrescriptionProfiles.json'));

const snapshot = {
  id:'00000000-0000-0000-0000-000000000801',categories:['CORE'],
  tracking_mode:'time',movement_side:'unilateral',instructions:'Mes consignes.',
};
const occurrence = {
  name:'Maintien personnel',exercise_id:null,personal_exercise:snapshot,sets:2,duration_seconds:20,
  execution_side_mode:'successive',duration_semantics:'per_side',rest_between_sides_seconds:5,set_recovery_seconds:10,
};
const legacy = {name:'Libre historique',exercise_id:null,sets:1,reps:5};
const official = {name:'Planche',exercise_id:'EX095',sets:1,duration_seconds:15};
const draft = {name:'Routine mixte',category:'CORE',planned_minutes:10,exercises:[occurrence,legacy,official]};
const result = contract.normalizeRoutineDraft(draft);
assert.deepEqual(result.exercises[0].personal_exercise,snapshot);
assert.deepEqual(result.exercises.slice(1),[legacy,official]);
assert.deepEqual(result.set_recovery.exercises,result.exercises);
const now = new Date();
const checkpoint = {version:2,local_date:contract.localRoutineDate(now),routine:{...result,id:'fixture'},step:contract.initialRoutineStep(result)};
assert.deepEqual(contract.validRoutineCheckpoint(JSON.parse(JSON.stringify(checkpoint)),now).routine.exercises,result.exercises);

assert.deepEqual(contract.normalizePersonalExerciseTraits({}),{categories:[],tracking_mode:null,movement_side:null});
assert.throws(() => contract.normalizePersonalExerciseTraits({categories:['PHYSIO','CORE']}),/Kiné/);
assert.throws(() => contract.normalizeRoutineDraft({...draft,category:'PHYSIO'}),/autre catégorie/);
assert.throws(() => contract.normalizeRoutineDraft({...draft,exercises:[{...occurrence,exercise_id:'EX095'}]}),/Référence/);
assert.throws(() => contract.normalizeRoutineDraft({...draft,exercises:[{...occurrence,execution_side_mode:null}]}),/côté/);
assert.throws(() => contract.normalizeRoutineDraft({...draft,exercises:[{...occurrence,doseMode:'REPS',reps:8}]}),/unité/);
const missingUnit = {...occurrence,doseMode:'',personal_exercise:{...snapshot,tracking_mode:null,movement_side:null}};
assert.throws(() => contract.normalizeRoutineDraft({...draft,exercises:[missingUnit]}),/unité/);
const distance = {...occurrence,personal_exercise:{...snapshot,tracking_mode:'distance'}};
assert.throws(() => contract.normalizeRoutineDraft({...draft,mechanic:'TABATA',parameters:{blocks:1},exercises:[distance]}),/distance/);
const routineParameters={default_sets:'3',default_reps:'12',default_set_rest_seconds:'45'};
const incomplete=contract.personalRoutineOccurrence({id:snapshot.id,name:'Création manuelle'},{mechanic:'SETS_REPS',parameters:routineParameters});
assert.equal(incomplete.doseMode,'');
assert.equal(incomplete.sets,'3');
assert.equal(incomplete.reps,undefined);
assert.deepEqual(incomplete.personal_exercise,{id:snapshot.id,categories:[],tracking_mode:null,movement_side:null,instructions:null});
const configured=contract.editSetDefaults(incomplete,{doseMode:'REPS'},routineParameters);
assert.equal(configured.reps,'12');
assert.equal(contract.normalizeRoutineDraft({...draft,parameters:routineParameters,exercises:[configured]}).exercises[0].reps,12);
assert.equal(contract.personalRoutineOccurrence({id:snapshot.id,name:'Saisie',original_description:'  Repère exact.  '},{mechanic:'HIIT'}).personal_exercise.instructions,'  Repère exact.  ');
console.log('PASS personal exercise traits, legacy compatibility, snapshot, and checkpoint');

const specifications = [
  {
    mechanic:'SETS_REPS',parameters:{},
    personal:occurrence,other:official,
    sides:['left','right','left','right'],total:115,
  },
  {
    mechanic:'CIRCUIT',parameters:{rounds:2,rest_seconds:15},
    personal:{...distance,sets:1,distance_meters:32,distance_semantics:'per_side',rest_between_sides_seconds:5},
    other:{...official,sets:1},sides:['left','right','left','right'],total:55,
  },
  {
    mechanic:'HIIT',parameters:{rounds:2,work_seconds:21,rest_seconds:10},
    personal:{...occurrence,execution_side_mode:'split_interval',duration_semantics:'total',rest_between_sides_seconds:undefined},
    other:official,sides:['left','right','left','right'],total:124,
  },
  {
    mechanic:'TABATA',parameters:{blocks:1},
    personal:{...occurrence,execution_side_mode:'alternate_sets',duration_semantics:'total',tabata_block:1},
    other:{...official,tabata_block:1},sides:['left','right','left','right'],total:240,
  },
];
for (const {mechanic,parameters,personal,other,sides,total} of specifications) {
  const saved=contract.normalizeRoutineDraft({...draft,mechanic,parameters,exercises:[personal,other]});
  assert.equal(contract.routineKnownSeconds(saved),total,mechanic);
  assert.equal(saved.exercises[0].exercise_id,null);
  assert.equal(saved.exercises[1].exercise_id,'EX095');
  const actual=[];
  let counted=0;
  let step=contract.initialRoutineStep(saved);
  for(let phase=0;step.phase!=='done';phase++){
    assert.ok(phase<40);
    counted+=step.remaining??0;
    if(step.phase==='work'&&step.index===0)actual.push(step.side);
    const cp={...checkpoint,routine:{...saved,id:'fixture'},step};
    assert.equal(contract.validRoutineCheckpoint(JSON.parse(JSON.stringify(cp)),now).step.side,step.side);
    step=contract.advanceRoutinePhase(saved,step);
  }
  assert.deepEqual(actual,sides,mechanic);
  assert.equal(counted,total,mechanic);
  assert.equal(contract.validRoutineCheckpoint({...checkpoint,routine:{...saved,id:'fixture'},step},now).step.phase,'done');
}
const oddSplit=contract.normalizeRoutineDraft({...draft,mechanic:'HIIT',parameters:{rounds:1,work_seconds:21,rest_seconds:0},exercises:[specifications[2].personal]});
let split=contract.initialRoutineStep(oddSplit);
assert.deepEqual([split.side,split.remaining],['left',10]);
split=contract.consumeRoutineSeconds(oddSplit,split,10);
assert.deepEqual([split.side,split.remaining],['right',11]);
assert.equal(contract.consumeRoutineSeconds(oddSplit,split,11).phase,'done');
const repsAlternating={...occurrence,personal_exercise:{...snapshot,tracking_mode:'reps',movement_side:'alternating'},
  doseMode:'REPS',reps:7,execution_side_mode:'alternating',reps_semantics:'per_side'};
assert.equal(contract.routineStepReps(contract.normalizeRoutineDraft({...draft,exercises:[repsAlternating]}).exercises[0]),14);
const switched=contract.adaptRoutineExerciseFormat(configured,'SETS_REPS','HIIT');
assert.equal(switched.doseMode,'TIME');
const restored=contract.adaptRoutineExerciseFormat(switched,'HIIT','SETS_REPS');
assert.equal(restored.doseMode,'REPS');
assert.equal(restored.reps,'12');
assert.equal(contract.adaptRoutineExerciseFormat(distance,'SETS_REPS','TABATA').interval_allowed,false);
assert.equal(contract.adaptRoutineExerciseFormat({...incomplete,doseMode:'TIME'},'HIIT','CIRCUIT').doseMode,'');
const full={...draft,mechanic:'TABATA',parameters:{blocks:1},exercises:Array(8).fill({...occurrence,tabata_block:1})};
const selection=contract.initialRoutineSelection(full.exercises);
assert.equal(selection[0].id,snapshot.id);
const another={id:'00000000-0000-0000-0000-000000000802',name:'Autre'};
assert.throws(()=>contract.applyRoutineSelection(full,contract.toggleRoutineSelection(selection,selection,another),
  contract.personalRoutineOccurrence,()=>1),/créneaux Tabata/);
const remaining=selection.slice(0,7);
assert.equal(contract.applyRoutineSelection(full,contract.toggleRoutineSelection(remaining,selection,another),
  contract.personalRoutineOccurrence,()=>1).length,8);
console.log('PASS personal Player: 4 mixed formats, transitions, sides, duration, capacity and resume');
