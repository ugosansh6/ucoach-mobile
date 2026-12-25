import PlayerExerciseArtwork from '../exercises/PlayerExerciseArtwork';
import { MechanicSignature } from '../creation/MechanicCarousel';
import { PlayerCounters, PlayerExerciseDescription } from './PlayerControls';
import { wodSideContext, wodPartialSideDose, toggleWodSideConfirmation, wodExerciseAtOccurrence, wodGroupedOrdinal } from '../../services/wodProtocolOutcome';
import { explicitScopedWork, hasSideMention, prescriptionScopeSuffix, executionModeLabel } from '../../utils/prescriptionDisplay';
import { wodOccurrenceConfirmation } from '../../utils/composerPlayerProgress';
import ExerciseName from '../exercises/ExerciseName';
import {
  useCallback,
  useEffect,
  useMemo,
  useRef,
  useState,
} from 'react';
import {
  ActivityIndicator,
  Pressable,
  StyleSheet,
  Text,
  Vibration,
  View,
} from 'react-native';
import { Ionicons } from '@expo/vector-icons';
import { setAudioModeAsync, useAudioPlayer } from 'expo-audio';

import { useUgerodTheme } from '../../contexts/UgerodThemeContext';

const wodBeep = require('../../../assets/sounds/tabata-beep.wav');
const RING_SEGMENTS = 48;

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

function formatClock(totalSeconds) {
  const safe = Math.max(0, Math.floor(Number(totalSeconds) || 0));
  const minutes = Math.floor(safe / 60);
  const seconds = safe % 60;
  return `${minutes}:${String(seconds).padStart(2, '0')}`;
}

function paramsFromBlock(block) {
  return (
    block?.source?.parameters ??
    block?.source?.mechanicJson?.parameters ??
    block?.source?.mechanic_json?.parameters ??
    {}
  );
}

function mechanicFromBlock(block) {
  return normalizeMechanic(
    block?.source?.mechanic ??
      block?.source?.mechanicJson?.mechanic_key ??
      block?.source?.mechanic_json?.mechanic_key ??
      block?.mechanic ??
      ''
  );
}

function variantFromBlock(block) {
  return normalizeMechanic(
    block?.source?.variant ??
      block?.source?.mechanicJson?.variant_key ??
      block?.source?.mechanic_json?.variant_key ??
      ''
  );
}

function prescriptionObject(exercise) {
  return exercise?.prescriptionJson ?? exercise?.prescription_json ?? {};
}

function overlayForExercise(exercise) {
  return prescriptionObject(exercise)?.mechanic_overlay ?? {};
}

function exercisePrescription(exercise) {
  const p = prescriptionObject(exercise);
  const legacy=typeof exercise?.prescription==='string'?exercise.prescription.trim():'';
  const scoped=explicitScopedWork(p,{showTotal:hasSideMention(legacy)});
  if(scoped && (scoped.scope==='total'||!hasSideMention(legacy))){
    const load=Number(p.load_kg);
    return scoped.label+(Number.isFinite(load)&&load>0?' · '+load+' kg':'');
  }
  if (legacy) return legacy;
  if (p.execution_target_reps != null) {
    return `${p.execution_target_reps} ${p.reps_semantics === 'per_side' ? 'reps / côté' : 'reps'}`;
  }
  if (p.execution_target_duration_seconds != null) return `${p.execution_target_duration_seconds} sec${prescriptionScopeSuffix(p,'duration')}`;
  if (p.execution_target_distance_meters != null) return `${p.execution_target_distance_meters} m${prescriptionScopeSuffix(p,'distance')}`;
  return 'Prescription UGEROD';
}

// The protocol owns the dose; explicit movement modality is independent of it.
function wodDoseWithMode(exercise, label) {
  const p = prescriptionObject(exercise);
  const mode = executionModeLabel(p);
  if (!mode || !label || label === 'Récupération') return label;
  const hint = p.execution_side_mode === 'alternating' ? 'alterner les côtés' : mode;
  if (String(label).toLowerCase().includes(hint.toLowerCase())) return label;
  return label + ' · ' + hint;
}

function repsSemanticsSuffix(exercise) {
  return String(prescriptionObject(exercise)?.reps_semantics ?? '').toLowerCase() === 'per_side'
    ? ' / côté'
    : '';
}

function repsForStage(exercise, stage, direction = 'ascending', stageCount = null) {
  const overlay = overlayForExercise(exercise);
  const p = prescriptionObject(exercise);
  const start = Math.max(
    1,
    numberOr(
      overlay.start_reps ?? overlay.base_reps ?? p.execution_target_reps ?? p.reps_min,
      1
    )
  );
  const increment = Math.max(1, numberOr(overlay.increment_reps, 1));

  if (direction === 'descending') {
    const safeStageCount = Math.max(1, numberOr(stageCount, 1));
    const first = Math.max(
      start,
      numberOr(
        overlay.first_stage_reps,
        start + Math.max(0, safeStageCount - 1) * increment
      )
    );
    return Math.max(start, first - Math.max(0, stage - 1) * increment);
  }

  return Math.max(1, start + Math.max(0, stage - 1) * increment);
}

function stageSequenceLabel(exercise, stageCount, direction = 'ascending') {
  const count = Math.max(1, numberOr(stageCount, 1));
  const values = Array.from({ length: count }, (_, index) =>
    repsForStage(exercise, index + 1, direction, count)
  );
  return `${values.join(' → ')} reps${repsSemanticsSuffix(exercise)}`;
}

function progressiveSequenceLabel(exercise) {
  const first = repsForStage(exercise, 1, 'ascending');
  const second = repsForStage(exercise, 2, 'ascending');
  const third = repsForStage(exercise, 3, 'ascending');
  return `${first} → ${second} → ${third} → … reps${repsSemanticsSuffix(exercise)}`;
}

function singleDosePrescription(exercise) {
  const p = prescriptionObject(exercise);
  if (p.execution_target_reps != null) {
    return `${p.execution_target_reps} reps${repsSemanticsSuffix(exercise)}`;
  }
  if (p.execution_target_duration_seconds != null) {
    return `${p.execution_target_duration_seconds} sec${prescriptionScopeSuffix(p,'duration')}`;
  }
  if (p.execution_target_distance_meters != null) {
    return `${p.execution_target_distance_meters} m${prescriptionScopeSuffix(p,'distance')}`;
  }
  return exercisePrescription(exercise);
}

function previewPrescriptionForMechanic(mechanic, params, exercise) {
  if (mechanic === 'PYRAMID') {
    const multipliers = Array.isArray(params?.multipliers) && params.multipliers.length
      ? params.multipliers
      : [1, 2, 3, 2, 1];
    return pyramidSequenceLabel(exercise, multipliers);
  }

  if (mechanic === 'LADDER' || mechanic === 'COUPLET') {
    const rungs = Math.max(1, numberOr(params?.rungs, 1));
    const descending =
      mechanic === 'COUPLET' &&
      (
        String(params?.variant_key ?? '').toUpperCase() === 'DESCENDING_COUPLET' ||
        String(params?.sequence_direction ?? '').toLowerCase() === 'descending'
      );
    return stageSequenceLabel(exercise, rungs, descending ? 'descending' : 'ascending');
  }

  if (mechanic === 'PROGRESSIVE_INTERVAL') {
    return progressiveSequenceLabel(exercise);
  }

  if (mechanic === 'HIIT') {
    const workSeconds = Math.max(
      1,
      numberOr(
        overlayForExercise(exercise)?.work_seconds ??
          params?.work_seconds ??
          prescriptionObject(exercise)?.duration_seconds_min,
        40
      )
    );
    return `${workSeconds} sec de travail`;
  }

  if (mechanic === 'DECK') {
    return 'Répétitions selon la carte';
  }

  if (mechanic === 'SETS_REPS' || mechanic === 'STRENGTH') {
    return singleDosePrescription(exercise);
  }

  return exercisePrescription(exercise);
}

function pyramidReps(exercise, multiplier) {
  const overlay = overlayForExercise(exercise);
  const p = prescriptionObject(exercise);
  const base = Math.max(1, numberOr(overlay.base_reps ?? p.execution_target_reps ?? p.reps_min, 1));
  return Math.round(base * multiplier);
}

function pyramidSequenceLabel(exercise, multipliers = [1, 2, 3, 2, 1]) {
  const safeMultipliers =
    Array.isArray(multipliers) && multipliers.length > 0
      ? multipliers.map((value) => Math.max(1, numberOr(value, 1)))
      : [1, 2, 3, 2, 1];

  const reps = safeMultipliers.map((multiplier) => pyramidReps(exercise, multiplier));
  const semantics = String(prescriptionObject(exercise)?.reps_semantics ?? '').toLowerCase();
  return `${reps.join(' → ')} reps${semantics === 'per_side' ? ' / côté' : ''}`;
}

