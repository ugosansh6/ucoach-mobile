import ExerciseDetail from '../exercises/ExerciseDetail';
import { getExerciseById } from '../../services/exerciseService';
import ExerciseName from '../exercises/ExerciseName';
import ExerciseArtwork from '../exercises/ExerciseArtwork';
import ExerciseArtworkGallery from '../exercises/ExerciseArtworkGallery';
import {playerExerciseArtworkFrames} from '../../utils/exerciseArtwork';
import {resolveExerciseNames} from '../../utils/exerciseNames';
import {useExerciseNamePreference} from '../../contexts/ExerciseNameContext';
import {overviewRegions,overviewEquipment,overviewCanChangeWod,overviewWodTarget,duration,minutes,timeline,summary,dose,defaultOpen,overviewTimeSummary} from '../../utils/sessionOverviewPresentation';
import {SessionOverviewHero,SessionOverviewTimeline,useOverviewBriefing} from './SessionOverviewEditorial';
import { Ionicons } from '@expo/vector-icons';
import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import {
  Modal,
  Pressable,
  SafeAreaView,
  ScrollView,
  StyleSheet,
  Text,
  View,
} from 'react-native';

import { useUgerodTheme } from '../../contexts/UgerodThemeContext';
import { useWorkout } from '../../contexts/WorkoutContext';
import { workoutSwapTiming } from '../../utils/workoutSwapChoices';
import WorkoutSwapSheet from './WorkoutSwapSheet';
import SessionFormatSheet from './SessionFormatSheet';
import { composerSwapProtectedInstanceIds, composerCanSwapFutureWodStation } from '../../utils/composerPlayerProgress';
import { checkpointComposerPlayerProgress } from '../../services/composerPlayerProgressService';
import {
  getWorkoutSwapAvailabilityForExercise,
  reloadWorkoutSession,
  swapWorkoutExercise,
} from '../../services/workoutService';
import {
  hydrateEnvironmentSessionExerciseIds,
  syncEnvironmentBuilderSwapRuntime,
} from '../../services/environmentSessionRuntimeService';

import SessionPlanBPanel from './SessionPlanBPanel';

const LABELS = {
  unlock: 'Unlock',
  tabata: 'Tabata',
  warmup: 'Warm-up',
  skill: 'Skill',
  strength: 'Musculation',
  gym: 'Gym',
  street_gym: 'Street gym',
  cardio: 'Cardio',
  conditioning: 'Conditioning',
  wod: 'WOD',
};

function normalizeBlock(value) {
  const key = String(value ?? '').trim().toLowerCase().replace(/[\s/-]+/g, '_');
  return key === 'warm_up' ? 'warmup' : key;
}

function normalizeText(value) {
  if (value == null) return '';
  return String(value)
    .replace(/\\r\\n|\\n|\\r/g, '\n')
    .replace(/\r\n?/g, '\n')
    .replace(/\n{3,}/g, '\n\n')
    .trim();
}


const PRESCRIPTION_METRIC_PATTERN = /(\d+(?:[.,]\d+)?(?:\s*[-–]\s*\d+(?:[.,]\d+)?)?(?:\s*[x×]\s*\d+(?:[.,]\d+)?)?\s*(?:reps?|rép(?:s|étitions)?|secondes?|secs?|sec|s|minutes?|mins?|min|tours?|rounds?|séries?|series|sets?|mètres?|metres?|km|kg|%|rpe|rir|m))/gi;
const PRESCRIPTION_METRIC_FULL = /^\d+(?:[.,]\d+)?(?:\s*[-–]\s*\d+(?:[.,]\d+)?)?(?:\s*[x×]\s*\d+(?:[.,]\d+)?)?\s*(?:reps?|rép(?:s|étitions)?|secondes?|secs?|sec|s|minutes?|mins?|min|tours?|rounds?|séries?|series|sets?|mètres?|metres?|km|kg|%|rpe|rir|m)$/i;

function prescriptionParts(value) {
  const normalized = normalizeText(value);
  if (!normalized) return [];
  return normalized.split(PRESCRIPTION_METRIC_PATTERN).filter(Boolean);
}

function isPrescriptionMetric(value) {
  return PRESCRIPTION_METRIC_FULL.test(String(value ?? '').trim());
}

function exerciseStatus(exercise) {
  if (exercise?.userExecutionStatus) return exercise.userExecutionStatus;
  if (exercise?.status === 'completed') return 'completed';
  if (exercise?.status === 'adapted') return 'adapted';
  if (exercise?.status === 'not_completed' || exercise?.status === 'skipped') return 'not_completed';
  return 'pending';
}

