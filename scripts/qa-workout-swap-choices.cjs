const assert = require('node:assert/strict');
const fs = require('node:fs');
const { parse } = require('@babel/parser');

const source = fs.readFileSync('src/utils/workoutSwapChoices.js', 'utf8');
const { workoutSwapChoices, workoutSwapUndo, workoutSwapTiming } = new Function(
  source.replaceAll('export function ', 'function ') + '\nreturn { workoutSwapChoices, workoutSwapUndo, workoutSwapTiming };'
)();
const option = (id, available = true) => ({ available, candidate_exercise_id: id });
const item = directions => ({ exercise_id: 'EX1', directions });
assert.deepEqual(workoutSwapChoices(item({ harder: option('EX4'), easier: option('EX3'), equivalent: option('EX2') }), 'EX1'), [
  { direction: 'equivalent', exerciseId: 'EX2', undo: false },
  { direction: 'easier', exerciseId: 'EX3', undo: false },
  { direction: 'harder', exerciseId: 'EX4', undo: false },
]);
assert.deepEqual(workoutSwapChoices(item({ harder: option('EX2'), easier: option('EX2'), equivalent: option('EX2') }), 'EX1'), [
  { direction: 'equivalent', exerciseId: 'EX2', undo: false },
]);
assert.deepEqual(workoutSwapChoices(item({ harder: option('EX2', false), easier: option(null), equivalent: option('EX1') }), 'EX1'), []);
assert.deepEqual(workoutSwapChoices(item({ equivalent: option('EX2') }), 'EX-old'), []);
assert.deepEqual(workoutSwapChoices(null, 'EX1'), []);
assert.equal(workoutSwapUndo({ ...item({}),can_undo: false, undo_exercise_id: 'EX0' }, 'EX1'), null);
assert.equal(workoutSwapUndo({ ...item({}),can_undo: true, undo_exercise_id: 'EX0' }, 'EX-old'), null);
assert.deepEqual(workoutSwapUndo({ ...item({}),can_undo: true, undo_exercise_id: 'EX0' }, 'EX1'),
  { direction: 'equivalent', exerciseId: 'EX0', undo: true });
assert.deepEqual(['CIRCUIT', 'LADDER', 'EMOM'].map(m => workoutSwapTiming(true, m)), ['round', 'step', 'visit']);
assert.equal(workoutSwapTiming(false, 'CIRCUIT'), null);

// Progressive alternatives: preserve recommended candidates, deduplicate results and keep
// the exact direction-specific exclusions even when a duplicate is hidden in the list.
const browse = new Function(source.replaceAll('export function ', 'function ') +
  '\nreturn { workoutSwapBrowseChoices, workoutSwapBrowseDirections, workoutSwapBrowsePrefix };')();
const initial = item({equivalent:option('EX2'),easier:option('EX3'),harder:option(null,false)});
const recommended=workoutSwapChoices(initial,'EX1');
const extra=[
 {direction:'equivalent',exerciseId:'EX4',undo:false,excludedExerciseIds:['EX1','EX2']},
 {direction:'easier',exerciseId:'EX4',undo:false,excludedExerciseIds:['EX1','EX3']},
 {direction:'easier',exerciseId:'EX5',undo:false,excludedExerciseIds:['EX1','EX3','EX4']},
 {direction:'equivalent',exerciseId:'EX3',undo:false,excludedExerciseIds:['EX1','EX2','EX4']},
];
assert.deepEqual(browse.workoutSwapBrowseChoices(recommended,extra).map(x=>x.exerciseId),['EX4','EX5']);
assert.deepEqual(browse.workoutSwapBrowseChoices(recommended,extra,'easier').map(x=>x.exerciseId),['EX5']);
assert.deepEqual(browse.workoutSwapBrowseDirections(initial,'EX1'),['equivalent','easier']);
assert.deepEqual(browse.workoutSwapBrowseDirections(initial,'EX1',['equivalent']),['easier']);
assert.deepEqual(browse.workoutSwapBrowseDirections(initial,'EX1',[],'harder'),[]);
assert.deepEqual(browse.workoutSwapBrowseDirections(initial,'wrong'),[]);
assert.deepEqual(browse.workoutSwapBrowsePrefix(initial,'equivalent',extra),['EX2','EX1','EX4','EX3']);
assert.deepEqual(browse.workoutSwapBrowsePrefix(initial,'easier',extra),['EX3','EX1','EX4','EX5']);
const sheet=fs.readFileSync('src/components/workout/WorkoutSwapSheet.js','utf8');
assert.match(sheet,/onPress=\{\(\) => openDetail\(choice.exerciseId, choice\)\}/);
assert.match(sheet,/onPress=\{\(\) => select\(choice\)\}/);
assert.match(sheet,/<ExerciseDetail embedded/);
assert.match(sheet,/request.current !== token \|\| !sameContext\(snapshot\)/);
assert.match(sheet,/detailRequest.current === token && sameContext\(snapshot\)/);
parse(sheet,{sourceType:'module',plugins:['jsx']});
const detail=fs.readFileSync('src/components/exercises/ExerciseDetail.js','utf8');
assert.match(detail,/return embedded \? \(visible \? content : null\)/);
parse(detail,{sourceType:'module',plugins:['jsx']});

