import ExerciseName from '../exercises/ExerciseName';
import { composerSwapProtectedInstanceIds, composerCanSwapFutureWodStation } from '../../utils/composerPlayerProgress';
import { checkpointComposerPlayerProgress } from '../../services/composerPlayerProgressService';
import { Ionicons } from '@expo/vector-icons';
import { router } from 'expo-router';
import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import {
  ActivityIndicator,
  Alert,
  Modal,
  Pressable,
  SafeAreaView,
  StyleSheet,
  Text,
  View,
} from 'react-native';

import { spacing } from '../../constants';
import { useUgerodTheme } from '../../contexts/UgerodThemeContext';
import { useWorkout } from '../../contexts/WorkoutContext';
import {
  adaptSessionExercise,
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

function directionAvailable(item, direction) {
  return item?.directions?.[direction]?.available === true;
}

export default function EnvironmentSwapOverlay({ variant = 'floating', targetExercise = null, allowSkipBlock = true } = {}) {
  const {
    workout,
    updateWorkout,
    setGeneratedWorkoutPreservingProgress,
  } = useWorkout();
  const { colors: themeColors, isDark } = useUgerodTheme();
  const styles = useMemo(() => createStyles(themeColors, isDark), [themeColors, isDark]);
  const [availability, setAvailability] = useState({});
  const [loading, setLoading] = useState(false);
  const [busy, setBusy] = useState(false);
  const [visible, setVisible] = useState(false);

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
  const hasSwapChoice =
    item?.can_undo === true ||
    directionAvailable(item, 'equivalent') ||
    directionAvailable(item, 'easier') ||
    directionAvailable(item, 'harder');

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
  const inlineDisabled = Boolean(targetExercise) && variant === 'inline' && (!hasSwapChoice || loading || busy || isProtected);
  const refreshAvailability = useCallback(async () => {
    if (!workout?.sessionId || !instanceId) {
      setAvailability({});
      return;
    }

    try {
      setLoading(true);
      if (futureWodSwap) await checkpointComposerPlayerProgress(workoutRef.current);
      const result = await getWorkoutSwapAvailabilityForExercise(
        workout.sessionId,
        instanceId
      );
      setAvailability((current) => ({
        ...current,
        [instanceId]: result?.item ?? null,
      }));
    } catch (error) {
      console.warn('Environment swap availability', error);
      setAvailability({});
    } finally {
      setLoading(false);
    }
  }, [instanceId, exerciseId, workout?.sessionId, futureWodSwap]);

  useEffect(() => {
    refreshAvailability();
  }, [refreshAvailability]);

  async function applySwap(reason, undo = false) {
    if (!swapExercise?.sessionExerciseId || busy) return;
    if (composerSwapProtectedInstanceIds(workout).includes(swapExercise.sessionExerciseId)) {
      Alert.alert('Exercice déjà commencé', 'Le réalisé est conservé. Ajuste uniquement un mouvement qui n’a pas encore commencé.'); return;
    }

    const oldExerciseId = swapExercise.exerciseId ?? swapExercise.id;

    try {
      setBusy(true);
      await checkpointComposerPlayerProgress(workout);
      const result = undo
        ? await swapWorkoutExercise({
            sessionId: workout.sessionId,
            sessionExerciseId: swapExercise.sessionExerciseId,
            currentExerciseId: oldExerciseId,
            direction: 'equivalent',
            undo: true,
            excludedExerciseIds: [],
          })
        : await adaptSessionExercise({
            sessionId: workout.sessionId,
            sessionExerciseId: swapExercise.sessionExerciseId,
            currentExerciseId: oldExerciseId,
            reason,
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
      Alert.alert(
        'Remplacement impossible',
        error?.message ?? 'Aucune alternative sûre n’a été trouvée.'
      );
    } finally {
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

  return (
    <>
      <Pressable
        onPress={() => setVisible(true)}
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
          {targetExercise ? 'Adapter' : hasSwapChoice ? 'Adapter' : 'Options'}
        </Text>
      </Pressable>

      <Modal visible={visible} transparent animationType="slide" onRequestClose={() => !busy && setVisible(false)}>
        <SafeAreaView style={styles.modalRoot}>
          <Pressable style={styles.backdrop} disabled={busy} onPress={() => setVisible(false)} />
          <View style={styles.sheet}>
            <View style={styles.handle} />
            <View style={styles.sheetHeader}>
              <View style={styles.flex}>
                <Text style={styles.eyebrow}>{targetExercise ? 'ADAPTER L’EXERCICE' : 'OPTIONS DU BLOC'}</Text>
                {targetExercise?<ExerciseName exercise={targetExercise} style={styles.title}/>:<Text style={styles.title}>{current.block?.title ?? current.block?.block_name ?? current.key}</Text>}
                <Text style={styles.body}>
                  {hasSwapChoice
                    ? 'Choisis uniquement si le mouvement ne te convient pas aujourd’hui.'
                    : 'Aucune alternative sûre n’est disponible pour cet exercice.'}
                </Text>
              </View>
              <Pressable disabled={busy} onPress={() => setVisible(false)} hitSlop={10}>
                <Ionicons name="close" size={21} color={themeColors.textSecondary} />
              </Pressable>
            </View>

            {busy || loading ? <ActivityIndicator color={themeColors.accent} style={styles.loader} /> : null}

            {item?.can_undo === true ? (
              <ActionOption
                icon="arrow-undo-outline"
                title="REVENIR AU PRÉCÉDENT"
                subtitle={item?.undo_exercise_id||item?.undo_exercise_name?null:'Annuler le dernier remplacement.'}
                subtitleExercise={item?.undo_exercise_id||item?.undo_exercise_name?{exercise_id:item.undo_exercise_id??null,name:item.undo_exercise_name??'Exercice précédent'}:null}
                onPress={() => applySwap('equivalent', true)}
                disabled={busy || loading || isProtected}
                styles={styles}
                themeColors={themeColors}
              />
            ) : null}

            {hasSwapChoice && directionAvailable(item, 'equivalent') ? (
              <ActionOption
                icon="swap-horizontal"
                title="CHANGER D’EXERCICE"
                subtitle="UGEROD cherche un mouvement équivalent compatible."
                onPress={() => applySwap('equivalent')}
                disabled={busy || loading || isProtected}
                styles={styles}
                themeColors={themeColors}
              />
            ) : null}
            {hasSwapChoice && directionAvailable(item, 'easier') ? (
              <ActionOption
                icon="arrow-down-circle-outline"
                title="TROP DIFFICILE"
                subtitle="Proposer une variante plus accessible."
                onPress={() => applySwap('too_hard')}
                disabled={busy || loading || isProtected}
                styles={styles}
                themeColors={themeColors}
              />
            ) : null}
            {hasSwapChoice && directionAvailable(item, 'harder') ? (
              <ActionOption
                icon="arrow-up-circle-outline"
                title="TROP FACILE"
                subtitle="Proposer une variante plus exigeante."
                onPress={() => applySwap('too_easy')}
                disabled={busy || loading || isProtected}
                styles={styles}
                themeColors={themeColors}
              />
            ) : null}

            {allowSkipBlock ? <ActionOption
              icon="play-skip-forward-outline"
              title="PASSER CE BLOC"
              subtitle="Le bloc est noté non réalisé et la séance continue."
              onPress={confirmSkip}
              disabled={busy}
              styles={styles}
              themeColors={themeColors}
            /> : null}
          </View>
        </SafeAreaView>
      </Modal>
    </>
  );
}

function ActionOption({ icon, title, subtitle, subtitleExercise, onPress, disabled, styles, themeColors }) {
  return (
    <Pressable disabled={disabled} onPress={onPress} style={({ pressed }) => [styles.option, pressed && styles.pressed]}>
      <Ionicons name={icon} size={20} color={themeColors.accent} />
      <View style={styles.flex}>
        <Text style={styles.optionText}>{title}</Text>
        {subtitleExercise?<ExerciseName exercise={subtitleExercise} prefix="Restaurer · " style={styles.optionSubtitle}/>:subtitle ? <Text style={styles.optionSubtitle}>{subtitle}</Text> : null}
      </View>
      <Ionicons name="chevron-forward" size={18} color={themeColors.textMuted} />
    </Pressable>
  );
}

function createStyles(colors, isDark) {
  return StyleSheet.create({
    flex: { flex: 1 },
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
    modalRoot: { flex: 1, justifyContent: 'flex-end' },
    backdrop: {
      ...StyleSheet.absoluteFillObject,
      backgroundColor: isDark ? 'rgba(0,0,0,0.72)' : 'rgba(23,26,21,0.42)',
    },
    sheet: {
      paddingHorizontal: spacing.lg,
      paddingTop: 10,
      paddingBottom: 24,
      borderTopLeftRadius: 22,
      borderTopRightRadius: 22,
      borderWidth: 1,
      borderColor: colors.border,
      backgroundColor: colors.background,
    },
    handle: {
      alignSelf: 'center',
      width: 40,
      height: 4,
      borderRadius: 2,
      backgroundColor: colors.borderStrong,
      marginBottom: 14,
    },
    sheetHeader: { flexDirection: 'row', gap: 12, alignItems: 'flex-start' },
    eyebrow: {
      fontFamily: 'Manrope_700Bold',
      fontSize: 9,
      letterSpacing: 0.7,
      color: colors.accent,
    },
    title: {
      marginTop: 3,
      fontFamily: 'Manrope_800ExtraBold',
      fontSize: 22,
      lineHeight: 27,
      color: colors.text,
    },
    body: {
      marginTop: 5,
      fontFamily: 'Manrope_500Medium',
      fontSize: 10.5,
      lineHeight: 15,
      color: colors.textMuted,
    },
    loader: { marginTop: 16 },
    option: {
      minHeight: 58,
      marginTop: 10,
      paddingHorizontal: 14,
      paddingVertical: 11,
      borderRadius: 14,
      borderWidth: 1,
      borderColor: colors.border,
      backgroundColor: colors.surface,
      flexDirection: 'row',
      alignItems: 'center',
      gap: 10,
    },
    optionText: {
      fontFamily: 'Manrope_700Bold',
      fontSize: 10,
      letterSpacing: 0.35,
      color: colors.text,
    },
    optionSubtitle: {
      marginTop: 2,
      fontFamily: 'Manrope_500Medium',
      fontSize: 9.5,
      lineHeight: 14,
      color: colors.textMuted,
    },
  });
}
