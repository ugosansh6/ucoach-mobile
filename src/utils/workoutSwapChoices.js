export function workoutSwapChoices(item, currentExerciseId) {
  if (!item || item.exercise_id !== currentExerciseId) return [];

  const seen = new Set([currentExerciseId]);
  return ['equivalent', 'easier', 'harder'].flatMap(direction => {
    const candidate = item.directions?.[direction];
    const exerciseId = candidate?.candidate_exercise_id;
    if (candidate?.available !== true || !exerciseId || seen.has(exerciseId)) return [];
    seen.add(exerciseId);
    return [{ direction, exerciseId, undo: false,
      ...(candidate.prescription ? { prescription: candidate.prescription } : {}) }];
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

/** Presentation only: keep the server's ordered choices and direction-specific search prefixes. */
export function workoutSwapBrowseChoices(recommended, rows, filter = 'all') {
  const seen = new Set(recommended.map(choice => choice.exerciseId));
  return rows.filter(choice => {
    if (seen.has(choice.exerciseId)) return false;
    seen.add(choice.exerciseId);
    return filter === 'all' || choice.direction === filter;
  });
}

export function workoutSwapBrowseDirections(item, currentExerciseId, exhausted = [], filter = 'all') {
  if (item?.exercise_id !== currentExerciseId) return [];
  return ['equivalent', 'easier', 'harder'].filter(direction =>
    item?.directions?.[direction]?.available === true && item.directions[direction].candidate_exercise_id &&
    !exhausted.includes(direction) && (filter === 'all' || filter === direction));
}

export function workoutSwapBrowsePrefix(item, direction, rows) {
  const seed = item?.directions?.[direction]?.candidate_exercise_id;
  return [...new Set([seed, ...rows.filter(row => row.direction === direction)
    .flatMap(row => [...(row.excludedExerciseIds ?? []), row.exerciseId])].filter(Boolean))];
}
