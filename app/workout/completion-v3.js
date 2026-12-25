import ExerciseName from '../../src/components/exercises/ExerciseName';
import { useEffect, useMemo, useRef, useState } from 'react';
import { router } from 'expo-router';
import { StatusBar } from 'expo-status-bar';
import {
  Animated,
  Image,
  KeyboardAvoidingView,
  Modal,
  Platform,
  Pressable,
  SafeAreaView,
  ScrollView,
  StyleSheet,
  Text,
  TextInput,
  View,
} from 'react-native';
import { Ionicons } from '@expo/vector-icons';

import { useUgerodTheme } from '../../src/contexts/UgerodThemeContext';
import { useWorkout } from '../../src/contexts/WorkoutContext';
import { completeWorkoutSession } from '../../src/services/workoutService';
import { buildWodProtocolCompletion, wodExerciseAtOccurrence } from '../../src/services/wodProtocolOutcome';
import { executionFeedbackKind } from '../../src/services/wodRuntimeStatus';
import useReducedMotion from '../../src/hooks/useReducedMotion';
import { fontFamilies } from '../../src/constants/typography';
import { PlayerAction } from '../../src/components/workout/PlayerControls';

const darkBrandIcon = require('../../assets/branding/ugerod-logo-white.png');
const lightBrandIcon = require('../../assets/branding/LOGO VERSION NOIR.png');

const MANROPE = {
  regular: 'Manrope_400Regular',
  medium: 'Manrope_500Medium',
  semiBold: 'Manrope_600SemiBold',
  bold: 'Manrope_700Bold',
  extraBold: 'Manrope_800ExtraBold',
};

const DIFFICULTY_OPTIONS = [
  { value: 2, label: 'Trop facile', icon: 'leaf-outline' },
  { value: 4, label: 'Facile', icon: 'happy-outline' },
  { value: 6, label: 'Bien dosée', icon: 'locate-outline' },
  { value: 8, label: 'Difficile', icon: 'flame-outline' },
  { value: 10, label: 'Trop difficile', icon: 'pulse-outline' },
];

const FEELING_OPTIONS = [
  { value: 2, label: 'Épuisé', icon: 'battery-dead-outline' },
  { value: 4, label: 'Fatigué', icon: 'battery-half-outline' },
  { value: 6, label: 'Bien', icon: 'happy-outline' },
  { value: 8, label: 'En forme', icon: 'battery-full-outline' },
  { value: 10, label: 'Plein d’énergie', icon: 'flash-outline' },
];

const ADAPTED_REASONS = [
  { code: 'TECHNIQUE_DIFFICULTY', label: 'Mouvement trop technique' },
  { code: 'LOAD_TOO_HEAVY', label: 'Trop difficile' },
  { code: 'FATIGUE', label: 'Fatigue' },
  { code: 'PAIN_DISCOMFORT', label: 'Gêne ou douleur' },
  { code: 'EQUIPMENT', label: 'Matériel indisponible' },
  { code: 'TIME', label: 'Manque de temps' },
  { code: 'ENVIRONMENT_MISMATCH', label: 'Environnement inadapté' },
  { code: 'OTHER', label: 'Autre raison' },
];

const NOT_COMPLETED_REASONS = [
  { code: 'MOVEMENT_FAILURE', label: 'Trop difficile' },
  { code: 'FATIGUE', label: 'Fatigue' },
  { code: 'PAIN_DISCOMFORT', label: 'Gêne ou douleur' },
  { code: 'TIME', label: 'Manque de temps' },
  { code: 'MOTIVATION', label: 'Pas envie aujourd’hui' },
  { code: 'EQUIPMENT', label: 'Matériel indisponible' },
  { code: 'ENVIRONMENT_MISMATCH', label: 'Environnement inadapté' },
  { code: 'OTHER', label: 'Autre raison' },
];

const ENVIRONMENT_LABELS = {
  HOME: 'Maison',
  BOX: 'Box',
  GYM: 'Salle',
  OUTDOOR: 'Extérieur',
};

const NOR004_FIELDS = {
  EX152: ['reps', 'time', 'box_height'],
  EX155: ['distance'],
  EX507: ['distance', 'time', 'load'],
  EX508: ['distance', 'time', 'load'],
  EX509: ['distance', 'time', 'load'],
  EX510: ['reps', 'load'],
  EX513: ['reps', 'load'],
  EX514: ['reps', 'load'],
  EX515: ['reps', 'load'],
  EX516: ['distance', 'time', 'load'],
};

const FIELD_META = {
  reps: { label: 'Répétitions', placeholder: '12', unit: 'reps', integer: true },
  time: { label: 'Temps', placeholder: '31', unit: 'sec', integer: true },
  distance: { label: 'Distance', placeholder: '400', unit: 'm', integer: false },
  load: { label: 'Charge', placeholder: '45', unit: 'kg', integer: false },
  box_height: { label: 'Hauteur', placeholder: '60', unit: 'cm', integer: false },
};

function exerciseKey(exercise) {
  return exercise?.sessionExerciseId ?? exercise?.session_exercise_id ?? exercise?.id;
}

function executionStatus(exercise) {
  const raw = String(
    exercise?.userExecutionStatus ??
      exercise?.user_execution_status ??
      exercise?.status ??
      ''
  ).toLowerCase();

  if (raw === 'completed') return 'completed';
  if (raw === 'adapted') return 'adapted';
  if (raw === 'skipped' || raw === 'not_completed') return 'not_completed';
  return raw || 'not_completed';
}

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

function normalizeDecimal(value) {
  const normalized = String(value ?? '').trim().replace(',', '.');
  if (!normalized) return null;
  const numeric = Number(normalized);
  return Number.isFinite(numeric) && numeric >= 0 ? numeric : null;
}

function formatInputValue(value) {
  if (value == null || value === '') return '';
  return String(value);
}

function sessionElapsedLabel(startedAt) {
  const started = Date.parse(startedAt);
  const elapsed = Math.floor((Date.now() - started) / 1000);
  if (!Number.isFinite(elapsed) || elapsed <= 0 || elapsed >= 21600) return null;
  if (elapsed < 60) return `${elapsed} s`;
  return `${Math.floor(elapsed / 60)} min`;
}

