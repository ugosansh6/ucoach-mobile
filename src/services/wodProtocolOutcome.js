function normalizeMechanic(value) {
  return String(value ?? '')
    .trim()
    .toUpperCase()
    .replace(/[\s/-]+/g, '_');
}

function numberOr(value, fallback = 0) {
  const numeric = Number(value);
  return Number.isFinite(numeric) ? numeric : fallback;
}

function numberOrNull(value) {
  if (value == null || value === '') {
    return null;
  }

  const numeric = Number(value);
  return Number.isFinite(numeric) ? numeric : null;
}

function clamp01(value) {
  return Math.max(0, Math.min(1, numberOr(value, 0)));
}

function isWodExercise(exercise) {
  return String(
    exercise?.blockKey ?? exercise?.block ?? ''
  ).toLowerCase() === 'wod';
}

function prescriptionFor(exercise) {
  return (
    exercise?.prescriptionJson ??
    exercise?.prescription_json ??
    {}
  );
}

export function wodExerciseAtOccurrence(exercise, ordinal, history = false) {
  const assignments = prescriptionFor(exercise).wod_occurrence_assignments;
  const assignment = Array.isArray(assignments) && assignments.find(
    scope => scope.first_slot <= ordinal && ordinal < scope.until_slot
  );
  return assignment ? {
    ...exercise,
    id: assignment.exercise_id,
    exerciseId: assignment.exercise_id,
    name: assignment.exercise_name ?? exercise.name,
    sessionExerciseId: history ? assignment.archive_id : exercise.sessionExerciseId,
    prescription: assignment.prescription_text ?? null,
    prescriptionJson: assignment.prescription,
  } : exercise;
}

export function wodGroupedOrdinal(runtime) {
  const mechanic = normalizeMechanic(runtime?.mechanic);
  if (['AMRAP','FOR_TIME','CIRCUIT'].includes(mechanic)) return numberOr(runtime.completedRounds, 0);
  if (['LADDER','COUPLET','PYRAMID'].includes(mechanic)) return numberOr(runtime.manualStep, 1) - 1;
  if (['EVERY_X_MINUTES','PROGRESSIVE_INTERVAL'].includes(mechanic)) {
    const seconds = numberOr(runtime.parameters?.interval_seconds, 0);
    return seconds > 0 ? Math.floor(numberOr(runtime.elapsedSeconds, 0) / seconds) : null;
  }
  return null;
}

function overlayFor(exercise) {
  return prescriptionFor(exercise)?.mechanic_overlay ?? {};
}

function exactRangeValue(prescription, minKey, maxKey) {
  const min = numberOrNull(prescription?.[minKey]);
  const max = numberOrNull(prescription?.[maxKey]);

  if (min != null && max != null && min === max) {
    return min;
  }

  return null;
}

function executionTargetValue(
  prescription,
  targetKey,
  minKey,
  maxKey
) {
  const explicit = numberOrNull(
    prescription?.[targetKey]
  );

  if (explicit != null) {
    return explicit;
  }

  return exactRangeValue(
    prescription,
    minKey,
    maxKey
  );
}

function exerciseKey(exercise) {
  return exercise?.sessionExerciseId ?? exercise?.id ?? null;
}

function ensureActual(actuals, exercise) {
  const key = exerciseKey(exercise);
  if (!key) {
    return null;
  }

  const current = actuals.get(key) ?? {
    session_exercise_id:
      exercise.sessionExerciseId ?? null,
    exercise_id: exercise.id ?? null,
    performance_source:
      'ugerod_protocol_player',
    performance_actual_version:
      'm7.2-v1',
  };

  actuals.set(key, current);
  return current;
}

function setNumeric(current, field, value) {
  const numeric = numberOrNull(value);
  if (numeric == null || numeric < 0) {
    return;
  }

  current[field] = numeric;
}

// Count only confirmed protocol units; the per-set capability observation
// stays in the original prescription unit, not the cumulative physical volume.
function physicalDose(exercise, unit, value) {
  return value == null ? null : value * (prescriptionFor(exercise)[`${unit}_semantics`] === 'per_side' ? 2 : 1);
}

