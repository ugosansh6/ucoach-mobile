// Execution state only. Never changes prescriptions, block order or doses.
export const COMPOSER_PLAYER_PROGRESS_VERSION = 'composer-player-progress-v1';

export function isComposerWorkout(workout) {
  return String(workout?.meta?.source ?? '').toLowerCase() === 'w11_composer';
}

export function supportsPlayerCheckpoint(workout) {
  return isComposerWorkout(workout) || (workout?.exercises ?? []).some(
    (exercise) => exercise.prescriptionJson?.preparation_execution_version === 'preparation-execution-v1'
  );
}

export function composerPlayerSnapshot(workout, now = Date.now()) {
  return {
    version: COMPOSER_PLAYER_PROGRESS_VERSION,
    sessionId: workout.sessionId,
    clientUpdatedAt: now,
    playerCursor: workout.playerCursor ?? null,
    validatedBlocks: workout.validatedBlocks ?? [],
    unlockRuntime: workout.unlockRuntime ?? null,
    warmupRuntime: workout.warmupRuntime ?? null,
    tabataRuntime: workout.tabataRuntime ?? null,
    skillRuntime: workout.skillRuntime ?? null,
    strengthRuntime: workout.strengthRuntime ?? null,
    wodRuntime: workout.wodRuntime ?? null,
    timedRuntimes: workout.timedRuntimes ?? {},
    strengthDrafts: workout.strengthDrafts ?? {},
    setRestRuntime: workout.setRestRuntime ?? null,
    environmentPartialProgress: workout.environmentPartialProgress ?? null,
    executionEvents: workout.executionEvents ?? [],
    exercises: (workout.exercises ?? []).map((e) => ({
      sessionExerciseId: e.sessionExerciseId,
      status: e.status ?? 'pending', userExecutionStatus: e.userExecutionStatus ?? e.status ?? 'pending',
      repsCompleted: e.repsCompleted ?? null, durationSeconds: e.durationSeconds ?? null,
      distanceMeters: e.distanceMeters ?? null, rpe: e.rpe ?? null,
      performanceActualJson: e.performanceActualJson ?? null,
    })),
  };
}

export function composerProgressFingerprint(progress, includeClock = true) {
  if (!progress) return '';
  const p = { ...progress };
  delete p.clientUpdatedAt;
  if (!includeClock) {
    for (const key of ['wodRuntime', 'tabataRuntime']) {
      if (!p[key]) continue;
      p[key] = { ...p[key] };
      for (const field of ['elapsedSeconds', 'elapsed', 'phaseRemainingSeconds', 'restRemaining', 'sampledAt']) delete p[key][field];
    }
    p.timedRuntimes = Object.fromEntries(Object.entries(p.timedRuntimes ?? {}).map(([key, value]) => {
      const r = { ...value }; delete r.elapsed; delete r.elapsedSeconds; delete r.sampledAt; return [key, r];
    }));
  }
  return JSON.stringify(p);
}

export function restoreRunningClock(runtime, savedAt, now = Date.now()) {
  if (!runtime?.started || runtime.paused || runtime.finished) return runtime;
  const extra = Math.max(0, (now - Number(savedAt ?? now)) / 1000);
  const key = runtime.elapsedSeconds != null ? 'elapsedSeconds' : 'elapsed';
  const cap = Number(runtime.totalSeconds ?? runtime.prescribedSeconds);
  const elapsed = Math.floor(Number(runtime[key] ?? 0) + extra);
  return { ...runtime, sampledAt: now, [key]: Number.isFinite(cap) && cap > 0 ? Math.min(cap, elapsed) : elapsed,
    ...(runtime.restRemaining != null ? { restRemaining: Math.max(0, Math.ceil(runtime.restRemaining - extra)) } : {}) };
}

