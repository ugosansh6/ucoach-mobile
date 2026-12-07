import { useCallback, useMemo, useReducer, useState } from 'react';
import { Pressable, ScrollView, StyleSheet, Text, View, useWindowDimensions } from 'react-native';
import { Ionicons } from '@expo/vector-icons';
import CatalogueMuscleMap from '../../src/components/body/mannequin/CatalogueMuscleMap';
import MannequinMuscleMap from '../../src/components/body/mannequin/MannequinMuscleMap';
import ExerciseDetail from '../../src/components/exercises/ExerciseDetail';
import { fontFamilies } from '../../src/constants/typography';
import { useUgerodTheme } from '../../src/contexts/UgerodThemeContext';
import { exerciseDetailMuscles, isSurfaceMuscle, MUSCLE_NAMES,
  PRIMARY_MUSCLE_COLOR, SECONDARY_MUSCLE_COLOR } from '../../src/utils/exerciseDetailMuscles';
import fixtures from './fixtures.json';

const groups = Object.keys(MUSCLE_NAMES).filter(isSurfaceMuscle);
const tints = { primary: PRIMARY_MUSCLE_COLOR, secondary: SECONDARY_MUSCLE_COLOR };
const roleLabels = { primary: 'Principal', secondary: 'Secondaire' };
const cases = {
  'Hip Thrust': [['M08'], ['M07']],
  Squat: [['M06', 'M08'], ['M18']],
  Tractions: [['M02'], ['M04', 'M17']],
  'Développé couché': [['M01'], ['M03', 'M05']],
  'Russian Twist': [['M11'], ['M10']],
  'Machine à adducteurs': [['M18'], []],
  'Dos et brassière': [['M13'], ['M02']],
};

function rolesFor([primary, secondary]) {
  return Object.fromEntries([
    ...primary.map(id => [id, 'primary']), ...secondary.map(id => [id, 'secondary']),
  ]);
}

function editAtlas(state, action) {
  switch (action.type) {
    case 'role': return { ...state, role: action.role };
    case 'preset': return { ...state, preset: action.name, groups: rolesFor(cases[action.name]) };
    case 'clear': return { ...state, preset: null, groups: {} };
    case 'group': {
      if (!isSurfaceMuscle(action.id)) return state;
      const next = { ...state.groups };
      if (next[action.id] === state.role) delete next[action.id];
      else next[action.id] = state.role;
      return { ...state, preset: null, groups: next };
    }
    default: return state;
  }
}

function Choice({ children, colors, active, onPress, swatch, label, compact = false }) {
  return <Pressable accessibilityRole="button" accessibilityLabel={label}
    accessibilityState={active === undefined ? undefined : { selected: active }}
    onPress={onPress} style={[
      styles.choice,
      compact && styles.compact,
      { borderColor: active ? swatch ?? colors.accent : colors.border, backgroundColor: active ? colors.surfaceElevated : colors.surface },
    ]}>
    {swatch && <View style={[styles.swatch, { backgroundColor: swatch }]} />}
    <Text style={[styles.choiceText, { color: colors.text }]}>{children}</Text>
  </Pressable>;
}

