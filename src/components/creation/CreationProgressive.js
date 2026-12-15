import {useEffect,useRef} from 'react';
import {Animated,Pressable,StyleSheet,Text,View} from 'react-native';
import {Ionicons} from '@expo/vector-icons';
import {useUgerodTheme} from '../../contexts/UgerodThemeContext';
import {fontFamilies} from '../../constants/typography';

// Shared creation navigation: exact routine section and action styling.
function theme(c){
 const text={color:c.text,fontFamily:fontFamilies.regular,fontSize:14,lineHeight:20};
 return {text,muted:{...text,color:c.textSecondary,fontSize:12,lineHeight:17},label:{...text,fontFamily:fontFamilies.semiBold},heading:{color:c.text,fontFamily:fontFamilies.display,fontSize:30,lineHeight:33,letterSpacing:0.6},eyebrow:{color:c.textMuted,fontFamily:fontFamilies.bold,fontSize:10,letterSpacing:1.2},panel:{backgroundColor:c.surface,borderRadius:16,borderWidth:1,borderColor:c.border,padding:15,gap:12},row:{flexDirection:'row',alignItems:'center',gap:10},field:{...text,backgroundColor:c.surfacePressed,borderRadius:10,borderWidth:1,borderColor:c.border,minHeight:48,paddingHorizontal:12,paddingVertical:9},action:{minHeight:48,borderRadius:12,paddingHorizontal:15,paddingVertical:10,flexDirection:'row',justifyContent:'center',alignItems:'center',gap:8}};
}
export function CreationActionButton({title,onPress,primary=false,icon,disabled=false,compact=false}){
 const {colors:c}=useUgerodTheme(),s=theme(c);
 return <Pressable accessibilityRole="button" disabled={disabled} onPress={onPress} style={({pressed})=>[s.action,{minHeight:compact?44:52,backgroundColor:primary?c.accent:c.surface,borderWidth:1,borderColor:primary?c.accent:c.border,opacity:disabled?0.45:pressed?0.78:1}]}>{icon?<Ionicons name={icon} size={20} color={primary?c.textOnAccent:c.text}/>:null}<Text style={{...s.label,color:primary?c.textOnAccent:c.text}}>{title}</Text></Pressable>;
}
export function CreationProgressiveSection({index,title,shortTitle,summary,active,completed,onOpen,onLayout,children,locked=false}){
 const {colors:c}=useUgerodTheme(),s=theme(c);
 const entrance=useRef(new Animated.Value(0)).current;
 useEffect(()=>{const animation=Animated.timing(entrance,{toValue:1,duration:180,useNativeDriver:true});animation.start();return()=>animation.stop();},[entrance]);
 return <Animated.View onLayout={onLayout} style={{opacity:entrance,transform:[{translateY:entrance.interpolate({inputRange:[0,1],outputRange:[5,0]})}],gap:10}}>
  <Pressable accessibilityRole="button" disabled={locked} accessibilityState={{expanded:active,disabled:locked}} accessibilityLabel={title+(active?'':', modifier')} onPress={onOpen}
   style={({pressed})=>({flexDirection:'row',alignItems:'center',minHeight:active?44:49,paddingVertical:active?3:7,gap:11,
    borderBottomWidth:active?0:StyleSheet.hairlineWidth,borderBottomColor:c.border,opacity:locked?0.5:pressed?0.76:1})}>
   <View style={{width:32,height:32,borderRadius:9,backgroundColor:completed&&!active?c.accent:'transparent',alignItems:'center',justifyContent:'center'}}>
    {completed&&!active?<Ionicons name="checkmark" size={18} color={c.textOnAccent} accessible={false}/>:<Text style={{...s.heading,fontSize:23,lineHeight:26,color:active?c.secondaryAccent:c.textMuted}}>{String(index+1).padStart(2,'0')}</Text>}
   </View>
   <View style={{flex:1,minWidth:0,gap:1}}>
    <Text style={active?{...s.label,fontSize:18,lineHeight:25}:s.muted}>{active?title:shortTitle}</Text>
    {!active&&summary?<Text style={s.label}>{summary}</Text>:null}
   </View>
   <Ionicons name={locked?'lock-closed-outline':active?'chevron-down':'create-outline'} size={18} color={c.textMuted} accessible={false}/>
  </Pressable>
  {active?<View style={{gap:12}}>{children}</View>:null}
 </Animated.View>;
}
