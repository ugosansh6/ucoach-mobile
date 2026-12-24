import WorkoutSwapSheet from './WorkoutSwapSheet';
import { workoutSwapChoices, workoutSwapTiming, workoutSwapUndo } from '../../utils/workoutSwapChoices';
import { composerSwapProtectedInstanceIds, composerCanSwapFutureWodStation } from '../../utils/composerPlayerProgress';
import { checkpointComposerPlayerProgress } from '../../services/composerPlayerProgressService';
import { Ionicons } from '@expo/vector-icons';
import { router } from 'expo-router';
import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import {
  Alert,
  Pressable,
  StyleSheet,
  Text,
  View,
} from 'react-native';

import { spacing } from '../../constants';
import { useUgerodTheme } from '../../contexts/UgerodThemeContext';
import { useWorkout } from '../../contexts/WorkoutContext';
import {
  getWorkoutSwapAvailabilityForExercise,
  markWorkoutSessionStarted,
  reloadWorkoutSession,
  swapWorkoutExercise,
} from '../../services/sessionMutationService';
import {
  hydrateEnvironmentSessionExerciseIds,
  syncEnvironmentBuilderSwapRuntime,
} from '../../services/environmentSessionRuntimeService';

const SUPPORTED_SWAP_RUNTIME_BLOCKS = new Set(['gym', 'tabata']);

function statusValue(exercise) {
  if (exercise?.userExecutionStatus) return exercise.userExecutionStatus;
  if (exercise?.status === 'completed') return 'completed';
  if (exercise?.status === 'adapted') return 'adapted';
  if (exercise?.status === 'not_completed' || exercise?.status === 'skipped') return 'not_completed';
  return 'pending';
}

function blockKey(block) {
  return String(block?.block_key ?? block?.blockKey ?? '').toLowerCase();
}

function currentRuntimeTarget(workout) {
  const blocks = Array.isArray(workout?.rawBlocks) ? workout.rawBlocks : [];
  const exercises = Array.isArray(workout?.exercises) ? workout.exercises : [];

  for (const block of blocks) {
    const key = blockKey(block);
    const rows = exercises.filter(
      (exercise) => String(exercise.blockKey ?? exercise.block ?? '').toLowerCase() === key
    );
    if (!rows.length || rows.every((exercise) => statusValue(exercise) !== 'pending')) continue;

    return {
      block,
      key,
      exercises: rows,
      pendingExercises: rows.filter((exercise) => statusValue(exercise) === 'pending'),
    };
  }

  return null;
}

