import { getComposerExerciseCompatibility } from './composerService';
import { getUserEquipmentInventory } from './equipmentService';
import { getCurrentPrimaryGoal } from './goalsService';
import { getCurrentProfile } from './profileService';
import { hasRoutineSuggestions } from './routineSuggestions';

export async function readRoutineSuggestionContext(category, rows) {
  if (!hasRoutineSuggestions(category)) return null;

  const [profile, inventory, goal] = await Promise.all([
    getCurrentProfile(),
    getUserEquipmentInventory().catch(() => []),
    category === 'MOBILITY' ? getCurrentPrimaryGoal().catch(() => null) : null,
  ]);

  const declared = profile?.default_injured_zones;
  const restricted = declared != null && (!Array.isArray(declared) || declared.some(zone => {
    const value = String(zone ?? '').trim().toLowerCase();
    return value && !['none', 'aucune'].includes(value);
  }));
  if (restricted) return { restricted };

  const equipmentIds = [...new Set(inventory
    .filter(row => Number(row.quantity) > 0 && row.equipment_id)
    .map(row => row.equipment_id))];
  const exerciseIds = rows.filter(row => !row.routineOnly).map(row => row.id);
  const compatibility = await getComposerExerciseCompatibility({exerciseIds, equipmentIds}).catch(() => ({}));
  return { equipmentIds, compatibility, goal: goal?.name };
}