export function hydrateComposerPlayerProgress(workout, snapshot, now = Date.now()) {
  const progress = snapshot?.progress;
  const metadata = { revision: Number(snapshot?.revision ?? 0), contractKey: snapshot?.contract_key, loaded: true, rebased: snapshot?.rebased === true };
  if (snapshot?.closed || !progress || progress.version !== COMPOSER_PLAYER_PROGRESS_VERSION || progress.sessionId !== workout.sessionId) {
    return { ...workout, composerPlayerProgress: metadata };
  }
  const byId = new Map((progress.exercises ?? []).map((e) => [e.sessionExerciseId, e]));
  const clientUpdatedAt = progress.clientUpdatedAt;
  const state = Object.fromEntries(['playerCursor', 'validatedBlocks', 'unlockRuntime', 'warmupRuntime', 'tabataRuntime', 'skillRuntime', 'strengthRuntime', 'wodRuntime',
    'timedRuntimes', 'strengthDrafts', 'setRestRuntime', 'environmentPartialProgress', 'executionEvents']
    .filter((key) => Object.hasOwn(progress, key)).map((key) => [key, progress[key]]));
  return {
    ...workout, ...state,
    wodRuntime: restoreRunningClock(progress.wodRuntime, clientUpdatedAt, now),
    tabataRuntime: restoreRunningClock(progress.tabataRuntime, clientUpdatedAt, now),
    timedRuntimes: Object.fromEntries(Object.entries(progress.timedRuntimes ?? {}).map(([key, r]) => [key, restoreRunningClock(r, clientUpdatedAt, now)])),
    exercises: (workout.exercises ?? []).map((e) => {
      const stored = byId.get(e.sessionExerciseId);
      return stored ? { ...e, ...Object.fromEntries(['status', 'userExecutionStatus', 'repsCompleted', 'durationSeconds', 'distanceMeters', 'rpe', 'performanceActualJson'].filter((key) => Object.hasOwn(stored, key)).map((key) => [key, stored[key]])) } : e;
    }),
    composerPlayerProgress: metadata,
  };
}

export function composerRecordedInstanceIds(workout) {
  const ids = new Set(workout?.environmentPartialProgress?.sessionExerciseIds ?? []);
  for (const [id, draft] of Object.entries(workout?.strengthDrafts ?? {})) if (draft?.sets?.some((s) => s.done)) ids.add(id);
  for (const runtime of [workout?.skillRuntime, workout?.strengthRuntime, workout?.warmupRuntime, workout?.unlockRuntime]) {
    for (const key of Object.keys(runtime?.results ?? {})) ids.add(key.split(':')[0]);
    if (runtime?.runningSince && workout?.playerCursor?.sessionExerciseId) ids.add(workout.playerCursor.sessionExerciseId);
  }
  for (const exercise of workout?.exercises ?? []) {
    const key = String(exercise.blockKey ?? exercise.block ?? '');
    const freeRuntime = exercise.prescriptionJson?.composer_series_version === 'COMPOSER_FREE_SERIES_V1' &&
      workout?.playerCursor?.sessionExerciseId === exercise.sessionExerciseId
      ? key === 'skill' ? workout?.skillRuntime : key === 'strength' ? workout?.strengthRuntime : null
      : null;
    const preparationRuntime = key === 'unlock' ? workout?.unlockRuntime
      : ['warm_up','warmup'].includes(key) ? workout?.warmupRuntime : null;
    const started = (key === 'wod' && workout?.wodRuntime?.started) || (key === 'tabata' && workout?.tabataRuntime?.started)
      || (freeRuntime && (freeRuntime.elapsedSeconds > 0 || freeRuntime.restUntil ||
        freeRuntime.actual != null || String(freeRuntime.load ?? '').trim() !== '' ||
        String(freeRuntime.measuredDistance ?? '').trim() !== ''))
      || (exercise.prescriptionJson?.preparation_execution_version === 'preparation-execution-v1' &&
        (preparationRuntime?.index > 0 || preparationRuntime?.runningSince || preparationRuntime?.elapsedSeconds > 0 ||
          preparationRuntime?.restUntil || preparationRuntime?.actual != null))
      || (['warm_up','warmup'].includes(key) && Number(workout?.warmupRuntime?.round ?? 1) > 1)
      || workout?.timedRuntimes?.[key]?.started;
    if (started || ['completed','adapted','not_completed','skipped'].includes(exercise.userExecutionStatus ?? exercise.status)) ids.add(exercise.sessionExerciseId);
  }
  return [...ids].filter(Boolean);
}


