import {exerciseNameSearchAliases,normalizeExerciseSearch,resolveExerciseNames} from '../utils/exerciseNames';
import {exerciseMovementLabel} from '../utils/exerciseCatalogue';
import {pickerZones} from '../utils/composerPickerPresentation';
import {ROUTINE_CATALOGUE_IDS,routineIntervalCompatible,routinePrescriptionFor,selectRoutineCatalogue} from './routineCatalogue';
import {isIntervalRoutine,ROUTINE_CATEGORIES} from './routineContract';

// Only labels and synonyms for values the existing routine contract can express.
const categoryLabels = {
  MOBILITY:/\b(?:mobilite|mobilitee|mobility)\b/,
  CORE:/\b(?:abdos?|gainage|gainag|core)\b/,
  PHYSIO:/\b(?:kine|physio|physiotherapie|reeducation|reeduque)\b/,
  CONDITIONING:/\b(?:cardio|conditionn?ing|conditionnement)\b/,
};
const regionLabels = {
  Back:/\b(?:dos|lombaire|thoracique|colonne)\b/,
  Core:/\b(?:abdos?|abdominaux|ventre|gainage|gainag|tronc|core)\b/,
  Lower:/\b(?:hanche|jambe|cheville|genou|genoux|mollet|talon|pied|fesse|hip|ankle|knee|leg|calf|feet)\b/,
  Upper:/\b(?:epaule|coude|poignet|bras|pectoral|shoulder|wrist|elbow|arm)\b/,
  'Full Body':/\b(?:corps entier|full body)\b/,
};
const positions = {
  standing:/\b(?:debout|standing)\b/,
  seated:/\b(?:assi|assise|seated|sitting)\b/,
  lying:/\b(?:allonge|allongee|couche|couchee|supine|prone|lying)\b/,
  kneeling:/\b(?:a genoux|kneeling)\b/,
  quadruped:/\b(?:quatre pattes|quatre appuis|quadruped)\b/,
};
const opposingDirections = [
  [/\babduction\b/, /\badduction\b/],
  [/\brotation externe\b/, /\brotation interne\b/],
  [/\bflexion\b/, /\bextension\b/],
];
const variantConstraints = {
  ankleWeight:/\b(?:lest(?:e|ee)? (?:de |a la |aux )?cheville|cheville leste|ankle weight)\b/,
  isometric:/\b(?:isometric|isometrique|statique|static|sans (?:aucun )?mouvement|immobile)\b/,
  eccentric:/\b(?:excentrique|eccentric|descente lente)\b/,
  assistance:/\b(?:assiste|assistee|assisted|avec aide)\b/,
  instability:/\b(?:swiss ball|wobble board|plateau proprioceptif|sur coussin)\b/,
};
const equipmentAliases = {
  E00:['sans matériel','poids du corps','bodyweight','no equipment'],
  E03:['haltère','dumbbell','db'],
  E04:['kettlebell','kb'],
  E05:['élastique','élastik','resistance band','elastic band','mini band'],
  E08:['banc','bench'],
  E20:['chaise','chair'],
  E22:['anneau','anneaux','rings','gymnastic rings'],
};
const ignoredWords = new Set(('a au aux avec c ce ces comme d dans de des du en et for i je j la le les l ma me mes mon of on par pendant pour puis que s sa sans se son sur the to un une vais vers y fais fait passe mouvement exercice repetitions repetition maintiens maintien distance repetition secondes seconde minutes minute chrono chronometre droite gauche repetitions reps').split(' '));
const singular = word => word.length>3 && word!=='sans' ? word.replace(/s$/,'') : word;
const words = text => normalizeExerciseSearch(text).split(' ').filter(Boolean).map(singular);
const phrase = text => words(text).join(' ');
const terms = text => words(text).filter(word=>!ignoredWords.has(word)&&!/^[0-9]+$/.test(word));
const hasWords = (text,part) => Boolean(part)&&(' '+text+' ').includes(' '+part+' ');
const hits = (dictionary,text) => Object.entries(dictionary).filter(([,pattern])=>pattern.test(text)).map(([key])=>key);
const field = (value=null,source=null) => ({value,source});