function rawBlocks(workout) {
  if (Array.isArray(workout?.rawBlocks) && workout.rawBlocks.length > 0) return workout.rawBlocks;
  if (Array.isArray(workout?.blocks)) return workout.blocks;
  if (workout?.blocks && typeof workout.blocks === 'object') {
    return Object.entries(workout.blocks).map(([key, block]) => ({
      ...(block ?? {}),
      block_key: block?.block_key ?? block?.blockKey ?? key,
    }));
  }
  return [];
}

function readDuration(block) {
  const value = Number(block?.duration_minutes ?? block?.durationMinutes ?? block?.duration);
  return Number.isFinite(value) && value > 0 ? value : null;
}

function readableDurationSeconds(value) {
  const numeric = Number(value);
  if (!Number.isFinite(numeric) || numeric <= 0) return null;
  const total = Math.round(numeric);
  const minutes = Math.floor(total / 60);
  const seconds = total % 60;
  if (minutes > 0 && seconds > 0) return `${minutes} min ${seconds} sec`;
  if (minutes > 0) return `${minutes} min`;
  return `${seconds} sec`;
}

function blockMechanic(block) {
  return String(
    block?.mechanic ??
      block?.mechanic_json?.mechanic_key ??
      block?.mechanicJson?.mechanic_key ??
      ''
  )
    .trim()
    .toUpperCase()
    .replace(/[\s/-]+/g, '_');
}

function blockParameters(block) {
  return (
    block?.mechanic_json?.parameters ??
    block?.mechanicJson?.parameters ??
    block?.parameters ??
    block?.running_protocol?.parameters ??
    {}
  );
}

function conditioningProtocolLabel(block, exercises = []) {
  const mechanic = blockMechanic(block);
  const params = blockParameters(block);
  const repeats = Number(params?.repeats ?? params?.rounds);
  const work = readableDurationSeconds(params?.work_seconds ?? params?.machine_seconds);
  const recovery = readableDurationSeconds(params?.recovery_seconds);
  const support = readableDurationSeconds(params?.support_seconds);
  const duration = readDuration(block);
  const total = duration ? `${duration} min` : readableDurationSeconds(params?.duration_seconds);

  if (mechanic === 'RUN_INTERVALS') {
    if (Number.isFinite(repeats) && repeats > 0 && work && recovery) {
      return `Fractionné · ${Math.round(repeats)} × ${work} soutenu / ${recovery} récup facile`;
    }
    return 'Fractionné';
  }

  if (mechanic === 'RUN_FARTLEK') {
    return total ? `Fartlek · ${total}` : 'Fartlek';
  }

  if (mechanic === 'RUN_CONTINUOUS') {
    const cue = String(params?.intensity_cue ?? '').toUpperCase();
    const intensity =
      cue === 'EASY_CONVERSATIONAL'
        ? 'allure facile'
        : cue === 'SUSTAINED_CONTROLLED'
          ? 'allure soutenue contrôlée'
          : null;
    return ['Course continue', total, intensity].filter(Boolean).join(' · ');
  }

  if (mechanic === 'RUN_CALIBRATION') {
    return total ? `Calibration course · ${total}` : 'Calibration course';
  }

  if (mechanic === 'CARDIO_INTERVALS') {
    if (Number.isFinite(repeats) && repeats > 0 && work && recovery) {
      return `Fractionné · ${Math.round(repeats)} × ${work} soutenu / ${recovery} facile`;
    }
    return 'Fractionné';
  }

  if (mechanic === 'CARDIO_MIXED_INTERVALS') {
    return 'Cardio alterné';
  }

  if (mechanic === 'CARDIO_CONTINUOUS') {
    return total ? `Cardio continu · ${total}` : 'Cardio continu';
  }

  return null;
}

function environmentCode(workout) {
  return String(
    workout?.meta?.environment_code ??
      workout?.meta?.environmentCode ??
      workout?.preparationSnapshot?.environmentCode ??
      ''
  )
    .trim()
    .toUpperCase();
}

function environmentLabel(code) {
  if (code === 'HOME') return 'Maison';
  if (code === 'BOX') return 'Box';
  if (code === 'GYM') return 'Salle';
  if (code === 'OUTDOOR') return 'Extérieur';
  return 'UGEROD';
}

