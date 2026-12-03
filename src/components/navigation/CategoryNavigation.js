import {Pressable, ScrollView, Text, View} from 'react-native';
import {fontFamilies} from '../../constants/typography';
import {useUgerodTheme} from '../../contexts/UgerodThemeContext';

export default function CategoryNavigation({items, value, onChange, label, disabled = false}) {
  const {colors} = useUgerodTheme();
  return (
    <ScrollView horizontal showsHorizontalScrollIndicator={false} accessibilityRole="radiogroup"
      accessibilityLabel={label} style={{width: '100%'}} contentContainerStyle={{flexGrow: 1, gap: 2}}>
      {items.map(item => {
        const active = item.code === value;
        return (
          <Pressable key={item.code} accessibilityRole="radio" aria-checked={active}
            disabled={disabled} onPress={() => onChange(item.code)}
            style={({pressed}) => ({flexGrow: 1, flexShrink: 0, minWidth: 44, minHeight: 44, paddingHorizontal: 6, paddingVertical: 4,
              alignItems: 'center', justifyContent: 'center', opacity: pressed || disabled ? 0.65 : 1})}>
            <View style={{alignSelf: 'center', alignItems: 'stretch', gap: 4}}>
              <Text numberOfLines={1} style={{fontFamily: active ? fontFamilies.semiBold : fontFamilies.regular,
                fontSize: 13, lineHeight: 19, color: active ? colors.text : colors.textSecondary}}>{item.label}</Text>
              <View style={{height: 3, borderRadius: 2,
                backgroundColor: active ? colors.secondaryAccent : 'transparent'}}/>
            </View>
          </Pressable>
        );
      })}
    </ScrollView>
  );
}
