import { pickerZoneMatches } from '../utils/composerPickerPresentation';
import { routinePrescriptionFor, selectRoutineCatalogue } from './routineCatalogue';

const categories = ['MOBILITY', 'CORE', 'CONDITIONING'];
const formats = ['SETS_REPS', 'CIRCUIT', 'HIIT', 'TABATA'];

export const hasRoutineSuggestions = category => categories.includes(category);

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

function onePerFamily(candidates, families, familyOf) {
  return families.flatMap(([key, reason]) => {
    const candidate = candidates.find(({ profile }) => familyOf(profile) === key);
    return candidate ? [{ row: candidate.row, reason }] : [];
  });
}

export function selectRoutineSuggestions({
  rows, category, mechanic, exercises, zone = '', context,
}) {
  if (!hasRoutineSuggestions(category) || !formats.includes(mechanic) || !context || context.restricted) return [];

  const selectedIds = new Set(exercises.map(exercise => exercise.exercise_id).filter(Boolean));
  const equipmentIds = new Set(context.equipmentIds);
  const compatibility = context.compatibility;
  const candidates = selectRoutineCatalogue(rows, category, mechanic).flatMap(row => {
    const profile = routinePrescriptionFor(row.id);
    if (!profile || profile.review || selectedIds.has(row.id)) return [];
    const equipment = equipmentContext(row, equipmentIds, compatibility);
    return equipment ? [{ row, profile, ...equipment }] : [];
  });

  if (category === 'MOBILITY') {
    const priority = mobilityGoalFamilies.get(context.goal);
    const families = priority
      ? [mobilityFamilies.find(([key]) => key === priority), ...mobilityFamilies.filter(([key]) => key !== priority)]
      : mobilityFamilies;
    const inZone = candidates.filter(({ row }) => pickerZoneMatches(row, zone));
    const familyOf = profile => families.find(([key]) => profile.tags.includes('MOBILITY:' + key))?.[0];
    return onePerFamily(inZone, families, familyOf).slice(0, 3);
  }

  if (category === 'CORE') {
    const familyOf = profile => coreFamilies.find(([key]) => profile?.tags.includes('CORE:' + key))?.[0];
    const used = new Set([...selectedIds].map(id => familyOf(routinePrescriptionFor(id))));
    const accessible = candidates.filter(({ row }) => ['beginner', 'débutant'].includes(row.difficulty?.toLowerCase()));
    return onePerFamily(accessible, coreFamilies.filter(([key]) => !used.has(key)), familyOf).slice(0, 3);
  }

  const equipped = candidates.find(candidate => candidate.withEquipment);
  const bodyweight = candidates.filter(candidate => !candidate.withEquipment).slice(0, equipped ? 2 : 3);
  return [...(equipped ? [equipped] : []), ...bodyweight].map(({ row, withEquipment }) => ({
    row,
    reason: withEquipment ? 'Avec ton matériel' : 'Sans matériel requis',
  }));
}