// An ordinal names the unit confirmed by the action, regardless of how the
// mechanic groups stations. The exercise ID is captured before a later Swap.
export function wodOccurrenceConfirmation(ordinal, exercises) {
  if (!Number.isSafeInteger(ordinal) || ordinal < 0 || !Array.isArray(exercises) || !exercises.length) return null;
  const stations = [];
  const ids = new Set();
  for (const exercise of exercises) {
    const instance = exercise?.sessionExerciseId;
    const exerciseId = exercise?.exerciseId ?? exercise?.id;
    if (!instance || !exerciseId || ids.has(instance)) return null;
    ids.add(instance);
    stations.push({ session_exercise_id: instance, exercise_id: exerciseId });
  }
  return { version: 'wod-occurrences-v1', ordinal, stations };
}

function groupedWodSwapBoundary(runtime) {
  const params = runtime?.parameters ?? {};
  if (['EVERY_X_MINUTES','PROGRESSIVE_INTERVAL'].includes(runtime?.mechanic)) {
    const seconds = params.interval_seconds;
    const cap = runtime.mechanic==='EVERY_X_MINUTES' ? seconds * params.cycles : params.time_limit_seconds;
    if (!Number.isSafeInteger(seconds)||seconds<=0||!Number.isSafeInteger(cap)||cap<=0||
        !Number.isFinite(runtime.elapsedSeconds)||runtime.elapsedSeconds<0) return null;
    const cursor=Math.floor(runtime.elapsedSeconds/seconds);
    return (cursor+1)*seconds<cap ? { cursor,cutover:cursor+1,timed:true } : null;
  }
  const round = ['AMRAP','FOR_TIME','CIRCUIT'].includes(runtime?.mechanic);
  if (!round && !['LADDER','COUPLET','PYRAMID'].includes(runtime?.mechanic)) return null;
  const cursor = round ? runtime.completedRounds : runtime.manualStep - 1;
  const limit = runtime.mechanic === 'AMRAP' ? Infinity : round ? params.rounds
    : runtime.mechanic === 'PYRAMID' ? params.multipliers?.length * params.cycles : params.rungs;
  if (!Number.isSafeInteger(cursor) || cursor < 0 ||
      (limit !== Infinity && (!Number.isSafeInteger(limit) || limit < 1))) return null;
  if ((runtime.mechanic === 'AMRAP' && !(runtime.elapsedSeconds < params.duration_minutes * 60)) ||
      (runtime.mechanic === 'FOR_TIME' && !(runtime.elapsedSeconds < params.cap_seconds))) return null;
  const recovery = runtime.mechanic === 'CIRCUIT' && cursor > 0 &&
    Number.isFinite(runtime.restRemaining) && runtime.restRemaining > 0 &&
    runtime.restRemaining <= params.rest_between_rounds_seconds;
  const cutover = recovery ? cursor : cursor + 1;
  return cutover < limit ? { cursor, cutover, eventType: round ? 'ROUND_COMPLETED' : 'STEP_COMPLETED' } : null;
}

