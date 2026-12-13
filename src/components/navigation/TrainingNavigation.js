import {useCallback} from 'react';
import {router,useFocusEffect,useNavigation} from 'expo-router';
import {Pressable,Text,View} from 'react-native';
import {Ionicons} from '@expo/vector-icons';
import {useUgerodTheme} from '../../contexts/UgerodThemeContext';
import {fontFamilies} from '../../constants/typography';

export function rootTabBarStyle(isDark){
 return {height:72,paddingTop:5,paddingBottom:7,backgroundColor:isDark?'#0A0E0C':'#F4F2ED',borderTopWidth:1,borderTopColor:isDark?'rgba(173,184,170,0.16)':'rgba(54,61,52,0.13)'};
}
export default function TrainingNavigation({section,onSelect}){
 const {colors:c}=useUgerodTheme();
 return <View style={{gap:10}}>
   <View style={{flexDirection:'row',alignItems:'center',justifyContent:'space-between'}}>
    <Text style={{fontFamily:fontFamilies.display,fontSize:32,color:c.text}}>ENTRAÎNEMENT.</Text>
    <Pressable accessibilityRole="button" accessibilityLabel="Mon profil" onPress={()=>router.push('/profile')} style={{width:44,height:44,alignItems:'center',justifyContent:'center'}}><Ionicons name="person-circle-outline" size={29} color={c.text}/></Pressable>
   </View>
   <View accessibilityRole="tablist" style={{flexDirection:'row',borderBottomWidth:1,borderBottomColor:c.border}}>
    {[['week','Ma semaine'],['programmes','Programmes'],['routines','Routines']].map(([key,label])=><Pressable key={key} accessibilityRole="tab" accessibilityState={{selected:section===key}} onPress={()=>onSelect(key)} style={{flex:1,minHeight:44,justifyContent:'center',borderBottomWidth:section===key?3:0,borderBottomColor:c.secondaryAccent}}>
     <Text style={{textAlign:'center',fontFamily:section===key?fontFamilies.semiBold:fontFamilies.regular,fontSize:13,color:section===key?c.text:c.textSecondary}}>{label}</Text>
    </Pressable>)}
   </View>
 </View>;
}

export function useTrainingSubflow(hidden){
 const navigation=useNavigation();
 const {isDark}=useUgerodTheme();
 useFocusEffect(useCallback(()=>{
   if(!hidden)return;
   navigation.setOptions({tabBarStyle:{display:'none'}});
   return ()=>navigation.setOptions({tabBarStyle:rootTabBarStyle(isDark)});
 },[hidden,navigation,isDark]));
}
