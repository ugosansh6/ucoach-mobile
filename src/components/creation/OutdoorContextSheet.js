import { useState } from 'react';
import { Ionicons } from '@expo/vector-icons';
import { Modal, Pressable, ScrollView, StyleSheet, Switch, Text, View } from 'react-native';
import { selectableOutdoorPlaces, terrainOptionsForPlace } from '../../constants/outdoorContext';
import { fontFamilies } from '../../constants/typography';
import { useUgerodTheme } from '../../contexts/UgerodThemeContext';
import { composerOutdoorContext } from '../../utils/composerOutdoor';
import {
  frameOutdoorPlace,
  frameSelectPlace,
  frameSelectSurface,
  frameSurfaceValid,
} from '../../utils/composerFrame';
import { CreationActionButton } from './CreationProgressive';

const places = selectableOutdoorPlaces();

function ChoiceGrid({ choices, selected, onSelect, colors }) {
  const rows = Array.from({ length: Math.ceil(choices.length / 2) }, (_, index) =>
    choices.slice(index * 2, index * 2 + 2));
  return (
    <View style={styles.grid}>
      {rows.map((row) => (
        <View key={row[0].code} style={styles.row}>
          {row.map(({ code, label }) => {
            const checked = selected === code;
            return (
              <Pressable
                key={code}
                accessibilityRole="radio"
                accessibilityState={{ selected: checked, checked }}
                onPress={() => onSelect(code)}
                style={({ pressed }) => [
                  styles.choice,
                  { backgroundColor: checked ? colors.equipmentSelected : colors.equipmentNeutral },
                  pressed && styles.pressed,
                ]}
              >
                <Text style={[styles.choiceText, { color: checked ? colors.text : colors.textSecondary }]}>{label}</Text>
                {checked && <Ionicons name="checkmark" size={18} color={colors.secondaryAccent} accessible={false} />}
              </Pressable>
            );
          })}
          {row.length === 1 && <View style={styles.spacer} />}
        </View>
      ))}
    </View>
  );
}

export default function OutdoorContextSheet({ value, onClose, onConfirm }) {
  const { colors } = useUgerodTheme();
  const [draft, setDraft] = useState(() => composerOutdoorContext({}, value));
  const place = frameOutdoorPlace(draft);
  const terrains = terrainOptionsForPlace(place);
  const valid = frameSurfaceValid(draft);
  const headingStyle = [styles.heading, { color: colors.text }];

  return (
    <Modal visible transparent animationType="fade" onRequestClose={onClose}>
      <View style={styles.backdrop}>
        <Pressable style={StyleSheet.absoluteFill} onPress={onClose} accessible={false} />
        <View accessibilityViewIsModal style={[styles.sheet, { backgroundColor: colors.surface }]}>
          <View style={styles.header}>
            <Text accessibilityRole="header" style={[styles.title, { color: colors.text }]}>
              ENTRAÎNEMENT EXTÉRIEUR<Text style={{ color: colors.secondaryAccent }}>.</Text>
            </Text>
            <Pressable accessibilityRole="button" accessibilityLabel="Fermer" onPress={onClose} style={styles.close}>
              <Ionicons name="close" size={24} color={colors.text} accessible={false} />
            </Pressable>
          </View>
          <ScrollView bounces={false} contentContainerStyle={styles.content}>
            <View style={styles.section}>
              <Text accessibilityRole="header" style={headingStyle}>Où t’entraînes-tu ?</Text>
              <ChoiceGrid choices={places} selected={draft.place_code} colors={colors}
                onSelect={(code) => setDraft((current) => frameSelectPlace(current, code))} />
            </View>
            {terrains.length > 0 && (
              <View style={styles.section}>
                <Text accessibilityRole="header" style={headingStyle}>Sur quel terrain ?</Text>
                <ChoiceGrid choices={terrains} selected={draft.surface_code} colors={colors}
                  onSelect={(code) => setDraft((current) => frameSelectSurface(current, code))} />
              </View>
            )}
            <View style={styles.section}>
              <Text accessibilityRole="header" style={headingStyle}>Conditions d’entraînement</Text>
              <View style={[styles.condition, { backgroundColor: colors.equipmentNeutral }]}>
                <View style={styles.spacer}>
                  <Text style={[styles.choiceText, { color: colors.text }]}>Course à pied possible</Text>
                  <Text style={[styles.description, { color: colors.textSecondary }]}>Le lieu permet de courir librement.</Text>
                </View>
                <Switch
                  accessibilityLabel="Course à pied possible"
                  accessibilityHint="Le lieu permet de courir librement."
                  value={draft.running_allowed}
                  trackColor={{ false: colors.borderStrong, true: colors.accent }}
                  thumbColor={colors.textOnAccent}
                  onValueChange={(running_allowed) => setDraft((current) => ({ ...current, running_allowed }))}
                />
              </View>
            </View>
          </ScrollView>
          <View style={styles.footer}>
            <CreationActionButton title="Valider mon environnement" primary disabled={!valid}
              onPress={() => valid && onConfirm(draft)} />
          </View>
        </View>
      </View>
    </Modal>
  );
}

const styles = StyleSheet.create({
  backdrop: { flex: 1, justifyContent: 'flex-end', alignItems: 'center', backgroundColor: 'rgba(0,0,0,0.55)' },
  sheet: { width: '100%', maxWidth: 620, maxHeight: '90%', borderTopLeftRadius: 24, borderTopRightRadius: 24 },
  header: { flexDirection: 'row', alignItems: 'center', paddingHorizontal: 20, paddingTop: 16, paddingBottom: 8, gap: 8 },
  title: { flex: 1, fontFamily: fontFamilies.display, fontSize: 30, lineHeight: 34 },
  close: { width: 44, height: 44, alignItems: 'center', justifyContent: 'center' },
  content: { paddingHorizontal: 20, paddingTop: 4, paddingBottom: 10, gap: 18 },
  section: { gap: 8 },
  heading: { fontFamily: fontFamilies.bold, fontSize: 16, lineHeight: 22 },
  grid: { gap: 6 },
  row: { flexDirection: 'row', gap: 6 },
  choice: { flex: 1, minHeight: 46, minWidth: 0, borderRadius: 8, paddingVertical: 8, paddingHorizontal: 10, flexDirection: 'row', alignItems: 'center', gap: 5 },
  choiceText: { flexShrink: 1, fontFamily: fontFamilies.semiBold, fontSize: 15, lineHeight: 20 },
  pressed: { opacity: 0.8 },
  spacer: { flex: 1, minWidth: 0 },
  condition: { minHeight: 56, flexDirection: 'row', alignItems: 'center', gap: 10, borderRadius: 8, paddingVertical: 8, paddingHorizontal: 10 },
  description: { paddingTop: 2, fontFamily: fontFamilies.regular, fontSize: 13, lineHeight: 18 },
  footer: { paddingHorizontal: 20, paddingTop: 4, paddingBottom: 28 },
});
