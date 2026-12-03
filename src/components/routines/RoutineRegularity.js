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
    section: {fontFamily: fontFamilies.semiBold, color: c.text, fontSize: 19, lineHeight: 26},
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

function Action({label, accessibilityLabel, onPress, disabled, icon, primary = false}) {
  const {colors: c} = useUgerodTheme(), s = styles(c);
  return <Pressable accessibilityRole="button" accessibilityLabel={accessibilityLabel} disabled={disabled} onPress={onPress}
    style={({pressed}) => [s.target, {alignSelf: primary ? 'stretch' : 'flex-start', flexDirection: 'row', gap: 6,
      paddingHorizontal: primary ? 14 : 9, borderRadius: 9, borderWidth: primary ? 0 : 1, borderColor: c.accent,
      backgroundColor: primary ? c.accent : c.background, opacity: disabled || pressed ? 0.55 : 1}]}>
    {icon ? <Ionicons name={icon} color={primary ? c.textOnAccent : c.secondaryAccent} size={17} accessible={false}/> : null}
    <Text style={{...s.label, fontSize: 13, color: primary ? c.textOnAccent : c.text}}>{label}</Text>
  </Pressable>;
}

function DayChecks({week, dates, showDays = true, today}) {
  const {colors: c} = useUgerodTheme(), s = styles(c);
  return <View style={{flexDirection: 'row', gap: 4}}>
    {week.days.map(({date, key}) => {
      const completed = dates.has(key), future = key > today;
      return <View key={key} accessible accessibilityLabel={namedDay.format(date) + (completed ? ', réalisée' : future ? ', à venir' : ', sans réalisation')}
        style={{flex: 1, minWidth: 0, alignItems: 'center', gap: 3}}>
        {showDays ? <Text style={{...s.secondary, color: key === today ? c.text : c.textSecondary}}>{ROUTINE_DAYS[date.getDay()][0]}</Text> : null}
        <View style={{width: '100%', maxWidth: 34, height: 24, borderRadius: 5, alignItems: 'center', justifyContent: 'center',
          backgroundColor: completed ? c.accent : future ? c.background : c.surfacePressed,
          borderWidth: future || key === today ? 1 : 0, borderColor: key === today ? c.secondaryAccent : c.border}}>
          {completed ? <Ionicons name="checkmark" color={c.textOnAccent} size={15} accessible={false}/> : null}
        </View>
      </View>;
    })}
  </View>;
}

const categoryIcons = {MOBILITY: 'body-outline', CORE: 'shield-outline', PHYSIO: 'medkit-outline', CONDITIONING: 'flash-outline'};
function categoryLabel(code) {return categories.find(item => item.code === code)?.label ?? 'Routine';}

function CommitmentCard({entry, onPress}) {
  const {colors: c} = useUgerodTheme(), s = styles(c);
  return <Pressable accessibilityRole="button" accessibilityLabel={'Détail de ' + entry.routine.name + ', ' + entry.streak + ' semaines réussies d’affilée, ' + entry.count + ' sur ' + entry.target + ' réalisations pour la semaine'}
    onPress={onPress} style={({pressed}) => ({...s.surface, width: 148, padding: 11, gap: 6, opacity: pressed ? 0.72 : 1})}>
    <View style={s.row}>
      <Ionicons name={categoryIcons[entry.routine.category] ?? 'fitness-outline'} color={c.accent} size={18} accessible={false}/>
      <Text style={{...s.secondary, flex: 1}} numberOfLines={1}>{categoryLabel(entry.routine.category)}</Text>
      <Ionicons name="chevron-forward" color={c.textSecondary} size={15} accessible={false}/>
    </View>
    <Text numberOfLines={2} style={s.label}>{entry.routine.name}</Text>
    <View style={{...s.row, gap: 5}}>
      <Ionicons name="flame-outline" size={20} color={c.secondaryAccent} accessible={false}/>
      <Text style={{...s.heading, fontSize: 28, lineHeight: 31}}>{entry.streak}</Text>
      <Text style={{...s.secondary, flex: 1}}>sem. d’affilée</Text>
    </View>
    <View style={{gap: 4}}>
      <View style={{flexDirection: 'row', gap: 3}}>
        {Array.from({length: entry.target}, (_, index) => <View key={index} style={{flex: 1, height: 4, borderRadius: 2,
          backgroundColor: index < entry.count ? c.accent : c.borderStrong}}/>)}
      </View>
      <View style={{...s.row, gap: 4}}>
        <Text style={{...s.secondary, flex: 1}}>{entry.count}/{entry.target} cette semaine</Text>
        {entry.reached ? <Ionicons name="checkmark-circle" size={14} color={c.accent} accessible={false}/> : null}
      </View>
    </View>
  </Pressable>;
}