function wodResultLine(runtime) {
  if (!runtime?.started) return null;

  const elapsed = Number(runtime.elapsedSeconds ?? NaN);
  const rounds = Number(runtime.completedRounds ?? NaN);
  const reps = Number(runtime.reps ?? runtime.repsCompleted ?? runtime.totalReps ?? NaN);

  const targetRounds = Number(runtime.parameters?.rounds ?? NaN);
  const mechanic=normalizeMechanic(runtime?.mechanic);
  if(['CIRCUIT','FOR_TIME'].includes(mechanic)&&targetRounds>0&&Number.isFinite(rounds)&&runtime.finished){
    const reason=runtime.finishReason==='time_cap'?' · Temps limite atteint':runtime.finishReason==='manual_stop'?' · Arrêt avant la fin':'';
    return `${rounds} / ${targetRounds} tours${reason}`;
  }
  if(runtime.finishReason==='manual_stop'&&elapsed>=0){
    const progress=rounds>0?`${rounds} tour${rounds>1?'s':''}`:`${Math.floor(elapsed/60)}:${String(Math.floor(elapsed%60)).padStart(2,'0')}`;
    return progress+' · Arrêt avant la fin';
  }
  if (rounds > 0 && reps > 0) return `${rounds} tours + ${reps} reps`;
  if (rounds > 0) return `${rounds} tour${rounds > 1 ? 's' : ''}`;
  if (elapsed > 0) {
    return `${Math.floor(elapsed / 60)}:${String(Math.floor(elapsed % 60)).padStart(2, '0')}`;
  }
  return null;
}

function failedStageTargetReps(exercise, failedStage) {
  const prescription = exercise?.prescriptionJson ?? exercise?.prescription_json ?? {};
  const overlay = prescription.mechanic_overlay ?? {};
  const start = numberOr(
    overlay.start_reps ??
      overlay.base_reps ??
      prescription.execution_target_reps ??
      prescription.reps_min,
    0
  );
  if (start <= 0) return null;
  const increment = numberOr(overlay.increment_reps, 0);
  const target = Math.round(start + Math.max(0, failedStage - 1) * increment);
  return target > 0 ? target : null;
}

function knownMetric(exercise, field, loads) {
  const actual = exercise.performanceActualJson ?? exercise.performance_actual_json ?? {};
  if (field === 'load') return loads[exerciseKey(exercise)] ?? loads[exercise.id] ??
    exercise.loadKg ?? exercise.load_kg ?? actual.load_kg;
  if (field === 'reps') return exercise.repsCompleted ?? exercise.reps_completed ?? actual.reps;
  if (field === 'time') return exercise.durationSeconds ?? exercise.duration_seconds ?? actual.duration_seconds;
  if (field === 'distance') return exercise.distanceMeters ?? exercise.distance_meters ?? actual.distance_meters;
  if (field === 'box_height') return actual.box_height_cm;
  return undefined;
}

function missingMetricFields(exercise, loads) {
  if (!['completed', 'adapted', 'partial'].includes(executionFeedbackKind(exercise))) return [];
  return (NOR004_FIELDS[exercise.id] ?? []).filter((field) => {
    const value = knownMetric(exercise, field, loads);
    return value == null || String(value).trim() === '';
  });
}

function VictoryMark({ styles }) {
  const reducedMotion = useReducedMotion();
  const scale = useRef(new Animated.Value(1)).current;

  useEffect(() => {
    if (reducedMotion) {
      scale.setValue(1);
      return;
    }
    const victory = Animated.sequence([
      Animated.timing(scale, { toValue: 1.12, duration: 180, useNativeDriver: true }),
      Animated.spring(scale, { toValue: 1, speed: 20, bounciness: 4, useNativeDriver: true }),
    ]);
    victory.start();
    return () => victory.stop();
  }, [reducedMotion, scale]);

  return <Animated.View
    aria-hidden
    importantForAccessibility="no-hide-descendants"
    style={[styles.victoryMark, { transform: [{ scale }] }]}
  >
    <Text style={styles.victorySymbol}>💪</Text>
  </Animated.View>;
}

function FeedbackScale({ title, options, value, onChange, questionNumber, styles, colors }) {
  return (
    <View style={styles.questionBlock}>
      <View style={styles.questionProgress}>
        <View style={styles.questionSegments} aria-hidden>
          <View style={[styles.questionSegment, questionNumber === 2 ? styles.questionDone : styles.questionCurrent]} />
          <View style={[styles.questionSegment, questionNumber === 2 && styles.questionCurrent]} />
        </View>
        <Text style={styles.questionNumber}>{questionNumber}/2</Text>
      </View>
      <Text accessibilityRole="header" accessibilityLiveRegion="polite" style={styles.questionTitle}>{title}</Text>
      <View style={styles.scaleRow}>
        {options.map((option) => {
          const active = value === option.value;
          return (
            <Pressable
              key={option.value}
              accessibilityRole="button"
              accessibilityLabel={option.label}
              aria-pressed={active}
              onPress={() => onChange(option.value)}
              style={({ pressed }) => [styles.scaleChoice, active && styles.scaleChoiceSelected, pressed && styles.pressed]}
            >
              <Ionicons name={option.icon} size={24} color={colors.text} />
              <Text style={styles.scaleChoiceText}>{option.label}</Text>
              {active ? <Ionicons name="checkmark" size={18} color={colors.text} /> : null}
            </Pressable>
          );
        })}
      </View>
    </View>
  );
}

