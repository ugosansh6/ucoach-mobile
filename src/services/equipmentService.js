import { supabase } from '../lib/supabase';
import {
  getAuthenticatedUserWithRetry,
  runSupabaseRequestWithAuthRetry,
} from '../lib/supabaseAuthRetry';
import { isMissingCatalogueColumn, isMissingCatalogueRpc, readCatalogueSurface } from './catalogueVisibility';

async function getAuthenticatedUser() {
  return getAuthenticatedUserWithRetry();
}

export async function getEquipmentCatalog() {
  const read = async (table) => {
    const categorized = table !== 'equipment';
    const { data, error } = await supabase.from(table)
      .select(categorized ? 'id, name, category, description, locations, exercise_count' : 'id, name, category, description')
      .order(categorized ? 'name' : 'id', { ascending: true });
    if (error) throw error;
    return data ?? [];
  };
  const data = await readCatalogueSurface('equipment_catalog_v23', 'equipment_catalog_v2', async (table) => {
    if (table !== 'equipment_catalog_v2') return read(table);
    const rows = await readCatalogueSurface(table, 'equipment', read);
    const { data: legacy, error } = await supabase.from('equipment').select('id').eq('catalogue_v23_managed', false);
    if (error && !isMissingCatalogueColumn(error)) throw error;
    if (error) return rows;
    const safeIds = new Set((legacy ?? []).map(item => item.id));
    return rows.filter(item => safeIds.has(item.id));
  });

  return data.filter(item => item.id === 'E00' || item.exercise_count == null || Number(item.exercise_count) > 0).map((item) => ({
    ...item,
    locations: Array.isArray(item.locations) ? item.locations : [],
  }));
}

// Personal exercise creation needs the explicit bodyweight choice even when the
// categorized view only contains equipment linked to training catalogue rows.
export async function getPersonalRoutineEquipmentCatalog() {
  const equipment=await getEquipmentCatalog();
  if(equipment.some(item=>item.id==='E00'))return equipment;
  const noEquipment=await runSupabaseRequestWithAuthRetry(()=>supabase.from('equipment')
    .select('id,name,category,description').eq('id','E00')).catch(()=>[]);
  return noEquipment?.length?[{...noEquipment[0],locations:[]},...equipment]:equipment;
}

export async function getUserEquipmentInventory() {
  const user = await getAuthenticatedUser();

  const data = await runSupabaseRequestWithAuthRetry(() =>
    supabase
      .from('user_equipment_inventory')
      .select(
        'id, equipment_id, inventory_mode, quantity, load_kg, min_load_kg, max_load_kg, increment_kg, resistance_label, active, notes'
      )
      .eq('user_id', user.id)
      .eq('active', true)
      .order('equipment_id', { ascending: true })
      .order('load_kg', { ascending: true })
  );

  return data ?? [];
}

function normalizeEnvironmentCode(value) {
  const code = String(value ?? 'HOME').trim().toUpperCase();
  return ['HOME', 'BOX', 'GYM', 'OUTDOOR'].includes(code) ? code : 'HOME';
}

export async function getUserEnvironmentEquipmentPreset(environmentCode = 'HOME') {
  const environment = normalizeEnvironmentCode(environmentCode);

  // HOME reste l'inventaire personnel historique, avec quantité/charges.
  if (environment === 'HOME') {
    return getUserEquipmentInventory();
  }

  const user = await getAuthenticatedUser();
  const read = (columns) => runSupabaseRequestWithAuthRetry(() =>
    supabase
      .from('user_environment_equipment_presets')
      .select(columns)
      .eq('user_id', user.id)
      .eq('environment_code', environment)
      .order('equipment_id', { ascending: true })
  );
  const columns = 'equipment_id, created_at, updated_at';
  const data = await read(`${columns}, quantity`).catch(error => {
    if (!isMissingCatalogueColumn(error)) throw error;
    return read(columns);
  });

  return (data ?? []).map((row) => ({
    ...row,
    inventory_mode: 'non_load',
    quantity: row.quantity ?? 1,
    active: true,
  }));
}

