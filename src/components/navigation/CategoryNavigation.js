import {Pressable, ScrollView, Text, View} from 'react-native';
import {fontFamilies} from '../../constants/typography';
import {useUgerodTheme} from '../../contexts/UgerodThemeContext';

export default function CategoryNavigation({items, value, onChange, label, disabled = false}) {
  const {colors} = useUgerodTheme();
  return (
    <ScrollView horizontal showsHorizontalScrollIndicator={false} accessibilityRole="radiogroup"
      accessibilityLabel={label} contentContainerStyle={{gap: 5}}>
      {items.map(item => {
        const active = item.code === value;
        return (
          <Pressable key={item.code} accessibilityRole="radio" aria-checked={active}
            disabled={disabled} onPress={() => onChange(item.code)}
            style={({pressed}) => ({minWidth: 44, minHeight: 44, paddingHorizontal: 8, paddingVertical: 8,
              alignItems: 'center', justifyContent: 'center', opacity: pressed || disabled ? 0.65 : 1})}>
            <Text style={{fontFamily: active ? fontFamilies.semiBold : fontFamilies.regular,
              fontSize: 13, lineHeight: 19, color: active ? colors.text : colors.textSecondary}}>{item.label}</Text>
            {active ? <View style={{position: 'absolute', bottom: 3, width: 18, height: 3, borderRadius: 2,
              backgroundColor: colors.secondaryAccent}}/> : null}
          </Pressable>
        );
      })}
    </ScrollView>
  );
}
