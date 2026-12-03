import {createElement,useEffect,useRef,useState} from 'react';
import {Pressable,Text,View} from 'react-native';
import {readCoverFile} from './coverPhoto';

export default function CoverLiveCamera({stream,onCapture,onCancel,colors}){
 const video=useRef(null);
 const [ready,setReady]=useState(false),[error,setError]=useState('');
 useEffect(()=>{
   const element=video.current;
   element.srcObject=stream;
   element.play().catch(()=>setError('Impossible d’afficher l’appareil photo.'));
   return ()=>{element.srcObject=null;stream.getTracks().forEach(track=>track.stop());};
 },[stream]);
 async function capture(){
   const source=video.current;
   if(!source?.videoWidth)return;
   try{
     const canvas=document.createElement('canvas');
     canvas.width=source.videoWidth;
     canvas.height=source.videoHeight;
     canvas.getContext('2d').drawImage(source,0,0);
     const file=await new Promise(resolve=>canvas.toBlob(resolve,'image/jpeg',0.9));
     if(!file)throw new Error('Impossible de prendre la photo.');
     onCapture(await readCoverFile(file));
   }catch(error){setError(error.message);}
 }
 return <View style={{gap:10}}>
  {createElement('video',{ref:video,playsInline:true,muted:true,onLoadedMetadata:()=>setReady(true),style:{width:'100%',maxHeight:280}})}
  {error?<Text accessibilityRole="alert" style={{color:colors.text}}>{error}</Text>:null}
  <Pressable accessibilityRole="button" disabled={!ready} onPress={capture} style={{padding:12,minHeight:44,backgroundColor:colors.surfacePressed}}><Text style={{color:colors.text}}>Capturer</Text></Pressable>
  <Pressable accessibilityRole="button" onPress={onCancel} style={{padding:12,minHeight:44}}><Text style={{color:colors.text}}>Annuler la prise de photo</Text></Pressable>
 </View>;
}
