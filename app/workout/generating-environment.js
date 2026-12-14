import { Ionicons } from '@expo/vector-icons';
import { router } from 'expo-router';
import { StatusBar } from 'expo-status-bar';
import {
  ActivityIndicator,
  Pressable,
  SafeAreaView,
  StyleSheet,
  Text,
  View,
} from 'react-native';
import { useCallback, useEffect, useMemo, useRef, useState } from 'react';

import { spacing, typography } from '../../src/constants';
import { useUgerodTheme } from '../../src/contexts/UgerodThemeContext';
import { useWorkout } from '../../src/contexts/WorkoutContext';
import {
  discardUnstartedWorkoutSession,
  generateWorkoutSession,
} from '../../src/services/workoutGenerationService';
import { readDailyRegions } from '../../src/utils/composerPreferences';

function environmentLabel(code) {
  if (code === 'HOME') return 'MAISON';
  if (code === 'BOX') return 'BOX';
  if (code === 'GYM') return 'SALLE';
  if (code === 'OUTDOOR') return 'EXTÉRIEUR';
  return 'SÉANCE';
}

const OUTDOOR_PLACE_SURFACE = {
  ATHLETICS_TRACK: 'TRACK',
  BEACH: 'SAND',
  // Compatibilité avec les anciennes préparations où Pelouse était un lieu.
  GRASS_FIELD: 'GRASS',
};

function effectiveOutdoorSurface(preparation) {
  return (
    preparation?.surfaceCode ??
    OUTDOOR_PLACE_SURFACE[String(preparation?.outdoorPlaceCode ?? '').toUpperCase()] ??
    null
  );
}

