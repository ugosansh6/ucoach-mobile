import { getEquipmentUxSections, getEquipmentUxMeta, getEquipmentUxDisplayName } from '../constants/equipmentUxCategories';

// Presentation only. The existing catalogue/engine remain the authority for
// IDs, exercise backing and normal environment visibility.
export const PROFILE_EQUIPMENT_CATEGORIES = [
  { key: 'weights', label: 'Poids & résistance' },
  { key: 'structures', label: 'Structures & supports' },
  { key: 'machines', label: 'Machines de musculation' },
  { key: 'cardio', label: 'Cardio' },
  { key: 'functional', label: 'Matériel fonctionnel' },
  { key: 'mobility', label: 'Mobilité & accessoires' },
];

export const PROFILE_EQUIPMENT_ENVIRONMENTS = [
  { key: 'HOME', label: 'Maison' },
  { key: 'BOX', label: 'Box' },
  { key: 'GYM', label: 'Salle' },
  { key: 'OUTDOOR', label: 'Extérieur' },
];

export function normalizeEquipmentSearch(value) {
  return String(value ?? '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().trim();
}

function categoryKey(item) {
  const meta = getEquipmentUxMeta(item);
  if (meta.key === 'CARDIO') return 'cardio';
  if (meta.key === 'EXPLOSIVITE') return 'functional';
  if (meta.key === 'GYM') return 'structures';
  if (meta.key === 'MUSCULATION') {
    if (meta.group === 'Machines & poulies') return 'machines';
    if (meta.group === 'Supports') return 'structures';
    return 'weights';
  }
  if (meta.group === 'Résistance & lest') return 'weights';
  return 'mobility';
}

function itemId(item) {
  const id = String(item?.id ?? '').trim();
  return id && id !== 'E00' ? id : '';
}

function normalizeItem(item) {
  const key = categoryKey(item);
  return {
    ...item,
    id: itemId(item),
    displayName: getEquipmentUxDisplayName(item) || item?.displayName || item?.name || itemId(item),
    profileCategoryKey: key,
    profileCategoryLabel: PROFILE_EQUIPMENT_CATEGORIES.find(c => c.key === key).label,
    uxGroup: item?.uxGroup || getEquipmentUxMeta(item).group,
  };
}

function groupItems(items, selected, query = '') {
  const groups = new Map(PROFILE_EQUIPMENT_CATEGORIES.map(c => [c.key, { ...c, items: [] }]));
  const seen = new Set();
  for (const raw of items) {
    const id = itemId(raw);
    if (!id || seen.has(id)) continue;
    seen.add(id);
    const item = normalizeItem(raw);
    const haystack = normalizeEquipmentSearch([
      item.id, item.displayName, item.name, item.category, item.description,
      item.profileCategoryLabel, item.uxGroup, getEquipmentUxMeta(item).label,
    ].filter(Boolean).join(' '));
    if (query && !haystack.includes(query)) continue;
    groups.get(item.profileCategoryKey).items.push(item);
  }
  return [...groups.values()].filter(g => g.items.length).map(g => {
    const items = [...g.items].sort((a,b) =>
      a.displayName.localeCompare(b.displayName, 'fr') || a.id.localeCompare(b.id));
    return { ...g, items, selectedCount: items.filter(item => selected.has(item.id)).length };
  });
}

// Reuse the same category presentation for a prefiltered inventory without changing eligibility.
export function groupProfileEquipmentItems(items, selectedIds = []) {
  return groupItems(items, new Set(selectedIds));
}

export function buildProfileEquipmentView({ catalog = [], environment = 'HOME', selectedIds = [], showOther = false, search = '' } = {}) {
  const byId = new Map();
  for (const item of catalog) {
    const id = itemId(item);
    if (id && !byId.has(id)) byId.set(id, { ...item, id });
  }
  const entries = [...byId.values()];
  const selected = new Set([...selectedIds].map(id => String(id ?? '').trim()).filter(id => id && id !== 'E00'));
  const regular = getEquipmentUxSections(entries, environment, [...selected]).flatMap(section => section.items);
  const expanded = showOther
    ? getEquipmentUxSections(entries, environment, [...byId.keys()]).flatMap(section => section.items)
    : regular;
  const displayed = new Map(expanded.map(item => [itemId(item), item]));
  // Do not lose a legacy selected type even if catalogue coverage changed.
  // Missing catalogue IDs are shown only as already-selected references.
  const selectedItems = [...selected].map(id => byId.get(id) || { id, name: 'Équipement ' + id });
  for (const item of selectedItems) if (!displayed.has(item.id)) displayed.set(item.id, item);
  const sections = groupItems([...displayed.values()], selected, normalizeEquipmentSearch(search));
  const inventorySections = groupItems(selectedItems, selected);
  const allEligible = getEquipmentUxSections(entries, environment, [...byId.keys()]).flatMap(section => section.items);
  const ordinaryIds = new Set(regular.map(item => itemId(item)));
  const hasOther = allEligible.some(item => !ordinaryIds.has(itemId(item)) && !selected.has(itemId(item)));
  return { sections, inventorySections, selectedCount: selected.size, hasOther };
}
