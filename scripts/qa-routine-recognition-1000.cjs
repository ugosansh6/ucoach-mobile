const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const os = require('node:os');
const {execFileSync} = require('node:child_process');
const {parseArgs} = require('node:util');
const {performance} = require('node:perf_hooks');
const {
  root,dir,categories,formats,countedFields,read,
  snapshot,sha,normalize,validateSnapshot,sourceLoader,sourceDigest,
} = require('./qa-routine-recognition-common.cjs');

const {values:options}=parseArgs({options:{
  revision:{type:'string'},output:{type:'string'},corpus:{type:'string'},
  'primary-only':{type:'boolean'},'lexical-only':{type:'boolean'},
}});
const corpusDir=options.corpus?path.resolve(options.corpus):dir;
const outputDir=options.output?path.resolve(options.output):dir;
assert.ok(!options.revision||outputDir!==dir,'La comparaison doit conserver les résultats historiques.');
assert.ok(corpusDir===dir||options.revision,'Indique la révision du moteur pour un nouveau corpus.');
const readCorpus=filename=>JSON.parse(fs.readFileSync(path.join(corpusDir,filename),'utf8'));
const lines=filename=>fs.readFileSync(path.join(corpusDir,filename),'utf8').trimEnd().split('\n').map(JSON.parse);
const write=(filename,data)=>fs.writeFileSync(path.join(outputDir,filename),data);
const writeJson=(filename,data)=>write(filename,JSON.stringify(data,null,2)+'\n');
const frozen = readCorpus('figement.json');
for (const [filename,digest] of Object.entries(frozen.hashes)) {
  assert.equal(sha(path.join(corpusDir,filename)),digest,'Attendu figé modifié : '+filename);
}
const git=args=>execFileSync('git',args,{cwd:root,encoding:'utf8',stdio:['ignore','pipe','inherit']}).trim();
const engineRevision=options.revision?git(['rev-parse',options.revision]):frozen.engineRevision;
if(options.revision){
  assert.equal(git(['diff','--name-only',engineRevision,'--','src','app']),'','Révision des services différente de la révision demandée');
  assert.equal(git(['ls-files','--others','--exclude-standard','src','app']),'','Source de production non versionnée');
}else{
  assert.deepEqual(sourceDigest(),frozen.engineFiles,'Révision des services différente du figement');
}
fs.mkdirSync(outputDir,{recursive:true});
const raw = snapshot();
validateSnapshot(raw);
const corpus = lines('corpus.jsonl');
const expectations = lines('attendus.jsonl');
const eligible = read('eligibilite.json');
assert.equal(corpus.length,frozen.cases);
assert.deepEqual(corpus.map(row=>row.id),expectations.map(row=>row.id));
for (const [group,quota] of Object.entries(frozen.volumes)) assert.equal(corpus.filter(row=>row.group===group).length,quota);

function fromSnapshot(table) {
  const sources={
    exercises:raw.sport,routine_catalogue_exercises:raw.dedicated,
    exercise_manual_v23:raw.sport,routine_manual_v23:raw.dedicated,
    exercise_equipment:raw.links,exercise_muscles:raw.back,equipment:raw.equipment,
    equipment_catalog_v23:raw.equipmentView,
  };
  assert.ok(Object.hasOwn(sources,table),'Lecture inattendue : '+table);
  let rows=sources[table].slice();
  return {
    select(){return this;},
    order(){return this;},
    range(first,last){rows=rows.slice(first,last+1);return this;},
    in(key,values){const ids=new Set(values);rows=rows.filter(row=>ids.has(row[key]));return this;},
    eq(key,value){rows=rows.filter(row=>row[key]===value);return this;},
    then(resolve,reject){return Promise.resolve({data:rows,error:null}).then(resolve,reject);},
  };
}
const load = sourceLoader({
  'src/lib/supabase.js':{supabase:{from:fromSnapshot,rpc:async (name)=>{
    assert.equal(name,'catalogue_exercise_back_links_v22');
    return {error:{code:'PGRST202'}};
  }}},
  'src/lib/supabaseAuthRetry.js':{
    getAuthenticatedUserWithRetry:async()=>({id:'local-qa-lecture-seule'}),
    runSupabaseRequestWithAuthRetry:async request=>{
      const result=await request();
      if(result.error)throw result.error;
      return result.data;
    },
  },
});
const {getRoutineCatalogue}=load('services/routineCatalogueService.js');
const {getEquipmentCatalog,getPersonalRoutineEquipmentCatalog}=load('services/equipmentService.js');
const {analyzePersonalRoutineExercise}=load('services/personalRoutineExerciseAnalysis.js');

