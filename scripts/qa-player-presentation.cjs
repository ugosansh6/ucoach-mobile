const assert = require('node:assert/strict');
const fs = require('node:fs');
const parser = require('@babel/parser');

const completion = fs.readFileSync('app/workout/completion-v3.js', 'utf8');
const theme = fs.readFileSync('src/constants/uxTheme.js', 'utf8');
const { ugerodThemes } = new Function(theme.replaceAll('export ', '') + '\nreturn { ugerodThemes };')();

function luminance(color) {
  const values = color.slice(1).match(/../g).map((hex) => {
    const channel = Number.parseInt(hex, 16) / 255;
    return channel <= 0.04045 ? channel / 12.92 : ((channel + 0.055) / 1.055) ** 2.4;
  });
  return 0.2126 * values[0] + 0.7152 * values[1] + 0.0722 * values[2];
}

function contrast(first, second) {
  const levels = [luminance(first), luminance(second)].sort((a, b) => b - a);
  return (levels[0] + 0.05) / (levels[1] + 0.05);
}

for (const { mode, colors } of Object.values(ugerodThemes)) {
  assert.equal(colors.accent, '#646F5E');
  assert.equal(colors.secondaryAccent, '#FF6B19');
  for (const [front, back] of [
    ['textOnEffort', 'secondaryAccent'], ['textOnAccent', 'accent'],
    ['text', 'background'], ['text', 'surface'], ['text', 'equipmentSelected'],
    ['textSecondary', 'background'], ['textSecondary', 'surface'],
  ]) assert.ok(contrast(colors[front], colors[back]) >= 4.5, `${mode}: ${front} / ${back}`);
}

const nodes = parser.parse(completion, { sourceType: 'module', plugins: ['jsx'] }).program.body;
function declaration(name) {
  const node = nodes.find((item) => item.id?.name === name || item.declarations?.some((part) => part.id.name === name));
  assert.ok(node, name);
  return completion.slice(node.start, node.end);
}

const presentation = new Function('executionFeedbackKind',
  ['DIFFICULTY_OPTIONS', 'FEELING_OPTIONS', 'NOR004_FIELDS', 'exerciseKey', 'knownMetric', 'missingMetricFields', 'sessionElapsedLabel']
    .map(declaration).join('\n') + '\nreturn { DIFFICULTY_OPTIONS, FEELING_OPTIONS, missingMetricFields, sessionElapsedLabel };',
)((exercise) => exercise.status);
for (const scale of [presentation.DIFFICULTY_OPTIONS, presentation.FEELING_OPTIONS]) {
  assert.deepEqual(scale.map(({ value }) => value), [2, 4, 6, 8, 10]);
  assert.ok(scale.every(({ icon }) => icon));
}
assert.deepEqual(presentation.missingMetricFields({ id: 'EX155', status: 'pending' }, {}), []);
assert.deepEqual(presentation.missingMetricFields({ id: 'EX155', status: 'not_completed' }, {}), []);
assert.deepEqual(presentation.missingMetricFields({ id: 'EX155', status: 'completed', distanceMeters: 12 }, {}), []);
assert.deepEqual(presentation.missingMetricFields({ id: 'EX155', status: 'partial' }, {}), ['distance']);
assert.deepEqual(presentation.missingMetricFields({ id: 'EX152', status: 'adapted', repsCompleted: 3, durationSeconds: 11,
  performanceActualJson: { box_height_cm: 40 } }, {}), []);
assert.equal(presentation.sessionElapsedLabel(undefined), null);
assert.equal(presentation.sessionElapsedLabel(new Date(Date.now() + 5000).toISOString()), null);
assert.match(completion, /Tes réponses m’aident à adapter tes prochaines séances à ton niveau et à ta récupération\./);
console.log('PASS Player palette, contraste des actions et textes des deux thèmes, ressentis et données conditionnelles');

const service = fs.readFileSync('src/services/workoutService.js', 'utf8');
const start = service.indexOf('  const { data, error } =\n    await supabase.rpc(\n      \'complete_workout_session_v2\'');
const end = service.indexOf('\n}', start);
assert.ok(start > 0 && end > start);
const savePhase = new Function('supabase', 'sessionId', 'rpe', 'formAfter', 'notes', 'results', 'protocolOutcome', 'onRecorded', 'console',
  'return (async () => {\n' + service.slice(start, end) + '\n})();');

async function persistence() {
  const rpc = 'complete_workout_session_v2';
  for (const status of ['COMPLETED', 'ALREADY_COMPLETED', 'ALREADY_COMPLETED_INCONSISTENT', null]) {
    const events = [];
    const supabase = { async rpc(name, payload) {
      events.push(name);
      if (name === rpc) {
        assert.equal(payload.p_global_rpe, 8);
        assert.equal(payload.p_post_workout_feeling, 4);
        return { data: { status } };
      }
      if (name === 'run_capability_live_session') throw new Error('Analyse indisponible (test)');
      return { data: { status: 'OK' } };
    } };
    const run = savePhase(supabase, 'qa-session', 8, 4, '', [], { failed_stage: 2 },
      () => events.push('recorded'), { warn() {} });
    if (status === 'COMPLETED' || status === 'ALREADY_COMPLETED') {
      const result = await run;
      assert.deepEqual(events, [rpc, 'recorded', 'run_capability_live_session', 'apply_session_protocol_observation', 'd_finalize_weekly_session']);
      assert.equal(result.analysis_after_commit_results.capability.status, 'ERROR');
    } else {
      await assert.rejects(run, /n’a pas été confirmé/);
      assert.deepEqual(events, [rpc]);
    }
  }
  console.log('PASS Clôture confirmée, retour idempotent, état incohérent refusé et analyse isolée après sauvegarde');
}

persistence().catch((error) => { console.error(error); process.exitCode = 1; });
