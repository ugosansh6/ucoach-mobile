import {useEffect, useRef, useState} from 'react';
import {Animated, Pressable, ScrollView, Text, View} from 'react-native';
import {fontFamilies} from '../../constants/typography';
import {useUgerodTheme} from '../../contexts/UgerodThemeContext';

export default function CategoryNavigation({items, value, onChange, label, disabled = false, slideIndicator = false}) {
  const {colors} = useUgerodTheme();
  const [centers, setCenters] = useState({});
  const indicator = useRef(new Animated.Value(0)).current;
  const positioned = useRef(false);
  const target = centers[value];
  const sliding = slideIndicator && target != null;
  useEffect(() => {
    if (!sliding) { positioned.current = false; return; }
    if (!positioned.current) { indicator.setValue(target); positioned.current = true; return; }
    const motion = Animated.timing(indicator, {toValue: target, duration: 270, useNativeDriver: true});
    motion.start();
    return () => motion.stop();
  }, [indicator, sliding, target]);

  return (
    <ScrollView horizontal showsHorizontalScrollIndicator={false} accessibilityRole="radiogroup"
      accessibilityLabel={label} style={{width: '100%'}} contentContainerStyle={{flexGrow: 1, gap: 2}}>
      {sliding ? <Animated.View pointerEvents="none" style={{position: 'absolute', left: 0, bottom: 9,
        width: 18, height: 3, borderRadius: 2, backgroundColor: colors.secondaryAccent,
        transform: [{translateX: indicator}]}}/> : null}
      {items.map(item => {
        const active = item.code === value;
        return (
          <Pressable key={item.code} accessibilityRole="radio" aria-checked={active}
            disabled={disabled} onPress={() => onChange(item.code)}
            onLayout={slideIndicator ? ({nativeEvent: {layout}}) => {
              const center = layout.x + layout.width / 2 - 9;
              setCenters(previous => previous[item.code] === center ? previous : {...previous, [item.code]: center});
            } : undefined}
            style={({pressed}) => ({flexGrow: 1, flexShrink: 0, minWidth: 44, minHeight: 44, paddingHorizontal: 6, paddingVertical: 4,
              alignItems: 'center', justifyContent: 'center', opacity: pressed || disabled ? 0.65 : 1})}>
            <View style={{alignSelf: 'center', alignItems: 'stretch', gap: 4}}>
              <Text numberOfLines={1} style={{fontFamily: active ? fontFamilies.semiBold : fontFamilies.regular,
                fontSize: 13, lineHeight: 19, color: active ? colors.text : colors.textSecondary}}>{item.label}</Text>
              <View style={{height: 3, borderRadius: 2,
                backgroundColor: active && !sliding ? colors.secondaryAccent : 'transparent'}}/>
            </View>
          </Pressable>
        );
      })}
    </ScrollView>
  );
}
