import { useState } from 'react';
import { Image, Modal, Pressable, SafeAreaView, Text, View } from 'react-native';
import { Ionicons } from '@expo/vector-icons';
import { StatusBar } from 'expo-status-bar';
import { useUgerodTheme } from '../../contexts/UgerodThemeContext';
import { fontFamilies } from '../../constants/typography';
import useReducedMotion from '../../hooks/useReducedMotion';
import { playerExerciseArtworkFrames } from '../../utils/exerciseArtwork';
import ExerciseArtworkGallery from './ExerciseArtworkGallery';

// Pure presentation; no execution callbacks, timers or workout state.
export default function PlayerExerciseArtwork({exercise, compact=false, thumbnailOnly=false, maxHeight=238}) {
  const {colors}=useUgerodTheme();
  const frames=playerExerciseArtworkFrames(exercise);
  if (!frames.length) return null;
  const name=exercise.name??exercise.exercise_name??exercise.display_name??'Exercice';
  return <Artwork key={JSON.stringify(frames.map(f=>f.uri))} frames={frames} name={name} colors={colors} compact={compact||thumbnailOnly} thumbnailOnly={thumbnailOnly} maxHeight={maxHeight}/>;
}

function Artwork({frames,name,colors,compact,thumbnailOnly,maxHeight}) {
  const [viewer,setViewer]=useState(null);
  const [failed,setFailed]=useState(false);
  const reducedMotion=useReducedMotion(!compact||viewer!==null);
  const close=()=>setViewer(null);
  if(compact&&failed&&viewer===null)return null;
  const thumbnail=compact?<Image source={{uri:frames[0].posterUri??frames[0].uri}} resizeMode="contain" style={{width:'100%',height:'100%'}} onError={()=>setFailed(true)} accessible={false}/>:null;
  const thumbnailStyle={width:60,height:60,flexShrink:0,borderRadius:9,overflow:'hidden',backgroundColor:colors.surfacePressed,alignItems:'center',justifyContent:'center'};
  if(thumbnailOnly)return <View style={thumbnailStyle}>{thumbnail}</View>;
  return <>
    {compact?<Pressable accessibilityRole="button" accessibilityLabel={'Agrandir : '+name} onPress={()=>setViewer(0)} style={thumbnailStyle}>
      {thumbnail}
      <View pointerEvents="none" style={{position:'absolute',right:3,bottom:3,backgroundColor:'rgba(0,0,0,.65)',borderRadius:8,padding:2}}><Ionicons name="expand-outline" size={12} color="#fff"/></View>
    </Pressable>:<ExerciseArtworkGallery frames={frames} name={name} colors={colors} maxHeight={maxHeight} paused={viewer!==null} reducedMotion={reducedMotion} hideUnavailable onOpen={setViewer}/>}
    {viewer!==null?<Modal visible animationType={reducedMotion?'none':'fade'} presentationStyle="fullScreen" onRequestClose={close}>
      <SafeAreaView style={{flex:1,backgroundColor:'#101114'}}>
        <StatusBar style="light"/>
        <View style={{flexDirection:'row',alignItems:'center',paddingHorizontal:16,paddingVertical:8,gap:12}}>
          <Text numberOfLines={1} style={{flex:1,color:'#fff',fontFamily:fontFamilies.semiBold,fontSize:16}}>{name}</Text>
          <Pressable accessibilityRole="button" accessibilityLabel="Fermer le visuel agrandi" onPress={close} style={{width:44,height:44,alignItems:'center',justifyContent:'center'}}><Ionicons name="close" size={26} color="#fff"/></Pressable>
        </View>
        <ExerciseArtworkGallery frames={frames} name={name} colors={colors} expanded initialIndex={viewer} reducedMotion={reducedMotion}/>
      </SafeAreaView>
    </Modal>:null}
  </>;
}
