import PlayerExerciseArtwork from '../exercises/PlayerExerciseArtwork';
import ExerciseDetailText from '../exercises/ExerciseDetailText';
import ExerciseName from '../exercises/ExerciseName';
import React, { useEffect, useMemo, useRef, useState } from 'react';
import { Alert, Pressable, Text, TextInput, View } from 'react-native';
import { useUgerodTheme } from '../../contexts/UgerodThemeContext';
import { fontFamilies } from '../../constants/typography';
import { skillElapsed, skillExecutionUnits, skillExecutionUpdates, confirmedSeriesLoad, usesMachineAssistance, machineAssistanceLabel } from '../../utils/composerSkillExecution';
import { prescriptionLoadUnit } from '../../utils/composerPresentation';
import { prescriptionScopeSuffix } from '../../utils/prescriptionDisplay';

export default function ComposerSkillPlayer({ exercises, runtime, onRuntimeChange, onComplete, onActiveExerciseChange, executionEnabled, blockType = 'skill', blockSets = null, blockRestSeconds = null }) {
  const { colors } = useUgerodTheme();
  const blockLabel = { skill: 'Skill', warmup: 'Échauffement', unlock: 'Unlock', strength: 'Renforcement' }[blockType];
  const [now, setNow] = useState(Date.now());
  const [details, setDetails] = useState(false);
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
  const box = { backgroundColor: colors.surface, borderColor: colors.border, borderWidth: 1, borderRadius: 20, padding: 20, gap: 16 };
  const text = { color: colors.text, fontFamily: fontFamilies.regular, fontSize: 17 };
  function button(label, action, disabled = false) {
    return <Pressable accessibilityRole="button" disabled={disabled} onPress={action} style={{ padding: 16, borderRadius: 14, backgroundColor: colors.accent, opacity: disabled ? .45 : 1 }}><Text style={{ color: colors.textOnAccent, textAlign: 'center', fontWeight: '700' }}>{label}</Text></Pressable>;
  }
  if (plan.error) return <View style={box}><Text style={text}>{plan.error} Reviens à la préparation pour vérifier la séance.</Text></View>;
  if (!unit) return <View style={box}>{button('Continuer', () => finish(state.results ?? {}, true), !executionEnabled)}</View>;
  const repScope = unit.alternating ? ' au total'
    : prescriptionScopeSuffix(unit.exercise.prescriptionJson, 'reps');
  const timeScope = prescriptionScopeSuffix(unit.exercise.prescriptionJson, 'duration');
  const distanceScope = prescriptionScopeSuffix(unit.exercise.prescriptionJson, 'distance');
  return <View style={box}>
    <Text style={{ ...text, color: colors.textSecondary }}>{blockLabel} · série {unit.setIndex} / {unit.sets}{unit.side ? ` · côté ${unit.side === 'left' ? 'gauche' : 'droit'}` : ''}</Text>
    <ExerciseName style={{ ...text, fontSize: 28, fontWeight: '700' }} exercise={unit.exercise}/>
    {!resting?<PlayerExerciseArtwork exercise={unit.exercise}/>:null}
    <Text style={text}>{unit.test ? 'Tentative · renseigne ton résultat' : unit.reps ? `${unit.reps} répétitions${repScope}` : unit.seconds ? `${unit.seconds} secondes${timeScope}` : unit.count ? `${unit.count} ${unit.countUnit}${unit.exercise.prescriptionJson?.count_semantics==='total'?' au total':''}` : `${unit.distance} mètres${distanceScope}`}</Text>
    {unit.alternating?<Text style={text}>Alterne les côtés pendant la série · quantité totale affichée.</Text>:null}
    {unit.directionInstruction?<Text style={text}>{unit.directionInstruction}</Text>:null}
    {unit.movementInstruction?<Text style={text}>{unit.movementInstruction}</Text>:null}
    {unit.instruction?<Text style={text}>{unit.instruction}</Text>:null}
    {unit.tempoDown||unit.tempoPause?<Text style={text}>{unit.tempoDown?'Descente '+unit.tempoDown+' s. ':''}{unit.tempoPause?'Pause '+unit.tempoPause+' s.':''}</Text>:null}
    {unit.rangeMin!=null?<Text style={text}>Fourchette : {unit.rangeMin}–{unit.rangeMax}</Text>:null}
    {assistanceTarget ? <Text style={text}>Repère pour cette séance · {assistanceTarget}</Text> : null}
    {resting ? <>
      <Text style={{ ...text, fontSize: 32 }}>Repos · {Math.ceil((state.restUntil - now) / 1000)} s</Text>
      {button('Écourter le repos', () => change({ restUntil: null, restShortened: true }), !executionEnabled)}
    </> : <>
      {unit.seconds ? <>
        <Text accessibilityLiveRegion="polite" style={{ ...text, fontSize: 44 }}>{Math.floor(elapsed)} / {unit.seconds} s</Text>
        {button(state.runningSince ? 'Pause' : elapsed ? 'Reprendre le chrono' : 'Lancer le chrono', () => change({ elapsedSeconds: Math.min(unit.seconds, skillElapsed(state)), runningSince: state.runningSince || skillElapsed(state) >= unit.seconds ? null : Date.now() }), !executionEnabled)}
      </> : null}
      <Text style={text}>Réalisé{unit.reps ? ' · répétitions' : unit.seconds ? ' · secondes' : unit.distance ? ' · mètres' : unit.count ? ' · '+unit.countUnit : ' · score'}</Text>
      <TextInput accessibilityLabel="Résultat de la série" keyboardType="decimal-pad" value={String(state.actual ?? (unit.reps || unit.distance || unit.count || (unit.test ? '' : Math.floor(elapsed))))} onChangeText={(actual) => change({ actual })} style={{ ...text, borderColor: colors.border, borderWidth: 1, padding: 12, borderRadius: 10 }} editable={executionEnabled} />
      {machineAssist || tracking.includes('load') ? <TextInput
        accessibilityLabel={machineAssist ? 'Poids d’assistance facultatif (kg)' : `Charge facultative (${loadUnit})`}
        placeholder={machineAssist ? 'Poids d’assistance (kg)' : `Charge (${loadUnit}) · facultatif`}
        placeholderTextColor={colors.textSecondary} keyboardType="decimal-pad" value={state.load ?? ''} onChangeText={(load) => change({ load })} editable={executionEnabled}
        style={{ ...text, padding: 12, borderColor: colors.border, borderWidth: 1, borderRadius: 10 }} /> : null}
      {optionalDistance ? <TextInput accessibilityLabel="Distance facultative (m)" placeholder="Distance mesurée (m) · facultative"
        placeholderTextColor={colors.textSecondary} keyboardType="decimal-pad" value={state.measuredDistance ?? ''}
        onChangeText={(value) => change({ measuredDistance: value })} editable={executionEnabled}
        style={{ ...text, padding: 12, borderColor: colors.border, borderWidth: 1, borderRadius: 10 }} /> : null}
      {button(unit.paired ? 'Confirmer ce côté' : 'Confirmer la série réalisée', confirm, !executionEnabled)}
    </>}
    <Pressable onPress={() => setDetails(!details)}><Text style={{ ...text, color: colors.accent }}>{details ? 'Masquer les consignes' : 'Voir les consignes'}</Text></Pressable>
    {details ? <ExerciseDetailText value={unit.exercise.instructions ?? unit.exercise.description ?? unit.exercise.prescription} style={text} markerStyle={{color:colors.accent}}/> : null}
    {button('Arrêter ce bloc', () => Alert.alert('Terminer ce bloc ?', 'Seules les séries confirmées seront enregistrées.', [{ text: 'Continuer', style: 'cancel' }, { text: 'Arrêter', onPress: () => finish(state.results ?? {}, false) }]), !executionEnabled)}
  </View>;
}