function CommitmentStats({entry, week, today, isCurrent, onEdit}) {
  const {colors: c} = useUgerodTheme(), s = styles(c);
  return <View style={{gap: 12}}>
    <View style={{...s.row, justifyContent: 'space-between'}}>
      <Text style={s.secondary}>Objectif · {entry.target}/sem</Text>
      {onEdit ? <Action label="Modifier" onPress={onEdit} icon="create-outline"/> : null}
    </View>
    <View style={s.row}>
      <Ionicons name="checkmark-circle-outline" size={23} color={c.secondaryAccent} accessible={false}/>
      <Text style={{...s.heading, fontSize: 37, lineHeight: 40}}>{entry.count}/{entry.target}</Text>
      <Text style={{...s.secondary, flex: 1}}>{isCurrent ? 'cette semaine' : 'réalisations'}</Text>
      {entry.reached ? <Ionicons name="checkmark-circle" size={20} color={c.accent} accessible={false}/> : null}
    </View>
    <DayChecks week={week} dates={entry.dates} today={today}/>
    <View style={{...s.row, gap: 12, paddingTop: 7, borderTopWidth: StyleSheet.hairlineWidth, borderTopColor: c.border}}>
      <View style={{flex: 1, gap: 2}} accessible accessibilityLabel={entry.streak + ' semaines réussies d’affilée'}>
        <View style={s.row}><Ionicons name="flame-outline" size={22} color={c.secondaryAccent} accessible={false}/><Text style={{...s.heading, fontSize: 29, lineHeight: 32}}>{entry.streak}</Text></View>
        <Text style={s.secondary}>Sem. d’affilée</Text>
      </View>
      <View style={{width: 1, height: 38, backgroundColor: c.border}}/>
      <View style={{flex: 1, gap: 2}} accessible accessibilityLabel={'Record, ' + entry.record + ' semaines'}>
        <View style={s.row}><Ionicons name="trophy-outline" size={21} color={c.accent} accessible={false}/><Text style={{...s.heading, fontSize: 29, lineHeight: 32}}>{entry.record}</Text></View>
        <Text style={s.secondary}>Record (sem.)</Text>
      </View>
    </View>
  </View>;
}

