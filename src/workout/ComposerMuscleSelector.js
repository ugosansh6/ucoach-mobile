
/**
 * The interactive intention map represents the selected training regions.
 * Anatomy paths are kept in a reusable SVG surface; selection logic stays here.
 */
import React, { useMemo, useState } from 'react';
import { Pressable, Text, View } from 'react-native';
import AthleticMuscleMap from '../components/body/AthleticMuscleMap';
import CatalogueMuscleMap from '../components/body/mannequin/CatalogueMuscleMap';
import { normalizeComposerRegions, toggleComposerRegion } from '../utils/composerPreferences';
import { MUSCLE_NAMES, PRIMARY_MUSCLE_COLOR, SECONDARY_MUSCLE_COLOR } from '../utils/exerciseDetailMuscles';

const GRAY = '#E4E7E2';
const STROKE = '#ABB5AA';

export const COMPOSER_TARGETS = [
  { value: null, label: 'UGEROD choisit' },
  { value: 'Upper', label: 'Haut du corps' },
  { value: 'Lower', label: 'Jambes' },
  { value: 'Core', label: 'Abdos / gainage' },
  { value: 'Back', label: 'Dos' },
  { value: 'Full Body', label: 'Corps entier' },
];

// This map represents the desired target only. It never estimates fatigue.
const INTENT_MUSCLES = {
  Upper: { primary: ['M01', 'M03', 'M04', 'M05'], secondary: ['M02', 'M13'] },
  Back: { primary: ['M02', 'M13', 'M12'], secondary: ['M04', 'M05'] },
  Lower: { primary: ['M06', 'M07', 'M08', 'M09'], secondary: ['M12'] },
  Core: { primary: ['M10', 'M11', 'M12'], secondary: ['M08'] },
  'Full Body': { primary: ['M01', 'M02', 'M06', 'M07', 'M08', 'M10'], secondary: ['M03', 'M04', 'M05', 'M09', 'M11', 'M12', 'M13'] },
};
const DAILY_PRIMARY_ADDITIONS = { Upper: ['M17'], Lower: ['M18', 'M19'] };

/**
 * Controlled target field. Values match the existing Composer target_region
 * contract (Upper / Lower / Core / Full Body), extending it with Back.
 */