function buildBlocks(workout) {
  const exercises = Array.isArray(workout?.exercises) ? workout.exercises : [];
  const sources = rawBlocks(workout);
  const seen = new Set();
  const result = [];

  const sourceKeys = sources
    .map((source) => normalizeBlock(source?.block_key ?? source?.blockKey ?? source?.key ?? source?.id))
    .filter(Boolean);
  const exerciseKeys = exercises
    .map((exercise) => normalizeBlock(exercise?.blockKey ?? exercise?.block))
    .filter(Boolean);
  const orderedKeys = Array.from(new Set([...sourceKeys, ...exerciseKeys]));

  orderedKeys.forEach((key, index) => {
    if (!key || seen.has(key)) return;
    seen.add(key);
    const source = sources.find(
      (candidate) =>
        normalizeBlock(candidate?.block_key ?? candidate?.blockKey ?? candidate?.key ?? candidate?.id) === key
    );
    const rows = exercises.filter(
      (exercise) => normalizeBlock(exercise?.blockKey ?? exercise?.block) === key
    );
    if (rows.length === 0 && key !== 'wod') return;

    const statuses = rows.map(exerciseStatus);
    const done = rows.length > 0 && statuses.every((status) => status !== 'pending');
    const firstPendingIndex = statuses.findIndex((status) => status === 'pending');

    result.push({
      key,
      index,
      source,
      title: source?.label_fr ?? source?.label ?? source?.title ?? LABELS[key] ?? key,
      duration: readDuration(source),
      wodTarget: key==='wod'?overviewWodTarget(source,workout):null,
      protocolLabel: conditioningProtocolLabel(source, rows) ?? (key==='wod' && workout?.format && workout.format!=='WOD' ? workout.format : null),
      mixedProtocolDoses: blockMechanic(source)==='CARDIO_MIXED_INTERVALS' ? [readableDurationSeconds(blockParameters(source)?.work_seconds ?? blockParameters(source)?.machine_seconds), readableDurationSeconds(blockParameters(source)?.support_seconds)] : null,
      exercises: rows,
      done,
      firstPendingIndex,
    });
  });

  return result;
}

