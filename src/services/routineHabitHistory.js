import {localRoutineDate} from './routineContract';
import {routinePracticeWeek} from './routineRegularity';

function dateKey(key) {
  const [year, month, day] = key.split('-').map(Number);
  return new Date(year, month - 1, day, 12);
}

export function routineHabitPeriod(week, today, months = 0) {
  const end = week.end < today ? week.end : today;
  if (!months) return {start: week.start, end};
  const date = dateKey(end);
  const day = date.getDate();
  const first = new Date(date.getFullYear(), date.getMonth() - months, 1, 12);
  const last = new Date(first.getFullYear(), first.getMonth() + 1, 0, 12).getDate();
  first.setDate(Math.min(day, last) + 1);
  return {start: localRoutineDate(first), end};
}

export function routineHabitDays(range) {
  const gridStart = routinePracticeWeek(dateKey(range.start)).start;
  const gridEnd = routinePracticeWeek(dateKey(range.end)).end;
  const weeks = [];
  for (const date = dateKey(gridStart); localRoutineDate(date) <= gridEnd; date.setDate(date.getDate() + 7)) {
    weeks.push(routinePracticeWeek(date).days);
  }
  return weeks;
}

export function routinePracticeById(realizations) {
  const byRoutine = new Map();
  for (const {routine_id, local_date} of realizations) {
    if (!byRoutine.has(routine_id)) byRoutine.set(routine_id, new Set());
    byRoutine.get(routine_id).add(local_date);
  }
  return byRoutine;
}

export function routineHabitView(routines, byRoutine, range, category, includeEmpty = false) {
  const counts = new Map();
  const rows = [];
  for (const routine of routines) {
    if (category && routine.category !== category) continue;
    const dates = new Set([...(byRoutine.get(routine.id) ?? [])].filter(date => date >= range.start && date <= range.end));
    const created = routine.created_at ? localRoutineDate(new Date(routine.created_at)) : null;
    const archived = routine.archived_at ? localRoutineDate(new Date(routine.archived_at)) : null;
    if (!dates.size && (!includeEmpty || archived || (created && created > range.end))) continue;
    rows.push({routine, dates});
    for (const date of dates) counts.set(date, (counts.get(date) ?? 0) + 1);
  }
  return {rows, counts};
}

export function routineCommitments(routines, goals, byRoutine, selected, current) {
  return routines.flatMap(routine => {
    const history = goals[routine.id];
    const archived = routine.archived_at ? localRoutineDate(new Date(routine.archived_at)) : null;
    if (!routine.recurrence_days.length || !history?.length || (archived && archived < selected.start)) return [];

    const dates = byRoutine.get(routine.id) ?? new Set();
    let version = 0;
    let streak = 0;
    let record = 0;
    for (const monday = dateKey(history[0].starts); localRoutineDate(monday) <= selected.start; monday.setDate(monday.getDate() + 7)) {
      const week = routinePracticeWeek(monday);
      while (history[version + 1]?.starts <= week.start) version += 1;
      const target = history[version].target;
      const count = week.days.filter(day => dates.has(day.key)).length;
      if (count >= target) {
        streak += 1;
        record = Math.max(record, streak);
      } else if (week.start < current.start) {
        streak = 0;
      }
      if (week.start === selected.start) return [{routine, target, count, dates, streak, record, reached: count >= target}];
    }
    return [];
  });
}