for (const path of ['src/components/workout/SessionOverviewSheet.js', 'src/components/workout/EnvironmentSwapOverlay.js', 'app/workout/session-arena-core.js']) {
  const component = fs.readFileSync(path, 'utf8');
  assert.match(component, /<WorkoutSwapSheet[\s\S]*onSelect=\{applySwap\}/);
  assert.match(component, /expectedExerciseId: choice.exerciseId/);
  assert.match(component, /excludedExerciseIds: choice.excludedExerciseIds/);
  parse(component, { sourceType: 'module', plugins: ['jsx'] });
}
parse(fs.readFileSync('src/components/workout/WorkoutSwapSheet.js', 'utf8'), { sourceType: 'module', plugins: ['jsx'] });

const service = fs.readFileSync('src/services/workoutService.js', 'utf8');
const action = service.slice(service.indexOf('export async function swapWorkoutExercise('), service.indexOf('export async function getWorkoutFormatOptions('));
const loadAction = new Function('supabase', action.replace('export ', '') + '\nreturn swapWorkoutExercise;');
const selection = { sessionId: 's', sessionExerciseId: 'a', currentExerciseId: 'EX1', expectedExerciseId: 'EX2', direction: 'easier' };

async function verifyRequests() {
  const calls = [];
  const stub = result => loadAction({ functions: { invoke: async (name, args) => { calls.push({ name, ...args }); return result; } } });
  await stub({ data: { new_exercise_id: 'EX2', substitute: { id: 'EX2' } } })(selection);
  assert.equal(calls[0].name, 'generate-workout');
  assert.deepEqual(calls[0].body, {
    session_id: 's', session_exercise_id: 'a', current_exercise_id: 'EX1', expected_exercise_id: 'EX2',
    direction: 'easier', adaptation_reason: 'too_hard', undo: false, excluded_exercise_ids: [],
  });
  await assert.rejects(stub({ error: { context: { json: async () => ({ code: 'SWAP_CANDIDATE_CHANGED', error: 'Changed' }) } } })(selection),
    { code: 'SWAP_CANDIDATE_CHANGED' });
  assert.equal(calls.length, 2);
  await assert.rejects(stub({ data: { new_exercise_id: 'EX3', substitute: { id: 'EX3' } } })(selection), /ne correspond pas/);
  assert.equal(calls.length, 3);
  console.log('PASS selected Swap IDs, ordering, one/no choice, duplicates, Undo, delay, conflict, and shared UI');
}

async function verifyProgressiveRequests() {
  const start=service.indexOf('export async function getNextWorkoutSwapAlternative(');
  const end=service.indexOf('export async function swapWorkoutExercise(',start);
  const load=new Function('supabase',service.slice(start,end).replace('export async','async')+'\nreturn getNextWorkoutSwapAlternative;');
  const args={sessionExerciseId:'station',currentExerciseId:'EX1',direction:'equivalent',excludedExerciseIds:['EX2']};
  const data={status:'AVAILABLE',exercise_id:'EX1',session_exercise_id:'station',direction:'equivalent',candidate_exercise_id:'EX4',excluded_exercise_ids:['EX1','EX2']};
  const calls=[];
  const stub=value=>load({rpc:async(name,params)=>{calls.push({name,params});return {data:value};}});
  const choice=await stub(data)(args);
  assert.deepEqual(choice,{direction:'equivalent',exerciseId:'EX4',undo:false,excludedExerciseIds:['EX1','EX2']});
  assert.deepEqual(calls[0],{name:'next_workout_swap_alternative_v1',params:{p_session_exercise_id:'station',p_current_exercise_id:'EX1',p_direction:'equivalent',p_excluded_exercise_ids:['EX2']}});
  assert.equal(await stub({status:'NO_SAFE_SWAP'})(args),null);
  for(const stale of [{...data,candidate_exercise_id:'EX2'},{...data,excluded_exercise_ids:[]},{...data,exercise_id:'EX9'},{...data,direction:'harder'},{...data,session_exercise_id:'old'},{status:'SWAP_CANDIDATE_CHANGED'}]) {
    await assert.rejects(stub(stale)(args),{code:'SWAP_CANDIDATE_CHANGED'});
  }
  let sent;
  const apply=loadAction({functions:{invoke:async(name,request)=>{sent=request.body;return {data:{new_exercise_id:'EX4',substitute:{id:'EX4'}}};}}});
  await apply({...selection,expectedExerciseId:choice.exerciseId,direction:choice.direction,excludedExerciseIds:choice.excludedExerciseIds});
  assert.deepEqual(sent.excluded_exercise_ids,['EX1','EX2']);
  assert.equal(sent.expected_exercise_id,'EX4');
  console.log('PASS progressive alternatives, deduplication, directional search, stale responses, exact exclusions, and shared details');
}
Promise.all([verifyRequests(),verifyProgressiveRequests()]).catch(error => { console.error(error); process.exitCode = 1; });
