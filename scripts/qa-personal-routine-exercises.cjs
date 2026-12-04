const assert = require('node:assert/strict');
const fs = require('node:fs');
const load = path => fs.readFileSync(path,'utf8').replace(/^import[^\n]*\n/gm,'').replace(/export /g,'');
const contract = new Function(
  load('src/utils/composerSkillExecution.js') + '\n' +
  load('src/services/routineContract.js') +
  ';return {normalizeRoutineDraft,normalizePersonalExerciseTraits,validRoutineCheckpoint,localRoutineDate,initialRoutineStep,routineSideChoice};'
)();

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
console.log('PASS personal exercise traits, legacy compatibility, snapshot, and checkpoint');
