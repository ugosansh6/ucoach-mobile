import { confirmedWodPartialSides } from './wodProtocolOutcome';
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

function exerciseKey(exercise) {
  return exercise?.sessionExerciseId ?? exercise?._uiKey ?? exercise?.id ?? null;
}

const FULL_COMPLETION_REASONS = new Set([
  'timer_complete',
  'rounds_complete',
  'steps_complete',
  'sequence_complete',
  'deck_complete',
  'sets_complete',
]);

function addIndex(set, index, count) {
  if (count <= 0) return;
  const safe = ((index % count) + count) % count;
  set.add(safe);
}

function currentManualAssignment(exercise, ordinal) {
  const scopes = (exercise?.prescriptionJson ?? exercise?.prescription_json)?.wod_occurrence_assignments;
  return !scopes?.length || scopes.at(-1).until_slot <= ordinal;
}

export function deriveWodExerciseStatuses(block, runtime) {
  const exercises = Array.isArray(block?.exercises) ? block.exercises : [];
  const result = new Map();

  if (!runtime?.started || exercises.length === 0) {
    return result;
  }

  const reason = String(runtime?.finishReason ?? '').trim();
  const mechanic = normalizeMechanic(runtime?.mechanic ?? block?.mechanic);
  const params = runtime?.parameters ?? block?.source?.parameters ?? {};
  const roundGroup = ['AMRAP','CIRCUIT','FOR_TIME'].includes(mechanic);
  const stepGroup = ['LADDER','COUPLET','PYRAMID'].includes(mechanic);
  const ordinal = roundGroup ? numberOr(runtime.completedRounds,0) : stepGroup ? numberOr(runtime.manualStep,1)-1 : null;
  const timeGroup = ['EVERY_X_MINUTES','PROGRESSIVE_INTERVAL'].includes(mechanic);
  const elapsed = Math.max(0, numberOr(runtime?.elapsedSeconds, 0));
  const lastClockSlot = timeGroup ? Math.max(0,Math.ceil(elapsed / Math.max(1,numberOr(params.interval_seconds,60)))-1) : null;

  if (runtime?.finished && FULL_COMPLETION_REASONS.has(reason)) {
    const amrapEnd = mechanic==='AMRAP'&&reason==='timer_complete';
    const partials = amrapEnd ? new Set(confirmedWodPartialSides(runtime,exercises)
      .filter(({exercise})=>currentManualAssignment(exercise,ordinal)).map(({exercise})=>exerciseKey(exercise))) : new Set();
    for (const exercise of exercises) {
      const key = exerciseKey(exercise);
      if (!key) continue;
      const lastConfirmed = stepGroup ? ordinal : ordinal == null ? lastClockSlot : ordinal - 1;
      const later = lastConfirmed != null && !currentManualAssignment(exercise,lastConfirmed);
      if (later) result.set(key, partials.has(key) ? 'adapted' : 'not_completed');
      else result.set(key, ordinal===0 && partials.has(key) ? 'adapted' : 'completed');
    }
    return result;
  }

  const performed = new Set();
  const definitelyCompleted = new Set();
  const count = exercises.length;

  if (['AMRAP', 'CIRCUIT', 'FOR_TIME'].includes(mechanic)) {
    const completedRounds = numberOr(runtime?.completedRounds, 0);
    if (completedRounds > 0) {
      for (let index = 0; index < count; index += 1) {
        if (currentManualAssignment(exercises[index], completedRounds - 1)) performed.add(index);
      }
    }
  } else if (mechanic === 'EMOM') {
    const stationSeconds = Math.max(1, numberOr(params.station_seconds, 60));
    const completedIntervals = Math.floor(elapsed / stationSeconds);
    for (let interval = 0; interval < completedIntervals; interval += 1) {
      addIndex(performed, interval, count);
    }
    if (elapsed % stationSeconds > 0) addIndex(performed, completedIntervals, count);
  } else if (mechanic === 'ODD_EVEN') {
    const stationSeconds = Math.max(1, numberOr(params.station_seconds, 60));
    const completedIntervals = Math.floor(elapsed / stationSeconds);
    const indexForMinute = (minuteIndex) => {
      const odd = (minuteIndex + 1) % 2 === 1;
      return Math.max(
        0,
        numberOr(odd ? params.odd_position : params.even_position, odd ? 1 : 2) - 1
      );
    };
    for (let interval = 0; interval < completedIntervals; interval += 1) {
      addIndex(performed, indexForMinute(interval), count);
    }
    if (elapsed % stationSeconds > 0) {
      addIndex(performed, indexForMinute(completedIntervals), count);
    }
  } else if (mechanic === 'HIIT') {
    const work = Math.max(1, numberOr(params.work_seconds, 40));
    const rest = Math.max(0, numberOr(params.rest_seconds, 20));
    const stationSeconds = Math.max(1, work + rest);
    const completedStations = Math.floor(elapsed / stationSeconds);
    for (let station = 0; station < completedStations; station += 1) {
      addIndex(performed, station, count);
    }
    const within = elapsed % stationSeconds;
    if (within > 0 && within <= work) addIndex(performed, completedStations, count);
  } else if (mechanic === 'EVERY_X_MINUTES') {
    const interval = Math.max(1, numberOr(params.interval_seconds, 120));
    if (Math.floor(elapsed / interval) > 0) {
      for (let index = 0; index < count; index += 1) {
        if (currentManualAssignment(exercises[index],lastClockSlot)) performed.add(index);
      }
    }
  } else if (stepGroup) {
    if (ordinal > 0) {
      for (let index = 0; index < count; index += 1) {
        if (currentManualAssignment(exercises[index],ordinal-1)) performed.add(index);
      }
    }
  } else if (mechanic === 'PROGRESSIVE_INTERVAL') {
    const currentStage = Math.max(1, numberOr(runtime?.currentStage, 1));
    const completedStages = reason === 'time_cap'
      ? currentStage
      : Math.max(0, currentStage - 1);
    if (completedStages > 0) {
      for (let index = 0; index < count; index += 1) {
        if (currentManualAssignment(exercises[index],completedStages-1)) performed.add(index);
      }
    }
  } else if (['CHIPPER', 'REP_TARGET'].includes(mechanic)) {
    const completedItems = Math.max(0, numberOr(runtime?.currentItemIndex, 0));
    for (let index = 0; index < Math.min(completedItems, count); index += 1) {
      definitelyCompleted.add(index);
    }
  } else if (mechanic === 'DECK') {
    const deck = Array.isArray(params.deck_order) ? params.deck_order : [];
    const cardsCompleted = Math.max(0, numberOr(runtime?.currentItemIndex, 0));
    for (let index = 0; index < Math.min(cardsCompleted, deck.length); index += 1) {
      const card = deck[index];
      const position = (Math.max(1, numberOr(card?.suit_index, 1)) - 1) % count;
      if (currentManualAssignment(exercises[position], index)) performed.add(position);
    }
  } else if (['STRENGTH', 'SETS_REPS'].includes(mechanic)) {
    const completedStations = Math.max(0, numberOr(runtime?.manualStep, 1) - 1);
    const sets = Math.max(1, numberOr(params.sets, 1));
    const stationCounts = Array(count).fill(0);
    for (let station = 0; station < completedStations; station += 1) {
      const position = station % count;
      if (currentManualAssignment(exercises[position], station)) stationCounts[position] += 1;
    }
    stationCounts.forEach((value, index) => {
      if (value >= sets) definitelyCompleted.add(index);
      else if (value > 0) performed.add(index);
    });
  }

  const partialKeys=new Set(confirmedWodPartialSides(runtime,exercises)
    .filter(({exercise})=>ordinal==null||currentManualAssignment(exercise,ordinal))
    .map(({exercise})=>exerciseKey(exercise)));
  exercises.forEach((exercise, index) => {
    const key = exerciseKey(exercise);
    if (!key) return;
    if (definitelyCompleted.has(index)) result.set(key, 'completed');
    else if (performed.has(index)||partialKeys.has(key)) result.set(key, 'adapted');
    else result.set(key, 'not_completed');
  });

  return result;
}

