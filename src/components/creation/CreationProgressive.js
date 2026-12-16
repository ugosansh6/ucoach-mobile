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
export function CreationProgressiveSection({index,title,shortTitle,summary,question,active,completed,onOpen,onLayout,children,locked=false,variant='routine'}){
 const {colors:c}=useUgerodTheme(),s=theme(c);
 const daily=variant==='daily';
 const showQuestion=daily&&active&&Boolean(question);
 const accessibleTitle=[title,showQuestion?question:null,daily&&!active?summary:null].filter(Boolean).join(', ');
 const entrance=useRef(new Animated.Value(0)).current;
 useEffect(()=>{const animation=Animated.timing(entrance,{toValue:1,duration:180,useNativeDriver:true});animation.start();return()=>animation.stop();},[entrance]);
 return <Animated.View onLayout={onLayout} style={{opacity:entrance,transform:[{translateY:entrance.interpolate({inputRange:[0,1],outputRange:[5,0]})}],gap:daily?8:10}}>
  <Pressable accessibilityRole="button" disabled={locked} accessibilityState={{expanded:active,disabled:locked}} accessibilityLabel={accessibleTitle+(daily?(locked?', étape à venir':active?', étape active':completed?', validé, modifier':', modifier'):(active?'':', modifier'))} onPress={onOpen}
   style={({pressed})=>({flexDirection:'row',alignItems:'center',minHeight:daily?(active?44:completed?48:44):(active?44:49),paddingVertical:daily?3:active?3:7,gap:daily?10:11,
    borderBottomWidth:active?0:StyleSheet.hairlineWidth,borderBottomColor:c.border,opacity:locked&&!daily?0.5:pressed?0.76:1})}>
   <View style={{width:32,height:32,borderRadius:9,backgroundColor:!daily&&completed&&!active?c.accent:'transparent',alignItems:'center',justifyContent:'center'}}>
    {daily?<Text style={{...s.heading,fontSize:active?28:24,lineHeight:active?32:28,color:active?c.secondaryAccent:completed?c.accent:c.textMuted}}>{String(index+1).padStart(2,'0')}</Text>:completed&&!active?<Ionicons name="checkmark" size={18} color={c.textOnAccent} accessible={false}/>:<Text style={{...s.heading,fontSize:23,lineHeight:26,color:active?c.secondaryAccent:c.textMuted}}>{String(index+1).padStart(2,'0')}</Text>}
   </View>
   <View style={showQuestion?{flex:1,minWidth:0,flexDirection:'row',alignItems:'center',gap:10}:{flex:1,minWidth:0,gap:1}}>
    <Text style={daily?{...s.heading,fontSize:active?28:22,lineHeight:active?32:26,letterSpacing:0.35,color:locked?c.textSecondary:c.text,...(showQuestion?{maxWidth:'54%',flexShrink:1,minWidth:0}:{})}:active?{...s.label,fontSize:18,lineHeight:25}:s.muted}>{daily?(active?title:shortTitle).toLocaleUpperCase('fr-FR'):active?title:shortTitle}</Text>
    {showQuestion?<Text style={{...s.text,fontFamily:fontFamilies.medium,fontSize:14,lineHeight:19,color:c.textSecondary,flex:1,minWidth:0}}>{question}</Text>:null}
    {!active&&summary?<Text style={daily?{...s.muted,fontFamily:fontFamilies.medium,fontSize:13,lineHeight:18}:s.label}>{summary}</Text>:null}
   </View>
   {daily?(active||completed?<Ionicons name={active?'chevron-down':'checkmark-circle-outline'} size={20} color={active?c.secondaryAccent:c.accent} accessible={false}/>:null):<Ionicons name={locked?'lock-closed-outline':active?'chevron-down':'create-outline'} size={18} color={c.textMuted} accessible={false}/>}
  </Pressable>
  {active?<View style={{gap:12}}>{children}</View>:null}
 </Animated.View>;
}
