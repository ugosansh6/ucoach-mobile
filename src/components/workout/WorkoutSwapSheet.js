import { Ionicons } from '@expo/vector-icons';
import { useEffect, useMemo, useState } from 'react';
import { ActivityIndicator, Image, Modal, Pressable, SafeAreaView, ScrollView, StyleSheet, Text, View } from 'react-native';
import { useExerciseNamePreference } from '../../contexts/ExerciseNameContext';
import { useUgerodTheme } from '../../contexts/UgerodThemeContext';
import { getSwapExerciseMetadata } from '../../services/workoutService';
import { exerciseImageUri } from '../../utils/exerciseCatalogue';
import { exerciseNameEntry } from '../../utils/exerciseNames';
import { workoutSwapChoices, workoutSwapUndo } from '../../utils/workoutSwapChoices';
import ExerciseName from '../exercises/ExerciseName';

const COPY = {
  fr: {
    title: 'Remplacer l’exercice', current: 'Exercice actuel', close: 'Fermer', retry: 'Réessayer',
    equivalent: 'Équivalent', easier: 'Plus facile', harder: 'Plus difficile', undo: 'Revenir au précédent',
    loading: 'Recherche des alternatives…', applying: 'Remplacement en cours…',
    stale: 'Cette alternative n’est plus disponible. Choisis parmi les options actualisées.',
    empty: 'Aucune alternative compatible pour cet exercice.', error: 'Impossible de charger les alternatives.',
    conflict: 'La séance a changé. Recharge-la pour adapter cet exercice.',
    protected: 'Cet exercice est protégé pour conserver ton réalisé.',
    round: 'Le changement prendra effet au prochain tour.', step: 'Le changement prendra effet à la prochaine étape.',
    visit: 'Le changement prendra effet au prochain passage.',
  },
  en: {
    title: 'Replace exercise', current: 'Current exercise', close: 'Close', retry: 'Try again',
    equivalent: 'Equivalent', easier: 'Easier', harder: 'Harder', undo: 'Restore previous exercise',
    loading: 'Finding alternatives…', applying: 'Replacing exercise…',
    stale: 'This alternative is no longer available. Choose from the updated options.',
    empty: 'No compatible alternatives for this exercise.', error: 'Could not load alternatives.',
    conflict: 'The session has changed. Reload it to adapt this exercise.',
    protected: 'This exercise is protected to keep your recorded work.',
    round: 'The change takes effect next round.', step: 'The change takes effect next step.',
    visit: 'The change takes effect the next time this exercise comes up.',
  },
};

function MovementThumbnail({ exercise, colors, styles }) {
  const uri = exerciseImageUri(exercise);
  const [unavailable, setUnavailable] = useState(null);
  return (
    <View style={styles.thumbnail} accessible={false}>
      {uri && unavailable !== uri
        ? <Image source={{ uri }} style={styles.image} resizeMode="cover" onError={() => setUnavailable(uri)} />
        : <Ionicons name="fitness-outline" size={17} color={colors.textMuted} />}
    </View>
  );
}

