import { useCallback, useEffect, useRef, useState } from 'react';
import { ActivityIndicator, AppState, Pressable, StyleSheet, Text, View, useWindowDimensions } from 'react-native';
import { Ionicons } from '@expo/vector-icons';
import { fontFamilies } from '../../../constants/typography';
import { SECONDARY_MUSCLE_COLOR } from '../../../utils/exerciseDetailMuscles';
import ViewerHost from './ViewerHost';

const cameraActions = [
  { action: 'zoomIn', label: 'Agrandir', icon: 'add' },
  { action: 'zoomOut', label: 'Réduire', icon: 'remove' },
  { action: 'reset', label: 'Réinitialiser la caméra', icon: 'refresh' },
];

export default function CatalogueMuscleMap({ primary, secondary, fallback, colors, isDark }) {
  const [phase, setPhase] = useState('flat');
  const [showColors, setShowColors] = useState(true);
  const [active, setActive] = useState(() => !AppState.currentState || AppState.currentState === 'active');
  const viewer = useRef(null);
  const { height } = useWindowDimensions();
  const showing3D = phase === 'loading' || phase === 'ready';
  const ready = phase === 'ready';

  const onEvent = useCallback(({ type }) => {
    if (type === 'ready') setPhase((previous) => previous === 'loading' ? 'ready' : previous);
    if (type === 'failure') setPhase((previous) => previous === 'flat' ? previous : 'unavailable');
  }, []);

  useEffect(() => {
    if (!showing3D) return;
    const subscription = AppState.addEventListener('change', (state) => setActive(state === 'active'));
    return () => subscription.remove();
  }, [showing3D]);

  useEffect(() => {
    if (phase !== 'loading' || !active) return;
    const timeout = setTimeout(() => setPhase('unavailable'), 12000);
    return () => clearTimeout(timeout);
  }, [phase, active]);

  useEffect(() => {
    if (!showing3D) return;
    viewer.current?.send({
      type: 'state',
      state: {
        primary: showColors ? primary.map(({ id }) => id) : [],
        secondary: showColors ? secondary.map(({ id }) => id) : [],
        primaryColor: colors.secondaryAccent,
        secondaryColor: SECONDARY_MUSCLE_COLOR,
        paused: !active,
        theme: isDark ? 'dark' : 'light',
      },
    });
  }, [showing3D, ready, showColors, primary, secondary, colors.secondaryAccent, active, isDark]);

  function toggleView() {
    if (!showing3D) setActive(!AppState.currentState || AppState.currentState === 'active');
    setPhase(showing3D ? 'flat' : 'loading');
  }

  return <View style={styles.root}>
    <View style={styles.options}>
      <Pressable
        accessibilityRole="button"
        onPress={toggleView}
        style={[styles.button, { borderColor: colors.border }]}
      >
        <Ionicons name={showing3D ? 'body-outline' : 'cube-outline'} size={18} color={colors.text} />
        <Text style={[styles.label, { color: colors.text }]}>{showing3D ? 'Vue 2D' : 'Voir en 3D'}</Text>
      </Pressable>
      {ready && <Pressable
        accessibilityRole="switch"
        accessibilityState={{ checked: showColors }}
        accessibilityLabel="Colorer les muscles"
        onPress={() => setShowColors((value) => !value)}
        style={[styles.button, { borderColor: showColors ? colors.secondaryAccent : colors.border }]}
      >
        <Ionicons name="color-fill-outline" size={18} color={showColors ? colors.secondaryAccent : colors.text} />
        <Text style={[styles.label, { color: colors.text }]}>Colorer les muscles</Text>
      </Pressable>}
    </View>
    {showing3D ? <>
      <View style={[styles.stage, {
        height: Math.max(300, Math.min(480, Math.round(height * .49))),
        borderColor: colors.border,
        backgroundColor: colors.surface,
      }]}>
        <ViewerHost ref={viewer} onEvent={onEvent} />
        {!ready && <View style={[styles.loading, { backgroundColor: colors.surface }]} pointerEvents="none">
          <ActivityIndicator color={colors.secondaryAccent} accessibilityLabel="Chargement du mannequin 3D" />
        </View>}
      </View>
      {ready && <View style={styles.toolbar}>
        <Text style={[styles.hint, { color: colors.textSecondary }]}>Glisser pour pivoter</Text>
        <View style={styles.controls}>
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
    </> : <>
      {phase === 'unavailable' && <Text accessibilityLiveRegion="polite" style={[styles.hint, { color: colors.textSecondary }]}>
        Vue 3D indisponible
      </Text>}
      {fallback}
    </>}
  </View>;
}

const styles = StyleSheet.create({
  root: { gap: 8 },
  options: { flexDirection: 'row', flexWrap: 'wrap', gap: 8 },
  button: { minHeight: 44, flexDirection: 'row', alignItems: 'center', gap: 7, paddingHorizontal: 12, borderWidth: 1, borderRadius: 10 },
  label: { fontFamily: fontFamilies.semiBold, fontSize: 13, lineHeight: 18 },
  stage: { borderWidth: 1, borderRadius: 14, overflow: 'hidden' },
  loading: { ...StyleSheet.absoluteFillObject, alignItems: 'center', justifyContent: 'center' },
  toolbar: { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', gap: 10 },
  hint: { fontFamily: fontFamilies.medium, fontSize: 12, lineHeight: 17 },
  controls: { flexDirection: 'row', gap: 6 },
  cameraButton: { width: 44, height: 44, alignItems: 'center', justifyContent: 'center', borderWidth: 1, borderRadius: 10 },
});
