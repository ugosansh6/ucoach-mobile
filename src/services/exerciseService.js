import { supabase } from '../lib/supabase';
import { exerciseArtworkPath } from '../utils/exerciseArtwork';
import { getAuthenticatedUserWithRetry, runSupabaseRequestWithAuthRetry } from '../lib/supabaseAuthRetry';
import { readCatalogueSurface } from './catalogueVisibility';

export const TRACKING_TYPES = { BODYWEIGHT:'bodyweight', LOAD:'load', REPS:'reps', TIME:'time', DISTANCE:'distance' };
const FIELDS = 'id,name,display_name,body_region,exercise_type,movement_pattern,training_focus,description,instructions,tips,image_path,difficulty,exercise_family,tracking_modes';
const catalogueRpcMissing = (error) => ['PGRST202', '42883'].includes(error?.code);

async function getBackLinks(exerciseIds) {
  try {
    return await runSupabaseRequestWithAuthRetry(() => supabase.rpc('catalogue_exercise_back_links_v22', {
      p_exercise_ids: exerciseIds,
    }));
  } catch (error) {
    if (!catalogueRpcMissing(error)) throw error;
    return runSupabaseRequestWithAuthRetry(() => supabase.from('exercise_muscles').select('exercise_id,muscle_id,priority')
      .in('exercise_id',exerciseIds).in('muscle_id',['M02','M12','M13']).eq('priority','primary'));
  }
}

async function enrich(rows, pickerMetadata=false, routineMetadata=false) {
  if (!rows?.length) return [];
  const ids=rows.map((e)=>e.id);
  const [links, equipment, backLinks] = await Promise.all([
    runSupabaseRequestWithAuthRetry(()=>supabase.from('exercise_equipment').select('exercise_id,equipment_id').in('exercise_id',ids)),
    runSupabaseRequestWithAuthRetry(()=>supabase.from('equipment').select('id,name')),
    pickerMetadata?getBackLinks(ids):Promise.resolve([]),
  ]);
  const names=new Map((equipment??[]).map((e)=>[String(e.id),e.name]));
  return rows.map((e)=>({ id:e.id, name:e.display_name||e.name, bodyRegion:e.body_region, originalName:e.name, exerciseType:e.exercise_type,
    ...(pickerMetadata?{isBack:(backLinks??[]).some(link=>link.exercise_id===e.id),equipmentIds:[...new Set((links??[]).filter(link=>link.exercise_id===e.id).map(link=>String(link.equipment_id)))],equipmentOptions:[...new Set((links??[]).filter(link=>link.exercise_id===e.id).map(link=>String(link.equipment_id)))].map(id=>({id,name:names.get(id)??id}))}:{}),
    ...(routineMetadata?{movementSide:e.movement_side}:{}),
    movementPattern:e.movement_pattern, trainingFocus:e.training_focus, exerciseFamily:e.exercise_family,
    description:e.description, instructions:e.instructions, tips:e.tips, imagePath:exerciseArtworkPath(e.id,e.image_path),
    difficulty:e.difficulty, trackingModes:e.tracking_modes??[],
    equipmentNames:[...new Set((links??[]).filter((link)=>link.exercise_id===e.id && String(link.equipment_id)!=='E00').map((link)=>names.get(String(link.equipment_id))).filter(Boolean))],
  }));
}
export async function getExercises({pickerMetadata=false,routineMetadata=false,manual=false}={}) {
  await getAuthenticatedUserWithRetry();
  const rows=await readCatalogueSurface(manual?'exercise_manual_v23':'exercise_library_v23','exercises',async (table,qualified,visibilityColumn)=>{
    const catalogue=[];
    for(let start=0;;start+=500){
      const batch=await runSupabaseRequestWithAuthRetry(()=>{
        const query = supabase.from(table).select(routineMetadata?FIELDS+',movement_side':FIELDS).order('id').range(start,start+499);
        return visibilityColumn ? query.eq(visibilityColumn,true) : query;
      });
      catalogue.push(...(batch??[]));
      if(!batch || batch.length<500)return catalogue;
    }
  },manual?'manual_selectable':'library_visible');
  // Equipment IN queries stay below API URL limits for the complete catalogue.
  const result=[];
  for(let start=0;start<rows.length;start+=100)result.push(...await enrich(rows.slice(start,start+100),pickerMetadata,routineMetadata));
  return result.sort((a,b)=>a.name.localeCompare(b.name,'fr'));
}
export async function getExerciseById(exerciseId) {
  await getAuthenticatedUserWithRetry();
  const row=await runSupabaseRequestWithAuthRetry(()=>supabase.from('exercises').select(FIELDS).eq('id',exerciseId).maybeSingle());
  return row ? (await enrich([row]))[0] : null;
}
export async function getExercisesByIds(exerciseIds, {pickerMetadata=false}={}) {
  if (!exerciseIds.length) return [];
  await getAuthenticatedUserWithRetry();
  const result = [];
  for (let start=0; start<exerciseIds.length; start+=100) {
    const rows = await runSupabaseRequestWithAuthRetry(() => supabase.from('exercises')
      .select(FIELDS).in('id', exerciseIds.slice(start,start+100)));
    result.push(...await enrich(rows,pickerMetadata));
  }
  return result;
}
export async function getExerciseFavorites() {
  const user=await getAuthenticatedUserWithRetry();
  const rows=await runSupabaseRequestWithAuthRetry(()=>supabase.from('user_exercise_preferences').select('exercise_id,preference_state')
    .eq('user_id',user.id).eq('context_key','GLOBAL').eq('preference_state','FAVORI'));
  return (rows??[]).map((row)=>row.exercise_id);
}
export async function setExerciseFavorite(exerciseId, favorite) {
  const user=await getAuthenticatedUserWithRetry();
  const result=await runSupabaseRequestWithAuthRetry(()=>supabase.rpc('set_user_exercise_preference_v1',{
    p_user_id:user.id,p_exercise_id:exerciseId,p_preference_state:favorite?'FAVORI':'NEUTRE',p_context_key:'GLOBAL',
    p_evidence:{source:'EXERCISE_LIBRARY',action:favorite?'FAVORITE':'REMOVE_FAVORITE'},
  }));
  if(result?.status!=='SAVED')throw new Error('Le favori n’a pas pu être enregistré.');
  return result.preference_state==='FAVORI';
}

