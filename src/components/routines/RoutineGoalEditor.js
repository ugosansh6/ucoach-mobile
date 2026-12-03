import {Ionicons} from '@expo/vector-icons';
import {Pressable, Text, View} from 'react-native';
import {fontFamilies} from '../../constants/typography';
import {useUgerodTheme} from '../../contexts/UgerodThemeContext';

export default function RoutineGoalEditor({target, onChange, onSave, saving, error, effectiveLabel, onCancel}) {
  const {colors: c} = useUgerodTheme();
  const label = {fontFamily: fontFamilies.semiBold, fontSize: 14, color: c.text};
  const secondary = {fontFamily: fontFamilies.regular, fontSize: 12, lineHeight: 17, color: c.textSecondary};
  const counter = (icon, name, disabled, delta) => <Pressable accessibilityRole="button" accessibilityLabel={name}
    disabled={saving || disabled} onPress={() => onChange(Math.min(7, Math.max(1, target + delta)))}
    style={({pressed}) => ({width: 44, height: 44, borderRadius: 12, alignItems: 'center', justifyContent: 'center',
      backgroundColor: c.surfacePressed, opacity: disabled || saving ? 0.4 : pressed ? 0.7 : 1})}>
    <Ionicons name={icon} color={c.text} size={22} accessible={false}/>
  </Pressable>;
  return <View style={{gap: 10}}>
    <Text style={{...label, textAlign: 'center'}}>Objectif hebdomadaire</Text>
    <View style={{flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 16, paddingVertical: 5}}>
      {counter('remove', 'Diminuer l’objectif', target === 1, -1)}
      <View style={{minWidth: 100, alignItems: 'center'}}>
        <Text accessibilityLiveRegion="polite" style={{fontFamily: fontFamilies.display, color: c.text, fontSize: 42, lineHeight: 45}}>{target}</Text>
        <Text style={secondary}>fois / semaine</Text>
      </View>
      {counter('add', 'Augmenter l’objectif', target === 7, 1)}
    </View>
    <Text style={{...secondary, textAlign: 'center'}}>{effectiveLabel} · Sur cet appareil</Text>
    {error ? <Text accessibilityRole="alert" style={secondary}>Impossible d’enregistrer l’objectif. Réessaie.</Text> : null}
    <Pressable accessibilityRole="button" disabled={saving} onPress={onSave}
      style={({pressed}) => ({minHeight: 44, borderRadius: 9, backgroundColor: c.accent, flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 7, opacity: saving || pressed ? 0.6 : 1})}>
      <Ionicons name="checkmark" size={18} color={c.textOnAccent} accessible={false}/>
      <Text style={{...label, color: c.textOnAccent}}>{saving ? 'Enregistrement…' : 'Enregistrer'}</Text>
    </Pressable>
    {onCancel ? <Pressable accessibilityRole="button" disabled={saving} onPress={onCancel} style={{minHeight: 44, alignItems: 'center', justifyContent: 'center'}}><Text style={label}>Annuler</Text></Pressable> : null}
  </View>;
}