function AdjustmentRow({ exercise, selectedReason, onPress, styles, disabled }) {
  const adapted = executionStatus(exercise) === 'adapted';
  const reasons = adapted ? ADAPTED_REASONS : NOT_COMPLETED_REASONS;
  const selectedLabel = reasons.find((reason) => reason.code === selectedReason)?.label ?? null;

  return (
    <Pressable
      accessibilityRole="button"
      onPress={onPress}
      disabled={disabled}
      style={({ pressed }) => [styles.adjustmentRow, pressed && styles.adjustmentRowPressed]}
    >
      <View
        style={[
          styles.adjustmentStatus,
          adapted ? styles.adjustmentStatusAdapted : styles.adjustmentStatusSkipped,
        ]}
      >
        <Ionicons
          name={adapted ? 'options-outline' : 'close-outline'}
          size={18}
          style={adapted ? styles.adjustmentIconAdapted : styles.adjustmentIconSkipped}
        />
      </View>

      <View style={styles.adjustmentMain}>
        <ExerciseName exercise={exercise} fallback={exercise?.name ?? exercise?.id} style={styles.adjustmentName}/>
        <Text style={styles.adjustmentMeta}>
          {selectedLabel ?? (adapted ? 'Adapté' : 'Non réalisé')}
        </Text>
      </View>

      <View style={styles.adjustmentAction}>
        <Text style={styles.adjustmentActionText}>{selectedLabel ? 'Modifier' : 'Préciser'}</Text>
        <Ionicons name="chevron-forward" size={18} style={styles.adjustmentChevron} />
      </View>
    </Pressable>
  );
}

function ReasonPicker({ exercise, selectedReason, onSelect, onClose, visible, styles, colors }) {
  const reducedMotion = useReducedMotion(visible);
  if (!exercise) return null;

  const adapted = executionStatus(exercise) === 'adapted';
  const reasons = adapted ? ADAPTED_REASONS : NOT_COMPLETED_REASONS;

  return (
    <Modal
      visible={visible}
      transparent
      animationType={reducedMotion ? 'none' : 'slide'}
      onRequestClose={onClose}
    >
      <View style={styles.modalRoot}>
        <Pressable style={styles.modalBackdrop} onPress={onClose} />
        <View style={styles.reasonSheet}>
          <View style={styles.sheetHandle} />

          <View style={styles.reasonSheetHeader}>
            <View style={styles.reasonSheetHeaderMain}>
              <Text style={styles.reasonSheetEyebrow}>
                {adapted ? 'EXERCICE ADAPTÉ' : 'EXERCICE NON RÉALISÉ'}
              </Text>
              <ExerciseName exercise={exercise} fallback={exercise?.name ?? exercise?.id} style={styles.reasonSheetTitle}/>
              <Text style={styles.reasonSheetSubtitle}>Qu’est-ce qui l’explique le mieux ?</Text>
            </View>
            <Pressable onPress={onClose} style={styles.closeButton} hitSlop={10}>
              <Ionicons name="close" size={20} color={colors.text} />
            </Pressable>
          </View>

          <View style={styles.reasonList}>
            {reasons.map((reason) => {
              const active = selectedReason === reason.code;
              return (
                <Pressable
                  key={reason.code}
                  onPress={() => onSelect(reason.code)}
                  style={({ pressed }) => [
                    styles.reasonOption,
                    active && styles.reasonOptionSelected,
                    pressed && styles.pressed,
                  ]}
                >
                  <Text style={[styles.reasonOptionText, active && styles.reasonOptionTextSelected]}>
                    {reason.label}
                  </Text>
                  <View style={[styles.reasonRadio, active && styles.reasonRadioSelected]}>
                    {active ? (
                      <Ionicons name="checkmark" size={14} color={colors.textOnAccent} />
                    ) : null}
                  </View>
                </Pressable>
              );
            })}
          </View>

          {selectedReason ? (
            <Pressable onPress={() => onSelect(null)} style={styles.clearReasonButton}>
              <Text style={styles.clearReasonText}>Ne pas préciser de motif</Text>
            </Pressable>
          ) : null}
        </View>
      </View>
    </Modal>
  );
}

