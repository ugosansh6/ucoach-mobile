const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const {performance} = require('node:perf_hooks');
const {snapshot,sourceLoader}=require('../qa-routine-recognition-common.cjs');

const load=sourceLoader();
const {languageText,lexicalTerms}=load('services/routineExerciseLanguage.js');
const {exerciseNameSearchAliases}=load('utils/exerciseNames.js');
const {eligibleRecognitionCandidates}=load('services/personalRoutineExerciseAnalysis.js');
const read=filename=>JSON.parse(fs.readFileSync(filename,'utf8'));
const lines=filename=>fs.readFileSync(filename,'utf8').trimEnd().split('\n').map(JSON.parse);
const root=path.resolve(__dirname,'../../docs/qa/mes-routines');
const raw=snapshot();
const catalogue=raw.sport.map(row=>({
  id:row.id,name:row.display_name??row.name,originalName:row.name,bodyRegion:row.body_region,
  trackingModes:row.tracking_modes,movementSide:row.movement_side,description:row.description,
  equipmentIds:raw.links.filter(link=>link.exercise_id===row.id).map(link=>link.equipment_id),
  family:row.exercise_family,pattern:row.movement_pattern,instructions:row.instructions,
})).concat(raw.dedicated.map(row=>({
  id:row.id,name:row.name_fr,originalName:row.name_en,routineOnly:true,routineCategories:row.categories,
  nameEntry:{fr:row.name_fr,en:row.name_en,aliases:row.aliases,priority:'fr'},
  bodyRegion:row.body_region,trackingModes:row.tracking_modes,movementSide:row.movement_side,
  description:row.description,instructions:row.instructions,variantOf:row.variant_of,
  equipmentIds:row.equipment_id?[row.equipment_id]:[],equipmentOptional:row.equipment_optional,family:row.family,
})));
const stop=new Set('pour contre puis mais aller faire geste exercice utilise utilisé seconde secondes comme nom mon ma air seul seulement sans'.split(' '));
const terms=text=>lexicalTerms(text??'').filter(token=>token.length>2&&!stop.has(token));
const three=text=>{
  const result=new Set();
  for(const word of languageText(text??'').split(' ')){
    if(word.length<3)continue;
    const padded='^'+word+'$';
    for(let i=0;i<padded.length-2;i++)result.add(padded.slice(i,i+3));
  }
  return result;
};
const count=words=>{
  const result=new Map();
  for(const word of words)result.set(word,(result.get(word)??0)+1);
  return result;
};
const title=row=>[row.name,row.originalName,...exerciseNameSearchAliases(row)].filter(Boolean);
const documents=catalogue.map(row=>{
  const names=[...new Set(title(row))];
  const titleTerms=names.flatMap(terms);
  const detailTerms=terms([row.description,row.instructions,row.family,row.pattern,row.bodyRegion].filter(Boolean).join(' '));
  const tf=count(titleTerms.concat(titleTerms,titleTerms,detailTerms));
  return {id:row.id,tf,length:[...tf.values()].reduce((a,b)=>a+b,0),trigrams:three(names.join(' '))};
});
const mean=documents.reduce((sum,row)=>sum+row.length,0)/documents.length;
const df=count(documents.flatMap(row=>[...row.tf.keys()]));
const idf=token=>Math.log(1+(documents.length-(df.get(token)??0)+0.5)/((df.get(token)??0)+0.5));
const totals=(rows,selector)=>rows.reduce((sum,row)=>sum+Number(Boolean(selector(row))),0);
const sorted=rows=>rows.sort((a,b)=>b.score-a.score||a.id.localeCompare(b.id));

function lexicalRanks(text){
  const words=[...new Set(terms(text))];
  const trigrams=three(text);
  const rows=documents.map(doc=>{
    let score=0,tfidf=0;
    for(const word of words){
      const tf=doc.tf.get(word);
      if(!tf)continue;
      score+=idf(word)*tf*2.2/(tf+1.2*(0.25+0.75*doc.length/mean));
      tfidf+=idf(word)*(1+Math.log(tf));
    }
    const overlap=[...trigrams].filter(token=>doc.trigrams.has(token)).length;
    return {id:doc.id,score,tfidf:tfidf/Math.sqrt(doc.length||1),
      trigram:(2*overlap)/(trigrams.size+doc.trigrams.size||1)};
  });
  return {bm25:sorted(rows.map(row=>({id:row.id,score:row.score}))),
    tfidf:sorted(rows.map(row=>({id:row.id,score:row.tfidf}))),
    ngram:sorted(rows.map(row=>({id:row.id,score:row.trigram})))};
}
const rate=(n,d)=>({n,d,pct:d?100*n/d:null});
const good=status=>['correct','orthographe proche'].includes(status);
const rank=(list,ids)=>list.findIndex(item=>ids.includes(item.id))+1||null;
const percentile=(numbers,p)=>numbers.length?numbers.slice().sort((a,b)=>a-b)[Math.ceil(numbers.length*p)-1]:null;
const known=(caseRow,id)=>{
  if(!id)return 'abstention';
  if(!caseRow.allowed.includes(id))return 'hors contexte';
  if(caseRow.expected.requiresAbstention||caseRow.expected.suggestions.incompatible.includes(id))return 'incompatible';
  return caseRow.accepted.includes(id)?'acceptée':'non qualifiée';
};