export default function EnvironmentGeneratingScreen() {
  const { colors, isDark } = useUgerodTheme();
  const styles = useMemo(() => createStyles(colors), [colors]);
  const {
    preparation,
    workout,
    setGeneratedWorkout,
    setGeneratedWorkoutPreservingProgress,
  } = useWorkout();

  const environmentCode = String(preparation?.environmentCode ?? 'HOME')
    .trim()
    .toUpperCase();
  const label = environmentLabel(environmentCode);
  const resolvedOutdoorSurface = effectiveOutdoorSurface(preparation);
  const missingOutdoorContext =
    environmentCode === 'OUTDOOR' &&
    (!preparation?.outdoorPlaceCode || !resolvedOutdoorSurface);

  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [control, setControl] = useState(null);
  const launchedRef = useRef(false);
  const busyRef = useRef(false);

  const protectedSessionExerciseIds = useMemo(
    () =>
      (workout.exercises ?? [])
        .filter(
          (exercise) =>
            exercise.sessionExerciseId && exercise.status !== 'pending'
        )
        .map((exercise) => exercise.sessionExerciseId),
    [workout.exercises]
  );

  const applyGenerationResult = useCallback(
    (nextWorkout) => {
      if (nextWorkout?.controlStatus) {
        setControl(nextWorkout);
        return false;
      }

      const sameSession =
        Boolean(workout.sessionId) &&
        workout.sessionId === nextWorkout?.sessionId;
      const preserveProgress =
        sameSession &&
        [
          'resume_existing',
          'safety_adapted_existing',
          'safety_adapt_partial_recalc_required',
        ].includes(nextWorkout?.generationControlStatus);

      if (preserveProgress) {
        setGeneratedWorkoutPreservingProgress(nextWorkout);
      } else {
        setGeneratedWorkout(nextWorkout);
      }

      if (
        nextWorkout?.generationControlStatus ===
        'safety_adapt_partial_recalc_required'
      ) {
        setControl({
          controlStatus: 'SAFETY_ADAPT_PARTIAL_RECALC_REQUIRED',
          sessionId: nextWorkout.sessionId,
          safetyAdaptation: nextWorkout.safetyAdaptation,
        });
        return false;
      }

      router.replace('/workout/session');
      return true;
    },
    [
      setGeneratedWorkout,
      setGeneratedWorkoutPreservingProgress,
      workout.sessionId,
    ]
  );

  const generate = useCallback(
    async ({ forceRecalculateStarted = false } = {}) => {
      if (busyRef.current) return;

      if (missingOutdoorContext) {
        setError(
          'Le contexte extérieur est incomplet. Reviens au check-in pour préciser le lieu et, si nécessaire, le terrain.'
        );
        return;
      }

      busyRef.current = true;
      setBusy(true);
      setError('');
      setControl(null);

      try {
        const preparationForGeneration =
          environmentCode === 'OUTDOOR' && resolvedOutdoorSurface
            ? { ...preparation, surfaceCode: resolvedOutdoorSurface }
            : preparation;

        const nextWorkout = await generateWorkoutSession(preparationForGeneration, {
          forceRecalculateStarted,
          protectedSessionExerciseIds,
        });
        applyGenerationResult(nextWorkout);
      } catch (generationError) {
        setError(
          generationError?.message ??
            `Impossible de générer la séance ${label.toLowerCase()}.`
        );
      } finally {
        busyRef.current = false;
        setBusy(false);
      }
    },
    [
      applyGenerationResult,
      label,
      missingOutdoorContext,
      preparation,
      protectedSessionExerciseIds,
    ]
  );

  useEffect(() => {
    if (launchedRef.current) return;
    launchedRef.current = true;
    generate();
  }, [generate]);

  async function replaceExisting() {
    if (
      busyRef.current ||
      control?.environmentControlStatus !== 'EXISTING_GENERATED_SESSION_CONFLICT' ||
      control?.existingSessionStarted ||
      !control?.sessionId
    ) {
      return;
    }

    busyRef.current = true;
    setBusy(true);
    setError('');

    try {
      const multizone = readDailyRegions(preparation).length > 1;
      if (!multizone) await discardUnstartedWorkoutSession(control.sessionId);
      setControl(null);
      const nextWorkout = await generateWorkoutSession(preparation, {
        replaceSessionId: multizone ? control.sessionId : null,
        protectedSessionExerciseIds,
      });
      applyGenerationResult(nextWorkout);
    } catch (replaceError) {
      setControl(null);
      setError(
        replaceError?.message ??
          'Impossible de remplacer la séance précédente.'
      );
    } finally {
      busyRef.current = false;
      setBusy(false);
    }
  }

  const controlStatus = String(control?.controlStatus ?? '').toUpperCase();
  const canReplaceExisting =
    control?.environmentControlStatus === 'EXISTING_GENERATED_SESSION_CONFLICT' &&
    !control?.existingSessionStarted &&
    Boolean(control?.sessionId);
  const canForceRecalculate =
    !control?.environmentControlStatus &&
    ['STARTED_SESSION_CONFIRM_REQUIRED', 'SAFETY_ADAPT_PARTIAL_RECALC_REQUIRED'].includes(
      controlStatus
    );

  const controlCopy = useMemo(() => {
    if (canReplaceExisting) {
      return {
        eyebrow: 'SÉANCE EXISTANTE',
        title: 'UNE SÉANCE EST DÉJÀ PRÊTE.',
        body:
          'Elle n’a pas encore démarré. Tu peux la reprendre, revenir au check-in ou la remplacer explicitement.',
      };
    }

    if (controlStatus === 'RECALC_LIMIT_REACHED') {
      return {
        eyebrow: 'SÉANCE EN COURS',
        title: '3 RECALCULS UTILISÉS.',
        body:
          'Les recalculs volontaires avant le début sont épuisés. Les adaptations nécessaires pour une nouvelle gêne ou un matériel devenu indisponible restent protégées par le Coach.',
      };
    }

    if (controlStatus === 'SAFETY_ADAPT_PARTIAL_RECALC_REQUIRED') {
      return {
        eyebrow: 'ADAPTATION DE SÉCURITÉ',
        title: 'ADAPTATION INCOMPLÈTE.',
        body:
          'UGEROD a sécurisé ce qu’il pouvait sans effacer ta progression. Certains exercices restants n’ont pas de remplacement suffisamment sûr.',
      };
    }

    return {
      eyebrow: 'SÉANCE EN COURS',
      title: 'UNE SÉANCE A DÉJÀ COMMENCÉ.',
      body: canForceRecalculate
        ? 'Tu peux la reprendre. Un recalcul complet reste possible, mais il effacera la progression enregistrée sur cette séance.'
        : 'UGEROD protège cette séance : reprends-la ou retourne au check-in.',
    };
  }, [canForceRecalculate, canReplaceExisting, controlStatus]);

  function renderControl() {
    return (
      <>
        <View style={styles.iconShell}>
          <Ionicons name="git-compare-outline" size={30} color={colors.accent} />
        </View>
        <Text style={styles.eyebrow}>{controlCopy.eyebrow}</Text>
        <Text style={styles.title}>{controlCopy.title}</Text>
        <Text style={styles.body}>{controlCopy.body}</Text>

        <Pressable
          onPress={() => router.replace('/workout/session')}
          style={({ pressed }) => [styles.primaryButton, pressed && styles.pressed]}
        >
          <Text style={styles.primaryButtonText}>REPRENDRE LA SÉANCE</Text>
          <Ionicons name="arrow-forward" size={19} color={colors.textOnAccent} />
        </Pressable>

        {canReplaceExisting ? (
          <Pressable
            disabled={busy}
            onPress={replaceExisting}
            style={({ pressed }) => [
              styles.dangerButton,
              busy && styles.disabled,
              pressed && styles.pressed,
            ]}
          >
            <Ionicons name="refresh-outline" size={18} color={colors.secondaryAccent} />
            <Text style={styles.dangerButtonText}>GÉNÉRER UNE NOUVELLE SÉANCE</Text>
          </Pressable>
        ) : null}

        {canForceRecalculate ? (
          <Pressable
            disabled={busy}
            onPress={() => generate({ forceRecalculateStarted: true })}
            style={({ pressed }) => [
              styles.dangerButton,
              busy && styles.disabled,
              pressed && styles.pressed,
            ]}
          >
            <Ionicons name="refresh-outline" size={18} color={colors.secondaryAccent} />
            <Text style={styles.dangerButtonText}>TOUT RECALCULER</Text>
          </Pressable>
        ) : null}

        <Pressable
          onPress={() => router.replace('/workout/preparation')}
          style={({ pressed }) => [styles.secondaryButton, pressed && styles.pressed]}
        >
          <Text style={styles.secondaryButtonText}>RETOUR AU CHECK-IN</Text>
        </Pressable>
      </>
    );
  }

  function renderError() {
    return (
      <>
        <View style={[styles.iconShell, styles.errorIconShell]}>
          <Ionicons name="alert-circle-outline" size={30} color={colors.secondaryAccent} />
        </View>
        <Text style={styles.eyebrow}>GÉNÉRATION {label}</Text>
        <Text style={styles.title}>IMPOSSIBLE DE CONTINUER.</Text>
        <Text style={styles.body}>{error}</Text>

        {!missingOutdoorContext ? (
          <Pressable
            onPress={() => generate()}
            disabled={busy}
            style={({ pressed }) => [
              styles.primaryButton,
              busy && styles.disabled,
              pressed && styles.pressed,
            ]}
          >
            <Text style={styles.primaryButtonText}>RÉESSAYER</Text>
            <Ionicons name="refresh-outline" size={19} color={colors.textOnAccent} />
          </Pressable>
        ) : null}

        <Pressable
          onPress={() => router.replace('/workout/preparation')}
          style={({ pressed }) => [styles.secondaryButton, pressed && styles.pressed]}
        >
          <Text style={styles.secondaryButtonText}>RETOUR AU CHECK-IN</Text>
        </Pressable>
      </>
    );
  }

  function renderLoading() {
    return (
      <>
        <View style={styles.loaderShell}>
          <ActivityIndicator size="large" color={colors.accent} />
        </View>
        <Text style={styles.eyebrow}>UGEROD PRÉPARE TA SÉANCE</Text>
        <Text style={styles.title}>TA SÉANCE PREND FORME.</Text>
        <Text style={styles.body}>
          Le Coach vérifie ton contexte, tes garde-fous, ton matériel et la logique de ton programme.
        </Text>
        <View style={styles.progressHint}>
          <View style={styles.progressDot} />
          <Text style={styles.progressText}>GÉNÉRATION {label}</Text>
        </View>
      </>
    );
  }

  return (
    <SafeAreaView style={styles.screen}>
      <StatusBar style={isDark ? 'light' : 'dark'} />
      <View style={styles.center}>
        {control ? renderControl() : error ? renderError() : renderLoading()}
      </View>
    </SafeAreaView>
  );
}

