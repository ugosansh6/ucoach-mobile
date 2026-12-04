const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');

const qa = path.resolve(__dirname, '../..');
const {normalize, snapshot, sha, validateSnapshot} = require(
  path.resolve(qa, '../../../scripts/qa-routine-recognition-common.cjs'),
);
const historical = path.join(qa, 'reconnaissance-1000');
const wave1 = path.join(qa, 'reconnaissance-amelioration/independant');
const calibration = path.join(qa, 'exercices-personnels');
const seed = 522026500;
const volumes = {PHYSIO: 200, MOBILITY: 100, CORE: 75, CONDITIONING: 75, AMBIGU: 50};
const categories = ['PHYSIO', 'MOBILITY', 'CORE', 'CONDITIONING'];
const formats = ['SETS_REPS', 'CIRCUIT', 'HIIT', 'TABATA'];
const regions = ['Upper', 'Lower', 'Back', 'Core', 'Full Body'];
const sides = {U: 'unilateral', B: 'bilateral', A: 'alternating'};
const modes = {r: 'reps', t: 'time', d: 'distance'};
const efforts = {D: 'dynamique', I: 'isométrique', Ex: 'excentrique', As: 'assisté'};
const kinds = {T: 'titre exact', H: 'titre anglais', F: 'faute de frappe', A: 'abréviation', R: 'registre familier'};
const features = {
  e: 'anglais', b: 'bilingue', app: 'appui potentiellement trompeur',
  plus: 'actions multiples', opp: 'variante opposée',
};
const gear = {
  airbike: ['E17', 'vélo à air'],
  ballon: [null, 'ballon générique'],
  banc: ['E08', 'banc'],
  band: ['E05', 'élastique'],
  barre: ['E07', 'barre de traction'],
  baton: [null, 'manche à balai ou bâton'],
  battlerope: ['E26', 'corde ondulatoire'],
  bouteille: [null, 'bouteille'],
  box: ['E10', 'box'],
  caisse: [null, 'caisse tenue'],
  chaise: ['E20', 'chaise ou support stable'],
  chaussette: [null, 'chaussette'],
  cone: [null, 'plot ou cône'],
  corde: ['E02', 'corde à sauter'],
  coussin: [null, 'coussin'],
  gilet: ['E29', 'gilet lesté'],
  haltere: ['E03', 'haltère'],
  kb: ['E04', 'kettlebell'],
  livre: [null, 'livre'],
  marche: ['E21', 'escalier ou marche'],
  marteau: [null, 'marteau'],
  miroir: [null, 'miroir'],
  mur: ['E49', 'mur ou cible verticale'],
  petiteballe: [null, 'petite balle'],
  pince: [null, 'pince à linge'],
  rameur: ['E15', 'rameur'],
  ruban: [null, 'ruban adhésif'],
  seau: [null, 'seau'],
  serviette: [null, 'serviette en usage courant'],
  table: ['E20', 'table comme support stable'],
};
const regionTokens = {
  Upper: /\b(epaule|coude|poignet|nuque|cervicale|wrist|shoulder|forearm)\b/u,
  Lower: /\b(cheville|genou|mollet|hanche|cuisse|pied|orteil|ankle|knee|hip|foot|calf)\b/u,
  Back: /\b(dos|colonne|lombaires|thoracique|thoracic|spine)\b/u,
  Core: /\b(abdos|abdominaux|gainage|abdominals|core)\b/u,
  'Full Body': /\b(corps entier|full body)\b/u,
};
const sideTokens = {
  U: /\b(unilateral|unipodal|un seul|une seule|une jambe|un pied|un bras|une main|single)\b/u,
  B: /\b(bilateral|les deux|deux pieds|pieds joints|ensemble|simultanes|simultaneously|both)\b/u,
  A: /\b(alterne|alternes|alternativement|alternating|tour de role|l autre a son tour|un apres l autre)\b/u,
};
const file = name => path.join(__dirname, name);
const read = filename => fs.readFileSync(filename, 'utf8');
const readJson = filename => JSON.parse(read(filename));
const jsonl = rows => rows.map(row => JSON.stringify(row)).join('\n') + '\n';
const json = value => JSON.stringify(value, null, 2) + '\n';
const parseRows = filename => read(filename).trimEnd().split('\n').map(JSON.parse);
const clean = filename => read(filename).split('\n').map(line => line.trim()).filter(line => line && !line.startsWith('#'));
const values = (value, delimiter = ',') => value ? value.split(delimiter) : [];
const chooseGear = key => values(key === '–' ? '' : key, '+');
const distinct = items => [...new Set(items)];
const signal = (value = null, source = 'inconnue', extra = {}) => ({value, source, ...extra});
const rank = value => crypto.createHash('sha256').update(seed + '/' + value).digest('hex');
const caseId = (group, number) => 'V2-' + group.slice(0, 3) + '-' + String(number).padStart(3, '0');

