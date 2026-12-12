
const assert=require('node:assert/strict'),fs=require('node:fs');
const source=fs.readFileSync('src/utils/prescriptionDisplay.js','utf8');
const helper=new Function(source.replaceAll('export function ','function ')+';return {explicitScopedWork,hasSideMention,prescriptionScopeSuffix,executionModeLabel};')();
const ws=fs.readFileSync('src/services/workoutService.js','utf8');
const normalize=v=>String(v??'').trim().toUpperCase().replace(/[\s/-]+/g,'_');
const skillExecution=fs.readFileSync('src/utils/composerSkillExecution.js','utf8').replace(/^import .*$/gm,'').replaceAll('export function ','function ');
const machine=new Function(skillExecution+';return {machineAssistanceLabel,confirmedSeriesLoad,measuredMachineAssistance};')();
const deps={...helper,machineAssistanceLabel:machine.machineAssistanceLabel,normalizeMechanic:normalize};
const labels=new Function(...Object.keys(deps),ws.slice(ws.indexOf('function readPrescriptionObject('),ws.indexOf('function getBlockMechanic('))+';return {formatPrescription};')(...Object.values(deps));
const wod=fs.readFileSync('src/components/workout/WodProtocolPlayerV3.js','utf8');
const player=new Function(...Object.keys(helper),wod.slice(wod.indexOf('function prescriptionObject('),wod.indexOf('function repsSemanticsSuffix('))+';return {exercisePrescription};')(...Object.values(helper));
const p={sets:3,execution_target_duration_seconds:30,duration_semantics:'per_side'};
const seriesPlayer = fs.readFileSync('src/components/workout/ComposerSkillPlayer.js', 'utf8');
const repScopeExpression = seriesPlayer.slice(seriesPlayer.indexOf('  const repScope ='), seriesPlayer.indexOf('  return <View style={box}>'));
const seriesRepScope = new Function('unit', 'prescriptionScopeSuffix', repScopeExpression + 'return repScope;');
for (const [scope, alternating, expected] of [['per_side', false, ' / côté'], ['total', false, ' au total'], ['per_side', true, ' au total']]) {
  const unit = { directionInstruction: 'Répartir dans les deux sens.', alternating,
    exercise: { prescriptionJson: { direction_semantics: 'total', reps_semantics: scope } } };
  assert.equal(seriesRepScope(unit, helper.prescriptionScopeSuffix), expected);
}
assert.equal(labels.formatPrescription({prescription_json:p,prescription:'30 sec'}),'3 séries · 30 sec / côté');
assert.equal(labels.formatPrescription({prescription_json:{sets:3,execution_target_distance_meters:20,distance_semantics:'per_side'},prescription:'20 m'}),'3 séries · 20 m / côté');
assert.equal(labels.formatPrescription({prescription_json:{sets:3,duration_seconds:30,duration_semantics:'per_side'},prescription:'30 s'}),'3 séries · 30 s / côté');
assert.equal(labels.formatPrescription({prescription_json:{sets:3,distance_meters_min:20,distance_meters_max:25,distance_semantics:'per_side'},prescription:'20 m'}),'3 séries · 20–25 m / côté');
assert.equal(labels.formatPrescription({prescription_json:{reps_min:80,reps_max:80,reps_semantics:'total'},prescription:'80 reps par côté'}),'80 reps au total');
assert.equal(labels.formatPrescription({prescription_json:{execution_target_duration_seconds:20,duration_semantics:'total',execution_side_mode:'alternate_sets',sets:3}}),'3 séries · 20 sec · alterner le côté à chaque série');
assert.equal(labels.formatPrescription({prescription_json:{duration_seconds:30},prescription:'Ancien texte libre'}),'Ancien texte libre');
assert.equal(labels.formatPrescription({prescription_json:{execution_target_reps:6,sets:3,assistance_kg:0}}),'3 × 6 reps · 0 kg d’assistance');
const assisted={exercise:{trackingModes:['reps','assistance']}};
assert.deepEqual(machine.confirmedSeriesLoad(assisted,0),{assistance_kg:0});
assert.deepEqual(machine.measuredMachineAssistance([{assistance_kg:50},{assistance_kg:60}]),{});
assert.equal(player.exercisePrescription({prescriptionJson:p,prescription:'30 sec'}),'30 s / côté');
assert.equal(player.exercisePrescription({prescriptionJson:{distance_meters_min:20,distance_meters_max:25,distance_semantics:'per_side'},prescription:'20 m'}),'20–25 m / côté');
assert.equal(player.exercisePrescription({prescriptionJson:{reps_min:80,reps_max:80,reps_semantics:'total'},prescription:'80 reps / côté'}),'80 reps au total');
assert.equal(player.exercisePrescription({prescriptionJson:{},prescription:'Ancien texte libre'}),'Ancien texte libre');
assert.equal(helper.explicitScopedWork({mechanic:'TABATA',duration_seconds:20,duration_semantics:'per_side'}),null);
assert.equal(helper.explicitScopedWork({mechanic:'HIIT',duration_seconds:40,duration_semantics:'per_side'}),null);
assert.equal(helper.explicitScopedWork({mechanic:'DECK',reps_min:6,reps_semantics:'per_side'}),null);
assert.equal(helper.explicitScopedWork({reps_min:6,distance_meters:20,distance_semantics:'per_side'}),null);
for(const file of ['src/services/workoutService.js','src/components/workout/WodProtocolPlayerV3.js','src/components/workout/ComposerSkillPlayer.js','app/workout/session-focused-core.js','app/workout/session-arena-core.js','src/utils/composerPresentation.js'])require('@babel/parser').parse(fs.readFileSync(file,'utf8'),{sourceType:'module',plugins:['jsx']});
console.log('PASS #48 explicit prescription display, scalar/range, alternate sets, stale total, historical fallback and fixed protocol guards');