function addSessionTotals(
  actuals,
  exercise,
  {
    reps = null,
    durationSeconds = null,
    distanceMeters = null,
  } = {}
) {
  const current = ensureActual(actuals, exercise);
  if (!current) {
    return;
  }

  if (reps != null) {
    setNumeric(
      current,
      'session_total_reps',
      numberOr(current.session_total_reps, 0) + reps
    );
  }

  if (durationSeconds != null) {
    setNumeric(
      current,
      'session_total_duration_seconds',
      numberOr(
        current.session_total_duration_seconds,
        0
      ) + durationSeconds
    );
  }

  if (distanceMeters != null) {
    setNumeric(
      current,
      'session_total_distance_meters',
      numberOr(
        current.session_total_distance_meters,
        0
      ) + distanceMeters
    );
  }
}

function setCapabilityObservation(
  actuals,
  exercise,
  {
    reps = null,
    durationSeconds = null,
    distanceMeters = null,
    unit = null,
  } = {}
) {
  const current = ensureActual(actuals, exercise);
  if (!current) {
    return;
  }

  setNumeric(current, 'capability_reps', reps);
  setNumeric(
    current,
    'capability_duration_seconds',
    durationSeconds
  );
  setNumeric(
    current,
    'capability_distance_meters',
    distanceMeters
  );

  if (unit) {
    current.capability_observation_unit = unit;
  }
}

function mergeActualsIntoExercises(exercises, actuals) {
  return exercises.map((exercise) => {
    const actual = actuals.get(exerciseKey(exercise));

    if (!actual) {
      return exercise;
    }

    const explicit=exercise.performanceActualJson?.execution_status_origin==='USER_EXPLICIT'||exercise.adaptationSource==='manual'||Boolean(exercise.executionReasonCode??exercise.execution_reason_code);
    const partial=(actual.wod_partial_side_only||actual.wod_partial_progressive_stage!=null)&&!explicit;
    return {
      ...exercise,
      ...(partial?{status:'adapted',userExecutionStatus:'adapted'}:{}),
      repsCompleted:
        exercise.repsCompleted ??
        exercise.reps_completed ??
        actual.session_total_reps ??
        null,
      durationSeconds:
        exercise.durationSeconds ??
        exercise.duration_seconds ??
        actual.session_total_duration_seconds ??
        null,
      distanceMeters:
        exercise.distanceMeters ??
        exercise.distance_meters ??
        actual.session_total_distance_meters ??
        null,
      performanceActualJson: {
        ...(exercise.performanceActualJson ?? {}),
        ...actual,
        ...(partial?{execution_status_origin:'PROTOCOL_RESULT',execution_detail:'PARTIAL',protocol_finish_reason:actual.protocol_finish_reason??null}:{}),
      },
    };
  });
}

function stageReps(
  exercise,
  stage,
  direction = 'ascending'
) {
  const overlay = overlayFor(exercise);
  const prescription = prescriptionFor(exercise);
  const start = numberOrNull(
    overlay.start_reps ??
      overlay.base_reps ??
      prescription.execution_target_reps
  );
  const increment = numberOrNull(
    overlay.increment_reps
  );

  if (start == null) {
    return null;
  }

  if (direction === 'descending') {
    const first = numberOrNull(
      overlay.first_stage_reps
    );

    if (first == null) {
      return null;
    }

    return Math.max(
      start,
      Math.round(
        first -
          Math.max(0, stage - 1) *
            (increment ?? 0)
      )
    );
  }

  return Math.max(
    0,
    Math.round(
      start +
        Math.max(0, stage - 1) *
          (increment ?? 0)
    )
  );
}

function pyramidStepReps(exercise, multiplier) {
  const prescription = prescriptionFor(exercise);
  const base = numberOrNull(
    overlayFor(exercise).base_reps ??
      prescription.execution_target_reps
  );

  if (base == null) {
    return null;
  }

  return Math.max(0, Math.round(base * multiplier));
}

function completedManualSteps(runtime, completedReason) {
  const current = Math.max(
    1,
    numberOr(runtime?.manualStep, 1)
  );

  return runtime?.finished &&
    runtime?.finishReason === completedReason
    ? current
    : Math.max(0, current - 1);
}

function derivePlannedSeconds(workout, runtime) {
  const fromRuntime = numberOrNull(
    runtime?.totalSeconds
  );

  if (fromRuntime != null) {
    return Math.max(0, fromRuntime);
  }

  const blockMinutes = numberOrNull(
    workout?.blocks?.wod?.duration ??
      workout?.blocks?.wod?.durationMinutes
  );

  return blockMinutes != null
    ? Math.max(0, blockMinutes * 60)
    : null;
}