export default function WorkoutSwapSheet({
  visible, exercise, availability, loading, availabilityError, error, busy, protectedTarget, timing,
  onClose, onRetry, onSelect, children,
}) {
  const { colors, isDark } = useUgerodTheme();
  const { mode } = useExerciseNamePreference();
  const copy = COPY[mode === 'en' ? 'en' : 'fr'];
  const styles = useMemo(() => createStyles(colors, isDark), [colors, isDark]);
  const exerciseId = exercise?.exerciseId ?? exercise?.exercise_id ?? exercise?.id;
  const choices = workoutSwapChoices(availability, exerciseId);
  const undo = workoutSwapUndo(availability, exerciseId);
  const metadataKey = [...choices.map(choice => choice.exerciseId), undo?.exerciseId].filter(Boolean).join('|');
  const [metadata, setMetadata] = useState({ key: '', rows: new Map() });
  const [retry, setRetry] = useState(0);

  useEffect(() => {
    if (!visible || !metadataKey) return undefined;
    let active = true;
    getSwapExerciseMetadata(metadataKey.split('|')).then(rows => {
      if (active) setMetadata({ key: metadataKey, rows });
    }).catch(() => {
      if (active) setMetadata({ key: metadataKey, rows: new Map() });
    });
    return () => { active = false; };
  }, [metadataKey, retry, visible]);

  const metadataReady = !metadataKey || metadata.key === metadataKey;
  const namedChoices = choices.filter(choice => metadata.rows.get(choice.exerciseId) || exerciseNameEntry(choice.exerciseId));
  const waiting = loading || !metadataReady;
  const conflict = availability?.exercise_id && availability.exercise_id !== exerciseId;
  const lookupError = availabilityError || (metadataReady && namedChoices.length !== choices.length);
  const errorMessage = error?.code === 'SWAP_CANDIDATE_CHANGED' ? copy.stale : error?.message ?? error;
  const close = () => { if (!busy) onClose(); };

  function renderOption(choice) {
    const row = metadata.rows.get(choice.exerciseId);
    const candidate = { ...row, id: choice.exerciseId, name: row?.display_name || row?.name || availability?.undo_exercise_name };
    return (
      <Pressable key={`${choice.exerciseId}:${choice.undo}`} accessibilityRole="button"
        disabled={busy || waiting || protectedTarget} onPress={() => onSelect(choice)}
        style={({ pressed }) => [styles.option, pressed && styles.pressed, busy && styles.disabled]}>
        <MovementThumbnail exercise={candidate} colors={colors} styles={styles} />
        <View style={styles.copy}>
          <ExerciseName exercise={candidate} />
          <Text style={styles.secondary}>{choice.undo ? copy.undo : copy[choice.direction]}</Text>
        </View>
        <Ionicons name={choice.undo ? 'arrow-undo-outline' : 'chevron-forward'} size={18} color={colors.secondaryAccent} />
      </Pressable>
    );
  }

  return (
    <Modal visible={visible} transparent animationType="slide" onRequestClose={close}>
      <SafeAreaView style={styles.modal}>
        <Pressable style={styles.backdrop} disabled={busy} onPress={close} accessible={false} />
        <View style={styles.sheet} accessibilityViewIsModal>
          <View style={styles.header}>
            <Text style={styles.title} accessibilityRole="header">{copy.title}</Text>
            <Pressable accessibilityRole="button" accessibilityLabel={copy.close} onPress={close} disabled={busy} style={styles.close}>
              <Ionicons name="close" size={22} color={colors.text} />
            </Pressable>
          </View>
          <ScrollView contentContainerStyle={styles.content}>
            {exercise ? (
              <View style={styles.current}>
                <MovementThumbnail exercise={exercise} colors={colors} styles={styles} />
                <View style={styles.copy}>
                  <Text style={styles.secondary}>{copy.current}</Text>
                  <ExerciseName exercise={exercise} />
                  {exercise.prescription ? <Text style={styles.secondary}>{exercise.prescription}</Text> : null}
                </View>
              </View>
            ) : null}
            {errorMessage ? <Text accessibilityLiveRegion="polite" style={styles.message}>{errorMessage}</Text> : null}
            {busy || waiting ? (
              <View style={styles.status} accessibilityLiveRegion="polite">
                <ActivityIndicator color={colors.accent} />
                <Text style={styles.message}>{busy ? copy.applying : copy.loading}</Text>
              </View>
            ) : null}
            {!waiting && protectedTarget ? <Text style={styles.message}>{copy.protected}</Text> : null}
            {!waiting && !protectedTarget && conflict ? <Text style={styles.message}>{copy.conflict}</Text> : null}
            {!waiting && !protectedTarget && lookupError ? (
              <View style={styles.status}>
                <Text style={styles.message}>{copy.error}</Text>
                <Pressable accessibilityRole="button" disabled={busy} onPress={() => {
                  setRetry(count => count + 1);
                  onRetry?.();
                }} style={styles.retry}>
                  <Text style={styles.retryLabel}>{copy.retry}</Text>
                </Pressable>
              </View>
            ) : null}
            {!busy && !waiting && !conflict && !lookupError && !protectedTarget && !choices.length && !undo ? (
              <Text style={styles.message}>{copy.empty}</Text>
            ) : null}
            {!waiting && !protectedTarget && !availabilityError && !conflict ? (
              <>
                {timing && (namedChoices.length || undo) ? <Text style={styles.message}>{copy[timing]}</Text> : null}
                {namedChoices.map(renderOption)}
                {undo ? renderOption(undo) : null}
              </>
            ) : null}
            {children}
          </ScrollView>
        </View>
      </SafeAreaView>
    </Modal>
  );
}

function createStyles(colors, isDark) {
  return StyleSheet.create({
    modal: { flex: 1, justifyContent: 'flex-end' },
    backdrop: { ...StyleSheet.absoluteFillObject, backgroundColor: isDark ? 'rgba(0,0,0,0.72)' : 'rgba(23,26,21,0.42)' },
    sheet: { maxHeight: '90%', backgroundColor: colors.surface, borderTopLeftRadius: 22, borderTopRightRadius: 22,
      borderWidth: 1, borderColor: colors.border, paddingHorizontal: 16, paddingTop: 8 },
    header: { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', gap: 12 },
    title: { flex: 1, color: colors.text, fontSize: 20, fontFamily: 'Manrope_800ExtraBold' },
    close: { width: 44, height: 44, alignItems: 'center', justifyContent: 'center' },
    content: { paddingBottom: 22, gap: 8 },
    current: { flexDirection: 'row', alignItems: 'center', gap: 12, paddingVertical: 8, marginBottom: 4 },
    option: { minHeight: 60, borderWidth: 1, borderColor: colors.border, borderRadius: 13,
      backgroundColor: colors.surfaceElevated, padding: 8, gap: 12, alignItems: 'center', flexDirection: 'row' },
    thumbnail: { width: 40, height: 40, borderRadius: 9, backgroundColor: colors.background,
      alignItems: 'center', justifyContent: 'center', overflow: 'hidden' },
    image: { width: '100%', height: '100%' },
    copy: { flex: 1, minWidth: 0, gap: 2 },
    secondary: { color: colors.textSecondary, fontSize: 12, fontFamily: 'Manrope_600SemiBold' },
    status: { flexDirection: 'row', alignItems: 'center', flexWrap: 'wrap', gap: 8 },
    message: { color: colors.textSecondary, fontSize: 13, fontFamily: 'Manrope_500Medium' },
    retry: { minHeight: 44, justifyContent: 'center', paddingHorizontal: 8 },
    retryLabel: { color: colors.text, fontSize: 13, fontFamily: 'Manrope_800ExtraBold' },
    pressed: { opacity: 0.76 },
    disabled: { opacity: 0.52 },
  });
}
