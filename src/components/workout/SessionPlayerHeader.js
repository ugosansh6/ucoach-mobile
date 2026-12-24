import { useMemo } from 'react';
import { ActivityIndicator, Image, Pressable, StyleSheet, Text, View } from 'react-native';
import { Ionicons } from '@expo/vector-icons';

import { spacing } from '../../constants';
import { fontFamilies } from '../../constants/typography';
import { useUgerodTheme } from '../../contexts/UgerodThemeContext';

const darkBrandIcon = require('../../../assets/branding/ugerod-logo-white.png');
const lightBrandIcon = require('../../../assets/branding/LOGO VERSION NOIR.png');

export default function SessionPlayerHeader({
  eyebrowPrefix = null,
  blockIndex = 0,
  completedSegments = [],
  title,
  meta = null,
  onBack,
  onOpenOverview,
  onOpenWhy,
  onOpenAdjust,
  onOpenPlanB,
  onStartSession,
  sessionStarted = false,
  startBusy = false,
  showAdjust = false,
  showPlanB = false,
}) {
  const { colors, isDark } = useUgerodTheme();
  const styles = useMemo(() => createStyles(colors), [colors]);
  const context = [eyebrowPrefix, meta].filter(Boolean).join(' · ');
  const actions = [
    { label: 'Pourquoi ?', icon: 'help-circle-outline', onPress: onOpenWhy },
    { label: 'Adapter', icon: 'options-outline', onPress: showAdjust && onOpenAdjust },
    { label: 'Plan B', icon: 'shuffle-outline', onPress: showPlanB && onOpenPlanB },
  ].filter(({ onPress }) => typeof onPress === 'function');

  return (
    <View style={styles.header}>
      <View style={styles.headerTop}>
        <View style={styles.leading}>
          <Pressable onPress={onBack} accessibilityRole="button" accessibilityLabel="Retour" style={styles.iconButton}>
            <Ionicons name="arrow-back" size={20} color={colors.text} />
          </Pressable>
          <Text accessibilityRole="header" style={styles.headerTitle}>{title}</Text>
        </View>

        {typeof onOpenOverview === 'function' ? (
          <Pressable onPress={onOpenOverview} accessibilityRole="button" accessibilityLabel="Voir ma séance" style={styles.overviewButton}>
            <Text style={styles.overviewButtonText}>Ma séance</Text>
          </Pressable>
        ) : null}

        <View style={styles.trailing}>
          <Image
            source={isDark ? darkBrandIcon : lightBrandIcon}
            style={isDark ? styles.lightLogo : styles.logo}
            resizeMode="contain"
            accessible
            accessibilityLabel="UGEROD"
          />
        </View>
      </View>

      {completedSegments.length > 0 ? (
        <View
          accessible
          accessibilityRole="progressbar"
          accessibilityLabel="Progression de la séance"
          aria-valuemin={0}
          aria-valuemax={completedSegments.length}
          aria-valuenow={completedSegments.filter(Boolean).length}
          style={styles.progressTrack}
        >
          {completedSegments.map((completed, index) => (
            <View
              key={index}
              style={[
                styles.segment,
                completed ? styles.completedSegment : index === blockIndex && styles.activeSegment,
              ]}
            />
          ))}
        </View>
      ) : null}

      {context ? <Text style={styles.headerMeta}>{context}</Text> : null}

      {actions.length ? (
        <View style={styles.coachTools}>
          {actions.map(({ label, icon, onPress }) => (
            <Pressable key={label} accessibilityRole="button" onPress={onPress} style={styles.coachTool}>
              <Ionicons name={icon} size={17} color={colors.textSecondary} />
              <Text style={styles.coachToolText}>{label}</Text>
            </Pressable>
          ))}
        </View>
      ) : null}

      {!sessionStarted && typeof onStartSession === 'function' ? (
        <View style={styles.startCard}>
          <View style={styles.startCopy}>
            <Text style={styles.startTitle}>Prêt à commencer ?</Text>
            <Text style={styles.startText}>Tu peux encore modifier la séance avant de commencer.</Text>
          </View>
          <Pressable
            onPress={onStartSession}
            disabled={startBusy}
            accessibilityRole="button"
            accessibilityLabel="Démarrer ma séance"
            style={({ pressed }) => [
              styles.startButton,
              startBusy && styles.startButtonDisabled,
              pressed && !startBusy && styles.startButtonPressed,
            ]}
          >
            {startBusy ? (
              <ActivityIndicator size="small" color={colors.textOnAccent} />
            ) : (
              <Ionicons name="play" size={16} color={colors.textOnAccent} />
            )}
            <Text style={styles.startButtonText}>{startBusy ? 'DÉMARRAGE…' : 'DÉMARRER MA SÉANCE'}</Text>
          </Pressable>
        </View>
      ) : null}
    </View>
  );
}

