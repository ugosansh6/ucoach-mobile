import { useCallback, useEffect, useRef, useState } from 'react';
import { ActivityIndicator, AppState, Platform, Pressable, StyleSheet, Text, View, useWindowDimensions } from 'react-native';
import { Ionicons } from '@expo/vector-icons';
import { fontFamilies } from '../../../constants/typography';
import { PRIMARY_MUSCLE_COLOR, SECONDARY_MUSCLE_COLOR } from '../../../utils/exerciseDetailMuscles';
import ViewerHost from './ViewerHost';

const cameraActions = [
  { action: 'zoomIn', label: 'Agrandir', icon: 'add' },
  { action: 'zoomOut', label: 'Réduire', icon: 'remove' },
  { action: 'reset', label: 'Réinitialiser la caméra', icon: 'refresh' },
];
const initialPhase = Platform.OS === 'web' ? 'waiting' : 'loading';

export default function CatalogueMuscleMap({ character = 'male', ...props }) {
  const model = character === 'female' ? 'female' : 'male';
  return <MuscleMap key={model} character={model} {...props} />;
}

function MuscleMap({ character, primary, secondary, hasSurfaceMuscles, fallback, colors, isDark, onMusclePress, compact = false, training = false }) {
  const [phase, setPhase] = useState(initialPhase);
  const [showColors, setShowColors] = useState(true);
  const [active, setActive] = useState(() => !AppState.currentState || AppState.currentState === 'active');
  const viewer = useRef(null);
  const musclePressRef = useRef(onMusclePress);
  musclePressRef.current = onMusclePress;
  const { height } = useWindowDimensions();
  const ready = phase === 'ready';
  const unavailable = phase === 'unavailable';

  const onEvent = useCallback(({ type, id }) => {
    if (type === 'loading') setPhase((previous) => previous === 'waiting' ? 'loading' : previous);
    if (type === 'ready') setPhase((previous) => previous === 'unavailable' ? previous : 'ready');
    if (type === 'failure') setPhase('unavailable');
    if (type === 'musclePress') musclePressRef.current?.(id);
  }, []);

  useEffect(() => {
    const subscription = AppState.addEventListener('change', (state) => setActive(state === 'active'));
    return () => subscription.remove();
  }, []);

  useEffect(() => {
    if (phase !== 'loading' || !active) return;
    const timeout = setTimeout(() => setPhase('unavailable'), 12000);
    return () => clearTimeout(timeout);
  }, [phase, active]);

  useEffect(() => {
    viewer.current?.send({
      type: 'state',
      state: {
        primary: showColors ? primary.map(({ id }) => id) : [],
        secondary: showColors ? secondary.map(({ id }) => id) : [],
        primaryColor: PRIMARY_MUSCLE_COLOR,
        secondaryColor: SECONDARY_MUSCLE_COLOR,
        mode: onMusclePress ? 'selection' : 'visualization',
        paused: !active,
        theme: isDark ? 'dark' : 'light',
      },
    });
  }, [phase, showColors, primary, secondary, active, isDark, onMusclePress]);

  if (unavailable) return <View style={styles.root}>
    <Text accessibilityLiveRegion="polite" style={[styles.hint, { color: colors.textSecondary }]}>
      Vue 3D indisponible
    </Text>
    {fallback}
    <Pressable
      accessibilityRole="button"
      accessibilityLabel="Réessayer la 3D"
      onPress={() => setPhase(initialPhase)}
      style={[styles.button, { borderColor: colors.border }]}
    >
      <Ionicons name="refresh" size={18} color={colors.text} />
      <Text style={[styles.label, { color: colors.text }]}>Réessayer la 3D</Text>
    </Pressable>
  </View>;

  return <View style={styles.root}>
    <View style={[styles.stage, {
      height: training ? Math.max(300, Math.min(390, Math.round(height * .46))) : compact ? 260 : Math.max(300, Math.min(480, Math.round(height * .49))),
      borderColor: colors.border,
      borderWidth: training ? 0 : 1,
      backgroundColor: training ? colors.background : colors.surface,
    }]}>
      <ViewerHost ref={viewer} character={character} onEvent={onEvent} />
      {!ready && <View style={[styles.loading, { backgroundColor: training ? colors.background : colors.surface }]} pointerEvents="none">
        <ActivityIndicator color={colors.secondaryAccent} accessibilityLabel="Chargement du mannequin 3D" />
      </View>}
    </View>
    {ready && <View style={[styles.toolbar, (compact || training) && styles.compactToolbar]}>
      {hasSurfaceMuscles && !compact && !training ? <Pressable
        accessibilityRole="switch"
        accessibilityState={{ checked: showColors }}
        accessibilityLabel="Colorer les muscles"
        onPress={() => setShowColors((value) => !value)}
        style={[styles.button, { borderColor: showColors ? colors.secondaryAccent : colors.border }]}
      >
        <Ionicons name="color-fill-outline" size={18} color={showColors ? colors.secondaryAccent : colors.text} />
        <Text style={[styles.label, { color: colors.text }]}>Colorer les muscles</Text>
      </Pressable> : <Text style={[styles.hint, { color: colors.textSecondary }]}>Glisser pour pivoter</Text>}
      <View style={[styles.controls, (compact || training) && styles.compactControls]}>
        {cameraActions.map(({ action, label, icon }) => <Pressable
          key={action}
          accessibilityRole="button"
          accessibilityLabel={label}
          onPress={() => viewer.current?.send({ type: 'command', action })}
          style={[styles.cameraButton, { borderColor: colors.border, backgroundColor: colors.surface }]}
        >
          <Ionicons name={icon} color={colors.text} size={20} />
        </Pressable>)}
      </View>
    </View>}
  </View>;
}

const styles = StyleSheet.create({
  root: { gap: 8 },
  button: { minHeight: 44, alignSelf: 'flex-start', flexDirection: 'row', alignItems: 'center', gap: 7, paddingHorizontal: 12, borderWidth: 1, borderRadius: 10 },
  label: { fontFamily: fontFamilies.semiBold, fontSize: 13, lineHeight: 18 },
  stage: { borderWidth: 1, borderRadius: 14, overflow: 'hidden' },
  loading: { ...StyleSheet.absoluteFillObject, alignItems: 'center', justifyContent: 'center' },
  toolbar: { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', flexWrap: 'wrap', gap: 8 },
  hint: { fontFamily: fontFamilies.medium, fontSize: 12, lineHeight: 17 },
  controls: { flexDirection: 'row', gap: 6 },
  compactToolbar: { justifyContent: 'center' },
  compactControls: { justifyContent: 'center', flexWrap: 'wrap' },
  cameraButton: { width: 44, height: 44, alignItems: 'center', justifyContent: 'center', borderWidth: 1, borderRadius: 10 },
});