export async function replaceUserEnvironmentEquipmentPreset(environmentCode, rows) {
  await getAuthenticatedUser();
  const environment = normalizeEnvironmentCode(environmentCode);
  const items = rows.filter(row => row?.equipment_id && row.equipment_id !== 'E00')
    .map(row => ({ equipment_id: row.equipment_id, quantity: row.quantity ?? 1 }));
  try {
    return await runSupabaseRequestWithAuthRetry(() => supabase.rpc('replace_user_environment_equipment_preset_v23', {
      p_environment_code: environment, p_items: items,
    }));
  } catch (error) {
    if (!isMissingCatalogueRpc(error)) throw error;
    if (items.some(row => row.quantity !== 1)) {
      throw new Error('Cet environnement ne peut pas encore enregistrer les quantités.');
    }
    const ids = await runSupabaseRequestWithAuthRetry(() => supabase.rpc('replace_user_environment_equipment_preset', {
      p_environment_code: environment, p_equipment_ids: items.map(row => row.equipment_id),
    }));
    return (ids ?? []).map(equipment_id => ({ equipment_id, quantity: 1 }));
  }
}

function normalizeInventoryRow(row) {
  const inventoryMode =
    row.inventory_mode ?? 'non_load';

  const base = {
    equipment_id: row.equipment_id,
    inventory_mode: inventoryMode,
    quantity: Math.max(
      1,
      Math.round(Number(row.quantity ?? 1))
    ),
    active: true,
    notes: row.notes ?? null,
  };

  if (inventoryMode === 'load_unknown') {
    return {
      ...base,
      load_kg: null,
      min_load_kg: null,
      max_load_kg: null,
      increment_kg: null,
      resistance_label: null,
    };
  }

  if (inventoryMode === 'fixed_load') {
    const load = Number(row.load_kg);

    if (!Number.isFinite(load) || load <= 0) {
      throw new Error(
        'Une charge fixe doit être supérieure à 0 kg.'
      );
    }

    return {
      ...base,
      load_kg: load,
      min_load_kg: null,
      max_load_kg: null,
      increment_kg: null,
      resistance_label: null,
    };
  }

  if (inventoryMode === 'adjustable_load') {
    const min = Number(row.min_load_kg);
    const max = Number(row.max_load_kg);
    const increment = Number(row.increment_kg);

    if (!Number.isFinite(min) || min <= 0) {
      throw new Error(
        'La charge minimale doit être supérieure à 0 kg.'
      );
    }

    if (!Number.isFinite(max) || max < min) {
      throw new Error(
        'La charge maximale doit être supérieure ou égale à la charge minimale.'
      );
    }

    if (
      !Number.isFinite(increment) ||
      increment <= 0
    ) {
      throw new Error(
        "L'incrément de charge doit être supérieur à 0 kg."
      );
    }

    return {
      ...base,
      load_kg: null,
      min_load_kg: min,
      max_load_kg: max,
      increment_kg: increment,
      resistance_label: null,
    };
  }

  return {
    ...base,
    inventory_mode: 'non_load',
    load_kg: null,
    min_load_kg: null,
    max_load_kg: null,
    increment_kg: null,
    resistance_label:
      row.resistance_label?.trim() || null,
  };
}

export async function replaceUserEquipmentInventory(rows) {
  await getAuthenticatedUser();

  const normalizedRows = Array.isArray(rows)
    ? rows
        .filter((row) => row?.equipment_id)
        .map(normalizeInventoryRow)
    : [];

  /*
   * F-C2 : remplacement atomique côté PostgreSQL.
   * Si une ligne est invalide, toute l'opération est annulée :
   * l'ancien inventaire n'est jamais supprimé à moitié.
   */
  const data = await runSupabaseRequestWithAuthRetry(() =>
    supabase.rpc(
      'replace_user_equipment_inventory',
      {
        p_rows: normalizedRows,
      }
    )
  );

  return Array.isArray(data) ? data : [];
}
