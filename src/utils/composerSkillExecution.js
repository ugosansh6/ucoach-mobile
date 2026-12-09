// Execute the canonical prescription; never choose exercises or increase dosage.
const positive = (value) => Number.isFinite(Number(value)) && Number(value) > 0 ? Number(value) : null;

export function preparationExecutionForBlock(blockKey, exercises) {
  if (!['unlock', 'warm_up', 'warmup'].includes(blockKey) || !exercises?.length ||
      !exercises.every((exercise) => exercise.sessionExerciseId &&
        exercise.prescriptionJson?.preparation_execution_version === 'preparation-execution-v1')) return null;
  return blockKey === 'unlock' ? 'unlock' : 'warmup';
}

export function usesSequentialStrengthExecution(exercises, runtime, drafts, restRuntime) {
  if (Number.isInteger(runtime?.index)) return true;
  if (restRuntime?.until || Object.values(drafts ?? {}).some((draft) => draft.sets?.some((set) => set.done))) return false;
  return exercises.some(exercise => {
    const p = exercise.prescriptionJson ?? {};
    return usesMachineAssistance(exercise) ||
      p.composer_series_version==='COMPOSER_FREE_SERIES_V1' || p.authored_dose != null ||
      p.reps_semantics === 'per_side' || p.duration_semantics === 'per_side' || p.distance_semantics === 'per_side' ||
      ['alternating', 'single_side', 'alternate_sets', 'successive'].includes(p.execution_side_mode) ||
      positive(p.execution_target_duration_seconds ?? p.duration_seconds ?? p.duration_seconds_min) ||
      positive(p.execution_target_distance_meters ?? p.distance_meters ?? p.distance_meters_min) ||
      positive(p.execution_target_count) || p.test_score_required === true;
  });
}
export function usesMachineAssistance(exercise) {
  return (exercise?.trackingModes ?? exercise?.prescriptionJson?.tracking_modes ?? []).includes('assistance');
}

export function machineAssistanceLabel(value) {
  return typeof value === 'number' && Number.isFinite(value) && value >= 0
    ? `${value.toLocaleString('fr-FR')} kg d’assistance` : null;
}

export function measuredMachineAssistance(series) {
  const assistance = series[0]?.assistance_kg;
  return machineAssistanceLabel(assistance) && series.every(row => row.assistance_kg === assistance)
    ? { assistance_kg: assistance } : {};
}