function addExactRoundObservation(
  actuals,
  exercise,
  completedRounds,
  unit
) {
  if (completedRounds <= 0) {
    return;
  }

  const prescription = prescriptionFor(exercise);
  const reps = executionTargetValue(
    prescription,
    'execution_target_reps',
    'reps_min',
    'reps_max'
  );
  const duration = executionTargetValue(
    prescription,
    'execution_target_duration_seconds',
    'duration_seconds_min',
    'duration_seconds_max'
  );
  const distance = executionTargetValue(
    prescription,
    'execution_target_distance_meters',
    'distance_meters_min',
    'distance_meters_max'
  );

  addSessionTotals(actuals, exercise, {
    reps:
      reps == null
        ? null
        : physicalDose(exercise,'reps',reps) * completedRounds,
    durationSeconds:
      duration == null
        ? null
        : physicalDose(exercise,'duration',duration) * completedRounds,
    distanceMeters:
      distance == null
        ? null
        : physicalDose(exercise,'distance',distance) * completedRounds,
  });

  if (
    reps != null ||
    duration != null ||
    distance != null
  ) {
    setCapabilityObservation(actuals, exercise, {
      reps,
      durationSeconds: duration,
      distanceMeters: distance,
      unit,
    });
  }
}

function addRoundAssignmentObservations(actuals, exercise, rounds) {
  const assignments = prescriptionFor(exercise).wod_occurrence_assignments;
  let currentStart = 0;
  for (const assignment of Array.isArray(assignments) ? assignments : []) {
    const previousRounds = Math.min(rounds, assignment.until_slot) - assignment.first_slot;
    addExactRoundObservation(actuals, wodExerciseAtOccurrence(exercise, assignment.first_slot, true), previousRounds, 'per_round');
    currentStart = assignment.until_slot;
  }
  addExactRoundObservation(actuals, exercise, rounds - currentStart, 'per_round');
}

function addStageAssignmentObservations(actuals,exercise,stages,repsForStage,unit) {
  const totals = new Map();
  for (let index = 0; index < stages; index += 1) {
    const effective = wodExerciseAtOccurrence(exercise,index,true);
    const key = exerciseKey(effective);
    if (!totals.has(key)) totals.set(key,{ exercise: effective, reps: 0, max: 0, exact: true });
    const current = totals.get(key);
    const reps = repsForStage(effective,index);
    if (reps == null) current.exact = false;
    else {
      current.reps += reps;
      current.max = Math.max(current.max,reps);
    }
  }
  for (const total of totals.values()) {
    if (!total.exact) continue;
    addSessionTotals(actuals,total.exercise,{ reps: physicalDose(total.exercise,'reps',total.reps) });
    setCapabilityObservation(actuals,total.exercise,{ reps: total.max, unit });
  }
}

