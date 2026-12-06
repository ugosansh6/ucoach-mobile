import ExerciseDetail from '../../src/components/exercises/ExerciseDetail';
import CatalogueMuscleMap from '../../src/components/body/mannequin/CatalogueMuscleMap';
import { router, useLocalSearchParams, useFocusEffect } from 'expo-router';
import { useCallback, useState } from 'react';
import { ActivityIndicator, Pressable, SafeAreaView, Text, View } from 'react-native';
import { Ionicons } from '@expo/vector-icons';
import { useUgerodTheme } from '../../src/contexts/UgerodThemeContext';
import { fontFamilies } from '../../src/constants/typography';
import { getExerciseById, getExerciseFavorites, setExerciseFavorite } from '../../src/services/exerciseService';

export default function ExerciseDetailScreen() {
  const {exerciseId}=useLocalSearchParams(),{colors,isDark}=useUgerodTheme();
  const [exercise,setExercise]=useState(null),[favorite,setFavorite]=useState(false),[loading,setLoading]=useState(true),[error,setError]=useState(''),[retry,setRetry]=useState(0);
  useFocusEffect(useCallback(()=>{let active=true;setLoading(true);setError('');setExercise(null);
    Promise.all([getExerciseById(String(exerciseId??'')),getExerciseFavorites()]).then(([row,ids])=>{if(active){setExercise(row);setFavorite(ids.includes(row?.id));}}).catch(()=>{if(active)setError('Impossible de charger cette fiche. Réessaie.');}).finally(()=>{if(active)setLoading(false)});
    return ()=>{active=false};
  },[exerciseId,retry]));
  async function toggle(next){setFavorite(await setExerciseFavorite(exercise.id,next));}
  if(!loading&&exercise&&!error)return <ExerciseDetail key={exercise.id} embedded exercise={exercise} colors={colors} isDark={isDark} onClose={()=>router.back()} closeLabel="Retour au catalogue" favorite={favorite} onToggleFavorite={toggle} MuscleMap={CatalogueMuscleMap}/>;
  return <SafeAreaView style={{flex:1,backgroundColor:colors.background}}><View style={{padding:18,gap:16}}>
    <Pressable accessibilityRole="button" accessibilityLabel="Retour au catalogue" onPress={()=>router.back()} style={{alignSelf:'flex-start',minHeight:44,justifyContent:'center'}}><Ionicons name="arrow-back" size={24} color={colors.text}/></Pressable>
    {loading?<ActivityIndicator color={colors.accent}/>:<><Text accessibilityRole={error?'alert':undefined} style={{color:colors.text,fontFamily:fontFamilies.regular,fontSize:14}}>{error||'Cet exercice n’est pas disponible.'}</Text>{error?<Pressable accessibilityRole="button" onPress={()=>setRetry(n=>n+1)} style={{minHeight:44,justifyContent:'center'}}><Text style={{color:colors.accent,fontFamily:fontFamilies.semiBold}}>Réessayer</Text></Pressable>:null}</>}
  </View></SafeAreaView>;
}