// Read-only detail metadata, independent from selection and prescription engines.
export async function getExerciseMuscles(exerciseId, { routine = false } = {}) {
  if (!exerciseId) return [];
  await getAuthenticatedUserWithRetry();
  let rows;
  try {
    rows = await runSupabaseRequestWithAuthRetry(() => supabase.rpc('catalogue_exercise_muscles_v22', {
      p_exercise_id: exerciseId,
      p_routine: routine,
    }));
  } catch (error) {
    if (!catalogueRpcMissing(error)) throw error;
    if (routine) return [];
    rows = await runSupabaseRequestWithAuthRetry(() => supabase.from('exercise_muscles')
      .select('muscle_id,priority').eq('exercise_id',exerciseId));
  }
  return (rows ?? []).map(row => ({ id: row.muscle_id, priority: row.priority }));
}

// Consultation only. Use the complete requirement groups, not the flat
// exercise_equipment facet or the equipment selector's active catalogue.
export async function getExerciseEquipmentDetail(exerciseId) {
  if(!exerciseId)return null;
  await getAuthenticatedUserWithRetry();
  try {
    const requirements=await runSupabaseRequestWithAuthRetry(()=>supabase.from('exercise_equipment_requirements_v2')
      .select('option_group,equipment_id,min_quantity,is_optional').eq('exercise_id',exerciseId));
    if(!requirements?.length)return null;
    const ids=[...new Set(requirements.map(row=>row.equipment_id))];
    const [equipment,loadSemantics]=await Promise.all([
      runSupabaseRequestWithAuthRetry(()=>supabase.from('equipment').select('id,name').in('id',ids)),
      runSupabaseRequestWithAuthRetry(()=>supabase.from('exercise_load_semantics').select('equipment_id,expected_implement_count,symmetric_load').eq('exercise_id',exerciseId)),
    ]);
    return {requirements,equipment,loadSemantics};
  } catch(error) {
    if(['PGRST205','42P01'].includes(error?.code))return null;
    throw error;
  }
}