function nearWord(input,target) {
  if(input===target)return true;
  if(Math.min(input.length,target.length)<4||Math.abs(input.length-target.length)>1)return false;
  let left=0,right=0,errors=0;
  while(left<input.length&&right<target.length){
    if(input[left]===target[right]){left++;right++;continue;}
    if(++errors>1)return false;
    if(input.length===target.length){
      if(input[left]===target[right+1]&&input[left+1]===target[right]){left+=2;right+=2;}
      else {left++;right++;}
    }else if(input.length>target.length)left++;
    else right++;
  }
  return errors+input.length-left+target.length-right<=1;
}

function readExplicit(text,equipment) {
  const areaText=text.replace(/\b(?:a genoux|bent knee|au pied|entre les genoux)\b/g,' ');
  const categories=hits(categoryLabels,text);
  const categoryConflict=(categories.length>1&&/\bou\b/.test(text))||categories.includes('PHYSIO')&&categories.length>1;
  const regions=hits(regionLabels,categoryConflict?areaText.replace(/\b(?:gainage|gainag|core|abdo)\b/g,' '):areaText);
  const gearText=text.replace(/\bstep up\b/g,' ');
  const mentionedWith=gearText.match(/\bavec (.+)$/)?.[1];
  const optionalEquipment=/\b(?:avec ou sans|with or without)\b/.test(gearText);
  const noEquipment=!optionalEquipment&&equipmentAliases.E00.some(label=>hasWords(gearText,phrase(label)));
  const excludedEquipment=new Set(equipment.flatMap(item=>{
    if(item.id==='E00')return [];
    const labels=[item.name,...(equipmentAliases[item.id]??[])].map(phrase).filter(Boolean);
    return noEquipment||labels.some(key=>new RegExp('(?:^| )(?:sans|without|pas(?: de| d| du)?|ni|no) (?:aucun |aucune |un |une |de |d |the )?'+key+'(?: |$)').test(gearText))
      ?[item.id]:[];
  }));
  const gear=equipment.filter(item=>{
    if(optionalEquipment||excludedEquipment.has(item.id))return false;
    const names=item.id==='E00'?equipmentAliases.E00:[item.name,...(equipmentAliases[item.id]??[])];
    return names.some(label=>{
      const key=phrase(label);
      return hasWords(gearText,key)&&(!new RegExp('(?:^| )sans (?:aucun |aucune |un |une |de |d )?'+key+'(?: |$)').test(gearText)||item.id==='E00');
    });
  });
  const onlySupport=gear.length===1&&['E08','E20'].includes(gear[0].id);
  const unrecognizedAccessory=Boolean(mentionedWith&&onlySupport&&!hasWords(mentionedWith,phrase(gear[0].name))&&
    !(equipmentAliases[gear[0].id]??[]).some(value=>hasWords(mentionedWith,phrase(value))));
  const units=[
    /\b(?:repetition|rep)\b/.test(text)&&'reps',
    /\b(?:maintien|maintien[st]?|tien[st]|hold|chronometre|seconde|minute)\b|\b\d+ s\b/.test(text)&&'time',
    /\b(?:distance|metre|kilometre)\b|\b\d+ (?:m|km)\b/.test(text)&&'distance',
  ].filter(Boolean);
  const sideAlternates=/\b(?:alterne|alternant|alternance|alternating)\b/.test(text);
  const sideTogether=/\b(?:bilateral|bilaterale|bilateraux|simultanement|en meme temp|ensemble)\b/.test(text);
  const sideOne=/\b(?:unilateral|unilaterale|unipodal|une jambe a la foi|un bra a la foi|un seul bra|une seule jambe|jambe gauche|jambe droite|seul cote|un cote|un seul pied)\b/.test(text)
    || /\b(?:extension|flexion|leve|releve|levee) (?:du |de |d |un )?bra (?:gauche|droit)\b/.test(text);
  const explicitSides=[
    sideAlternates&&'alternating',sideTogether&&'bilateral',
    sideOne&&(!sideAlternates||/\b(?:unilateral|unipodal)\b/.test(text))&&'unilateral',
  ].filter(Boolean);
  const negatedOnly=/^(?:(?:surtout |non |merci )?pas (?:le|la|les|un|une)|ni |(?:ne |n )?(?:fai|veux|met) (?:plus|pa) )/.test(normalizeExerciseSearch(text))
    && !/\b(?:mais|but)\b/.test(text);
  const positivePositions=text.replace(/\b(?:pas|non|not) (?:debout|assis|assi|assise|standing|seated|a genoux)\b/g,' ');
  const sourcePositions=hits(positions,positivePositions);
  const opposing=opposingDirections.some(([a,b])=>a.test(text)&&b.test(text)&&/\bou\b/.test(text));
  return {
    body_region:negatedOnly?[]:regions,
    categories:categoryConflict?[]:categories,
    equipment_id:unrecognizedAccessory?[]:gear.map(item=>item.id),
    excludedEquipment,
    optionalEquipment,
    unrecognizedAccessory,
    tracking_mode:negatedOnly?[]:units,
    movement_side:explicitSides,
    positions:sourcePositions,
    variantConstraints:hits(variantConstraints,text),
    conflicting:opposing||categoryConflict||gear.length>1||units.length>1||explicitSides.length>1||
      (sourcePositions.length>1&&/\bou\b/.test(text))||negatedOnly,
  };
}

