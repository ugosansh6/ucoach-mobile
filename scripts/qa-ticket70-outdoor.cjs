#!/usr/bin/env node
'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const babel = require('@babel/core');
const React = require('react');

function load(file, dependencies = {}) {
  const { code } = babel.transformSync(fs.readFileSync(file, 'utf8'), {
    filename: file,
    babelrc: false,
    configFile: false,
    plugins: ['@babel/plugin-transform-react-jsx', '@babel/plugin-transform-modules-commonjs'],
  });
  const result = { exports: {} };
  const requireDependency = (name) => {
    assert.ok(Object.hasOwn(dependencies, name), 'Unexpected dependency ' + name);
    return dependencies[name];
  };
  new Function('module', 'exports', 'require', 'React', code)(
    result, result.exports, requireDependency, React);
  return result.exports;
}

const places = load('src/constants/outdoorContext.js');
const outdoor = load('src/utils/composerOutdoor.js', { '../constants/outdoorContext': places });
const frame = load('src/utils/composerFrame.js', { '../constants/outdoorContext': places });
const typography = load('src/constants/typography.js');
const { ugerodThemes } = load('src/constants/uxTheme.js');
const reactNative = {
  Modal: 'dialog', View: 'div', Text: 'span', ScrollView: 'div',
  Pressable: 'button', Switch: 'input', StyleSheet: { create: (styles) => styles, absoluteFill: {} },
};
const placeLabels = [
  'Ville', 'Parc', 'Piste d’athlétisme', 'Forêt', 'Montagne', 'Plage', 'Street workout', 'Autre',
];
assert.deepEqual(places.selectableOutdoorPlaces().map(({ label }) => label), placeLabels);
assert.equal(outdoor.composerOutdoorContext().running_allowed, true);
assert.equal(outdoor.composerOutdoorContext({}, null).running_allowed, true);
const existing = {
  place_code: 'PARK', surface_code: 'ROAD', running_allowed: false,
  reliable_distance: true, calibration_opportunity: true,
};
assert.deepEqual(outdoor.composerOutdoorContext({}, existing), existing);
assert.equal(outdoor.composerOutdoorContext({ outdoorPlaceCode: 'BEACH', surfaceCode: 'ROAD' }, existing).surface_code, 'SAND');
assert.equal(frame.frameOutdoorSummary(existing), 'Parc · Sol dur / bitume · Sans course');

function treeNodes(node) {
  if (!React.isValidElement(node)) return [];
  if (typeof node.type === 'function') return treeNodes(node.type(node.props));
  return [node, ...React.Children.toArray(node.props.children).flatMap(treeNodes)];
}