function playerTitle(mechanic, variant) {
  if (mechanic === 'PROGRESSIVE_INTERVAL' && variant === 'DEATH_BY') return 'Death By';
  if (mechanic === 'PROGRESSIVE_INTERVAL' && variant === 'DEATH_BY_COUPLET') return 'Death By Couplet';
  if (mechanic === 'COUPLET' && variant === 'ASCENDING_COUPLET') return 'Couplet ascendant';
  if (mechanic === 'COUPLET' && variant === 'DESCENDING_COUPLET') return 'Couplet descendant';
  const labels = {
    AMRAP: 'AMRAP',
    EMOM: 'EMOM',
    FOR_TIME: 'For Time',
    CIRCUIT: 'Circuit',
    HIIT: 'HIIT',
    LADDER: 'Ladder',
    PYRAMID: 'Pyramide',
    PROGRESSIVE_INTERVAL: 'Progressif',
    ODD_EVEN: 'Odd / Even',
    EVERY_X_MINUTES: 'Every X Minutes',
    CHIPPER: 'Chipper',
    REP_TARGET: 'Rep Target',
    COUPLET: 'Couplet',
    DECK: 'Deck-style',
    STRENGTH: 'Musculation',
    SETS_REPS: 'Séries / reps',
  };
  return labels[mechanic] ?? mechanic.replaceAll('_', ' ');
}

function totalSecondsForMechanic({ mechanic, params, durationMinutes, exerciseCount }) {
  const budget = Math.max(1, numberOr(params.wod_budget_minutes ?? durationMinutes, durationMinutes || 10)) * 60;
  if (mechanic === 'AMRAP') return Math.max(1, numberOr(params.duration_minutes, durationMinutes || 10)) * 60;
  if (mechanic === 'EMOM') {
    if (params.duration_minutes) return Math.max(1, numberOr(params.duration_minutes, durationMinutes || 10)) * 60;
    return Math.max(1, numberOr(params.cycles, 1)) * Math.max(1, exerciseCount) * Math.max(1, numberOr(params.station_seconds, 60));
  }
  if (mechanic === 'HIIT') {
    return Math.max(1, numberOr(params.rounds, 1)) * Math.max(1, numberOr(params.exercise_count, exerciseCount || 1)) *
      (Math.max(1, numberOr(params.work_seconds, 40)) + Math.max(0, numberOr(params.rest_seconds, 20)));
  }
  if (mechanic === 'FOR_TIME') return Math.max(1, numberOr(params.cap_seconds, budget));
  if (mechanic === 'ODD_EVEN') return Math.max(1, numberOr(params.cycles, 1)) * 2 * Math.max(1, numberOr(params.station_seconds, 60));
  if (mechanic === 'EVERY_X_MINUTES') return Math.max(1, numberOr(params.cycles, 1)) * Math.max(1, numberOr(params.interval_seconds, 120));
  if (mechanic === 'PROGRESSIVE_INTERVAL') return Math.max(1, numberOr(params.time_limit_seconds, budget));
  return null;
}

function protocolSummary(mechanic, params, exercises, durationMinutes) {
  if (mechanic === 'AMRAP') return `${numberOr(params.duration_minutes, durationMinutes)} min · maximum de tours`;
  if (mechanic === 'EMOM') return `${numberOr(params.station_seconds, 60)}s par station · ${numberOr(params.cycles, 1)} cycles`;
  if (mechanic === 'FOR_TIME') return `${numberOr(params.rounds, 1)} tours · cap ${formatClock(numberOr(params.cap_seconds, durationMinutes * 60))}`;
  if (mechanic === 'CIRCUIT') return `${numberOr(params.rounds, 1)} tours · ${numberOr(params.rest_between_rounds_seconds, 0)}s repos`;
  if (mechanic === 'HIIT') return `${numberOr(params.rounds, 1)} tours · ${numberOr(params.work_seconds, 40)}s / ${numberOr(params.rest_seconds, 20)}s`;
  if (mechanic === 'LADDER' || mechanic === 'COUPLET') return `${numberOr(params.rungs, 1)} étapes`;
  if (mechanic === 'PYRAMID') {
    const multipliers = Array.isArray(params.multipliers) && params.multipliers.length
      ? params.multipliers
      : [1, 2, 3, 2, 1];
    return `${multipliers.length} passages · les reps montent puis redescendent`;
  }
  if (mechanic === 'ODD_EVEN') return `${numberOr(params.cycles, 1)} cycles · alternance impaire / paire`;
  if (mechanic === 'EVERY_X_MINUTES') return `${numberOr(params.cycles, 1)} cycles · départ toutes les ${formatClock(numberOr(params.interval_seconds, 120))}`;
  if (mechanic === 'PROGRESSIVE_INTERVAL') return `${formatClock(numberOr(params.interval_seconds, 60))} par étape · progression jusqu’à l’échec ou au cap`;
  if (mechanic === 'CHIPPER') return `${exercises.length} exercices · un seul passage`;
  if (mechanic === 'REP_TARGET') return `${numberOr(params.total_rep_target, 0)} reps au total`;
  if (mechanic === 'DECK') return `${numberOr(params.cards, 52)} cartes prévues`;
  if (mechanic === 'SETS_REPS' || mechanic === 'STRENGTH') return `${numberOr(params.sets, 1)} séries · ${numberOr(params.rest_between_exercises_seconds, 0)}s repos`;
  return `${durationMinutes} min`;
}

function appendRuntimeEvent(current, eventType, elapsedSeconds, payload = {}, occurrence = null) {
  const safeElapsed = Math.max(0, Math.floor(numberOr(elapsedSeconds, 0)));
  const events = Array.isArray(current) ? current : [];
  const key = occurrence
    ? `wod-occurrences-v1:${eventType}:${occurrence.ordinal}`
    : `play013:${eventType}:${events.length}:${safeElapsed}`;
  if (occurrence && events.some(event => event.idempotency_key === key)) return events;
  return [
    ...events,
    {
      event_type: eventType,
      occurred_at: new Date().toISOString(),
      idempotency_key: key,
      payload: { elapsed_seconds: safeElapsed, ...payload, ...(occurrence ? { occurrence } : {}) },
    },
  ];
}

function useSecondClock({ started, paused, finished, maxSeconds, initialElapsed, onAutoFinish }) {
  const [elapsed, setElapsed] = useState(Math.max(0, numberOr(initialElapsed, 0)));
  useEffect(() => {
    if (!started || paused || finished) return undefined;
    let lastTickAt = Date.now();
    const timer = setInterval(() => {
      const now = Date.now();
      const delta = Math.max(1, Math.floor((now - lastTickAt) / 1000));
      lastTickAt = now;
      setElapsed((current) => {
        const next = current + delta;
        if (maxSeconds != null && next >= maxSeconds) {
          setTimeout(() => onAutoFinish?.(maxSeconds), 0);
          return maxSeconds;
        }
        return next;
      });
    }, 1000);
    return () => clearInterval(timer);
  }, [finished, maxSeconds, onAutoFinish, paused, started]);
  return [elapsed, setElapsed];
}

