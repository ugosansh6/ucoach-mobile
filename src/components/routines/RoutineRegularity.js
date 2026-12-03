import {Ionicons} from '@expo/vector-icons';
import {useEffect, useMemo, useRef, useState} from 'react';
import {AccessibilityInfo, ActivityIndicator, Animated, Modal, Pressable, ScrollView, StyleSheet, Text, View} from 'react-native';
import {SafeAreaView} from 'react-native-safe-area-context';
import {fontFamilies} from '../../constants/typography';
import {useUgerodTheme} from '../../contexts/UgerodThemeContext';
import {localRoutineDate, ROUTINE_DAYS} from '../../services/routineContract';
import {readRoutineGoals, setRoutineGoal} from '../../services/routineGoals';
import {routineCommitments, routineHabitDays, routineHabitPeriod, routineHabitView, routinePracticeById} from '../../services/routineHabitHistory';
import {routinePracticeWeek} from '../../services/routineRegularity';
import {listRoutinesForRegularity, listWeeklyRoutineRealizations} from '../../services/routineService';
import CategoryNavigation from '../navigation/CategoryNavigation';

const periods = [{code: 0, label: 'Semaine'}, {code: 1, label: '1 mois'}, {code: 3, label: '3 mois'}];
const categories = [{code: '', label: 'Toutes'}, {code: 'MOBILITY', label: 'Mobilité'}, {code: 'CORE', label: 'Gainage'},
  {code: 'PHYSIO', label: 'Kiné'}, {code: 'CONDITIONING', label: 'Conditioning'}];
const shortDate = new Intl.DateTimeFormat('fr-FR', {day: 'numeric', month: 'short'});
const fullDate = new Intl.DateTimeFormat('fr-FR', {day: 'numeric', month: 'short', year: 'numeric'});
const namedDay = new Intl.DateTimeFormat('fr-FR', {weekday: 'long', day: 'numeric', month: 'long'});

function formatRange(first, last) {
  return (first.getFullYear() === last.getFullYear() ? shortDate : fullDate).format(first) + ' – ' + fullDate.format(last);
}

function styles(c) {
  const text = {fontFamily: fontFamilies.regular, color: c.text, fontSize: 14, lineHeight: 20};
  return {
    text,
    label: {...text, fontFamily: fontFamilies.semiBold},
    secondary: {...text, fontSize: 12, lineHeight: 17, color: c.textSecondary},
    heading: {fontFamily: fontFamilies.display, color: c.text, fontSize: 30, lineHeight: 34},
    section: {fontFamily: fontFamilies.display, color: c.text, fontSize: 25, lineHeight: 29},
    row: {flexDirection: 'row', alignItems: 'center', gap: 8},
    surface: {backgroundColor: c.surface, borderRadius: 12},
    target: {minHeight: 44, minWidth: 44, alignItems: 'center', justifyContent: 'center'},
  };
}

function IconButton({icon, label, onPress, disabled}) {
  const {colors: c} = useUgerodTheme(), s = styles(c);
  return <Pressable accessibilityRole="button" accessibilityLabel={label} disabled={disabled} onPress={onPress}
    style={({pressed}) => [s.target, s.surface, {opacity: disabled ? 0.4 : pressed ? 0.65 : 1}]}>
    <Ionicons name={icon} color={c.text} size={21} accessible={false}/>
  </Pressable>;
}

function Action({label, accessibilityLabel, onPress, disabled}) {
  const {colors: c} = useUgerodTheme(), s = styles(c);
  return <Pressable accessibilityRole="button" accessibilityLabel={accessibilityLabel} disabled={disabled} onPress={onPress}
    style={({pressed}) => [s.target, {alignSelf: 'flex-start', opacity: disabled || pressed ? 0.55 : 1}]}>
    <Text style={{...s.label, textDecorationLine: 'underline'}}>{label}</Text>
  </Pressable>;
}

