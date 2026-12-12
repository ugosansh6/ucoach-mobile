import { Ionicons } from '@expo/vector-icons';
import { useEffect, useMemo, useRef, useState } from 'react';
import { ActivityIndicator, Image, Modal, Pressable, SafeAreaView, ScrollView, StyleSheet, Text, View } from 'react-native';
import { useExerciseNamePreference } from '../../contexts/ExerciseNameContext';
import { useUgerodTheme } from '../../contexts/UgerodThemeContext';
import { getNextWorkoutSwapAlternative, getSwapExerciseMetadata } from '../../services/workoutService';
import { getExerciseById } from '../../services/exerciseService';
import { exerciseImageUri } from '../../utils/exerciseCatalogue';
import { exerciseNameEntry } from '../../utils/exerciseNames';
import { composerFreeSeriesPreviewExercise } from '../../utils/composerFreeSelection';
import { formatComposerDose } from '../../utils/composerPresentation';
import { workoutSwapChoices, workoutSwapUndo, workoutSwapBrowseChoices, workoutSwapBrowseDirections, workoutSwapBrowsePrefix } from '../../utils/workoutSwapChoices';
import ExerciseName from '../exercises/ExerciseName';
import ExerciseDetail from '../exercises/ExerciseDetail';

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
    recommended: 'Recommandés par le Coach', other: 'Autres alternatives compatibles', all: 'Tous',
    more: 'Afficher davantage d’exercices', moreError: 'Impossible de charger davantage d’alternatives.',
    noMore: 'Aucune autre alternative compatible.', choose: 'Choisir cet exercice',
    detail: 'Voir la fiche', back: 'Retour aux alternatives', detailError: 'Fiche indisponible.',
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
    recommended: 'Coach recommendations', other: 'Other compatible alternatives', all: 'All',
    more: 'Show more exercises', moreError: 'Could not load more alternatives.',
    noMore: 'No other compatible alternatives.', choose: 'Choose this exercise',
    detail: 'View exercise details', back: 'Back to alternatives', detailError: 'Exercise details unavailable.',
  },
};