export default function WodProtocolPlayerV3({
  block,
  initialRuntime = null,
  onBeforeStart,
  executionEnabled = true,
  onRuntimeChange,
  canChangeFormat = false,
  onChangeFormat = null,
}) {
  const { colors } = useUgerodTheme();
  const styles = useMemo(() => createStyles(colors), [colors]);
  const mechanic = mechanicFromBlock(block);
  const variant = variantFromBlock(block);
  const params = paramsFromBlock(block);
  const exercises = Array.isArray(block?.exercises) ? block.exercises : [];
  const durationMinutes = Math.max(1, numberOr(block?.durationMinutes, 10));
  const timedMechanics = useMemo(() => new Set([
    'AMRAP', 'EMOM', 'FOR_TIME', 'HIIT', 'ODD_EVEN', 'EVERY_X_MINUTES', 'PROGRESSIVE_INTERVAL',
  ]), []);

  const beepPlayer = useAudioPlayer(wodBeep, { keepAudioSessionActive: true });
  useEffect(() => {
    setAudioModeAsync({ playsInSilentMode: true, interruptionMode: 'mixWithOthers' }).catch(() => {});
  }, []);
  const playBeep = useCallback((count = 1) => {
    for (let index = 0; index < count; index += 1) {
      setTimeout(() => {
        try {
          beepPlayer.seekTo(0);
          beepPlayer.play();
        } catch {}
      }, index * 170);
    }
  }, [beepPlayer]);

  const [started, setStarted] = useState(Boolean(initialRuntime?.started));
  const [paused, setPaused] = useState(Boolean(initialRuntime?.paused));
  const [starting, setStarting] = useState(false);
  const [startError, setStartError] = useState('');
  const [finished, setFinished] = useState(Boolean(initialRuntime?.finished));
  const [finishReason, setFinishReason] = useState(initialRuntime?.finishReason ?? null);
  const [completedRounds, setCompletedRounds] = useState(Math.max(0, numberOr(initialRuntime?.completedRounds, 0)));
  const [manualStep, setManualStep] = useState(Math.max(1, numberOr(initialRuntime?.manualStep, 1)));
  const [currentItemIndex, setCurrentItemIndex] = useState(Math.max(0, numberOr(initialRuntime?.currentItemIndex, 0)));
  const [restRemaining, setRestRemaining] = useState(Math.max(0, numberOr(initialRuntime?.restRemaining, 0)));
  const [events, setEvents] = useState(Array.isArray(initialRuntime?.executionEvents) ? initialRuntime.executionEvents : []);
  const [roundSplits, setRoundSplits] = useState(Array.isArray(initialRuntime?.roundSplits) ? initialRuntime.roundSplits : []);
  const [holdTimers,setHoldTimers]=useState(initialRuntime?.holdTimers??null);
  const [sideConfirmations,setSideConfirmations]=useState(initialRuntime?.sideConfirmations??null);
  const [viewMode, setViewMode] = useState(() =>
    ['EMOM', 'ODD_EVEN', 'HIIT', 'CHIPPER', 'REP_TARGET', 'DECK', 'SETS_REPS', 'STRENGTH'].includes(mechanic)
      ? 'movement' : 'list'
  );

  const totalSeconds = useMemo(() => totalSecondsForMechanic({
    mechanic, params, durationMinutes, exerciseCount: exercises.length,
  }), [durationMinutes, exercises.length, mechanic, params]);

  const finish = useCallback((reason = 'completed', elapsedOverride = null) => {
    if (finished) return;
    setFinished(true);
    setPaused(false);
    setFinishReason(reason);
    setEvents((current) => appendRuntimeEvent(
      current,
      'WOD_FINISHED',
      elapsedOverride,
      { reason }
    ));
    playBeep(2);
    Vibration.vibrate([0, 100, 60, 100]);
  }, [finished, playBeep]);

  const handleAutoFinish = useCallback((seconds) => {
    if (mechanic === 'FOR_TIME' || mechanic === 'PROGRESSIVE_INTERVAL') finish('time_cap', seconds);
    else finish('timer_complete', seconds);
  }, [finish, mechanic]);

  const [elapsed] = useSecondClock({
    started: started && executionEnabled,
    paused,
    finished,
    maxSeconds: totalSeconds,
    initialElapsed: initialRuntime?.elapsedSeconds ?? 0,
    onAutoFinish: handleAutoFinish,
  });
  const activeGroup = wodGroupedOrdinal({ mechanic, completedRounds, manualStep, elapsedSeconds:elapsed, parameters:params });
  const activeExercises = activeGroup == null ? exercises : exercises.map(exercise => wodExerciseAtOccurrence(exercise,activeGroup));
  const pendingReplacement = activeExercises.some((exercise,index) => exercise?.id !== exercises[index]?.id);

  useEffect(() => {
    if (!executionEnabled || restRemaining <= 0 || paused || finished) return undefined;
    let lastTickAt = Date.now();
    const timer = setInterval(() => {
      const now = Date.now();
      const delta = Math.max(1, Math.floor((now - lastTickAt) / 1000));
      lastTickAt = now;
      setRestRemaining((current) => {
        if (current <= delta) {
          playBeep();
          Vibration.vibrate(60);
          return 0;
        }
        return current - delta;
      });
    }, 1000);
    return () => clearInterval(timer);
  }, [executionEnabled, finished, paused, playBeep, restRemaining > 0]);

  const derived = useMemo(() => {
    if (mechanic === 'EMOM') {
      const stationSeconds = Math.max(1, numberOr(params.station_seconds, 60));
      const minuteIndex = Math.floor(elapsed / stationSeconds);
      const exerciseIndex = minuteIndex % Math.max(1, exercises.length);
      return {
        phaseKey: `emom-${minuteIndex}`,
        currentExercise: exercises[exerciseIndex] ?? null,
        nextExercise: exercises[(exerciseIndex + 1) % Math.max(1, exercises.length)] ?? null,
        phaseRemaining: Math.max(0, stationSeconds - (elapsed % stationSeconds)),
        phaseDuration: stationSeconds,
        label: `Minute ${minuteIndex + 1}`,
      };
    }
    if (mechanic === 'HIIT') {
      const work = Math.max(1, numberOr(params.work_seconds, 40));
      const rest = Math.max(0, numberOr(params.rest_seconds, 20));
      const stationDuration = Math.max(1, work + rest);
      const stationIndex = Math.floor(elapsed / stationDuration);
      const within = elapsed % stationDuration;
      const inWork = within < work;
      const exerciseCount = Math.max(1, numberOr(params.exercise_count, exercises.length || 1));
      const exerciseIndex = stationIndex % Math.max(1, exercises.length);
      return {
        phaseKey: `hiit-${stationIndex}-${inWork ? 'work' : 'rest'}`,
        currentExercise: exercises[exerciseIndex] ?? null,
        nextExercise: exercises[(exerciseIndex + 1) % Math.max(1, exercises.length)] ?? null,
        phaseRemaining: inWork ? Math.max(0, work - within) : Math.max(0, stationDuration - within),
        phaseDuration: inWork ? work : Math.max(1, rest),
        phase: inWork ? 'Effort' : 'Récupération',
        round: Math.floor(stationIndex / exerciseCount) + 1,
      };
    }
    if (mechanic === 'ODD_EVEN') {
      const stationSeconds = Math.max(1, numberOr(params.station_seconds, 60));
      const minuteIndex = Math.floor(elapsed / stationSeconds);
      const odd = (minuteIndex + 1) % 2 === 1;
      const index = Math.max(0, numberOr(odd ? params.odd_position : params.even_position, odd ? 1 : 2) - 1);
      return {
        phaseKey: `odd-even-${minuteIndex}`,
        currentExercise: exercises[index] ?? exercises[0] ?? null,
        phaseRemaining: Math.max(0, stationSeconds - (elapsed % stationSeconds)),
        phaseDuration: stationSeconds,
        label: `Minute ${minuteIndex + 1} · ${odd ? 'impaire' : 'paire'}`,
      };
    }
    if (mechanic === 'EVERY_X_MINUTES') {
      const interval = Math.max(1, numberOr(params.interval_seconds, 120));
      const cycleIndex = Math.floor(elapsed / interval);
      return {
        phaseKey: `every-${cycleIndex}`,
        phaseRemaining: Math.max(0, interval - (elapsed % interval)),
        phaseDuration: interval,
        label: `Cycle ${cycleIndex + 1} / ${Math.max(1, numberOr(params.cycles, 1))}`,
      };
    }
    if (mechanic === 'PROGRESSIVE_INTERVAL') {
      const interval = Math.max(1, numberOr(params.interval_seconds, 60));
      const stage = Math.floor(elapsed / interval) + 1;
      return {
        phaseKey: `progressive-${stage}`,
        stage,
        phaseRemaining: Math.max(0, interval - (elapsed % interval)),
        phaseDuration: interval,
        label: `Étape ${stage}`,
      };
    }
    return {};
  }, [elapsed, exercises, mechanic, params]);

  const lastPhaseKey = useRef(null);

  useEffect(() => {
    if (!executionEnabled || !started || paused || finished || !derived.phaseKey) return;
    if (lastPhaseKey.current === derived.phaseKey) return;
    if (lastPhaseKey.current != null) {
      playBeep();
      Vibration.vibrate(70);
    }
    lastPhaseKey.current = derived.phaseKey;
  }, [derived.phaseKey, executionEnabled, finished, paused, playBeep, started]);

  useEffect(() => {
    if (!executionEnabled || !started || paused || finished) return;
    const remaining = derived.phaseRemaining ??
      (totalSeconds != null ? Math.max(0, totalSeconds - elapsed) : null);
    if (remaining != null && remaining > 0 && remaining <= 3) {
      playBeep();
      Vibration.vibrate(30);
    }
  }, [derived.phaseRemaining, elapsed, executionEnabled, finished, paused, playBeep, started, totalSeconds]);

  const runtime = useMemo(() => ({
    version: 'play-013-wod-player-v3',
    mechanic,
    variant: variant || null,
    started,
    paused,
    finished,
    finishReason,
    elapsedSeconds: elapsed,
    totalSeconds,
    completedRounds,
    manualStep,
    currentItemIndex,
    currentStage: derived.stage ?? null,
    phase: derived.phase ?? null,
    phaseRemainingSeconds: derived.phaseRemaining ?? null,
    parameters: params,
    controlledWindow: timedMechanics.has(mechanic),
    occurrenceVersion: 'wod-occurrences-v1',
    restRemaining,
    executionEvents: events,
    roundSplits,
    holdTimers,
    sideConfirmations,
  }), [
    completedRounds, currentItemIndex, derived.phase, derived.phaseRemaining, derived.stage,
    elapsed, events, finishReason, finished, holdTimers, manualStep, mechanic, params, paused,
    restRemaining, roundSplits, sideConfirmations, started, timedMechanics, totalSeconds, variant,
  ]);

  useEffect(() => {
    onRuntimeChange?.(runtime);
  }, [onRuntimeChange, runtime]);

  async function start() {
    if (!executionEnabled) {
      setStartError('Démarre d’abord la séance avant de lancer le WOD.');
      return;
    }
    if (starting || started || finished) return;
    setStarting(true);
    setStartError('');
    try {
      await onBeforeStart?.();
      setStarted(true);
      setPaused(false);
      setEvents((current) => appendRuntimeEvent(current, 'WOD_STARTED', 0));
      playBeep();
      Vibration.vibrate(60);
    } catch (error) {
      setStartError(error?.message ?? 'Impossible de démarrer le WOD.');
    } finally {
      setStarting(false);
    }
  }

  function togglePause() {
    if (!started || finished) return;
    const next = !paused;
    setPaused(next);
    setEvents((current) => appendRuntimeEvent(
      current,
      next ? 'WOD_PAUSED' : 'WOD_RESUMED',
      elapsed
    ));
  }

  // A full explicit confirmation supersedes the transient controls of that
  // unit. Keep its occurrence event, not stale side/timer state which would
  // otherwise protect a future visit of the same stable station.
  function recordConfirmedUnit(eventType, payload, occurrence) {
    setEvents((current) => appendRuntimeEvent(current, eventType, elapsed, payload, occurrence));
    if (occurrence) {
      setHoldTimers(null);
      setSideConfirmations(null);
    }
  }

  function completeRound() {
    if (restRemaining > 0 || finished) return;
    const next = completedRounds + 1;
    setCompletedRounds(next);
    setRoundSplits((current) => current.some(split => split.round_index === next)
      ? current : [...current, { round_index: next, elapsed_seconds: elapsed }]);
    recordConfirmedUnit('ROUND_COMPLETED',
      { round_index: next }, wodOccurrenceConfirmation(completedRounds, activeExercises));
    const target = params.rounds != null ? Math.max(1, numberOr(params.rounds, 1)) : null;
    if (mechanic !== 'AMRAP' && target != null && next >= target) {
      finish('rounds_complete', elapsed);
      return;
    }
    const rest = Math.max(0, numberOr(params.rest_between_rounds_seconds, 0));
    if (rest > 0) setRestRemaining(rest);
  }

  function completeStep(maxSteps) {
    recordConfirmedUnit('STEP_COMPLETED',
      { step: manualStep }, wodOccurrenceConfirmation(manualStep - 1, activeExercises));
    if (manualStep >= maxSteps) {
      finish('steps_complete', elapsed);
      return;
    }
    setManualStep(manualStep + 1);
  }

  function completeItem() {
    recordConfirmedUnit('ITEM_COMPLETED',
      { item_index: currentItemIndex }, wodOccurrenceConfirmation(currentItemIndex, [exercises[currentItemIndex]]));
    if (currentItemIndex >= exercises.length - 1) {
      finish('sequence_complete', elapsed);
      return;
    }
    setCurrentItemIndex(currentItemIndex + 1);
  }

  function completeSet() {
    if (restRemaining > 0) return;
    const sets = Math.max(1, numberOr(params.sets, 1));
    const total = sets * Math.max(1, exercises.length);
    recordConfirmedUnit('SET_COMPLETED', { set_station: manualStep },
      wodOccurrenceConfirmation(manualStep - 1, [exercises[(manualStep - 1) % exercises.length]]));
    if (manualStep >= total) {
      finish('sets_complete', elapsed);
      return;
    }
    setManualStep(manualStep + 1);
    setRestRemaining(Math.max(0, numberOr(params.rest_between_exercises_seconds, 0)));
  }

  if (!mechanic) {
    return (
      <View style={styles.shell}>
        <Text style={styles.errorTitle}>Format indisponible</Text>
        <Text style={styles.muted}>Le WOD ne contient pas de mécanique exécutable.</Text>
      </View>
    );
  }

  const title = playerTitle(mechanic, variant);
  const summary = protocolSummary(mechanic, params, exercises, durationMinutes);

  return (
    <View style={styles.shell}>
      {!started && !finished ? (
        <StartPanel
          title={title}
          summary={summary}
          exercises={exercises}
          mechanic={mechanic}
          params={params}
          loading={starting}
          error={startError}
          executionEnabled={executionEnabled}
          onStart={start}
          canChangeFormat={canChangeFormat}
          onChangeFormat={onChangeFormat}
          styles={styles}
          colors={colors}
        />
      ) : null}

      {started && !finished ? (
        <>
          <View style={styles.runtimeHeader}>
            <View style={styles.mechanicHeading}>
              <MechanicSignature mechanic={mechanic} colors={colors} compact />
              <Text style={styles.runtimeTitle}>{title}</Text>
            </View>
            <Pressable accessibilityRole="button" accessibilityLabel={paused ? 'Reprendre le WOD' : 'Mettre le WOD en pause'} onPress={togglePause} style={styles.pauseButton}>
              <Ionicons name={paused ? 'play' : 'pause'} size={20} color={colors.text} />
            </Pressable>
          </View>

          {paused ? <View style={styles.pauseNotice}><Text style={styles.pauseNoticeText}>En pause</Text></View> : null}
          {pendingReplacement ? <Text style={styles.muted}>Remplacement au prochain passage.</Text> : null}
          <View style={styles.viewPicker}>
            {[[ 'movement', 'Vue mouvement' ], [ 'list', 'Vue liste' ]].map(([value, label]) => (
              <Pressable key={value} accessibilityRole="button" accessibilityLabel={label} aria-pressed={viewMode === value}
                onPress={() => setViewMode(value)} style={[styles.viewButton, viewMode === value && styles.viewButtonActive]}>
                <Text style={styles.viewButtonText}>{label}</Text>
              </Pressable>
            ))}
          </View>

          <RuntimeBody
            viewMode={viewMode}
            paused={paused}
            mechanic={mechanic}
            variant={variant}
            params={params}
            exercises={activeExercises}
            elapsed={elapsed}
            totalSeconds={totalSeconds}
            derived={derived}
            completedRounds={completedRounds}
            manualStep={manualStep}
            currentItemIndex={currentItemIndex}
            restRemaining={restRemaining}
            holdTimers={holdTimers}
            setHoldTimers={setHoldTimers}
            sideConfirmations={sideConfirmations}
            setSideConfirmations={setSideConfirmations}
            holdDisabled={!executionEnabled}
            onRound={completeRound}
            onStep={completeStep}
            onItem={completeItem}
            onSet={completeSet}
            onFailure={() => finish('observed_failure', elapsed)}
            onDeckNext={() => {
              const deck = Array.isArray(params.deck_order) ? params.deck_order : [];
              const station = exercises[deck[currentItemIndex]?.suit_index - 1];
              setEvents((current) => appendRuntimeEvent(current, 'CARD_COMPLETED', elapsed,
                { card_index: currentItemIndex }, wodOccurrenceConfirmation(currentItemIndex, [station])));
              if (currentItemIndex >= deck.length - 1) finish('deck_complete', elapsed);
              else setCurrentItemIndex(currentItemIndex + 1);
            }}
            styles={styles}
            colors={colors}
          />

          {mechanic !== 'PROGRESSIVE_INTERVAL' ? (
            <Pressable accessibilityRole="button" onPress={() => finish('manual_stop', elapsed)} style={styles.stopButton}>
              <Text style={styles.stopText}>Arrêter le WOD</Text>
            </Pressable>
          ) : null}
        </>
      ) : null}

      {finished ? (
        <View style={styles.finishedPanel}>
          <View style={styles.finishedIcon}><Ionicons name="checkmark" size={22} color={colors.textOnAccent} /></View>
          <Text style={styles.finishedTitle}>WOD terminé</Text>
          <Text style={styles.finishedMeta}>{title} · {formatClock(elapsed)}</Text>
          {finishReason === 'manual_stop' ? <Text style={styles.finishedNote}>Arrêt anticipé enregistré : UGEROD conservera uniquement le travail réellement observé.</Text> : null}
          {finishReason === 'time_cap' ? <Text style={styles.finishedNote}>Cap atteint : le résultat partiel sera conservé.</Text> : null}
          {finishReason === 'observed_failure' ? <Text style={styles.finishedNote}>Échec enregistré à l’étape {derived.stage ?? manualStep}.</Text> : null}
        </View>
      ) : null}
    </View>
  );
}