function DayChecks({week, dates, showDays = true}) {
  const {colors: c} = useUgerodTheme(), s = styles(c);
  return <View style={{flexDirection: 'row', gap: 3}}>
    {week.days.map(({date, key}) => {
      const completed = dates.has(key);
      return <View key={key} accessible accessibilityLabel={namedDay.format(date) + (completed ? ', réalisée' : ', sans réalisation')}
        style={{flex: 1, minWidth: 0, minHeight: showDays ? 32 : 24, alignItems: 'center', justifyContent: 'center'}}>
        {showDays ? <Text style={s.secondary}>{ROUTINE_DAYS[date.getDay()][0]}</Text> : null}
        {completed ? <Ionicons name="checkmark" color={c.accent} size={16} accessible={false}/> : <View style={{height: 16}}/>}
      </View>;
    })}
  </View>;
}

function CommitmentStats({entry, week, isCurrent}) {
  const {colors: c} = useUgerodTheme(), s = styles(c);
  return <>
    <View style={{...s.row, justifyContent: 'space-between', flexWrap: 'wrap'}}>
      <Text style={s.secondary}>Objectif · {entry.target}/sem</Text>
      <Text style={s.label}>{entry.count}/{entry.target}{isCurrent ? ' cette semaine' : ' réalisés'}</Text>
    </View>
    <DayChecks week={week} dates={entry.dates}/>
    <View style={{...s.row, gap: 16, flexWrap: 'wrap'}}>
      <View style={s.row} accessible accessibilityLabel={entry.streak + ' semaines réussies d’affilée'}>
        <Ionicons name="flame-outline" size={16} color={c.secondaryAccent} accessible={false}/>
        <Text style={s.secondary}>{entry.streak} {entry.streak > 1 ? 'semaines' : 'semaine'}</Text>
      </View>
      <View style={s.row} accessible accessibilityLabel={'Record, ' + entry.record + ' semaines'}>
        <Ionicons name="trophy-outline" size={16} color={c.secondaryAccent} accessible={false}/>
        <Text style={s.secondary}>Record {entry.record}</Text>
      </View>
    </View>
  </>;
}

function HabitHeatmap({range, counts}) {
  const {colors: c} = useUgerodTheme(), s = styles(c);
  const weeks = routineHabitDays(range);
  const days = weeks.flat().filter(day => day.key >= range.start && day.key <= range.end);
  return <View style={{gap: 5}}>
    <Text style={s.secondary}>{formatRange(days[0].date, days[days.length - 1].date)}</Text>
    {weeks[0].map((day, index) => <View key={day.key} style={{flexDirection: 'row', alignItems: 'center', gap: 3}}>
      <Text style={{...s.secondary, width: 14}}>{ROUTINE_DAYS[day.date.getDay()][0]}</Text>
      {weeks.map(week => {
        const cell = week[index];
        const shown = cell.key >= range.start && cell.key <= range.end;
        const count = counts.get(cell.key) ?? 0;
        return <View key={cell.key} accessible={shown}
          accessibilityLabel={shown ? namedDay.format(cell.date) + ', ' + count + (count === 1 ? ' réalisation' : ' réalisations') : undefined}
          style={{flex: 1, minWidth: 0, height: weeks.length > 7 ? 17 : 23, borderRadius: 3,
            backgroundColor: !shown ? c.background : count ? c.accent : c.surfacePressed,
            opacity: count ? (count >= 3 ? 1 : count === 2 ? 0.86 : 0.69) : 1}}/>;
      })}
    </View>)}
  </View>;
}

function WeekHabits({week, rows}) {
  const {colors: c} = useUgerodTheme(), s = styles(c);
  return <View style={{gap: 4}}>
    <View style={s.row}><View style={{flex: 3}}/><View style={{flex: 5, flexDirection: 'row', gap: 3}}>
      {week.days.map(day => <Text key={day.key} style={{...s.secondary, flex: 1, textAlign: 'center'}}>{ROUTINE_DAYS[day.date.getDay()][0]}</Text>)}
    </View></View>
    {rows.map(({routine, dates}) => <View key={routine.id}
      style={{...s.row, minHeight: 33, paddingVertical: 4, borderBottomWidth: StyleSheet.hairlineWidth, borderBottomColor: c.border}}>
      <Text numberOfLines={2} style={{...s.label, flex: 3, fontSize: 12}}>{routine.name}</Text>
      <View style={{flex: 5}}><DayChecks week={week} dates={dates} showDays={false}/></View>
    </View>)}
  </View>;
}

