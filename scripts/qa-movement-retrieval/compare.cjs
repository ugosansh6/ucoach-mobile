const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const [baselinePath, candidatePath, output] = process.argv.slice(2);
assert.ok(baselinePath && candidatePath && output, 'Usage : compare.cjs vague-1.json vague-2.json dossier');
const read = file => JSON.parse(fs.readFileSync(file, 'utf8'));
const baseline = read(baselinePath);
const candidate = read(candidatePath);
const knownName = row => ['correct', 'orthographe proche'].includes(row.checks.name.status);
const count = (rows, predicate) => rows.filter(predicate).length;
const ratio = (n, d) => ({n, d, pct: d ? Number((100 * n / d).toFixed(2)) : null});

function nameSource(row) {
  if (!knownName(row)) return null;
  if (row.checks.name.actual.source === 'suggested') return 'suggéré';
  if (typeof row.checks.name.actual.value === 'string') return 'conservé';
  return null;
}

function safety(rows) {
  const negated = rows.filter(row => row.expected.negatedEquipment);
  const violations = [];
  for (const row of negated) {
    const equipment = row.primary.result?.fields.equipment_id?.value;
    for (const [context, state] of Object.entries(row.contexts)) {
      const actual = Object.hasOwn(state.changedFields ?? {}, 'equipment_id')
        ? state.changedFields.equipment_id?.value : equipment;
      if (actual === row.expected.negatedEquipment) violations.push({id: row.entry.id, context});
    }
  }
  return {negatedCases: negated.length, excludedEquipmentContextViolations: violations};
}

function describe(result) {
  const assessed = result.cases.filter(row => !row.expected.requiresAbstention);
  const source = rows => Object.fromEntries(['suggéré', 'conservé'].map(kind => [
    kind, ratio(count(rows, row => nameSource(row) === kind), rows.length),
  ]));
  const novelty = assessed.filter(row => row.entry.novelty === 'combinaison inédite');
  return {
    revision: result.summary.metadata.revision,
    correctNameSource: source(assessed),
    correctFreeNameSource: source(assessed.filter(row => row.entry.kind === 'description libre')),
    novelCombination: ratio(count(novelty, knownName), novelty.length),
    ...safety(result.cases),
  };
}

assert.equal(baseline.cases.length, candidate.cases.length);
const differences = [];
for (const [index, before] of baseline.cases.entries()) {
  const after = candidate.cases[index];
  assert.deepEqual(after.entry, before.entry);
  assert.deepEqual(after.expected, before.expected);
  for (const [field, check] of Object.entries(before.checks)) {
    if (JSON.stringify(check.actual) === JSON.stringify(after.checks[field].actual) &&
        check.status === after.checks[field].status) continue;
    differences.push({id: before.entry.id, field, before: check.status, after: after.checks[field].status,
      previousValue: check.actual?.value ?? null, candidateValue: after.checks[field].actual?.value ?? null});
  }
}

const outcomes = {};
for (const difference of differences) {
  const key = `${difference.field} : ${difference.before} → ${difference.after}`;
  outcomes[key] = (outcomes[key] ?? 0) + 1;
}
fs.mkdirSync(output, {recursive: true});
const report = {baseline: describe(baseline), candidate: describe(candidate), outcomes, differences};
fs.writeFileSync(path.join(output, 'comparatif.json'), JSON.stringify(report, null, 2) + '\n');
const columns = ['id', 'field', 'before', 'after', 'previousValue', 'candidateValue'];
const cell = value => `"${(typeof value === 'string' ? value : JSON.stringify(value)).replace(/"/g, '""')}"`;
fs.writeFileSync(path.join(output, 'comparatif.csv'), [columns.join(','),
  ...differences.map(row => columns.map(key => cell(row[key])).join(','))].join('\n') + '\n');
console.log(JSON.stringify({baseline: report.baseline, candidate: report.candidate, outcomes}));