function HabitHeatmap({range, counts, today}) {
  const {colors: c} = useUgerodTheme(), s = styles(c);
  const weeks = routineHabitDays(range);
  const days = weeks.flat().filter(day => day.key >= range.start && day.key <= range.end);
  const compact = weeks.length > 7;
  return <View style={{gap: compact ? 3 : 5}}>
    <Text style={s.secondary}>{formatRange(days[0].date, days[days.length - 1].date)}</Text>
    <View style={{flexDirection: 'row', gap: 3}}>
      <View style={{width: 25}}/>
      {weeks.map((week, i) => <Text key={week[0].key} numberOfLines={1} style={{...s.secondary, flex: 1, fontSize: 10, textAlign: 'center'}}>
        {!compact || i % 4 === 0 ? (week.find(day => day.key >= range.start && day.key <= range.end)?.date.getDate() ?? '') : ''}
      </Text>)}
    </View>
    {weeks[0].map((day, index) => <View key={day.key} style={{flexDirection: 'row', alignItems: 'center', gap: 3}}>
      <Text style={{...s.secondary, width: 25, fontSize: 11}}>{ROUTINE_DAYS[day.date.getDay()]}</Text>
      {weeks.map(week => {
        const cell = week[index], shown = cell.key >= range.start && cell.key <= range.end;
        const count = counts.get(cell.key) ?? 0;
        return <View key={cell.key} accessible={shown}
          accessibilityLabel={shown ? namedDay.format(cell.date) + ', ' + count + (count === 1 ? ' réalisation' : ' réalisations') : undefined}
          style={{flex: 1, minWidth: 0, aspectRatio: compact ? 1 : 1.65, borderRadius: compact ? 3 : 5,
            alignItems: 'center', justifyContent: 'center',
            backgroundColor: !shown ? 'transparent' : count ? c.accent : c.surfacePressed,
            borderWidth: shown && cell.key === today ? 1.5 : 0, borderColor: c.secondaryAccent}}>
          {shown && count > 0 && !compact ? <Ionicons name="checkmark" size={15} color={c.textOnAccent} accessible={false}/> : null}
        </View>;
      })}
    </View>)}
    <View style={{...s.row, flexWrap: 'wrap', gap: 12, marginTop: 4}}>
      <View style={s.row}><View style={{width: 11, height: 11, borderRadius: 3, backgroundColor: c.accent}}/><Text style={s.secondary}>Pratiqué</Text></View>
      <View style={s.row}><View style={{width: 11, height: 11, borderRadius: 3, backgroundColor: c.surfacePressed}}/><Text style={s.secondary}>Sans réalisation</Text></View>
    </View>
  </View>;
}

