import {useEffect, useRef, useState} from 'react';
import {Animated, Pressable, ScrollView, Text, View} from 'react-native';
import {fontFamilies} from '../../constants/typography';
import {useUgerodTheme} from '../../contexts/UgerodThemeContext';

export default function CategoryNavigation({items, value, onChange, label, disabled = false, slideIndicator = false}) {
  const {colors} = useUgerodTheme();
  const [slots, setSlots] = useState({}), [labels, setLabels] = useState({});
  const left = useRef(new Animated.Value(0)).current, width = useRef(new Animated.Value(0)).current;
  const positioned = useRef(false);
  const slot = slots[value], measured = labels[value];
  const sliding = slideIndicator && slot != null && measured != null;
  const targetLeft = sliding ? slot.x + (slot.width - measured) / 2 : 0;
  useEffect(() => {
    if (!sliding) { positioned.current = false; return; }
    if (!positioned.current) {left.setValue(targetLeft); width.setValue(measured); positioned.current = true; return;}
    const motion = Animated.parallel([
      Animated.timing(left, {toValue: targetLeft, duration: 270, useNativeDriver: false}),
      Animated.timing(width, {toValue: measured, duration: 270, useNativeDriver: false}),
    ]);
    motion.start();
    return () => motion.stop();
  }, [left, width, sliding, targetLeft, measured]);

  return <ScrollView horizontal showsHorizontalScrollIndicator={false} accessibilityRole="radiogroup"
    accessibilityLabel={label} style={{width: '100%'}} contentContainerStyle={{flexGrow: 1, gap: 2}}>
    {sliding ? <Animated.View pointerEvents="none" style={{position: 'absolute', left, bottom: 9,
      width, height: 3, borderRadius: 2, backgroundColor: colors.secondaryAccent}}/> : null}
    {items.map(item => {
      const active = item.code === value;
      return <Pressable key={item.code} accessibilityRole="radio" aria-checked={active}
        disabled={disabled} onPress={() => onChange(item.code)}
        onLayout={slideIndicator ? ({nativeEvent: {layout}}) => {
          setSlots(previous => previous[item.code]?.x === layout.x && previous[item.code]?.width === layout.width ? previous : {...previous, [item.code]: {x: layout.x, width: layout.width}});
        } : undefined}
        style={({pressed}) => ({flexGrow: 1, flexShrink: 0, minWidth: 44, minHeight: 44, paddingHorizontal: 6, paddingVertical: 4,
          alignItems: 'center', justifyContent: 'center', opacity: pressed || disabled ? 0.65 : 1})}>
        <View style={{alignSelf: 'center', alignItems: 'stretch', gap: 4}}
          onLayout={slideIndicator ? ({nativeEvent: {layout}}) => setLabels(previous => previous[item.code] === layout.width ? previous : {...previous, [item.code]: layout.width}) : undefined}>
          <Text numberOfLines={1} style={{fontFamily: active ? fontFamilies.semiBold : fontFamilies.regular,
            fontSize: 13, lineHeight: 19, color: active ? colors.text : colors.textSecondary}}>{item.label}</Text>
          <View style={{height: 3, borderRadius: 2, backgroundColor: active && !sliding ? colors.secondaryAccent : 'transparent'}}/>
        </View>
      </Pressable>;
    })}
  </ScrollView>;
}