export default function EnvironmentSwapOverlay({ variant = 'floating', targetExercise = null, allowSkipBlock = true, actionLabel = null } = {}) {
  const {
    workout,
    updateWorkout,
    setGeneratedWorkoutPreservingProgress,
  } = useWorkout();
  const { colors: themeColors } = useUgerodTheme();
  const styles = useMemo(() => createStyles(themeColors), [themeColors]);
  const [availability, setAvailability] = useState({});
  const [loading, setLoading] = useState(false);
  const [busy, setBusy] = useState(false);
  const [visible, setVisible] = useState(false);
  const [availabilityError, setAvailabilityError] = useState(false);
  const [swapError, setSwapError] = useState('');
  const mutation = useRef(false);
  const availabilityRequest = useRef(0);

  const current = useMemo(() => currentRuntimeTarget(workout), [workout]);
  const isManualBuilderBlock = Boolean(current?.block?.builder_block_id) || current?.block?.manual_selection === true;
  // The UI may expose adaptation for any current exercise, but the existing
  // backend availability remains the authority on whether a swap is possible.
  const swapExercise = targetExercise ?? current?.pendingExercises?.[0] ?? null;
  const needsBuilderRuntimeSync = Boolean(
    current && isManualBuilderBlock && SUPPORTED_SWAP_RUNTIME_BLOCKS.has(current.key)
  );
  const instanceId = swapExercise?.sessionExerciseId ?? null;
  const exerciseId = swapExercise?.exerciseId ?? swapExercise?.id ?? null;
  const item = instanceId ? availability?.[instanceId] ?? null : null;
  const hasSwapChoice = workoutSwapChoices(item, exerciseId).length > 0 || Boolean(workoutSwapUndo(item, exerciseId));

  const hydrate = useCallback(async () => {
    if (!workout?.sessionId || !Array.isArray(workout?.exercises)) return;
    if (workout.exercises.every((exercise) => Boolean(exercise.sessionExerciseId))) return;

    try {
      const hydrated = await hydrateEnvironmentSessionExerciseIds(workout);
      if (hydrated !== workout) {
        updateWorkout({ exercises: hydrated.exercises });
      }
    } catch (error) {
      console.warn('Environment session instance hydration', error);
    }
  }, [updateWorkout, workout]);

  useEffect(() => {
    hydrate();
  }, [hydrate]);

  const workoutRef = useRef(workout);
  workoutRef.current = workout;
  const futureWodSwap = composerCanSwapFutureWodStation(workout, instanceId);
  const isProtected = Boolean(instanceId && composerSwapProtectedInstanceIds(workout).includes(instanceId));
  const inlineDisabled = Boolean(targetExercise) && variant === 'inline' && (!instanceId || busy || isProtected);
  const refreshAvailability = useCallback(async ({ checkpoint = true } = {}) => {
    const request = ++availabilityRequest.current;
    if (!workout?.sessionId || !instanceId) {
      setAvailability({});
      setLoading(false);
      return;
    }

    try {
      setLoading(true);
      setAvailabilityError(false);
      if (checkpoint && futureWodSwap) await checkpointComposerPlayerProgress(workoutRef.current);
      const result = await getWorkoutSwapAvailabilityForExercise(
        workout.sessionId,
        instanceId
      );
      if (request !== availabilityRequest.current) return;
      setAvailability((current) => ({
        ...current,
        [instanceId]: result?.item ?? null,
      }));
    } catch (error) {
      if (request !== availabilityRequest.current) return;
      console.warn('Environment swap availability', error);
      setAvailabilityError(true);
      setAvailability({});
    } finally {
      if (request === availabilityRequest.current) setLoading(false);
    }
  }, [instanceId, exerciseId, workout?.sessionId, futureWodSwap]);

  useEffect(() => {
    refreshAvailability();
  }, [refreshAvailability]);

  async function applySwap(choice) {
    if (!swapExercise?.sessionExerciseId || busy || mutation.current) return;
    if (composerSwapProtectedInstanceIds(workout).includes(swapExercise.sessionExerciseId)) return;
    const oldExerciseId = swapExercise.exerciseId ?? swapExercise.id;

    mutation.current = true;
    try {
      setBusy(true);
      setSwapError('');
      await checkpointComposerPlayerProgress(workout);
      const result = await swapWorkoutExercise({
        sessionId: workout.sessionId,
        sessionExerciseId: swapExercise.sessionExerciseId,
        currentExerciseId: oldExerciseId,
        expectedExerciseId: choice.exerciseId,
        direction: choice.direction,
        undo: choice.undo,
        excludedExerciseIds: choice.excludedExerciseIds,
      });

      if (needsBuilderRuntimeSync) {
        await syncEnvironmentBuilderSwapRuntime({
          sessionExerciseId: swapExercise.sessionExerciseId,
          oldExerciseId,
          substitute: result?.substitute ?? {},
        });
      }

      const refreshed = await reloadWorkoutSession({
        confirmComposerProgressRebase: true,
        sessionId: workout.sessionId,
        preparationSnapshot: workout.preparationSnapshot ?? null,
      });
      const hydrated = await hydrateEnvironmentSessionExerciseIds(refreshed);

      setGeneratedWorkoutPreservingProgress({
        ...hydrated,
        exercises: (hydrated.exercises ?? []).map((exercise) =>
          exercise.sessionExerciseId === swapExercise.sessionExerciseId
            ? {
                ...exercise,
                status: 'pending',
                userExecutionStatus: null,
                repsCompleted: null,
                durationSeconds: null,
                distanceMeters: null,
                rpe: null,
                performanceActualJson: null,
              }
            : exercise
        ),
      });

      setVisible(false);
    } catch (error) {
      setSwapError(error?.message ? error : 'Impossible de remplacer cet exercice.');
      if (error?.code === 'SWAP_CANDIDATE_CHANGED') await refreshAvailability({ checkpoint: false });
    } finally {
      mutation.current = false;
      setBusy(false);
    }
  }

  async function skipCurrentBlock() {
    if (!current || busy) return;

    try {
      setBusy(true);
      let startedLocalDate = workout.startedLocalDate ?? null;

      if (!workout.sessionStarted) {
        const started = await markWorkoutSessionStarted({ sessionId: workout.sessionId });
        startedLocalDate = started?.started_local_date ?? startedLocalDate;
      }

      const nextExercises = (workout.exercises ?? []).map((exercise) => {
        const sameBlock = String(exercise.blockKey ?? exercise.block ?? '').toLowerCase() === current.key;
        if (!sameBlock || statusValue(exercise) !== 'pending') return exercise;
        return {
          ...exercise,
          status: 'not_completed',
          userExecutionStatus: 'not_completed',
          repsCompleted: null,
          durationSeconds: null,
          distanceMeters: null,
          rpe: null,
          performanceActualJson: null,
        };
      });

      updateWorkout({
        sessionStarted: true,
        status: 'in_progress',
        startedAt: workout.startedAt ?? new Date().toISOString(),
        startedLocalDate,
        exercises: nextExercises,
      });
      setVisible(false);

      if (!nextExercises.some((exercise) => statusValue(exercise) === 'pending')) {
        router.push('/workout/completion');
      }
    } catch (error) {
      Alert.alert(
        'Impossible de passer ce bloc',
        error?.message ?? 'Réessaie dans quelques instants.'
      );
    } finally {
      setBusy(false);
    }
  }

  function confirmSkip() {
    Alert.alert(
      'Passer ce bloc ?',
      'Il sera enregistré comme non réalisé. Aucune performance ne sera inventée.',
      [
        { text: 'Annuler', style: 'cancel' },
        { text: 'Passer', style: 'destructive', onPress: skipCurrentBlock },
      ]
    );
  }

  if (!current) return null;
  const label = actionLabel ?? (targetExercise || hasSwapChoice ? 'Adapter' : 'Options');

  return (
    <>
      <Pressable
        accessibilityRole="button"
        accessibilityLabel={label}
        onPress={() => {
          setSwapError('');
          setVisible(true);
          refreshAvailability();
        }}
        disabled={inlineDisabled}
        style={({ pressed }) => [
          variant === 'inline' ? styles.inlineButton : styles.floatingButton,
          inlineDisabled && styles.disabled,
          pressed && styles.pressed,
        ]}
      >
        <Ionicons
          name={targetExercise ? 'swap-horizontal-outline' : hasSwapChoice ? 'swap-horizontal-outline' : 'ellipsis-horizontal'}
          size={17}
          color={
            Boolean(targetExercise) && variant === 'inline' && !hasSwapChoice
              ? themeColors.textMuted
              : themeColors.text
          }
        />
        <Text
          style={[
            styles.floatingText,
            Boolean(targetExercise) && variant === 'inline' && !hasSwapChoice && styles.disabledText,
          ]}
        >
          {label}
        </Text>
      </Pressable>

      <WorkoutSwapSheet
        visible={visible}
        exercise={swapExercise}
        availability={item}
        loading={loading}
        availabilityError={availabilityError}
        error={swapError}
        busy={busy}
        protectedTarget={isProtected}
        timing={workoutSwapTiming(futureWodSwap, workout?.wodRuntime?.mechanic)}
        onClose={() => setVisible(false)}
        onRetry={refreshAvailability}
        onSelect={applySwap}
      >
        {allowSkipBlock ? (
          <Pressable accessibilityRole="button" disabled={busy} onPress={confirmSkip} style={styles.skipButton}>
            <Ionicons name="play-skip-forward-outline" size={18} color={themeColors.textSecondary} />
            <Text style={styles.skipText}>Passer ce bloc</Text>
          </Pressable>
        ) : null}
      </WorkoutSwapSheet>
    </>
  );
}

