import { supabase } from '../lib/supabase';
import catalogueV23 from '../constants/exerciseCatalogueV23.json';
import { exerciseArtworkPath } from '../utils/exerciseArtwork';
import { getAuthenticatedUserWithRetry, runSupabaseRequestWithAuthRetry } from '../lib/supabaseAuthRetry';
import { getExerciseById, getExerciseFavorites, getExercises } from './exerciseService';
import { isDedicatedRoutineExerciseId } from './routineCatalogue';
import { readCatalogueSurface } from './catalogueVisibility';

const fields = 'id,name_fr,name_en,aliases,categories,body_region,area,family,difficulty,description,instructions,equipment_id,equipment_optional,equipment_note,tracking_modes,movement_side,variant_of,equipment(name)';

const types = { MOBILITY: 'mobility', CORE: 'stability', CONDITIONING: 'conditioning', PHYSIO: 'general' };

function toPickerRow(row) {
  const equipmentName = row.equipment?.name ?? row.equipment_note ?? row.equipment_id;
  return {
    id: row.id,
    name: row.name_fr,
    originalName: row.name_en,
    nameEntry: { fr: row.name_fr, en: row.name_en, priority: 'fr', aliases: row.aliases },
    routineCategories: row.categories,
    routineOnly: true,
    exerciseType: types[row.categories[0]],
    bodyRegion: row.body_region,
    isBack: row.body_region === 'Back',
    area: row.area,
    movementPattern: row.family,
    difficulty: row.difficulty,
    imagePath: exerciseArtworkPath(row.id),
    description: row.description,
    instructions: row.instructions,
    tips: Object.hasOwn(catalogueV23,row.id)?catalogueV23[row.id].tips:undefined,
    equipmentIds: row.equipment_id ? [row.equipment_id] : [],
    equipmentOptions: row.equipment_id ? [{ id: row.equipment_id, name: equipmentName }] : [],
    equipmentNames: [row.equipment_note || equipmentName].filter(Boolean),
    equipmentOptional: row.equipment_optional,
    trackingModes: row.tracking_modes,
    movementSide: row.movement_side,
    variantOf: row.variant_of,
  };
}

export async function getDedicatedRoutineCatalogue({ manual = false } = {}) {
  const rows = await readCatalogueSurface(manual ? 'routine_manual_v23' : 'routine_library_v23',
    'routine_catalogue_exercises', (table, qualified, visibilityColumn) => runSupabaseRequestWithAuthRetry(() => {
      const query = supabase.from(table).select(fields).order('id');
      return visibilityColumn ? query.eq(visibilityColumn, true) : query;
    }), manual ? 'manual_selectable' : 'library_visible');
  return (rows ?? []).map(toPickerRow);
}

export async function getRoutineCatalogue() {
  const [shared, dedicated] = await Promise.all([
    getExercises({ pickerMetadata: true, routineMetadata: true, manual: true }),
    getDedicatedRoutineCatalogue({ manual: true }),
  ]);
  return [...shared, ...dedicated].sort((a, b) => a.name.localeCompare(b.name, 'fr'));
}

export async function getRoutineExerciseById(id) {
  if (!isDedicatedRoutineExerciseId(id)) return getExerciseById(id);
  const row = await runSupabaseRequestWithAuthRetry(() =>
    supabase.from('routine_catalogue_exercises').select(fields).eq('id', id).maybeSingle());
  return row ? toPickerRow(row) : null;
}

export async function getRoutineExerciseFavorites() {
  const user = await getAuthenticatedUserWithRetry();
  const [shared, dedicated] = await Promise.all([
    getExerciseFavorites(),
    runSupabaseRequestWithAuthRetry(() => supabase.from('user_routine_exercise_favorites').select('exercise_id').eq('user_id', user.id)),
  ]);
  return [...shared, ...(dedicated ?? []).map(row => row.exercise_id)];
}

export async function setRoutineExerciseFavorite(id, favorite, expectedOwner) {
  const user = await getAuthenticatedUserWithRetry();
  if (user.id !== expectedOwner) throw new Error('Compte modifié : reconnecte-toi.');
  await runSupabaseRequestWithAuthRetry(() => {
    const table = supabase.from('user_routine_exercise_favorites');
    return favorite
      ? table.upsert({ user_id: user.id, exercise_id: id }, { onConflict: 'user_id,exercise_id', ignoreDuplicates: true })
      : table.delete().eq('user_id', user.id).eq('exercise_id', id);
  });
}
