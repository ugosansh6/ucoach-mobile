export const FIXED_LOAD_CAPABLE_IDS = new Set([
  'E03', // Haltères
  'E04', // Kettlebell
  'E09', // Medball
  'E14', // Barre olympique + disques
]);

export const ADJUSTABLE_LOAD_CAPABLE_IDS = new Set([
  'E03', // Haltères réglables
  'E14', // Barre olympique + disques
]);

export const QUANTITY_RELEVANT_IDS = new Set([
  'E03', // Haltères
  'E04', // Kettlebell
  'E10', 'E11', 'E20', 'E82', 'E89',
]);

export const RESISTANCE_EQUIPMENT_ID = 'E05';
export const BARBELL_EQUIPMENT_ID = 'E14';

export const RESISTANCE_OPTIONS = [
  { value: 'Légère', label: 'LÉGÈRE' },
  { value: 'Moyenne', label: 'MOYENNE' },
  { value: 'Forte', label: 'FORTE' },
];

function makeLocalKey(equipmentId) {
  return `${equipmentId}-${Date.now()}-${Math.random()
    .toString(36)
    .slice(2, 8)}`;
}

export function createInventoryRow(
  equipmentId,
  mode = 'non_load'
) {
  return {
    _localKey: makeLocalKey(equipmentId),
    equipment_id: equipmentId,
    inventory_mode: mode,
    quantity: 1,
    load_kg: '',
    min_load_kg: '',
    max_load_kg: '',
    increment_kg: '',
    resistance_label: null,
    notes: null,
  };
}

export function normalizeLoadedRow(row) {
  return {
    ...row,
    _localKey:
      row.id ??
      makeLocalKey(row.equipment_id),
    quantity: Number(row.quantity ?? 1),
    load_kg:
      row.load_kg !== null &&
      row.load_kg !== undefined
        ? String(row.load_kg)
        : '',
    min_load_kg:
      row.min_load_kg !== null &&
      row.min_load_kg !== undefined
        ? String(row.min_load_kg)
        : '',
    max_load_kg:
      row.max_load_kg !== null &&
      row.max_load_kg !== undefined
        ? String(row.max_load_kg)
        : '',
    increment_kg:
      row.increment_kg !== null &&
      row.increment_kg !== undefined
        ? String(row.increment_kg)
        : '',
    resistance_label:
      row.equipment_id ===
        RESISTANCE_EQUIPMENT_ID &&
      row.resistance_label ===
        'Plusieurs résistances'
        ? null
        : row.resistance_label ?? null,
  };
}

function positiveNumber(value) {
  if (
    value === null ||
    value === undefined ||
    value === ''
  ) {
    return null;
  }

  const normalized = String(value).replace(
    ',',
    '.'
  );

  const number = Number(normalized);

  return Number.isFinite(number) &&
    number > 0
    ? number
    : null;
}

export function validateRow(row) {
  if (!row?.equipment_id) {
    return false;
  }

  const quantity = Number(row.quantity);

  if (
    !Number.isFinite(quantity) ||
    quantity < 1
  ) {
    return false;
  }

  if (
    row.inventory_mode === 'fixed_load'
  ) {
    return (
      positiveNumber(row.load_kg) !== null
    );
  }

  if (
    row.inventory_mode ===
    'adjustable_load'
  ) {
    const min = positiveNumber(
      row.min_load_kg
    );
    const max = positiveNumber(
      row.max_load_kg
    );
    const increment = positiveNumber(
      row.increment_kg
    );

    return (
      min !== null &&
      max !== null &&
      increment !== null &&
      max >= min
    );
  }

  return true;
}

export function sanitizeInventory(rows) {
  return rows.map((row) => {
    const base = {
      equipment_id: row.equipment_id,
      inventory_mode:
        row.inventory_mode ??
        'non_load',
      quantity: Math.max(
        1,
        Math.round(
          Number(row.quantity) || 1
        )
      ),
      notes: row.notes ?? null,
    };

    if (
      base.inventory_mode ===
      'load_unknown'
    ) {
      return {
        ...base,
        inventory_mode:
          'load_unknown',
        load_kg: null,
        min_load_kg: null,
        max_load_kg: null,
        increment_kg: null,
        resistance_label: null,
      };
    }

    if (
      base.inventory_mode ===
      'fixed_load'
    ) {
      return {
        ...base,
        load_kg: positiveNumber(
          row.load_kg
        ),
        min_load_kg: null,
        max_load_kg: null,
        increment_kg: null,
        resistance_label: null,
      };
    }

    if (
      base.inventory_mode ===
      'adjustable_load'
    ) {
      return {
        ...base,
        load_kg: null,
        min_load_kg: positiveNumber(
          row.min_load_kg
        ),
        max_load_kg: positiveNumber(
          row.max_load_kg
        ),
        increment_kg: positiveNumber(
          row.increment_kg
        ),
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
        row.resistance_label ?? null,
    };
  });
}


export function legacyEquipmentConfigurable(id,environment,rows=[]){
 return (environment==='HOME'&&(FIXED_LOAD_CAPABLE_IDS.has(id)||id===RESISTANCE_EQUIPMENT_ID))||QUANTITY_RELEVANT_IDS.has(id)||rows.some(row=>Number(row.quantity)>1);
}
export function legacyEquipmentSummary(rows=[],environment='HOME'){
 if(!rows.length)return '';
 const parts=rows.map(row=>{
  const q=Number(row.quantity)||1;
  if(environment==='HOME'){
   if(row.inventory_mode==='fixed_load'&&positiveNumber(row.load_kg)!=null)return q+' × '+String(row.load_kg).replace('.',',')+' kg';
   if(row.inventory_mode==='adjustable_load'&&validateRow(row))return (q>1?q+' × ':'')+String(row.min_load_kg).replace('.',',')+'–'+String(row.max_load_kg).replace('.',',')+' kg';
   if(row.resistance_label)return row.resistance_label;
   if(row.inventory_mode==='load_unknown')return (q>1?q+' unités · ':'')+'Charges non renseignées';
  }
  return q>1?q+' unités':'';
 }).filter(Boolean);
 return parts.join(' · ');
}
export function equipmentDraftKey(rows){return JSON.stringify(rows.map(({_localKey,...row})=>row));}
export function replaceEquipmentGroup(rows,id,group){return [...rows.filter(row=>row.equipment_id!==id),...group];}
export function newLegacyEquipmentRow(id,environment){return createInventoryRow(id,environment==='HOME'&&FIXED_LOAD_CAPABLE_IDS.has(id)?'load_unknown':'non_load')}
export function legacyRowsValid(rows,environment){
 return rows.every(row=>row?.equipment_id&&Number.isInteger(Number(row.quantity))&&Number(row.quantity)>0&&(environment!=='HOME'||validateRow(row)));
}