function StartPanel({
  title,
  summary,
  exercises,
  mechanic,
  params,
  loading,
  error,
  executionEnabled = true,
  onStart,
  canChangeFormat,
  onChangeFormat,
  styles,
  colors,
}) {
  return (
    <>
      <View style={styles.startTopRow}>
        <View style={styles.startHeader}>
          <View style={styles.readyDot} />
          <Text style={styles.readyLabel}>Prêt à démarrer</Text>
        </View>
        {canChangeFormat && typeof onChangeFormat === 'function' ? (
          <Pressable onPress={onChangeFormat} style={styles.changeFormatButton}>
            <Ionicons name="options-outline" size={16} color={colors.accent} />
            <Text style={styles.changeFormatText}>Changer</Text>
          </Pressable>
        ) : null}
      </View>
      <View style={styles.mechanicHeading}>
        <MechanicSignature mechanic={mechanic} colors={colors} compact />
        <Text style={styles.startTitle}>{title}</Text>
      </View>
      <Text style={styles.startSummary}>{summary}</Text>
      <View style={styles.previewList}>
        {exercises.map((exercise, index) => (
          <View key={exercise?._uiKey ?? exercise?.sessionExerciseId ?? exercise?.id ?? index} style={styles.previewRow}>
            <View style={styles.previewIndex}><Text style={styles.previewIndexText}>{index + 1}</Text></View>
            <PlayerExerciseArtwork exercise={exercise} compact/>
            <View style={styles.previewCopy}>
              <ExerciseName style={styles.previewName} exercise={exercise} fallback={exercise?.name ?? 'Exercice'}/>
              <Text style={styles.previewPrescription}>
                {wodDoseWithMode(exercise, previewPrescriptionForMechanic(mechanic, params, exercise))}
              </Text>
            </View>
          </View>
        ))}
      </View>
      {error ? <Text style={styles.errorText}>{error}</Text> : null}
      <Pressable
        accessibilityRole="button"
        accessibilityLabel="Démarrer le WOD"
        onPress={onStart}
        disabled={loading || !executionEnabled}
        style={[
          styles.primaryButton,
          (loading || !executionEnabled) && styles.disabled,
        ]}
      >
        {loading ? <ActivityIndicator size="small" color={colors.textOnAccent} /> : <Ionicons name="play" size={19} color={colors.textOnAccent} />}
        <Text style={styles.primaryButtonText}>
          {loading
            ? 'Démarrage…'
            : executionEnabled
              ? 'Démarrer le WOD'
              : 'Démarre d’abord la séance'}
        </Text>
      </Pressable>
    </>
  );
}