function useReducedMotion() {
  const [reduced, setReduced] = useState(true);
  useEffect(() => {
    let active = true;
    const subscription = AccessibilityInfo.addEventListener('reduceMotionChanged', setReduced);
    AccessibilityInfo.isReduceMotionEnabled().then(value => {if (active) setReduced(value);}).catch(() => {});
    return () => {active = false; subscription?.remove();};
  }, []);
  return reduced;
}

function HabitSection({week, today, routines, byRoutine, reduced, period, category, onPeriod, onCategory}) {
  const {colors: c} = useUgerodTheme(), s = styles(c);
  const transition = useRef(new Animated.Value(1)).current;
  const range = routineHabitPeriod(week, today, period);
  const {rows, counts} = routineHabitView(routines, byRoutine, range, category);

  function changePeriod(value) {
    if (value === period) return;
    transition.stopAnimation();
    transition.setValue(reduced ? 1 : 0);
    onPeriod(value);
    if (!reduced) Animated.timing(transition, {toValue: 1, duration: 270, useNativeDriver: true}).start();
  }

  return <View style={{gap: 5}}>
    <Text accessibilityRole="header" style={s.section}>Mes habitudes</Text>
    <CategoryNavigation label="Période des habitudes" items={periods} value={period} onChange={changePeriod} slideIndicator={!reduced}/>
    <CategoryNavigation label="Catégorie des habitudes" items={categories} value={category} onChange={onCategory} slideIndicator={!reduced}/>
    <Animated.View style={{gap: 8, opacity: transition.interpolate({inputRange: [0, 1], outputRange: [0.55, 1]}),
      transform: [{scaleX: transition.interpolate({inputRange: [0, 1], outputRange: [0.93, 1]})}]}}>
      {period ? <HabitHeatmap range={range} counts={counts}/> : rows.length ? <WeekHabits week={week} rows={rows}/> : null}
      {!rows.length ? <Text style={s.secondary}>Aucune réalisation sur cette période.</Text> : null}
    </Animated.View>
  </View>;
}