function MovementThumbnail({ exercise, colors, styles }) {
  const uri = exerciseImageUri(exercise);
  const [unavailable, setUnavailable] = useState(null);
  return (
    <View style={styles.thumbnail} accessible={false}>
      {uri && unavailable !== uri
        ? <Image source={{ uri }} style={styles.image} resizeMode="cover" onError={() => setUnavailable(uri)} />
        : <Ionicons name="image-outline" size={23} color={colors.textMuted} />}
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
  const instanceId = exercise?.sessionExerciseId ?? exercise?.session_exercise_id;
  const recommended = workoutSwapChoices(availability, exerciseId);
  const undo = workoutSwapUndo(availability, exerciseId);
  const scope = String(instanceId ?? '') + ':' + String(exerciseId ?? '');
  const [browse, setBrowse] = useState({ scope: '', rows: [], exhausted: [], filter: 'all', attempted: false });
  const [moreLoading, setMoreLoading] = useState(false);
  const [moreError, setMoreError] = useState('');
  const [detail, setDetail] = useState(null);
  const request = useRef(0);
  const detailRequest = useRef(0);
  const moreLock = useRef(false);
  const context = useRef(null);
  context.current = { visible, scope, availability };
  const activeBrowse = browse.scope === scope && browse.availability === availability ? browse : { rows: [], exhausted: [], filter: 'all', attempted: false };
  const activeDetail = detail?.scope === scope && detail?.availability === availability ? detail : null;
  const choices = [...recommended, ...workoutSwapBrowseChoices(recommended, activeBrowse.rows)];
  const other = workoutSwapBrowseChoices(recommended, activeBrowse.rows, activeBrowse.filter);
  const directions = instanceId ? workoutSwapBrowseDirections(availability, exerciseId) : [];
  const remaining = instanceId ? workoutSwapBrowseDirections(availability, exerciseId, activeBrowse.exhausted, activeBrowse.filter) : [];
  const metadataKey = [...new Set([exerciseId, ...choices.map(choice => choice.exerciseId), undo?.exerciseId].filter(Boolean))].join('|');
  const [metadata, setMetadata] = useState({ key: '', rows: new Map() });
  const [retry, setRetry] = useState(0);

  useEffect(() => {
    request.current += 1;
    detailRequest.current += 1;
    moreLock.current = false;
    setBrowse({ scope, availability, rows: [], exhausted: [], filter: 'all', attempted: false });
    setDetail(null);
    setMoreError('');
    setMoreLoading(false);
    return () => { request.current += 1; detailRequest.current += 1; moreLock.current = false; };
  }, [scope, availability, visible]);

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
  const named = choice => Boolean(metadata.rows.get(choice.exerciseId) || exerciseNameEntry(choice.exerciseId));
  const namedChoices = choices.filter(named);
  const waiting = loading || !metadataReady;
  const conflict = availability?.exercise_id && availability.exercise_id !== exerciseId;
  const lookupError = availabilityError || (metadataReady && namedChoices.length !== choices.length);
  const errorMessage = error?.code === 'SWAP_CANDIDATE_CHANGED' ? copy.stale : error?.message ?? error;
  const disabled = busy || waiting || protectedTarget || Boolean(conflict) || Boolean(availabilityError);
  const sameContext = (snapshot) => context.current.visible && snapshot.scope === context.current.scope && snapshot.availability === context.current.availability;
  const closeDetail = () => { detailRequest.current += 1; setDetail(null); };
  const close = () => { if (!busy) { if (activeDetail) closeDetail(); else onClose(); } };

  function select(choice) {
    if (disabled || !choice) return;
    const valid = choice.undo ? undo?.exerciseId === choice.exerciseId
      : choices.some(row => row.exerciseId === choice.exerciseId && row.direction === choice.direction);
    if (!valid) return;
    closeDetail();
    onSelect(choice);
  }

  async function openDetail(id, choice = null) {
    if (!id || busy) return;
    const snapshot = context.current;
    const token = ++detailRequest.current;
    setDetail({ scope, availability, id, choice, row: null, error: false });
    try {
      const row = await getExerciseById(id);
      if (detailRequest.current === token && sameContext(snapshot)) {
        setDetail({ scope, availability, id, choice, row, error: !row });
      }
    } catch {
      if (detailRequest.current === token && sameContext(snapshot)) {
        setDetail({ scope, availability, id, choice, row: null, error: true });
      }
    }
  }

  async function loadMore() {
    if (disabled || moreLock.current || !remaining.length) return;
    const snapshot = context.current;
    const token = ++request.current;
    moreLock.current = true;
    setMoreLoading(true);
    setMoreError('');
    // One result per selected direction; the exclusion prefix travels with the exact choice.
    const results = await Promise.allSettled(remaining.map(direction => {
      const prefix = workoutSwapBrowsePrefix(availability, direction, activeBrowse.rows);
      return getNextWorkoutSwapAlternative({ sessionExerciseId: instanceId, currentExerciseId: exerciseId,
        direction, excludedExerciseIds: prefix });
    }));
    if (request.current !== token || !sameContext(snapshot)) return;
    moreLock.current = false;
    setMoreLoading(false);
    if (results.some(r => r.status === 'rejected' && r.reason?.code === 'SWAP_CANDIDATE_CHANGED')) {
      setMoreError(copy.stale);
      onRetry?.();
      return;
    }
    const rows = [...activeBrowse.rows];
    const exhausted = [...activeBrowse.exhausted];
    results.forEach((result, index) => {
      if (result.status !== 'fulfilled') return;
      if (result.value) rows.push(result.value); // retain cross-direction duplicates in the search prefix only
      else exhausted.push(remaining[index]);
    });
    setBrowse({ ...activeBrowse, scope, availability, rows, exhausted, attempted: true });
    if (results.some(r => r.status === 'rejected')) setMoreError(copy.moreError);
  }

  function previewDose(choice) {
    if (!choice?.prescription) return undefined;
    return formatComposerDose(composerFreeSeriesPreviewExercise(choice), availability?.block_key?.toUpperCase());
  }

  function renderOption(choice) {
    const row = metadata.rows.get(choice.exerciseId);
    const candidate = { ...row, id: choice.exerciseId, name: row?.display_name || row?.name || (choice.undo ? availability?.undo_exercise_name : undefined) };
    const prescription = previewDose(choice);
    return (
      <View key={choice.exerciseId + ':' + choice.direction + ':' + choice.undo} style={[styles.option, disabled && styles.disabled]}>
        <Pressable accessibilityRole="button" accessibilityLabel={copy.detail + ' ' + (candidate.name ?? candidate.id)}
          disabled={busy} onPress={() => openDetail(choice.exerciseId, choice)} style={({ pressed }) => [styles.detailRow, pressed && styles.pressed]}>
          <MovementThumbnail exercise={candidate} colors={colors} styles={styles} />
          <View style={styles.copy}>
            <ExerciseName exercise={candidate} />
            <View style={styles.difficulty}>
              <Ionicons name={choice.undo ? 'arrow-undo-outline' : choice.direction === 'harder' ? 'trending-up-outline' : choice.direction === 'easier' ? 'trending-down-outline' : 'remove-outline'} size={15} color={colors.textSecondary} />
              <Text style={styles.secondary}>{choice.undo ? copy.undo : copy[choice.direction]}</Text>
            </View>
            {prescription ? <Text style={styles.secondary}>{prescription}</Text> : null}
          </View>
          <Ionicons name="information-circle-outline" size={22} color={colors.textSecondary} />
        </Pressable>
        <Pressable accessibilityRole="button" disabled={disabled} onPress={() => select(choice)} style={({ pressed }) => [styles.select, pressed && styles.pressed]}>
          <Text style={styles.selectText}>{choice.undo ? copy.undo : copy.choose}</Text>
          <Ionicons name={choice.undo ? 'arrow-undo-outline' : 'arrow-forward-outline'} size={17} color={colors.secondaryAccent} />
        </Pressable>
      </View>
    );
  }

  const current = exercise ? { ...metadata.rows.get(exerciseId), ...exercise, id: exerciseId, imagePath: exerciseImageUri(exercise) ?? exerciseImageUri(metadata.rows.get(exerciseId)) } : null;
  const showOptions = !waiting && !protectedTarget && !availabilityError && !conflict;

  return (
    <Modal visible={visible} transparent animationType="slide" onRequestClose={close}>
      <SafeAreaView style={styles.modal}>
        <Pressable style={styles.backdrop} disabled={busy} onPress={close} accessible={false} />
        <View style={[styles.sheet, activeDetail && styles.hidden]} accessibilityViewIsModal>
          <View style={styles.handle} />
          <View style={styles.header}>
            <Text style={styles.title} accessibilityRole="header">{copy.title}</Text>
            <Pressable accessibilityRole="button" accessibilityLabel={copy.close} onPress={close} disabled={busy} style={styles.close}>
              <Ionicons name="close" size={22} color={colors.text} />
            </Pressable>
          </View>
          <ScrollView contentContainerStyle={styles.content} showsVerticalScrollIndicator={false}>
            {current ? (
              <View style={styles.current}>
                <Text style={styles.kicker}>{copy.current}</Text>
                <Pressable accessibilityRole="button" accessibilityLabel={copy.detail + ' ' + (current.name ?? exerciseId)}
                  disabled={busy || !exerciseId} onPress={() => openDetail(exerciseId)} style={styles.detailRow}>
                  <MovementThumbnail exercise={current} colors={colors} styles={styles} />
                  <View style={styles.copy}>
                    <ExerciseName exercise={current} />
                    {typeof exercise.prescription === 'string' && exercise.prescription ? <Text style={styles.secondary}>{exercise.prescription}</Text> : null}
                  </View>
                  <Ionicons name="information-circle-outline" size={22} color={colors.textSecondary} />
                </Pressable>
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
                <Pressable accessibilityRole="button" disabled={busy} onPress={() => { setRetry(n => n + 1); onRetry?.(); }} style={styles.retry}>
                  <Text style={styles.retryLabel}>{copy.retry}</Text>
                </Pressable>
              </View>
            ) : null}
            {showOptions && !busy && !lookupError && !choices.length && !undo ? <Text style={styles.message}>{copy.empty}</Text> : null}
            {showOptions ? (
              <>
                {timing && (namedChoices.length || undo) ? <Text style={styles.message}>{copy[timing]}</Text> : null}
                {recommended.some(named) ? <Text style={styles.sectionTitle}>{copy.recommended}</Text> : null}
                {recommended.filter(named).map(renderOption)}
                {directions.length ? <View style={styles.other}>
                  <Text style={styles.sectionTitle}>{copy.other}</Text>
                  <View style={styles.filters}>
                    {['all', ...directions].map(filter => <Pressable key={filter}
                      accessibilityRole="button" accessibilityState={{ selected: activeBrowse.filter === filter }}
                      disabled={busy || moreLoading} onPress={() => setBrowse({ ...activeBrowse, scope, availability, filter })}
                      style={[styles.filter, activeBrowse.filter === filter && styles.filterSelected]}>
                      <Text style={[styles.filterText, activeBrowse.filter === filter && styles.filterTextSelected]}>{copy[filter]}</Text>
                    </Pressable>)}
                  </View>
                  {other.filter(named).map(renderOption)}
                  {moreError ? <Text accessibilityLiveRegion="polite" style={styles.message}>{moreError}</Text> : null}
                  {moreLoading ? <View style={styles.status}><ActivityIndicator color={colors.accent}/><Text style={styles.message}>{copy.loading}</Text></View> : null}
                  {!moreLoading && remaining.length ? <Pressable accessibilityRole="button" disabled={disabled} onPress={loadMore} style={styles.more}>
                    <Text style={styles.selectText}>{moreError ? copy.retry : copy.more}</Text><Ionicons name="chevron-down" size={18} color={colors.secondaryAccent}/>
                  </Pressable> : null}
                  {!moreLoading && !remaining.length && !other.length && activeBrowse.attempted ? <Text style={styles.message}>{copy.noMore}</Text> : null}
                </View> : null}
                {undo ? renderOption(undo) : null}
              </>
            ) : null}
            {children}
          </ScrollView>
        </View>
        {activeDetail?.row ? <ExerciseDetail embedded exercise={activeDetail.row} colors={colors} isDark={isDark}
          context={activeDetail.choice && !activeDetail.choice.prescription ? 'catalogue' : 'player'}
          doseLabel={activeDetail.choice ? previewDose(activeDetail.choice) : exercise?.prescription}
          onClose={closeDetail} closeLabel={copy.back}
          onSelect={activeDetail.choice ? () => select(activeDetail.choice) : undefined}
          selectLabel={activeDetail.choice?.undo ? copy.undo : copy.choose} selectDisabled={disabled}
          selectHint={activeDetail.choice && timing ? copy[timing] : null} /> : null}
        {activeDetail && !activeDetail.row ? <View style={styles.detailLoading}>
          <Pressable accessibilityRole="button" onPress={closeDetail} style={styles.retry}><Text style={styles.retryLabel}>{copy.back}</Text></Pressable>
          {activeDetail.error ? <><Text style={styles.message}>{copy.detailError}</Text>
            <Pressable accessibilityRole="button" onPress={() => openDetail(activeDetail.id, activeDetail.choice)} style={styles.retry}><Text style={styles.retryLabel}>{copy.retry}</Text></Pressable></>
            : <ActivityIndicator color={colors.accent} />}
        </View> : null}
      </SafeAreaView>
    </Modal>
  );
}

function createStyles(colors, isDark) {
  return StyleSheet.create({
    modal: { flex: 1, justifyContent: 'flex-end' },
    backdrop: { ...StyleSheet.absoluteFillObject, backgroundColor: isDark ? 'rgba(0,0,0,0.72)' : 'rgba(23,26,21,0.42)' },
    sheet: { maxHeight: '90%', backgroundColor: colors.surface, borderTopLeftRadius: 24, borderTopRightRadius: 24,
      borderWidth: 1, borderColor: colors.border, paddingHorizontal: 16, paddingTop: 9 },
    hidden: { display: 'none' },
    handle: { width: 36, height: 4, borderRadius: 2, alignSelf: 'center', backgroundColor: colors.border, marginBottom: 5 },
    header: { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', gap: 12, marginBottom: 9 },
    title: { flex: 1, color: colors.text, fontSize: 20, fontFamily: 'Manrope_800ExtraBold' },
    close: { width: 44, height: 44, alignItems: 'center', justifyContent: 'center' },
    content: { paddingBottom: 24, gap: 10 },
    current: { backgroundColor: colors.accentSoft ?? colors.surfaceElevated, padding: 12, borderRadius: 14, gap: 7, marginBottom: 5 },
    kicker: { color: colors.textSecondary, fontSize: 11, letterSpacing: 0.6, fontFamily: 'Manrope_700Bold', textTransform: 'uppercase' },
    option: { borderWidth: 1, borderColor: colors.border, borderRadius: 14, backgroundColor: colors.surfaceElevated, paddingHorizontal: 10, paddingTop: 10 },
    detailRow: { flexDirection: 'row', alignItems: 'center', gap: 12 },
    thumbnail: { width: 64, height: 64, borderRadius: 10, backgroundColor: colors.background, alignItems: 'center', justifyContent: 'center', overflow: 'hidden' },
    image: { width: '100%', height: '100%' },
    copy: { flex: 1, minWidth: 0, gap: 3 },
    secondary: { color: colors.textSecondary, fontSize: 12, fontFamily: 'Manrope_600SemiBold' },
    difficulty: { flexDirection: 'row', alignItems: 'center', gap: 4 },
    select: { marginTop: 9, borderTopWidth: StyleSheet.hairlineWidth, borderTopColor: colors.border, minHeight: 44,
      flexDirection: 'row', alignItems: 'center', justifyContent: 'flex-end', gap: 7 },
    selectText: { color: colors.secondaryAccent, fontSize: 13, fontFamily: 'Manrope_700Bold' },
    sectionTitle: { color: colors.text, fontSize: 15, fontFamily: 'Manrope_700Bold', marginTop: 2 },
    other: { gap: 10, marginTop: 8 },
    filters: { flexDirection: 'row', flexWrap: 'wrap', gap: 6 },
    filter: { minHeight: 44, paddingHorizontal: 11, justifyContent: 'center', borderRadius: 22, borderWidth: 1, borderColor: colors.border },
    filterSelected: { backgroundColor: colors.accentSoft ?? colors.background, borderColor: colors.accent },
    filterText: { color: colors.textSecondary, fontFamily: 'Manrope_600SemiBold', fontSize: 12 },
    filterTextSelected: { color: colors.text },
    more: { minHeight: 44, flexDirection: 'row', justifyContent: 'center', alignItems: 'center', gap: 7 },
    detailLoading: { flex: 1, backgroundColor: colors.background, padding: 16, gap: 20, alignItems: 'center', justifyContent: 'center' },
    status: { flexDirection: 'row', alignItems: 'center', flexWrap: 'wrap', gap: 8 },
    message: { color: colors.textSecondary, fontSize: 13, fontFamily: 'Manrope_500Medium' },
    retry: { minHeight: 44, justifyContent: 'center', paddingHorizontal: 8 },
    retryLabel: { color: colors.text, fontSize: 13, fontFamily: 'Manrope_800ExtraBold' },
    pressed: { opacity: 0.76 },
    disabled: { opacity: 0.52 },
  });
}
