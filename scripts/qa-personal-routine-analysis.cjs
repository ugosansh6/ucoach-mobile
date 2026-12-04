const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const babel = require('@babel/core');

const directory = path.resolve(__dirname,'../docs/qa/mes-routines/exercices-personnels');
const modules = new Map();
function readModule(filename) {
  const resolved=require.resolve(filename);
  if(resolved.endsWith('.json'))return require(resolved);
  if(modules.has(resolved))return modules.get(resolved).exports;
  const module={exports:{}};
  modules.set(resolved,module);
  const compiled=babel.transformFileSync(resolved,{configFile:false,babelrc:false,plugins:['@babel/plugin-transform-modules-commonjs']});
  new Function('module','exports','require',compiled.code)(module,module.exports,request=>readModule(path.resolve(path.dirname(resolved),request)));
  return module.exports;
}
const loadSource = name => readModule(path.resolve(__dirname,'../src',name));
const {analyzePersonalRoutineExercise} = loadSource('services/personalRoutineExerciseAnalysis.js');
const {normalizeExerciseSearch} = loadSource('utils/exerciseNames.js');

const testEquipment=[
  {id:'E00',name:'Aucun'},{id:'E01',name:'Tapis'},{id:'E03',name:'Haltères'},
  {id:'E05',name:'Élastiques'},{id:'E22',name:'Anneaux de gymnastique'},
];
const abduction={id:'RTN_SIDE_LYING_HIP_ABDUCTION',name:'Abduction de hanche allongé sur le côté',
  originalName:'Side-Lying Hip Abduction',routineOnly:true,routineCategories:['PHYSIO'],bodyRegion:'Lower',
  movementSide:'unilateral',trackingModes:['reps'],equipmentIds:['E01'],equipmentOptional:true};
const plank={id:'EX095',name:'Planche de gainage',originalName:'Plank',bodyRegion:'Core',
  movementSide:'Bilateral',trackingModes:['time'],equipmentIds:['E01']};
const setup={equipment:testEquipment,catalogue:[abduction,plank],category:'PHYSIO',mechanic:'SETS_REPS'};
const text='Debout, je passe un élastique entre mes jambes, je lève la jambe gauche latéralement puis je passe à l’autre jambe.';
const standing=analyzePersonalRoutineExercise(text,setup);
assert.equal(standing.original,text);
assert.equal(standing.fields.name.value,'Abduction de hanche debout avec élastique');
assert.deepEqual(standing.fields.equipment_id,{value:'E05',source:'explicit'});
assert.equal(standing.fields.movement_side.value,'unilateral');
assert.equal(standing.fields.tracking_mode.value,null);
assert.deepEqual(standing.fields.categories,{value:['PHYSIO'],source:'context'});
assert.equal(standing.suggestion,null);

const exact=analyzePersonalRoutineExercise('Plank',{...setup,category:'CORE'});
assert.equal(exact.suggestion.id,'EX095');
assert.equal(exact.fields.name.value,'Planche de gainage');
assert.deepEqual(exact.fields.tracking_mode,{value:'time',source:'suggested'});
assert.equal(analyzePersonalRoutineExercise('Plank',{...setup,category:'MOBILITY'}).suggestion,null);
const ambiguous=analyzePersonalRoutineExercise('Abduction ou adduction de hanche, debout ou allongé, élastique ou haltère',setup);
assert.equal(ambiguous.suggestion,null);
assert.equal(ambiguous.fields.equipment_id.value,null);
assert.equal(ambiguous.fields.tracking_mode.value,null);
assert.deepEqual(ambiguous.fields.categories.value,[]);
const categoriesInConflict=analyzePersonalRoutineExercise('Gainage ou cardio, comme d’habitude',setup);
assert.deepEqual(categoriesInConflict.fields.categories.value,[]);
assert.equal(categoriesInConflict.fields.body_region.value,null);
assert.equal(analyzePersonalRoutineExercise('Petit pingouin cosmique',setup).suggestion,null);
assert.equal(analyzePersonalRoutineExercise('Petit pingouin cosmique',setup).fields.name.value,'Petit pingouin cosmique');
console.log('PASS routine analysis: evidence, optional suggestion, category guard, conflict and unknown');