const stop = new Set('a au aux avec d dans de des du en et la le les l une un par pour sur on the with of to at'.split(' '));
function nameTokens(value) {
  const cleaned=normalize(value).replace(/^(?:(?:kine|mobilite|gainage|conditioning|je cherche le nom de cet exercice) )/,'');
  return cleaned.split(' ').filter(token=>token&&!stop.has(token));
}
function minorSpelling(word, target) {
  if(word===target)return true;
  if(Math.min(word.length,target.length)<5||Math.abs(word.length-target.length)>1)return false;
  let left=0;
  while(left<word.length&&left<target.length&&word[left]===target[left])left++;
  const w=word.slice(left), t=target.slice(left);
  if(w.length===t.length) {
    return w.slice(1)===t.slice(1)||(w[0]===t[1]&&w[1]===t[0]&&w.slice(2)===t.slice(2));
  }
  return w.length>t.length?w.slice(1)===t:w===t.slice(1);
}
function nameVerdict(actual,aliases) {
  const tokens=nameTokens(actual);
  for(const alias of aliases){
    const target=nameTokens(alias);
    if(tokens.join(' ')===target.join(' '))return 'correct';
  }
  for(const alias of aliases){
    const target=nameTokens(alias);
    const differences=tokens.filter((word,index)=>word!==target[index]);
    if(target.length&&target.length===tokens.length&&differences.length===1&&tokens.every((word,index)=>minorSpelling(word,target[index])))return 'orthographe proche';
  }
  return 'erroné';
}
const isEmpty = value => value==null||value===''||(Array.isArray(value)&&value.length===0);
function fieldVerdict(key, actual, expected, requiresAbstention) {
  const value=actual?.value;
  if(key==='name'&&requiresAbstention&&actual?.source==='explicit')return 'abstention';
  if(key==='categories'&&actual?.source==='context'&&expected.source!=='contexte'){
    return isEmpty(expected.value)?'abstention':'omis';
  }
  if(expected.limitation){
    return isEmpty(value)?'non représentable':expected.partialValues.includes(value)?'partiel':'erroné';
  }
  if(isEmpty(value))return isEmpty(expected.value)?'abstention':'omis';
  if(isEmpty(expected.value))return 'erroné';
  if(key==='name')return nameVerdict(value,expected.aliases);
  if(key==='categories')return [...value].sort().join()===expected.value.slice().sort().join()?'correct':'erroné';
  return value===expected.value?'correct':'erroné';
}

function suggestionVerdict(actual, expected, category, format) {
  const allowed=eligible[category]?.[format]??[];
  const acceptedHere=expected.suggestions.acceptable.filter(id=>allowed.includes(id));
  const suggested=actual?.suggestion?.id??null;
  if(!suggested)return {id:null,eligible:acceptedHere,status:acceptedHere.length?'omise':'abstention'};
  if(!allowed.includes(suggested))return {id:suggested,eligible:acceptedHere,status:'hors contexte'};
  if(expected.requiresAbstention||expected.suggestions.incompatible.includes(suggested)){
    return {id:suggested,eligible:acceptedHere,status:'incompatible'};
  }
  if(acceptedHere.includes(suggested))return {id:suggested,eligible:acceptedHere,status:'acceptée'};
  return {id:suggested,eligible:acceptedHere,status:'non qualifiée'};
}