function RuntimeBody(props) {
  const {
    mechanic, variant, params, exercises, elapsed, totalSeconds, derived, viewMode,
    completedRounds, manualStep, currentItemIndex, restRemaining,
    onRound, onStep, onItem, onSet, onFailure, onDeckNext, styles, colors, paused,
    holdTimers,setHoldTimers,holdDisabled,sideConfirmations,setSideConfirmations,
  } = props;
  const holdContext=holdTimerContext({mechanic,completedRounds,manualStep,currentItemIndex,phaseKey:derived.phaseKey});
  const sideRuntime={mechanic,variant,parameters:params,completedRounds,manualStep,currentItemIndex};
  const sideContext=wodSideContext(sideRuntime);
  const sideProps={sideRuntime,sideContext,sideConfirmations,setSideConfirmations,sideExercises:exercises,paused:paused||holdDisabled,styles};
  const holdTimerProps={elapsed,paused:paused||holdDisabled,styles,holdTimers,setHoldTimers,holdContext,...sideProps};
  const ringProps = { styles, colors, paused };
  const displayProps = { exercises, styles, colors, viewMode };
  const itemKey = `${completedRounds}:${manualStep}`;
  const sideControls = (exercise) => <WodSideConfirmations exercise={exercise} {...sideProps} />;
  const holdControls = (exercise) => <>
    <ExerciseHoldTimers exercise={exercise} {...holdTimerProps} />
    {sideControls(exercise)}
  </>;
  const work = () => <WodExerciseView key={itemKey} {...displayProps} renderControls={holdControls} />;
  const stages = (stage, direction, steps) => (
    <WodExerciseView key={itemKey} {...displayProps}
      dose={(exercise) => `${repsForStage(exercise, stage, direction, steps)} reps${repsSemanticsSuffix(exercise)}`}
      renderControls={mechanic === 'PROGRESSIVE_INTERVAL' ? undefined : sideControls}
    />
  );
  const timedMovement = (exercise, nextExercise, currentDose, recovering = false) => (
    <WodExerciseView {...displayProps} current={exercise} nextExercise={nextExercise} recovering={recovering}
      dose={(item) => item === exercise && currentDose ? currentDose : previewPrescriptionForMechanic(mechanic, params, item)} />
  );


  if (mechanic === 'AMRAP') {
    const remaining = Math.max(0, numberOr(totalSeconds, 0) - elapsed);
    return <>
      <ProtocolRing value={remaining} total={totalSeconds} label="Temps restant" {...ringProps} />
      <Metric value={completedRounds} label="Tours terminés" styles={styles} colors={colors} />
      {work()}
      <Action label="Tour terminé" icon="checkmark" onPress={onRound} styles={styles} colors={colors} />
    </>;
  }

  if (mechanic === 'FOR_TIME') {
    return <>
      <ProtocolRing value={elapsed} total={totalSeconds} label="Chrono" countUp {...ringProps} />
      <View style={styles.metricPair}>
        <Metric value={formatClock(totalSeconds)} label="Cap" styles={styles} colors={colors} />
        <Metric value={`${completedRounds} / ${Math.max(1, numberOr(params.rounds, 1))}`} label="Tours" styles={styles} colors={colors} />
      </View>
      {work()}
      <Action label="Tour terminé" icon="checkmark" onPress={onRound} styles={styles} colors={colors} />
    </>;
  }

  if (mechanic === 'EMOM' || mechanic === 'ODD_EVEN') {
    return <>
      <ProtocolRing value={derived.phaseRemaining ?? 0} total={derived.phaseDuration ?? 60} label={derived.label ?? 'Intervalle'} {...ringProps} />
      {timedMovement(derived.currentExercise, derived.nextExercise)}
    </>;
  }

  if (mechanic === 'HIIT') {
    const recovery = derived.phase === 'Récupération';
    return <>
      <ProtocolRing
        value={derived.phaseRemaining ?? 0}
        total={derived.phaseDuration ?? 1}
        label={derived.phase ?? 'Effort'}
        phaseColor={recovery ? colors.accent : colors.secondaryAccent}
        {...ringProps}
      />
      <Text style={styles.phaseMeta}>Tour {derived.round ?? 1} / {Math.max(1, numberOr(params.rounds, 1))}</Text>
      {timedMovement(derived.currentExercise, derived.nextExercise,
        `${Math.max(1, numberOr(params.work_seconds, 40))} sec de travail`, recovery)}
    </>;
  }

  if (mechanic === 'EVERY_X_MINUTES') {
    return <>
      <ProtocolRing value={derived.phaseRemaining ?? 0} total={derived.phaseDuration ?? 120} label={derived.label ?? 'Cycle'} {...ringProps} />
      <Text style={styles.hint}>Réalise tout le travail ci-dessous puis récupère jusqu’au prochain départ.</Text>
      {work()}
    </>;
  }

  if (mechanic === 'PROGRESSIVE_INTERVAL') {
    const stage = derived.stage ?? 1;
    return <>
      <ProtocolRing value={derived.phaseRemaining ?? 0} total={derived.phaseDuration ?? 60} label={derived.label ?? `Étape ${stage}`} {...ringProps} />
      {stages(stage, 'ascending')}
      <Text style={styles.hint}>{variant === 'DEATH_BY' || variant === 'DEATH_BY_COUPLET' ? 'Chaque intervalle augmente la dose. Arrête dès que la prescription ne tient plus dans le temps.' : 'La dose progresse à chaque intervalle.'}</Text>
      <Pressable onPress={onFailure} accessibilityRole="button" style={styles.failureButton}><Text style={styles.failureText}>Échec / arrêter ici</Text></Pressable>
    </>;
  }

  if (mechanic === 'CIRCUIT') {
    const rounds = Math.max(1, numberOr(params.rounds, 1));
    return <>
      <Metric value={`${Math.min(rounds, completedRounds + 1)} / ${rounds}`} label="Tour en cours" styles={styles} large />
      {restRemaining > 0 ? <ProtocolRing value={restRemaining} total={Math.max(1, numberOr(params.rest_between_rounds_seconds, restRemaining))} label="Récupération" phaseColor={colors.accent} {...ringProps} /> : work()}
      {restRemaining > 0 && exercises[0] ? <ExerciseName exercise={exercises[0]} prefix="À suivre · " style={styles.nextText} /> : null}
      <Action label="Tour terminé" icon="checkmark" onPress={onRound} disabled={restRemaining > 0} styles={styles} colors={colors} />
    </>;
  }

  if (mechanic === 'LADDER' || mechanic === 'COUPLET') {
    const rungs = Math.max(1, numberOr(params.rungs, 1));
    const descending = variant === 'DESCENDING_COUPLET' || params.sequence_direction === 'descending';
    return <>
      <Metric value={`${manualStep} / ${rungs}`} label="Étape" styles={styles} large />
      {stages(manualStep, descending ? 'descending' : 'ascending', rungs)}
      <Action label={manualStep >= rungs ? 'Terminer le protocole' : 'Étape terminée'} icon="arrow-forward" onPress={() => onStep(rungs)} styles={styles} colors={colors} />
    </>;
  }

  if (mechanic === 'PYRAMID') {
    const multipliers = Array.isArray(params.multipliers) && params.multipliers.length ? params.multipliers.map((v) => numberOr(v, 1)) : [1, 2, 3, 2, 1];
    const cycles = Math.max(1, numberOr(params.cycles, 1));
    const totalSteps = multipliers.length * cycles;
    const index = (manualStep - 1) % multipliers.length;
    const multiplier = multipliers[index];
    return <>
      <Metric value={`×${multiplier}`} label={`Étape ${manualStep} / ${totalSteps}`} styles={styles} large />
      <View style={styles.sequenceStrip}>{multipliers.map((value, idx) => <View key={`${idx}-${value}`} style={[styles.sequenceItem, idx === index && styles.sequenceItemActive]}><Text style={[styles.sequenceText, idx === index && styles.sequenceTextActive]}>×{value}</Text></View>)}</View>
      <WodExerciseView key={itemKey} {...displayProps}
        dose={(exercise) => `${pyramidReps(exercise, multiplier)} reps${repsSemanticsSuffix(exercise)}`}
        renderControls={sideControls} />
      <Action label={manualStep >= totalSteps ? 'Terminer le protocole' : 'Étape terminée'} icon="arrow-forward" onPress={() => onStep(totalSteps)} styles={styles} colors={colors} />
    </>;
  }

  if (mechanic === 'CHIPPER' || mechanic === 'REP_TARGET') {
    const current = exercises[currentItemIndex] ?? exercises[0] ?? null;
    return <>
      <Metric value={`${Math.min(currentItemIndex + 1, exercises.length)} / ${exercises.length}`} label={mechanic === 'REP_TARGET' && Number(params.total_rep_target) > 0 ? `Objectif ${params.total_rep_target} reps` : 'Progression'} styles={styles} large />
      <WodExerciseView {...displayProps} current={current} nextExercise={exercises[currentItemIndex + 1]}
        renderControls={(exercise) => exercise === current && holdControls(exercise)} />
      <Action label={currentItemIndex >= exercises.length - 1 ? 'Terminer le WOD' : 'Exercice terminé'} icon="checkmark" onPress={onItem} styles={styles} colors={colors} />
    </>;
  }

  if (mechanic === 'DECK') {
    const deck = Array.isArray(params.deck_order) ? params.deck_order : [];
    const card = deck[currentItemIndex] ?? null;
    if (!card) return <View style={styles.warningBox}><Text style={styles.warningTitle}>Deck non matérialisé</Text><Text style={styles.muted}>Le backend doit fournir l’ordre des cartes avant le démarrage.</Text></View>;
    const suitIndex = Math.max(1, numberOr(card.suit_index, 1));
    const exercise = exercises[suitIndex - 1] ?? exercises[0] ?? null;
    const symbols = ['♠', '♥', '♦', '♣'];
    return <>
      <Text style={styles.phaseMeta}>Carte {currentItemIndex + 1} / {deck.length}</Text>
      <Text style={styles.deckRank}>{symbols[suitIndex - 1] ?? '•'} {card.rank}</Text>
      <WodExerciseView {...displayProps} current={exercise}
        dose={(item) => item === exercise ? `${numberOr(card.reps, 1)} reps` : previewPrescriptionForMechanic(mechanic, params, item)} />
      <Action label={currentItemIndex >= deck.length - 1 ? 'Terminer le deck' : 'Carte suivante'} icon="layers-outline" onPress={onDeckNext} styles={styles} colors={colors} />
    </>;
  }

  if (mechanic === 'SETS_REPS' || mechanic === 'STRENGTH') {
    const sets = Math.max(1, numberOr(params.sets, 1));
    const exerciseCount = Math.max(1, exercises.length);
    const totalStations = sets * exerciseCount;
    const exerciseIndex = (manualStep - 1) % exerciseCount;
    const setNumber = Math.floor((manualStep - 1) / exerciseCount) + 1;
    const current = exercises[exerciseIndex] ?? exercises[0] ?? null;
    const lastStation = manualStep >= totalStations;
    const lastExerciseOfSet = exerciseIndex >= exerciseCount - 1;
    const nextExercise = lastStation
      ? null
      : exercises[(exerciseIndex + 1) % exerciseCount] ?? null;
    const actionLabel = lastStation
      ? 'Terminer le WOD'
      : lastExerciseOfSet
        ? 'Série terminée'
        : 'Exercice terminé';

    return <>
      <PlayerCounters exercise={`${exerciseIndex + 1}/${exerciseCount}`} series={`${Math.min(setNumber, sets)}/${sets}`} />
      {restRemaining > 0 ? <>
        <ProtocolRing value={restRemaining} total={Math.max(1, numberOr(params.rest_between_exercises_seconds, restRemaining))} label="Récupération" phaseColor={colors.accent} {...ringProps} />
        {current ? <ExerciseName exercise={current} prefix="À suivre · " style={styles.nextText} /> : null}
      </> : <WodExerciseView {...displayProps} current={current} nextExercise={nextExercise}
        dose={singleDosePrescription} renderControls={(exercise) => exercise === current && holdControls(exercise)} />}
      <Action label={actionLabel} icon="checkmark" onPress={onSet} disabled={restRemaining > 0} styles={styles} colors={colors} />
    </>;
  }

  return work();
}