function WeekHabits({week, rows, today}) {
  const {colors: c} = useUgerodTheme(), s = styles(c);
  return <View style={{gap: 5}}>
    <Text style={s.secondary}>{formatRange(week.days[0].date, week.days[6].date)}</Text>
    <View style={s.row}><View style={{flex: 3}}/><View style={{flex: 5, flexDirection: 'row', gap: 4}}>
      {week.days.map(day => <View key={day.key} style={{flex: 1, alignItems: 'center'}}>
        <Text style={{...s.secondary, fontSize: 10}}>{ROUTINE_DAYS[day.date.getDay()][0]}</Text>
        <Text style={{...s.secondary, fontSize: 10, color: day.key === today ? c.secondaryAccent : c.textSecondary}}>{day.date.getDate()}</Text>
      </View>)}
    </View></View>
    {rows.map(({routine, dates}) => <View key={routine.id}
      style={{...s.row, minHeight: 40, paddingVertical: 5, borderBottomWidth: StyleSheet.hairlineWidth, borderBottomColor: c.border}}>
      <View style={{flex: 3, minWidth: 0}}>
        <Text numberOfLines={2} style={{...s.label, fontSize: 12}}>{routine.name}</Text>
        <Text style={{...s.secondary, fontSize: 11}}>{categoryLabel(routine.category)}</Text>
      </View>
      <View style={{flex: 5}}><DayChecks week={week} dates={dates} showDays={false} today={today}/></View>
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
  const {rows, counts} = routineHabitView(routines, byRoutine, range, category, true);

  function changePeriod(value) {
    if (value === period) return;
    transition.stopAnimation();
    transition.setValue(reduced ? 1 : 0);
    onPeriod(value);
    if (!reduced) Animated.timing(transition, {toValue: 1, duration: 270, useNativeDriver: true}).start();
  }

  return <View style={{gap: 9}}>
    <Text accessibilityRole="header" style={s.section}>Mes habitudes</Text>
    <View style={{gap: 0}}>
      <CategoryNavigation label="Période des habitudes" items={periods} value={period} onChange={changePeriod} slideIndicator={!reduced}/>
      <CategoryNavigation label="Catégorie des habitudes" items={categories} value={category} onChange={onCategory} slideIndicator={!reduced}/>
    </View>
    <Animated.View style={{gap: 8, opacity: transition.interpolate({inputRange: [0, 1], outputRange: [0.55, 1]}),
      transform: [{scaleX: transition.interpolate({inputRange: [0, 1], outputRange: [0.93, 1]})}]}}>
      {period ? <View style={{...s.surface, padding: 10, gap: 10}}>
        <View style={{...s.row, gap: 12}}>
          <View style={{flex: 1}}><Text style={{...s.heading, fontSize: 28, lineHeight: 31}}>{[...counts.values()].reduce((sum, n) => sum + n, 0)}</Text><Text style={s.secondary}>Routines réalisées</Text></View>
          <View style={{flex: 1}}><Text style={{...s.heading, fontSize: 28, lineHeight: 31}}>{counts.size}</Text><Text style={s.secondary}>Jours de pratique</Text></View>
        </View>
        <HabitHeatmap range={range} counts={counts} today={today}/>
      </View> : rows.length ? <View style={{...s.surface, padding: 10}}><WeekHabits week={week} rows={rows} today={today}/></View> : null}
      {period ? rows.map(({routine, dates}) => <View key={routine.id} style={{...s.row, paddingVertical: 5, borderBottomWidth: StyleSheet.hairlineWidth, borderBottomColor: c.border}}>
        <View style={{flex: 1, minWidth: 0}}><Text numberOfLines={2} style={s.label}>{routine.name}</Text><Text style={s.secondary}>{categoryLabel(routine.category)}</Text></View>
        <Text style={{...s.heading, fontSize: 24, lineHeight: 27}}>{dates.size}</Text><Text style={s.secondary}>réal.</Text>
      </View>) : null}
      {!counts.size ? <Text style={s.secondary}>Aucune réalisation sur cette période.</Text> : null}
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
    setEditTarget(data.goals[routine.id]?.at(-1)?.target ?? Math.max(1, Math.min(7, routine.recurrence_days.length)));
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
      <ScrollView contentContainerStyle={{padding: 18, paddingBottom: 26, gap: 22}} accessibilityElementsHidden={Boolean(sheet)}
        importantForAccessibility={sheet ? 'no-hide-descendants' : 'auto'} aria-hidden={Boolean(sheet)}>
        <View style={s.row}>
          <IconButton icon="arrow-back" label="Retour à Mes routines" onPress={onClose}/>
          <Text accessibilityRole="header" style={{...s.heading, flex: 1}}>Régularité</Text>
        </View>
        <View style={s.row}>
          <IconButton icon="chevron-back" label="Semaine précédente" onPress={() => setOffset(value => value - 1)}/>
          <View style={{flex: 1, alignItems: 'center', gap: 2}}>
            <Text style={s.secondary}>{offset === 0 ? 'Cette semaine' : offset === -1 ? 'Semaine dernière' : 'Semaine sélectionnée'}</Text>
            <Text accessibilityLiveRegion="polite" style={{...s.label, textAlign: 'center'}}>{formatRange(start, end)}</Text>
          </View>
          <IconButton icon="chevron-forward" label="Semaine suivante" disabled={offset === 0} onPress={() => setOffset(value => Math.min(0, value + 1))}/>
        </View>
        {!status ? <ActivityIndicator accessibilityLabel="Chargement des réalisations" color={c.accent}/> : null}
        {status?.error ? <View>
          <Text accessibilityRole="alert" style={s.text}>Impossible de charger la régularité.</Text>
          <Action label="Réessayer" onPress={() => setAttempt(value => value + 1)}/>
        </View> : null}
        {data ? <>
          <View style={{...s.row, gap: 13, paddingBottom: 9, borderBottomWidth: StyleSheet.hairlineWidth, borderBottomColor: c.border}}>
            <Ionicons name="locate-outline" color={c.secondaryAccent} size={25} accessible={false}/>
            <Text style={{...s.heading, fontSize: 39, lineHeight: 43}}>{entries.length ? reached + '/' + entries.length : '—'}</Text>
            <Text style={{...s.label, flex: 1}}>{entries.length ? 'Objectifs atteints' : 'Aucun objectif défini'}</Text>
          </View>
          <View style={{gap: 10, paddingBottom: 12, borderBottomWidth: StyleSheet.hairlineWidth, borderBottomColor: c.border}}>
            <View style={s.row}>
              <Text accessibilityRole="header" style={{...s.section, flex: 1}}>Mes engagements</Text>
              {entries.length ? <Text style={s.secondary}>{entries.length} routine{entries.length === 1 ? '' : 's'}</Text> : null}
            </View>
            {!entries.length ? <Text style={s.secondary}>Aucun objectif pour cette semaine.</Text> : null}
            {entries.length ? <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={{gap: 8, paddingVertical: 2}}>
              {entries.map(entry => <CommitmentCard key={entry.routine.id} entry={entry} onPress={() => setSheet({kind: 'detail', id: entry.routine.id})}/>)}
            </ScrollView> : null}
            {offset === 0 && available.length ? <Action label="Définir un objectif" icon="add-outline" onPress={() => setSheet({kind: 'pick'})}/> : null}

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
            {sheet.kind === 'pick' ? available.map(routine => <Pressable key={routine.id} accessibilityRole="button" onPress={() => openEditor(routine)}
              style={({pressed}) => ({...s.row, ...s.surface, minHeight: 50, padding: 10, opacity: pressed ? 0.7 : 1})}>
              <Ionicons name={categoryIcons[routine.category] ?? 'fitness-outline'} size={21} color={c.accent}/>
              <View style={{flex: 1}}><Text style={s.label}>{routine.name}</Text><Text style={s.secondary}>{categoryLabel(routine.category)} · {routine.recurrence_days.length}/sem</Text></View>
              <Ionicons name="chevron-forward" color={c.textSecondary} size={18}/>
            </Pressable>) : null}
            {sheet.kind === 'detail' && sheetEntry ? <>
              <CommitmentStats entry={sheetEntry} week={week} today={today} isCurrent={offset === 0}
                onEdit={!sheetRoutine.archived_at && offset === 0 ? () => openEditor(sheetRoutine) : undefined}/>
              {offset === 0 && sheetVersions?.at(-1)?.starts > currentWeek.start ? <Text style={s.secondary}>Dès le {shortDate.format(nextWeek.days[0].date)} · {sheetVersions.at(-1).target}/sem</Text> : null}
            </> : null}
            {sheet.kind === 'edit' ? <>
              <Text style={s.label}>Objectif hebdomadaire</Text>
              <View style={{...s.row, justifyContent: 'center', gap: 16, paddingVertical: 5}}>
                <IconButton icon="remove" label="Diminuer l’objectif" disabled={saving || editTarget === 1} onPress={() => setEditTarget(n => Math.max(1, n - 1))}/>
                <View style={{minWidth: 100, alignItems: 'center'}}><Text accessibilityLiveRegion="polite" style={{...s.heading, fontSize: 42, lineHeight: 45}}>{editTarget}</Text><Text style={s.secondary}>fois / semaine</Text></View>
                <IconButton icon="add" label="Augmenter l’objectif" disabled={saving || editTarget === 7} onPress={() => setEditTarget(n => Math.min(7, n + 1))}/>
              </View>
              <Text style={s.secondary}>{sheetVersions?.length ? 'Dès le ' + shortDate.format(nextWeek.days[0].date) : 'Dès cette semaine'} · Sur cet appareil</Text>
              {editError ? <Text accessibilityRole="alert" style={s.text}>Impossible d’enregistrer l’objectif.</Text> : null}
              <Action label={saving ? 'Enregistrement…' : 'Enregistrer'} icon="checkmark" primary onPress={saveGoal} disabled={saving}/>
            </> : null}
          </ScrollView>
        </View>
      </View> : null}
    </SafeAreaView>
  </Modal>;
}
