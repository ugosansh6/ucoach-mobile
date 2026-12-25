import PlayerExerciseArtwork from '../exercises/PlayerExerciseArtwork';
import ExerciseName from '../exercises/ExerciseName';
import React, { useEffect, useMemo, useRef, useState } from 'react';
import { Alert, StyleSheet, Text, TextInput, View } from 'react-native';
import { useUgerodTheme } from '../../contexts/UgerodThemeContext';
import { fontFamilies } from '../../constants/typography';
import { skillElapsed, skillExecutionUnits, skillExecutionUpdates, confirmedSeriesLoad, usesMachineAssistance, machineAssistanceLabel } from '../../utils/composerSkillExecution';
import { prescriptionLoadUnit } from '../../utils/composerPresentation';
import { prescriptionScopeSuffix } from '../../utils/prescriptionDisplay';
import EnvironmentSwapOverlay from './EnvironmentSwapOverlay';
import { PlayerAction, PlayerCounters, PlayerDescription, PlayerDescriptionAction, PlayerPrescription, PlayerRecovery } from './PlayerControls';

export default function ComposerSkillPlayer({ exercises, runtime, onRuntimeChange, onComplete, onActiveExerciseChange, executionEnabled, blockType = 'skill', blockSets = null, blockRestSeconds = null, allowSwap = false }) {
  const { colors } = useUgerodTheme();
  const [now, setNow] = useState(Date.now());
  const [detailKey, setDetailKey] = useState(null);
  const plan = useMemo(() => { try { return { units: skillExecutionUnits(exercises, { sets: blockSets, restSeconds: blockRestSeconds, rounds: blockType === 'warmup' }) }; } catch (error) { return { error: error.message, units: [] }; } }, [exercises, blockSets, blockRestSeconds, blockType]);
  const state = { index: 0, results: {}, elapsedSeconds: 0, runningSince: null, restUntil: null, ...(runtime ?? {}) };
  const unit = plan.units[state.index ?? 0];
  const loadUnit = prescriptionLoadUnit(unit?.exercise?.prescriptionJson?.load_scope);
  const tracking = unit?.exercise.trackingModes ?? unit?.exercise.prescriptionJson?.tracking_modes ?? [];
  const machineAssist = usesMachineAssistance(unit?.exercise);
  const assistanceTarget = machineAssist ? machineAssistanceLabel(unit?.exercise?.prescriptionJson?.assistance_kg) : null;
  const optionalDistance = Boolean(unit?.seconds && tracking.includes('distance'));
  const confirmation = useRef(null);
  const completion = useRef(false);
  const elapsed = unit?.seconds ? Math.min(unit.seconds, skillElapsed(state, now)) : skillElapsed(state, now);
  const resting = state.restUntil && now < state.restUntil;
  const consultation = useRef(null);
  const latest = useRef(null);
  latest.current = { state, onRuntimeChange, exerciseKey: unit?.key, executionEnabled };
  useEffect(() => {
    const timer = setInterval(() => setNow(Date.now()), 250);
    return () => clearInterval(timer);
  }, []);
  useEffect(() => {
    if (unit) onActiveExerciseChange?.(unit.exercise, exercises.findIndex((e) => e.sessionExerciseId === unit.sessionExerciseId));
  }, [unit?.key, onActiveExerciseChange]);
  function change(patch) { onRuntimeChange({ ...state, ...patch }); }
  useEffect(() => {
    if (unit?.seconds && state.runningSince && elapsed >= unit.seconds) {
      change({ elapsedSeconds: unit.seconds, runningSince: null });
    }
  }, [unit?.key, unit?.seconds, state.runningSince, elapsed >= (unit?.seconds ?? Infinity)]);
  useEffect(() => {
    const started = consultation.current;
    if (!executionEnabled || !started || detailKey !== unit?.key || state.runningSince !== started) return;
    const timer = setTimeout(() => {
      const observed = latest.current;
      if (!observed.executionEnabled || observed.exerciseKey !== detailKey || observed.state.runningSince !== started) return;
      const elapsedSeconds = Math.min(unit.seconds, skillElapsed(observed.state));
      if (elapsedSeconds < unit.seconds) {
        observed.onRuntimeChange({ ...observed.state, elapsedSeconds, runningSince: null });
      }
    }, 5000);
    return () => clearTimeout(timer);
  }, [detailKey, executionEnabled, state.runningSince, unit?.key, unit?.seconds]);

  function confirm() {
    if (!executionEnabled || !unit || completion.current || confirmation.current === unit.key || (state.restUntil && Date.now() < state.restUntil)) return;
    const parse = (value) => value == null || String(value).trim() === '' ? null : Number(String(value).replace(',', '.'));
    const actual = parse(state.actual ?? (unit.reps || unit.distance || unit.count || (unit.test ? '' : Math.floor(Math.min(unit.seconds ?? Infinity, skillElapsed(state))))));
    const load = parse(state.load);
    const measuredDistance = optionalDistance ? parse(state.measuredDistance) : null;
    if (actual == null || !Number.isFinite(actual) || actual <= 0 || ((unit.count || unit.reps) && !Number.isInteger(actual))
      || (load != null && (!Number.isFinite(load) || load < 0))
      || (measuredDistance != null && (!Number.isFinite(measuredDistance) || measuredDistance < 0))) {
      Alert.alert('Résultat manquant', 'Indique le réalisé avant de confirmer.'); return;
    }
    const row = { reps: unit.reps ? actual : null, duration_seconds: unit.seconds ? actual : null,
      distance_meters: unit.distance ? actual : measuredDistance, ...confirmedSeriesLoad(unit, load), rest_shortened_before_set: state.restShortened === true,
      ...(unit.count?{count_actual:actual,count_unit:unit.countUnit}:{}),
      ...(unit.tempoDown||unit.tempoPause?{tempo:[unit.tempoDown?'descente '+unit.tempoDown+' s':null,unit.tempoPause?'pause '+unit.tempoPause+' s':null].filter(Boolean).join(' · ')}:{}),
      ...(unit.test ? { score: actual, test_metric: unit.metric } : {}) };
    confirmation.current = unit.key;
    const results = { ...state.results, [unit.key]: row };
    const index = state.index + 1;
    const nextUnit=plan.units[index];
    // Series recovery follows the same contract as the estimate: no automatic
    // final-set rest before a different movement, except an explicit transition.
    const restSeconds=!nextUnit?0:(blockType==='warmup'||nextUnit.sessionExerciseId===unit.sessionExerciseId)
      ? Math.max(0,Number(unit.restSeconds)||0)
      : Math.max(0,Number(unit.exercise?.prescriptionJson?.rest_between_exercises_seconds)||0);
    const next = { index, results, round: plan.units[index]?.setIndex ?? unit.setIndex, elapsedSeconds: 0, runningSince: null, actual: null, load: '', measuredDistance: '', restShortened: false,
      restUntil: restSeconds > 0 ? Date.now() + restSeconds * 1000 : null };
    onRuntimeChange(next);
    if (index >= plan.units.length) finish(results, true);
  }
  async function finish(results, finished) {
    if (!executionEnabled || completion.current) return;
    completion.current = true;
    try { await onComplete(skillExecutionUpdates(exercises, plan.units, results, finished, blockType)); }
    finally { completion.current = false; }
  }
  const box = styles.block;
  const text = [styles.text, { color: colors.text }];
  const inputStyle = [styles.input, text, { borderColor: colors.border, backgroundColor: colors.surface }];
  if (plan.error) return <View style={box}><Text style={text}>{plan.error} Reviens à la préparation pour vérifier la séance.</Text></View>;
  if (!unit) return <View style={box}><PlayerAction label="Continuer" tone="confirm" onPress={() => finish(state.results ?? {}, true)} disabled={!executionEnabled} /></View>;
  const repScope = unit.alternating ? ' au total'
    : prescriptionScopeSuffix(unit.exercise.prescriptionJson, 'reps');
  const timeScope = prescriptionScopeSuffix(unit.exercise.prescriptionJson, 'duration');
  const distanceScope = prescriptionScopeSuffix(unit.exercise.prescriptionJson, 'distance');
  const exerciseIndex = exercises.findIndex((exercise) => exercise.sessionExerciseId === unit.sessionExerciseId);
  const details = detailKey === unit.key;
  function toggleDetails() {
    // Only the explicit opening during an ordinary Skill hold opts into this
    // pause. The existing clock state and manual resume handle the interruption.
    consultation.current = !details && blockType === 'skill' && unit.seconds && !unit.test && !resting
      ? state.runningSince : null;
    setDetailKey(details ? null : unit.key);
  }
  const seriesLabel = blockType === 'warmup' ? 'Tour' : unit.test ? 'Tentative' : 'Série';
  const stop = <PlayerAction label="Arrêter ce bloc" onPress={() => Alert.alert('Terminer ce bloc ?', 'Seules les séries confirmées seront enregistrées.', [{ text: 'Continuer', style: 'cancel' }, { text: 'Arrêter', onPress: () => finish(state.results ?? {}, false) }])} disabled={!executionEnabled} />;

  if (resting) return <View style={box}>
    <PlayerRecovery seconds={Math.ceil((state.restUntil - now) / 1000)} nextExercise={unit.exercise}
      nextLabel={`À suivre · ${seriesLabel.toLowerCase()} ${unit.setIndex}/${unit.sets}${unit.side ? ` · côté ${unit.side === 'left' ? 'gauche' : 'droit'}` : ''}`}
      onShorten={() => change({ restUntil: null, restShortened: true })} disabled={!executionEnabled} />
    <PlayerDescriptionAction expanded={details} onPress={toggleDetails} />
    {details ? <PlayerDescription exercise={unit.exercise} /> : null}
    {stop}
  </View>;

  return <View style={box}>
    <PlayerCounters exercise={exerciseIndex >= 0 ? `${exerciseIndex + 1}/${exercises.length}` : null} series={`${unit.setIndex}/${unit.sets}`} seriesLabel={seriesLabel} side={unit.side} />
    <ExerciseName style={[styles.name, { color: colors.text }]} exercise={unit.exercise}/>
    <PlayerExerciseArtwork exercise={unit.exercise}/>
    <PlayerPrescription>{unit.test ? 'Renseigne ton résultat' : unit.reps ? `${unit.reps} répétitions${repScope}` : unit.seconds ? `${unit.seconds} secondes${timeScope}` : unit.count ? `${unit.count} ${unit.countUnit}${unit.exercise.prescriptionJson?.count_semantics==='total'?' au total':''}` : `${unit.distance} mètres${distanceScope}`}</PlayerPrescription>
    <View style={styles.actions}>
      <PlayerDescriptionAction expanded={details} onPress={toggleDetails} />
      {allowSwap ? <EnvironmentSwapOverlay variant="inline" targetExercise={unit.exercise} allowSkipBlock={false} actionLabel="Remplacer" /> : null}
    </View>
    {details ? <PlayerDescription exercise={unit.exercise} /> : null}
    {unit.alternating?<Text style={text}>Alterne les côtés pendant la série · quantité totale affichée.</Text>:null}
    {unit.directionInstruction?<Text style={text}>{unit.directionInstruction}</Text>:null}
    {unit.movementInstruction?<Text style={text}>{unit.movementInstruction}</Text>:null}
    {unit.instruction?<Text style={text}>{unit.instruction}</Text>:null}
    {unit.tempoDown||unit.tempoPause?<Text style={text}>{unit.tempoDown?'Descente '+unit.tempoDown+' s. ':''}{unit.tempoPause?'Pause '+unit.tempoPause+' s.':''}</Text>:null}
    {unit.rangeMin != null && unit.rangeMax != null ? <Text style={text}>Fourchette : {unit.rangeMin}–{unit.rangeMax}</Text> : null}
    {assistanceTarget ? <Text style={[styles.secondary, { color: colors.textSecondary }]}>Repère pour cette séance · {assistanceTarget}</Text> : null}
      {unit.seconds ? <>
        <View style={[styles.timer, { borderColor: state.runningSince ? colors.secondaryAccent : colors.accent }]}>
          <Text style={text}>{elapsed >= unit.seconds ? 'Maintien terminé' : state.runningSince ? 'Maintien' : elapsed ? 'En pause' : 'Prêt'}</Text>
          <Text accessibilityRole="timer" style={[styles.time, { color: colors.text }]}>{Math.floor(elapsed)} / {unit.seconds} s</Text>
        </View>
        <PlayerAction tone={state.runningSince ? 'secondary' : 'effort'}
          label={state.runningSince ? 'Pause' : elapsed ? 'Reprendre le chrono' : 'Lancer le chrono'}
          onPress={() => change({ elapsedSeconds: Math.min(unit.seconds, skillElapsed(state)), runningSince: state.runningSince || skillElapsed(state) >= unit.seconds ? null : Date.now() })}
          disabled={!executionEnabled || elapsed >= unit.seconds} />
      </> : null}
      <Text style={text}>Réalisé{unit.reps ? ' · répétitions' : unit.seconds ? ' · secondes' : unit.distance ? ' · mètres' : unit.count ? ' · '+unit.countUnit : ' · score'}</Text>
      <TextInput accessibilityLabel="Résultat de la série" keyboardType="decimal-pad" value={String(state.actual ?? (unit.reps || unit.distance || unit.count || (unit.test ? '' : Math.floor(elapsed))))} onChangeText={(actual) => change({ actual })} style={inputStyle} editable={executionEnabled} />
      {machineAssist || tracking.includes('load') ? <TextInput
        accessibilityLabel={machineAssist ? 'Poids d’assistance facultatif (kg)' : `Charge facultative (${loadUnit})`}
        placeholder={machineAssist ? 'Poids d’assistance (kg)' : `Charge (${loadUnit}) · facultatif`}
        placeholderTextColor={colors.textSecondary} keyboardType="decimal-pad" value={state.load ?? ''} onChangeText={(load) => change({ load })} editable={executionEnabled}
        style={inputStyle} /> : null}
      {optionalDistance ? <TextInput accessibilityLabel="Distance facultative (m)" placeholder="Distance mesurée (m) · facultative"
        placeholderTextColor={colors.textSecondary} keyboardType="decimal-pad" value={state.measuredDistance ?? ''}
        onChangeText={(value) => change({ measuredDistance: value })} editable={executionEnabled}
        style={inputStyle} /> : null}
    <PlayerAction tone="confirm" icon="checkmark" label={unit.paired ? 'Confirmer ce côté' : 'Confirmer la série réalisée'} onPress={confirm} disabled={!executionEnabled} />
    {stop}
  </View>;
}

const styles = StyleSheet.create({
  block: { paddingVertical: 8, gap: 12 },
  name: { fontFamily: fontFamilies.extraBold, fontSize: 29, lineHeight: 34 },
  text: { fontFamily: fontFamilies.regular, fontSize: 15, lineHeight: 22 },
  secondary: { fontFamily: fontFamilies.medium, fontSize: 13, lineHeight: 19 },
  actions: { flexDirection: 'row', flexWrap: 'wrap', alignItems: 'center', gap: 12 },
  timer: { borderLeftWidth: 4, paddingLeft: 12, marginTop: 4 },
  time: { fontFamily: fontFamilies.sportMetric, fontSize: 52, lineHeight: 54 },
  input: { minHeight: 46, padding: 10, borderWidth: 1, borderRadius: 10 },
});