export default function CompletionV3Screen() {
  const { colors, isDark } = useUgerodTheme();
  const styles = useMemo(() => createStyles(colors), [colors]);
  const brandIcon = isDark ? darkBrandIcon : lightBrandIcon;

  const {
    workout,
    completion,
    updateWorkout,
    updateCompletion,
    setExerciseLoad,
  } = useWorkout();

  const [isSaving, setIsSaving] = useState(false);
  const saving = useRef(false);
  const [recorded, setRecorded] = useState(false);
  const [saveError, setSaveError] = useState('');
  const [reasonPickerExercise, setReasonPickerExercise] = useState(null);
  const [metricEditor, setMetricEditor] = useState(null);
  const [notesOpen, setNotesOpen] = useState(false);
  const [question, setQuestion] = useState(null);
  const [duration] = useState(() => sessionElapsedLabel(workout.startedAt));
  const existingPartials = useRef(completion.protocolFeedback?.partialRepsByExercise ?? {});

  const sourceExercises = workout.exercises ?? [];
  const exceptionExercises = sourceExercises.filter(
    (exercise) => ['adapted','not_completed','pending'].includes(executionFeedbackKind(exercise))
  );

  const difficulty = completion.rpe ?? null;
  const formAfterWorkout = completion.formAfter ?? null;
  const activeQuestion = question ?? (difficulty == null ? 'difficulty' : formAfterWorkout == null ? 'feeling' : null);
  const notes = completion.notes ?? '';
  const loads = completion.loads ?? {};
  const exerciseFeedback = completion.exerciseFeedback ?? {};
  const protocolFeedback = completion.protocolFeedback ?? {};
  const wodRuntime = workout.wodRuntime ?? null;

  const environmentCode =
    workout?.preparationSnapshot?.environmentCode ??
    workout?.meta?.environment_code ??
    workout?.meta?.planned_environment_code ??
    'HOME';

  const wodResult = wodResultLine(wodRuntime);
  const completedCount = sourceExercises.filter(
    (exercise) => executionStatus(exercise) === 'completed'
  ).length;
  const adaptedCount = sourceExercises.filter(
    (exercise) => executionFeedbackKind(exercise) === 'adapted'
  ).length;
  const skippedCount = sourceExercises.filter((exercise) =>
    ['not_completed', 'not_reached', 'pending'].includes(executionFeedbackKind(exercise))
  ).length;
  const partialCount=sourceExercises.filter(exercise=>executionFeedbackKind(exercise)==='partial').length;
  const missingMetrics = sourceExercises.flatMap((exercise) => {
    const fields = missingMetricFields(exercise, loads);
    return fields.length ? [{ key: exerciseKey(exercise), fields }] : [];
  });
  const missingMetricCount = missingMetrics.reduce((count, item) => count + item.fields.length, 0);

  const wodExercises = sourceExercises.filter(
    (exercise) => String(exercise?.blockKey ?? exercise?.block ?? '').toLowerCase() === 'wod'
  );
  const progressiveFailure =
    normalizeMechanic(wodRuntime?.mechanic) === 'PROGRESSIVE_INTERVAL' &&
    wodRuntime?.finishReason === 'observed_failure';
  const failedStage = progressiveFailure ? Number(wodRuntime.currentStage) : null;
  const partialQuestions = Number.isInteger(failedStage) && failedStage > 0 ? wodExercises.flatMap((station) => {
    const exercise = wodExerciseAtOccurrence(station, failedStage - 1, true);
    const existing = existingPartials.current[exercise.id];
    const target = failedStageTargetReps(exercise, failedStage);
    return target && (existing == null || String(existing).trim() === '') ? [{ exercise, target }] : [];
  }) : [];

  function setReason(exercise, reasonCode) {
    const key = exerciseKey(exercise);
    const current = exerciseFeedback[key] ?? {};
    updateCompletion({
      exerciseFeedback: {
        ...exerciseFeedback,
        [key]: { ...current, reasonCode },
      },
    });
  }

  function recordedReason(exercise) {
    const feedback = exerciseFeedback[exerciseKey(exercise)];
    if (feedback && Object.hasOwn(feedback, 'reasonCode')) return feedback.reasonCode;
    return exercise.executionReasonCode ?? null;
  }

  function handleReasonSelect(reasonCode) {
    if (!reasonPickerExercise) return;
    setReason(reasonPickerExercise, reasonCode);
    setReasonPickerExercise(null);
  }

  function updatePartialReps(exercise, value) {
    updateCompletion({
      protocolFeedback: {
        ...protocolFeedback,
        partialRepsByExercise: {
          ...(protocolFeedback.partialRepsByExercise ?? {}),
          [exercise.id]: value,
        },
      },
    });
  }

  function replaceExercise(target, patch) {
    const key = exerciseKey(target);
    updateWorkout({
      exercises: (workout.exercises ?? []).map((exercise) =>
        exerciseKey(exercise) === key ? { ...exercise, ...patch } : exercise
      ),
    });
  }

  function withActual(exercise, extra = {}) {
    return {
      ...(exercise.performanceActualJson ?? exercise.performance_actual_json ?? {}),
      provenance_class: 'USER_EXPLICIT',
      completion_capture_contract: 'completion-v3',
      ...extra,
    };
  }

  function updateMetric(exercise, field, rawValue) {
    if (field === 'load') {
      setExerciseLoad(exerciseKey(exercise), rawValue);
      replaceExercise(exercise, { performanceActualJson: withActual(exercise) });
      return;
    }

    if (field === 'reps' || field === 'time') {
      const digits = String(rawValue ?? '').replace(/[^0-9]/g, '');
      const numeric = digits ? Number(digits) : null;
      replaceExercise(exercise, {
        ...(field === 'reps'
          ? { repsCompleted: numeric }
          : { durationSeconds: numeric }),
        performanceActualJson: withActual(exercise),
      });
      return;
    }

    const numeric = normalizeDecimal(rawValue);
    if (field === 'distance') {
      replaceExercise(exercise, {
        distanceMeters: numeric,
        performanceActualJson: withActual(exercise),
      });
      return;
    }

    if (field === 'box_height') {
      replaceExercise(exercise, {
        performanceActualJson: withActual(exercise, { box_height_cm: numeric }),
      });
    }
  }

  async function handleFinish() {
    if (saving.current || recorded) return;

    saving.current = true;
    setSaveError('');
    setIsSaving(true);

    try {
      if (!workout.sessionId) throw new Error('Aucune session backend active.');
      if (difficulty == null) throw new Error('Indique comment tu as trouvé la séance.');
      if (formAfterWorkout == null) throw new Error('Indique comment tu te sens maintenant.');

      const { exercises: completionExercises, outcome: protocolOutcome } =
        buildWodProtocolCompletion({
          workout,
          exercises: sourceExercises,
          protocolFeedback,
        });

      const saved = await completeWorkoutSession({
        sessionId: workout.sessionId,
        exercises: completionExercises,
        formAfter: formAfterWorkout,
        rpe: difficulty,
        notes,
        loads,
        exerciseFeedback,
        protocolOutcome,
        onRecorded: () => setRecorded(true),
      });

      updateWorkout({
        exercises: completionExercises,
        status: 'completed',
        completedAt: saved.completed_at ?? new Date().toISOString(),
      });

      openDebrief();
    } catch (error) {
      setSaveError(error?.message ?? "Impossible d'enregistrer la séance.");
    } finally {
      saving.current = false;
      setIsSaving(false);
    }
  }

  function openDebrief() {
    router.replace({ pathname: '/workout/debrief', params: { sessionId: workout.sessionId } });
  }

  const recapItems = [
    completedCount ? `${completedCount} terminé${completedCount === 1 ? '' : 's'}` : null,
    adaptedCount ? `${adaptedCount} adapté${adaptedCount === 1 ? '' : 's'}` : null,
    partialCount ? `${partialCount} partiellement réalisé${partialCount === 1 ? '' : 's'}` : null,
    skippedCount ? `${skippedCount} non réalisé${skippedCount === 1 ? '' : 's'}` : null,
  ].filter(Boolean);

  if (!workout.sessionId || !sourceExercises.length) {
    return <SafeAreaView style={styles.screen}>
      <View style={styles.content}>
        <Text accessibilityRole="header" style={styles.questionTitle}>Aucune séance à enregistrer</Text>
        <PlayerAction label="Revenir à Aujourd’hui" onPress={() => router.replace('/(tabs)')} />
      </View>
    </SafeAreaView>;
  }

  return (
    <SafeAreaView style={styles.screen}>
      <StatusBar style={isDark ? 'light' : 'dark'} />
      <KeyboardAvoidingView style={styles.keyboardView} behavior={Platform.OS === 'ios' ? 'padding' : undefined}>
        <ScrollView contentContainerStyle={styles.content} showsVerticalScrollIndicator={false} keyboardShouldPersistTaps="handled">
          <View style={styles.header}>
            <Pressable onPress={() => router.back()} disabled={isSaving}
              accessibilityRole="button" accessibilityLabel="Retour" style={styles.headerButton}>
              <Ionicons name="arrow-back" size={21} color={colors.text} />
            </Pressable>
            <Image source={brandIcon} style={isDark ? styles.brandWordmark : styles.brandIcon}
              resizeMode="contain" accessible accessibilityLabel="UGEROD" />
          </View>

          <View style={styles.recap}>
            <VictoryMark styles={styles} />
            <Text accessibilityRole="header" accessibilityLiveRegion="polite" style={styles.title}>
              {recorded ? 'Séance enregistrée' : 'Fin de séance'}
            </Text>
            <Text style={styles.recapEnvironment}>
              {[ENVIRONMENT_LABELS[environmentCode] ?? environmentCode, duration ? `${duration} depuis le démarrage` : null].filter(Boolean).join(' · ')}
            </Text>
            {recapItems.length ? <Text style={styles.recapDetail}>{recapItems.join(' · ')}</Text> : null}
            {wodResult ? <Text style={styles.recapDetail}>WOD · {wodResult}</Text> : null}
          </View>

          {!recorded ? <Text style={styles.feedbackPurpose}>
            Tes réponses m’aident à adapter tes prochaines séances à ton niveau et à ta récupération.
          </Text> : null}

          {!recorded && activeQuestion === 'difficulty' ? (
            <FeedbackScale title="Comment as-tu trouvé la séance ?" options={DIFFICULTY_OPTIONS} questionNumber={1}
              value={difficulty} onChange={(value) => { updateCompletion({ rpe: value }); setQuestion(null); }}
              styles={styles} colors={colors} />
          ) : null}
          {!recorded && activeQuestion === 'feeling' ? (
            <>
              <FeedbackScale title="Comment te sens-tu physiquement ?" options={FEELING_OPTIONS} questionNumber={2}
                value={formAfterWorkout} onChange={(value) => { updateCompletion({ formAfter: value }); setQuestion(null); }}
                styles={styles} colors={colors} />
              <PlayerAction label="Question précédente" icon="arrow-back" onPress={() => setQuestion('difficulty')} />
            </>
          ) : null}

          {!recorded && !activeQuestion ? <>
            <View style={styles.answers}>
              <PlayerAction label={DIFFICULTY_OPTIONS.find((option) => option.value === difficulty)?.label ?? 'Difficulté'}
                icon="create-outline" onPress={() => setQuestion('difficulty')} disabled={isSaving} />
              <PlayerAction label={FEELING_OPTIONS.find((option) => option.value === formAfterWorkout)?.label ?? 'Ressenti'}
                icon="create-outline" onPress={() => setQuestion('feeling')} disabled={isSaving} />
            </View>

            {partialQuestions.length ? (
              <View style={styles.conditionalCard}>
                <View style={styles.conditionalHeader}>
                  <View style={styles.conditionalIcon}>
                    <Ionicons name="timer-outline" size={18} color={colors.accent} />
                  </View>
                  <View style={styles.conditionalMain}>
                    <Text style={styles.conditionalTitle}>Dernière étape du WOD</Text>
                    <Text style={styles.conditionalText}>Ajoute les reps faites si tu t’en souviens.</Text>
                  </View>
                </View>

                {partialQuestions.map(({ exercise, target }) => {
                  const partial = protocolFeedback?.partialRepsByExercise ?? {};
                  return (
                    <View key={exerciseKey(exercise)} style={styles.partialRow}>
                      <View style={styles.partialMain}>
                        <ExerciseName exercise={exercise} style={styles.partialName}/>
                        <Text style={styles.partialTarget}>Prévu : {target} reps</Text>
                      </View>
                      <View style={styles.partialInputWrap}>
                        <TextInput
                          value={String(partial[exercise.id] ?? '')}
                          onChangeText={(value) =>
                            updatePartialReps(exercise, value.replace(/[^0-9]/g, ''))
                          }
                          placeholder="—"
                          accessibilityLabel={`Répétitions réalisées · ${exercise.name ?? 'exercice'}`}
                          placeholderTextColor={colors.textMuted}
                          keyboardType="number-pad"
                          editable={!isSaving}
                          style={styles.partialInput}
                        />
                        <Text style={styles.partialUnit}>/ {target}</Text>
                      </View>
                    </View>
                  );
                })}
              </View>
            ) : null}

            {exceptionExercises.length > 0 ? (
              <View style={styles.adjustmentSection}>
                <View style={styles.sectionHeadingRow}>
                  <Text style={styles.sectionTitle}>Ce qui a été ajusté</Text>
                  <Text style={styles.optionalLabel}>OPTIONNEL</Text>
                </View>

                <View style={styles.adjustmentList}>
                  {exceptionExercises.map((exercise, index) => {
                    const key = exerciseKey(exercise);
                    return (
                      <View key={key}>
                        <AdjustmentRow
                          exercise={exercise}
                          selectedReason={recordedReason(exercise)}
                          onPress={() => setReasonPickerExercise(exercise)}
                          disabled={isSaving}
                          styles={styles}
                        />
                        {index < exceptionExercises.length - 1 ? (
                          <View style={styles.adjustmentSeparator} />
                        ) : null}
                      </View>
                    );
                  })}
                </View>
              </View>
            ) : null}

            {missingMetricCount || metricEditor ? (
              <View style={styles.compactAccordion}>
                <Pressable
                  accessibilityRole="button"
                  accessibilityLabel="Compléter mes données"
                  accessibilityState={{ expanded: Boolean(metricEditor) }}
                  disabled={isSaving}
                  onPress={() => setMetricEditor(metricEditor ? null : missingMetrics)}
                  style={({ pressed }) => [styles.compactHeader, pressed && styles.pressed]}
                >
                  <View style={styles.compactMain}>
                    <Text style={styles.compactTitle}>Compléter mes données</Text>
                    <Text style={styles.compactMeta}>
                      {missingMetricCount} donnée{missingMetricCount > 1 ? 's' : ''} manquante{missingMetricCount > 1 ? 's' : ''}
                    </Text>
                  </View>
                  <Ionicons
                    name={metricEditor ? 'chevron-up' : 'chevron-down'}
                    size={19}
                    color={colors.textSecondary}
                  />
                </Pressable>

                {metricEditor ? (
                  <View style={styles.compactBody}>
                    {metricEditor.map(({ key, fields }) => {
                      const exercise = sourceExercises.find((item) => exerciseKey(item) === key);
                      if (!exercise) return null;
                      return <View key={key} style={styles.metricExercise}>
                          <ExerciseName exercise={exercise} style={styles.metricExerciseName}/>
                          <View style={styles.metricGrid}>
                            {fields.map((field) => {
                              const meta = FIELD_META[field];
                              return (
                                <View key={field} style={styles.metricField}>
                                  <Text style={styles.metricLabel}>{meta.label}</Text>
                                  <View style={styles.metricInputWrap}>
                                    <TextInput
                                      accessibilityLabel={`${meta.label} · ${exercise.name ?? 'exercice'}`}
                                      value={formatInputValue(knownMetric(exercise, field, loads))}
                                      onChangeText={(value) => updateMetric(exercise, field, value)}
                                      keyboardType={meta.integer ? 'number-pad' : 'decimal-pad'}
                                      editable={!isSaving}
                                      placeholder={meta.placeholder}
                                      placeholderTextColor={colors.textMuted}
                                      style={styles.metricInput}
                                    />
                                    <Text style={styles.metricUnit}>{meta.unit}</Text>
                                  </View>
                                </View>
                              );
                            })}
                          </View>
                        </View>;
                    })}
                  </View>
                ) : null}
              </View>
            ) : null}

            <View style={styles.compactAccordion}>
              <Pressable
                accessibilityRole="button"
                accessibilityLabel={notes ? 'Modifier ma note' : 'Ajouter une note'}
                accessibilityState={{ expanded: notesOpen }}
                disabled={isSaving}
                onPress={() => setNotesOpen((current) => !current)}
                style={({ pressed }) => [styles.compactHeader, pressed && styles.pressed]}
              >
                <View style={styles.compactMain}>
                  <Text style={styles.compactTitle}>{notes ? 'Modifier ma note' : 'Ajouter une note'}</Text>
                </View>
                <Ionicons
                  name={notesOpen ? 'chevron-up' : 'chevron-down'}
                  size={19}
                  color={colors.textSecondary}
                />
              </Pressable>

              {notesOpen ? (
                <View style={styles.compactBody}>
                  <TextInput
                    value={notes}
                    onChangeText={(value) => updateCompletion({ notes: value })}
                    placeholder="Ce que tu veux retenir de cette séance…"
                    placeholderTextColor={colors.textMuted}
                    multiline
                    editable={!isSaving}
                    textAlignVertical="top"
                    maxLength={1000}
                    style={styles.notesInput}
                  />
                </View>
              ) : null}
            </View>

            {saveError ? (
              <View accessibilityRole="alert" style={styles.errorCard}>
                <Ionicons name="alert-circle-outline" size={19} color={colors.error} />
                <Text style={styles.errorText}>{saveError}</Text>
              </View>
            ) : null}
            <View style={styles.saveAction}>
              <PlayerAction label={isSaving ? 'Enregistrement…' : saveError ? 'Réessayer l’enregistrement' : 'Enregistrer et voir mon débrief'}
                icon="arrow-forward" tone="confirm" onPress={handleFinish} disabled={isSaving} />
            </View>
          </> : null}
          {recorded ? <PlayerAction label={isSaving ? 'Ouverture du débrief…' : 'Voir mon débrief'}
            icon="arrow-forward" tone="confirm" onPress={openDebrief} disabled={isSaving} /> : null}
        </ScrollView>
      </KeyboardAvoidingView>

      <ReasonPicker
        visible={Boolean(reasonPickerExercise)}
        exercise={reasonPickerExercise}
        selectedReason={
          reasonPickerExercise ? recordedReason(reasonPickerExercise) : null
        }
        onSelect={handleReasonSelect}
        onClose={() => setReasonPickerExercise(null)}
        styles={styles}
        colors={colors}
      />
    </SafeAreaView>
  );
}