function scores(rows,key,baseline=false){
  const shown=rows.filter(row=>row[key].id);
  const accepted=shown.filter(row=>row[key].status==='acceptée');
  const possible=rows.filter(row=>row.accepted.length);
  const eligibleName=rows.filter(row=>!row.expected.requiresAbstention);
  const identified=eligibleName.filter(row=>row[key].nameCorrect);
  const descriptions=eligibleName.filter(row=>row.input.kind==='description libre');
  const absent=eligibleName.filter(row=>row.input.presence==='variante non référencée');
  const first=possible.map(row=>row[key].firstCompatible).filter(Boolean);
  return {cases:rows.length,name:rate(identified.length,eligibleName.length),
    free:rate(totals(descriptions,row=>row[key].nameCorrect),descriptions.length),
    absent:rate(totals(absent,row=>row[key].nameCorrect),absent.length),
    shown:shown.length,accepted:accepted.length,precision:rate(accepted.length,shown.length),coverage:rate(accepted.length,possible.length),
    incompatible:totals(shown,row=>row[key].status==='incompatible'),offContext:totals(shown,row=>row[key].status==='hors contexte'),
    unreviewed:totals(shown,row=>row[key].status==='non qualifiée'),
    firstCompatibleRank:{top1:rate(first.filter(value=>value===1).length,possible.length),
      top5:rate(first.filter(value=>value<=5).length,possible.length),
      mrr:possible.length?first.reduce((sum,value)=>sum+1/value,0)/possible.length:null,p50:percentile(first,.5)},
    latencyMs:baseline?{p50:percentile(rows.map(row=>row[key].ms).filter(Number.isFinite),.5)}:null};
}

