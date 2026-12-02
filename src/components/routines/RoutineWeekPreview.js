import {Ionicons} from '@expo/vector-icons';
import {useEffect, useState} from 'react';
import {AppState, Pressable, Text, View} from 'react-native';
import {fontFamilies} from '../../constants/typography';
import {useUgerodTheme} from '../../contexts/UgerodThemeContext';
import {ROUTINE_DAYS} from '../../services/routineContract';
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

  return (
    <Pressable accessibilityRole="button" accessibilityLabel={'Régularité. Cette semaine, ' + status + daysLabel}
      aria-busy={!current} disabled={disabled} onPress={onOpen}
      style={({pressed}) => ({backgroundColor: colors.surface, borderRadius: 12, borderWidth: 1,
        borderColor: colors.border, paddingHorizontal: 12, paddingVertical: 10, flexDirection: 'row',
        alignItems: 'center', gap: 10, opacity: pressed || disabled ? 0.65 : 1})}>
      <View style={{flex: 1, minWidth: 0, gap: 5}}>
        <Text style={{color: colors.textSecondary, fontFamily: fontFamilies.semiBold, fontSize: 12}}>Cette semaine</Text>
        <Text accessibilityLiveRegion="polite" style={{color: colors.text,
          fontFamily: fontFamilies.semiBold, fontSize: 16}}>{status}</Text>
        <View style={{flexDirection: 'row', gap: 4}}>
          {(summary?.days ?? week.days).map(day => (
            <View key={day.key} style={{flex: 1, minWidth: 0, alignItems: 'center', gap: 5}}>
              <Text style={{color: colors.textSecondary, fontFamily: fontFamilies.regular, fontSize: 11}}>
                {ROUTINE_DAYS[day.date.getDay()]}
              </Text>
              <View style={{width: 18, height: 3, borderRadius: 2,
                backgroundColor: day.count > 0 ? colors.accent : colors.borderStrong}}/>
            </View>
          ))}
        </View>
      </View>
      <Ionicons name="chevron-forward" size={19} color={colors.textSecondary} accessible={false}/>
    </Pressable>
  );
}