export default function Preview() {
  const { colors, isDark, setThemeMode } = useUgerodTheme();
  const { width } = useWindowDimensions();
  const wide = width >= 820;
  const [detail, setDetail] = useState(null);
  const [character, setCharacter] = useState('female');
  const [flat, setFlat] = useState(false);
  const [atlas, dispatch] = useReducer(editAtlas, {
    role: 'primary', preset: 'Squat', groups: rolesFor(cases.Squat),
  });
  const muscleMap = useMemo(() => exerciseDetailMuscles(Object.entries(atlas.groups).map(([id, priority]) =>
    ({ id, priority }))), [atlas.groups]);
  const selectGroup = useCallback(id => dispatch({ type: 'group', id }), []);

  if (detail) return <ExerciseDetail embedded exercise={detail}
    onClose={() => setDetail(null)} closeLabel="Retour à l’atlas"
    colors={colors} isDark={isDark} MuscleMap={CatalogueMuscleMap} />;

  const fallback = <View style={styles.flatRow}>
    {[['front', 'Face'], ['back', 'Dos']].map(([side, label]) => <View key={side} style={styles.flatColumn}>
      <View style={styles.flatPortrait}>
        <MannequinMuscleMap character={character} side={side} colorsByMuscle={muscleMap.colorsByMuscle} isDark={isDark} />
      </View>
      <Text style={[styles.muted, { color: colors.textSecondary }]}>{label}</Text>
    </View>)}
  </View>;

  return <ScrollView style={{ backgroundColor: colors.background }} contentContainerStyle={styles.page}>
    <View style={styles.header}>
      <View>
        <Text style={[styles.brand, { color: colors.secondaryAccent }]}>UGEROD</Text>
        <Text accessibilityRole="header" style={[styles.title, { color: colors.text }]}>Atlas musculaire</Text>
      </View>
      <Pressable accessibilityRole="button" accessibilityLabel={isDark ? 'Thème clair' : 'Thème sombre'}
        style={[styles.theme, { borderColor: colors.border }]} onPress={() => setThemeMode(isDark ? 'light' : 'dark')}>
        <Ionicons name={isDark ? 'sunny-outline' : 'moon-outline'} size={22} color={colors.text} />
      </Pressable>
    </View>
    <View style={[styles.layout, wide && styles.wide]}>
      <View style={[styles.pane, wide && styles.paneWide]}>
        <View style={styles.controls}>
          <View style={styles.row}>
            {[['female', 'Féminin'], ['male', 'Masculin']].map(([value, name]) =>
              <Choice key={value} colors={colors} active={character === value} onPress={() => setCharacter(value)}>{name}</Choice>)}
          </View>
          <View style={styles.row}>
            <Choice colors={colors} active={!flat} label="Voir en 3D" onPress={() => setFlat(false)}>3D</Choice>
            <Choice colors={colors} active={flat} label="Voir en 2D" onPress={() => setFlat(true)}>2D</Choice>
          </View>
        </View>
        {flat ? fallback : <CatalogueMuscleMap character={character}
          primary={muscleMap.primary} secondary={muscleMap.secondary} hasSurfaceMuscles={Object.keys(atlas.groups).length > 0}
          fallback={fallback} colors={colors} isDark={isDark} onMusclePress={selectGroup} />}
      </View>
      <View style={[styles.pane, wide && styles.paneWide]}>
        <View style={styles.controls}>
          <View style={styles.row}>
            {Object.entries(roleLabels).map(([role, label]) => <Choice key={role} colors={colors}
              active={atlas.role === role} swatch={tints[role]} onPress={() => dispatch({ type: 'role', role })}>
              {label}
            </Choice>)}
          </View>
          <Choice colors={colors} compact onPress={() => dispatch({ type: 'clear' })}>Effacer</Choice>
        </View>
        <View style={styles.groupGrid}>
          {groups.map(id => {
            const role = atlas.groups[id];
            return <Choice key={id} colors={colors} active={Boolean(role)}
              label={`${MUSCLE_NAMES[id]}${role ? ', ' + roleLabels[role].toLowerCase() : ''}`}
              swatch={tints[role]} onPress={() => selectGroup(id)}>{MUSCLE_NAMES[id]}</Choice>;
          })}
        </View>
        <Text accessibilityRole="header" style={[styles.subtitle, { color: colors.text }]}>Exemples de sollicitation</Text>
        <View style={styles.groupGrid}>
          {Object.keys(cases).map(name => <Choice compact key={name} colors={colors} active={atlas.preset === name}
            onPress={() => dispatch({ type: 'preset', name })}>{name}</Choice>)}
        </View>
      </View>
    </View>
    <View style={[styles.samples, { borderColor: colors.border }]}>
      <Text accessibilityRole="header" style={[styles.subtitle, { color: colors.text }]}>Illustrations et mannequin</Text>
      <View style={styles.groupGrid}>
        {fixtures.map((sample, index) => <Choice key={sample.id} colors={colors} label={['Illustration masculine', 'Illustration féminine', 'Sans illustration'][index]}
          onPress={() => setDetail({ ...sample, bodyRegion: 'Full Body' })}>{sample.name}</Choice>)}
      </View>
    </View>
  </ScrollView>;
}

const styles = StyleSheet.create({
  page: { width: '100%', maxWidth: 1050, alignSelf: 'center', paddingHorizontal: 16, paddingTop: 16, paddingBottom: 44, gap: 18 },
  header: { flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center' },
  brand: { fontFamily: fontFamilies.extraBold, letterSpacing: 2, fontSize: 12, marginBottom: 4 },
  title: { fontFamily: fontFamilies.display, fontSize: 38, lineHeight: 40, letterSpacing: .6 },
  theme: { width: 44, height: 44, borderRadius: 12, borderWidth: 1, alignItems: 'center', justifyContent: 'center' },
  layout: { gap: 22 },
  wide: { flexDirection: 'row', alignItems: 'flex-start' },
  pane: { minWidth: 0, gap: 10 },
  paneWide: { flex: 1 },
  controls: { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', flexWrap: 'wrap', gap: 8 },
  row: { flexDirection: 'row', gap: 5 },
  groupGrid: { flexDirection: 'row', flexWrap: 'wrap', gap: 7 },
  choice: { minHeight: 44, alignItems: 'center', justifyContent: 'center', flexDirection: 'row', gap: 6,
    paddingHorizontal: 11, paddingVertical: 6, borderRadius: 10, borderWidth: 1 },
  compact: { paddingHorizontal: 9 },
  choiceText: { fontFamily: fontFamilies.semiBold, fontSize: 13 },
  swatch: { width: 8, height: 8, borderRadius: 4 },
  subtitle: { fontFamily: fontFamilies.bold, fontSize: 16, marginTop: 4 },
  flatRow: { flexDirection: 'row', justifyContent: 'space-between' },
  flatColumn: { width: '48%', gap: 5, alignItems: 'center' },
  flatPortrait: { width: '100%', aspectRatio: 320 / 394, borderRadius: 10, overflow: 'hidden' },
  muted: { fontFamily: fontFamilies.medium, fontSize: 12 },
  samples: { borderTopWidth: 1, paddingTop: 12, gap: 8 },
});
