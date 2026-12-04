import {exerciseNameSearchAliases,normalizeExerciseSearch,resolveExerciseNames} from '../utils/exerciseNames';
import {exerciseMovementLabel} from '../utils/exerciseCatalogue';
import {pickerZones} from '../utils/composerPickerPresentation';
import {routineIntervalCompatible,routinePrescriptionFor,selectRoutineCatalogue} from './routineCatalogue';
import {isIntervalRoutine,ROUTINE_CATEGORIES} from './routineContract';
import {hasWords,languageText,lexicalPhrase,lexicalTerms,movementPositions,opposedDirections,readRoutineLanguage} from './routineExerciseLanguage';
import {interpretRoutineMovement} from './routineMovementSemantics';
import {structuredMovement} from './routineMovementConcepts';

const constraints = {
  static:/\b(?:isometric|isometrique|statique|static|sans (?:aucun )?mouvement|immobile|maintien|hold)\b/,
  eccentric:/\b(?:excentrique|eccentric|descente lente)\b/,
  assisted:/\b(?:assistee?|assisted|avec aide)\b/,
  loaded:/\b(?:leste[e]?|weighted|avec (?:un |une |des )?(?:lest|charge)|ankle weight)\b/,
  tilted:/\b(?:inclinee?|incline|elevated|sureleve[e]?)\b/,
  crossed:/\b(?:croisee?|cross body|contralateral)\b/,
  jumping:/\b(?:sautee?|jumping|avec saut)\b/,
  noJump:/\b(?:sans saut|no jump|low impact|sans impact)\b/,
  noPush:/\b(?:sans pompe|no push up)\b/,
  doubleUnder:/\b(?:double unders?|deux tours)\b/,
  longLever:/\b(?:levier long|long lever|cheville sur banc)\b/,
  shortLever:/\b(?:levier court|short lever|genou sur banc)\b/,
  armsOnly:/\b(?:bras seuls|seulement les bras|uniquement les bras|arms only|pieds hors pedales|sans pedaler|pieds (?:sur les |aux )?repose pieds)\b/,
  legsOnly:/\b(?:jambes seules|seulement les jambes|uniquement les jambes|legs only|sans tirer (?:sur )?la poignee)\b/,
};
const hasConstraint = (key,text)=>constraints[key].test(text);
const tagsOf = text => Object.keys(constraints).filter(key=>hasConstraint(key,text));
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

const catalogueIndex = new WeakMap();
function indexCatalogue(catalogue) {
  if(catalogueIndex.has(catalogue))return catalogueIndex.get(catalogue);
  const index=catalogue.map(row=>{
    const names=[...new Set([row.name,row.originalName,...exerciseNameSearchAliases(row)].filter(Boolean))];
    const head=languageText(names.join(' '));
    const details=languageText([row.description,row.instructions].filter(Boolean).join(' '));
    const positions=movementPositions(head);
    return {row,aliases:names.map(label=>({phrase:lexicalPhrase(label),terms:lexicalTerms(label)})),
      head,text:head+' '+details,positions:positions.length?positions:movementPositions(details),
      knownGear:(row.equipmentIds??[]).filter(id=>id!=='E00'),
      side:normalizeExerciseSearch(row.movementSide),modes:(row.trackingModes??[]).map(normalizeExerciseSearch)};
  });
  catalogueIndex.set(catalogue,index);
  return index;
}