function candidateLabels(row) {
  return [...new Set([row.name,row.originalName,...exerciseNameSearchAliases(row)].filter(Boolean))];
}

function rankCandidate(row,query,input,source) {
  const aliasScores=candidateLabels(row).map(label=>{
    const alias=phrase(label);
    if(alias===query||alias.replaceAll(' ','')===query.replaceAll(' ',''))return {score:120,identity:true};
    const target=terms(label);
    if(!target.length)return {score:0,identity:false};
    const overlap=target.filter(word=>input.some(token=>token===word||(input.length<=12&&nearWord(token,word)))).length;
    const equivalent=overlap===target.length&&input.length===target.length&&target.length>1;
    if(equivalent)return {score:105,identity:true};
    // A name fragment must identify the movement, not equipment or a single generic word.
    if(overlap<2)return {score:0,identity:false};
    const aliasCoverage=overlap/target.length,inputCoverage=overlap/input.length;
    const anchored=hasWords(query,alias);
    return {score:Math.round(70*aliasCoverage+24*inputCoverage+(anchored?4:0)),identity:false,anchored};
  });
  const strongest=aliasScores.sort((a,b)=>b.score-a.score)[0];
  if(!strongest?.score)return null;
  const referenceText=phrase([row.name,row.originalName,row.description,row.instructions??''].join(' '));
  if(source.variantConstraints.some(key=>!variantConstraints[key].test(referenceText)&&
    !(key==='isometric'&&row.trackingModes?.length===1&&row.trackingModes[0]==='time'&&/\b(?:hold|maintien|garde|reste)\b/.test(referenceText))))return null;
  const namedPositions=hits(positions,phrase([row.name,row.originalName].join(' ')));
  const rowPositions=namedPositions.length?namedPositions:hits(positions,phrase(row.description));
  if(source.positions.length===1&&!rowPositions.includes(source.positions[0])&&
     (rowPositions.length||!strongest.identity))return null;
  if(opposingDirections.some(([a,b])=>(a.test(query)&&!b.test(query)&&b.test(referenceText)&&!a.test(referenceText))
    ||(b.test(query)&&!a.test(query)&&a.test(referenceText)&&!b.test(referenceText))))return null;
  const equipped=row.equipmentIds?.filter(id=>id!=='E00')??[];
  if(equipped.some(id=>source.excludedEquipment.has(id))&&!row.equipmentOptional)return null;
  if(source.equipment_id.length===1&&equipped.length&&!equipped.includes(source.equipment_id[0])&&!row.equipmentOptional)return null;
  const requestedGear=source.equipment_id[0];
  if(!strongest.identity&&requestedGear&&requestedGear!=='E00'&&!equipped.includes(requestedGear)&&
     !/\b(?:tenant|je tien)\b/.test(query))return null;
  const family=phrase(exerciseMovementLabel(row.movementPattern??row.exerciseFamily));
  const enrichment=strongest.identity?0:
    (hasWords(query,family)?4:0)+Math.min(3,input.filter(token=>hasWords(referenceText,token)).length);
  return {row,score:strongest.score+enrichment,identity:strongest.identity,anchored:strongest.anchored};
}

function possibleCategories(row) {
  const codes=row.routineCategories??Object.keys(ROUTINE_CATEGORIES).filter(category=>ROUTINE_CATALOGUE_IDS[category].includes(row.id));
  const general=codes.filter(category=>category!=='PHYSIO');
  return general.length?general:codes;
}

