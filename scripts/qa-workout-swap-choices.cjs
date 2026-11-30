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

for (const path of ['src/components/workout/SessionOverviewSheet.js', 'src/components/workout/EnvironmentSwapOverlay.js', 'app/workout/session-arena-core.js']) {
  const component = fs.readFileSync(path, 'utf8');
  assert.match(component, /<WorkoutSwapSheet[\s\S]*onSelect=\{applySwap\}/);
  assert.match(component, /expectedExerciseId: choice.exerciseId/);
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

verifyRequests().catch(error => { console.error(error); process.exitCode = 1; });
