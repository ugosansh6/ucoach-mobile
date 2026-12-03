import AsyncStorage from '@react-native-async-storage/async-storage';

const storageKey = owner => 'ugerod.routine.goals.v1:' + owner;

export async function readRoutineGoals(owner) {
  const raw = await AsyncStorage.getItem(storageKey(owner));
  return raw ? JSON.parse(raw) : {};
}

export async function setRoutineGoal(owner, routineId, target, currentWeek, nextWeek) {
  if (!Number.isInteger(target) || target < 1 || target > 7) throw new Error('Choisis de 1 à 7 jours.');
  const goals = await readRoutineGoals(owner);
  const versions = goals[routineId] ?? [];
  const effective = versions.some(version => version.starts <= currentWeek) ? nextWeek : currentWeek;
  const next = {...goals, [routineId]: [...versions.filter(version => version.starts < effective), {starts: effective, target}]};
  await AsyncStorage.setItem(storageKey(owner), JSON.stringify(next));
  return next;
}