export default function SessionOverviewSheet({
  visible,
  onClose,
  onPlanB,
  onOpenWhy,
  showPlanB = false,
  planBOpen = false,
  canRegeneratePlanB = false,
  canChangeSkill = false,
  hasSkill = false,
  progressRecorded = false,
  lifecycleReady = false,
  devTestReload = false,
  busyAction = null,
  onClosePlanB,
  onAlternateSkill,
  onSkipSkill,
  onAlternateSession,
}) {
  const { colors, isDark } = useUgerodTheme();
  const {mode:nameMode}=useExerciseNamePreference();
  const styles = useMemo(() => createStyles(colors), [colors]);
  const { workout, setGeneratedWorkoutPreservingProgress } = useWorkout();

  const blocks = useMemo(() => buildBlocks(workout), [workout]);
  const code = environmentCode(workout);
  const playerCursor = workout?.playerCursor ?? null;
  const cursorBlockKey = normalizeBlock(playerCursor?.blockId);
  const cursorBlockIndex = cursorBlockKey
    ? blocks.findIndex((block) => block.key === cursorBlockKey)
    : -1;
  const fallbackActiveBlockIndex = blocks.findIndex((block) => !block.done);
  const activeBlockIndex =
    cursorBlockIndex >= 0 && !blocks[cursorBlockIndex]?.done
      ? cursorBlockIndex
      : Math.max(0, fallbackActiveBlockIndex);
  const completedBlocks = blocks.filter((block) => block.done).length;
  const plannedDuration =
    Number(workout?.plannedDuration ?? workout?.preparationSnapshot?.durationMinutes ?? workout?.preparationSnapshot?.duration) || null;
  const progress = blocks.length > 0 ? completedBlocks / blocks.length : 0;
  const underway=Boolean(workout?.sessionStarted||progressRecorded);
  const segments=useMemo(()=>timeline(blocks).map((segment,index)=>({...segment,title:blocks[index].title})),[blocks]);
  const [selectedBlock,setSelectedBlock]=useState(null);
  const selectedKey=blocks.some(block=>block.key===selectedBlock)?selectedBlock:null;
  const [expandedBlocks,setExpandedBlocks]=useState({});
  const [artworkViewer,setArtworkViewer]=useState(null);
  // Overview visibility is independent of the Player's reveal/start lifecycle.
  const timeSummary=overviewTimeSummary(segments,workout,plannedDuration);
  const briefingRevision=JSON.stringify([workout?.generatedAt,workout?.format,workout?.formatVariant,blocks.map(b=>[b.key,b.duration,b.exercises.map(e=>[e.sessionExerciseId,e.exerciseId??e.id,e.prescription])])]);
  const briefing=useOverviewBriefing({enabled:visible&&lifecycleReady,sessionId:workout?.sessionId,revision:briefingRevision});

  const [availability, setAvailability] = useState(null);
  const [loadingAvailability, setLoadingAvailability] = useState(false);
  const [availabilityError, setAvailabilityError] = useState(false);
  const [swapExercise, setSwapExercise] = useState(null);
  const swapInstanceId = swapExercise?.sessionExerciseId;
  const [swapBusy, setSwapBusy] = useState(false);
  const mutation = useRef(false);
  const availabilityRequest = useRef(0);
  const [swapError, setSwapError] = useState('');
  const [detailExercise, setDetailExercise] = useState(null);
  const [formatOpen,setFormatOpen]=useState(false);
  const recordedInstances = useMemo(() => new Set(composerSwapProtectedInstanceIds(workout)), [workout]);

  const canChangeWod=visible&&lifecycleReady&&overviewCanChangeWod(workout,blocks.find(b=>b.key==='wod'),recordedInstances);
  const workoutRef = useRef(workout);
  workoutRef.current = workout;
  const refreshAvailability = useCallback(async ({ checkpoint = true } = {}) => {
    const request = ++availabilityRequest.current;
    if (!visible || !workout?.sessionId || !lifecycleReady || !swapInstanceId) {
      setAvailability(null);
      setLoadingAvailability(false);
      return;
    }
    try {
      setLoadingAvailability(true);
      setAvailabilityError(false);
      const current = workoutRef.current;
      if (checkpoint && composerCanSwapFutureWodStation(current, swapInstanceId)) {
        await checkpointComposerPlayerProgress(current);
      }
      const result = await getWorkoutSwapAvailabilityForExercise(workout.sessionId, swapInstanceId);
      if (request !== availabilityRequest.current) return;
      setAvailability({ instanceId: swapInstanceId, item: result?.item ?? null });
    } catch (error) {
      if (request !== availabilityRequest.current) return;
      console.warn('Session overview swap availability', error);
      setAvailabilityError(true);
      setAvailability({ instanceId: swapInstanceId, item: null });
    } finally {
      if (request === availabilityRequest.current) setLoadingAvailability(false);
    }
  }, [lifecycleReady, visible, swapInstanceId, workout?.sessionId, workout?.wodRuntime?.paused, workout?.wodRuntime?.currentItemIndex]);

  useEffect(() => {
    refreshAvailability();
  }, [refreshAvailability, workout?.exercises]);

  useEffect(() => {
    if (!visible) {
      setFormatOpen(false);
      setSwapExercise(null);
      setSwapError('');
      setDetailExercise(null);
      setArtworkViewer(null);
      setSelectedBlock(null);
    }
  }, [visible]);

  async function applySwap(choice) {
    if (!swapExercise?.sessionExerciseId || !workout?.sessionId || swapBusy || mutation.current) return;

    if (recordedInstances.has(swapExercise.sessionExerciseId)) {
      setSwapError('Cet exercice a déjà commencé. Les résultats restent conservés.'); return;
    }
    const oldExerciseId = swapExercise.exerciseId ?? swapExercise.id;
    const block = blocks.find((item) =>
      item.exercises.some((exercise) => exercise.sessionExerciseId === swapExercise.sessionExerciseId)
    );

    mutation.current = true;
    try {
      setSwapBusy(true);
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

      const manualEnvironmentBlock =
        ['GYM', 'OUTDOOR'].includes(code) &&
        (Boolean(block?.source?.builder_block_id) || block?.source?.manual_selection === true);

      if (manualEnvironmentBlock) {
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
      const nextWorkout = ['GYM', 'OUTDOOR'].includes(code)
        ? await hydrateEnvironmentSessionExerciseIds(refreshed)
        : refreshed;

      setGeneratedWorkoutPreservingProgress(nextWorkout);
      setSwapExercise(null);
    } catch (error) {
      setSwapError(error?.message ? error : 'Impossible de remplacer cet exercice.');
      if (error?.code === 'SWAP_CANDIDATE_CHANGED') await refreshAvailability({ checkpoint: false });
    } finally {
      mutation.current = false;
      setSwapBusy(false);
    }
  }

  const selectedAvailability = availability?.instanceId === swapInstanceId ? availability?.item : null;

  return (
    <>
      <Modal visible={visible} animationType="slide" onRequestClose={artworkViewer?()=>setArtworkViewer(null):onClose}>
        <SafeAreaView style={styles.screen}>
          <View style={styles.header}>
            <View style={styles.headerCopy}><Text style={styles.title}>TON PROGRAMME<Text style={styles.titleAccent}>.</Text></Text></View>
            <Pressable onPress={onClose} accessibilityRole="button" accessibilityLabel="Fermer le programme" hitSlop={8} style={styles.closeButton}><Ionicons name="close" size={25} color={colors.text}/></Pressable>
          </View>
          {underway?<><View style={styles.progressMeta}><Text style={styles.progressLabel}>{completedBlocks}/{blocks.length} blocs terminés</Text><Text style={styles.progressPercent}>{Math.round(progress*100)}%</Text></View><View style={styles.progressTrack}><View style={[styles.progressFill,{width:Math.round(progress*100)+'%'}]}/></View></>:null}
          <ScrollView style={styles.scroll} contentContainerStyle={styles.content} showsVerticalScrollIndicator={false}>
            <SessionOverviewHero colors={colors} environment={code} location={code==='GYM'?'Salle de sport':['HOME','BOX','OUTDOOR'].includes(code)?environmentLabel(code):null} duration={duration(plannedDuration)} regions={overviewRegions(workout)} equipment={overviewEquipment(workout)} briefing={briefing} onOpenWhy={onOpenWhy}/>
            <SessionOverviewTimeline segments={segments} colors={colors} selectedKey={selectedKey} onSelect={key=>{
              setSelectedBlock(key);
              setExpandedBlocks(old=>({...old,[key]:true}));
            }}/>
            <View style={styles.whiteboard}>
              {blocks.map((block,blockIndex)=>{
                const active=underway&&blockIndex===activeBlockIndex&&!block.done;
                const expanded=expandedBlocks[block.key]??defaultOpen(block,false,underway,active);
                const segment=segments[blockIndex], info=summary(block,false);
                return <View key={block.key+':'+blockIndex} style={styles.block}>
                  <View style={styles.rail}>
                    <Text style={styles.railTime}>{minutes(segment?.start)??'—'}</Text>
                    <View style={[styles.railDot,{backgroundColor:segment?.color??colors.accent}]}>{underway&&block.done?<Ionicons name="checkmark" size={10} color="#FFFFFF"/>:null}</View>
                    <View style={styles.railLine}/>
                  </View>
                  <View style={styles.blockContent}>
                    <Pressable accessibilityRole="button" accessibilityState={{expanded,selected:selectedKey===block.key}} accessibilityLabel={block.title+', '+(minutes(block.duration)??'durée non renseignée')+(info?', '+info:'')} onPress={()=>{
                      setSelectedBlock(block.key);
                      setExpandedBlocks(old=>({...old,[block.key]:!expanded}));
                    }} style={styles.blockHeader}>
                      <View style={styles.blockHeaderCopy}>
                        <View style={styles.blockTitleRow}>
                          <Text style={[styles.blockTitle,active&&styles.blockTitleActive]}>{block.title}</Text>
                          {block.duration!=null?<Text style={styles.blockDuration}>{minutes(block.duration)}</Text>:null}
                          <Ionicons name={expanded?'chevron-up':'chevron-down'} color={colors.textSecondary} size={19}/>
                        </View>
                        {info?<Text style={styles.blockState}>{info}</Text>:null}
                        {underway?<Text style={[styles.blockState,active&&styles.blockStateActive]}>{block.done?'Terminé':active?'En cours':'À venir'}</Text>:null}
                        {block.protocolLabel ? (
                          <View style={{gap:3}}>
                            <Text style={styles.blockProtocol}>{block.protocolLabel}</Text>
                            {block.mixedProtocolDoses?.every(Boolean) && block.exercises.length>=2 ? block.exercises.slice(0,2).map((exercise,index)=><ExerciseName key={index} exercise={exercise} prefix={block.mixedProtocolDoses[index]+' · '} style={styles.blockProtocol}/>) : null}
                          </View>
                        ) : null}
                      </View>
                    </Pressable>
                    {block.key==='wod'&&canChangeWod?<Pressable accessibilityRole="button" accessibilityLabel="Modifier la mécanique du WOD" disabled={Boolean(swapBusy||busyAction||planBOpen)} onPress={()=>setFormatOpen(true)} style={styles.formatAction}>
                      <Ionicons name="options-outline" size={17} color={colors.secondaryAccent}/>
                      <Text style={styles.formatActionText}>Modifier la mécanique</Text>
                      <Ionicons name="chevron-forward" size={15} color={colors.secondaryAccent}/>
                    </Pressable>:null}
                    {expanded?<View style={styles.exerciseList}>
                      {block.exercises.map((exercise,exerciseIndex)=>{
                        const status=exerciseStatus(exercise);
                        const cursorExerciseMatches=active&&(playerCursor?.sessionExerciseId?exercise?.sessionExerciseId===playerCursor.sessionExerciseId:Number.isFinite(Number(playerCursor?.exerciseIndex))?exerciseIndex===Number(playerCursor.exerciseIndex):false);
                        const current=underway&&(cursorExerciseMatches||(active&&!playerCursor&&exerciseIndex===block.firstPendingIndex));
                        const canSwap=status==='pending'&&Boolean(exercise.sessionExerciseId)&&!recordedInstances.has(exercise.sessionExerciseId);
                        const name=resolveExerciseNames(exercise,nameMode,{fallback:exercise.name??'Exercice'}).primary;
                        const frames=playerExerciseArtworkFrames(exercise);
                        const representative=frames.find(f=>f.key==='end')??frames.find(f=>f.key==='hold')??frames[0];
                        const prescription=dose(exercise,block.key);
                        return <View key={exercise.sessionExerciseId??(block.key+':'+(exercise.id??exerciseIndex)+':'+exerciseIndex)} style={[styles.exerciseRow,current&&styles.exerciseRowCurrent]}>
                          <Pressable disabled={!frames.length} accessibilityRole={frames.length?'button':undefined} accessibilityLabel={frames.length?'Agrandir : '+name:undefined} onPress={()=>setArtworkViewer({frames,name,index:Math.max(0,frames.indexOf(representative))})} style={styles.artworkButton}>
                            <ExerciseArtwork imagePath={representative?.uri} colors={colors} size={84}/>
                          </Pressable>
                          <Pressable accessibilityRole="button" accessibilityLabel={'Détails de '+name} style={styles.exerciseCopy} onPress={()=>setDetailExercise({exercise,blockTitle:block.title,canSwap})}>
                            <Text style={[styles.exerciseName,current&&styles.exerciseNameCurrent]}>{name}</Text>
                            {prescription?<PrescriptionLine text={prescription} styles={styles}/>:null}
                            {underway&&status!=='pending'?<Text style={styles.blockState}>{status==='completed'?'Terminé':status==='adapted'?'Adapté':'Non terminé'}</Text>:null}
                          </Pressable>
                          {canSwap?<Pressable accessibilityRole="button" accessibilityLabel={'Remplacer '+name} onPress={()=>{setSwapError('');setSwapExercise(exercise)}} style={styles.moreButton}><Ionicons name="swap-horizontal-outline" size={21} color={colors.secondaryAccent}/></Pressable>:null}
                        </View>;
                      })}
                    </View>:null}
                  </View>
                </View>;
              })}
              {blocks.length>0?<View style={[styles.block,styles.endBlock]}>
                <View style={styles.rail}>
                  <Text style={styles.railTotal}>{minutes(timeSummary.training)??'—'}</Text>
                  <View style={styles.endDot}><Ionicons name="flag-outline" size={12} color={colors.textOnAccent}/></View>
                </View>
                <View style={styles.endCopy}>
                  <Text style={styles.endTitle}>Temps d’entraînement</Text>
                  {timeSummary.training==null?<Text style={styles.endDetail}>Durée non renseignée</Text>:null}
                  {timeSummary.transition>0?<Text style={styles.endDetail}>+ {minutes(timeSummary.transition)} de transition</Text>:null}
                  {timeSummary.remaining>0?<Text style={styles.endDetail}>{minutes(timeSummary.remaining)} {timeSummary.transition!=null||Number(workout?.meta?.architecture?.unallocated_available_minutes)===timeSummary.remaining?'encore disponibles':'hors blocs'}</Text>:null}
                </View>
              </View>:null}
            </View>
            {showPlanB?<Pressable onPress={onPlanB} accessibilityRole="button" style={({pressed})=>[styles.planBButton,pressed&&styles.pressed]}><Ionicons name="shuffle-outline" size={19} color={colors.secondaryAccent}/><Text style={styles.planBTitle}>Plan B</Text><Ionicons name="chevron-forward" size={16} color={colors.textSecondary}/></Pressable>:null}
          </ScrollView>
          <View style={styles.footer}>
            <Pressable onPress={onClose} accessibilityRole="button" style={({pressed})=>[styles.primaryButton,{backgroundColor:isDark?'#F4F5F1':'#171B17'},pressed&&styles.pressed]}>
              <Text style={[styles.primaryButtonText,{color:isDark?'#171B17':'#FFFFFF'}]}>{lifecycleReady&&workout?.sessionStarted?'Retourner à ma séance':'Voir le premier bloc'}</Text>
              <Ionicons name="arrow-forward" size={19} color={isDark?'#171B17':'#FFFFFF'}/>
            </Pressable>
          </View>
          {artworkViewer?<View style={styles.artworkOverlay} accessibilityViewIsModal>
            <View style={styles.viewerHeader}><Text style={styles.viewerTitle}>{artworkViewer.name}</Text><Pressable accessibilityRole="button" accessibilityLabel="Fermer les illustrations" onPress={()=>setArtworkViewer(null)} style={styles.closeButton}><Ionicons name="close" size={26} color="#FFFFFF"/></Pressable></View>
            <ExerciseArtworkGallery key={artworkViewer.name+':'+artworkViewer.index} frames={artworkViewer.frames} name={artworkViewer.name} colors={colors} expanded initialIndex={artworkViewer.index}/>
          </View>:null}
        </SafeAreaView>
        {formatOpen?<SessionFormatSheet visible={visible} onClose={()=>setFormatOpen(false)}/>:null}
        <SessionPlanBPanel
          visible={planBOpen}
          canRegeneratePlanB={canRegeneratePlanB}
          canChangeSkill={canChangeSkill}
          hasSkill={hasSkill}
          progressRecorded={progressRecorded}
          devTestReload={devTestReload}
          busyAction={busyAction}
          onClose={onClosePlanB}
          onAlternateSkill={onAlternateSkill}
          onSkipSkill={onSkipSkill}
          onAlternateSession={onAlternateSession}
        />
      </Modal>


      <ExerciseDetailModal
        visible={Boolean(detailExercise)}
        exercise={detailExercise?.exercise ?? null}
        blockTitle={detailExercise?.blockTitle ?? null}
        canSwap={Boolean(detailExercise?.canSwap)}
        onClose={() => setDetailExercise(null)}
        onSwap={() => {
          const target = detailExercise?.exercise ?? null;
          setDetailExercise(null);
          if (target) {
            setSwapError('');
            setSwapExercise(target);
          }
        }}
        styles={styles}
        colors={colors}
      />

      <WorkoutSwapSheet
        visible={Boolean(swapExercise)}
        exercise={swapExercise}
        availability={selectedAvailability}
        loading={loadingAvailability || Boolean(swapInstanceId && availability?.instanceId !== swapInstanceId)}
        availabilityError={availabilityError}
        error={swapError}
        busy={swapBusy}
        protectedTarget={recordedInstances.has(swapExercise?.sessionExerciseId)}
        timing={workoutSwapTiming(
          composerCanSwapFutureWodStation(workout, swapExercise?.sessionExerciseId), workout?.wodRuntime?.mechanic
        )}
        onClose={() => setSwapExercise(null)}
        onRetry={refreshAvailability}
        onSelect={applySwap}
      />
    </>
  );
}


function PrescriptionLine({ text, styles, large = false }) {
  const parts = prescriptionParts(text);
  if (parts.length === 0) return null;

  return (
    <Text style={[styles.exercisePrescription, large && styles.exercisePrescriptionLarge]}>
      {parts.map((part, index) => (
        <Text
          key={`prescription-part-${index}`}
          style={isPrescriptionMetric(part) ? [styles.exercisePrescriptionStrong, large && styles.exercisePrescriptionStrongLarge] : null}
        >
          {part}
        </Text>
      ))}
    </Text>
  );
}

function ExerciseDetailModal({ visible, exercise, canSwap, onClose, onSwap, colors }) {
  const {isDark}=useUgerodTheme();
  const id=exercise?.exerciseId??exercise?.exercise_id??exercise?.id;
  const [metadata,setMetadata]=useState(null);
  useEffect(()=>{
    let active=true;setMetadata(null);
    if(visible&&id)getExerciseById(id).then(row=>{if(active&&row)setMetadata(row);}).catch(()=>{});
    return ()=>{active=false;};
  },[visible,id]);
  if(!visible||!exercise)return null;
  const row=metadata?.id===id?metadata:null;
  const detail={...exercise,...(row??{}),id,exerciseId:id};
  return <ExerciseDetail key={id??exercise.name} exercise={detail} colors={colors} isDark={isDark}
    context="player" doseLabel={typeof exercise.prescription==='string'?exercise.prescription:null}
    onClose={onClose} closeLabel="Retour à la séance" editable={canSwap} onReplace={canSwap?onSwap:undefined}/>;
}

function createStyles(colors) {
 return StyleSheet.create({
 screen:{flex:1,backgroundColor:colors.background},
 header:{paddingHorizontal:16,paddingTop:8,paddingBottom:7,flexDirection:'row',alignItems:'center',gap:8},
 headerCopy:{flex:1,minWidth:0},title:{fontFamily:'BebasNeue_400Regular',fontSize:31,lineHeight:36,letterSpacing:.7,color:colors.text},titleAccent:{color:colors.secondaryAccent},
 closeButton:{width:44,height:44,alignItems:'center',justifyContent:'center',flexShrink:0},
 progressMeta:{paddingHorizontal:16,paddingTop:5,flexDirection:'row',justifyContent:'space-between',alignItems:'center'},
 progressLabel:{fontFamily:'Manrope_600SemiBold',fontSize:11,color:colors.textSecondary},progressPercent:{fontFamily:'Manrope_700Bold',fontSize:11,color:colors.secondaryAccent},
 progressTrack:{height:4,marginHorizontal:16,marginTop:6,marginBottom:8,borderRadius:2,overflow:'hidden',backgroundColor:colors.border},progressFill:{height:4,backgroundColor:colors.secondaryAccent},
 scroll:{flex:1},content:{paddingHorizontal:16,paddingTop:5,paddingBottom:18},whiteboard:{gap:0},
 block:{flexDirection:'row',alignItems:'stretch',gap:9,paddingBottom:16},
 rail:{width:40,alignItems:'center',alignSelf:'stretch',gap:5,paddingTop:3},railTime:{fontFamily:'Manrope_600SemiBold',fontSize:10,lineHeight:14,color:colors.textSecondary,textAlign:'center'},railDot:{width:11,height:11,borderRadius:6,alignItems:'center',justifyContent:'center'},railLine:{width:2,flex:1,minHeight:12,marginBottom:-16,backgroundColor:colors.border},
 endBlock:{paddingBottom:8},railTotal:{fontFamily:'Manrope_700Bold',fontSize:11,lineHeight:15,color:colors.text,textAlign:'center'},endDot:{width:18,height:18,borderRadius:9,backgroundColor:colors.accent,alignItems:'center',justifyContent:'center'},endCopy:{flex:1,minWidth:0,justifyContent:'center',gap:2},endTitle:{fontFamily:'Manrope_700Bold',fontSize:14,lineHeight:20,color:colors.text},endDetail:{fontFamily:'Manrope_500Medium',fontSize:12,lineHeight:17,color:colors.textSecondary},
 blockContent:{flex:1,minWidth:0},blockHeader:{minHeight:44,justifyContent:'center',paddingBottom:5},blockHeaderCopy:{flex:1,minWidth:0},blockTitleRow:{flexDirection:'row',alignItems:'center',gap:6},
 blockTitle:{flex:1,minWidth:0,fontFamily:'BebasNeue_400Regular',fontSize:25,lineHeight:29,letterSpacing:.45,color:colors.text},blockTitleActive:{color:colors.secondaryAccent},blockDuration:{fontFamily:'Manrope_700Bold',fontSize:12,color:colors.text,flexShrink:0},
 blockState:{marginTop:2,fontFamily:'Manrope_500Medium',fontSize:11,lineHeight:16,color:colors.textSecondary},blockStateActive:{color:colors.secondaryAccent},blockProtocol:{marginTop:3,fontFamily:'Manrope_600SemiBold',fontSize:11,lineHeight:16,color:colors.textSecondary},
 formatAction:{minHeight:44,flexDirection:'row',alignItems:'center',gap:7,alignSelf:'flex-start'},formatActionText:{fontFamily:'Manrope_700Bold',fontSize:12,lineHeight:18,color:colors.secondaryAccent},
 exerciseList:{marginTop:5,gap:0},exerciseRow:{minHeight:94,flexDirection:'row',alignItems:'center',gap:8,paddingVertical:7,borderTopWidth:1,borderTopColor:colors.border},exerciseRowCurrent:{backgroundColor:colors.secondaryAccentSoft,borderRadius:8},
 artworkButton:{width:84,height:84,flexShrink:0,borderRadius:10,overflow:'hidden'},
 exerciseCopy:{flex:1,minWidth:0,minHeight:44,justifyContent:'center',paddingVertical:2},exerciseName:{fontFamily:'Manrope_700Bold',fontSize:14,lineHeight:19,color:colors.text},exerciseNameCurrent:{color:colors.secondaryAccent},
 exercisePrescription:{marginTop:4,fontFamily:'Manrope_500Medium',fontSize:12,lineHeight:18,color:colors.textSecondary},exercisePrescriptionStrong:{fontFamily:'Manrope_700Bold',fontSize:13,color:colors.text},exercisePrescriptionLarge:{marginTop:7,fontSize:16,lineHeight:23,color:colors.text},exercisePrescriptionStrongLarge:{fontSize:18,color:colors.text},
 moreButton:{width:40,minHeight:44,flexShrink:0,alignItems:'center',justifyContent:'center'},
 planBButton:{minHeight:44,marginTop:2,flexDirection:'row',alignItems:'center',justifyContent:'center',gap:8},planBTitle:{fontFamily:'Manrope_700Bold',fontSize:13,color:colors.textSecondary},
 footer:{paddingHorizontal:16,paddingTop:10,paddingBottom:14,borderTopWidth:1,borderTopColor:colors.border,backgroundColor:colors.background},
 primaryButton:{minHeight:54,borderRadius:16,flexDirection:'row',alignItems:'center',justifyContent:'center',gap:10},primaryButtonText:{fontFamily:'Manrope_600SemiBold',fontSize:16,lineHeight:22,flexShrink:1,textAlign:'center'},
 artworkOverlay:{...StyleSheet.absoluteFillObject,zIndex:20,backgroundColor:'#101114',paddingBottom:12},viewerHeader:{flexDirection:'row',alignItems:'center',paddingHorizontal:16,paddingVertical:8,gap:10},viewerTitle:{flex:1,fontFamily:'Manrope_700Bold',fontSize:17,color:'#FFFFFF'},pressed:{opacity:.78}
 });
}