const snapshotFilename=process.argv[2];
if(!snapshotFilename)process.exit(0);
const stage=process.argv[3]??'calibration';
assert.ok(['calibration','evaluation','all'].includes(stage));
const raw=JSON.parse(fs.readFileSync(snapshotFilename,'utf8'));
const catalogue=[
  ...raw.sport.map(row=>({id:row.id,name:row.display_name||row.name,originalName:row.name,bodyRegion:row.body_region,
    movementPattern:row.movement_pattern,exerciseFamily:row.exercise_family,description:row.description,instructions:row.instructions,
    trackingModes:row.tracking_modes??[],movementSide:row.movement_side,equipmentIds:(row.equipment??[]).map(item=>item.id)})),
  ...raw.routine.map(row=>({id:row.id,name:row.name_fr,originalName:row.name_en,routineOnly:true,routineCategories:row.categories,
    nameEntry:{fr:row.name_fr,en:row.name_en,aliases:row.aliases,priority:'fr'},bodyRegion:row.body_region,area:row.area,
    movementPattern:row.family,description:row.description,instructions:row.instructions,
    trackingModes:row.tracking_modes,movementSide:row.movement_side,variantOf:row.variant_of,
    equipmentIds:row.equipment_id?[row.equipment_id]:[],equipmentOptional:row.equipment_optional})),
];
const parts=stage==='all'?['calibration','evaluation']:[stage];
const corpus=parts.flatMap(part=>JSON.parse(fs.readFileSync(path.join(directory,'corpus-'+part+'.json'),'utf8')));
const fields=['name','categories','equipment_id','body_region','movement_side','tracking_mode'];
const measure = () => ({correct:0,wrong:0,omitted:0,unknown:0});
const totals=Object.fromEntries(fields.map(key=>[key,measure()]));
const suggestions={shown:0,accepted:0,wrong:0,excluded:0,eligible:0};
const unseenNames = new Set(['avec','sur','les','une','pour','aux','des','par','dans','entre','sous','contre','avant','alors','pendant','vers']);
const names = value => new Set(normalizeExerciseSearch(value).split(' ').filter(token=>token.length>2&&!unseenNames.has(token))
  .map(word=>word.length>4?word.replace(/s$/,''):word));
function sameName(actual,expected) {
  const found=names(actual),wanted=names(expected);
  const common=[...wanted].filter(token=>found.has(token)).length;
  return common>=Math.ceil(wanted.size*0.8)&&common>=Math.ceil(found.size*0.5);
}
function equal(key,actual,expected) {
  if(key==='categories')return [...actual].sort().join()===expected.slice().sort().join();
  if(key==='name')return sameName(actual,expected);
  return actual===expected;
}
const absent = value => value==null||(Array.isArray(value)&&value.length===0);

const cases=corpus.map(example=>{
  const result=analyzePersonalRoutineExercise(example.text,{catalogue,equipment:raw.equipment,category:example.context,mechanic:'SETS_REPS'});
  const metrics={};
  const correctManually=[];
  const couldComplete=[];
  const similar=result.suggestion?.id??null;
  if(example.similarAccepted.length)suggestions.eligible++;
  for(const key of fields){
    const value=result.fields[key];
    const expected=example.expected[key];
    // A contextual category is retained separately from an interpretation.
    // The user's own wording as a title for an unknown movement is not an inferred identity.
    const actual=value.source==='context'||key==='name'&&expected===null&&value.source==='explicit'?null:value.value;
    const outcome=absent(actual)?(absent(expected)?'unknown':'omitted')
      :!absent(expected)&&equal(key,actual,expected)?'correct':'wrong';
    totals[key][outcome]++;
    metrics[key]={...value,outcome};
    if(outcome==='wrong'||key==='name'&&outcome==='omitted')correctManually.push(key);
    else if(outcome==='omitted')couldComplete.push(key);
  }
  if(similar){
    suggestions.shown++;
    const accepted=example.similarAccepted.includes(similar);
    suggestions[accepted?'accepted':'wrong']++;
    if(example.similarExcluded.includes(similar))suggestions.excluded++;
    if(!accepted)correctManually.push('similar');
  }
  return {id:example.id,fields:metrics,similar,correctManually,couldComplete};
});
const report={stage,caseCount:cases.length,totals,suggestions,requiringCorrection:cases.filter(entry=>entry.correctManually.length).length,
  withInformationToComplete:cases.filter(entry=>entry.couldComplete.length).length,cases};
const {cases:details,...summary}=report;
if(process.argv[4]){
  const entries=details.map(entry=>'    '+JSON.stringify(entry)).join(',\n');
  fs.writeFileSync(process.argv[4],JSON.stringify({...summary,cases:null},null,2)
    .replace('"cases": null','"cases": [\n'+entries+'\n  ]')+'\n');
}
console.log(JSON.stringify(summary,null,2));
