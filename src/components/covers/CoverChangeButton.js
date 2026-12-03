import {useEffect,useRef,useState} from 'react';
import {Ionicons} from '@expo/vector-icons';
import {ActivityIndicator,Modal,Pressable,ScrollView,Text,View} from 'react-native';
import {Image} from 'expo-image';
import {SafeAreaView} from 'react-native-safe-area-context';
import {useUgerodTheme} from '../../contexts/UgerodThemeContext';
import {fontFamilies} from '../../constants/typography';
import {INITIAL_CROP,coverCrop,coverDataUri} from '../../utils/personalCoverPhoto';
import {PERSONAL_COVER_PRESETS} from '../../utils/personalCoverPresets';
import {validProgramCover} from '../../utils/programCovers';
import {pickCoverPhoto,prepareCoverJpeg,takeCoverPhoto,webCamera} from './coverPhoto';
import CoverArtwork from './CoverArtwork';
import CoverLiveCamera from './CoverLiveCamera';

function CoverEditor({library,kind,contentId,draft,legacy,defaultPhoto,fallback,onClose}){
 const {colors:c}=useUgerodTheme();
 const [layout,setLayout]=useState(0),[choice,setChoice]=useState(null),[photo,setPhoto]=useState(null),[crop,setCrop]=useState(INITIAL_CROP);
 const [stream,setStream]=useState(null),[presets,setPresets]=useState(false),[busy,setBusy]=useState(false),[error,setError]=useState('');
 const opened=useRef(null);
 if(!opened.current&&library.ready)opened.current={entry:library.get(kind,contentId)};
 const live=useRef(true),lock=useRef(false),stale=useRef(false);
 useEffect(()=>{live.current=true;return()=>{live.current=false;};},[]);
 useEffect(()=>()=>photo?.cleanup?.(),[photo]);
 useEffect(()=>()=>stream?.getTracks?.().forEach(track=>track.stop()),[stream]);
 const txt={fontFamily:fontFamilies.regular,fontSize:14,color:c.text};
 const strong={...txt,fontFamily:fontFamilies.semiBold};
 const rect=photo?coverCrop(photo,crop):null;
 const scale=rect&&layout?layout/rect.width:0;
 const legacyAvailable=!opened.current?.entry&&legacy&&validProgramCover(legacy);
 const canSave=choice&&!busy&&library.ready&&!stale.current;
 const showChoice=choice?.type==='legacy'?null:choice?.type==='preset'?{mode:'preset',preset:choice.id}:choice?.type==='default'?{mode:'default'}:opened.current?.entry;

 function adjust(key, delta, low, high){
  setCrop(current=>({...current,[key]:Math.min(high,Math.max(low,current[key]+delta))}));
 }
 function choosePhoto(value){
  if(!live.current){value?.cleanup?.();return;}
  if(!value)return;
  setCrop(INITIAL_CROP);
  setChoice({type:'photo'});
  setPhoto(value);
  setPresets(false);
 }
 async function pick(camera){
  if(lock.current)return;
  lock.current=true;setBusy(true);setError('');
  try{
   const value=await (camera?takeCoverPhoto():pickCoverPhoto());
   if(camera&&webCamera){
    if(live.current)setStream(value);
    else value?.getTracks().forEach(track=>track.stop());
   }else choosePhoto(value);
  }catch(err){if(live.current)setError(err?.message||'Impossible de charger la photo.');}
  finally{lock.current=false;if(live.current)setBusy(false);}
 }
 function select(value){
  setPhoto(null);setChoice(value);setPresets(false);setError('');
 }
 async function confirm(){
  if(!canSave||lock.current)return;
  lock.current=true;setBusy(true);setError('');
  try{
   let value=choice;
   if(choice.type==='photo')value={type:'photo',base64:await prepareCoverJpeg(photo,rect)};
   if(choice.type==='legacy')value=legacy.type==='preset'?legacy:{type:'photo',base64:legacy.uri.split(',')[1]};
   await library.save(kind,contentId,value,opened.current?.entry,draft);
   if(live.current)onClose();
  }catch(err){
   if(err?.code==='COVER_CONFLICT')stale.current=true;
   if(live.current)setError(err?.message||'Impossible d’enregistrer la couverture.');
  }finally{lock.current=false;if(live.current)setBusy(false);}
 }
 const action=(label,icon,onPress,disabled=busy,primary=false)=><Pressable accessibilityRole="button"
  accessibilityLabel={label} onPress={onPress} disabled={disabled}
  style={{minHeight:44,backgroundColor:primary?c.accent:c.surface,borderRadius:10,borderWidth:1,borderColor:primary?c.accent:c.border,
   paddingHorizontal:12,paddingVertical:8,flexDirection:'row',alignItems:'center',gap:9,opacity:disabled?0.48:1}}>
  <Ionicons name={icon} size={20} color={primary?c.textOnAccent:c.text} accessible={false}/>
  <Text style={{...strong,color:primary?c.textOnAccent:c.text}}>{label}</Text>
 </Pressable>;
 const cropStep=(icon,label,fn)=><Pressable key={label} accessibilityRole="button" accessibilityLabel={label} onPress={fn} disabled={busy}
  style={{minWidth:44,minHeight:44,justifyContent:'center',alignItems:'center',borderRadius:8,backgroundColor:c.surfacePressed}}>
  <Ionicons name={icon} size={20} color={c.text} accessible={false}/>
 </Pressable>;

 return <Modal visible animationType="slide" presentationStyle="fullScreen" onRequestClose={()=>{if(!lock.current)onClose();}}>
  <SafeAreaView style={{flex:1,backgroundColor:c.background}}>
   <ScrollView keyboardShouldPersistTaps="handled" contentContainerStyle={{padding:18,gap:12}}>
    <View style={{flexDirection:'row',alignItems:'center',gap:10}}>
     <Pressable accessibilityRole="button" accessibilityLabel="Fermer la personnalisation" disabled={busy} onPress={onClose}
      style={{width:44,height:44,justifyContent:'center',alignItems:'center',backgroundColor:c.surfacePressed,borderRadius:10}}>
      <Ionicons name="close" size={23} color={c.text} accessible={false}/>
     </Pressable>
     <Text accessibilityRole="header" style={{...txt,fontFamily:fontFamilies.display,fontSize:30}}>Couverture</Text>
    </View>
    {stream?<CoverLiveCamera stream={stream} onCancel={()=>setStream(null)} colors={c} onCapture={value=>{setStream(null);choosePhoto(value);}}/>:<>
     <View accessibilityLabel="Aperçu de la couverture" onLayout={event=>setLayout(event.nativeEvent.layout.width)}
      style={{width:'100%',aspectRatio:16/9,borderRadius:12,overflow:'hidden',backgroundColor:c.surfacePressed}}>
      {photo&&scale?<Image source={{uri:photo.uri}} contentFit="fill" cachePolicy="none" style={{position:'absolute',
       width:photo.width*scale,height:photo.height*scale,left:-rect.originX*scale,top:-rect.originY*scale}} accessible={false}/>
       :<CoverArtwork entry={showChoice} legacy={legacy} defaultPhoto={defaultPhoto} fallback={fallback}/>}
     </View>
     {photo?<View style={{gap:6}}>
      <Text style={strong}>Recadrage</Text>
      <View style={{flexDirection:'row',flexWrap:'wrap',gap:4}}>
       {cropStep('arrow-back','Déplacer le cadre vers la gauche',()=>adjust('x',-0.18,0,1))}
       {cropStep('arrow-forward','Déplacer le cadre vers la droite',()=>adjust('x',0.18,0,1))}
       {cropStep('arrow-up','Déplacer le cadre vers le haut',()=>adjust('y',-0.18,0,1))}
       {cropStep('arrow-down','Déplacer le cadre vers le bas',()=>adjust('y',0.18,0,1))}
       {cropStep('remove','Réduire le zoom',()=>adjust('zoom',-0.2,1,2.4))}
       {cropStep('add','Agrandir le zoom',()=>adjust('zoom',0.2,1,2.4))}
      </View>
     </View>:null}
     {legacyAvailable&&choice?.type!=='legacy'?action('Importer la couverture de cet appareil','cloud-upload-outline',()=>select({type:'legacy'})):null}
     {action('Choisir une photo','images-outline',()=>pick(false))}
     {action('Prendre une photo','camera-outline',()=>pick(true))}
     {action('Choisir un visuel UGEROD','color-palette-outline',()=>setPresets(value=>!value))}
     {presets?<View style={{flexDirection:'row',flexWrap:'wrap',gap:8}}>
      {PERSONAL_COVER_PRESETS.map(preset=><Pressable key={preset.id} accessibilityRole="button" accessibilityLabel={preset.label}
       onPress={()=>select({type:'preset',id:preset.id})} disabled={busy} style={{width:'47%',minHeight:76,gap:4}}>
       <View style={{height:52,overflow:'hidden',borderRadius:8}}><CoverArtwork entry={{mode:'preset',preset:preset.id}} iconSize={22}/></View>
       <Text style={txt}>{preset.label}</Text>
      </Pressable>)}
     </View>:null}
     {action('Rétablir l’image par défaut','refresh-outline',()=>select({type:'default'}))}
     {kind==='program_draft'&&!opened.current?.entry&&choice?<Text style={txt}>La couverture et le brouillon seront synchronisés sur ton compte.</Text>:null}
     {error?<Text accessibilityRole="alert" style={txt}>{error}</Text>:null}
     {!library.ready?<Text style={txt}>{library.error?'Impossible de vérifier la couverture enregistrée.':'Chargement de la couverture…'}</Text>:null}
     {library.error?action('Réessayer la lecture','refresh-outline',library.refresh):null}
     {busy?<ActivityIndicator accessibilityLabel="Traitement de la couverture" color={c.accent}/>:null}
     {action('Confirmer la couverture','checkmark-outline',confirm,!canSave,true)}
    </>}
   </ScrollView>
  </SafeAreaView>
 </Modal>;
}

export default function CoverChangeButton({library,kind,contentId,draft,legacy,defaultPhoto,fallback,onSaved,disabled,style,label='Changer la photo'}){
 const {colors:c}=useUgerodTheme();
 const [open,setOpen]=useState(false);
 const handle=useRef(null);
 return <>
  <Pressable accessibilityRole="button" accessibilityLabel={label} onPress={()=>{handle.current=false;setOpen(true);}} disabled={disabled}
   style={[{width:44,height:44,alignItems:'center',justifyContent:'center'},style]}>
   <View style={{width:32,height:32,borderRadius:16,alignItems:'center',justifyContent:'center',backgroundColor:c.shadow,opacity:0.84}}>
    <Ionicons name="image-outline" size={18} color={c.textOnAccent} accessible={false}/>
   </View>
  </Pressable>
  {open?<CoverEditor library={{...library,save:async(...args)=>{const entry=await library.save(...args);handle.current=entry;return entry;}}}
   kind={kind} contentId={contentId} draft={draft} legacy={legacy} defaultPhoto={defaultPhoto} fallback={fallback}
   onClose={()=>{setOpen(false);if(handle.current)onSaved?.(handle.current);}}/>:null}
 </>;
}