export function hasFutureManualWodStation(runtime, exercises, targetIndex) {
  if (runtime?.occurrenceVersion !== 'wod-occurrences-v1' || !exercises[targetIndex]) return false;
  let cursor, order, eventType;
  const params = runtime.parameters ?? {};
  const group = groupedWodSwapBoundary(runtime);
  if (group) {
    ({cursor,eventType}=group);
  } else if (runtime.mechanic === 'DECK') {
    cursor = runtime.currentItemIndex;
    if (!Array.isArray(params.deck_order)) return false;
    order = params.deck_order.map(card => card?.suit_index - 1);
    eventType = 'CARD_COMPLETED';
  } else if (['SETS_REPS', 'STRENGTH'].includes(runtime.mechanic)) {
    cursor = runtime.manualStep - 1;
    const count = params.sets * exercises.length;
    if (!Number.isSafeInteger(params.sets) || count < 1 || count > 32767) return false;
    order = Array.from({ length: count }, (_, index) => index % exercises.length);
    eventType = 'SET_COMPLETED';
  } else {
    return false;
  }
  if (!group && (!Number.isInteger(cursor) || cursor < 0 || cursor >= order.length ||
      !order.every(position => Number.isInteger(position) && exercises[position]) ||
        order[cursor] === targetIndex || order.indexOf(targetIndex, cursor + 1) < 0)) return false;

  if (!Array.isArray(runtime.executionEvents)) return false;
  if (group?.timed) return true;
  const confirmations = runtime.executionEvents.filter(event => event?.event_type === eventType);
  return confirmations.length === cursor && confirmations.every((event, index) => {
    const occurrence = event.payload?.occurrence;
    const stations = (group ? exercises : [exercises[order[index]]]).map(exercise => {
      const scopes = exercise.prescriptionJson?.wod_occurrence_assignments;
      const prior = Array.isArray(scopes) && scopes.find(
        assignment => assignment.first_slot <= index && index < assignment.until_slot
      );
      return prior ? { ...exercise, exerciseId: prior.exercise_id } : exercise;
    });
    const expected = wodOccurrenceConfirmation(index, stations);
    return expected && occurrence?.version === expected.version && occurrence.ordinal === index &&
      occurrence.stations?.length === expected.stations.length &&
      expected.stations.every((station, slot) =>
        occurrence.stations[slot]?.session_exercise_id === station.session_exercise_id &&
        occurrence.stations[slot]?.exercise_id === station.exercise_id);
  });
}

// Timed WODs identify a visit by its zero-based slot in the persisted schedule.
// A slot marks an opportunity to perform work, with no implied exercise result.
export function timedWodNextOccurrence(runtime, stationCount, targetPosition) {
  const p = runtime?.parameters ?? {};
  const positions = Array.from({ length: stationCount }, (_, i) => i);
  let seconds = p.station_seconds;
  let cycles = p.cycles;
  let order = positions;
  if (runtime?.mechanic === 'HIIT') {
    if (!Number.isInteger(p.work_seconds) || p.work_seconds <= 0 ||
        !Number.isInteger(p.rest_seconds) || p.rest_seconds < 0 || p.exercise_count !== stationCount) return null;
    seconds = p.work_seconds + p.rest_seconds;
    cycles = p.rounds;
  } else if (runtime?.mechanic === 'ODD_EVEN') {
    order = [p.odd_position - 1, p.even_position - 1];
    if (stationCount !== 2 || !order.every(i => positions.includes(i)) || order[0] === order[1]) return null;
  } else if (runtime?.mechanic !== 'EMOM') {
    return null;
  }
  const phase = order.indexOf(targetPosition);
  if (phase < 0 || !Number.isInteger(seconds) || seconds <= 0 ||
      !Number.isInteger(cycles) || cycles <= 0 ||
      !Number.isFinite(runtime.elapsedSeconds) || runtime.elapsedSeconds < 0) return null;
  const current = Math.floor(runtime.elapsedSeconds / seconds);
  const offset = current % order.length;
  if (phase === offset) return null;
  const next = current - offset + phase + (phase < offset ? order.length : 0);
  return next < cycles * order.length ? next : null;
}