// Preserve the unit actually shown when a series load is confirmed.
export function confirmedSeriesLoad(unit, load) {
  if (usesMachineAssistance(unit?.exercise)) return { assistance_kg: load };
  const scope=unit?.exercise?.prescriptionJson?.load_scope;
  return {load_kg:load,...(typeof load==='number'&&Number.isFinite(load)&&load>=0&&['per_implement','single_implement','total_external'].includes(scope)?{load_scope:scope}:{})};
}
export function skillExecutionUnits(exercises, { sets: blockSets = null, restSeconds: blockRest = null, rounds = false } = {}) {
  const units = (exercises ?? []).flatMap((exercise) => {
    const p = exercise.prescriptionJson ?? {};
    const sets = positive(p.test_attempts ?? p.sets ?? blockSets);
    if (!Number.isInteger(sets)) throw new Error(`Séries manquantes pour ${exercise.name}.`);
    const reps = positive(p.execution_target_reps ?? p.reps ?? p.reps_min);
    const seconds = reps ? null : positive(p.execution_target_duration_seconds ?? p.duration_seconds ?? p.duration_seconds_min);
    const distance = reps || seconds ? null : positive(p.execution_target_distance_meters ?? p.distance_meters ?? p.distance_meters_min);
    const count=positive(p.execution_target_count);
    const countUnit=count&&['barreaux','traversées','cycles','pas'].includes(p.count_unit)?p.count_unit:null;
    const test = p.test_score_required === true;
    const explicitCount=countUnit&&['total','per_side'].includes(p.count_semantics);
    if(explicitCount&&(!Number.isInteger(count)||reps||seconds||distance||test))throw new Error('Une prescription de comptage exige une unité unique et une quantité entière.');
    if(explicitCount&&p.count_semantics==='per_side'&&(countUnit!=='pas'||p.execution_side_mode!=='successive'||(exercise.exerciseId??exercise.id)!=='EXW026'))throw new Error('Comptage par côté non qualifié pour ce mouvement.');
    if (!reps && !seconds && !distance && !countUnit && !test) throw new Error(`Prescription manquante pour ${exercise.name}.`);
    // Existing reps/hold keys remain unchanged. Distance splits only when it
    // is the active unit and explicitly prescribed per side.
    const pairedLegacy = p.reps_semantics === 'per_side' || p.duration_semantics === 'per_side'
      || (distance != null && p.distance_semantics === 'per_side') || (explicitCount&&p.count_semantics==='per_side');
    const mode=p.execution_side_mode;
    const activeScope=reps?p.reps_semantics:seconds?p.duration_semantics:distance?p.distance_semantics:explicitCount?p.count_semantics:null;
    const alternating=mode==='alternating';
    const fixedSide=mode==='single_side';
    if(mode==='alternate_sets'&&activeScope!=='total')throw new Error('Une alternance entre séries exige une dose totale par série.');
    if(alternating&&Number(p.rest_between_sides_seconds)>0)throw new Error('Un repos entre côtés exige une exécution successive.');
    if(mode==='successive'&&activeScope!=='per_side')throw new Error('Une exécution successive exige une dose par côté.');
    if((alternating||fixedSide)&&(!['total','per_side'].includes(activeScope)||test||countUnit))throw new Error('Portée explicite requise pour le mode latéral.');
    if(alternating&&activeScope==='per_side'&&!reps)throw new Error('Alternance continue par côté non prise en charge pour cette unité.');
    if(fixedSide&&(activeScope!=='total'||!['left','right'].includes(p.execution_side)))throw new Error('Côté imposé et dose totale requis.');
    const paired=pairedLegacy&&!alternating&&!fixedSide;
    const sides = paired ? ['left', 'right'] : [null];
    const alternateSets = !paired && mode === 'alternate_sets';
    return Array.from({ length: sets }, (_, index) => sides.map((side, sideIndex) => ({
      key: `${exercise.sessionExerciseId}:${index + 1}:${side ?? 'both'}`,
      sessionExerciseId: exercise.sessionExerciseId, exercise, setIndex: index + 1, sets,
      // Keep the existing :both key for single-unit sets, even when their side alternates.
      side: fixedSide?p.execution_side:alternateSets ? (index % 2 === 0 ? 'left' : 'right') : side, paired, alternating,
      ...((reps||explicitCount)&&['total','per_side'].includes(activeScope)&&p.direction_semantics==='total'&&Array.isArray(p.execution_directions)&&p.execution_directions.length===2&&typeof p.direction_instruction==='string'?{directionInstruction:p.direction_instruction}:{}),
      ...(explicitCount&&typeof p.movement_instruction==='string'?{movementInstruction:p.movement_instruction}:{}),
      reps: alternating&&activeScope==='per_side'?reps*2:reps, seconds, distance, count:countUnit?count:null,countUnit,tempoDown:p.tempo_eccentric_seconds??0,tempoPause:p.tempo_pause_seconds??0,instruction:p.program_instruction,rangeMin:p.target_range_min,rangeMax:p.target_range_max,test, metric: p.test_metric,
      restSeconds: sideIndex === sides.length - 1 ? Number(p.rest_between_sets_seconds ?? p.rest_seconds ?? blockRest ?? 0) : Number(p.rest_between_sides_seconds ?? 0),
    }))).flat();
  });
  // Warm-up rounds follow the authored exercise order, then repeat the round.
  return rounds ? units.sort((a, b) => a.setIndex - b.setIndex) : units;
}
export function skillElapsed(runtime, now = Date.now()) {
  return Math.max(0, Number(runtime?.elapsedSeconds ?? 0) + (runtime?.runningSince ? Math.max(0, now - runtime.runningSince) / 1000 : 0));
}
export function skillExecutionUpdates(exercises, units, results, protocolFinished, blockType = 'skill') {
  return Object.fromEntries(exercises.map((exercise) => {
    const rows = units.filter((u) => u.sessionExerciseId === exercise.sessionExerciseId && results[u.key])
      .map((u) => ({ set_index: u.setIndex, side: u.side, ...results[u.key], ...(u.alternating?{execution_side_mode:'alternating',...(u.reps?{reps_semantics:'total'}:{})}:{}), status: 'completed' }));
    const complete = rows.length > 0 && rows.length === units.filter((u) => u.sessionExerciseId === exercise.sessionExerciseId).length;
    const status = complete ? 'completed' : rows.length ? 'adapted' : 'not_completed';
    const testMetric = exercise.prescriptionJson?.test_metric;
    const testScores = rows.map((row) => row.score).filter((score) => Number.isFinite(score) && score > 0);
    const testScore = complete && exercise.prescriptionJson?.test_score_required && testScores.length === rows.length ? Math.max(...testScores) : null;
    const timedDistance = (exercise.trackingModes ?? exercise.prescriptionJson?.tracking_modes ?? []).includes('distance')
      && rows.some(r => r.duration_seconds != null);
    return [exercise.sessionExerciseId, { status, userExecutionStatus: status,
      repsCompleted: rows.some((r) => r.reps != null) ? rows.reduce((n, r) => n + (r.reps ?? 0), 0) : null,
      durationSeconds: rows.some((r) => r.duration_seconds != null) ? rows.reduce((n, r) => n + (r.duration_seconds ?? 0), 0) : null,
      distanceMeters: rows.some(r => r.distance_meters != null) && (!timedDistance || rows.every(r => r.distance_meters != null))
        ? rows.reduce((n, r) => n + (r.distance_meters ?? 0), 0) : null,
      performanceActualJson: { ...(exercise.performanceActualJson ?? {}), [blockType === 'skill' ? 'skill_sets' : ['warmup', 'unlock'].includes(blockType) ? 'warmup_sets' : 'gym_sets']: rows,
        protocol_completed: complete, source: 'composer_skill_player_v1',
        ...(usesMachineAssistance(exercise) ? { assistance_kg: null, ...measuredMachineAssistance(rows) } : {}),
        ...(testScore != null ? { skill_test_contract: 'skill-contract-v2', skill_objective_type: 'TEST',
          skill_test_metric: testMetric, skill_test_score: testScore, skill_test_unit: exercise.prescriptionJson?.test_score_unit } : {}) },
    }];
  }));
}
