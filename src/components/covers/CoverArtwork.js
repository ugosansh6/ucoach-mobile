import {useState} from 'react';
import {Image} from 'expo-image';
import {Ionicons} from '@expo/vector-icons';
import {StyleSheet,View} from 'react-native';
import {personalCoverPreset} from '../../utils/personalCoverPresets';
import {programCoverPreset,validProgramCover} from '../../utils/programCovers';

export default function CoverArtwork({entry,legacy,defaultPhoto,fallback='strength',iconSize=30,decorationSize}){
 const [failed,setFailed]=useState(null);
 const old=!entry&&validProgramCover(legacy)?legacy:null;
 const uri=entry?.mode==='photo'?entry.uri:old?.type==='photo'?old.uri:null;
 const preset=personalCoverPreset(entry?.mode==='preset'?entry.preset:old?.type==='preset'?old.id:null);
 const image=uri&&uri!==failed?{uri}:preset?.source ?? (!preset?defaultPhoto:null);
 if(image)return <Image source={image} contentFit="cover" style={StyleSheet.absoluteFillObject}
  cachePolicy={uri?'memory':'disk'} recyclingKey={uri??(preset?.id??'fallback')} onError={uri?()=>setFailed(uri):undefined} accessible={false}/>;
 const graphic=preset??programCoverPreset(null,fallback);
 return <View style={{...StyleSheet.absoluteFillObject,backgroundColor:graphic.background,alignItems:'center',justifyContent:'center'}}>
  {decorationSize?<><View style={{position:'absolute',width:decorationSize*1.7,height:decorationSize*1.7,borderWidth:1,
   borderColor:graphic.foreground+'35',borderRadius:decorationSize,right:-decorationSize*0.45,top:-decorationSize*0.6}}/>
   <View style={{position:'absolute',width:decorationSize,height:decorationSize,borderWidth:1,
    borderColor:graphic.foreground+'40',borderRadius:decorationSize,bottom:-decorationSize*0.5,left:-decorationSize*0.2}}/></>:null}
  <Ionicons name={graphic.icon} size={iconSize} color={graphic.foreground} accessible={false}/>
 </View>;
}