const raw = snapshot();
validateSnapshot(raw);
const catalogue = new Map([...raw.sport, ...raw.dedicated].map(row => [row.id, row]));
const equipmentUI = new Set(raw.equipmentView.map(row => row.id));
for (const [key, [id]] of Object.entries(gear)) assert.ok(id === null || equipmentUI.has(id), key);

const eligibilityPath = path.join(wave1, 'eligibilite.json');
const eligibility = readJson(eligibilityPath);
assert.deepEqual(eligibility, readJson(path.join(historical, 'eligibilite.json')));
const eligibleFor = group => new Set(Object.values(eligibility[group]).flat());
const referenceFiles = [
  ...['calibration', 'evaluation'].map(split => path.join(calibration, 'corpus-' + split + '.json')),
  ...[historical, wave1].map(dir => path.join(dir, 'corpus.jsonl')),
];
const knownInputs = referenceFiles.flatMap(filename =>
  (filename.endsWith('.jsonl') ? parseRows(filename) : readJson(filename)).map(row => row.input ?? row.text),
);
assert.equal(knownInputs.length, 1600);
const previousInputs = new Set(knownInputs.map(normalize));
const previousNames = new Set([
  ...[historical, wave1].flatMap(dir => clean(path.join(dir, 'mouvements.txt'))
    .filter(line => !line.startsWith('@')).flatMap(line => line.split('|').slice(0, 2))),
  ...referenceFiles.slice(0, 2).flatMap(filename => readJson(filename).map(row => row.expected?.name)),
].filter(Boolean).map(normalize));

function equipmentField(keys, source = 'explicite') {
  if (!keys.length) return signal(null, 'inconnue', {physical: []});
  const physical = keys.map(key => {
    assert.ok(Object.hasOwn(gear, key), 'Matériel inconnu : ' + key);
    const [id, label] = gear[key];
    return {key, id, label, mentioned: source === 'explicite', evidence: source};
  });
  const ids = distinct(physical.map(item => item.id).filter(Boolean));
  const outside = physical.some(item => item.id === null);
  if (ids.length === 1 && !outside) return signal(ids[0], source, {physical});
  return signal(null, source, {
    physical,
    limitation: ids.length > 1 ? 'plusieurs identifiants' : 'matériel hors référentiel',
    partialValues: ids,
  });
}

function annotatedInput(rawInput) {
  const hasTags = rawInput.includes('~');
  const [tags, input] = hasTags ? rawInput.split('~') : ['', rawInput];
  assert.ok(input && rawInput.split('~').length <= 2, rawInput);
  const qualifiers = values(tags);
  const title = qualifiers.find(tag => Object.hasOwn(kinds, tag));
  const annotations = [];
  let negatedEquipment;
  let mode;
  for (const tag of qualifiers) {
    if (Object.hasOwn(kinds, tag)) continue;
    if (Object.hasOwn(features, tag)) {
      annotations.push(features[tag]);
    } else if (tag.startsWith('N:') && equipmentUI.has(tag.slice(2))) {
      negatedEquipment = tag.slice(2);
      annotations.push('négation locale');
    } else if (tag.startsWith('q:') && Object.hasOwn(modes, tag.slice(2))) {
      mode = modes[tag.slice(2)];
    } else {
      assert.fail('Marqueur inconnu : ' + tag);
    }
  }
  if (title === 'H') annotations.push('anglais');
  if (input.length < 60) annotations.push('saisie courte');
  if (input.length > 210) annotations.push('saisie longue');
  return {input, kind: kinds[title] ?? 'description libre', annotations, negatedEquipment, mode};
}

function officialSuggestions(ids, group) {
  const [acceptable, incompatible, nearby] = ids.split('/').map(list => values(list));
  assert.ok(nearby, ids);
  const all = [...acceptable, ...incompatible, ...nearby];
  assert.equal(distinct(all).length, all.length, ids);
  assert.ok(all.every(id => catalogue.has(id)), ids);
  const allowed = eligibleFor(group);
  assert.ok(acceptable.every(id => allowed.has(id)), ids + ' / ' + group);
  return {acceptable, incompatible, nearby};
}

function knownTracking(suggestions) {
  const defaults = distinct(suggestions.acceptable.flatMap(id => catalogue.get(id).tracking_modes)
    .filter(mode => Object.values(modes).includes(mode)));
  return defaults.length === 1 ? signal(defaults[0], 'déduite') : signal();
}