for (const { colors } of Object.values(ugerodThemes)) {
  let draft;
  let committed;
  let closed = false;
  const { default: Sheet } = load('src/components/creation/OutdoorContextSheet.js', {
    react: {
      useState: (initialize) => {
        draft ??= initialize();
        return [draft, (next) => { draft = typeof next === 'function' ? next(draft) : next; }];
      },
    },
    '@expo/vector-icons': { Ionicons: 'i' },
    'react-native': reactNative,
    '../../constants/outdoorContext': places,
    '../../constants/typography': typography,
    '../../contexts/UgerodThemeContext': { useUgerodTheme: () => ({ colors }) },
    '../../utils/composerOutdoor': outdoor,
    '../../utils/composerFrame': frame,
    './CreationProgressive': {
      CreationActionButton: ({ title, onPress, disabled, primary }) =>
        React.createElement('button', { disabled, onClick: onPress, 'data-primary': primary }, title),
    },
  });
  const render = (value) => Sheet({
    value, onConfirm: (result) => { committed = result; }, onClose: () => { closed = true; },
  });
  const nodes = (value) => treeNodes(render(value));
  const select = (label) => {
    const node = nodes(existing).find(({ props }) => props.accessibilityRole === 'radio' &&
      treeNodes(props.children[0])[0].props.children === label);
    assert.ok(node, label);
    node.props.onPress();
  };
  const validation = () => nodes(existing).find(({ props }) => props.children === 'Valider mon environnement');

  const empty = render(undefined);
  assert.equal(validation().props.disabled, true);
  assert.equal(treeNodes(empty).filter(({ props }) => props.accessibilityRole === 'radio').length, 8);
  assert.equal(treeNodes(empty).find(({ type }) => type === 'input').props.value, true);
  assert.ok(treeNodes(empty).some(({ props }) => props.children === 'Conditions d’entraînement'));
  draft = undefined;
  const restored = nodes(existing);
  const control = restored.find(({ type }) => type === 'input');
  assert.equal(control.props.value, false);
  assert.equal(control.props.accessibilityLabel, 'Course à pied possible');
  assert.equal(control.props.accessibilityHint, 'Le lieu permet de courir librement.');
  assert.equal(validation().props.disabled, false);
  assert.ok(restored.some(({ props }) => props.children === 'Sur quel terrain ?'));
  const selectedRadio = restored.find(({ props }) => props.accessibilityState?.checked);
  assert.equal(selectedRadio.props.style({ pressed: false })[1].backgroundColor, colors.equipmentSelected);
  assert.equal(selectedRadio.props.children[0].props.style[0].fontFamily, typography.fontFamilies.semiBold);
  assert.equal(selectedRadio.props.children[0].props.style[0].fontSize, 15);
  assert.equal(selectedRadio.props.children[1].props.color, colors.secondaryAccent);

  select('Piste d’athlétisme');
  assert.equal(draft.surface_code, 'TRACK');
  assert.equal(nodes(existing).some(({ props }) => props.children === 'Sur quel terrain ?'), false);
  select('Plage');
  assert.equal(draft.surface_code, 'SAND');
  select('Forêt');
  assert.equal(validation().props.disabled, true);
  select('Sentier / irrégulier');
  assert.equal(validation().props.disabled, false);
  assert.equal(draft.running_allowed, false);
  nodes(existing).find(({ type }) => type === 'input').props.onValueChange(true);

  // The host updates the check-in only on confirmation.
  assert.equal(committed, undefined);
  nodes(existing).find(({ props }) => props.accessibilityLabel === 'Fermer').props.onPress();
  assert.equal(closed, true);
  assert.equal(committed, undefined);
  assert.equal(existing.running_allowed, false);

  draft = undefined;
  validation().props.onClick();
  assert.deepEqual(committed, existing);
  assert.ok(nodes(existing).some(({ props }) => props.accessibilityRole === 'header' &&
    React.Children.toArray(props.children).includes('ENTRAÎNEMENT EXTÉRIEUR')));
  assert.equal(colors.accent, '#646F5E');
  assert.equal(colors.secondaryAccent, '#FF6B19');
}

assert.equal(ugerodThemes.light.colors.equipmentNeutral, '#F1F1F1');
assert.equal(ugerodThemes.light.colors.equipmentSelected, '#E5EDDE');
for (const screen of ['PreparationCheckinV4', 'WeekComposerV7']) {
  const source = fs.readFileSync('src/workout/' + screen + '.js', 'utf8');
  assert.match(source, /<OutdoorContextSheet /);
  assert.equal((source.match(/<OutdoorContextSheet /g) ?? []).length, 1);
}
const service = fs.readFileSync('src/services/composerService.js', 'utf8');
assert.match(service, /environmentCode === 'OUTDOOR' && outdoorContext\?\.running_allowed === false/);
assert.match(service, /query\.not\('id', 'in',/);

const migrationPath = fs.readdirSync('supabase/migrations')
  .find((file) => file.endsWith('_ticket70_outdoor_running_constraint.sql'));
assert.ok(migrationPath);
const migration = fs.readFileSync('supabase/migrations/' + migrationPath, 'utf8');
const sqlIds = migration.match(/select array\[([^\]]+)\]::text\[\]/)[1].match(/EX\d+/g);
assert.deepEqual(outdoor.OUTDOOR_RUNNING_EXERCISE_IDS, sqlIds, 'Composer and PostgreSQL use the same classification');
assert.match(migration, /c2_candidate_pool_pre_p1b/);
assert.match(migration, /create trigger ticket70_guard_outdoor_running_session/);
assert.match(migration, /create trigger ticket70_guard_outdoor_running_exercise/);
console.log('PASS Outdoor context interaction in both themes, theme tokens, catalogue exclusion and SQL contract');
