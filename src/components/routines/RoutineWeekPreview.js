import {Ionicons} from '@expo/vector-icons';
import {useEffect, useState} from 'react';
import {AppState, Pressable, Text, View} from 'react-native';
import {fontFamilies} from '../../constants/typography';
import {useUgerodTheme} from '../../contexts/UgerodThemeContext';
import {localRoutineDate, ROUTINE_DAYS} from '../../services/routineContract';
import {routinePracticeWeek, summarizeRoutinePractice} from '../../services/routineRegularity';
import {listWeeklyRoutineRealizations} from '../../services/routineService';

const weekdayName = new Intl.DateTimeFormat('fr-FR', {weekday: 'long'});

export default function RoutineWeekPreview({ownerId, onOpen, disabled}) {
  const {colors} = useUgerodTheme();
  const [week, setWeek] = useState(() => routinePracticeWeek(new Date()));
  const [result, setResult] = useState(null);

  useEffect(() => {
    const subscription = AppState.addEventListener('change', state => {
      if (state !== 'active') return;
      const current = routinePracticeWeek(new Date());
      setWeek(previous => previous.start === current.start ? previous : current);
    });
    return () => subscription.remove();
  }, []);

  useEffect(() => {
    let active = true;
    listWeeklyRoutineRealizations(week, ownerId)
      .then(rows => { if (active) setResult({week, ownerId, summary: summarizeRoutinePractice(week, rows)}); })
      .catch(() => { if (active) setResult({week, ownerId, error: true}); });
    return () => { active = false; };
  }, [week, ownerId]);

  const current = result?.week === week && result.ownerId === ownerId ? result : null;
  const summary = current?.summary;
  const status = summary
    ? summary.total + (summary.total > 1 ? ' routines réalisées' : ' routine réalisée')
    : current?.error ? 'Aperçu indisponible' : 'Chargement des réalisations';
  const practiced = summary?.days.filter(day => day.count > 0).map(day => weekdayName.format(day.date));
  const daysLabel = practiced?.length ? '. Jours pratiqués, ' + practiced.join(', ') : '';
  const today = localRoutineDate(new Date());

  return (
    <Pressable accessibilityRole="button" accessibilityLabel={'Régularité. Cette semaine, ' + status + daysLabel}
      aria-busy={!current} disabled={disabled} onPress={onOpen}
      style={({pressed}) => ({paddingVertical: 6, gap: 8, opacity: pressed || disabled ? 0.65 : 1})}>
      <View style={{flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', gap: 8}}>
        <Text style={{color: colors.text, fontFamily: fontFamilies.semiBold, fontSize: 14}}>Cette semaine</Text>
        <View style={{flexDirection: 'row', alignItems: 'center', gap: 4}}>
          <Text style={{color: colors.textSecondary, fontFamily: fontFamilies.regular, fontSize: 12}}>Régularité</Text>
          <Ionicons name="chevron-forward" size={16} color={colors.textSecondary} accessible={false}/>
        </View>
      </View>
      <View style={{flexDirection: 'row', alignItems: 'center', gap: 8}}>
        <Ionicons name="checkmark-circle-outline" size={24} color={colors.secondaryAccent} accessible={false}/>
        <Text accessibilityLiveRegion="polite" style={{color: colors.text, flex: 1,
          fontFamily: fontFamilies.semiBold, fontSize: 16}}>{status}</Text>
      </View>
      <View style={{flexDirection: 'row', gap: 8, width: '100%'}}>
        {(summary?.days ?? week.days).map(day => (
          <View key={day.key} style={{flex: 1, minWidth: 0, alignItems: 'center', gap: 5}}>
            <View style={{width: '100%', height: 5, borderRadius: 3,
              backgroundColor: day.count > 0 ? colors.accent : colors.surfacePressed}}/>
            <Text style={{color: day.key === today ? colors.text : colors.textSecondary,
              fontFamily: day.key === today ? fontFamilies.semiBold : fontFamilies.regular, fontSize: 11}}>
              {ROUTINE_DAYS[day.date.getDay()]}
            </Text>
            <View style={{width: 4, height: 4, borderRadius: 2,
              backgroundColor: day.key === today ? colors.secondaryAccent : 'transparent'}}/>
          </View>
        ))}
      </View>
    </Pressable>
  );
}