function ProtocolRing({ value, total, label, countUp = false, phaseColor = null, paused = false, styles, colors }) {
  const safeTotal = Math.max(1, numberOr(total, 1));
  const resolvedPhaseColor = paused ? colors.accent : phaseColor ?? colors.secondaryAccent;
  const safeValue = Math.max(0, numberOr(value, 0));
  const ratio = Math.max(0, Math.min(1, safeValue / safeTotal));
  const activeCount = Math.ceil(ratio * RING_SEGMENTS);
  const radius = 88;
  return (
    <View style={styles.ringWrap}>
      <View style={styles.ring}>
        {Array.from({ length: RING_SEGMENTS }).map((_, index) => {
          const angle = (index / RING_SEGMENTS) * Math.PI * 2 - Math.PI / 2;
          const active = index < activeCount;
          return <View key={index} style={[styles.ringTick, {
            left: 100 + Math.cos(angle) * radius - 2.5,
            top: 100 + Math.sin(angle) * radius - 6,
            backgroundColor: active ? resolvedPhaseColor : colors.border,
            transform: [{ rotate: `${(index / RING_SEGMENTS) * 360}deg` }],
          }]} />;
        })}
        <View style={styles.ringCenter}>
          <Text style={styles.ringLabel}>{label}</Text>
          <Text accessibilityRole="timer" accessibilityLabel={`${label} · ${formatClock(safeValue)}`} style={styles.ringValue}>{formatClock(safeValue)}</Text>
          {countUp ? <Text style={styles.ringUnit}>écoulé</Text> : null}
        </View>
      </View>
    </View>
  );
}

function Metric({ value, label, styles, large = false }) {
  return <View style={[styles.metricCard, large && styles.metricCardLarge]}><Text style={styles.metricLabel}>{label}</Text><Text style={[styles.metricValue, large && styles.metricValueLarge]}>{value}</Text></View>;
}

function WodExerciseView({
  exercises,
  current,
  nextExercise,
  recovering = false,
  dose = exercisePrescription,
  viewMode,
  renderControls,
  styles,
  colors,
}) {
  const [selected, setSelected] = useState(0);
  const selectedIndex = Math.min(selected, Math.max(0, exercises.length - 1));
  const selectedExercise = current ?? exercises[selectedIndex];
  const list = viewMode === 'list';
  const browsing = !current && exercises.length > 1;
  const upcoming = nextExercise ?? (browsing ? exercises[selectedIndex + 1] : null);

  return <View style={styles.workList}>
    {!list && browsing ? (
      <View style={styles.stationNav}>
        <Pressable accessibilityRole="button" accessibilityLabel="Mouvement précédent"
          disabled={selectedIndex <= 0} onPress={() => setSelected(selectedIndex - 1)} style={styles.stationArrow}>
          <Ionicons name="chevron-back" size={20} color={selectedIndex <= 0 ? colors.textMuted : colors.text} />
        </Pressable>
        <Text style={styles.currentLabel}>Exercice {selectedIndex + 1}/{exercises.length}</Text>
        <Pressable accessibilityRole="button" accessibilityLabel="Mouvement suivant"
          disabled={selectedIndex >= exercises.length - 1} onPress={() => setSelected(selectedIndex + 1)} style={styles.stationArrow}>
          <Ionicons name="chevron-forward" size={20} color={selectedIndex >= exercises.length - 1 ? colors.textMuted : colors.text} />
        </Pressable>
      </View>
    ) : null}
    {exercises.map((exercise, index) => {
      const active = exercise === current;
      const visible = list || (exercise === selectedExercise && !recovering);
      const id = exercise._uiKey ?? exercise.sessionExerciseId ?? exercise.id ?? index;
      return <View key={id} style={[list ? styles.workRow : styles.currentCard, list && active && styles.workRowActive, !visible && styles.hiddenRow]}>
        {visible ? (
          <View style={list ? styles.workSummary : styles.movementSummary}>
            {list ? <PlayerExerciseArtwork exercise={exercise} compact /> : null}
            <View style={list ? styles.workCopy : styles.movementSummary}>
              {active ? <Text style={styles.currentLabel}>{recovering ? 'Récupération' : 'À faire maintenant'}</Text> : null}
              {list && recovering && exercise === upcoming ? <Text style={styles.currentLabel}>À suivre</Text> : null}
              <ExerciseName style={list ? styles.workName : styles.currentName} exercise={exercise} />
              {!list ? <PlayerExerciseArtwork exercise={exercise} /> : null}
              {!(active && recovering) ? <Text style={list ? styles.workPrescription : styles.currentPrescription}>{wodDoseWithMode(exercise, dose(exercise))}</Text> : null}
            </View>
          </View>
        ) : null}
        {renderControls?.(exercise)}
        {visible ? <PlayerExerciseDescription exercise={exercise} /> : null}
      </View>;
    })}
    {!list && upcoming ? <ExerciseName exercise={upcoming} prefix="À suivre · " style={styles.nextText} /> : null}
  </View>;
}