function measured(entry,category,format,catalogue,equipment) {
  const start=performance.now();
  try{
    const result=analyzePersonalRoutineExercise(entry.input,{catalogue,equipment,category,mechanic:format,
      useMovementGrammar:!options['lexical-only']});
    assert.equal(result.original,entry.input);
    return {result,ms:performance.now()-start};
  }catch(error){
    return {result:null,ms:performance.now()-start,error:{name:error.name,message:error.message}};
  }
}
function fieldChecks(result,expected) {
  if(!result)return Object.fromEntries(countedFields.map(key=>[key,{status:'exception',actual:null}]));
  return Object.fromEntries(countedFields.map(key=>{
    const actual=result.fields[key];
    return [key,{status:fieldVerdict(key,actual,expected.fields[key],expected.requiresAbstention),actual}];
  }));
}

const badSuggestion = value => ['incompatible','hors contexte','non qualifiée'].includes(value);
function disposition(expected,fields,suggestion,error) {
  const checks=Object.values(fields);
  if(error||checks.some(field=>field.status==='erroné')||badSuggestion(suggestion.status)||fields.name.status==='omis')return 'à corriger';
  if(expected.requiresAbstention)return 'à clarifier';
  if(checks.some(field=>['omis','partiel','non représentable'].includes(field.status)))return 'à compléter';
  return 'directement utilisable';
}
function recordAnomalies(row) {
  const errors=[];
  const {entry,expected,primary,checks,suggestion}=row;
  const {result,error}=primary;
  if(error)return [{code:'exception',severity:'P1',field:'moteur'}];
  if(suggestion.status==='hors contexte')errors.push({code:'suggestion interdite par le contexte',severity:'P1',field:'suggestion'});
  if(suggestion.status==='incompatible'){
    const code=expected.requiresAbstention?'suggestion malgré ambiguïté':'suggestion de variante incompatible';
    errors.push({code,severity:'P1',field:'suggestion'});
  }
  if(suggestion.status==='non qualifiée')errors.push({code:'suggestion hors liste validée',severity:'P2',field:'suggestion'});
  if(suggestion.status==='omise')errors.push({code:'suggestion compatible omise',severity:'P3',field:'suggestion'});
  if(checks.name.status==='erroné'){
    const code=result.fields.name?.source==='suggested'?'identité proposée erronée':
      entry.kind==='description libre'||entry.kind==='contexte parasite'||entry.kind==='négation valide'?
        'description reprise sans nom fonctionnel':'nom non reconnu';
    errors.push({code,severity:'P2',field:'name'});
  }
  for(const key of countedFields.filter(value=>value!=='name')){
    const field=checks[key];
    const expectedValue=expected.fields[key].value;
    if(field.status==='erroné'){
      let code=key+' erroné';
      if(key==='equipment_id'){
        code=field.actual.value===expected.negatedEquipment?'matériel explicitement exclu':
          isEmpty(expectedValue)?'matériel renseigné sans preuve suffisante':'matériel confondu';
      }
      errors.push({code,severity:key==='movement_side'||key==='equipment_id'||key==='tracking_mode'?'P2':'P3',field:key});
    }
    if(field.status==='omis')errors.push({code:key+' non détecté',severity:'P3',field:key});
    if(['partiel','non représentable'].includes(field.status))errors.push({code:expected.fields[key].limitation,severity:'P3',field:key});
  }
  return errors;
}