// Optional, explicit confirmation of a prescribed side in the current manual unit.
// Never infer completion from elapsed time or anatomy. The full-unit counter
// remains authoritative once the round/station/item/step is confirmed.
export function wodSideContext(runtime) {
  const m=normalizeMechanic(runtime?.mechanic);
  if(['AMRAP','CIRCUIT','FOR_TIME'].includes(m))return m+':'+Math.max(0,numberOr(runtime.completedRounds,0));
  if(['SETS_REPS','STRENGTH','LADDER','COUPLET','PYRAMID'].includes(m))return m+':'+Math.max(1,numberOr(runtime.manualStep,1));
  if(['CHIPPER','REP_TARGET'].includes(m))return m+':'+Math.max(0,numberOr(runtime.currentItemIndex,0));
  return null;
}
export function wodPartialSideDose(exercise,runtime,exercises) {
  if(!exercise?.sessionExerciseId||!wodSideContext(runtime))return null;
  const m=normalizeMechanic(runtime.mechanic),p=prescriptionFor(exercise),params=runtime.parameters??{};
  if(p.execution_side_mode&&!['successive'].includes(p.execution_side_mode))return null;
  const step=Math.max(1,numberOr(runtime.manualStep,1));
  if(['SETS_REPS','STRENGTH'].includes(m)&&exercises[(step-1)%Math.max(1,exercises.length)]?.sessionExerciseId!==exercise.sessionExerciseId)return null;
  if(['CHIPPER','REP_TARGET'].includes(m)&&exercises[numberOr(runtime.currentItemIndex,0)]?.sessionExerciseId!==exercise.sessionExerciseId)return null;
  const units=[['reps','execution_target_reps','reps_min','reps_max'],['duration','execution_target_duration_seconds','duration_seconds_min','duration_seconds_max'],['distance','execution_target_distance_meters','distance_meters_min','distance_meters_max']];
  let dose=null;
  for(const [unit,target,min,max] of units){
    const value=executionTargetValue(p,target,min,max);
    if(p[target]!=null||p[min]!=null||p[max]!=null){
      if(p[unit+'_semantics']!=='per_side'||!(value>0))return null;
      dose={unit,value};break;
    }
  }
  if(!dose)return null;
  if(['LADDER','COUPLET','PYRAMID'].includes(m)){
    if(dose.unit!=='reps')return null;
    if(m==='PYRAMID'){
      const multipliers=Array.isArray(params.multipliers)&&params.multipliers.length?params.multipliers:[1,2,3,2,1];
      dose.value=pyramidStepReps(exercise,multipliers[(step-1)%multipliers.length]);
    }else{
      const descending=m==='COUPLET'&&(normalizeMechanic(runtime.variant??params.variant_key)==='DESCENDING_COUPLET'||params.sequence_direction==='descending');
      dose.value=stageReps(exercise,step,descending?'descending':'ascending');
    }
    if(!(dose.value>0))return null;
  }
  if(m==='REP_TARGET'){
    const quantities=exercises.map(e=>{const x=prescriptionFor(e);return physicalDose(e,'reps',executionTargetValue(x,'execution_target_reps','reps_min','reps_max'));});
    if(dose.unit!=='reps'||!quantities.every(v=>v!=null)||quantities.reduce((a,b)=>a+b,0)!==numberOrNull(params.total_rep_target))return null;
  }
  return dose;
}
export function toggleWodSideConfirmation(previous,context,id,side) {
  if(!context||!id||!['left','right'].includes(side))return previous;
  const entries=previous?.context===context?{...previous.entries}:{};
  const sides={...entries[id]};
  if(sides[side]===true)delete sides[side];else sides[side]=true;
  if(Object.keys(sides).length)entries[id]=sides;else delete entries[id];
  return {context,entries};
}
export function confirmedWodPartialSides(runtime,wodExercises){
  const confirmation=runtime?.sideConfirmations;
  const context=wodSideContext(runtime);
  if(!context||confirmation?.context!==context||['rounds_complete','steps_complete','sequence_complete','sets_complete'].includes(runtime.finishReason))return [];
  const ordinal=wodGroupedOrdinal(runtime);
  return wodExercises.flatMap(exercise=>{
    const effective=ordinal==null?exercise:wodExerciseAtOccurrence(exercise,ordinal);
    const dose=wodPartialSideDose(effective,runtime,wodExercises);
    if(!dose)return [];
    const sides=['left','right'].filter(side=>confirmation.entries?.[exercise.sessionExerciseId]?.[side]===true);
    return sides.length?[{exercise,dose,sides,context}]:[];
  });
}
function addPartialSideActuals(actuals,wodExercises,runtime,outcome){
  const ordinal=wodGroupedOrdinal(runtime);
  for(const {exercise:station,dose,sides,context} of confirmedWodPartialSides(runtime,wodExercises)){
    const exercise=ordinal==null?station:wodExerciseAtOccurrence(station,ordinal,true);
    const prior=actuals.get(exerciseKey(exercise));
    const hasReference=prior?.capability_observation_unit!=null;
    const quantity=dose.value*sides.length;
    addSessionTotals(actuals,exercise,{reps:dose.unit==='reps'?quantity:null,durationSeconds:dose.unit==='duration'?quantity:null,distanceMeters:dose.unit==='distance'?quantity:null});
    const actual=actuals.get(exerciseKey(exercise));
    actual.wod_partial_sides={context,unit:dose.unit,quantity_per_side:dose.value,sides,source:'explicit_side_confirmation'};
    actual.wod_partial_side_only=!hasReference;
    if(outcome.mechanic_key==='REP_TARGET'&&outcome.target_reps>0){
      outcome.reps_completed=numberOr(outcome.reps_completed,0)+quantity;
      outcome.completion_ratio=clamp01(outcome.reps_completed/outcome.target_reps);
    }
  }
}