// Preserve the existing persisted enum; record why the status was assigned.
function explicitExecutionDecision(exercise) {
  const actual=exercise?.performanceActualJson??exercise?.performance_actual_json??{};
  return actual.execution_status_origin==='USER_EXPLICIT' ||
    exercise?.adaptationSource==='manual' ||
    Boolean(exercise?.executionReasonCode??exercise?.execution_reason_code);
}

export function protocolExercisePatch(exercise, nextStatus, runtime) {
  if(!nextStatus||explicitExecutionDecision(exercise))return {};
  return {
    status:nextStatus,userExecutionStatus:nextStatus,
    performanceActualJson:{
      ...(exercise?.performanceActualJson??exercise?.performance_actual_json??{}),
      execution_status_origin:'PROTOCOL_RESULT',
      execution_detail:nextStatus==='adapted'?'PARTIAL':nextStatus==='not_completed'?'NOT_REACHED':'COMPLETE',
      protocol_finish_reason:runtime?.finishReason??null,
    },
  };
}

export function executionFeedbackKind(exercise) {
  const status=String(exercise?.userExecutionStatus??exercise?.user_execution_status??exercise?.status??'pending').toLowerCase();
  const actual=exercise?.performanceActualJson??exercise?.performance_actual_json??{};
  if(!explicitExecutionDecision(exercise)&&actual.execution_status_origin==='PROTOCOL_RESULT'){
    if(actual.execution_detail==='PARTIAL'&&status==='adapted')return 'partial';
    if(actual.execution_detail==='NOT_REACHED'&&['not_completed','skipped'].includes(status))return 'not_reached';
  }
  return status==='skipped'?'not_completed':status;
}

export function applyWodRuntimeStatuses(allExercises, block, runtime) {
  const source = Array.isArray(allExercises) ? allExercises : [];
  const statuses = deriveWodExerciseStatuses(block, runtime);
  if (statuses.size === 0) return source;

  return source.map((exercise) => {
    const blockKey = String(exercise?.blockKey ?? exercise?.block ?? '').toLowerCase();
    if (blockKey !== 'wod') return exercise;
    const key = exerciseKey(exercise);
    const nextStatus = key ? statuses.get(key) : null;
    return nextStatus ? { ...exercise, ...protocolExercisePatch(exercise,nextStatus,runtime) } : exercise;
  });
}