function createStyles(colors) {
  return StyleSheet.create({
    screen: {
      flex: 1,
      backgroundColor: colors.background,
    },
    center: {
      flex: 1,
      alignItems: 'center',
      justifyContent: 'center',
      paddingHorizontal: spacing.xl,
      paddingBottom: 28,
    },
    iconShell: {
      width: 64,
      height: 64,
      borderRadius: 22,
      alignItems: 'center',
      justifyContent: 'center',
      backgroundColor: colors.accentSoft,
      borderWidth: 1,
      borderColor: colors.border,
    },
    errorIconShell: {
      backgroundColor: colors.secondaryAccentSoft,
    },
    loaderShell: {
      width: 76,
      height: 76,
      borderRadius: 26,
      alignItems: 'center',
      justifyContent: 'center',
      backgroundColor: colors.surface,
      borderWidth: 1,
      borderColor: colors.border,
    },
    eyebrow: {
      marginTop: 20,
      fontFamily: 'Oswald_600SemiBold',
      fontSize: 10,
      letterSpacing: 1.15,
      color: colors.accent,
      textAlign: 'center',
    },
    title: {
      ...typography.display,
      marginTop: 7,
      maxWidth: 390,
      fontSize: 34,
      lineHeight: 37,
      letterSpacing: 1.35,
      color: colors.text,
      textAlign: 'center',
    },
    body: {
      marginTop: 11,
      maxWidth: 430,
      fontFamily: 'Oswald_400Regular',
      fontSize: 12,
      lineHeight: 18,
      color: colors.textSecondary,
      textAlign: 'center',
    },
    progressHint: {
      marginTop: 22,
      minHeight: 36,
      paddingHorizontal: 13,
      borderRadius: 18,
      flexDirection: 'row',
      alignItems: 'center',
      gap: 8,
      backgroundColor: colors.surface,
      borderWidth: 1,
      borderColor: colors.border,
    },
    progressDot: {
      width: 7,
      height: 7,
      borderRadius: 4,
      backgroundColor: colors.accent,
    },
    progressText: {
      fontFamily: 'Oswald_600SemiBold',
      fontSize: 9,
      letterSpacing: 0.7,
      color: colors.textSecondary,
    },
    primaryButton: {
      marginTop: 24,
      minHeight: 52,
      minWidth: 250,
      paddingHorizontal: 20,
      borderRadius: 14,
      backgroundColor: colors.accent,
      flexDirection: 'row',
      alignItems: 'center',
      justifyContent: 'center',
      gap: 8,
    },
    primaryButtonText: {
      fontFamily: 'Oswald_700Bold',
      fontSize: 10,
      letterSpacing: 0.75,
      color: colors.textOnAccent,
    },
    dangerButton: {
      marginTop: 10,
      minHeight: 48,
      minWidth: 250,
      paddingHorizontal: 18,
      borderRadius: 13,
      borderWidth: 1,
      borderColor: colors.secondaryAccent,
      backgroundColor: colors.secondaryAccentSoft,
      flexDirection: 'row',
      alignItems: 'center',
      justifyContent: 'center',
      gap: 8,
    },
    dangerButtonText: {
      fontFamily: 'Oswald_700Bold',
      fontSize: 9,
      letterSpacing: 0.6,
      color: colors.secondaryAccent,
    },
    secondaryButton: {
      marginTop: 9,
      minHeight: 44,
      paddingHorizontal: 18,
      alignItems: 'center',
      justifyContent: 'center',
    },
    secondaryButtonText: {
      fontFamily: 'Oswald_600SemiBold',
      fontSize: 10,
      letterSpacing: 0.6,
      color: colors.textMuted,
    },
    disabled: { opacity: 0.45 },
    pressed: { opacity: 0.7 },
  });
}