function engine(data,expected){
  const sample=data.get(expected.id);
  if(!sample)throw Error('Missing engine case '+expected.id);
  return {id:sample.suggestion.id,ms:sample.primary.ms,nameCorrect:good(sample.checks.name.status),
    nameSource:sample.checks.name.actual?.source??null,firstCompatible:sample.suggestion.status==='acceptée'?1:null};
}
function main(){
  const [corpus,expectedFile,allowedFile,baseFile,lexFile,improvedFile,embeddingsFile,output]=process.argv.slice(2);
  assert.ok(output,'Usage: retrieval.cjs corpus expected eligibility wave1 wave2lex wave2 vectors output-dir');
  const em=read(embeddingsFile);
  const vectorMap=new Map(em.cases);
  const toMap=file=>new Map(read(file).cases.map(row=>[row.entry.id,row]));
  const [wave1,wave2lex,wave2]=[baseFile,lexFile,improvedFile].map(toMap);
  const availability=read(allowedFile);
  const expectations=new Map(lines(expectedFile).map(row=>[row.id,row]));
  const rows=[];
  for(const input of lines(corpus)){
    const expected=expectations.get(input.id);
    const allowed=availability[input.category][input.format];
    const accepted=expected.suggestions.acceptable.filter(id=>allowed.includes(id));
    const a=engine(wave1,expected);
    const c=engine(wave2,expected);
    const fallbackLexical=engine(wave2lex,expected);
    const start=performance.now();
    const ranks=lexicalRanks(input.input);
    const byContext=list=>list.filter(item=>allowed.includes(item.id));
    const ranked=Object.fromEntries(Object.entries(ranks).map(([key,list])=>[key,byContext(list)]));
    const vectorScores=vectorMap.get(input.id);
    assert.ok(vectorScores?.length===em.catalogueIds.length,input.id);
    const vector=byContext(sorted(em.catalogueIds.map((id,i)=>({id,score:vectorScores[i]}))));
    const acceptedRules=new Set(eligibleRecognitionCandidates(input.input,{
      catalogue,equipment:raw.equipment,category:input.category,mechanic:input.format,
    }));
    const lex=ranked.bm25.filter(item=>item.score>0);
    // Top similarity is a laboratory ceiling. It proposes an identity even for an
    // absent exercise. The hybrid needs independent channel agreement and a veto pass.
    const d={id:vector[0]?.id??null,firstCompatible:rank(vector,accepted),
      nameCorrect:accepted.includes(vector[0]?.id)};
    const lexTop=lex[0], lexNext=lex[1], vectorTop=vector[0], vectorNext=vector[1];
    const lexicalMargin=lexTop&&lexNext?lexTop.score/lexNext.score:0;
    const vectorMargin=vectorTop&&vectorNext?vectorTop.score-vectorNext.score:0;
    const lexicalChoice=lexicalMargin>=1.30&&lexTop.score>=9&&acceptedRules.has(lexTop.id)?lexTop.id:null;
    const b={...fallbackLexical,id:fallbackLexical.id??lexicalChoice,
      nameCorrect:fallbackLexical.nameCorrect||accepted.includes(lexicalChoice),
      firstCompatible:rank(lex,accepted)};
    const same=lexTop?.id&&lexTop.id===vectorTop?.id;
    const fallback=same&&lexicalMargin>=1.13&&vectorMargin>=.035&&vectorTop.score>=.79&&acceptedRules.has(lexTop.id)?lexTop.id:null;
    const e={id:c.id??fallback,firstCompatible:rank(vector.filter(item=>acceptedRules.has(item.id)),accepted),
      nameCorrect:c.nameCorrect||accepted.includes(fallback),ms:performance.now()-start};
    const row={input,expected,allowed,accepted,A:a,B:b,C:c,D:d,E:e,
      ranks:{bm25:rank(lex,accepted),tfidf:rank(ranked.tfidf.filter(item=>item.score>0),accepted),
        ngram:rank(ranked.ngram.filter(item=>item.score>0),accepted)},
      evidence:{lexicalMargin,vectorMargin,topBM25:lex.slice(0,5),topVector:vector.slice(0,5)}};
    for(const key of ['A','B','C','D','E'])row[key].status=known(row,row[key].id);
    rows.push(row);
  }
  const metrics={};
  for(const key of ['A','B','C','D','E'])metrics[key]=scores(rows,key,['A','B','C','E'].includes(key));
  const evaluated=rows.filter(row=>row.accepted.length);
  const search=Object.fromEntries(['bm25','tfidf','ngram'].map(key=>{
    const found=evaluated.map(row=>row.ranks[key]).filter(Boolean);
    return [key,{hit1:rate(found.filter(rank=>rank===1).length,evaluated.length),
      hit5:rate(found.filter(rank=>rank<=5).length,evaluated.length),
      mrr:evaluated.length?found.reduce((sum,value)=>sum+1/value,0)/evaluated.length:null}];
  }));
  const breakdown=field=>Object.fromEntries([...new Set(rows.map(row=>row.input[field]))].map(value=>{
    const group=rows.filter(row=>row.input[field]===value);
    return [value,Object.fromEntries(['A','B','C','D','E'].map(key=>[key,scores(group,key)]))];
  }));
  const summary={metrics,search,model:em.metrics,breakdown:{
    group:breakdown('group'),kind:breakdown('kind'),area:breakdown('area'),difficulty:breakdown('difficulty'),presence:breakdown('presence'),
  }};
  fs.mkdirSync(output,{recursive:true});
  fs.writeFileSync(path.join(output,'retrieval-summary.json'),JSON.stringify(summary,null,2)+'\n');
  fs.writeFileSync(path.join(output,'retrieval-cases.jsonl'),rows.map(row=>JSON.stringify(row)).join('\n')+'\n');
  const csv=value=>'"'+String(value??'').replaceAll('"','""')+'"';
  const columns=['id','catégorie','région','saisie',...['A','B','C','D','E'].flatMap(key=>[key+' ID',key+' statut',key+' premier acceptable',key+' nom correct'])];
  fs.writeFileSync(path.join(output,'retrieval-cases.csv'),[columns,...rows.map(row=>[
    row.input.id,row.input.group,row.input.area,row.input.input,...['A','B','C','D','E'].flatMap(key=>
      [row[key].id,row[key].status,row[key].firstCompatible,row[key].nameCorrect]),
  ])].map(row=>row.map(csv).join(',')).join('\n')+'\n');
  console.log(JSON.stringify({metrics,search}));
}
main();