function createStyles(colors) {
  return StyleSheet.create({
    header: {
      paddingHorizontal: spacing.md,
      paddingTop: 4,
      paddingBottom: 8,
      borderBottomWidth: StyleSheet.hairlineWidth,
      borderBottomColor: colors.border,
      backgroundColor: colors.background,
    },
    headerTop: {
      flexDirection: 'row',
      alignItems: 'center',
      minHeight: 48,
      gap: 4,
    },
    leading: { flex: 1, minWidth: 0, flexDirection: 'row', alignItems: 'center' },
    trailing: { flex: 1, minWidth: 0, alignItems: 'flex-end' },
    iconButton: {
      width: 44,
      height: 44,
      marginLeft: -8,
      alignItems: 'center',
      justifyContent: 'center',
    },
    logo: { width: 30, height: 34 },
    lightLogo: { width: 60, maxWidth: '100%', height: 34 },
    headerTitle: {
      flexShrink: 1,
      fontFamily: fontFamilies.display,
      fontSize: 22,
      lineHeight: 24,
      color: colors.text,
    },
    headerMeta: {
      marginTop: 6,
      fontFamily: fontFamilies.medium,
      fontSize: 12,
      lineHeight: 16,
      color: colors.textSecondary,
    },
    overviewButton: {
      minHeight: 44,
      maxWidth: '40%',
      paddingHorizontal: 8,
      alignItems: 'center',
      justifyContent: 'center',
    },
    overviewButtonText: {
      fontFamily: fontFamilies.bold,
      fontSize: 14,
      color: colors.text,
      textAlign: 'center',
    },
    coachTools: { flexDirection: 'row', flexWrap: 'wrap', columnGap: 14 },
    coachTool: {
      minHeight: 44,
      flexDirection: 'row',
      alignItems: 'center',
      justifyContent: 'center',
      gap: 6,
    },
    coachToolText: {
      fontFamily: fontFamilies.semiBold,
      fontSize: 12,
      color: colors.text,
    },
    startCard: {
      marginTop: 10,
      padding: 12,
      borderRadius: 14,
      borderWidth: 1,
      borderColor: colors.accent,
      backgroundColor: colors.accentSoft,
      gap: 10,
    },
    startCopy: { flex: 1 },
    startTitle: {
      fontFamily: fontFamilies.extraBold,
      fontSize: 12,
      color: colors.text,
    },
    startText: {
      marginTop: 2,
      fontFamily: fontFamilies.medium,
      fontSize: 10,
      lineHeight: 15,
      color: colors.textSecondary,
    },
    startButton: {
      minHeight: 44,
      paddingHorizontal: 14,
      borderRadius: 12,
      backgroundColor: colors.accent,
      flexDirection: 'row',
      alignItems: 'center',
      justifyContent: 'center',
      gap: 8,
    },
    startButtonText: {
      fontFamily: fontFamilies.extraBold,
      fontSize: 11,
      color: colors.textOnAccent,
    },
    startButtonDisabled: { opacity: 0.55 },
    startButtonPressed: { opacity: 0.82 },
    progressTrack: { flexDirection: 'row', gap: 4, marginTop: 4 },
    segment: { flex: 1, height: 5, borderRadius: 3, backgroundColor: colors.border },
    completedSegment: { backgroundColor: colors.accent },
    activeSegment: { backgroundColor: colors.secondaryAccent },
  });
}
