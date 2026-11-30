export function workoutSwapChoices(item, currentExerciseId) {
  if (!item || item.exercise_id !== currentExerciseId) return [];

  const seen = new Set([currentExerciseId]);
  return ['equivalent', 'easier', 'harder'].flatMap(direction => {
    const candidate = item.directions?.[direction];
    const exerciseId = candidate?.candidate_exercise_id;
    if (candidate?.available !== true || !exerciseId || seen.has(exerciseId)) return [];
    seen.add(exerciseId);
    return [{ direction, exerciseId, undo: false }];
  });
}

export function workoutSwapUndo(item, currentExerciseId) {
  if (item?.exercise_id !== currentExerciseId || item?.can_undo !== true || !item.undo_exercise_id) return null;
  return { direction: 'equivalent', exerciseId: item.undo_exercise_id, undo: true };
}

export function workoutSwapTiming(future, mechanic) {
  if (!future) return null;
  if (['AMRAP', 'FOR_TIME', 'CIRCUIT'].includes(mechanic)) return 'round';
  if (['LADDER', 'COUPLET', 'PYRAMID', 'PROGRESSIVE_INTERVAL'].includes(mechanic)) return 'step';
  return 'visit';
}