export function buildWodProtocolCompletion({
  workout,
  exercises,
  protocolFeedback = {},
}) {
  const sourceExercises = Array.isArray(exercises)
    ? exercises
    : [];
  const runtime = workout?.wodRuntime;

  if (!runtime?.started) {
    return {
      exercises: sourceExercises,
      outcome: null,
    };
  }

  const mechanic = normalizeMechanic(
    runtime.mechanic ?? workout?.mechanic
  );
  const variant =
    normalizeMechanic(
      runtime.variant ?? workout?.formatVariant
    ) || null;
  const parameters = runtime.parameters ?? {};
  const wodExercises =
    sourceExercises.filter(isWodExercise);
  const elapsedSeconds = Math.max(
    0,
    numberOr(runtime.elapsedSeconds, 0)
  );
  const plannedSeconds =
    derivePlannedSeconds(workout, runtime);
  const actuals = new Map();
  const executionEvents = Array.isArray(
    runtime.executionEvents
  )
    ? runtime.executionEvents.filter(
        (event) =>
          event &&
          typeof event === 'object' &&
          typeof event.event_type === 'string' &&
          event.event_type.trim()
      )
    : [];
  const roundSplits = Array.isArray(
    runtime.roundSplits
  )
    ? runtime.roundSplits
    : [];

  const outcome = {
    mechanic_key: mechanic,
    variant_key: variant,
    elapsed_seconds: elapsedSeconds,
    planned_duration_seconds: plannedSeconds,
    finish_reason: runtime.finishReason ?? null,
    source: 'ugerod_session_player',
    controlled_timing:
      runtime.controlledWindow === true,
    execution_trace_version:
      'w2-execution-events-v1',
    execution_events: executionEvents,
    round_splits: roundSplits,
    player_version:
      runtime.version ?? 'fc7-wod-player-v2',
    performance_capture_version: 'm7.2-v1',
    protocol_completed: false,
    completion_ratio: 0,
  };
  const assignmentManifest = wodExercises.flatMap(exercise => {
    const assignments = prescriptionFor(exercise).wod_occurrence_assignments;
    return Array.isArray(assignments) && assignments.length ? [{
      session_exercise_id: exercise.sessionExerciseId,
      archive_ids: assignments.map(assignment => assignment.archive_id),
    }] : [];
  });
  if (assignmentManifest.length) outcome.manual_occurrence_scopes = assignmentManifest;

  if (runtime.finishReason === 'manual_stop') {
    outcome.ended_by_user = true;
  }

  if (mechanic === 'AMRAP') {
    const rounds = Math.max(
      0,
      numberOr(runtime.completedRounds, 0)
    );

    outcome.rounds_completed = rounds;
    outcome.protocol_completed =
      runtime.finishReason === 'timer_complete';
    outcome.completed_time_limit =
      outcome.protocol_completed;
    outcome.completion_ratio =
      plannedSeconds && plannedSeconds > 0
        ? clamp01(elapsedSeconds / plannedSeconds)
        : outcome.protocol_completed
          ? 1
          : 0;

    for (const exercise of wodExercises) {
      addRoundAssignmentObservations(actuals, exercise, rounds);
    }
  } else if (
    mechanic === 'CIRCUIT' ||
    mechanic === 'FOR_TIME'
  ) {
    const rounds = Math.max(
      0,
      numberOr(runtime.completedRounds, 0)
    );
    const plannedRounds = Math.max(
      0,
      numberOr(parameters.rounds, 0)
    );
    const completed =
      runtime.finishReason === 'rounds_complete';

    outcome.rounds_completed = rounds;
    outcome.planned_rounds = plannedRounds || null;
    outcome.protocol_completed = completed;
    outcome.completion_ratio =
      plannedRounds > 0
        ? clamp01(rounds / plannedRounds)
        : completed
          ? 1
          : 0;

    if (mechanic === 'FOR_TIME') {
      outcome.hit_time_cap =
        runtime.finishReason === 'time_cap';
      outcome.time_limit_seconds = Math.max(
        0,
        numberOr(
          parameters.cap_seconds,
          plannedSeconds ?? elapsedSeconds
        )
      );
    }

    for (const exercise of wodExercises) {
      addRoundAssignmentObservations(actuals, exercise, rounds);
    }
  } else if (
    mechanic === 'EMOM' ||
    mechanic === 'ODD_EVEN'
  ) {
    const stationSeconds = Math.max(
      1,
      numberOr(parameters.station_seconds, 60)
    );
    const intervals = Math.floor(
      elapsedSeconds / stationSeconds
    );
    const plannedIntervals = plannedSeconds
      ? Math.floor(plannedSeconds / stationSeconds)
      : 0;

    outcome.intervals_completed = intervals;
    outcome.planned_intervals =
      plannedIntervals || null;
    outcome.protocol_completed =
      runtime.finishReason === 'timer_complete';
    outcome.completed_time_limit =
      outcome.protocol_completed;
    outcome.completion_ratio =
      plannedIntervals > 0
        ? clamp01(
            intervals / plannedIntervals
          )
        : outcome.protocol_completed
          ? 1
          : 0;

  } else if (
    mechanic === 'EVERY_X_MINUTES'
  ) {
    const intervalSeconds = Math.max(
      1,
      numberOr(parameters.interval_seconds, 120)
    );
    const cycles = Math.floor(
      elapsedSeconds / intervalSeconds
    );
    const plannedCycles = Math.max(
      0,
      numberOr(parameters.cycles, 0)
    );

    outcome.intervals_completed = cycles;
    outcome.planned_intervals =
      plannedCycles || null;
    outcome.protocol_completed =
      runtime.finishReason === 'timer_complete';
    outcome.completed_time_limit =
      outcome.protocol_completed;
    outcome.completion_ratio =
      plannedCycles > 0
        ? clamp01(cycles / plannedCycles)
        : outcome.protocol_completed
          ? 1
          : 0;

  } else if (mechanic === 'HIIT') {
    const workSeconds = Math.max(
      1,
      numberOr(parameters.work_seconds, 40)
    );
    const restSeconds = Math.max(
      0,
      numberOr(parameters.rest_seconds, 20)
    );
    const stationSeconds = Math.max(
      1,
      workSeconds + restSeconds
    );
    const stations = Math.floor(
      elapsedSeconds / stationSeconds
    );
    const exerciseCount = Math.max(
      1,
      numberOr(
        parameters.exercise_count,
        wodExercises.length || 1
      )
    );
    const plannedStations =
      Math.max(
        1,
        numberOr(parameters.rounds, 1)
      ) * exerciseCount;

    outcome.intervals_completed = stations;
    outcome.planned_intervals = plannedStations;
    outcome.work_seconds = stations * workSeconds;
    outcome.protocol_completed =
      runtime.finishReason === 'timer_complete';
    outcome.completed_time_limit =
      outcome.protocol_completed;
    outcome.completion_ratio = clamp01(
      stations / plannedStations
    );

  } else if (
    mechanic === 'LADDER' ||
    mechanic === 'COUPLET'
  ) {
    const completedStages =
      completedManualSteps(
        runtime,
        'steps_complete'
      );
    const plannedStages = Math.max(
      1,
      numberOr(parameters.rungs, 1)
    );
    const descending =
      variant === 'DESCENDING_COUPLET' ||
      parameters.sequence_direction === 'descending';

    outcome.last_completed_stage =
      completedStages;
    outcome.planned_stages = plannedStages;
    outcome.protocol_completed =
      runtime.finishReason === 'steps_complete';
    outcome.completion_ratio = clamp01(
      completedStages / plannedStages
    );

    for (const exercise of wodExercises) {
      addStageAssignmentObservations(actuals, exercise, completedStages,
        (effective, index) => stageReps(effective, index + 1, descending ? 'descending' : 'ascending'), 'completed_stage');
    }
  } else if (mechanic === 'PYRAMID') {
    const multipliers =
      Array.isArray(parameters.multipliers) &&
      parameters.multipliers.length > 0
        ? parameters.multipliers.map((value) =>
            numberOr(value, 1)
          )
        : [1, 2, 3, 2, 1];
    const cycles = Math.max(
      1,
      numberOr(parameters.cycles, 1)
    );
    const plannedSteps =
      multipliers.length * cycles;
    const completedSteps =
      completedManualSteps(
        runtime,
        'steps_complete'
      );

    outcome.steps_completed = completedSteps;
    outcome.planned_steps = plannedSteps;
    outcome.protocol_completed =
      runtime.finishReason === 'steps_complete';
    outcome.completion_ratio = clamp01(
      completedSteps / plannedSteps
    );

    for (const exercise of wodExercises) {
      addStageAssignmentObservations(actuals, exercise, completedSteps,
        (effective, index) => pyramidStepReps(effective, multipliers[index % multipliers.length]), 'pyramid_step');
    }
  } else if (
    mechanic === 'PROGRESSIVE_INTERVAL'
  ) {
    const intervalSeconds = Math.max(
      1,
      numberOr(parameters.interval_seconds, 60)
    );
    const currentStage = Math.max(
      1,
      numberOr(runtime.currentStage, 1)
    );
    const failed =
      runtime.finishReason === 'observed_failure';
    const hitCap =
      runtime.finishReason === 'time_cap';
    const completedStages = failed
      ? Math.max(0, currentStage - 1)
      : hitCap
        ? currentStage
        : Math.max(0, currentStage - 1);
    const plannedStages = plannedSeconds
      ? Math.max(
          1,
          Math.floor(
            plannedSeconds / intervalSeconds
          )
        )
      : null;

    outcome.last_completed_stage =
      completedStages;
    outcome.planned_stages = plannedStages;
    outcome.protocol_completed = hitCap;
    outcome.completed_time_limit = hitCap;
    outcome.hit_time_cap = hitCap;
    outcome.time_limit_seconds =
      plannedSeconds ?? elapsedSeconds;
    outcome.completion_ratio = plannedStages
      ? clamp01(
          completedStages / plannedStages
        )
      : 0;

    if (failed) {
      outcome.failed_stage = currentStage;
      const partial =
        protocolFeedback?.partialRepsByExercise ?? {};
      const normalizedPartial = {};

      for (const station of wodExercises) {
        const exercise = wodExerciseAtOccurrence(station,currentStage-1,true);
        const value = Math.max(
          0,
          numberOr(partial[exercise.id], 0)
        );

        if (value > 0) {
          normalizedPartial[exercise.id] = value;
          if (prescriptionFor(station).wod_occurrence_assignments?.length) {
            addSessionTotals(actuals,exercise,{ reps:value });
            const measurement=actuals.get(exerciseKey(exercise));
            if (measurement) measurement.wod_partial_progressive_stage=currentStage;
          }
        }
      }

      if (
        Object.keys(normalizedPartial).length > 0
      ) {
        outcome.partial_reps_by_exercise =
          normalizedPartial;
      }
    }

    // Progressive formats are learned through protocol capability.
    // We deliberately do not convert their cumulative stage reps into
    // per-exercise repeatable capability observations.
  } else if (
    mechanic === 'CHIPPER' ||
    mechanic === 'REP_TARGET'
  ) {
    const completed =
      runtime.finishReason === 'sequence_complete';
    const itemsCompleted = Math.max(
      0,
      numberOr(runtime.currentItemIndex, 0) +
        (completed ? 1 : 0)
    );

    outcome.items_completed = itemsCompleted;
    outcome.planned_items = wodExercises.length;
    outcome.protocol_completed = completed;
    outcome.completion_ratio =
      wodExercises.length > 0
        ? clamp01(
            itemsCompleted / wodExercises.length
          )
        : 0;

    let completedRepTarget = 0;
    let repTargetExact = true;
    // Legacy Rep Target snapshots may contain inherited per_side despite a
    // declared global target that is the raw sum. Only use a doubled count
    // when the global target itself confirms that interpretation.
    const sequencePhysicalReps = wodExercises.map(exercise => {
      const p=prescriptionFor(exercise);
      return physicalDose(exercise,'reps',executionTargetValue(p,'execution_target_reps','reps_min','reps_max'));
    });
    const repTargetScopeConfirmed = mechanic !== 'REP_TARGET' || (sequencePhysicalReps.every(v=>v!=null) && sequencePhysicalReps.reduce((a,b)=>a+b,0)===numberOrNull(parameters.total_rep_target));

    for (
      let index = 0;
      index <
      Math.min(
        itemsCompleted,
        wodExercises.length
      );
      index += 1
    ) {
      const exercise = wodExercises[index];
      const prescription =
        prescriptionFor(exercise);
      const reps = executionTargetValue(
        prescription,
        'execution_target_reps',
        'reps_min',
        'reps_max'
      );
      const duration = executionTargetValue(
        prescription,
        'execution_target_duration_seconds',
        'duration_seconds_min',
        'duration_seconds_max'
      );
      const distance = executionTargetValue(
        prescription,
        'execution_target_distance_meters',
        'distance_meters_min',
        'distance_meters_max'
      );

      if (mechanic === 'REP_TARGET') {
        if (reps == null) repTargetExact = false;
        else completedRepTarget += repTargetScopeConfirmed ? physicalDose(exercise,'reps',reps) : reps;
      }

      if (
        reps != null ||
        duration != null ||
        distance != null
      ) {
        addSessionTotals(actuals, exercise, {
          reps: repTargetScopeConfirmed ? physicalDose(exercise,'reps',reps) : reps,
          durationSeconds: physicalDose(exercise,'duration',duration),
          distanceMeters: physicalDose(exercise,'distance',distance),
        });
        setCapabilityObservation(actuals, exercise, {
          reps,
          durationSeconds: duration,
          distanceMeters: distance,
          unit: 'sequence_item',
        });
      }
    }

    if (mechanic === 'REP_TARGET') {
      const targetReps = numberOrNull(parameters.total_rep_target);
      if (targetReps != null && targetReps > 0 && repTargetExact) {
        outcome.reps_completed = completedRepTarget;
        outcome.target_reps = targetReps;
        outcome.completion_ratio = clamp01(completedRepTarget / targetReps);
      }
    }
  } else if (mechanic === 'DECK') {
    const deck = Array.isArray(
      parameters.deck_order
    )
      ? parameters.deck_order
      : [];
    const completed =
      runtime.finishReason === 'deck_complete';
    const cardsCompleted = Math.max(
      0,
      numberOr(runtime.currentItemIndex, 0) +
        (completed ? 1 : 0)
    );

    outcome.cards_completed = cardsCompleted;
    outcome.planned_cards =
      deck.length ||
      numberOr(parameters.cards, 52);
    outcome.protocol_completed = completed;
    outcome.completion_ratio =
      outcome.planned_cards > 0
        ? clamp01(
            cardsCompleted /
              outcome.planned_cards
          )
        : 0;

    for (
      let index = 0;
      index <
      Math.min(cardsCompleted, deck.length);
      index += 1
    ) {
      const card = deck[index];
      const suitIndex = Math.max(
        1,
        numberOr(card?.suit_index, 1)
      );
      const exercise = wodExerciseAtOccurrence(wodExercises[suitIndex - 1], index, true);

      if (!exercise) {
        continue;
      }

      const reps = Math.max(
        0,
        numberOr(card?.reps, 0)
      );

      addSessionTotals(actuals, exercise, {
        reps,
      });

      const maxCard = Math.max(actuals.get(exerciseKey(exercise))?.capability_reps ?? 0, reps);
      if (maxCard > 0) {
        setCapabilityObservation(actuals, exercise, {
          reps: maxCard,
          unit: 'deck_card',
        });
      }
    }
  } else if (
    mechanic === 'STRENGTH' ||
    mechanic === 'SETS_REPS'
  ) {
    const completed =
      runtime.finishReason === 'sets_complete';
    const completedStations =
      completedManualSteps(
        runtime,
        'sets_complete'
      );
    const sets = Math.max(
      1,
      numberOr(parameters.sets, 1)
    );
    const plannedStations =
      sets * Math.max(1, wodExercises.length);

    outcome.set_stations_completed =
      completedStations;
    outcome.planned_set_stations =
      plannedStations;
    outcome.protocol_completed = completed;
    outcome.completion_ratio = clamp01(
      completedStations / plannedStations
    );

    for (
      let station = 0;
      station < completedStations;
      station += 1
    ) {
      const exercise = wodExerciseAtOccurrence(wodExercises[station % Math.max(1, wodExercises.length)], station, true);

      if (!exercise) {
        continue;
      }

      const prescription =
        prescriptionFor(exercise);
      const reps = executionTargetValue(
        prescription,
        'execution_target_reps',
        'reps_min',
        'reps_max'
      );

      const duration=executionTargetValue(prescription,'execution_target_duration_seconds','duration_seconds_min','duration_seconds_max');
      const distance=executionTargetValue(prescription,'execution_target_distance_meters','distance_meters_min','distance_meters_max');
      // Keep exactly one active unit, matching the execution display.
      const dose=reps!=null?{reps}:duration!=null?{durationSeconds:duration}:distance!=null?{distanceMeters:distance}:null;
      if(!dose)continue;
      addSessionTotals(actuals,exercise,{
        reps:physicalDose(exercise,'reps',dose.reps),
        durationSeconds:physicalDose(exercise,'duration',dose.durationSeconds),
        distanceMeters:physicalDose(exercise,'distance',dose.distanceMeters),
      });
      setCapabilityObservation(actuals,exercise,{...dose,unit:'set'});
    }
  }

  addPartialSideActuals(actuals,wodExercises,runtime,outcome);

  const actualRows = [...actuals.values()].filter(
    (item) =>
      item.session_total_reps != null ||
      item.session_total_duration_seconds != null ||
      item.session_total_distance_meters != null ||
      item.capability_reps != null ||
      item.capability_duration_seconds != null ||
      item.capability_distance_meters != null
  );

  if (actualRows.length > 0) {
    outcome.exercise_actuals = actualRows;
  }

  return {
    exercises: mergeActualsIntoExercises(
      sourceExercises,
      actuals
    ),
    outcome,
  };
}