function movementFields(motion, draft, aliases, suggestions) {
  const {group, region, equip, lateral, effort} = motion;
  const {input, kind, mode} = draft;
  const normalized = normalize(input);
  const named = ['titre exact', 'titre anglais', 'abréviation', 'faute de frappe'].includes(kind);
  const bodySource = regionTokens[region].test(normalized) ? 'explicite' : 'déduite';
  const lateralSource = sideTokens[lateral]?.test(normalized) ? 'explicite' : 'déduite';
  let movementSide = signal();
  if (lateral === 'M') {
    movementSide = signal(null, 'déduite', {limitation: 'latéralité mixte', partialValues: []});
  } else if (lateral) {
    movementSide = signal(sides[lateral], lateralSource);
  }
  let tracking = knownTracking(suggestions);
  if (mode) {
    tracking = signal(mode, 'explicite');
  } else if (effort === 'I' && /\b(maintien|tiens|tenir|hold|immobile|isometrique)\b/u.test(normalized)) {
    tracking = signal('time', 'explicite');
  }
  const inferred = new Set(['barre', 'kb']);
  const gearSource = equip.some(key => inferred.has(key)) &&
    !/\b(barre|kettlebell|kettlebells|kb)\b/u.test(normalized) ? 'déduite' : 'explicite';
  return {
    name: signal(motion.name, named ? 'explicite' : 'déduite', {aliases}),
    categories: signal([group], 'contexte'),
    body_region: signal(region, bodySource),
    equipment_id: equipmentField(equip, gearSource),
    movement_side: movementSide,
    tracking_mode: tracking,
  };
}

const inputKeys = new Set();
const tally = Object.fromEntries(Object.keys(volumes).map(group => [group, 0]));
const variants = new Set();
const cases = [];
function add(entry, expected) {
  const key = normalize(entry.input);
  assert.ok(key && !previousInputs.has(key), 'Collision avec les saisies précédentes : ' + entry.input);
  assert.ok(!inputKeys.has(key), 'Collision au sein de la vague 2 : ' + entry.input);
  inputKeys.add(key);
  cases.push({entry, expected: {id: entry.id, ...expected}});
}

let group;
let area;
let region;
for (const line of clean(file('mouvements.txt'))) {
  if (line.startsWith('@')) {
    [group, area, region] = line.slice(1).split('|');
    assert.ok(categories.includes(group) && area && regions.includes(region), line);
    continue;
  }
  const [name, english, equipment, lateral, effort, official, ...inputs] = line.split('|');
  const equip = chooseGear(equipment);
  assert.ok(name && english && efforts[effort] && (!lateral || sides[lateral] || lateral === 'M'), line);
  assert.equal(inputs.length, ['PHYSIO', 'MOBILITY'].includes(group) ? 4 : 3, name);
  assert.ok(!variants.has(normalize(name)), name);
  variants.add(normalize(name));
  const motion = {name, group, region, equip, lateral, effort};
  const seenInHistorical = official.startsWith('k:');
  const suggestions = officialSuggestions(seenInHistorical ? official.slice(2) : official, group);
  const presence = suggestions.acceptable.length ? 'référencé' : 'variante non référencée';
  const aliases = [name, ...values(english, ';')];
  for (const id of suggestions.acceptable) {
    const row = catalogue.get(id);
    aliases.push(...[row.name, row.name_fr, row.name_en, ...(row.aliases ?? [])].filter(Boolean));
  }
  const drafts = inputs.map(annotatedInput);
  for (const draft of drafts.filter(item => ['titre exact', 'titre anglais', 'abréviation'].includes(item.kind))) {
    aliases.push(draft.input);
  }
  for (const draft of drafts.filter(item => item.kind === 'faute de frappe')) {
    assert.ok(drafts.some(item => item.kind === 'titre exact'), 'Titre témoin manquant : ' + draft.input);
  }
  const isKnown = seenInHistorical || suggestions.acceptable.length ||
    aliases.some(alias => previousNames.has(normalize(alias)));
  const novelty = isKnown ? 'variante connue' : 'combinaison inédite';
  const variant = 'V2-M' + String(variants.size).padStart(3, '0');
  for (const draft of drafts) {
    const index = tally[group]++;
    const id = caseId(group, index + 1);
    const {input, kind, annotations, negatedEquipment} = draft;
    const format = formats[(index + categories.indexOf(group)) % formats.length];
    const difficulty = kind === 'titre exact' && isKnown ? 'facile' : 'difficile';
    const entry = {
      id, input, group, category: group, format, variant, area, kind, difficulty,
      presence, equipment: equip, novelty, features: annotations,
    };
    add(entry, {
      fields: movementFields(motion, draft, distinct(aliases), suggestions),
      effort: signal(efforts[effort], 'déduite'),
      suggestions,
      ...(negatedEquipment ? {negatedEquipment} : {}),
    });
  }
}