function createStyles(colors) {
  return StyleSheet.create({
    screen: { flex: 1, backgroundColor: colors.background },
    keyboardView: { flex: 1 },
    content: { alignSelf: 'center', width: '100%', maxWidth: 660, paddingHorizontal: 20, paddingTop: 6, paddingBottom: 40 },
    header: { minHeight: 48, flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center' },
    headerButton: { width: 44, height: 44, alignItems: 'center', justifyContent: 'center' },
    brandIcon: { width: 30, height: 34 },
    brandWordmark: { width: 70, height: 34 },
    recap: { alignItems: 'center', gap: 5, paddingVertical: 16 },
    victoryMark: {
      width: 78,
      height: 78,
      borderRadius: 39,
      backgroundColor: colors.secondaryAccentSoft,
      borderWidth: 1,
      borderColor: colors.secondaryAccent,
      alignItems: 'center',
      justifyContent: 'center',
    },
    victorySymbol: { fontSize: 41 },
    title: { marginTop: 7, fontFamily: fontFamilies.display, fontSize: 44, lineHeight: 48, color: colors.text, textAlign: 'center' },
    recapEnvironment: { fontFamily: MANROPE.bold, fontSize: 15, lineHeight: 20, color: colors.text, textAlign: 'center' },
    recapDetail: { fontFamily: MANROPE.medium, fontSize: 13, lineHeight: 18, color: colors.textSecondary, textAlign: 'center' },
    feedbackPurpose: {
      alignSelf: 'center',
      maxWidth: 390,
      fontFamily: MANROPE.medium,
      fontSize: 13,
      lineHeight: 20,
      color: colors.textSecondary,
      textAlign: 'center',
    },
    questionBlock: { marginTop: 20, paddingTop: 12, borderTopWidth: StyleSheet.hairlineWidth, borderTopColor: colors.border, gap: 10 },
    questionProgress: { flexDirection: 'row', alignItems: 'center', gap: 9 },
    questionSegments: { flexDirection: 'row', gap: 4 },
    questionSegment: { width: 20, height: 4, borderRadius: 2, backgroundColor: colors.borderStrong },
    questionCurrent: { backgroundColor: colors.secondaryAccent },
    questionDone: { backgroundColor: colors.accent },
    questionNumber: { fontFamily: MANROPE.bold, fontSize: 12, color: colors.textSecondary },
    questionTitle: { fontFamily: MANROPE.extraBold, fontSize: 22, lineHeight: 28, color: colors.text },
    scaleRow: { flexDirection: 'row', flexWrap: 'wrap', gap: 8 },
    scaleChoice: {
      flexBasis: '43%',
      flexGrow: 1,
      minHeight: 56,
      paddingHorizontal: 12,
      paddingVertical: 8,
      borderRadius: 12,
      flexDirection: 'row',
      alignItems: 'center',
      gap: 8,
      backgroundColor: colors.surface,
    },
    scaleChoiceSelected: { backgroundColor: colors.equipmentSelected },
    scaleChoiceText: { flexShrink: 1, fontFamily: MANROPE.semiBold, fontSize: 14, lineHeight: 20, color: colors.text },
    answers: { flexDirection: 'row', flexWrap: 'wrap', marginTop: 10, gap: 12 },
    saveAction: { paddingTop: 16 },

    conditionalCard: {
      marginTop: 18,
      padding: 14,
      borderRadius: 14,
      borderWidth: 1,
      borderColor: colors.border,
      backgroundColor: colors.surface,
    },
    conditionalHeader: {
      flexDirection: 'row',
      alignItems: 'center',
      gap: 10,
    },
    conditionalIcon: {
      width: 38,
      height: 38,
      borderRadius: 12,
      alignItems: 'center',
      justifyContent: 'center',
      backgroundColor: colors.accentSoft,
    },
    conditionalMain: { flex: 1 },
    conditionalTitle: {
      fontFamily: MANROPE.bold,
      fontSize: 15,
      lineHeight: 20,
      color: colors.text,
    },
    conditionalText: {
      marginTop: 3,
      fontFamily: MANROPE.regular,
      fontSize: 13,
      lineHeight: 18,
      color: colors.textSecondary,
    },
    partialRow: {
      marginTop: 11,
      minHeight: 48,
      flexDirection: 'row',
      alignItems: 'center',
      gap: 10,
    },
    partialMain: { flex: 1 },
    partialName: {
      fontFamily: MANROPE.semiBold,
      fontSize: 13,
      lineHeight: 18,
      color: colors.text,
    },
    partialTarget: {
      marginTop: 2,
      fontFamily: MANROPE.regular,
      fontSize: 11,
      lineHeight: 16,
      color: colors.textSecondary,
    },
    partialInputWrap: {
      minWidth: 86,
      height: 42,
      borderRadius: 11,
      borderWidth: 1,
      borderColor: colors.border,
      backgroundColor: colors.surfaceElevated,
      paddingHorizontal: 10,
      flexDirection: 'row',
      alignItems: 'center',
      justifyContent: 'flex-end',
    },
    partialInput: {
      minWidth: 26,
      paddingVertical: 0,
      textAlign: 'right',
      fontFamily: MANROPE.bold,
      fontSize: 13,
      color: colors.text,
    },
    partialUnit: {
      marginLeft: 3,
      fontFamily: MANROPE.regular,
      fontSize: 11,
      color: colors.textSecondary,
    },

    adjustmentSection: { marginTop: 28 },
    sectionHeadingRow: {
      flexDirection: 'row',
      alignItems: 'center',
      justifyContent: 'space-between',
      gap: 12,
    },
    sectionTitle: {
      fontFamily: MANROPE.bold,
      fontSize: 18,
      lineHeight: 23,
      letterSpacing: -0.25,
      color: colors.text,
    },
    optionalLabel: {
      fontFamily: MANROPE.bold,
      fontSize: 9,
      lineHeight: 13,
      letterSpacing: 0.8,
      color: colors.textSecondary,
    },
    adjustmentList: { marginTop: 6 },
    adjustmentRow: {
      minHeight: 72,
      paddingHorizontal: 13,
      paddingVertical: 12,
      flexDirection: 'row',
      alignItems: 'center',
      gap: 11,
      backgroundColor: colors.surface,
    },
    adjustmentRowPressed: { backgroundColor: colors.surfacePressed },
    adjustmentStatus: {
      width: 40,
      height: 40,
      borderRadius: 12,
      alignItems: 'center',
      justifyContent: 'center',
    },
    adjustmentStatusAdapted: { backgroundColor: colors.warningSoft },
    adjustmentStatusSkipped: { backgroundColor: colors.secondaryAccentSoft },
    adjustmentIconAdapted: { color: colors.warning },
    adjustmentIconSkipped: { color: colors.secondaryAccent },
    adjustmentMain: { flex: 1 },
    adjustmentName: {
      fontFamily: MANROPE.bold,
      fontSize: 15,
      lineHeight: 20,
      color: colors.text,
    },
    adjustmentMeta: {
      marginTop: 3,
      fontFamily: MANROPE.regular,
      fontSize: 12,
      lineHeight: 17,
      color: colors.textSecondary,
    },
    adjustmentAction: {
      flexDirection: 'row',
      alignItems: 'center',
      gap: 2,
    },
    adjustmentActionText: {
      fontFamily: MANROPE.semiBold,
      fontSize: 11,
      lineHeight: 16,
      color: colors.textMuted,
    },
    adjustmentChevron: { color: colors.textMuted },
    adjustmentSeparator: {
      height: 1,
      marginLeft: 64,
      backgroundColor: colors.border,
    },

    compactAccordion: {
      marginTop: 12,
      borderRadius: 16,
      overflow: 'hidden',
      borderWidth: 1,
      borderColor: colors.border,
      backgroundColor: colors.surface,
    },
    compactHeader: {
      minHeight: 64,
      paddingHorizontal: 14,
      flexDirection: 'row',
      alignItems: 'center',
      gap: 10,
    },
    compactMain: { flex: 1 },
    compactTitle: {
      fontFamily: MANROPE.bold,
      fontSize: 15,
      lineHeight: 20,
      color: colors.text,
    },
    compactMeta: {
      marginTop: 3,
      fontFamily: MANROPE.regular,
      fontSize: 12,
      lineHeight: 17,
      color: colors.textMuted,
    },
    compactBody: {
      paddingHorizontal: 14,
      paddingBottom: 14,
      borderTopWidth: 1,
      borderTopColor: colors.border,
    },
    metricExercise: { paddingTop: 13 },
    metricExerciseName: {
      fontFamily: MANROPE.bold,
      fontSize: 13,
      lineHeight: 18,
      color: colors.text,
    },
    metricGrid: {
      marginTop: 8,
      flexDirection: 'row',
      flexWrap: 'wrap',
      gap: 8,
    },
    metricField: { minWidth: '47%', flexGrow: 1, gap: 5 },
    metricLabel: {
      fontFamily: MANROPE.semiBold,
      fontSize: 11,
      lineHeight: 16,
      color: colors.textSecondary,
    },
    metricInputWrap: {
      minHeight: 42,
      paddingHorizontal: 10,
      borderRadius: 10,
      borderWidth: 1,
      borderColor: colors.border,
      backgroundColor: colors.surfaceElevated,
      flexDirection: 'row',
      alignItems: 'center',
    },
    metricInput: {
      flex: 1,
      paddingVertical: 0,
      fontFamily: MANROPE.semiBold,
      fontSize: 13,
      color: colors.text,
    },
    metricUnit: {
      marginLeft: 6,
      fontFamily: MANROPE.medium,
      fontSize: 11,
      color: colors.textMuted,
    },
    notesInput: {
      minHeight: 92,
      marginTop: 12,
      padding: 12,
      borderRadius: 12,
      borderWidth: 1,
      borderColor: colors.border,
      backgroundColor: colors.surfaceElevated,
      fontFamily: MANROPE.regular,
      fontSize: 13,
      lineHeight: 19,
      color: colors.text,
    },

    errorCard: {
      marginTop: 14,
      padding: 12,
      borderRadius: 12,
      borderWidth: 1,
      borderColor: colors.error,
      backgroundColor: colors.errorSoft,
      flexDirection: 'row',
      alignItems: 'flex-start',
      gap: 8,
    },
    errorText: {
      flex: 1,
      fontFamily: MANROPE.regular,
      fontSize: 12,
      lineHeight: 17,
      color: colors.text,
    },
    pressed: { opacity: 0.74 },

    modalRoot: {
      flex: 1,
      justifyContent: 'flex-end',
    },
    modalBackdrop: {
      ...StyleSheet.absoluteFillObject,
      backgroundColor: 'rgba(0,0,0,0.56)',
    },
    reasonSheet: {
      paddingHorizontal: 20,
      paddingTop: 8,
      paddingBottom: 26,
      borderTopLeftRadius: 28,
      borderTopRightRadius: 28,
      backgroundColor: colors.background,
      borderWidth: 1,
      borderColor: colors.border,
    },
    sheetHandle: {
      width: 38,
      height: 4,
      borderRadius: 2,
      alignSelf: 'center',
      marginBottom: 16,
      backgroundColor: colors.borderStrong,
    },
    reasonSheetHeader: {
      flexDirection: 'row',
      alignItems: 'flex-start',
      gap: 12,
    },
    reasonSheetHeaderMain: { flex: 1 },
    reasonSheetEyebrow: {
      fontFamily: MANROPE.bold,
      fontSize: 9,
      lineHeight: 13,
      letterSpacing: 0.8,
      color: colors.secondaryAccent,
    },
    reasonSheetTitle: {
      marginTop: 4,
      fontFamily: MANROPE.bold,
      fontSize: 21,
      lineHeight: 28,
      letterSpacing: -0.45,
      color: colors.text,
    },
    reasonSheetSubtitle: {
      marginTop: 5,
      fontFamily: MANROPE.regular,
      fontSize: 14,
      lineHeight: 21,
      color: colors.textSecondary,
    },
    closeButton: {
      width: 40,
      height: 40,
      borderRadius: 20,
      alignItems: 'center',
      justifyContent: 'center',
      borderWidth: 1,
      borderColor: colors.border,
      backgroundColor: colors.surface,
    },
    reasonList: {
      marginTop: 16,
      borderRadius: 16,
      overflow: 'hidden',
      borderWidth: 1,
      borderColor: colors.border,
      backgroundColor: colors.surface,
    },
    reasonOption: {
      minHeight: 54,
      paddingHorizontal: 14,
      flexDirection: 'row',
      alignItems: 'center',
      justifyContent: 'space-between',
      gap: 12,
      borderBottomWidth: StyleSheet.hairlineWidth,
      borderBottomColor: colors.border,
      backgroundColor: colors.surface,
    },
    reasonOptionSelected: {
      backgroundColor: colors.accentSoft,
    },
    reasonOptionText: {
      flex: 1,
      fontFamily: MANROPE.medium,
      fontSize: 14,
      lineHeight: 20,
      color: colors.text,
    },
    reasonOptionTextSelected: {
      fontFamily: MANROPE.bold,
      color: colors.accent,
    },
    reasonRadio: {
      width: 22,
      height: 22,
      borderRadius: 11,
      borderWidth: 1,
      borderColor: colors.borderStrong,
      alignItems: 'center',
      justifyContent: 'center',
    },
    reasonRadioSelected: {
      borderColor: colors.accent,
      backgroundColor: colors.accent,
    },
    clearReasonButton: {
      alignSelf: 'center',
      marginTop: 14,
      minHeight: 40,
      paddingHorizontal: 14,
      alignItems: 'center',
      justifyContent: 'center',
    },
    clearReasonText: {
      fontFamily: MANROPE.semiBold,
      fontSize: 12,
      lineHeight: 17,
      color: colors.textMuted,
    },
  });
}
