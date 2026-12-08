import { useState } from 'react';
import { FlatList, Pressable, ScrollView, StyleSheet, Text, TextInput, View } from 'react-native';
import CatalogueMuscleMap from '../../src/components/body/mannequin/CatalogueMuscleMap';
import ExerciseDetail from '../../src/components/exercises/ExerciseDetail';
import ComposerSkillPlayer from '../../src/components/workout/ComposerSkillPlayer';
import { useUgerodTheme } from '../../src/contexts/UgerodThemeContext';
import { exerciseSearchMatches } from '../../src/utils/exerciseNames';
import catalogue from '../../supabase/qualification/catalogue-v23.json';
import previousSamples from './fixtures.json';

const trialDoses = {
  3: { sets: 2, reps: 6 },
  13: { sets: 3, duration_seconds: 30, duration_semantics: 'per_side', execution_side_mode: 'successive' },
  21: { sets: 2, reps: 10 },
  26: { sets: 2, reps: 6 },
  27: { sets: 2, reps: 6 },
  63: { sets: 1, duration_seconds: 300 },
  101: { sets: 3, reps: 6, reps_semantics: 'per_side', execution_side_mode: 'successive' },
};
const bySource = new Map(catalogue.items.map(row => [row.number, {
  id: row.id,
  name: row.name_fr,
  originalName: row.name_en,
  description: row.description,
  instructions: row.instructions,
  tips: row.tips,
  routineOnly: row.kind === 'routine',
  bodyRegion: (row.sport ?? row.routine).body_region,
  difficulty: (row.sport ?? row.routine).difficulty,
  trackingModes: (row.sport ?? row.routine).tracking_modes,
  movementSide: (row.sport ?? row.routine).movement_side,
  trial: trialDoses[row.number] ?? null,
}]));
const quickChecks = [3, 21, 26, 101, 13, 63, 30, 36, 35, 12, 93, 103].map(number => bySource.get(number));
const femaleSample = previousSamples[1];
const exercises = [...bySource.values()].sort((a, b) => a.name.localeCompare(b.name, 'fr'));

export default function CataloguePreview() {
  const { colors, isDark, setThemeMode } = useUgerodTheme();
  const [detail, open] = useState(null);
  const [search, setSearch] = useState('');
  const [executing, setExecuting] = useState(false);
  const rows = exercises.filter(row => exerciseSearchMatches(row, search));

  if (executing && detail) return <PlayerTrial key={detail.id} exercise={detail} colors={colors}
    onClose={() => setExecuting(false)} />;
  if (detail) return <ExerciseDetail embedded exercise={detail}
    onClose={() => open(null)} closeLabel="Retour à la recette"
    onSelect={detail.trial ? () => setExecuting(true) : undefined} selectLabel="Essayer dans le Player"
    colors={colors} isDark={isDark} MuscleMap={CatalogueMuscleMap} />;

  const button = (row, label = row.name) => <Pressable key={row.id} accessibilityRole="button"
    style={[styles.choice, { borderColor: colors.border }]} onPress={() => open(row)}>
    <Text style={{ color: colors.text }}>{label}</Text>
  </Pressable>;

  return <FlatList
    data={rows}
    keyExtractor={row => row.id}
    renderItem={({ item }) => button(item)}
    contentContainerStyle={[styles.page, { backgroundColor: colors.background }]}
    style={{ backgroundColor: colors.background }}
    ListHeaderComponent={<View style={styles.header}>
      <View style={styles.titleRow}>
        <Text accessibilityRole="header" style={[styles.title, { color: colors.text }]}>Catalogue V2.3</Text>
        <Pressable accessibilityRole="button" onPress={() => setThemeMode(isDark ? 'light' : 'dark')}>
          <Text style={{ color: colors.text }}>{isDark ? 'Thème clair' : 'Thème sombre'}</Text>
        </Pressable>
      </View>
      <Text style={{ color: colors.textSecondary }}>Recette isolée. 83 exercices et 5 routines.</Text>
      <Text accessibilityRole="header" style={[styles.section, { color: colors.text }]}>Fiches à vérifier</Text>
      <View style={styles.quick}>
        {quickChecks.map(row => button(row))}
        {button(femaleSample, 'Floor Tuck L-Sit · illustration féminine')}
      </View>
      <TextInput value={search} onChangeText={setSearch} accessibilityLabel="Rechercher un mouvement"
        placeholder="Rechercher en français ou en anglais" placeholderTextColor={colors.textSecondary}
        style={[styles.search, { color: colors.text, borderColor: colors.border }]} />
    </View>}
  />;
}

function PlayerTrial({ exercise, colors, onClose }) {
  const [runtime, setRuntime] = useState(null);
  const [result, setResult] = useState(null);
  const exerciseId = exercise.id;
  const prescribed = { ...exercise, sessionExerciseId: exerciseId,
    prescriptionJson: { ...exercise.trial, tracking_modes: exercise.trackingModes } };
  const actual = result?.[exerciseId];
  return <ScrollView style={{ backgroundColor: colors.background }} contentContainerStyle={styles.page}>
    <Text accessibilityRole="header" style={[styles.title, { color: colors.text }]}>{exercise.name}</Text>
    <Text style={{ color: colors.textSecondary }}>Prescription de recette. Résultat conservé à l’écran.</Text>
    <Pressable accessibilityRole="button" onPress={onClose} style={styles.choice}>
      <Text style={{ color: colors.text }}>Retour à la fiche</Text>
    </Pressable>
    {actual ? <View style={styles.header}>
      <Text accessibilityRole="header" style={[styles.section, { color: colors.text }]}>Résultat de recette</Text>
      {actual.repsCompleted != null && <Text style={{ color: colors.text }}>{actual.repsCompleted} répétitions au total</Text>}
      {actual.durationSeconds != null && <Text style={{ color: colors.text }}>{actual.durationSeconds} secondes de travail</Text>}
      {actual.distanceMeters != null && <Text style={{ color: colors.text }}>{actual.distanceMeters} m mesurés</Text>}
      {actual.performanceActualJson?.gym_sets?.filter(set => set.assistance_kg != null).map(set =>
        <Text key={set.set_index} style={{ color: colors.text }}>Série {set.set_index} · {set.assistance_kg} kg d’assistance</Text>)}
    </View> : <ComposerSkillPlayer exercises={[prescribed]} runtime={runtime} onRuntimeChange={setRuntime}
      blockType="strength" executionEnabled onComplete={setResult} />}
  </ScrollView>;
}

const styles = StyleSheet.create({
  page: { width: '100%', maxWidth: 850, alignSelf: 'center', padding: 18, gap: 8, paddingBottom: 38 },
  header: { gap: 12, paddingVertical: 8 },
  titleRow: { flexDirection: 'row', flexWrap: 'wrap', justifyContent: 'space-between', alignItems: 'center', gap: 12 },
  title: { fontSize: 28, fontWeight: '700' },
  section: { fontSize: 17, fontWeight: '600' },
  quick: { flexDirection: 'row', flexWrap: 'wrap', gap: 8 },
  choice: { minHeight: 44, justifyContent: 'center', borderWidth: 1, borderRadius: 10, paddingHorizontal: 12 },
  search: { minHeight: 46, borderWidth: 1, borderRadius: 10, paddingHorizontal: 12 },
});
