#!/usr/bin/env node
'use strict';
// Exercise the real check-in selector with a stub for the native WebGL host.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const babel = require('@babel/core');
const React = require('react');
const Module = require('node:module');
const nativeRequire = Module._load;
Module._load = function loadReact(request, ...args) {
  return request === 'react' ? React : nativeRequire.call(this, request, ...args);
};
const { act, create } = require(process.env.UGEROD_QA_RENDERER_PATH || 'react-test-renderer');
Module._load = nativeRequire;
global.IS_REACT_ACT_ENVIRONMENT = true;

function evaluate(file, requireDependency) {
  const { code } = babel.transformSync(fs.readFileSync(file, 'utf8'), {
    filename: file,
    babelrc: false,
    configFile: false,
    presets: [['@babel/preset-react', { runtime: 'automatic' }]],
    plugins: ['@babel/plugin-transform-modules-commonjs'],
  });
  const result = { exports: {} };
  new Function('module', 'exports', 'require', code)(result, result.exports, requireDependency);
  return result.exports;
}

const preferences = evaluate('src/utils/composerPreferences.js', require);
const details = evaluate('src/utils/exerciseDetailMuscles.js', require);
const Viewer = (props) => React.createElement('Viewer', props);
const Selector = evaluate('src/workout/ComposerMuscleSelector.js', (dependency) => {
  if (dependency === 'react-native') return { Pressable: 'Pressable', Text: 'Text', View: 'View' };
  if (dependency.endsWith('CatalogueMuscleMap')) return Viewer;
  if (dependency.endsWith('AthleticMuscleMap')) return () => null;
  if (dependency.endsWith('composerPreferences')) return preferences;
  if (dependency.endsWith('exerciseDetailMuscles')) return details;
  return require(dependency);
}).default;

async function verify(character, isDark) {
  let selected = [];
  let root;
  function Checkin({ readOnly = false }) {
    const [regions, setRegions] = React.useState(selected);
    return React.createElement(Selector, {
      values: regions, onChange: (value) => { selected = value; setRegions(value); },
      regionToggle: preferences.toggleDailyRegion, showExtendedMuscles: true,
      use3D: true, stacked: true, isDark, character, readOnly, colors: {}, fontFamilies: {},
    });
  }
  await act(async () => { root = create(React.createElement(Checkin)); });
  const viewer = () => root.root.findByType(Viewer).props;
  for (const id of ['M17', 'M02', 'M18', 'M11']) {
    await act(async () => viewer().onMusclePress(id));
  }
  assert.deepEqual(selected, ['Upper', 'Back', 'Lower', 'Core']);
  for (const id of ['M17', 'M02', 'M18', 'M19', 'M11']) {
    assert.ok(viewer().primary.some((muscle) => muscle.id === id), id);
  }
  assert.equal(viewer().character, character);
  assert.equal(viewer().training, true);
  const option = (text) => root.root.findAllByType('Pressable')
    .find((button) => button.findAllByType('Text').some((label) => label.children.includes(text)));
  await act(async () => option('Corps entier').props.onPress());
  assert.deepEqual(selected, ['Full Body']);
  await act(async () => viewer().onMusclePress('M11'));
  assert.deepEqual(selected, ['Core']);
  await act(async () => option('UGEROD choisit').props.onPress());
  assert.deepEqual(selected, []);
  assert.equal(viewer().primary.length, 0);
  await act(async () => root.update(React.createElement(Checkin, { readOnly: true })));
  assert.equal(viewer().onMusclePress, undefined);
  await act(async () => root.unmount());
}

async function verifyTransport() {
  const calls = [];
  let unavailable = false;
  const service = evaluate('src/services/workoutGenerationService.js', (dependency) => {
    if (dependency.endsWith('composerPreferences')) return preferences;
    if (dependency.endsWith('/supabase')) return { supabase: { functions: {
      invoke: async (name, { body }) => {
        calls.push({ name, body });
        const result = unavailable
          ? { status: 'NOT_READY', code: 'DAILY_MULTI_REGION_COVERAGE_UNAVAILABLE', missing_regions: ['Back'] }
          : { status: 'generated', session_id: 'session' };
        return name === 'coach-handler' ? result : { ok: true, result };
      },
    } } };
    if (dependency.endsWith('supabaseAuthRetry')) return { runSupabaseRequestWithAuthRetry: (fn) => fn() };
    if (dependency.endsWith('workoutService')) return { reloadWorkoutSession: async ({ preparationSnapshot }) => ({ preparationSnapshot }) };
    if (dependency.endsWith('goalsService')) return { getCurrentPrimaryGoal: async () => ({ name: 'General Fitness' }) };
    return {};
  });
  for (const environmentCode of ['HOME', 'BOX', 'GYM', 'OUTDOOR']) {
    await service.generateWorkoutSession({
      ...preferences.dailyRegionPatch(['Core', 'Back', 'Upper']),
      environmentCode, equipment: [], runningAllowed: false,
    }, { replaceSessionId: 'old-session' });
    const { name, body } = calls.at(-1);
    if (['HOME', 'BOX'].includes(environmentCode)) {
      assert.equal(name, 'coach-handler');
      assert.deepEqual(body.preferred_regions, ['Upper', 'Back', 'Core']);
      assert.equal(body.target_region, null);
      assert.equal(body.replace_session_id, 'old-session');
    } else {
      assert.equal(name, 'environment-session-handler');
      assert.deepEqual(body.params.p_preferred_regions, ['Upper', 'Back', 'Core']);
      assert.equal(body.params.p_target_region, null);
      assert.equal(body.params.p_running_allowed, false);
      assert.equal(body.params.p_replace_session_id, 'old-session');
    }
  }
  unavailable = true;
  await assert.rejects(() => service.generateWorkoutSession({
    ...preferences.dailyRegionPatch(['Upper', 'Back']), environmentCode: 'HOME',
  }), /Zones à couvrir · Dos/);
}

(async () => {
  for (const character of ['male', 'female']) {
    for (const isDark of [false, true]) await verify(character, isDark);
  }
  await verifyTransport();
  console.log('PASS actual preparation controls, 3D selection callback, exclusive choices and authored read-only mode');
})().catch((error) => { console.error(error); process.exitCode = 1; });