function matchedValue(key,row) {
  if(!row)return null;
  if(key==='body_region')return pickerZones.find(zone=>normalizeExerciseSearch(zone.key)===normalizeExerciseSearch(row.bodyRegion))?.key??null;
  if(key==='equipment_id')return row.equipmentIds?.length===1&&!row.equipmentOptional?row.equipmentIds[0]:null;
  if(key==='movement_side'){
    const side=normalizeExerciseSearch(row.movementSide);
    return ['bilateral','unilateral','alternating'].includes(side)?side:null;
  }
  if(key==='tracking_mode'){
    const modes=(row.trackingModes??[]).map(normalizeExerciseSearch).filter(mode=>['reps','time','distance'].includes(mode));
    const profile=routinePrescriptionFor(row.id);
    return modes.length===1&&!profile?.review?modes[0]:null;
  }
  return null;
}

function proposedName(original,query,known,signals,equipment) {
  if(known)return field(resolveExerciseNames(known,'fr').primary,'suggested');
  // Explicit lateral lift in standing position, without competing directions.
  if(!signals.conflicting&&signals.positions[0]==='standing'&&signals.positions.length===1&&
     /\b(?:leve|souleve) (?:la |une |ma )?jambe\b/.test(query)&&/\b(?:lateralement|sur le cote)\b/.test(query)){
    const accessory=equipment.find(item=>item.id===signals.equipment_id[0]&&item.id!=='E00');
    return field(exerciseMovementLabel('hip abduction')+' debout'+(accessory?' avec '+singular(accessory.name.toLocaleLowerCase('fr')):''),'suggested');
  }
  const short=original.trim().replace(/^(?:mobilité|abdos|gainage|kiné|physio|cardio|conditioning)\s*[:,]\s*/iu,'');
  const firstSentence=short.split(/(?<=[.!?])\s+/u)[0].replace(/[.!?]+$/u,'')
    .replace(/,\s*(?:seule?\b|les répétitions\b|pendant\b|plusieurs répétitions\b|je compte\b).*$/iu,'');
  const title=firstSentence.length<=200?firstSentence:firstSentence.slice(0,200).replace(/\s+\S*$/u,'');
  return field(title||short.slice(0,200),'explicit');
}

export function analyzePersonalRoutineExercise(original,{catalogue=[],equipment=[],category,mechanic}={}) {
  const query=phrase(original);
  const input=[...new Set(terms(original))];
  const signals=readExplicit(query,equipment);
  const scores=(!query||signals.conflicting)?[]:catalogue.map(row=>rankCandidate(row,query,input,signals))
    .filter(Boolean).sort((a,b)=>b.score-a.score || a.row.id.localeCompare(b.row.id));
  const best=scores[0];
  const known=best?.identity&&(!scores[1]||best.score>scores[1].score+5)?best.row:null;
  const knownCategories=known?possibleCategories(known):[];
  const validCategory=Object.prototype.hasOwnProperty.call(ROUTINE_CATEGORIES,category);
  const fields={
    name:proposedName(original,query,known,signals,equipment),
    categories:signals.categories.length?field(signals.categories,'explicit'):
      knownCategories.length===1?field(knownCategories,'suggested'):
      validCategory&&!signals.conflicting?field([category],'context'):field([]),
  };
  for(const key of ['body_region','equipment_id','movement_side','tracking_mode']){
    const values=signals[key];
    const suggested=values.length||signals.conflicting||key==='equipment_id'&&(signals.unrecognizedAccessory||signals.optionalEquipment)?null:matchedValue(key,known);
    fields[key]=values.length===1?field(values[0],'explicit'):
      suggested&&(key!=='equipment_id'||!signals.excludedEquipment.has(suggested))?field(suggested,'suggested'):field();
  }
  const allowed=new Set(selectRoutineCatalogue(catalogue,category,mechanic).map(row=>row.id));
  const eligible=scores.filter(({row})=>allowed.has(row.id)&&(!isIntervalRoutine(mechanic)||routineIntervalCompatible(row.id)));
  const winner=eligible[0];
  const runnerUp=eligible[1];
  // Retain a unique strong candidate. A related child/parent may compete with the same base name.
  const related=winner&&runnerUp&&(winner.row.variantOf===runnerUp.row.id||runnerUp.row.variantOf===winner.row.id);
  const gap=related?15:10;
  const suggestion=winner&&winner.identity&&
    (!runnerUp||winner.score>=runnerUp.score+gap)?winner.row:null;
  return {original,fields,suggestion};
}