// Only Swap can change an inactive station at a verifiable future boundary.
export function composerCanSwapFutureWodStation(workout, instanceId) {
  const rt = workout?.wodRuntime;
  const hasOccurrences = rt?.occurrenceVersion === 'wod-occurrences-v1' &&
    ['EMOM', 'ODD_EVEN', 'HIIT'].includes(rt.mechanic);
  const group = groupedWodSwapBoundary(rt);
  const manualSequence = Boolean(group) || ['DECK', 'SETS_REPS', 'STRENGTH'].includes(rt?.mechanic);
  // Automatic sessions may use the same owner-checked persisted checkpoint.
  // The backend remains authoritative for the protocol, revision and candidate.
  const sharedCheckpoint = supportsPlayerCheckpoint(workout) &&
    workout?.composerPlayerProgress?.loaded === true &&
    typeof workout.composerPlayerProgress.contractKey === 'string' &&
    workout.composerPlayerProgress.contractKey.length > 0 &&
    workout.sessionStarted === true && !workout.sessionClosed;
  if ((!isComposerWorkout(workout) && !sharedCheckpoint) || !instanceId ||
      rt?.version !== 'play-013-wod-player-v3' ||
      (!hasOccurrences && !manualSequence && !['CHIPPER', 'REP_TARGET', 'EMOM'].includes(rt.mechanic)) ||
      rt.started !== true || rt.paused !== true || rt.finished !== false ||
      rt.finishReason != null || !Number.isInteger(rt.currentItemIndex) ||
      rt.currentItemIndex < 0 || !Number.isFinite(rt.elapsedSeconds) || rt.elapsedSeconds < 0 ||
      workout?.timedRuntimes?.wod?.started ||
      workout?.environmentPartialProgress?.sessionExerciseIds?.includes(instanceId)) return false;
  const stations = (workout.exercises ?? []).filter(e => String(e.blockKey ?? e.block ?? '').toLowerCase() === 'wod');
  const isEmom = rt.mechanic === 'EMOM';
  const stationSeconds = rt.parameters?.station_seconds;
  const cycles = rt.parameters?.cycles;
  if (isEmom && !hasOccurrences && (!Number.isInteger(stationSeconds) || stationSeconds <= 0 ||
      !Number.isInteger(cycles) || cycles < 2 || rt.elapsedSeconds >= stationSeconds * stations.length)) return false;
  const targetIndex = stations.findIndex(e => e.sessionExerciseId === instanceId);
  if (stations.filter(e => e.sessionExerciseId === instanceId).length !== 1) return false;
  if (manualSequence) {
    if (!hasFutureManualWodStation(rt, stations, targetIndex)) return false;
  } else if (hasOccurrences ? timedWodNextOccurrence(rt, stations.length, targetIndex) == null :
    targetIndex <= (isEmom ? Math.floor(rt.elapsedSeconds / stationSeconds) : rt.currentItemIndex)) return false;
  const e = stations[targetIndex];
  if ((e.status ?? 'pending') !== 'pending' || (e.userExecutionStatus ?? 'pending') !== 'pending' ||
      ['repsCompleted', 'durationSeconds', 'distanceMeters', 'performanceActualJson', 'rpe'].some(k => e[k] != null)) return false;
  const events = rt.executionEvents;
  if (!Array.isArray(events) ||
      !events.some(x => x.event_type === 'WOD_STARTED' || (hasOccurrences && x.event_type === 'WOD_PLAYER_START')) ||
      events.some(x => ['WOD_FINISHED', 'WOD_PLAYER_COMPLETE'].includes(x.event_type))) return false;
  const completed = events.filter(x => x.event_type === 'ITEM_COMPLETED');
  if (completed.length !== (manualSequence || hasOccurrences || isEmom ? 0 : rt.currentItemIndex) ||
      completed.some((x, i) => x.payload?.item_index !== i)) return false;
  if (!(group && group.cutover > group.cursor) &&
      (Object.hasOwn(rt.sideConfirmations?.entries ?? {}, instanceId) ||
      Object.keys(rt.holdTimers?.entries ?? {}).some(k => k.split(':')[0] === instanceId))) return false;
  return true;
}

export function composerSwapProtectedInstanceIds(workout) {
  return composerRecordedInstanceIds(workout).filter(id => !composerCanSwapFutureWodStation(workout, id));
}