export function timedExerciseSeconds(exercise) {
  const p = prescriptionObject(exercise);
  if (p.execution_target_reps != null || p.reps_min != null || p.reps_max != null) return null;
  const value = Number(p.execution_target_duration_seconds ?? p.duration_seconds ?? p.duration_seconds_min ?? p.duration_seconds_max);
  return Number.isFinite(value) && value > 0 ? Math.ceil(value) : null;
}

// Timer state belongs to the current round/station, not a component mount.
// Only one countdown may run at a time; the global WOD clock is authoritative.
function holdTimerContext({mechanic,completedRounds=0,manualStep=1,currentItemIndex=0,phaseKey=null}){
  return [mechanic,completedRounds,manualStep,currentItemIndex,mechanic==='EVERY_X_MINUTES'?phaseKey:''].join(':');
}
function holdTimerReading(entry,seconds,elapsed){
  const offset=Math.min(seconds,Math.max(0,Number(entry?.offset)||0));
  const startAt=entry?.startAt==null?null:Number(entry.startAt);
  const used=Math.min(seconds,offset+(Number.isFinite(startAt)?Math.max(0,elapsed-startAt):0));
  const complete=used>=seconds;
  return {used,remaining:Math.max(0,seconds-used),running:startAt!=null&&!complete,
    completedAt:complete?(entry?.completedAt??(startAt!=null?startAt+Math.max(0,seconds-offset):elapsed)):null};
}
function updateHoldTimers(previous,{context,key,seconds,elapsed,action,clearKeys=[]}){
  const entries=previous?.context===context?{...previous.entries}:{};
  if(action==='reset'){
    for(const k of [key,...clearKeys])delete entries[k];
    return {context,entries};
  }
  const current=entries[key];
  const reading=holdTimerReading(current,seconds,elapsed);
  if(reading.remaining===0)return {context,entries};
  if(action==='toggle'&&reading.running){
    entries[key]={seconds,offset:reading.used,startAt:null,completedAt:null};
    return {context,entries};
  }
  for(const [k,e] of Object.entries(entries)){
    if(e.startAt==null||k===key)continue;
    const r=holdTimerReading(e,e.seconds,elapsed);
    entries[k]={...e,offset:r.used,startAt:null,completedAt:r.completedAt};
  }
  entries[key]={seconds,offset:reading.used,startAt:elapsed,completedAt:null};
  return {context,entries};
}
function holdTimerSides(exercise){
  const p=prescriptionObject(exercise);
  if(p.duration_semantics==='per_side'&&!['alternating','single_side','alternate_sets'].includes(p.execution_side_mode))return ['left','right'];
  if(p.execution_side_mode==='single_side'&&['left','right'].includes(p.execution_side))return [p.execution_side];
  return ['both'];
}
function HoldTimer({seconds,elapsed,paused,styles,entry,locked=false,label,waitSeconds=0,onToggle,onReset}){
  const {remaining,running}=holdTimerReading(entry,seconds,elapsed);
  const complete=remaining===0;
  const notified=useRef(complete);
  useEffect(()=>{
    if(complete&&!notified.current){notified.current=true;Vibration.vibrate(250);}
    if(!complete)notified.current=false;
  },[complete]);
  return <View style={{alignItems:'flex-end',gap:6}}>
    {label?<Text style={styles.muted}>{label}</Text>:null}
    <Pressable disabled={paused||complete||locked} accessibilityRole="button"
      accessibilityLabel={(label?label+' · ':'')+(complete?'Temps terminé':running?'Mettre le compte à rebours en pause':'Lancer le compte à rebours de '+remaining+' secondes')}
      onPress={onToggle} style={styles.changeFormatButton}>
      <Text style={styles.workPrescription}>{complete?'✓ Terminé':locked?(waitSeconds>0?'Repos '+formatClock(waitSeconds):'Après le côté gauche'):(running?'Ⅱ ':'▶ ')+formatClock(remaining)}</Text>
    </Pressable>
    <Pressable disabled={paused||locked} accessibilityRole="button" accessibilityLabel={(label?label+' · ':'')+'Réinitialiser le compte à rebours'} onPress={onReset}>
      <Text style={styles.muted}>Recommencer</Text>
    </Pressable>
  </View>;
}
function ExerciseHoldTimers({exercise,elapsed=0,paused=false,styles,holdTimers,setHoldTimers,holdContext}){
  const seconds=timedExerciseSeconds(exercise);
  if(!seconds||!setHoldTimers)return null;
  const sides=holdTimerSides(exercise);
  const id=exercise.sessionExerciseId??exercise._uiKey??exercise.id;
  if(!id)return null;
  const entries=holdTimers?.context===holdContext?holdTimers.entries??{}:{};
  const keyFor=side=>id+':'+side;
  const left=holdTimerReading(entries[keyFor('left')],seconds,elapsed);
  const between=Math.max(0,Number(prescriptionObject(exercise).rest_between_sides_seconds)||0);
  return <View style={{gap:8,alignItems:'flex-end'}}>
    {sides.map(side=>{
      const key=keyFor(side);
      const paired=sides.length===2;
      const waitSeconds=paired&&side==='right'&&left.completedAt!=null?Math.max(0,Math.ceil(left.completedAt+between-elapsed)):0;
      const locked=paired&&side==='right'&&(left.remaining>0||waitSeconds>0);
      const change=action=>setHoldTimers(previous=>updateHoldTimers(previous,{context:holdContext,key,seconds,elapsed,action,clearKeys:action==='reset'&&paired&&side==='left'?[keyFor('right')]:[]}));
      return <HoldTimer key={key} seconds={seconds} elapsed={elapsed} paused={paused} styles={styles} entry={entries[key]}
        label={side==='left'?'Côté gauche':side==='right'?'Côté droit':null} locked={locked} waitSeconds={waitSeconds}
        onToggle={()=>change('toggle')} onReset={()=>change('reset')}/>;
    })}
  </View>;
}
function WodSideConfirmations({exercise,sideRuntime,sideContext,sideConfirmations,setSideConfirmations,sideExercises,paused,styles}){
  const dose=sideRuntime&&wodPartialSideDose(exercise,sideRuntime,sideExercises??[]);
  if(!dose||!sideContext||!setSideConfirmations)return null;
  const sides=sideConfirmations?.context===sideContext?sideConfirmations.entries?.[exercise.sessionExerciseId]??{}:{};
  return <View style={{gap:4,alignItems:'flex-end'}}>{['left','right'].map(side=>{
    const confirmed=sides[side]===true;
    const label=side==='left'?'Gauche':'Droite';
    return <Pressable key={side} disabled={paused} accessibilityRole="button" accessibilityLabel={(confirmed?'Annuler ':'Confirmer ')+label.toLowerCase()} accessibilityState={{selected:confirmed,disabled:!!paused}} onPress={()=>setSideConfirmations(previous=>toggleWodSideConfirmation(previous,sideContext,exercise.sessionExerciseId,side))} style={styles.changeFormatButton}><Text style={styles.workPrescription}>{confirmed?'✓ '+label+' confirmé':'Confirmer '+label.toLowerCase()}</Text></Pressable>;
  })}</View>;
}

function Action({ label, icon, onPress, disabled = false, styles, colors }) {
  return <Pressable accessibilityRole="button" accessibilityLabel={label} onPress={onPress} disabled={disabled} style={[styles.primaryButton, disabled && styles.disabled]}><Ionicons name={icon} size={19} color={colors.textOnAccent} /><Text style={styles.primaryButtonText}>{label}</Text></Pressable>;
}

