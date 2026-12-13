import ExerciseName from '../../src/components/exercises/ExerciseName';
import React, { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import {
  ActivityIndicator,
  Image,
  Modal,
  PanResponder,
  Pressable,
  RefreshControl,
  ScrollView,
  StyleSheet,
  Text,
  TextInput,
  TouchableOpacity,
  View,
} from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import { Ionicons } from '@expo/vector-icons';
import { StatusBar } from 'expo-status-bar';
import {
  router,
  useFocusEffect,
  useLocalSearchParams,
} from 'expo-router';

import {
  getWeekReadContract,
  getDashboardSnapshot,
  activateAnticipatedWeek,
  getWeekViewDate,
  moveWeekPlanItem,
  removeWeekPlanItem,
  replanWeekAfterConfirmedRemoval,
  withConfirmedWeekRemoval,
} from '../../src/services/weeklyPlanService';
import { weekRemovalFeedback } from '../../src/utils/weekRemovalRequestGuard';
import { getWeekSessionExercisePreviews } from '../../src/services/weekSessionPreviewService';
import { reloadWorkoutSession } from '../../src/services/workoutService';
import { useUgerodTheme } from '../../src/contexts/UgerodThemeContext';
import { useWorkout } from '../../src/contexts/WorkoutContext';
import { fontFamilies } from '../../src/constants/typography';
import TrainingNavigation from '../../src/components/navigation/TrainingNavigation';
import ProgramsScreen from '../programs';
import RoutinesScreen from '../routines';

const darkBrandIcon = require('../../assets/branding/ugerod-icon.png');
const lightBrandIcon = require('../../assets/branding/LOGO VERSION NOIR.png');

const WEEKDAY_LABELS = ['LUN', 'MAR', 'MER', 'JEU', 'VEN', 'SAM', 'DIM'];
const MONTH_LABELS = [
  'JANVIER', 'FÉVRIER', 'MARS', 'AVRIL', 'MAI', 'JUIN',
  'JUILLET', 'AOÛT', 'SEPTEMBRE', 'OCTOBRE', 'NOVEMBRE', 'DÉCEMBRE',
];

const HUMAN_LABELS = {
  push_vertical: 'Poussée verticale',
  'push vertical': 'Poussée verticale',
  pull_vertical: 'Tirage vertical',
  'pull vertical': 'Tirage vertical',
  push_horizontal: 'Poussée horizontale',
  'push horizontal': 'Poussée horizontale',
  pull_horizontal: 'Tirage horizontal',
  'pull horizontal': 'Tirage horizontal',
  strength: 'Force',
  force: 'Force',
  conditioning: 'Conditioning',
  cardio: 'Cardio',
  skill: 'Technique',
  technique: 'Technique',
  mobility: 'Mobilité',
  mobilite: 'Mobilité',
  hypertrophy: 'Hypertrophie',
  hypertrophie: 'Hypertrophie',
  recovery: 'Récupération',
  recuperation: 'Récupération',
  week_balance: 'Équilibre',
  lower_body: 'Bas du corps',
  upper_body: 'Haut du corps',
  full_body: 'Full body',
  legs: 'Jambes',
  jambes: 'Jambes',
  back: 'Dos',
  dos: 'Dos',
  shoulders: 'Épaules',
  epaules: 'Épaules',
  chest: 'Pectoraux',
  pecs: 'Pectoraux',
  core: 'Tronc',
};

function parseDateKey(key) {
  if (!key) return null;
  const parts = String(key).split('-').map(Number);
  if (parts.length !== 3 || parts.some((value) => !Number.isFinite(value))) return null;
  return new Date(parts[0], parts[1] - 1, parts[2], 12, 0, 0, 0);
}

function toLocalDateKey(date) {
  if (!(date instanceof Date) || Number.isNaN(date.getTime())) return null;
  const year = date.getFullYear();
  const month = String(date.getMonth() + 1).padStart(2, '0');
  const day = String(date.getDate()).padStart(2, '0');
  return `${year}-${month}-${day}`;
}

function startOfMonday(date = new Date()) {
  const copy = new Date(date);
  copy.setHours(12, 0, 0, 0);
  const day = copy.getDay();
  copy.setDate(copy.getDate() + (day === 0 ? -6 : 1 - day));
  return copy;
}

function buildWeekDays(weekStart) {
  const start = parseDateKey(weekStart) ?? startOfMonday();
  return WEEKDAY_LABELS.map((label, index) => {
    const date = new Date(start);
    date.setDate(start.getDate() + index);
    return { label, date, key: toLocalDateKey(date) };
  });
}

function formatWeekRange(weekStart, weekEnd) {
  const start = parseDateKey(weekStart);
  const end = parseDateKey(weekEnd);
  if (!start || !end) return 'CETTE SEMAINE';
  if (start.getMonth() === end.getMonth()) {
    return `${start.getDate()}–${end.getDate()} ${MONTH_LABELS[end.getMonth()]}`;
  }
  return `${start.getDate()} ${MONTH_LABELS[start.getMonth()]} – ${end.getDate()} ${MONTH_LABELS[end.getMonth()]}`;
}

function getPriorityKey(priority) {
  if (!priority) return null;
  if (typeof priority === 'string') return priority;
  if (typeof priority !== 'object') return null;
  return priority.key ?? priority.priority_key ?? priority.name ?? priority.code ?? priority.focus ?? null;
}

function humanize(value) {
  if (!value) return null;
  const raw = String(value).trim();
  if (!raw) return null;
  const normalized = raw
    .toLowerCase()
    .replace(/[àâä]/g, 'a')
    .replace(/[éèêë]/g, 'e')
    .replace(/[îï]/g, 'i')
    .replace(/[ôö]/g, 'o')
    .replace(/[ùûü]/g, 'u')
    .replace(/[-]+/g, '_')
    .replace(/\s+/g, ' ');
  if (HUMAN_LABELS[normalized]) return HUMAN_LABELS[normalized];
  if (HUMAN_LABELS[normalized.replace(/ /g, '_')]) return HUMAN_LABELS[normalized.replace(/ /g, '_')];
  const cleaned = raw.replace(/[_-]+/g, ' ').replace(/\s+/g, ' ').trim();
  return cleaned.charAt(0).toUpperCase() + cleaned.slice(1).toLowerCase();
}

function getEnvironmentLabel(code) {
  if (!code) return null;
  const normalized = String(code).trim().toLowerCase();
  const labels = {
    home: 'Maison', maison: 'Maison', box: 'Box', gym: 'Salle', salle: 'Salle',
    outdoor: 'Extérieur', exterieur: 'Extérieur', extérieur: 'Extérieur',
  };
  return labels[normalized] ?? humanize(code);
}

function getShortSummary(item) {
  if(!item?.sessionId&&item?.hasComposerDraft&&item?.composerTitle)return item.composerTitle;
  if (!item?.sessionId) {
    const userFacingTitle = item?.coachProjection?.presentation?.title;
    if (userFacingTitle) return userFacingTitle;
  }

  const values = [];
  const summary = item?.sessionSummary ?? item?.plannedContext ?? {};
  const candidates = [
    humanize(summary.focus),
    humanize(getPriorityKey(item?.coachProjection?.priority)),
    humanize(summary.targetRegion),
    humanize(summary.progressionIntent),
  ];
  for (const value of candidates) {
    if (!value) continue;
    if (values.some((existing) => existing.toLowerCase() === value.toLowerCase())) continue;
    values.push(value);
    if (values.length === 3) break;
  }
  return values.length ? values.join(' · ') : 'Séance à préciser';
}

function getMeta(item) {
  const duration = item?.plannedContext?.durationMinutes ?? item?.sessionSummary?.durationMinutes;
  const environment = item?.plannedContext?.environmentCode ?? item?.sessionSummary?.plannedEnvironmentCode;
  const parts = [];
  if (Number.isFinite(duration) && duration > 0) parts.push(`${duration} min`);
  const environmentLabel = getEnvironmentLabel(environment);
  if (environmentLabel) parts.push(environmentLabel);
  return parts;
}

function isBuiltSession(item) {
  return Boolean(item?.sessionId);
}

function canMoveWeekItem(item) {
  return Boolean(
    item?.planItemId &&
    item?.recommendedDate &&
    item?.recommendedDateIsSoft !== false &&
    (item?.displayState === 'PREVUE' || item?.displayState === 'PRETE')
  );
}

function canRemoveWeekItem(item) {
  return Boolean(
    item?.planItemId &&
    (item?.displayState === 'PREVUE' || item?.displayState === 'PRETE')
  );
}

function getTone(item, palette) {
  if (item?.displayState === 'ACTIVE') return palette.orange;
  if (item?.displayState === 'REALISEE') return palette.done;
  if (isBuiltSession(item)) return palette.session;
  return palette.intent;
}

function getObjectKey(item, index = 0) {
  return item?.planItemId ?? item?.sessionId ?? `${item?.recommendedDate ?? 'item'}-${index}`;
}

function getIntentProfile(item) {
  const presentation = item?.coachProjection?.presentation ?? {};
  const description = presentation.description ?? null;
  const examples = Array.isArray(presentation.exerciseExamples)
    ? presentation.exerciseExamples.filter(Boolean)
    : [];
  const why = presentation?.why?.text
    ? {
        title: presentation.why.title ?? 'Pourquoi maintenant ?',
        text: presentation.why.text,
      }
    : null;
  const coachAdvice = presentation?.coachAdvice?.text
    ? presentation.coachAdvice
    : null;

  return {
    description,
    examples,
    why,
    coachAdvice,
  };
}

function buildDaysWithItems(days, items) {
  const map = new Map(days.map((day) => [day.key, []]));
  for (const item of items) {
    if (!item?.recommendedDate || !map.has(item.recommendedDate)) continue;
    map.get(item.recommendedDate).push(item);
  }
  for (const dayItems of map.values()) {
    dayItems.sort((a, b) => Number(a?.sequenceIndex ?? 999) - Number(b?.sequenceIndex ?? 999));
  }
  return days.map((day) => ({ ...day, items: map.get(day.key) ?? [] }));
}

function withOptimisticWeekDate(contract, planItemId, targetDate) {
  if (!contract) return contract;
  const move = (item) => item?.planItemId === planItemId
    ? { ...item, recommendedDate: targetDate, recommendedDateIsSoft: true }
    : item;
  return {
    ...contract,
    items: Array.isArray(contract.items) ? contract.items.map(move) : [],
    visibleItems: Array.isArray(contract.visibleItems) ? contract.visibleItems.map(move) : [],
  };
}

function DragDots({ color }) {
  return (
    <View style={styles.dragDots}>
      {Array.from({ length: 6 }).map((_, index) => (
        <View key={index} style={[styles.dragDot, { backgroundColor: color }]} />
      ))}
    </View>
  );
}

function DragHandle({ item, palette, disabled, onStart, onMove, onDrop, onCancel }) {
  const movable = canMoveWeekItem(item) && !disabled;
  const panResponder = useMemo(() => PanResponder.create({
    onStartShouldSetPanResponder: () => movable,
    onMoveShouldSetPanResponder: () => movable,
    onPanResponderGrant: (event) => onStart?.(item, event?.nativeEvent?.pageY ?? null),
    onPanResponderMove: (event) => onMove?.(event?.nativeEvent?.pageY ?? null),
    onPanResponderRelease: (event) => onDrop?.(item, event?.nativeEvent?.pageY ?? null),
    onPanResponderTerminate: () => onCancel?.(),
    onPanResponderTerminationRequest: () => false,
  }), [item, movable, onCancel, onDrop, onMove, onStart]);

  if (!movable) return <View style={styles.dragHandleSpacer} />;
  return (
    <View
      {...panResponder.panHandlers}
      style={styles.dragHandle}
      accessibilityRole="adjustable"
      accessibilityLabel={`Déplacer ${getShortSummary(item)}`}
      accessibilityHint="Fais glisser vers un autre jour de la semaine."
    >
      <DragDots color={palette.textMuted} />
    </View>
  );
}

function RemoveButton({ item, palette, disabled, onPress }) {
  if (!canRemoveWeekItem(item)) return null;
  return (
    <TouchableOpacity
      style={styles.removeButton}
      hitSlop={6}
      onPress={() => !disabled && onPress?.(item)}
      disabled={disabled}
      accessibilityRole="button"
      accessibilityLabel={`Supprimer ${getShortSummary(item)}`}
      accessibilityHint="Retirer cette séance de la semaine sans créer de retard."
    >
      <Ionicons name="trash-outline" size={16} color={palette.textMuted} />
      <Text style={[styles.removeActionText,{color:palette.textMuted}]}>Retirer la séance</Text>
    </TouchableOpacity>
  );
}

function ActionButton({ label, icon, primary = false, palette, onPress }) {
  return (
    <TouchableOpacity
      style={[
        styles.actionButton,
        {
          borderColor: primary ? palette.accent : palette.border,
          backgroundColor: primary ? palette.accent : 'transparent',
        },
      ]}
      onPress={onPress}
      accessibilityRole="button"
    >
      <Ionicons name={icon} size={17} color={primary ? palette.onAccent : palette.text} />
      <Text style={[styles.actionButtonText, { color: primary ? palette.onAccent : palette.text }]}>{label}</Text>
    </TouchableOpacity>
  );
}

function CreationActions({ dateKey, planItemId = null, palette, onImport, atLimit = false, futureWeek = false, prepared = false }) {
  const blocked = !planItemId && atLimit;
  const plannedLater=dateKey>toLocalDateKey(new Date());
  return (
    <View style={styles.creationActions}>
      <Pressable accessibilityRole="button" accessibilityState={{disabled:blocked}} disabled={blocked}
        style={[styles.creationPrimary,{backgroundColor:blocked?palette.surface:palette.accent,borderColor:blocked?palette.border:palette.accent}]}
        onPress={() => router.push({pathname:'/workout/preparation',params:{
          date:dateKey,entry:'week_assisted',...(planItemId?{planItemId,origin:'week_edit'}:{origin:'week_additional'}),
        }})}>
        <View style={styles.objectCopy}>
          <Text style={[styles.creationTitle,{color:blocked?palette.textMuted:palette.onAccent}]}>{planItemId?(prepared?'Modifier cette séance':'Composer cette séance'):'Composer une nouvelle séance'}</Text>
          <Text style={[styles.creationSubtitle,{color:blocked?palette.textMuted:palette.onAccent}]}>{blocked?'5 séances déjà prévues':planItemId?(prepared?'Reprendre ta composition':'Personnaliser cette proposition'):'Avec UGEROD'}</Text>
        </View>
        <Ionicons name="arrow-forward" size={19} color={blocked?palette.textMuted:palette.onAccent}/>
      </Pressable>
      {!planItemId?<View style={styles.creationSecondaryRow}>
        <Pressable accessibilityRole="button" accessibilityState={{disabled:plannedLater}} disabled={plannedLater} style={[styles.creationSecondary,{borderColor:palette.border,backgroundColor:palette.surface}]}
          onPress={() => router.push({ pathname: '/workout/builder', params: { date: dateKey, entry: 'week_free' } })}>
          <Text style={[styles.creationTitle,{color:plannedLater?palette.textMuted:palette.text,textAlign:'center'}]}>Créer librement</Text>
          <Text style={[styles.creationSubtitle,{color:palette.textMuted,textAlign:'center'}]}>{plannedLater?'Non disponible':'De A à Z'}</Text>
        </Pressable>
        <Pressable accessibilityRole="button" style={[styles.creationSecondary,{borderColor:palette.border,backgroundColor:palette.surface}]} onPress={() => onImport?.(dateKey)}>
          <Text style={[styles.creationTitle,{color:palette.text,textAlign:'center'}]}>Importer</Text>
          <Text style={[styles.creationSubtitle,{color:palette.textMuted,textAlign:'center'}]}>Modèle ou partage</Text>
        </Pressable>
      </View>:null}
    </View>
  );
}

function IntentDetails({ item, dateKey, palette, onImport, readOnly = false, futureWeek = false }) {
  const profile = item?.hasComposerDraft ? {} : getIntentProfile(item);
  return (
    <View style={[styles.detailPanel, { borderColor: palette.border }]}> 
      {profile.description ? (
        <Text style={[styles.detailBody, { color: palette.textMuted }]}>{profile.description}</Text>
      ) : null}
      {profile.why?.text ? (
        <View style={styles.detailSection}>
          <Text style={[styles.detailLabel, { color: palette.textMuted }]}>{profile.why.title.toUpperCase()}</Text>
          <Text style={[styles.explanationText, { color: palette.text }]}>{profile.why.text}</Text>
        </View>
      ) : null}
      {profile.examples?.length > 0 ? (
        <View style={styles.detailSection}>
          <Text style={[styles.detailLabel, { color: palette.textMuted }]}>EXERCICES QUI POURRAIENT APPARAÎTRE</Text>
          <View style={{gap:4}}>{profile.examples.map((example,index)=><ExerciseName key={index} exercise={example} fallback={typeof example==='string'?example:example?.name??example?.exercise_name??example?.display_name??'Exercice'} style={[styles.exercisePreviewLine,{color:palette.text}]}/>)}</View>
        </View>
      ) : null}
      {profile.coachAdvice?.text ? (
        <View style={[styles.coachTip, { backgroundColor: palette.accentSoft, borderColor: palette.border }]}> 
          <Ionicons name="bulb-outline" size={18} color={palette.accent} />
          <View style={styles.coachTipText}>
            <Text style={[styles.coachTipTitle, { color: palette.text }]}>CONSEIL DU COACH</Text>
            <Text style={[styles.coachTipBody, { color: palette.textMuted }]}>{profile.coachAdvice.text}</Text>
          </View>
        </View>
      ) : null}
      {!readOnly?<CreationActions
        dateKey={dateKey}
        planItemId={item?.planItemId ?? null}
        prepared={item?.hasComposerDraft}
        futureWeek={futureWeek}
        palette={palette}
        onImport={onImport}
      />:null}
    </View>
  );
}

function SessionDetails({ item, exercises, palette, onOpen, opening, readOnly = false }) {
  const preview = Array.isArray(exercises) ? exercises.slice(0, 6) : [];
  return (
    <View style={[styles.detailPanel, { borderColor: palette.border }]}> 
      {preview.length > 0 ? (
        <View style={styles.detailSection}>
          <Text style={[styles.detailLabel, { color: palette.textMuted }]}>DANS LA SÉANCE</Text>
          <View style={{gap:5}}>{preview.map((exercise,index)=><ExerciseName key={exercise.exerciseId??exercise.exercise_id??exercise.id??index} exercise={exercise} style={[styles.exercisePreviewLine,{color:palette.text}]}/>)}</View>
        </View>
      ) : (
        <Text style={[styles.detailBody,{color:palette.textMuted}]}>Aucun aperçu disponible.</Text>
      )}
      {!readOnly && item?.displayState !== 'REALISEE' ? (
        <View style={{ marginTop: 15 }}>
          <ActionButton
            label={opening ? 'OUVERTURE…' : item?.displayState === 'ACTIVE' ? 'REPRENDRE LA SÉANCE' : 'OUVRIR LA SÉANCE'}
            icon={item?.displayState === 'ACTIVE' ? 'play-outline' : 'arrow-forward-outline'}
            primary
            palette={palette}
            onPress={() => !opening && onOpen?.(item)}
          />
        </View>
      ) : null}
    </View>
  );
}

function weekItemStateLabel(item) {
  if (item?.displayState === 'REALISEE') return 'Réalisée';
  if (item?.displayState === 'ACTIVE') return 'En cours';
  return isBuiltSession(item) ? 'Prête' : item?.hasComposerDraft ? 'Préparée' : 'À composer';
}

function WeekObject({
  item, index, expanded, moving, exercises, palette, onToggle, onImport, isToday, isPast, futureWeek,
  onDragStart, onDragMove, onDragDrop, onDragCancel, onOpenSession, openingSessionId,
  onRequestRemove, removingItemId,
}) {
  const built = isBuiltSession(item);
  const done = item?.displayState === 'REALISEE';
  const hero = isToday && !done;
  const meta = getMeta(item);
  const foreground = hero ? palette.onAccent : isPast || done ? palette.pastText : palette.text;
  const secondary = hero ? palette.onAccent : palette.textMuted;
  return (
    <View style={[styles.objectWrap, moving && styles.objectMoving]}>
      <View style={[styles.weekObject, hero && styles.todayObject, hero && {backgroundColor: palette.accent}]}>
        <Pressable style={styles.objectPressArea} onPress={onToggle} accessibilityRole="button" accessibilityState={{expanded}}>
          <View style={styles.objectCopy}>
            <Text style={[styles.objectState, {color: secondary}]}>{hero ? 'AUJOURD’HUI · ' : ''}{weekItemStateLabel(item).toUpperCase()}</Text>
            <Text style={[styles.sessionObjectTitle, {color: foreground}]}>{getShortSummary(item)}</Text>
            {meta.length > 0 ? <Text style={[styles.objectMeta, {color: secondary}]}>{meta.join('  ·  ')}</Text> : null}
            {hero ? <Text style={[styles.todayAction, {color: foreground}]}>{expanded?'Masquer les détails':built?'Voir ma séance':'Voir la proposition'}</Text> : null}
          </View>
          <Ionicons name={done&&!expanded?'checkmark':expanded?'chevron-up':'chevron-down'} size={19} color={done&&!expanded?(isPast?palette.pastText:palette.accent):foreground}/>
        </Pressable>
        {!isPast?<DragHandle item={item} palette={hero?{...palette,textMuted:palette.onAccent,border:palette.onAccent}:palette}
          disabled={moving || removingItemId === item?.planItemId}
          onStart={onDragStart} onMove={onDragMove} onDrop={onDragDrop} onCancel={onDragCancel}/>:null}
      </View>
      {expanded ? (
        <>
          {built ? <SessionDetails item={item} exercises={exercises} palette={palette} onOpen={onOpenSession} opening={openingSessionId === item?.sessionId} readOnly={isPast||futureWeek}/>
            : <IntentDetails item={item} dateKey={item.recommendedDate} palette={palette} onImport={onImport} readOnly={isPast} futureWeek={futureWeek}/>}
          {isToday&&!built&&item?.hasComposerDraft?<Pressable accessibilityRole="button" style={[styles.creationPrimary,{backgroundColor:palette.accent,borderColor:palette.accent}]} onPress={()=>router.push({pathname:'/workout/preparation',params:{date:item.recommendedDate,planItemId:item.planItemId}})}>
            <Text style={[styles.creationTitle,{color:palette.onAccent,flex:1}]}>Préparer cette séance</Text><Ionicons name="arrow-forward" size={19} color={palette.onAccent}/>
          </Pressable>:null}
          {!isPast&&canRemoveWeekItem(item)?<View style={styles.contextActions}>
            <RemoveButton item={item} palette={palette} disabled={moving || removingItemId === item?.planItemId} onPress={onRequestRemove}/>
          </View>:null}
        </>
      ) : null}
    </View>
  );
}

function EmptyDay({ dateKey, expanded, isPast = false, isToday = false, palette, onToggle, onImport, atLimit = false, futureWeek = false }) {
  if (isPast) return <View style={styles.emptyDayWrap}><Text style={[styles.emptyDayText,{color:palette.textMuted}]}>Aucune séance</Text></View>;
  return (
    <View style={styles.emptyDayWrap}>
      <Pressable style={[styles.emptyDayPress,isToday&&styles.todayObject,isToday&&{backgroundColor:palette.accent}]} onPress={onToggle} accessibilityRole="button" accessibilityState={{expanded}}>
        <View style={styles.objectCopy}>
          {isToday?<Text style={[styles.objectState,{color:palette.onAccent}]}>AUJOURD’HUI</Text>:null}
          <Text style={[styles.emptyDayText, { color: isToday?palette.onAccent:palette.textMuted }]}>Rien de prévu</Text>
        </View>
        <Ionicons name={expanded?'chevron-up':'add'} size={19} color={isToday?palette.onAccent:palette.textMuted}/>
      </Pressable>
      {expanded ? <View style={[styles.emptyActionsPanel,{borderColor:palette.border}]}><CreationActions dateKey={dateKey} palette={palette} onImport={onImport} atLimit={atLimit} futureWeek={futureWeek}/></View>:null}
    </View>
  );
}

function DaySection({
  day, palette, todayKey, expandedKey, movingItemId, exercisePreviews, dropTarget, atLimit, futureWeek,
  registerDayRef, onToggleItem, onToggleEmpty, onImport,
  onDragStart, onDragMove, onDragDrop, onDragCancel, onOpenSession, openingSessionId,
  onRequestRemove, removingItemId,
}) {
  const isToday = day.key === todayKey;
  const isPast = day.key < todayKey;
  const isTarget = dropTarget === day.key;
  return (
    <View
      ref={(node) => registerDayRef(day.key, node)}
      collapsable={false}
      style={[
        styles.daySection,
        { borderBottomColor: palette.border },
        isPast && { backgroundColor: palette.pastDay },
        isTarget && { backgroundColor: palette.dropTarget },
      ]}
    >
      <Pressable
        style={styles.dayDateColumn}
        onPress={() => {
          if (day.items.length > 0) onToggleItem(day.items[0], 0);
          else if (!isPast) onToggleEmpty(day.key);
        }}
        accessibilityRole="button"
        disabled={isPast&&day.items.length===0}
        accessibilityState={{disabled:isPast&&day.items.length===0}}
      >
        <Text style={[styles.dayName, { color: isToday ? palette.todayDate : palette.textMuted }]}>{day.label}</Text>
        <View style={[
          styles.dayNumberWrap,
        ]}> 
          <Text style={[styles.dayNumber, { color: isToday ? palette.todayDate : isPast ? palette.pastText : palette.text }]}>{day.date.getDate()}</Text>
        </View>
        {isToday?<View style={[styles.todayDateMarker,{backgroundColor:palette.orange}]} accessible={false}/>:null}
      </Pressable>
      <View style={styles.dayContent}>
        {day.items.length === 0 ? (
          <EmptyDay
            dateKey={day.key}
            expanded={expandedKey === `empty:${day.key}`}
            isPast={isPast}
            isToday={isToday}
            atLimit={atLimit}
            futureWeek={futureWeek}
            palette={palette}
            onToggle={() => onToggleEmpty(day.key)}
            onImport={onImport}
          />
        ) : day.items.map((item, index) => {
          const key = getObjectKey(item, index);
          return (
            <WeekObject
              key={key}
              item={item}
              index={index}
              isToday={isToday}
              isPast={isPast}
              futureWeek={futureWeek}
              expanded={expandedKey === `item:${key}`}
              moving={movingItemId === item.planItemId}
              exercises={exercisePreviews[item.sessionId] ?? []}
              palette={palette}
              onToggle={() => onToggleItem(item, index)}
              onImport={onImport}
              onDragStart={onDragStart}
              onDragMove={onDragMove}
              onDragDrop={onDragDrop}
              onDragCancel={onDragCancel}
              onOpenSession={onOpenSession}
              openingSessionId={openingSessionId}
              onRequestRemove={onRequestRemove}
              removingItemId={removingItemId}
            />
          );
        })}
        {!isPast&&day.items.length>0?<View>
          <Pressable accessibilityRole="button" disabled={atLimit} accessibilityState={{disabled:atLimit,expanded:expandedKey===`empty:${day.key}`}} style={[styles.addDayAction,{borderColor:palette.border,backgroundColor:palette.surface}]} onPress={()=>onToggleEmpty(day.key)}>
            <Ionicons name="add" size={18} color={atLimit?palette.textMuted:palette.accent}/><Text style={[styles.creationTitle,{color:atLimit?palette.textMuted:palette.text,flex:1}]}>Ajouter une séance</Text>{atLimit?<Text style={[styles.creationSubtitle,{color:palette.textMuted}]}>Limite de 5</Text>:<Ionicons name={expandedKey===`empty:${day.key}`?'chevron-up':'chevron-down'} size={17} color={palette.textMuted}/>}
          </Pressable>
          {!atLimit&&expandedKey===`empty:${day.key}`?<CreationActions dateKey={day.key} palette={palette} onImport={onImport} atLimit={atLimit} futureWeek={futureWeek}/>:null}
        </View>:null}
      </View>
    </View>
  );
}

function nextWeekRange(weekStart) {
  const start = parseDateKey(weekStart) ?? startOfMonday();
  start.setDate(start.getDate()+7);
  const end = new Date(start);
  end.setDate(start.getDate()+6);
  return {start:toLocalDateKey(start),end:toLocalDateKey(end)};
}

function RemoveSessionModal({ item, visible, palette, removing, errorMessage, onClose, onConfirm }) {
  return (
    <Modal visible={visible} animationType="fade" transparent onRequestClose={() => !removing && onClose?.()}>
      <Pressable style={styles.modalBackdrop} onPress={() => !removing && onClose?.()}>
        <Pressable style={[styles.removeSheet, { backgroundColor: palette.surfaceRaised, borderColor: palette.border }]} onPress={(event) => event?.stopPropagation?.()}>
          <View style={[styles.removeIconWrap, { backgroundColor: palette.accentSoft }]}>
            <Ionicons name="trash-outline" size={21} color={palette.orange} />
          </View>
          <Text style={[styles.removeTitle, { color: palette.text }]}>RETIRER CETTE SÉANCE ?</Text>
          <Text style={[styles.removeText, { color: palette.textMuted }]}>
            {item ? getShortSummary(item) : 'Cette séance'} disparaîtra de ta semaine. Aucun retard ni dette d’entraînement ne sera créé.
          </Text>
          {errorMessage ? (
            <Text
              accessibilityLiveRegion="polite"
              style={[styles.removeText, { color: palette.orange, marginTop: 12 }]}
            >{errorMessage}</Text>
          ) : null}
          <View style={styles.removeActions}>
            <TouchableOpacity style={[styles.removeCancel, { borderColor: palette.border }]} disabled={removing} onPress={(event) => { event?.stopPropagation?.(); onClose?.(); }}>
              <Text style={[styles.removeCancelText, { color: palette.text }]}>ANNULER</Text>
            </TouchableOpacity>
            <TouchableOpacity style={[styles.removeConfirm, { backgroundColor: palette.orange }]} disabled={removing} onPress={(event) => { event?.stopPropagation?.(); onConfirm?.(); }}>
              <Text style={[styles.removeConfirmText, { color: '#FFFFFF' }]}>{removing ? 'RETRAIT…' : 'RETIRER'}</Text>
            </TouchableOpacity>
          </View>
        </Pressable>
      </Pressable>
    </Modal>
  );
}

function ImportModal({ visible, dateKey, palette, shareValue, onShareValueChange, onClose }) {
  return (
    <Modal visible={visible} animationType="slide" transparent onRequestClose={onClose}>
      <Pressable style={styles.modalBackdrop} onPress={onClose}>
        <Pressable
          style={[styles.importSheet, { backgroundColor: palette.surfaceRaised, borderColor: palette.border }]}
          onPress={() => {}}
        >
          <View style={styles.sheetHandle} />
          <Text style={[styles.sheetTitle, { color: palette.text }]}>IMPORTER UNE SÉANCE</Text>
          <Text style={[styles.sheetIntro, { color: palette.textMuted }]}>Choisis une séance déjà enregistrée ou utilise un partage reçu.</Text>
          <TouchableOpacity
            style={[styles.importSourceButton, { borderColor: palette.border }]}
            onPress={() => {
              onClose();
              router.push({ pathname: '/(tabs)/library', params: { section: 'models', importDate: dateKey ?? '' } });
            }}
          >
            <View style={[styles.importSourceIcon, { backgroundColor: palette.accentSoft }]}> 
              <Ionicons name="bookmark-outline" size={19} color={palette.accent} />
            </View>
            <View style={styles.importSourceCopy}>
              <Text style={[styles.importSourceTitle, { color: palette.text }]}>Mes modèles</Text>
              <Text style={[styles.importSourceText, { color: palette.textMuted }]}>Reprendre une séance que tu as déjà enregistrée.</Text>
            </View>
            <Ionicons name="chevron-forward" size={18} color={palette.textMuted} />
          </TouchableOpacity>
          <View style={[styles.shareBlock, { borderColor: palette.border }]}> 
            <View style={styles.shareHeader}>
              <View style={[styles.importSourceIcon, { backgroundColor: palette.accentSoft }]}> 
                <Ionicons name="link-outline" size={19} color={palette.accent} />
              </View>
              <View style={styles.importSourceCopy}>
                <Text style={[styles.importSourceTitle, { color: palette.text }]}>Lien ou code de partage</Text>
                <Text style={[styles.importSourceText, { color: palette.textMuted }]}>Colle un lien UGEROD ou saisis un code reçu.</Text>
              </View>
            </View>
            <TextInput
              value={shareValue}
              onChangeText={onShareValueChange}
              placeholder="Lien ou code"
              placeholderTextColor={palette.textMuted}
              autoCapitalize="none"
              autoCorrect={false}
              style={[styles.shareInput, { color: palette.text, borderColor: palette.border, backgroundColor: palette.bg }]}
            />
            <Text style={[styles.shareFootnote, { color: palette.textMuted }]}>Import par lien ou code bientôt disponible.</Text>
          </View>
          <TouchableOpacity style={[styles.sheetCloseButton, { borderColor: palette.border }]} onPress={onClose}>
            <Text style={[styles.sheetCloseText, { color: palette.text }]}>FERMER</Text>
          </TouchableOpacity>
        </Pressable>
      </Pressable>
    </Modal>
  );
}

export default function PlanningScreen() {
  const params=useLocalSearchParams();
  const raw=Array.isArray(params.trainingSection)?params.trainingSection[0]:params.trainingSection;
  const section=['programmes','routines'].includes(raw)?raw:'week';
  const header=<TrainingNavigation section={section} onSelect={next=>{if(next!==section)router.setParams({trainingSection:next,routineId:'',section:'mine',create:'0',action:''});}}/>;
  if(section==='programmes')return <ProgramsScreen trainingHeader={header}/>;
  if(section==='routines')return <RoutinesScreen trainingHeader={header}/>;
  return <WeekPlanningScreen trainingHeader={header}/>;
}

function WeekPlanningScreen({trainingHeader}) {
  const { isDark, colors } = useUgerodTheme();
  const { setGeneratedWorkout } = useWorkout();
  const params = useLocalSearchParams();
  const action = Array.isArray(params?.action) ? params.action[0] : params?.action;
  const [contract, setContract] = useState(null);
  const [exercisePreviews, setExercisePreviews] = useState({});
  const [loading, setLoading] = useState(true);
  const [refreshing, setRefreshing] = useState(false);
  const [error, setError] = useState(null);
  const [expandedKey, setExpandedKey] = useState(null);
  const [draggingItem, setDraggingItem] = useState(null);
  const [dragY, setDragY] = useState(null);
  const [dropTargetDate, setDropTargetDate] = useState(null);
  const [movingItemId, setMovingItemId] = useState(null);
  const [openingSessionId, setOpeningSessionId] = useState(null);
  const [openingToday,setOpeningToday]=useState(false);
  const openingTodayRef=useRef(false);
  const [moveFeedback, setMoveFeedback] = useState(null);
  const [importDay, setImportDay] = useState(null);
  const [shareValue, setShareValue] = useState('');
  const [nextWeekOpen, setNextWeekOpen] = useState(()=>{
    const target=Array.isArray(params?.week)?params.week[0]:params?.week;
    return target===nextWeekRange(toLocalDateKey(startOfMonday())).start?target:null;
  });
  const readSequence=useRef(0);
  const scrollRef=useRef(null);
  const mutationBusy=useRef(false);
  const interactionVersion=useRef(0);
  const [removeItem, setRemoveItem] = useState(null);
  const [removingItemId, setRemovingItemId] = useState(null);
  const [removeErrorMessage, setRemoveErrorMessage] = useState(null);
  const dayRefs = useRef({});
  const dayRects = useRef({});
  const feedbackTimerRef = useRef(null);

  const palette = useMemo(() => ({
    bg: colors.background, surface: colors.surface, surfaceRaised: colors.surfaceElevated,
    border: colors.border, text: colors.text, textMuted: colors.textSecondary,
    accent: colors.accent, accentSoft: colors.accentSoft, orange: colors.secondaryAccent,
    onAccent: colors.textOnAccent, intent: colors.textSecondary, intentSoft: colors.surface,
    session: colors.accent, done: colors.textSecondary, dropTarget: colors.accentSoft,
    pastDay: colors.surface, pastText: colors.textMuted,
    todayDate: isDark ? colors.secondaryAccent : colors.text,
  }), [colors, isDark]);

  useEffect(() => {
    if (action === 'new') router.replace('/workout/builder');
  }, [action]);

  useEffect(() => () => {
    if (feedbackTimerRef.current) clearTimeout(feedbackTimerRef.current);
  }, []);

  const loadWeek = useCallback(async ({ refresh = false } = {}) => {
    const request=++readSequence.current;
    const interaction=interactionVersion.current;
    if (action === 'new') return;
    if (refresh) setRefreshing(true); else setLoading(true);
    setError(null);
    try {
      const result = await getWeekReadContract(getWeekViewDate(nextWeekOpen));
      if(request!==readSequence.current)return;
      setContract(result);
      const sessionIds = (result?.visibleItems ?? []).map((item) => item?.sessionId).filter(Boolean);
      try {
        const previews=await getWeekSessionExercisePreviews(sessionIds);
        if(request===readSequence.current)setExercisePreviews(previews);
      } catch (previewError) {
        console.warn('[MaSemaine] exercise preview failed', previewError);
        if(request===readSequence.current)setExercisePreviews({});
      }
      if(result?.anticipatedActivationPending&&request===readSequence.current){
        // Review separately from the calendar read. Never replace a newly edited
        // or different week with a late response.
        void activateAnticipatedWeek().then(async outcome=>{
          const stillCurrent=()=>request===readSequence.current&&interaction===interactionVersion.current&&!mutationBusy.current;
          if(!['ACTIVATED','NOT_PENDING'].includes(outcome?.status)||!stillCurrent())return;
          const updated=await getWeekReadContract(getWeekViewDate(nextWeekOpen));
          if(stillCurrent()&&updated?.weekStart===result.weekStart)setContract(updated);
        }).catch(reason=>console.warn('[MaSemaine] anticipated activation deferred',reason));
      }
    } catch (loadError) {
      console.warn('[MaSemaine] week_read_contract_v2 failed', loadError);
      if(request===readSequence.current)setError(loadError);
    } finally {
      if(request===readSequence.current){setLoading(false);setRefreshing(false);}
    }
  }, [action,nextWeekOpen]);

  useFocusEffect(useCallback(() => { loadWeek(); return ()=>{readSequence.current+=1;}; }, [loadWeek]));

  const switchWeek = useCallback((target)=>{
    if(mutationBusy.current||draggingItem||movingItemId||removingItemId||openingSessionId)return;
    readSequence.current+=1;setExpandedKey(null);setContract(null);setExercisePreviews({});setError(null);setMoveFeedback(null);setLoading(true);setRefreshing(false);setNextWeekOpen(target);router.setParams({week:target??''});scrollRef.current?.scrollTo({y:0,animated:false});
  },[draggingItem,movingItemId,removingItemId,openingSessionId]);

  const visibleItems = useMemo(
    () => (contract?.visibleItems ?? []).filter((item) =>
      item?.surfaceVisibility !== 'CONTEXT_ONLY' &&
      item?.displayState !== 'CLOSED_SILENT'
    ),
    [contract?.visibleItems]
  );
  const weekDays = useMemo(() => buildWeekDays(contract?.weekStart??nextWeekOpen), [contract?.weekStart,nextWeekOpen]);
  const daysWithItems = useMemo(() => buildDaysWithItems(weekDays, visibleItems), [visibleItems, weekDays]);
  const nextRange = useMemo(() => nextWeekRange(contract?.weekStart), [contract?.weekStart]);
  const futureWeek=Boolean(nextWeekOpen&&nextWeekOpen>toLocalDateKey(startOfMonday()));
  const weekRange = useMemo(() => formatWeekRange(contract?.weekStart??nextWeekOpen, contract?.weekEnd??weekDays[6]?.key), [contract?.weekStart,contract?.weekEnd,nextWeekOpen,weekDays]);
  const todayKey = toLocalDateKey(new Date());
  const planningSlotCount = useMemo(
    () => Number.isFinite(contract?.planningSlotCount)
      ? contract.planningSlotCount
      : (contract?.items ?? []).filter((item) =>
          !['skipped', 'unrealized'].includes(String(item?.lifecycleStatus ?? '').toLowerCase())
        ).length,
    [contract?.items, contract?.planningSlotCount]
  );

  const registerDayRef = useCallback((key, node) => { if (node) dayRefs.current[key] = node; }, []);

  const measureDays = useCallback(() => {
    const next = {};
    let remaining = weekDays.length;
    if (!remaining) return;
    for (const day of weekDays) {
      const node = dayRefs.current[day.key];
      if (!node?.measureInWindow) { remaining -= 1; continue; }
      node.measureInWindow((x, y, width, height) => {
        next[day.key] = { x, y, width, height };
        remaining -= 1;
        if (remaining <= 0) dayRects.current = next;
      });
    }
  }, [weekDays]);

  const resolveDropTarget = useCallback((pageY) => {
    if (!Number.isFinite(pageY)) return null;
    let nearest = null;
    let nearestDistance = Number.POSITIVE_INFINITY;
    for (const day of weekDays) {
      if (day.key < todayKey) continue;
      const rect = dayRects.current[day.key];
      if (!rect) continue;
      if (pageY >= rect.y && pageY <= rect.y + rect.height) return day.key;
      const distance = Math.abs(pageY - (rect.y + rect.height / 2));
      if (distance < nearestDistance) { nearest = day.key; nearestDistance = distance; }
    }
    return nearestDistance < 90 ? nearest : null;
  }, [todayKey, weekDays]);

  const clearDrag = useCallback(() => {
    setDraggingItem(null); setDragY(null); setDropTargetDate(null);
  }, []);

  const showMoveFeedback = useCallback((text) => {
    if (feedbackTimerRef.current) clearTimeout(feedbackTimerRef.current);
    setMoveFeedback(text);
    feedbackTimerRef.current = setTimeout(() => {
      setMoveFeedback(null); feedbackTimerRef.current = null;
    }, 3600);
  }, []);

  const handleToggleItem = useCallback((item, index = 0) => {
    const key = `item:${getObjectKey(item, index)}`;
    setExpandedKey((current) => current === key ? null : key);
  }, []);

  const handleToggleEmpty = useCallback((dateKey) => {
    const key = `empty:${dateKey}`;
    setExpandedKey((current) => current === key ? null : key);
  }, []);

  const handleDragStart = useCallback((item, pageY) => {
    if (!canMoveWeekItem(item)) return;
    interactionVersion.current+=1;
    measureDays();
    setDraggingItem(item);
    setDragY(pageY);
    setDropTargetDate(item.recommendedDate);
    setExpandedKey(null);
  }, [measureDays]);

  const handleDragMove = useCallback((pageY) => {
    setDragY(pageY);
    setDropTargetDate(resolveDropTarget(pageY));
  }, [resolveDropTarget]);

  const performMove = useCallback(async (item, targetDate) => {
    if (!canMoveWeekItem(item) || !targetDate || item.recommendedDate < todayKey) { clearDrag(); return; }
    if (targetDate < todayKey) {
      clearDrag();
      showMoveFeedback('Impossible de déplacer une séance sur une journée passée.');
      return;
    }
    if (item.recommendedDate === targetDate) { clearDrag(); return; }
    const weekAnchorDate = parseDateKey(contract?.weekStart) ?? new Date();
    // Important: the week anchor selects the week for the mutation, while the
    // surface anchor must stay on the user's current local day. Reusing the
    // Monday weekStart for the read makes expired Monday opportunities visible again.
    const surfaceAnchorDate = getWeekViewDate(contract?.weekStart).anchorDate;
    interactionVersion.current+=1;
    mutationBusy.current=true;
    setMovingItemId(item.planItemId);
    setContract((current) => withOptimisticWeekDate(current, item.planItemId, targetDate));
    clearDrag();
    try {
      const result = await moveWeekPlanItem({ planItemId: item.planItemId, targetDate, anchorDate: weekAnchorDate });
      const refreshed = await getWeekReadContract({ anchorDate: surfaceAnchorDate });
      setContract(refreshed);
      const ids = (refreshed?.visibleItems ?? []).map((entry) => entry?.sessionId).filter(Boolean);
      setExercisePreviews(await getWeekSessionExercisePreviews(ids));
      showMoveFeedback(result.hasCollision
        ? 'Deux séances sont maintenant sur ce jour. UGEROD les garde toutes les deux et tiendra compte de la charge.'
        : 'Jour mis à jour.');
    } catch (moveError) {
      console.warn('[MaSemaine] move failed', moveError);
      try { setContract(await getWeekReadContract({ anchorDate: surfaceAnchorDate })); } catch (refreshError) {
        console.warn('[MaSemaine] recovery refresh failed', refreshError);
      }
      showMoveFeedback('Le déplacement n’a pas été enregistré.');
    } finally {
      setMovingItemId(null);
      mutationBusy.current=false;
    }
  }, [clearDrag, contract?.weekStart, showMoveFeedback, todayKey]);

  const handleDragDrop = useCallback((item, pageY) => {
    performMove(item, resolveDropTarget(pageY) ?? dropTargetDate);
  }, [dropTargetDate, performMove, resolveDropTarget]);

  const handleRemoveWeekItem = useCallback(async () => {
    if (!removeItem?.planItemId || removingItemId || removeItem.recommendedDate < todayKey) return;
    const planItemId = removeItem.planItemId;
    const sessionId = removeItem.sessionId;
    const weekAnchorDate = parseDateKey(contract?.weekStart) ?? new Date();
    const surfaceAnchorDate = getWeekViewDate(contract?.weekStart).anchorDate;
    interactionVersion.current+=1;
    mutationBusy.current=true;

    // Server acknowledgement is the commit boundary. Refresh errors must NOT
    // turn a successful removal into a false "Impossible" message.
    try {
      setRemoveErrorMessage(null);
      setRemovingItemId(planItemId);
      await removeWeekPlanItem({ planItemId, anchorDate: weekAnchorDate });
    } catch (removeRequestError) {
      console.warn('[MaSemaine] removal RPC failed', removeRequestError);
      // A toast behind the modal is invisible; report the error in the sheet.
      setRemoveErrorMessage(weekRemovalFeedback(removeRequestError));
      mutationBusy.current=false;
      return;
    } finally {
      setRemovingItemId(null);
    }

    // Remove from the rendered week as soon as the server confirms success.
    setContract((current) => withConfirmedWeekRemoval(current, planItemId));
    if (sessionId) {
      setExercisePreviews((current) => {
        const next = { ...current };
        delete next[sessionId];
        return next;
      });
    }
    setExpandedKey(null);
    setRemoveItem(null);
    setRemoveErrorMessage(null);
    showMoveFeedback('Séance retirée de ta semaine.');

    // A read/replan can take time; do not undo a successful removal on timeout.
    try {
      const refreshed = await getWeekReadContract({ anchorDate: surfaceAnchorDate });
      setContract(refreshed);
      try {
        const ids = (refreshed?.visibleItems ?? []).map((entry) => entry?.sessionId).filter(Boolean);
        setExercisePreviews(await getWeekSessionExercisePreviews(ids));
      } catch (previewError) {
        console.warn('[MaSemaine] previews after removal unavailable', previewError);
      }
    } catch (refreshError) {
      console.warn('[MaSemaine] post-removal refresh failed, removal is confirmed', refreshError);
      showMoveFeedback('Séance retirée. Actualise Ma semaine pour synchroniser le planning.');
    }
    // Best-effort follow-up: the expensive Coach calculation does not gate
    // SQL removal confirmation, modal closure or the updated week display.
    mutationBusy.current=false;
    // The next week's intentions remain provisional until the transition.
    if(!futureWeek) void replanWeekAfterConfirmedRemoval({
      planItemId, sessionId, anchorDate: weekAnchorDate,
    }).catch((replanError) => {
      console.warn('[MaSemaine] post-commit Coach replan deferred', replanError);
    });
  }, [contract?.weekStart, removeItem, removingItemId, showMoveFeedback, todayKey,futureWeek]);

  const handleOpenSession = useCallback(async (item) => {
    const sessionId = item?.sessionId ?? null;
    if (!sessionId || openingSessionId || futureWeek) return;

    try {
      setOpeningSessionId(sessionId);
      const restored = await reloadWorkoutSession({ sessionId });
      setGeneratedWorkout(restored);
      router.push('/workout/session');
    } catch (openError) {
      console.warn('[MaSemaine] open session failed', openError);
      showMoveFeedback('Impossible d’ouvrir cette séance pour le moment.');
    } finally {
      setOpeningSessionId(null);
    }
  }, [openingSessionId, setGeneratedWorkout, showMoveFeedback,futureWeek]);

  async function trainToday(){
    if(openingTodayRef.current||openingSessionId||mutationBusy.current)return;
    openingTodayRef.current=true;setOpeningToday(true);
    try{
      const data=await getDashboardSnapshot();
      const sessionId=data?.activeSessionToday?.sessionId;
      if(sessionId){
        const restored=await reloadWorkoutSession({sessionId});
        setGeneratedWorkout(restored);
        router.push({pathname:'/workout/session',params:{sessionId}});
      }else router.push('/workout/preparation');
    }catch{showMoveFeedback('Impossible de préparer ta séance. Réessaie.');}
    finally{openingTodayRef.current=false;setOpeningToday(false);}
  }
  if (action === 'new') return <View style={{ flex: 1, backgroundColor: palette.bg }} />;

  return (
    <SafeAreaView style={[styles.safeArea, { backgroundColor: palette.bg }]}> 
      <StatusBar style={isDark ? 'light' : 'dark'} />
      <ScrollView
        ref={scrollRef}
        style={styles.scroll}
        contentContainerStyle={styles.scrollContent}
        showsVerticalScrollIndicator={false}
        scrollEnabled={!draggingItem}
        refreshControl={<RefreshControl refreshing={refreshing} onRefresh={() => loadWeek({ refresh: true })} tintColor={palette.accent} />}
      >
        <View style={styles.contentInner}>
          {trainingHeader}
          <Pressable accessibilityRole="button" disabled={openingToday||Boolean(openingSessionId)} onPress={trainToday}
            style={[styles.creationPrimary,{backgroundColor:palette.accent,borderColor:palette.accent,opacity:openingToday ? .6 : 1}]}>
            <View style={styles.objectCopy}><Text style={[styles.creationTitle,{color:palette.onAccent}]}>Faire une séance</Text><Text style={[styles.creationSubtitle,{color:palette.onAccent}]}>Aujourd’hui</Text></View>
            {openingToday?<ActivityIndicator color={palette.onAccent}/>:<Ionicons name="arrow-forward" size={20} color={palette.onAccent}/>}
          </Pressable>

          <Text style={[styles.rangeLabel,{color:palette.textMuted}]}>{weekRange}</Text>
          {contract && !futureWeek ? <View style={[styles.weekProgress,{borderBottomColor:palette.border}]}>
            <Text style={[styles.completedCount,{color:palette.accent}]}>{String(contract.completedActualCount ?? 0).padStart(2,'0')}</Text>
            <View style={styles.progressCopy}>
              <Text style={[styles.actualLabel,{color:palette.text}]}>{contract.completedActualCount === 1?'Séance réalisée':'Séances réalisées'}</Text>
              <View style={styles.progressSegments} accessible={false}>
                {daysWithItems.map(day=><View key={day.key} style={[styles.progressSegment,{backgroundColor:day.items.some(item=>item.displayState==='REALISEE')?palette.accent:palette.border}]}/>)}
              </View>
            </View>
          </View>:null}

          {(futureWeek||contract?.anticipatedActivationPending)&&contract?<Text style={[styles.futureNotice,{color:palette.textMuted}]}>Les intentions du coach sont provisoires.</Text>:null}

          {moveFeedback ? (
            <View style={[styles.moveFeedback, { backgroundColor: palette.surface, borderColor: palette.border }]} accessibilityLiveRegion="polite">
              <Ionicons name="checkmark-circle-outline" size={17} color={palette.accent} />
              <Text style={[styles.moveFeedbackText, { color: palette.textMuted }]}>{moveFeedback}</Text>
            </View>
          ) : null}

          {loading && !contract ? (
            <View style={styles.feedbackBlock}>
              <ActivityIndicator color={palette.accent} size="small" />
              <Text style={[styles.feedbackText, { color: palette.textMuted }]}>UGEROD prépare ta semaine…</Text>
            </View>
          ) : error && !contract ? (
            <View style={styles.feedbackBlock}>
              <Text style={[styles.feedbackTitle, { color: palette.text }]}>Impossible de charger la semaine.</Text>
              <TouchableOpacity style={[styles.retryButton, { borderColor: palette.border }]} onPress={() => loadWeek()}>
                <Text style={[styles.retryText, { color: palette.text }]}>RÉESSAYER</Text>
              </TouchableOpacity>
            </View>
          ) : (
            <View style={styles.weekList}>
              {daysWithItems.map((day) => (
                <DaySection
                  key={day.key}
                  day={day}
                  palette={palette}
                  todayKey={todayKey}
                  atLimit={planningSlotCount >= 5}
                  futureWeek={futureWeek}
                  expandedKey={expandedKey}
                  movingItemId={movingItemId}
                  exercisePreviews={exercisePreviews}
                  dropTarget={dropTargetDate}
                  registerDayRef={registerDayRef}
                  onToggleItem={handleToggleItem}
                  onToggleEmpty={handleToggleEmpty}
                  onImport={(dateKey) => { setImportDay(dateKey); setShareValue(''); }}
                  onDragStart={handleDragStart}
                  onDragMove={handleDragMove}
                  onDragDrop={handleDragDrop}
                  onDragCancel={clearDrag}
                  onOpenSession={handleOpenSession}
                  openingSessionId={openingSessionId}
                  onRequestRemove={(item) => {
                    setRemoveErrorMessage(null);
                    setRemoveItem(item);
                  }}
                  removingItemId={removingItemId}
                />
              ))}
            </View>
          )}

          {nextWeekOpen?<Pressable accessibilityRole="button" onPress={()=>switchWeek(null)}
            style={[styles.nextWeekButton,{borderColor:palette.border,backgroundColor:palette.surface}]}>
            <Ionicons name="arrow-back" size={20} color={palette.text}/>
            <Text style={[styles.creationTitle,{color:palette.text}]}>Revenir à cette semaine</Text>
          </Pressable>:!loading && contract ? (
            <Pressable accessibilityRole="button" accessibilityLabel="Préparer ma semaine suivante"
              disabled={Boolean(draggingItem||movingItemId||removingItemId)}
              onPress={()=>switchWeek(nextRange.start)}
              style={[styles.nextWeekButton,{borderColor:palette.border,backgroundColor:palette.surface}]}>
              <View style={styles.objectCopy}>
                <Text style={[styles.creationSubtitle,{color:palette.textMuted}]}>{formatWeekRange(nextRange.start,nextRange.end)}</Text>
                <Text style={[styles.nextWeekTitle,{color:palette.text}]}>PRÉPARER MA SEMAINE</Text>
                <Text style={[styles.creationSubtitle,{color:palette.textMuted}]}>Semaine suivante</Text>
              </View>
              <Ionicons name="arrow-forward" size={22} color={palette.text}/>
            </Pressable>
          ):null}
        </View>
      </ScrollView>

      {draggingItem ? (
        <View pointerEvents="none" style={[
          styles.dragGhost,
          { top: Math.max(72, Number(dragY ?? 120) - 38), backgroundColor: palette.surfaceRaised, borderColor: palette.accent },
        ]}> 
          <View style={styles.dragGhostCopy}>
            <Text style={[styles.dragGhostTitle, { color: palette.text }]} numberOfLines={1}>{getShortSummary(draggingItem)}</Text>
            <Text style={[styles.dragGhostMeta, { color: palette.textMuted }]}> 
              {dropTargetDate
                ? `Déplacer vers ${daysWithItems.find((day) => day.key === dropTargetDate)?.label ?? ''} ${daysWithItems.find((day) => day.key === dropTargetDate)?.date.getDate() ?? ''}`
                : 'Choisis un jour'}
            </Text>
          </View>
          <DragDots color={palette.textMuted} />
        </View>
      ) : null}

      <RemoveSessionModal
        visible={Boolean(removeItem)}
        item={removeItem}
        palette={palette}
        removing={Boolean(removingItemId)}
        errorMessage={removeErrorMessage}
        onClose={() => {
          if (!removingItemId) {
            setRemoveItem(null);
            setRemoveErrorMessage(null);
          }
        }}
        onConfirm={handleRemoveWeekItem}
      />

      <ImportModal
        visible={Boolean(importDay)}
        dateKey={importDay}
        palette={palette}
        shareValue={shareValue}
        onShareValueChange={setShareValue}
        onClose={() => { setImportDay(null); setShareValue(''); }}
      />
    </SafeAreaView>
  );
}

const styles = StyleSheet.create({
  safeArea: { flex: 1 },
  scroll: { flex: 1 },
  scrollContent: { flexGrow: 1, paddingBottom: 46 },
  contentInner: { width: '100%', maxWidth: 760, alignSelf: 'center', paddingHorizontal: 20, paddingTop: 14 },
  header: { flexDirection:'row',alignItems:'center',justifyContent:'space-between',gap:12 },
  backButton: { width:44,height:44,alignItems:'center',justifyContent:'center' },
  headerText: { flex: 1, minWidth: 0 },
  title: { fontFamily: fontFamilies.display, fontSize: 38, lineHeight: 41, letterSpacing: 1.4 },
  profileButton: { width:52,height:44,alignItems:'center',justifyContent:'center' },
  brandIcon:{width:46,height:38},
  rangeLabel: { fontFamily:fontFamilies.medium,fontSize:13,lineHeight:19,marginTop:10 },
  actualLabel: { fontFamily:fontFamilies.semiBold,fontSize:13,lineHeight:19 },
  weekProgress:{flexDirection:'row',alignItems:'center',gap:18,paddingVertical:16,borderBottomWidth:1},
  completedCount:{fontFamily:fontFamilies.display,fontSize:54,lineHeight:58},
  progressCopy:{flex:1,gap:8},
  progressSegments:{flexDirection:'row',gap:5},
  progressSegment:{flex:1,height:5,borderRadius:3},
  weekList: { width: '100%' },
  daySection: { flexDirection:'row',paddingVertical:12,borderBottomWidth:1,gap:8 },
  dayDateColumn: { width:45,alignItems:'center',paddingTop:4 },
  dayName: { fontFamily:fontFamilies.semiBold,fontSize:11,lineHeight:15,letterSpacing:0.7 },
  dayNumberWrap:{minWidth:40,alignItems:'center',justifyContent:'center'},
  dayNumber:{fontFamily:fontFamilies.display,fontSize:34,lineHeight:38},
  todayDateMarker:{height:3,width:20,borderRadius:2,marginTop:3},
  dayContent: { flex: 1, minWidth: 0, gap: 9 },
  objectWrap: { width: '100%' },
  objectMoving: { opacity: 0.48 },
  weekObject:{minHeight:66,flexDirection:'row',alignItems:'stretch'},
  todayObject:{borderRadius:12,paddingHorizontal:10,paddingVertical:7},
  objectState:{fontFamily:fontFamilies.semiBold,fontSize:10,lineHeight:15,letterSpacing:0.6},
  todayAction:{fontFamily:fontFamilies.semiBold,fontSize:13,lineHeight:19,marginTop:8},
  objectPressArea:{flex:1,minWidth:0,flexDirection:'row',alignItems:'center',paddingVertical:8,paddingHorizontal:3,gap:8},
  objectCopy: { flex: 1, minWidth: 0 },
  sessionObjectTitle:{fontFamily:fontFamilies.display,fontSize:25,lineHeight:28,letterSpacing:0.5,marginTop:2},
  objectMeta:{fontFamily:fontFamilies.medium,fontSize:12,lineHeight:17,marginTop:4},
  dragHandle:{width:36,minHeight:44,alignItems:'center',justifyContent:'center'},
  dragHandleSpacer: { width: 10 },
  removeButton:{minHeight:44,flexDirection:'row',gap:6,alignItems:'center',justifyContent:'center',paddingHorizontal:8},
  removeActionText:{fontFamily:fontFamilies.semiBold,fontSize:12,lineHeight:17},
  contextActions:{alignItems:'flex-end'},
  dragDots: { width: 14, height: 22, flexDirection: 'row', flexWrap: 'wrap', justifyContent: 'space-between', alignContent: 'space-between' },
  dragDot: { width: 4, height: 4, borderRadius: 2, marginHorizontal: 1, marginVertical: 1.5 },
  emptyDayWrap: { minHeight: 52, justifyContent: 'center' },
  emptyDayPress:{minHeight:52,flexDirection:'row',alignItems:'center',justifyContent:'space-between',paddingHorizontal:6,gap:8},
  emptyDayText: { fontFamily: fontFamilies.medium, fontSize: 13, lineHeight: 19 },
  detailPanel: { marginTop: 9, borderTopWidth: 1, paddingTop: 14, paddingHorizontal: 2, paddingBottom: 4 },
  detailBody: { fontFamily: fontFamilies.regular, fontSize: 13, lineHeight: 20 },
  detailSection: { marginTop: 15 },
  detailLabel: { fontFamily: fontFamilies.bold, fontSize: 9, lineHeight: 13, letterSpacing: 1.05, marginBottom: 5 },
  explanationText: { fontFamily: fontFamilies.regular, fontSize: 13, lineHeight: 20 },
  exercisePreviewLine: { fontFamily: fontFamilies.semiBold, fontSize: 13, lineHeight: 20 },
  coachTip: { marginTop: 14, borderWidth: 1, borderRadius: 14, padding: 12, flexDirection: 'row', alignItems: 'flex-start', gap: 10 },
  coachTipText: { flex: 1 },
  coachTipTitle: { fontFamily: fontFamilies.bold, fontSize: 9, lineHeight: 13, letterSpacing: 0.9, marginBottom: 3 },
  coachTipBody: { fontFamily: fontFamilies.regular, fontSize: 12, lineHeight: 18 },
  creationActions: { gap: 8, marginTop: 15 },
  creationPrimary:{minHeight:66,borderWidth:1,borderRadius:12,padding:12,flexDirection:'row',alignItems:'center',gap:10},
  addDayAction:{minHeight:44,flexDirection:'row',alignItems:'center',gap:8,paddingHorizontal:10,borderWidth:1,borderRadius:10},
  creationTitle:{fontFamily:fontFamilies.semiBold,fontSize:13,lineHeight:18},
  creationSubtitle:{fontFamily:fontFamilies.regular,fontSize:11,lineHeight:16,marginTop:3},
  creationSecondaryRow:{flexDirection:'row',gap:8},
  creationSecondary:{flex:1,minWidth:0,minHeight:61,borderWidth:1,borderRadius:12,padding:9,justifyContent:'center',alignItems:'center'},
  nextWeekButton:{marginTop:20,marginBottom:8,borderWidth:1,borderRadius:12,padding:15,flexDirection:'row',alignItems:'center',gap:12},
  nextWeekTitle:{fontFamily:fontFamilies.display,fontSize:25,lineHeight:28,marginTop:4},
  futureNotice:{fontFamily:fontFamilies.regular,fontSize:13,lineHeight:19,marginVertical:16},
  actionButton: { minHeight: 44, borderWidth: 1, borderRadius: 12, flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 8, paddingHorizontal: 14 },
  actionButtonText: { fontFamily: fontFamilies.bold, fontSize: 11, lineHeight: 15, letterSpacing: 0.7 },
  emptyActionsPanel: { borderTopWidth: 1, marginTop: 2, paddingTop: 12, paddingBottom: 4 },
  moveFeedback: { minHeight: 46, borderWidth: 1, borderRadius: 13, flexDirection: 'row', alignItems: 'center', gap: 9, paddingHorizontal: 13, paddingVertical: 10, marginBottom: 4 },
  moveFeedbackText: { flex: 1, fontFamily: fontFamilies.medium, fontSize: 12, lineHeight: 17 },
  feedbackBlock: { minHeight: 220, alignItems: 'center', justifyContent: 'center', gap: 12 },
  feedbackTitle: { fontFamily: fontFamilies.bold, fontSize: 15, lineHeight: 21 },
  feedbackText: { fontFamily: fontFamilies.regular, fontSize: 13, lineHeight: 19 },
  retryButton: { minHeight: 42, borderWidth: 1, borderRadius: 12, paddingHorizontal: 18, alignItems: 'center', justifyContent: 'center' },
  retryText: { fontFamily: fontFamilies.bold, fontSize: 11, lineHeight: 15, letterSpacing: 0.7 },
  dragGhost: { position: 'absolute', left: 78, right: 18, minHeight: 68, zIndex: 500, elevation: 18, borderWidth: 1, borderRadius: 16, paddingHorizontal: 14, paddingVertical: 11, flexDirection: 'row', alignItems: 'center', gap: 12, shadowColor: '#000000', shadowOpacity: 0.2, shadowRadius: 18, shadowOffset: { width: 0, height: 8 } },
  dragGhostCopy: { flex: 1, minWidth: 0 },
  dragGhostTitle: { fontFamily: fontFamilies.bold, fontSize: 13, lineHeight: 18 },
  dragGhostMeta: { fontFamily: fontFamilies.medium, fontSize: 10, lineHeight: 15, marginTop: 3 },
  modalBackdrop: { flex: 1, backgroundColor: 'rgba(0,0,0,0.46)', justifyContent: 'flex-end' },
  importSheet: { width: '100%', maxWidth: 760, alignSelf: 'center', borderTopWidth: 1, borderLeftWidth: 1, borderRightWidth: 1, borderTopLeftRadius: 24, borderTopRightRadius: 24, paddingHorizontal: 20, paddingTop: 10, paddingBottom: 24 },
  sheetHandle: { width: 42, height: 4, borderRadius: 2, backgroundColor: '#929A93', opacity: 0.55, alignSelf: 'center', marginBottom: 15 },
  sheetTitle: { fontFamily: fontFamilies.display, fontSize: 29, lineHeight: 32, letterSpacing: 0.8 },
  sheetIntro: { fontFamily: fontFamilies.regular, fontSize: 13, lineHeight: 20, marginTop: 5, marginBottom: 16 },
  importSourceButton: { minHeight: 76, borderWidth: 1, borderRadius: 15, padding: 12, flexDirection: 'row', alignItems: 'center', gap: 11 },
  importSourceIcon: { width: 38, height: 38, borderRadius: 19, alignItems: 'center', justifyContent: 'center' },
  importSourceCopy: { flex: 1 },
  importSourceTitle: { fontFamily: fontFamilies.bold, fontSize: 13, lineHeight: 18 },
  importSourceText: { fontFamily: fontFamilies.regular, fontSize: 11, lineHeight: 16, marginTop: 2 },
  shareBlock: { borderWidth: 1, borderRadius: 15, padding: 12, marginTop: 10 },
  shareHeader: { flexDirection: 'row', alignItems: 'center', gap: 11 },
  shareInput: { minHeight: 44, borderWidth: 1, borderRadius: 11, paddingHorizontal: 12, fontFamily: fontFamilies.medium, fontSize: 13, marginTop: 12 },
  shareFootnote: { fontFamily: fontFamilies.regular, fontSize: 10, lineHeight: 15, marginTop: 7 },
  sheetCloseButton: { minHeight: 44, borderWidth: 1, borderRadius: 12, alignItems: 'center', justifyContent: 'center', marginTop: 14 },
  sheetCloseText: { fontFamily: fontFamilies.bold, fontSize: 11, lineHeight: 15, letterSpacing: 0.8 },
  removeSheet: { width: '90%', maxWidth: 520, alignSelf: 'center', borderWidth: 1, borderRadius: 22, padding: 20 },
  removeIconWrap: { width: 42, height: 42, borderRadius: 21, alignItems: 'center', justifyContent: 'center', marginBottom: 14 },
  removeTitle: { fontFamily: fontFamilies.display, fontSize: 26, lineHeight: 29, letterSpacing: 0.6 },
  removeText: { fontFamily: fontFamilies.regular, fontSize: 13, lineHeight: 20, marginTop: 7 },
  removeActions: { flexDirection: 'row', gap: 9, marginTop: 18 },
  removeCancel: { flex: 1, minHeight: 44, borderWidth: 1, borderRadius: 12, alignItems: 'center', justifyContent: 'center' },
  removeConfirm: { flex: 1, minHeight: 44, borderRadius: 12, alignItems: 'center', justifyContent: 'center' },
  removeCancelText: { fontFamily: fontFamilies.bold, fontSize: 11, lineHeight: 15, letterSpacing: 0.7 },
  removeConfirmText: { fontFamily: fontFamilies.bold, fontSize: 11, lineHeight: 15, letterSpacing: 0.7 },
});
