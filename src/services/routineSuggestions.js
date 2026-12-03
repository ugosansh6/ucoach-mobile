import { routinePrescriptionFor, selectRoutineCatalogue, routineIntervalCompatible } from './routineCatalogue';
import { availableTabataBlocks } from './routineContract';

const categories = ['MOBILITY', 'CORE', 'CONDITIONING'];
const formats = ['SETS_REPS', 'CIRCUIT', 'HIIT', 'TABATA'];

export const hasRoutineSuggestions = category => categories.includes(category);
export const ROUTINE_SUGGESTION_LIMIT=8;

// Selected coach suggestions keep their checkmarks and count toward the display limit.
// This is not a limit on the authored routine or its time budget.
export function visibleRoutineSuggestions(retained,suggestions){
  const unique=new Map();
  for(const item of [...retained,...suggestions])if(!unique.has(item.row.id))unique.set(item.row.id,item);
  return [...unique.values()].slice(0,ROUTINE_SUGGESTION_LIMIT);
}

const mobilityFamilies = [
  ['dynamic', 'Mobilité dynamique'],
  ['joint', 'Mobilisation articulaire'],
  ['static', 'Étirement statique'],
  ['active', 'Contrôle actif'],
  ['rolling', 'Automassage'],
];
const coreFamilies = [
  ['rotation', 'Anti-rotation'],
  ['oblique', 'Obliques'],
  ['extension', 'Anti-extension'],
  ['abdominal', 'Renforcement abdominal'],
  ['dynamic', 'Gainage dynamique'],
  ['stability', 'Stabilité du tronc'],
];
const mobilityGoalFamilies = new Map([
  ['Strength', 'active'],
  ['Conditioning', 'dynamic'],
]);

function equipmentContext(row, equipmentIds, compatibility) {
  if (row.routineOnly) {
    if (!Array.isArray(row.equipmentIds)) return null;
    const required = row.equipmentOptional === true ? [] : row.equipmentIds.filter(id => id !== 'E00');
    return required.every(id => equipmentIds.has(id)) ? { withEquipment: required.length > 0 } : null;
  }

  const check = compatibility[row.id];
  if (check?.equipment_ok !== true || check.environment_ok !== true || !Array.isArray(check.equipment_groups)) return null;
  const withEquipment = check.equipment_groups.length > 0;
  if (withEquipment && !check.equipment_groups.some(group =>
    Array.isArray(group) && group.length > 0 && group.every(id => equipmentIds.has(id)))) return null;
  return { withEquipment };
}

const positive=value=>Number.isSafeInteger(Number(value))&&Number(value)>0?Number(value):0;
const nonnegative=value=>value!==''&&value!=null&&Number.isSafeInteger(Number(value))&&Number(value)>=0?Number(value):null;
const region=row=>row.area||row.bodyRegion||'unknown';

// Planning estimates only: never write an automatic prescription.
// Unknown sets/reps or distance reserve time; precise time is used for holds and configured intervals.
function estimatedStation(e,mechanic){
  const sets=mechanic==='CIRCUIT'?1:positive(e.sets);
  if(!sets)return 120;
  const mode=e.doseMode??(e.duration_seconds!=null&&e.duration_seconds!==''?'TIME':e.distance_meters!=null&&e.distance_meters!==''?'DISTANCE':e.execution_target_count!=null&&e.execution_target_count!==''?'COUNT':'REPS');
  const paired=e.execution_side_mode==='successive';
  const unit=mode==='TIME'?'duration':mode==='REPS'?'reps':mode==='DISTANCE'?'distance':'count';
  const perSide=paired||(mode==='REPS'&&e.reps_semantics==='per_side');
  const dose=mode==='TIME'?positive(e.duration_seconds):mode==='REPS'?positive(e.reps)*3:0;
  const station=(dose||40)*(perSide?2:1)+(paired?(nonnegative(e.rest_between_sides_seconds)??0):0);
  return sets*station+(mechanic==='SETS_REPS'?(sets-1)*(nonnegative(e.set_recovery_seconds)??0):0);
}

