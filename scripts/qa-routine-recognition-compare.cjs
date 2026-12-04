const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const {dir} = require('./qa-routine-recognition-common.cjs');

const report = path.resolve(dir,'../reconnaissance-amelioration');
const files = [
  path.join(dir,'resultats.json'),path.join(report,'rejeu/resultats.json'),
  path.join(report,'independant/resultats.json'),process.argv[2],
  path.join(report,'independant-controle/resultats.json'),
];
assert.ok(files[3],'Fournir le fichier resultats.json du rejeu lexical.');
const [baseline,replay,independent,lexical,consulted] = files.map(file=>JSON.parse(fs.readFileSync(file,'utf8')));
assert.deepEqual(replay.cases.map(item=>item.entry),baseline.cases.map(item=>item.entry));
assert.deepEqual(replay.cases.map(item=>item.expected),baseline.cases.map(item=>item.expected));
assert.equal(replay.summary.metadata.engineCalls,17000);
assert.equal(independent.summary.metadata.engineCalls,8500);
assert.deepEqual(consulted.cases.map(item=>item.entry),independent.cases.map(item=>item.entry));
assert.deepEqual(consulted.cases.map(item=>item.expected),independent.cases.map(item=>item.expected));
assert.equal(consulted.summary.metadata.revision,replay.summary.metadata.revision);
assert.equal(lexical.summary.metadata.revision,replay.summary.metadata.revision);
assert.equal(lexical.summary.metadata.mode,'lexical');

const count = (rows,predicate) => rows.filter(predicate).length;
const movementCorrect=row=>['correct','orthographe proche'].includes(row.checks.name.status);
const outputs = result=>({
  allCorrect:count(result.cases,movementCorrect),
  correctNameFromUser:count(result.cases,row=>movementCorrect(row)&&row.checks.name.actual.source==='explicit'),
  correctNameFromEngine:count(result.cases,row=>movementCorrect(row)&&row.checks.name.actual.source==='suggested'),
  descriptionNames:result.summary.byEntryType['description libre'].recognition,
  descriptionsNamedByEngine:count(result.cases,row=>row.entry.kind==='description libre'&&movementCorrect(row)&&row.checks.name.actual.source==='suggested'),
  physiology:result.summary.byCategory.PHYSIO,
  primary:result.summary.overall,
  contexts:result.summary.contexts,
  excludedEquipment:result.cases.filter(row=>row.expected.negatedEquipment&&
    row.primary.result?.fields.equipment_id.value===row.expected.negatedEquipment).map(row=>row.entry.id),
  exclusionsChecked:count(result.cases,row=>row.expected.negatedEquipment),
  crossContextIncompatible:result.cases.flatMap(row=>Object.entries(row.contexts)
    .filter(([,item])=>['incompatible','hors contexte'].includes(item.verdict.status))
    .map(([context,item])=>({id:row.entry.id,context,suggestion:item.suggestionId}))),
});
const previous=outputs(baseline), current=outputs(replay), heldOut=outputs(independent), checkedAgain=outputs(consulted);
for(const evidence of [current,heldOut,checkedAgain]){
  assert.equal(evidence.excludedEquipment.length,0);
  assert.equal(evidence.crossContextIncompatible.length,0);
  assert.equal(evidence.primary.exceptions,0);
  assert.equal(evidence.contexts.errors,0);
}
assert.ok(current.primary.suggestions.accepted>0);

function concise(segment){
  const field=values=>({perEvidence:values.perEvidence,outcomes:values.outcomes,coverage:values.completeness,
    precision:values.precision,wrongRate:values.wrongRate,missingRate:values.missingRate});
  return {
    cases:segment.cases,recognition:segment.recognition,direct:segment.direct,correction:segment.correction,
    omissions:segment.expectedMissingRate,errors:segment.suppliedWrongRate,abstention:segment.justifiedAbstention,
    suggestions:segment.suggestions,latencyMs:segment.latencyMs,
    fields:Object.fromEntries(Object.entries(segment.fields).map(([name,value])=>[name,field(value)])),
  };
}
const dimensions=['byCategory','byArea','byEquipment','byEntryType','byDifficulty','byPresence','byCategoryPresence'];
const segments=Object.fromEntries(dimensions.map(key=>[key,Object.fromEntries(Object.entries(baseline.summary[key]).map(([label,results])=>
  [label,{baseline:concise(results),replay:concise(replay.summary[key][label])}]))]));
const transitions=Object.fromEntries(Object.keys(baseline.summary.overall.fields).map(key=>{
  const gained=[],lost=[];
  const pass=status=>['correct','orthographe proche'].includes(status);
  replay.cases.forEach((value,i)=>{
    const was=pass(baseline.cases[i].checks[key].status), now=pass(value.checks[key].status);
    if(now&&!was)gained.push(value.entry.id);
    if(was&&!now)lost.push(value.entry.id);
  });
  return [key,{gained,lost}];
}));
const variantPairs=Object.fromEntries(replay.summary.pairedTypos.cases.map(row=>[row.noisy,row]));
const comparison={
  revisions:{baseline:baseline.summary.metadata.revision,replay:replay.summary.metadata.revision,
    independent:independent.summary.metadata.revision,consulted:consulted.summary.metadata.revision},
  baseline:previous,replay:current,independent:heldOut,consulted:checkedAgain,lexical:outputs(lexical),
  pairedFieldTransitions:transitions,dimensions:segments,spelling:variantPairs,
};
fs.writeFileSync(path.join(report,'comparatif.json'),JSON.stringify(comparison,null,2)+'\n');
console.log(JSON.stringify({referenceCases:replay.cases.length,independentCases:independent.cases.length,
  before:previous.allCorrect,after:current.allCorrect,heldOut:heldOut.allCorrect,
  negations:current.exclusionsChecked,negativeEquipment:current.excludedEquipment.length,
  incompatibleContexts:current.crossContextIncompatible.length,independentIncompatible:heldOut.crossContextIncompatible.length}));
