import { localRoutineDate, ROUTINE_CATEGORIES } from './routineContract';

export function routinePracticeWeek(date, offset = 0) {
  const monday = new Date(date.getFullYear(), date.getMonth(), date.getDate(), 12);
  monday.setDate(monday.getDate() - (monday.getDay() + 6) % 7 + offset * 7);
  const days = Array.from({ length: 7 }, (_, index) => {
    const day = new Date(monday);
    day.setDate(monday.getDate() + index);
    return { date: day, key: localRoutineDate(day) };
  });
  return { start: days[0].key, end: days[6].key, days };
}

export function summarizeRoutinePractice(week, realizations) {
  const byDay = new Map(week.days.map(day => [day.key, new Set()]));
  const categories = Object.entries(ROUTINE_CATEGORIES).map(([key, label]) => ({ key, label, count: 0 }));
  const byCategory = new Map(categories.map(category => [category.key, category]));
  const uncategorized = { key: 'uncategorized', label: 'Sans catégorie', count: 0 };

  for (const realization of realizations) {
    const day = byDay.get(realization.local_date);
    if (!day || !realization.routine_id || day.has(realization.routine_id)) continue;
    day.add(realization.routine_id);
    const category = byCategory.get(realization.routine?.category) ?? uncategorized;
    category.count += 1;
  }

  const days = week.days.map(day => ({ ...day, count: byDay.get(day.key).size }));
  return {
    days,
    total: days.reduce((sum, day) => sum + day.count, 0),
    practiceDays: days.filter(day => day.count > 0).length,
    categories: uncategorized.count ? [...categories, uncategorized] : categories,
  };
}