for (const line of clean(file('ambigus.txt'))) {
  const [kind, input, body, equipment, lateral, mode, category] = line.split('|');
  assert.ok(kind && input && (!body || regions.includes(body)), line);
  assert.ok((!lateral || sides[lateral]) && (!mode || modes[mode]), line);
  assert.ok(!category || categories.includes(category), line);
  const group = 'AMBIGU';
  const index = tally[group]++;
  const equip = chooseGear(equipment);
  const {annotations} = annotatedInput(input);
  add({
    id: caseId(group, index + 1), input, group, category: category || categories[index % categories.length],
    format: formats[Math.floor(index / categories.length) % formats.length], variant: null,
    area: body || 'non déterminée', kind, difficulty: 'difficile', presence: 'indéterminée',
    equipment: equip, novelty: 'indéterminée', features: annotations,
  }, {
    fields: {
      name: signal(),
      categories: category ? signal([category], 'explicite') : signal(),
      body_region: body ? signal(body, 'explicite') : signal(),
      equipment_id: equipmentField(equip),
      movement_side: lateral ? signal(sides[lateral], 'explicite') : signal(),
      tracking_mode: mode ? signal(modes[mode], 'explicite') : signal(),
    },
    effort: signal(),
    suggestions: {acceptable: [], incompatible: [], nearby: []},
    requiresAbstention: true,
  });
}

assert.deepEqual(tally, volumes);
assert.equal(cases.length, 500);
assert.equal(new Set(cases.map(item => item.entry.id)).size, cases.length);
const free = cases.filter(item => item.entry.group !== 'AMBIGU' && item.entry.kind === 'description libre').length;
assert.ok(free >= 250);
cases.sort((a, b) => rank(a.entry.id).localeCompare(rank(b.entry.id)));

const outputs = {
  'corpus.jsonl': jsonl(cases.map(row => row.entry)),
  'attendus.jsonl': jsonl(cases.map(row => row.expected)),
  'eligibilite.json': read(eligibilityPath),
};
const filenames = [...Object.keys(outputs), 'mouvements.txt', 'ambigus.txt', 'figer.cjs', 'README.md'];
const isolate = filename => path.relative(qa, filename);
const cataloguePath = path.join(historical, 'catalogue-dev.json.gz');
const counts = (items, field) => Object.fromEntries(distinct(items.map(field)).map(key => [
  key, items.filter(item => field(item) === key).length,
]));
const byPresence = counts(cases, item => item.entry.presence);
const byNovelty = counts(cases, item => item.entry.novelty);
const byKind = counts(cases, item => item.entry.kind);
const summary = {
  seed,
  cases: cases.length,
  movementVariants: variants.size,
  historicalInputs: knownInputs.length,
  volumes,
  freeDescriptions: free,
  byPresence, byNovelty, byKind,
  catalogue: {
    ...readJson(path.join(historical, 'figement.json')).catalogue,
    path: isolate(cataloguePath),
    sha256: sha(cataloguePath),
  },
  historicalCorpora: Object.fromEntries(referenceFiles.map(filename => [isolate(filename), sha(filename)])),
};
const freezePath = file('figement.json');
if (process.argv[2] === '--freeze') {
  assert.ok(!fs.existsSync(freezePath), 'Ce corpus est déjà figé.');
  for (const [name, body] of Object.entries(outputs)) fs.writeFileSync(file(name), body, {flag: 'wx'});
  fs.writeFileSync(freezePath, json({
    ...summary,
    frozenAt: new Date().toISOString(),
    hashes: Object.fromEntries(filenames.map(name => [name, sha(file(name))])),
  }), {flag: 'wx'});
} else if (process.argv[2] === '--check') {
  assert.equal(fs.existsSync(freezePath), false, 'Utiliser --verify pour le corpus figé.');
} else if (process.argv[2] === '--verify') {
  const {frozenAt, hashes, ...recorded} = readJson(freezePath);
  assert.ok(Number.isFinite(Date.parse(frozenAt)));
  assert.deepEqual(recorded, summary);
  assert.deepEqual(Object.keys(hashes), filenames);
  for (const [name, expected] of Object.entries(hashes)) assert.equal(sha(file(name)), expected, name);
  for (const [name, body] of Object.entries(outputs)) assert.equal(read(file(name)), body, name);
} else {
  assert.fail('Utiliser --check, --freeze ou --verify.');
}
console.log(json(summary).trimEnd());