export default function ComposerMuscleSelector({
  value, values, onChange, colors, fontFamilies, use3D = false, character = 'male', isDark = false,
  regionToggle, readOnly = false, stacked = false, showExtendedMuscles = false,
}) {
  const [side, setSide] = useState('front');
  const [inspected, setInspected] = useState(null);
  const multiple = Array.isArray(values);
  const selectedRegions = normalizeComposerRegions(multiple ? values : value);
  const colorsByMuscle = useMemo(() => {
    const mapped = {};
    for (const region of selectedRegions) {
      (INTENT_MUSCLES[region]?.secondary ?? []).forEach((id) => { mapped[id] = SECONDARY_MUSCLE_COLOR; });
    }
    for (const region of selectedRegions) {
      (INTENT_MUSCLES[region]?.primary ?? []).forEach((id) => { mapped[id] = PRIMARY_MUSCLE_COLOR; });
      if (showExtendedMuscles) {
        DAILY_PRIMARY_ADDITIONS[region]?.forEach((id) => { mapped[id] = PRIMARY_MUSCLE_COLOR; });
      }
    }
    return mapped;
  }, [JSON.stringify(selectedRegions), showExtendedMuscles]);

  const primary = Object.keys(colorsByMuscle).filter(id => colorsByMuscle[id] === PRIMARY_MUSCLE_COLOR).map(id => ({ id }));
  const secondary = Object.keys(colorsByMuscle).filter(id => colorsByMuscle[id] === SECONDARY_MUSCLE_COLOR).map(id => ({ id }));

  function choose(next) {
    if (readOnly) return;
    setInspected(null);
    if (multiple && regionToggle) onChange(regionToggle(selectedRegions, next));
    else onChange(multiple ? toggleComposerRegion(selectedRegions, next) : next);
    if (next === 'Back') setSide('back');
    if (next === 'Core') setSide('front');
  }

  function selectMuscle(id) {
    if (readOnly || !MUSCLE_NAMES[id] || ['M14', 'M15', 'M16'].includes(id)) return;
    setInspected(id);
    const category = ['M02', 'M12', 'M13'].includes(id) ? 'Back'
      : ['M06', 'M07', 'M08', 'M09', 'M18', 'M19'].includes(id) ? 'Lower'
        : ['M10', 'M11'].includes(id) ? 'Core' : 'Upper';
    if (multiple && regionToggle) onChange(regionToggle(selectedRegions, category));
    else onChange(multiple ? toggleComposerRegion(selectedRegions, category) : category);
    if (category === 'Back' || ['M07', 'M08', 'M12', 'M13'].includes(id)) setSide('back');
  }

  const fallbackMap = (
    <View>
          <View style={{ flexDirection: 'row', gap: 5, marginBottom: 6 }}>
            {[
              { id: 'front', label: 'FACE' },
              { id: 'back', label: 'DOS' },
            ].map((option) => {
              const selected = option.id === side;
              return (
                <Pressable key={option.id} onPress={() => setSide(option.id)}
                  accessibilityRole="button"
                  accessibilityState={{ selected }}
                  style={{ flex: 1, borderRadius: 9, paddingVertical: 7, alignItems: 'center', backgroundColor: selected ? colors.accent : colors.background }}>
                  <Text style={{ color: selected ? colors.textOnAccent : colors.textSecondary, fontFamily: fontFamilies.bold, fontSize: 10 }}>
                    {option.label}
                  </Text>
                </Pressable>
              );
            })}
          </View>
          <View style={{ height: 260, overflow: 'hidden' }}>
            <AthleticMuscleMap side={side} colorsByMuscle={colorsByMuscle} onTouch={selectMuscle} />
          </View>
    </View>
  );

  const targetOptions=stacked
    ? [...COMPOSER_TARGETS.filter(o=>o.value&&o.value!=='Full Body'),COMPOSER_TARGETS.find(o=>o.value==='Full Body'),COMPOSER_TARGETS[0]]
    : COMPOSER_TARGETS;
  const optionPanel=(
    <View style={stacked?{flexDirection:'row',flexWrap:'wrap',gap:8}:{width:'43%',gap:6,justifyContent:'center'}}>
          {targetOptions.map((option) => {
            const selected = option.value == null ? selectedRegions.length === 0
              : selectedRegions.includes(option.value);
            return (
              <Pressable
                key={option.label}
                onPress={() => choose(option.value)}
                disabled={readOnly}
                accessibilityRole={multiple && option.value && option.value !== 'Full Body' ? 'checkbox' : 'radio'}
                accessibilityState={multiple && option.value && option.value !== 'Full Body' ? { checked: selected, disabled: readOnly } : { selected, disabled: readOnly }}
                aria-checked={selected}
                style={{
                  minHeight: stacked?46:42, justifyContent: 'center',
                  ...(stacked?{width:'48%',flexGrow:1,alignItems:'center'}:{}),
                  borderWidth: 1, borderRadius: 12, paddingHorizontal: 10,
                  borderColor: selected ? colors.accent : colors.border,
                  backgroundColor: selected ? colors.accent : colors.surface,
                }}
              >
                <Text style={{
                  fontFamily: selected ? fontFamilies.bold : fontFamilies.medium,
                  fontSize: stacked?13:12, lineHeight: 18,
                  color: selected ? colors.textOnAccent : colors.text,
                }}>{option.label}</Text>
              </Pressable>
            );
          })}
        </View>
  );
  const mapPanel=(
    <View style={stacked?{width:'100%',minWidth:0}:{flex:1,minWidth:0,borderRadius:15,borderWidth:1,borderColor:colors.border,backgroundColor:colors.surface,padding:7}}>
          {use3D ? (
            <CatalogueMuscleMap compact={!stacked} training={stacked} character={character} primary={primary} secondary={secondary}
              hasSurfaceMuscles={primary.length + secondary.length > 0}
              colors={colors} isDark={isDark} onMusclePress={readOnly ? undefined : selectMuscle} fallback={fallbackMap} />
          ) : fallbackMap}
          {inspected ? <Text style={{ fontFamily: fontFamilies.medium, fontSize: 10, textAlign: 'center', color: colors.accent }} numberOfLines={2}>{MUSCLE_NAMES[inspected]}</Text> : null}
        </View>
  );
  return (
    <View>
      <View style={{flexDirection:stacked?'column':'row',gap:stacked?12:12,alignItems:'stretch'}}>
        {stacked?<>{mapPanel}{optionPanel}</>:<>{optionPanel}{mapPanel}</>}
      </View>
      <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 10, marginTop: 10, alignItems: 'center' }}>
        {[
          [PRIMARY_MUSCLE_COLOR, 'Principal'],
          [SECONDARY_MUSCLE_COLOR, 'Secondaire'],
          [GRAY, 'Non ciblé'],
        ].map(([color, label]) => (
          <View key={label} style={{ flexDirection: 'row', alignItems: 'center', gap: 4 }}>
            <View style={{ width: 9, height: 9, borderRadius: 3, backgroundColor: color, borderWidth: color === GRAY ? 1 : 0, borderColor: STROKE }} />
            <Text style={{ fontFamily: fontFamilies.medium, fontSize: 10, color: colors.textSecondary }}>{label}</Text>
          </View>
        ))}
      </View>
    </View>
  );
}