assert.equal(labels.formatPrescription({prescription_json:{execution_target_reps:6,reps_semantics:'total',execution_side_mode:'single_side',execution_side:'right',sets:3}}),'3 × 6 reps · côté droit uniquement');
assert.equal(labels.formatPrescription({prescription_json:{execution_target_reps:6,reps_semantics:'per_side',execution_side_mode:'alternating',sets:3}}),'3 × 6 reps / côté · alterner les côtés pendant la série');
assert.equal(labels.formatPrescription({prescription_json:{duration_seconds:20,duration_semantics:'total',execution_side_mode:'single_side',execution_side:'left'},prescription:'20 s'}),'20 s au total · côté gauche uniquement');
const composer=new Function(fs.readFileSync('src/utils/composerPresentation.js','utf8').replaceAll('export function ','function ')+';return {formatComposerDose};')();
assert.equal(composer.formatComposerDose({reps:6,sets:3,reps_semantics:'per_side',execution_side_mode:'alternating'},'STRENGTH'),'3 × 6 reps / côté · alterner les côtés pendant la série');
assert.equal(composer.formatComposerDose({reps:6,sets:3,prescription_json:{reps_semantics:'total',execution_side_mode:'single_side',execution_side:'right'}},'STRENGTH'),'3 × 6 reps · côté droit uniquement');
assert.equal(composer.formatComposerDose({reps:6,sets:3,prescription_json:{assistance_kg:0}},'STRENGTH'),'3 × 6 reps · 0 kg d’assistance');


// #48: explicit load scope must remain visible without inventing a numeric load.
const loadPresentation=new Function(fs.readFileSync('src/utils/composerPresentation.js','utf8').replaceAll('export function ','function ')+';return {formatComposerDose,prescriptionLoadUnit};')();
const loadExamples=[
  [
    {
      "reps": 8,
      "sets": 3,
      "load_kg": 10,
      "load_scope": "per_implement"
    },
    "3 × 8 reps · 10 kg / haltère"
  ],
  [
    {
      "reps": 8,
      "sets": 3,
      "load_kg": 10,
      "prescription_json": {
        "load_scope": "per_implement"
      }
    },
    "3 × 8 reps · 10 kg / haltère"
  ],
  [
    {
      "reps": 8,
      "sets": 3,
      "load_kg": null,
      "load_scope": "per_implement"
    },
    "3 × 8 reps · Charge à renseigner (kg / haltère)"
  ],
  [
    {
      "reps": 8,
      "sets": 3,
      "load_kg": 40,
      "load_scope": "total_external"
    },
    "3 × 8 reps · 40 kg au total"
  ],
  [
    {
      "reps": 8,
      "sets": 3,
      "load_kg": null,
      "load_scope": "total_external"
    },
    "3 × 8 reps · Charge à renseigner (kg au total)"
  ],
  [
    {
      "reps": 8,
      "sets": 3,
      "load_kg": 10,
      "load_scope": "single_implement"
    },
    "3 × 8 reps · 10 kg"
  ],
  [
    {
      "reps": 8,
      "sets": 3,
      "load_kg": 10
    },
    "3 × 8 reps · 10 kg"
  ],
  [
    {
      "reps": 8,
      "sets": 3,
      "load_kg": null
    },
    "3 × 8 reps"
  ],
  [
    {
      "reps": 8,
      "sets": 3,
      "load_kg": null,
      "band_resistance_label": "Moyen"
    },
    "3 × 8 reps · Élastique Moyen"
  ],
  [
    {
      "reps": 8,
      "sets": 3,
      "load_kg": null,
      "load_scope": "per_implement",
      "band_resistance_label": "Moyen"
    },
    "3 × 8 reps · Élastique Moyen"
  ],
  [
    {
      "reps": 8,
      "sets": 3,
      "load_kg": 0,
      "load_scope": "total_external"
    },
    "3 × 8 reps · 0 kg au total"
  ]
];
for(const [dose,expected] of loadExamples){
 assert.equal(loadPresentation.formatComposerDose(dose,'STRENGTH'),expected);
 assert.equal(loadPresentation.formatComposerDose(dose,'STRENGTH',null,{compactCard:true}),'3 séries × 8 reps');
}
for(const [scope,label] of [['per_implement','kg / haltère'],['total_external','kg au total'],['single_implement','kg'],[undefined,'kg']])assert.equal(loadPresentation.prescriptionLoadUnit(scope),label);
const skillPlayerLoadSource=fs.readFileSync('src/components/workout/ComposerSkillPlayer.js','utf8');
assert.ok(skillPlayerLoadSource.includes('prescriptionLoadUnit(unit?.exercise?.prescriptionJson?.load_scope)'));
assert.ok(skillPlayerLoadSource.includes('`Charge (${loadUnit}) · facultatif`'));
assert.ok(skillPlayerLoadSource.includes("'Poids d’assistance (kg)'"));
require('@babel/parser').parse(skillPlayerLoadSource,{sourceType:'module',plugins:['jsx']});
console.log('PASS #48 explicit load scope, 11 detailed and 11 compact displays, 4 input units; no numeric load inferred');
