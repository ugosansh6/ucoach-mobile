import {supabase} from '../lib/supabase';
import {getAuthenticatedUserWithRetry,runSupabaseRequestWithAuthRetry} from '../lib/supabaseAuthRetry';
import {normalizePersonalExerciseTraits,PERSONAL_EXERCISE_TEXT_LIMIT} from './routineContract';
import {pickerZones} from '../utils/composerPickerPresentation';

const columns = 'id,name,categories,tracking_mode,movement_side,body_region,equipment_id,instructions,original_description,updated_at,equipment(name)';
const table = () => supabase.from('user_personal_exercises');

async function activeOwner(expectedOwner) {
  const {id} = await getAuthenticatedUserWithRetry();
  if (id !== expectedOwner) throw new Error('Compte modifié. Reconnecte-toi.');
  return id;
}

function normalizeForm(form) {
  const name = form.name.trim();
  if (!name || name.length > 200) throw new Error('Renseigne le nom du mouvement.');
  const instructions = form.instructions?.trim() || null;
  const source = form.original_description;
  const original_description = source?.trim() ? source : null;
  if ([instructions,original_description].some(text => text?.length > PERSONAL_EXERCISE_TEXT_LIMIT)) {
    throw new Error('Limite les consignes et la description à 4 000 caractères.');
  }
  const body_region = form.body_region || null;
  if (body_region && !pickerZones.some(zone => zone.key === body_region)) {
    throw new Error('Choisis une zone de travail disponible.');
  }
  return {name,...normalizePersonalExerciseTraits(form),body_region,equipment_id:form.equipment_id || null,instructions,original_description};
}

const active = (query, ownerId) => query.eq('user_id',ownerId).eq('scope','ROUTINE').is('archived_at',null);

export async function listPersonalRoutineExercises(expectedOwner) {
  const ownerId = await activeOwner(expectedOwner);
  const rows = [];
  for (let offset = 0; ; offset += 500) {
    const batch = await runSupabaseRequestWithAuthRetry(() =>
      active(table().select(columns),ownerId).order('name').order('id').range(offset,offset+499));
    rows.push(...(batch ?? []));
    if (!batch || batch.length < 500) return rows;
  }
}

async function updateExercise(ownerId,id,expectedVersion,values) {
  const result = await runSupabaseRequestWithAuthRetry(() =>
    active(table().update(values),ownerId).eq('id',id).eq('updated_at',expectedVersion).select(columns).maybeSingle());
  if (!result) throw new Error('L’exercice a changé. Recharge tes exercices avant de réessayer.');
  return result;
}

export async function savePersonalRoutineExercise(form,{id,expectedOwner,expectedVersion}) {
  const ownerId = await activeOwner(expectedOwner);
  const values = normalizeForm(form);
  if (expectedVersion) return updateExercise(ownerId,id,expectedVersion,values);

  // The dialog keeps the same id when the response is lost and the user retries.
  const inserted = await runSupabaseRequestWithAuthRetry(() =>
    table().upsert({id,...values},{onConflict:'id',ignoreDuplicates:true}).select(columns).maybeSingle());
  if (inserted) return inserted;
  const existing = await runSupabaseRequestWithAuthRetry(() =>
    active(table().select(columns),ownerId).eq('id',id).maybeSingle());
  if (!existing) throw new Error('Impossible de retrouver cet exercice. Réessaie.');
  return updateExercise(ownerId,id,existing.updated_at,values);
}

export async function archivePersonalRoutineExercise(row,expectedOwner) {
  const ownerId = await activeOwner(expectedOwner);
  return updateExercise(ownerId,row.id,row.updated_at,{archived_at:new Date().toISOString()});
}