export function routineSuggestionBudget({mechanic,planned_minutes,parameters={},exercises=[]}){
  const seconds=positive(planned_minutes)*60;
  if(!seconds||seconds>1800)return {slots:0,estimated:false};
  const rounds=positive(parameters.rounds);
  if(mechanic==='TABATA'&&positive(parameters.blocks)){
    const blocks=positive(parameters.blocks);
    if(!availableTabataBlocks(planned_minutes).includes(blocks))return {slots:0,estimated:false};
    const counts=Array.from({length:blocks},(_,i)=>exercises.filter(e=>Number(e.tabata_block??1)===i+1).length);
    if(counts.some(n=>n>8)||counts.reduce((sum,n)=>sum+n,0)!==exercises.length)return {slots:0,estimated:false};
    return {slots:counts.reduce((sum,n)=>sum+8-n,0),estimated:false};
  }
  if(mechanic==='HIIT'||mechanic==='TABATA'){
    const work=mechanic==='TABATA'?20:positive(parameters.work_seconds);
    const rest=mechanic==='TABATA'?10:nonnegative(parameters.rest_seconds);
    const per=rounds*(work+(rest??0));
    return {slots:rounds&&work&&rest!==null?Math.max(0,Math.floor(seconds/per)-exercises.length):0,estimated:false};
  }
  if(mechanic==='CIRCUIT'){
    const rest=nonnegative(parameters.rest_seconds);
    if(!rounds||rest===null)return {slots:0,estimated:true};
    const used=rounds*exercises.reduce((sum,e)=>sum+estimatedStation(e,mechanic),0)+(rounds-1)*rest;
    return {slots:Math.max(0,Math.floor((seconds-used)/(40*rounds))),estimated:true};
  }
  if(mechanic==='SETS_REPS'){
    const used=exercises.reduce((sum,e)=>sum+estimatedStation(e,mechanic),0);
    return {slots:Math.max(0,Math.floor((seconds-used)/120)),estimated:true};
  }
  return {slots:0,estimated:false};
}

export function nextSuggestedTabataBlock(draft){
  const blocks=positive(draft.parameters?.blocks);
  if(draft.mechanic!=='TABATA'||!availableTabataBlocks(draft.planned_minutes).includes(blocks))return null;
  const counts=Array.from({length:blocks},(_,i)=>draft.exercises.filter(e=>Number(e.tabata_block??1)===i+1).length);
  const min=Math.min(...counts);
  return min<8?counts.indexOf(min)+1:null;
}

export function selectRoutineSuggestions({
  rows, category, mechanic, exercises=[], planned_minutes,parameters,context,
}) {
  if (!hasRoutineSuggestions(category) || !formats.includes(mechanic) || !context || context.restricted) return [];
  const {slots}=routineSuggestionBudget({mechanic,planned_minutes,parameters,exercises});
  if(!slots)return [];
  const selectedIds = new Set(exercises.map(exercise => exercise.exercise_id).filter(Boolean));
  const equipmentIds = new Set(context.equipmentIds??[]);
  const compatibility = context.compatibility??{};
  const families=category==='MOBILITY'?mobilityFamilies:category==='CORE'?coreFamilies:[];
  const familyOf=profile=>families.find(([key])=>profile?.tags?.includes(category+':'+key))?.[0]??'other';
  const priority=category==='MOBILITY'?mobilityGoalFamilies.get(context.goal):null;
  const candidates = selectRoutineCatalogue(rows, category, mechanic).flatMap(row => {
    const profile = routinePrescriptionFor(row.id);
    if (!profile || profile.review || selectedIds.has(row.id) || (['HIIT','TABATA'].includes(mechanic)&&!routineIntervalCompatible(row.id))) return [];
    if(category==='CORE'&&!['beginner','débutant'].includes(row.difficulty?.toLowerCase()))return [];
    const equipment = equipmentContext(row, equipmentIds, compatibility);
    return equipment ? [{ row, profile, family:familyOf(profile), ...equipment }] : [];
  });
  const result=[],familyUse=new Map(),regionUse=new Map();
  const increment=(map,key)=>map.set(key,(map.get(key)??0)+1);
  for(const id of selectedIds){
    increment(familyUse,familyOf(routinePrescriptionFor(id)));
    const existing=(rows??[]).find(row=>row.id===id);
    if(existing)increment(regionUse,region(existing));
  }
  // Prefer complementary families and body regions, then fill with compatible alternatives.
  // Never reuse an exercise ID. Equipment and precaution gates remain unchanged.
  while(candidates.length&&result.length<Math.min(slots,ROUTINE_SUGGESTION_LIMIT)){
    candidates.sort((a,b)=>
      (familyUse.get(a.family)??0)-(familyUse.get(b.family)??0)
      ||(regionUse.get(region(a.row))??0)-(regionUse.get(region(b.row))??0)
      ||Number(b.family===priority)-Number(a.family===priority)
      ||(category==='CONDITIONING'?Number(b.withEquipment)-Number(a.withEquipment):0)
      ||(families.findIndex(([key])=>key===a.family)-families.findIndex(([key])=>key===b.family)));
    const candidate=candidates.shift();
    result.push({row:candidate.row,reason:families.find(([key])=>key===candidate.family)?.[1]??(candidate.withEquipment?'Avec ton matériel':'Sans matériel requis')});
    increment(familyUse,candidate.family);increment(regionUse,region(candidate.row));
    for(let i=candidates.length-1;i>=0;i--)if(candidates[i].row.id===candidate.row.id)candidates.splice(i,1);
  }
  return result;
}
