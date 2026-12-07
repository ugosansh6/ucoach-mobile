import { useMemo, useState } from 'react';
import { Pressable, ScrollView, Text, View } from 'react-native';
import ExerciseDetail from '../../src/components/exercises/ExerciseDetail';
import CatalogueMuscleMap from '../../src/components/body/mannequin/CatalogueMuscleMap';
import MannequinMuscleMap from '../../src/components/body/mannequin/MannequinMuscleMap';
import ComposerSkillPlayer from '../../src/components/workout/ComposerSkillPlayer';
import { useUgerodTheme } from '../../src/contexts/UgerodThemeContext';
import { exerciseDetailMuscles, isSurfaceMuscle, MUSCLE_NAMES } from '../../src/utils/exerciseDetailMuscles';
import fixtures from './fixtures.json';

const zones = Object.keys(MUSCLE_NAMES).filter(isSurfaceMuscle);

function Button({ label, onPress, colors, active }) {
  return <Pressable accessibilityRole="button" onPress={onPress}
    style={{ borderColor: active ? colors.accent : colors.border, borderWidth: 1, borderRadius: 10, padding: 12, minHeight: 44 }}>
    <Text style={{ color: colors.text, fontSize: 16 }}>{label}</Text>
  </Pressable>;
}

export default function Preview() {
  const { colors, isDark, setThemeMode } = useUgerodTheme();
  const [id, setId] = useState(null);
  const [screen, setScreen] = useState('menu');
  const [runtime, setRuntime] = useState(null);
  const [result, setResult] = useState(null);
  const [character, setCharacter] = useState('female');
  const [zone, setZone] = useState('M18');
  const [cyan, setCyan] = useState(false);
  const [flat, setFlat] = useState(false);
  const sample = fixtures.find(fixture => fixture.id === id);
  const exercise = useMemo(() => sample ? {
    id: sample.id, name: sample.name, bodyRegion: 'Full Body', instructions: sample.note, sessionExerciseId: sample.id,
    trackingModes: sample.modes, prescriptionJson: { ...sample.dose, tracking_modes: sample.modes },
  } : null, [sample]);
  const atlas = exerciseDetailMuscles([{ id: zone, priority: cyan ? 'secondary' : 'primary' }]);
  function open(nextId, nextScreen) { setId(nextId); setRuntime(null); setResult(null); setScreen(nextScreen); }
  const home = () => setScreen('menu');
  if (screen === 'detail') return <ExerciseDetail embedded exercise={exercise}
    context="player" doseLabel={sample.label} onClose={home} closeLabel="Retour à la recette"
    colors={colors} isDark={isDark} MuscleMap={CatalogueMuscleMap}
    onSelect={() => setScreen('execution')} selectLabel="Essayer dans le Player" />;
  const fallback = <View style={{ flexDirection: 'row', justifyContent: 'space-between' }}>
    {['front', 'back'].map(side => <View key={side} style={{ width: '48%', aspectRatio: 320 / 394 }}>
      <MannequinMuscleMap character={character} side={side} colorsByMuscle={atlas.colorsByMuscle} isDark={isDark} />
    </View>)}
  </View>;
  const update = result?.[id];
  return <ScrollView style={{ backgroundColor: colors.background }}
    contentContainerStyle={{ width: '100%', maxWidth: 660, alignSelf: 'center', padding: 20, gap: 12 }}>
    <Text accessibilityRole="header" style={{ color: colors.text, fontWeight: '700', fontSize: 28 }}>
      {screen === 'atlas' ? 'Atlas de recette' : screen === 'execution' ? 'Recette du Player' : 'Recette UGEROD'}
    </Text>
    <Text style={{ color: colors.textSecondary, lineHeight: 21 }}>
      Données de test. Les résultats restent sur cet écran pendant la recette.
    </Text>
    <View style={{ flexDirection: 'row', gap: 8, flexWrap: 'wrap' }}>
      {screen !== 'menu' && <Button colors={colors} label="Retour à la recette" onPress={home} />}
      <Button colors={colors} label={isDark ? 'Thème clair' : 'Thème sombre'} onPress={() => setThemeMode(isDark ? 'light' : 'dark')} />
    </View>
    {screen === 'menu' && <>
      <Button colors={colors} label="Atlas des 16 zones" onPress={() => setScreen('atlas')} />
      {fixtures.map(fixture => <Button colors={colors} key={fixture.id} label={fixture.name} onPress={() => open(fixture.id, 'detail')} />)}
    </>}
    {screen === 'atlas' && <>
      <View style={{ flexDirection: 'row', gap: 8, flexWrap: 'wrap' }}>
        <Button colors={colors} label="Féminin" active={character === 'female'} onPress={() => setCharacter('female')} />
        <Button colors={colors} label="Masculin" active={character === 'male'} onPress={() => setCharacter('male')} />
        <Button colors={colors} label={cyan ? 'Passer en principal' : 'Passer en secondaire'} onPress={() => setCyan(!cyan)} />
        <Button colors={colors} label={flat ? 'Voir en 3D' : 'Vérifier le repli 2D'} onPress={() => setFlat(!flat)} />
      </View>
      <Text style={{ color: colors.text, fontSize: 18 }}>{MUSCLE_NAMES[zone]} · {cyan ? 'secondaire' : 'principal'}</Text>
      {flat ? fallback : <CatalogueMuscleMap character={character} primary={atlas.primary} secondary={atlas.secondary}
        hasSurfaceMuscles fallback={fallback} colors={colors} isDark={isDark} />}
      <View style={{ flexDirection: 'row', gap: 8, flexWrap: 'wrap' }}>
        {zones.map(value => <Button colors={colors} key={value} label={MUSCLE_NAMES[value]} active={zone === value} onPress={() => setZone(value)} />)}
      </View>
    </>}
    {screen === 'execution' && (update ? <>
      <Text accessibilityRole="header" style={{ color: colors.text }}>Résultat de recette · {sample.name}</Text>
      {update.repsCompleted != null && <Text style={{ color: colors.text }}>{update.repsCompleted} répétitions au total</Text>}
      {update.durationSeconds != null && <Text style={{ color: colors.text }}>{update.durationSeconds} secondes de travail</Text>}
      {update.distanceMeters != null && <Text style={{ color: colors.text }}>{update.distanceMeters} m mesurés</Text>}
      {update.performanceActualJson.gym_sets.map(row => <Text style={{ color: colors.text }} key={`${row.set_index}:${row.side}`}>
        Série {row.set_index}{row.side ? ` · ${row.side === 'left' ? 'gauche' : 'droite'}` : ''}
        {row.assistance_kg != null ? ` · ${row.assistance_kg} kg d’assistance` : ''}
      </Text>)}
      <Button colors={colors} label="Recommencer" onPress={() => open(id, 'execution')} />
    </> : <ComposerSkillPlayer key={id} exercises={[exercise]} runtime={runtime} onRuntimeChange={setRuntime}
      onComplete={setResult} blockType="strength" executionEnabled />)}
  </ScrollView>;
}