function cleanTitle(original){
  return original.trim().replace(/^(?:(?:mobilité|abdos|gainage|kiné|physio|cardio|conditioning)\s*[:,]\s*|(?:je cherche le nom de cet exercice|je cherche le nom)\s*:\s*)/iu,'')
    .replace(/^[\s"'«]+|[\s"'».!?]+$/gu,'');
}
function titleCandidates(original){
  const first=original.split(/[.!?;…\n]+|\s+[—–]\s+/u).slice(0,3)
    .map(cleanTitle)
    .map(part=>part.replace(/^(?:c[’']est mon truc|je (?:fais|pratique) (?:du |de la |des |un |une )?)\s*/iu,''));
  return [...new Set(first.concat(cleanTitle(original)).filter(text=>text.length>0&&text.length<=145))]
    .map(value=>({value,phrase:lexicalPhrase(value),terms:lexicalTerms(value)}));
}
function rankCandidate(candidate,queries){
  let score=0;
  for(const query of queries)for(const alias of candidate.aliases){
    if(alias.phrase===query.phrase){score=Math.max(score,120);continue;}
    const sameLength=alias.terms.length===query.terms.length;
    if(!sameLength||alias.terms.length<1||alias.terms.length>7)continue;
    const differences=alias.terms.reduce((count,term,i)=>count+Number(term!==query.terms[i]),0);
    if(differences===0){score=Math.max(score,114);continue;}
    if(differences===1&&alias.terms.every((term,i)=>nearWord(query.terms[i],term))&&
      (alias.terms.length>1||alias.terms[0].length>=5))score=Math.max(score,105);
  }
  return score;
}

const compatiblePositions=(source,candidate)=>source.some(value=>candidate.includes(value)||
  value==='lying'&&candidate.some(x=>['supine','prone','sideLying'].includes(x)));
function compatible(candidate,evidence,query,strict){
  const {gear,side,positions,units}=evidence;
  const {row,knownGear,text,modes}=candidate;
  if(gear.optional||gear.conflicting||gear.unmatchedAccessory||side.mixed||evidence.uncertain)return false;
  if((gear.noGear&&knownGear.length||knownGear.some(id=>gear.negatives.has(id)))&&!row.equipmentOptional)return false;
  if(gear.mentioned.some(item=>!knownGear.includes(item.id)&&!(item.id==='E01'&&row.equipmentOptional)))return false;
  if(gear.free.some(item=>!hasWords(text,languageText(item.label))))return false;
  if(positions.length&&candidate.positions.length&&!compatiblePositions(positions,candidate.positions))return false;
  if(strict&&(positions.length>1||positions.length&&candidate.positions.length===0))return false;
  if(side.value&&candidate.side&&side.value!==candidate.side)return false;
  if(units.includes('distance')&&!modes.includes('distance'))return false;
  if(tagsOf(query).some(key=>!hasConstraint(key,text)&&
    !(key==='static'&&modes.length===1&&modes[0]==='time'&&/\b(?:tiens|garde|reste)\b/.test(text))))return false;
  if(opposedDirections.some(([a,b])=>(a.test(query)&&!b.test(query)&&b.test(text)&&!a.test(text))
      ||(b.test(query)&&!a.test(query)&&a.test(text)&&!b.test(text))))return false;
  return true;
}

// Retrieval experiments use the same reject rules as the production suggestion.
// Similarity is never a substitute for these functional checks.
export function eligibleRecognitionCandidates(original,{catalogue,equipment,category,mechanic}){
  const evidence=readRoutineLanguage(original,equipment);
  const allowed=new Set(selectRoutineCatalogue(catalogue,category,mechanic).map(row=>row.id));
  return indexCatalogue(catalogue).filter(candidate=>allowed.has(candidate.row.id)&&
    (!isIntervalRoutine(mechanic)||routineIntervalCompatible(candidate.row.id))&&
    compatible(candidate,evidence,evidence.positive,true)).map(candidate=>candidate.row.id);
}

function matchedValue(key,row){
  if(!row)return null;
  if(key==='body_region')return pickerZones.find(zone=>normalizeExerciseSearch(zone.key)===normalizeExerciseSearch(row.bodyRegion))?.key??null;
  if(key==='equipment_id')return row.equipmentIds?.length===1&&!row.equipmentOptional?row.equipmentIds[0]:null;
  if(key==='movement_side'){
    const side=normalizeExerciseSearch(row.movementSide);
    return ['bilateral','unilateral','alternating'].includes(side)?side:null;
  }
  const modes=(row.trackingModes??[]).map(normalizeExerciseSearch).filter(mode=>['reps','time','distance'].includes(mode));
  return modes.length===1&&!routinePrescriptionFor(row.id)?.review?modes[0]:null;
}

function looksNamed(value){
  const title=languageText(value);
  return title&&title.split(' ').length<=15&&!/\b(?:je|j|tu|on|quand|pendant que|ce que|comment|je sais|puis je|c est|remplacer)\b/.test(title)
    && !/^(?:et|ou|avec |sans |dans mon carnet|des mouvements?|le truc|la version|mon exo|ce mouvement|un mouvement|le geste)\b/.test(title);
}
function proposedName(original,known,evidence,movement){
  if(evidence.uncertain)return field();
  if(known)return field(resolveExerciseNames(known,'fr').primary,'suggested');
  const [first,...rest]=titleCandidates(original);
  const firstClause=cleanTitle(original.split(/[.!?;…\n]+/u)[0]);
  if(movement&&!movement.structured&&!looksNamed(firstClause)&&
    !/^c est mon truc\b/.test(languageText(firstClause)))return field(movement.name,'suggested');
  if(first?.value&&looksNamed(first.value))return field(first.value,'explicit');
  const namedAfterPreface=rest.find(({value})=>looksNamed(value)&&
    /^(?:flexion|extension|rotation|retraction|protraction|mobilisation|maintien|glisse|abduction|adduction|etirement|planche|gainage|marche|equilibre|pression|fente)\b/.test(languageText(value)));
  if(namedAfterPreface)return field(namedAfterPreface.value,'explicit');
  if(movement)return field(movement.name,'suggested');
  if(evidence.positions.includes('standing')&&
     /\b(?:leve|souleve) (?:la |une |ma )?jambe\b/.test(evidence.positive)&&
     /\b(?:lateralement|sur le cote)\b/.test(evidence.positive)){
    const accessory=evidence.gear.selectable.includes('E05')?' avec élastique':'';
    return field(exerciseMovementLabel('hip abduction')+' debout'+accessory,'suggested');
  }
  return field();
}
const uniqueTop=list=>list[0]&&(!list[1]||list[0].score>=list[1].score+10)?list[0].candidate.row:null;

export function analyzePersonalRoutineExercise(original,{catalogue=[],equipment=[],category,mechanic,useMovementGrammar=true}={}){
  const evidence=readRoutineLanguage(original,equipment);
  const queries=titleCandidates(original);
  const structured=useMovementGrammar?structuredMovement(evidence):null;
  const movement=useMovementGrammar?interpretRoutineMovement(evidence,structured):null;
  const structuredQuery=movement?.reference?titleCandidates(movement.name):[];
  const ranked=[];
  if(!evidence.uncertain&&(queries.length||structuredQuery.length)){
    for(const candidate of indexCatalogue(catalogue)){
      const score=rankCandidate(candidate,queries);
      if(score>=105&&compatible(candidate,evidence,evidence.positive,score<114))ranked.push({candidate,score});
      else if(structuredQuery.length&&rankCandidate(candidate,structuredQuery)>=114&&
        compatible(candidate,evidence,evidence.positive,true)){
        ranked.push({candidate,score:103});
      }
    }
    ranked.sort((a,b)=>b.score-a.score||a.candidate.row.id.localeCompare(b.candidate.row.id));
  }
  const known=uniqueTop(ranked);
  const coherent=!evidence.uncertain&&!evidence.contradicted;
  const context=Object.hasOwn(ROUTINE_CATEGORIES,category)&&coherent?[category]:[];
  const equipmentId=evidence.gear.selectable.length===1&&!evidence.gear.free.length&&!evidence.gear.unmatchedAccessory?
    evidence.gear.selectable[0]:null;
  const derivedGear=coherent&&!evidence.gear.free.length&&!evidence.gear.mentioned.length&&!evidence.gear.noGear&&
    !evidence.gear.optional&&!evidence.gear.unsupported&&!evidence.gear.unmatchedAccessory?matchedValue('equipment_id',known):null;
  const fields={
    name:proposedName(original,known,evidence,movement),
    categories:evidence.categories.length?field(evidence.categories,'explicit'):field(context,context.length?'context':null),
    body_region:movement?.region&&(!movement.structured||!evidence.region)?field(movement.region,'suggested'):
      evidence.region?field(evidence.region,'explicit'):
      coherent&&known?field(matchedValue('body_region',known),'suggested'):field(),
    equipment_id:equipmentId?field(equipmentId,'explicit'):
      derivedGear&&!evidence.gear.negatives.has(derivedGear)?field(derivedGear,'suggested'):field(),
    movement_side:evidence.side.value?field(evidence.side.value,'explicit'):movement?.side?field(movement.side,'suggested'):
      coherent&&!evidence.side.mixed&&known?field(matchedValue('movement_side',known),'suggested'):field(),
    tracking_mode:evidence.units.length===1?field(evidence.units[0],'explicit'):
      coherent&&evidence.units.length===0&&known?field(matchedValue('tracking_mode',known),'suggested'):
        movement?.effort==='static'&&evidence.units.length===0?field('time','suggested'):field(),
  };
  const allowed=new Set(selectRoutineCatalogue(catalogue,category,mechanic).map(row=>row.id));
  const eligible=ranked.filter(({candidate:{row}})=>allowed.has(row.id)&&
    (!isIntervalRoutine(mechanic)||routineIntervalCompatible(row.id)));
  const interpretation=movement?{family:movement.family,effort:movement.effort??null,reliability:movement.reliability}:null;
  return {original,fields,suggestion:uniqueTop(eligible),preserveInstructions:evidence.needsOriginal,
    interpretation,
    structure:structured?{...structured,
      resolution:evidence.uncertain?(evidence.contradicted?'contradictory':'uncertain'):
        known?'catalogued':movement?'movement':structured.alternatives.length>1?'several':
          structured.alternatives.length?'family':Object.values(fields).some(value=>value.value&&value.source==='explicit')?'partial':'unknown',
      catalogue:known?{id:known.id,source:'catalogue'}:null,
      context:context.length?{category:context[0],source:'context'}:null,
    }:null,
    writtenEvidence:{positions:evidence.positions,mixedSide:evidence.side.mixed,
      equipment:evidence.gear.mentioned,accessories:evidence.gear.free,excludedEquipment:[...evidence.gear.negatives],
      uncertain:evidence.uncertain},
  };
}
