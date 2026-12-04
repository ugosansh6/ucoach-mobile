const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const zlib = require('node:zlib');
const babel = require('@babel/core');

const root = path.resolve(__dirname, '..');
const dir = path.join(root, 'docs/qa/mes-routines/reconnaissance-1000');
const previous = path.join(dir, '../exercices-personnels');
const categories = ['PHYSIO', 'MOBILITY', 'CORE', 'CONDITIONING'];
const formats = ['SETS_REPS', 'CIRCUIT', 'HIIT', 'TABATA'];
const quotas = {PHYSIO: 400, MOBILITY: 200, CORE: 150, CONDITIONING: 150, AMBIGU: 100};
const countedFields = ['name', 'categories', 'body_region', 'equipment_id', 'movement_side', 'tracking_mode'];
const text = filename => fs.readFileSync(path.join(dir, filename), 'utf8');
const read = filename => JSON.parse(text(filename));
const lines = filename => text(filename).trimEnd().split('\n').map(JSON.parse);
const write = (filename, body) => fs.writeFileSync(path.join(dir, filename), body);
const writeJson = (filename, value) => write(filename, JSON.stringify(value, null, 2) + '\n');
const writeLines = (filename, values) => write(filename, values.map(value => JSON.stringify(value)).join('\n') + '\n');
const snapshot = () => JSON.parse(zlib.gunzipSync(fs.readFileSync(path.join(dir, 'catalogue-dev.json.gz'))));
const sha = filename => crypto.createHash('sha256').update(fs.readFileSync(filename)).digest('hex');
const normalize = value => String(value ?? '').normalize('NFD').replace(/\p{Diacritic}/gu, '')
  .toLowerCase().replace(/œ/g, 'oe').replace(/[^a-z0-9]+/g, ' ').trim();

function validateSnapshot(raw) {
  for (const [table, size] of Object.entries({sport:360,dedicated:42,equipment:53,equipmentView:52})) {
    assert.equal(raw[table].length, size, table);
    assert.equal(new Set(raw[table].map(row => row.id)).size, size, table + ' unique');
  }
  const equipment = new Set(raw.equipment.map(row => row.id));
  const sport = new Set(raw.sport.map(row => row.id));
  assert.ok(raw.links.every(link => equipment.has(link.equipment_id) && sport.has(link.exercise_id)));
  assert.ok(raw.dedicated.every(row => (!row.equipment_id || equipment.has(row.equipment_id)) &&
    (!row.variant_of || sport.has(row.variant_of))));
  assert.deepEqual(raw.equipment.filter(item => !raw.equipmentView.some(row => row.id === item.id)).map(x => x.id), ['E00']);
}

function sourceLoader(overrides = {}) {
  const cache = new Map();
  function load(filename) {
    const resolved = require.resolve(filename);
    const lookup = path.relative(root, resolved);
    if (Object.hasOwn(overrides, lookup)) return overrides[lookup];
    if (resolved.endsWith('.json')) return require(resolved);
    if (cache.has(resolved)) return cache.get(resolved).exports;
    const module = {exports:{}};
    cache.set(resolved, module);
    const {code} = babel.transformFileSync(resolved, {
      configFile:false, babelrc:false, plugins:['@babel/plugin-transform-modules-commonjs'],
    });
    new Function('module','exports','require',code)(module,module.exports,
      request => load(path.resolve(path.dirname(resolved), request)));
    return module.exports;
  }
  return filename => load(path.join(root, 'src', filename));
}

function sourceDigest() {
  const tracked = [
    'src/services/personalRoutineExerciseAnalysis.js',
    'src/services/routineCatalogue.js',
    'src/services/routineCatalogueService.js',
    'src/services/routineContract.js',
    'src/services/routinePrescriptionProfiles.json',
    'src/services/exerciseService.js',
    'src/services/equipmentService.js',
    'src/utils/composerPickerPresentation.js',
    'src/utils/composerSkillExecution.js',
    'src/utils/exerciseCatalogue.js',
    'src/utils/exerciseNames.js',
    'src/constants/exerciseNamesV6.json',
  ];
  return Object.fromEntries(tracked.map(filename => [filename, sha(path.join(root,filename))]));
}

module.exports={root,dir,previous,categories,formats,quotas,countedFields,text,read,lines,write,writeJson,writeLines,
  snapshot,sha,normalize,validateSnapshot,sourceLoader,sourceDigest};