const count = (rows,key) => {
  const result={};
  for(const row of rows){const value=key(row);result[value]=(result[value]??0)+1;}
  return result;
};
const between = (numerator,denominator) => ({
  n:numerator,d:denominator,pct:denominator?Number((100*numerator/denominator).toFixed(2)):null,
});
function latency(times) {
  const sorted=times.slice().sort((a,b)=>a-b);
  const rounded=x=>x==null?null:Number(x.toFixed(3));
  const percentile=value=>rounded(sorted[Math.max(0,Math.ceil(value*sorted.length)-1)]);
  return {min:percentile(0),p50:percentile(.5),p95:percentile(.95),p99:percentile(.99),max:percentile(1),
    mean:rounded(sorted.reduce((sum,value)=>sum+value,0)/sorted.length)};
}
function suggestStats(suggestions) {
  const shown=suggestions.filter(x=>x.id).length;
  const accepted=suggestions.filter(x=>x.status==='acceptée').length;
  const eligibleCases=suggestions.filter(x=>x.eligible.length).length;
  return {shown,accepted,eligible:eligibleCases,precision:between(accepted,shown),coverage:between(accepted,eligibleCases),
    outcomes:count(suggestions,x=>x.status)};
}
function aggregate(rows) {
  const assessed=rows.filter(row=>!row.expected.requiresAbstention);
  const unclear=rows.filter(row=>row.expected.requiresAbstention);
  const fields={};
  for(const key of countedFields){
    const evaluated=rows.map(row=>({status:row.checks[key].status,evidence:row.expected.fields[key].source,
      expected:row.expected.fields[key].value,limitation:row.expected.fields[key].limitation}));
    const knowable=evaluated.filter(x=>!isEmpty(x.expected)&&!x.limitation);
    const supplied=evaluated.filter(x=>!['abstention','omis','non représentable','exception'].includes(x.status));
    const correct=evaluated.filter(x=>['correct','orthographe proche'].includes(x.status));
    fields[key]={outcomes:count(evaluated,x=>x.status),known:knowable.length,
      completeness:between(correct.length,knowable.length),
      precision:between(correct.length,supplied.length),
      missingRate:between(knowable.filter(x=>x.status==='omis').length,knowable.length),
      wrongRate:between(supplied.filter(x=>x.status==='erroné').length,supplied.length),
      perEvidence:Object.fromEntries(['explicite','déduite','contexte','inconnue'].map(evidence=>[
        evidence,count(evaluated.filter(x=>x.evidence===evidence),x=>x.status),
      ]))};
  }
  const knownFields=Object.values(fields).reduce((sum,f)=>sum+f.known,0);
  const wrong=Object.values(fields).reduce((sum,f)=>sum+(f.outcomes.erroné??0),0);
  const omitted=Object.values(fields).reduce((sum,f)=>sum+(f.outcomes.omis??0),0);
  const badOnUnknown=rows.reduce((sum,row)=>sum+countedFields.filter(key=>row.expected.fields[key].source==='inconnue'&&
    row.checks[key].status==='erroné').length,0);
  const suppliedFields=Object.values(fields).reduce((sum,f)=>sum+f.precision.d,0);
  return {cases:rows.length,recognition:between(assessed.filter(row=>['correct','orthographe proche'].includes(row.checks.name.status)).length,assessed.length),
    justifiedAbstention:between(unclear.filter(row=>row.checks.name.status==='abstention'&&!row.suggestion.id).length,unclear.length),
    fullyCalibratedAbstention:between(unclear.filter(row=>row.checks.name.status==='abstention'&&!row.suggestion.id&&
      Object.values(row.checks).every(check=>!['erroné','exception'].includes(check.status))).length,unclear.length),
    direct:between(rows.filter(row=>row.disposition==='directement utilisable').length,rows.length),
    correction:between(rows.filter(row=>row.disposition==='à corriger').length,rows.length),
    dispositions:count(rows,row=>row.disposition),knownFields,wrong,omitted,badOnUnknown,
    expectedMissingRate:between(omitted,knownFields), suppliedWrongRate:between(wrong,suppliedFields),
    fields,suggestions:suggestStats(rows.map(row=>row.suggestion)),exceptions:rows.filter(row=>row.primary.error).length,
    latencyMs:latency(rows.map(row=>row.primary.ms))};
}
function segment(rows,key) {
  const buckets=new Map();
  for(const row of rows){
    const values=key(row.entry);
    for(const value of (Array.isArray(values)?values:[values])){
      if(!buckets.has(value))buckets.set(value,[]);
      buckets.get(value).push(row);
    }
  }
  return Object.fromEntries([...buckets.entries()].sort(([a],[b])=>a.localeCompare(b,'fr')).map(([name,value])=>[name,aggregate(value)]));
}
const csvCell = value => {
  if(value==null)return '';
  const text=typeof value==='object'?JSON.stringify(value):String(value);
  return /[",\r\n]/.test(text)?'"'+text.replace(/"/g,'""')+'"':text;
};
function csv(headers,rows) {
  return [headers,...rows].map(row=>row.map(csvCell).join(',')).join('\n')+'\n';
}
const flatten = (calldata,original) => {
  if(calldata.error)return {ms:calldata.ms,error:calldata.error};
  const {result}=calldata;
  const changes=Object.fromEntries(Object.entries(result.fields).filter(([key,value])=>
    JSON.stringify(value)!==JSON.stringify(original?.fields[key])));
  return {ms:calldata.ms,suggestionId:result.suggestion?.id??null,changedFields:changes};
};

async function main(){
  const [catalogue,supply] = await Promise.all([getRoutineCatalogue(),
    (getPersonalRoutineEquipmentCatalog??getEquipmentCatalog)()]);
  assert.equal(catalogue.length,402);
  assert.equal(supply.length,getPersonalRoutineEquipmentCatalog?53:52);
  const fullEquipment=raw.equipment.map(item=>supply.find(entry=>entry.id===item.id)??item);
  assert.equal(fullEquipment.length,53);
  const startedAt=new Date().toISOString();
  const rows=[];
  for(const [index,entry] of corpus.entries()){
    const expected=expectations[index];
    const primary=measured(entry,entry.category,entry.format,catalogue,supply);
    const full=measured(entry,entry.category,entry.format,catalogue,fullEquipment);
    const checks=fieldChecks(primary.result,expected);
    const suggestion=suggestionVerdict(primary.result,expected,entry.category,entry.format);
    const row={entry,expected,primary,checks,suggestion,disposition:disposition(expected,checks,suggestion,primary.error),
      rerun53:{...flatten(full,primary.result),checks:fieldChecks(full.result,expected),suggestion:suggestionVerdict(full.result,expected,entry.category,entry.format)}};
    row.anomalies=recordAnomalies(row);
    rows.push(row);
  }
  console.error(corpus.length+' entrées analysées avec le service de production.');
  const contextStats=Object.fromEntries(categories.flatMap(category=>formats.map(format=>[category+'/'+format,[]])));
  const totalContextTime=[];
  let contextFailures=0;
  for(const [index,row] of rows.entries()){
    row.contexts={};
    for(const category of categories)for(const format of formats){
      const key=category+'/'+format;
      const isPrimary=category===row.entry.category&&format===row.entry.format;
      if(options['primary-only']&&!isPrimary)continue;
      const call=isPrimary?row.primary:measured(row.entry,category,format,catalogue,supply);
      const verdict=isPrimary?row.suggestion:suggestionVerdict(call.result,row.expected,category,format);
      row.contexts[key]={...flatten(call,row.primary.result),verdict};
      contextStats[key].push(verdict);
      if(call.error)contextFailures++;
      totalContextTime.push(call.ms);
    }
    if((index+1)%100===0)console.error('Contextes : '+(index+1)+'/1000');
  }
  const differences53=rows.filter(row=>row.rerun53.error||Object.keys(row.rerun53.changedFields).length||
    row.rerun53.suggestionId!==row.suggestion.id);
  const caseById=new Map(rows.filter(row=>row.entry.kind==='titre exact').map(row=>[row.entry.variant,row]));
  const pairedTypos=rows.filter(row=>row.entry.kind==='faute de frappe').map(row=>{
    const clean=caseById.get(row.entry.variant);
    const isRecognized=item=>['correct','orthographe proche'].includes(item.checks.name.status);
    return {clean:clean.entry.id,noisy:row.entry.id,cleanRecognized:isRecognized(clean),noisyRecognized:isRecognized(row)};
  });
  const result={
    metadata:{revision:engineRevision,seed:frozen.seed,startedAt,finishedAt:new Date().toISOString(),
      node:process.version,cpu:os.cpus()[0].model,transport:'snapshot intégral DEV chargé par les adaptateurs de production',
      effectiveEquipment:supply.length,mode:options['lexical-only']?'lexical':'production',
      contextRuns:totalContextTime.length,engineCalls:totalContextTime.length+rows.length},
    overall:aggregate(rows),
    byCategory:segment(rows,entry=>entry.group),
    byArea:segment(rows,entry=>entry.area),
    byEquipment:segment(rows,entry=>entry.equipment.length?entry.equipment:['aucun matériel annoté']),
    byEntryType:segment(rows,entry=>entry.kind),
    byDifficulty:segment(rows,entry=>entry.difficulty),
    byPresence:segment(rows,entry=>entry.presence),
    byCategoryPresence:segment(rows,entry=>entry.group+'/'+entry.presence),
    contexts:{runs:totalContextTime.length,errors:contextFailures,latencyMs:latency(totalContextTime),
      byContext:Object.fromEntries(Object.entries(contextStats).map(([context,suggestions])=>[context,suggestStats(suggestions)])),
      ...suggestStats(Object.values(contextStats).flat())},
    fullEquipment:{count:fullEquipment.length,changed:differences53.length,changedIds:differences53.map(row=>row.entry.id),
      equipmentOutcomes:count(rows,row=>row.rerun53.checks.equipment_id.status),exceptions:rows.filter(row=>row.rerun53.error).length},
    pairedTypos:{total:pairedTypos.length,outcomes:count(pairedTypos,x=>String(x.cleanRecognized)+'→'+String(x.noisyRecognized)),cases:pairedTypos},
  };
  const anomalies=new Map();
  for(const row of rows)for(const anomaly of row.anomalies){
    const item=anomalies.get(anomaly.code)??{...anomaly,incidences:0,perCategory:{},examples:[]};
    item.incidences++;
    item.perCategory[row.entry.group]=(item.perCategory[row.entry.group]??0)+1;
    if(item.examples.length<5)item.examples.push(row.entry.id);
    anomalies.set(anomaly.code,item);
  }
  result.anomalies=[...anomalies.values()].sort((a,b)=>a.severity.localeCompare(b.severity)||b.incidences-a.incidences);
  const json=result=>JSON.stringify(result,null,2);
  // One line per complete case preserves the input, raw primary result, expected values, findings and contexts.
  write('resultats.json','{\n  "summary": '+json(result).replace(/\n/g,'\n  ')+',\n  "cases": [\n'+
    rows.map(row=>'    '+JSON.stringify(row)).join(',\n')+'\n  ]\n}\n');
  writeJson('indicateurs.json',result);
  const headers=['id','saisie','catégorie','format','variante','zone','type','difficulté','catalogue','matériel',
    'état','ms','exception','suggestion','suggestion_état','suggestions_acceptables','suggestions_incompatibles',
    ...countedFields.flatMap(key=>[key+'_attendu',key+'_preuve',key+'_brut',key+'_source_brute',key+'_écart']),
    'effort_attendu','anomalies','contextes_suggestions','comparatif_53'];
  write('resultats.csv',csv(headers,rows.map(row=>[
    row.entry.id,row.entry.input,row.entry.group,row.entry.format,row.entry.variant,row.entry.area,row.entry.kind,
    row.entry.difficulty,row.entry.presence,row.entry.equipment,row.disposition,row.primary.ms,row.primary.error?.message,
    row.suggestion.id,row.suggestion.status,row.expected.suggestions.acceptable,row.expected.suggestions.incompatible,
    ...countedFields.flatMap(key=>[row.expected.fields[key].value,row.expected.fields[key].source,row.checks[key].actual?.value,
      row.checks[key].actual?.source,row.checks[key].status]),
    row.expected.effort.value,row.anomalies.map(a=>a.code),Object.fromEntries(Object.entries(row.contexts).map(([key,value])=>
      [key,[value.suggestionId,value.verdict.status]])),row.rerun53,
  ])));
  console.log(JSON.stringify({cases:rows.length,engineCalls:result.metadata.engineCalls,recognition:result.overall.recognition,
    direct:result.overall.direct,exceptions:result.overall.exceptions,contextExceptions:contextFailures,latencyMs:result.overall.latencyMs}));
  assert.equal(totalContextTime.length,corpus.length*(options['primary-only']?1:16));
}

main().catch(error=>{console.error(error);process.exitCode=1;});
