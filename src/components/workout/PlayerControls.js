import { useState } from 'react';
import { Ionicons } from '@expo/vector-icons';
import { Pressable, StyleSheet, Text, View } from 'react-native';
import { fontFamilies } from '../../constants/typography';
import { useUgerodTheme } from '../../contexts/UgerodThemeContext';
import ExerciseDetailText from '../exercises/ExerciseDetailText';
import ExerciseName from '../exercises/ExerciseName';

export function PlayerAction({ label, onPress, icon, disabled = false, tone = 'secondary' }) {
  const { colors } = useUgerodTheme();
  const backgroundColor = tone === 'effort' ? colors.secondaryAccent
    : tone === 'confirm' ? colors.accent : undefined;
  const color = tone === 'effort' ? colors.textOnEffort
    : tone === 'confirm' ? colors.textOnAccent : colors.text;

  return (
    <Pressable
      accessibilityRole="button"
      accessibilityLabel={label}
      disabled={disabled}
      onPress={onPress}
      style={({ pressed }) => [
        styles.action,
        tone === 'secondary' ? styles.secondaryAction : styles.mainAction,
        { backgroundColor, opacity: disabled ? 0.45 : pressed ? 0.75 : 1 },
      ]}
    >
      {icon ? <Ionicons name={icon} size={19} color={color} /> : null}
      <Text style={[styles.actionText, { color }]}>{label}</Text>
    </Pressable>
  );
}

export function PlayerCounters({ exercise, series, seriesLabel = 'Série', side }) {
  const { colors } = useUgerodTheme();
  return (
    <View style={styles.counters}>
      {exercise ? <Text style={[styles.counter, { color: colors.textSecondary }]}>Exercice {exercise}</Text> : null}
      {series ? <Text style={[styles.counter, { color: colors.textSecondary }]}>{seriesLabel} {series}</Text> : null}
      {side ? <Text style={[styles.counter, { color: colors.textSecondary }]}>Côté {side === 'left' ? 'gauche' : 'droit'}</Text> : null}
    </View>
  );
}

export function PlayerPrescription({ children }) {
  const { colors } = useUgerodTheme();
  if (!children) return null;
  return <Text style={[styles.prescription, { color: colors.text }]}>{children}</Text>;
}

export function PlayerDescription({ exercise, children }) {
  const { colors } = useUgerodTheme();
  const parts = [
    { label: 'Description', value: exercise?.description },
    { label: 'Exécution', value: exercise?.instructions },
    { label: 'Conseil', value: exercise?.tips },
  ].filter(({ value }) => Boolean(value));
  const bodyStyle = [styles.descriptionText, { color: colors.text }];
  return (
    <View style={[styles.description, { borderColor: colors.border }]}>
      {parts.map(({ label, value }) => (
        <View key={label} style={styles.descriptionPart}>
          <Text style={[styles.actionText, { color: colors.textSecondary }]}>{label}</Text>
          <ExerciseDetailText value={value} style={bodyStyle} />
        </View>
      ))}
      {!parts.length ? <Text style={bodyStyle}>Aucune consigne détaillée pour ce mouvement.</Text> : null}
      {children}
    </View>
  );
}

export function PlayerDescriptionAction({ expanded, onPress }) {
  const { colors } = useUgerodTheme();
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityLabel={expanded ? 'Masquer la description' : 'Description'}
      accessibilityState={{ expanded }}
      onPress={onPress}
      style={[styles.action, styles.secondaryAction]}
    >
      <Ionicons name={expanded ? 'chevron-up' : 'information-circle-outline'} size={19} color={colors.text} />
      <Text style={[styles.actionText, { color: colors.text }]}>{expanded ? 'Masquer la description' : 'Description'}</Text>
    </Pressable>
  );
}

export function PlayerExerciseDescription({ exercise }) {
  const [expanded, setExpanded] = useState(false);
  return (
    <View>
      <PlayerDescriptionAction expanded={expanded} onPress={() => setExpanded(!expanded)} />
      {expanded ? <PlayerDescription exercise={exercise} /> : null}
    </View>
  );
}

export function PlayerRecovery({ seconds, nextExercise, nextLabel, onShorten, disabled }) {
  const { colors } = useUgerodTheme();
  return (
    <View style={[styles.recovery, { backgroundColor: colors.accentSoft, borderColor: colors.accent }]}>
      <Text accessibilityRole="header" style={[styles.actionText, { color: colors.text }]}>Récupération</Text>
      <Text accessibilityRole="timer" style={[styles.timer, { color: colors.text }]}>{seconds} s</Text>
      {nextExercise || nextLabel ? (
        <View style={styles.descriptionPart}>
          <Text style={[styles.counter, { color: colors.textSecondary }]}>{nextLabel ?? 'Exercice suivant'}</Text>
          {nextExercise ? <ExerciseName exercise={nextExercise} style={[styles.actionText, { color: colors.text }]} /> : null}
        </View>
      ) : null}
      {onShorten ? <PlayerAction label="Écourter le repos" onPress={onShorten} disabled={disabled} /> : null}
    </View>
  );
}

export function PlayerClock({ label, value, fraction, calm = false, children }) {
  const { colors } = useUgerodTheme();
  const fill = calm ? colors.accent : colors.secondaryAccent;
  return (
    <View style={[styles.clock, { backgroundColor: colors.surface }]}>
      <Text accessibilityLiveRegion="polite" style={[styles.counter, { color: colors.text }]}>{label}</Text>
      <Text accessibilityRole="timer" accessibilityLabel={`${label} · ${value}`} style={[styles.timer, { color: colors.text }]}>{value}</Text>
      {Number.isFinite(fraction) ? (
        <View style={[styles.track, { backgroundColor: colors.border }]}>
          <View style={[styles.trackFill, { width: `${Math.min(1, Math.max(0, fraction)) * 100}%`, backgroundColor: fill }]} />
        </View>
      ) : null}
      {children}
    </View>
  );
}

const styles = StyleSheet.create({
  action: { minHeight: 44, flexDirection: 'row', alignItems: 'center', gap: 7 },
  mainAction: { paddingHorizontal: 14, paddingVertical: 8, minHeight: 52, borderRadius: 12, justifyContent: 'center' },
  secondaryAction: { alignSelf: 'flex-start', paddingVertical: 5, paddingRight: 6 },
  actionText: { flexShrink: 1, fontFamily: fontFamilies.semiBold, fontSize: 14, lineHeight: 20 },
  counters: { flexDirection: 'row', flexWrap: 'wrap', justifyContent: 'space-between', columnGap: 12, rowGap: 4 },
  counter: { fontFamily: fontFamilies.bold, fontSize: 13, lineHeight: 19 },
  prescription: { fontFamily: fontFamilies.bold, fontSize: 22, lineHeight: 28 },
  description: { paddingTop: 10, borderTopWidth: StyleSheet.hairlineWidth, gap: 12 },
  descriptionPart: { gap: 3 },
  descriptionText: { fontFamily: fontFamilies.regular, fontSize: 14, lineHeight: 21 },
  recovery: { padding: 16, gap: 5, borderWidth: StyleSheet.hairlineWidth, borderRadius: 12 },
  timer: { fontFamily: fontFamilies.sportMetric, fontSize: 54, lineHeight: 56 },
  clock: { alignItems: 'center', padding: 14, gap: 5, borderRadius: 12 },
  track: { height: 5, width: '100%', maxWidth: 280, borderRadius: 3, overflow: 'hidden' },
  trackFill: { height: '100%', borderRadius: 3 },
});