function createStyles(colors) {
  return StyleSheet.create({
    pressed: { opacity: 0.7 },
    disabled: { opacity: 0.42 },
    disabledText: { color: colors.textMuted },
    floatingButton: {
      position: 'absolute',
      right: spacing.lg,
      top: 76,
      minHeight: 38,
      paddingHorizontal: 12,
      borderRadius: 11,
      borderWidth: 1,
      borderColor: colors.border,
      backgroundColor: colors.surfaceElevated,
      flexDirection: 'row',
      alignItems: 'center',
      gap: 7,
      zIndex: 20,
    },
    inlineButton: {
      minHeight: 36,
      paddingHorizontal: 11,
      borderRadius: 11,
      borderWidth: 1,
      borderColor: colors.border,
      backgroundColor: colors.surface,
      flexDirection: 'row',
      alignItems: 'center',
      justifyContent: 'center',
      gap: 7,
    },
    floatingText: {
      fontFamily: 'Manrope_700Bold',
      fontSize: 9,
      letterSpacing: 0.4,
      color: colors.text,
    },
    skipButton: { minHeight: 44, flexDirection: 'row', gap: 8, alignItems: 'center', paddingHorizontal: 8 },
    skipText: { color: colors.textSecondary, fontSize: 13, fontFamily: 'Manrope_700Bold' },
  });
}