export default function RoutineRegularity({ownerId, onClose}) {
  const {colors: c} = useUgerodTheme(), s = styles(c);
  const reduced = useReducedMotion();
  const [offset, setOffset] = useState(0), [attempt, setAttempt] = useState(0), [result, setResult] = useState(null);
  const [period, setPeriod] = useState(0), [category, setCategory] = useState('');
  const [sheet, setSheet] = useState(null), [editTarget, setEditTarget] = useState(1), [editError, setEditError] = useState(false);
  const [saving, setSaving] = useState(false);
  const saveLock = useRef(false);
  const today = localRoutineDate();
  const week = useMemo(() => routinePracticeWeek(new Date(), offset), [today, offset]);
  const currentWeek = useMemo(() => routinePracticeWeek(new Date()), [today]);
  const nextWeek = useMemo(() => routinePracticeWeek(new Date(), 1), [today]);

  useEffect(() => {
    let live = true;
    async function read() {
      const [routines, goals] = await Promise.all([listRoutinesForRegularity(ownerId), readRoutineGoals(ownerId)]);
      const range = routineHabitPeriod(week, today, 3);
      for (const versions of Object.values(goals)) {
        const first = versions[0]?.starts;
        if (first && first < range.start) range.start = first;
      }
      const realizations = await listWeeklyRoutineRealizations(range, ownerId);
      return {routines, goals, byRoutine: routinePracticeById(realizations)};
    }
    read().then(data => {if (live) setResult({week, attempt, data});})
      .catch(() => {if (live) setResult({week, attempt, error: true});});
    return () => {live = false;};
  }, [week, today, ownerId, attempt]);

  const status = result?.week === week && result.attempt === attempt ? result : null;
  const data = status?.data;
  const entries = data ? routineCommitments(data.routines, data.goals, data.byRoutine, week, currentWeek) : [];
  const available = data?.routines.filter(routine => !routine.archived_at && routine.recurrence_days.length && !data.goals[routine.id]);
  const sheetRoutine = data?.routines.find(routine => routine.id === sheet?.id);
  const sheetEntry = entries.find(entry => entry.routine.id === sheet?.id);
  const sheetVersions = sheetRoutine ? data.goals[sheetRoutine.id] : null;
  const reached = entries.filter(entry => entry.reached).length;
  const start = week.days[0].date, end = week.days[6].date;

  function openEditor(routine) {
    setEditTarget(data.goals[routine.id]?.at(-1)?.target ?? 1);
    setEditError(false);
    setSheet({kind: 'edit', id: routine.id});
  }

  async function saveGoal() {
    if (saveLock.current || !sheetRoutine) return;
    saveLock.current = true;
    setSaving(true);
    setEditError(false);
    try {
      const goals = await setRoutineGoal(ownerId, sheetRoutine.id, editTarget, currentWeek.start, nextWeek.start);
      setResult(previous => previous?.data ? {...previous, data: {...previous.data, goals}} : previous);
      setSheet(null);
    } catch {
      setEditError(true);
    } finally {
      setSaving(false);
      saveLock.current = false;
    }
  }

  function dismiss() {
    if (saving) return;
    if (sheet) setSheet(null);
    else onClose();
  }

  return <Modal visible animationType={reduced ? 'none' : 'slide'} presentationStyle="fullScreen" onRequestClose={dismiss}>
    <SafeAreaView style={{flex: 1, backgroundColor: c.background}}>
      <ScrollView contentContainerStyle={{padding: 18, gap: 18}} accessibilityElementsHidden={Boolean(sheet)}
        importantForAccessibility={sheet ? 'no-hide-descendants' : 'auto'} aria-hidden={Boolean(sheet)}>
        <View style={s.row}>
          <IconButton icon="arrow-back" label="Retour à Mes routines" onPress={onClose}/>
          <Text accessibilityRole="header" style={{...s.heading, flex: 1}}>Régularité</Text>
        </View>
        <View style={s.row}>
          <IconButton icon="chevron-back" label="Semaine précédente" onPress={() => setOffset(value => value - 1)}/>
          <Text accessibilityLiveRegion="polite" style={{...s.label, flex: 1, textAlign: 'center'}}>{formatRange(start, end)}</Text>
          <IconButton icon="chevron-forward" label="Semaine suivante" disabled={offset === 0} onPress={() => setOffset(value => Math.min(0, value + 1))}/>
        </View>
        {!status ? <ActivityIndicator accessibilityLabel="Chargement des réalisations" color={c.accent}/> : null}
        {status?.error ? <View>
          <Text accessibilityRole="alert" style={s.text}>Impossible de charger la régularité.</Text>
          <Action label="Réessayer" onPress={() => setAttempt(value => value + 1)}/>
        </View> : null}
        {data ? <>
          <View style={{...s.row, gap: 13, paddingBottom: 9, borderBottomWidth: StyleSheet.hairlineWidth, borderBottomColor: c.border}}>
            <Text style={{...s.heading, fontSize: 43, lineHeight: 46}}>{entries.length ? reached + '/' + entries.length : '—'}</Text>
            <Text style={s.label}>Objectifs atteints</Text>
          </View>
          <View style={{gap: 8}}>
            <Text accessibilityRole="header" style={s.section}>Mes engagements</Text>
            {!entries.length ? <Text style={s.secondary}>Aucun objectif pour cette semaine.</Text> : null}
            {entries.map(entry => {
              const pending = data.goals[entry.routine.id].at(-1);
              return <View key={entry.routine.id} style={s.surface}>
                <Pressable accessibilityRole="button" accessibilityLabel={'Détail de ' + entry.routine.name}
                  accessibilityHint={entry.count + ' sur ' + entry.target + ' jours réalisés'}
                  onPress={() => setSheet({kind: 'detail', id: entry.routine.id})}
                  style={{gap: 4, paddingHorizontal: 12, paddingBottom: 10}}>
                  <Text style={{...s.label, minHeight: 44, paddingVertical: 12,
                    paddingRight: entry.routine.archived_at ? 0 : 68}}>{entry.routine.name}</Text>
                  <CommitmentStats entry={entry} week={week} isCurrent={offset === 0}/>
                  {offset === 0 && !entry.routine.archived_at && pending.starts > currentWeek.start
                    ? <Text style={s.secondary}>Dès le {shortDate.format(nextWeek.days[0].date)} · {pending.target}/sem</Text> : null}
                </Pressable>
                {!entry.routine.archived_at ? <View style={{position: 'absolute', top: 0, right: 12}}>
                  <Action label="Modifier" accessibilityLabel={'Modifier l’objectif de ' + entry.routine.name} onPress={() => openEditor(entry.routine)}/>
                </View> : null}
              </View>;
            })}
            {offset === 0 && available.length ? <Action label="Définir un objectif" onPress={() => setSheet({kind: 'pick'})}/> : null}
          </View>
          <HabitSection week={week} today={today} routines={data.routines} byRoutine={data.byRoutine} reduced={reduced}
            period={period} category={category} onPeriod={setPeriod} onCategory={setCategory}/>
        </> : null}
      </ScrollView>
      {sheet ? <View style={{...StyleSheet.absoluteFillObject, justifyContent: 'flex-end'}} accessibilityViewIsModal>
        <Pressable accessibilityRole="button" accessibilityLabel="Fermer le détail" onPress={dismiss}
          style={{...StyleSheet.absoluteFillObject, backgroundColor: c.shadow, opacity: 0.45}}/>
        <View style={{...s.surface, padding: 18, gap: 10, maxHeight: '75%', margin: 8, backgroundColor: c.background}}>
          <View style={s.row}>
            <Text accessibilityRole="header" style={{...s.heading, flex: 1}}>
              {sheet.kind === 'pick' ? 'Définir un objectif' : sheetRoutine?.name}
            </Text>
            <IconButton icon="close" label="Fermer" disabled={saving} onPress={dismiss}/>
          </View>
          <ScrollView contentContainerStyle={{gap: 8}}>
            {sheet.kind === 'pick' ? available.map(routine => <Action key={routine.id} label={routine.name} onPress={() => openEditor(routine)}/>) : null}
            {sheet.kind === 'detail' && sheetEntry ? <>
              <CommitmentStats entry={sheetEntry} week={week} isCurrent={offset === 0}/>
              {!sheetRoutine.archived_at ? <Action label="Modifier" onPress={() => openEditor(sheetRoutine)}/> : null}
            </> : null}
            {sheet.kind === 'edit' ? <>
              <Text style={s.label}>Jours de pratique par semaine</Text>
              <View style={s.row}>
                <IconButton icon="remove" label="Diminuer l’objectif" disabled={saving || editTarget === 1} onPress={() => setEditTarget(n => Math.max(1, n - 1))}/>
                <Text accessibilityLiveRegion="polite" style={{...s.heading, minWidth: 35, textAlign: 'center'}}>{editTarget}</Text>
                <IconButton icon="add" label="Augmenter l’objectif" disabled={saving || editTarget === 7} onPress={() => setEditTarget(n => Math.min(7, n + 1))}/>
              </View>
              <Text style={s.secondary}>{sheetVersions?.length ? 'Dès le ' + shortDate.format(nextWeek.days[0].date) : 'Dès cette semaine'} · Sur cet appareil</Text>
              {editError ? <Text accessibilityRole="alert" style={s.text}>Impossible d’enregistrer l’objectif.</Text> : null}
              <Action label={saving ? 'Enregistrement…' : 'Enregistrer'} onPress={saveGoal} disabled={saving}/>
            </> : null}
          </ScrollView>
        </View>
      </View> : null}
    </SafeAreaView>
  </Modal>;
}