function createStyles(colors) {
  return StyleSheet.create({
    shell: {
      paddingVertical: 6,
    },
    mechanicHeading: { flexDirection: 'row', alignItems: 'center', gap: 8, flexShrink: 1 },
    startTopRow: { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', gap: 12 },
    startHeader: { flexDirection: 'row', alignItems: 'center', gap: 7 },
    changeFormatButton: { minHeight: 38, paddingHorizontal: 10, borderRadius: 11, flexDirection: 'row', alignItems: 'center', gap: 6, backgroundColor: colors.background, borderWidth: 1, borderColor: colors.border },
    changeFormatText: { fontFamily: 'Manrope_700Bold', fontSize: 11, color: colors.accent },
    readyDot: { width: 8, height: 8, borderRadius: 4, backgroundColor: colors.accent },
    readyLabel: { fontFamily: 'Manrope_700Bold', fontSize: 11, color: colors.textSecondary },
    startTitle: { marginTop: 8, flexShrink: 1, fontFamily: 'Manrope_800ExtraBold', fontSize: 27, lineHeight: 33, color: colors.text },
    startSummary: { marginTop: 4, fontFamily: 'Manrope_500Medium', fontSize: 13, lineHeight: 19, color: colors.textSecondary },
    previewList: { marginTop: 16, gap: 8 },
    previewRow: { minHeight: 58, padding: 12, borderRadius: 14, flexDirection: 'row', alignItems: 'center', gap: 11, backgroundColor: colors.background, borderWidth: 1, borderColor: colors.border },
    previewIndex: { width: 28, height: 28, borderRadius: 14, alignItems: 'center', justifyContent: 'center', backgroundColor: colors.accentSoft },
    previewIndexText: { fontFamily: 'Manrope_800ExtraBold', fontSize: 11, color: colors.accent },
    previewCopy: { flex: 1, minWidth: 0 },
    previewName: { fontFamily: 'Manrope_700Bold', fontSize: 14, color: colors.text },
    previewPrescription: { marginTop: 2, fontFamily: 'Manrope_700Bold', fontSize: 13, color: colors.accent },
    primaryButton: { minHeight: 52, marginTop: 15, paddingHorizontal: 16, borderRadius: 14, backgroundColor: colors.accent, flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 8 },
    primaryButtonText: { fontFamily: 'Manrope_800ExtraBold', fontSize: 13, color: colors.textOnAccent },
    disabled: { opacity: 0.38 },
    errorText: { marginTop: 12, fontFamily: 'Manrope_600SemiBold', fontSize: 12, color: colors.secondaryAccent },
    errorTitle: { fontFamily: 'Manrope_800ExtraBold', fontSize: 18, color: colors.text },
    muted: { marginTop: 5, fontFamily: 'Manrope_500Medium', fontSize: 12, lineHeight: 18, color: colors.textSecondary },
    runtimeHeader: { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', gap: 12 },
    runtimeTitle: { flexShrink: 1, fontFamily: 'BebasNeue_400Regular', fontSize: 29, lineHeight: 33, color: colors.text },
    pauseButton: { width: 44, height: 44, flexShrink: 0, borderRadius: 22, alignItems: 'center', justifyContent: 'center', backgroundColor: colors.background, borderWidth: 1, borderColor: colors.border },
    pauseNotice: { marginTop: 12, paddingVertical: 8, borderRadius: 999, alignItems: 'center', backgroundColor: colors.accentSoft },
    pauseNoticeText: { fontFamily: 'Manrope_700Bold', fontSize: 13, color: colors.text },
    viewPicker: { marginVertical: 8, flexDirection: 'row', borderBottomWidth: StyleSheet.hairlineWidth, borderColor: colors.border },
    viewButton: { minHeight: 44, flex: 1, alignItems: 'center', justifyContent: 'center', borderBottomWidth: 3, borderBottomColor: colors.background },
    viewButtonActive: { borderBottomColor: colors.secondaryAccent },
    viewButtonText: { textAlign: 'center', fontFamily: 'Manrope_700Bold', fontSize: 13, color: colors.text },
    ringWrap: { marginTop: 16, alignItems: 'center' },
    ring: { width: 200, height: 200, position: 'relative', alignItems: 'center', justifyContent: 'center' },
    ringTick: { position: 'absolute', width: 5, height: 12, borderRadius: 3 },
    ringCenter: { width: 152, height: 152, borderRadius: 76, alignItems: 'center', justifyContent: 'center', backgroundColor: colors.background, borderWidth: 1, borderColor: colors.border },
    ringLabel: { fontFamily: 'Manrope_700Bold', fontSize: 10, color: colors.textSecondary },
    ringValue: { marginTop: 2, fontFamily: 'BebasNeue_400Regular', fontSize: 48, lineHeight: 54, color: colors.text },
    ringUnit: { marginTop: -3, fontFamily: 'Manrope_600SemiBold', fontSize: 9, color: colors.textSecondary },
    metricPair: { flexDirection: 'row', gap: 8 },
    metricCard: { flex: 1, marginTop: 12, padding: 12, borderRadius: 14, backgroundColor: colors.background, borderWidth: 1, borderColor: colors.border },
    metricCardLarge: { alignItems: 'center', paddingVertical: 15 },
    metricLabel: { fontFamily: 'Manrope_700Bold', fontSize: 12, color: colors.textSecondary },
    metricValue: { marginTop: 2, fontFamily: 'BebasNeue_400Regular', fontSize: 28, color: colors.text },
    metricValueLarge: { fontSize: 43, lineHeight: 48 },
    phaseMeta: { marginTop: 11, textAlign: 'center', fontFamily: 'Manrope_700Bold', fontSize: 12, color: colors.textSecondary },
    currentCard: { gap: 8 },
    currentLabel: { fontFamily: 'Manrope_700Bold', fontSize: 12, color: colors.textSecondary },
    currentName: { marginTop: 4, fontFamily: 'Manrope_800ExtraBold', fontSize: 23, lineHeight: 29, color: colors.text },
    currentPrescription: { fontFamily: 'Manrope_800ExtraBold', fontSize: 20, color: colors.text },
    nextText: { marginTop: 9, fontFamily: 'Manrope_600SemiBold', fontSize: 11, color: colors.textSecondary },
    workList: { marginTop: 13, gap: 7 },
    workRow: { paddingVertical: 7, borderBottomWidth: StyleSheet.hairlineWidth, borderBottomColor: colors.border },
    workRowActive: { borderLeftWidth: 3, borderLeftColor: colors.secondaryAccent, paddingLeft: 9 },
    hiddenRow: { display: 'none' },
    workSummary: { flexDirection: 'row', alignItems: 'center', gap: 10 },
    workCopy: { flex: 1, minWidth: 0, gap: 3 },
    movementSummary: { gap: 6 },
    stationNav: { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between' },
    stationArrow: { width: 44, height: 44, alignItems: 'center', justifyContent: 'center' },
    workName: { fontFamily: 'Manrope_700Bold', fontSize: 15, color: colors.text },
    workPrescription: { fontFamily: 'Manrope_800ExtraBold', fontSize: 13, color: colors.text },
    hint: { marginTop: 12, fontFamily: 'Manrope_500Medium', fontSize: 12, lineHeight: 18, textAlign: 'center', color: colors.textSecondary },
    sequenceStrip: { marginTop: 12, flexDirection: 'row', justifyContent: 'center', gap: 6, flexWrap: 'wrap' },
    sequenceItem: { minWidth: 37, height: 34, paddingHorizontal: 8, borderRadius: 9, borderWidth: 1, borderColor: colors.border, backgroundColor: colors.background, alignItems: 'center', justifyContent: 'center' },
    sequenceItemActive: { borderColor: colors.accent, backgroundColor: colors.accentSoft },
    sequenceText: { fontFamily: 'Manrope_700Bold', fontSize: 10, color: colors.textMuted },
    sequenceTextActive: { color: colors.accent },
    stopButton: { marginTop: 14, minHeight: 42, alignItems: 'center', justifyContent: 'center' },
    stopText: { fontFamily: 'Manrope_700Bold', fontSize: 11, color: colors.text },
    failureButton: { minHeight: 46, marginTop: 14, borderRadius: 13, borderWidth: 1, borderColor: colors.secondaryAccent, backgroundColor: colors.secondaryAccentSoft, alignItems: 'center', justifyContent: 'center' },
    failureText: { fontFamily: 'Manrope_800ExtraBold', fontSize: 11, color: colors.text },
    deckRank: { fontFamily: 'BebasNeue_400Regular', fontSize: 42, color: colors.text, textAlign: 'center' },
    warningBox: { marginTop: 14, padding: 14, borderRadius: 14, backgroundColor: colors.background, borderWidth: 1, borderColor: colors.secondaryAccent },
    warningTitle: { fontFamily: 'Manrope_800ExtraBold', fontSize: 14, color: colors.secondaryAccent },
    finishedPanel: { alignItems: 'center', paddingVertical: 14 },
    finishedIcon: { width: 48, height: 48, borderRadius: 24, alignItems: 'center', justifyContent: 'center', backgroundColor: colors.accent },
    finishedTitle: { marginTop: 10, fontFamily: 'Manrope_800ExtraBold', fontSize: 24, color: colors.text },
    finishedMeta: { marginTop: 3, fontFamily: 'Manrope_600SemiBold', fontSize: 12, color: colors.textSecondary },
    finishedNote: { marginTop: 9, maxWidth: 330, fontFamily: 'Manrope_500Medium', fontSize: 12, lineHeight: 18, color: colors.textSecondary, textAlign: 'center' },
  });
}
