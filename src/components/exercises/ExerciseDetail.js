import ExerciseName from './ExerciseName';
import { exerciseArtworkFrames } from '../../utils/exerciseArtwork';
import ExerciseDetailText from './ExerciseDetailText';
import { normalizeExerciseDetailText } from '../../utils/exerciseDetailText';
import { useEffect, useState } from 'react';
import { ActivityIndicator, Image, Modal, Pressable, SafeAreaView, ScrollView, StyleSheet, Text, View } from 'react-native';
import { Ionicons } from '@expo/vector-icons';
import { StatusBar } from 'expo-status-bar';
import { fontFamilies } from '../../constants/typography';
import AthleticMuscleMap from '../body/AthleticMuscleMap';
import { getExerciseMuscles } from '../../services/exerciseService';
import { exerciseRegionLabel, exerciseMovementLabel, exerciseImageUri } from '../../utils/exerciseCatalogue';

const MUSCLE_NAMES={M01:'Pectoraux',M02:'Grands dorsaux',M03:'Épaules',M04:'Biceps',M05:'Triceps',M06:'Quadriceps',M07:'Ischio-jambiers',M08:'Fessiers',M09:'Mollets',M10:'Grands droits',M11:'Obliques',M12:'Lombaires',M13:'Trapèzes'};

// The same presentation can be reused in another context by supplying its
// own actions. This component never saves, prescribes or starts a workout.
export default function ExerciseDetail({ visible=true, embedded=false, exercise, dose, doseLabel, index, count, colors, isDark, brandIcon,
  editable=false, onClose, onReplace, onRemove, onPrevious, onNext,
  closeLabel='Retour à la séance', onSelect, selectLabel='Ajouter à la séance', selectDisabled=false, selectHint=null, favorite=false, onToggleFavorite }) {
  const styles=makeStyles(colors);
  const [muscles,setMuscles]=useState([]),[muscleState,setMuscleState]=useState('loading'),[retry,setRetry]=useState(0);
  const [favoriteBusy,setFavoriteBusy]=useState(false),[favoriteError,setFavoriteError]=useState(false);
  const [frameChoice,setFrameChoice]=useState(null);
  const [failedUri,setFailedUri]=useState(null);
  const id=exercise?.id;
  const frames=exerciseArtworkFrames(id,exerciseImageUri(exercise));
  const frameKey=JSON.stringify([id,frames.map(frame=>frame.uri)]);
  const frameIndex=frameChoice?.key===frameKey && frameChoice.index<frames.length ? frameChoice.index : 0;
  const imageUri=frames[frameIndex]?.uri;
  useEffect(()=>{setFrameChoice(null);setFailedUri(null);},[frameKey]);
  useEffect(()=>{
    let active=true;
    setMuscles([]);setMuscleState('loading');
    if(!id||exercise?.routineOnly){setMuscleState('ready');return ()=>{active=false;};}
    getExerciseMuscles(id).then(rows=>{if(active){setMuscles(rows);setMuscleState('ready');}})
      .catch(()=>{if(active)setMuscleState('error');});
    return ()=>{active=false;};
  },[id,retry,exercise?.routineOnly]);
  if(!exercise)return null;
  const known=muscles.filter(m=>MUSCLE_NAMES[m.id]);
  const primary=known.filter(m=>m.priority==='primary');
  const secondary=known.filter(m=>m.priority==='secondary');
  const colorsByMuscle={};
  secondary.forEach(m=>{colorsByMuscle[m.id]='#A7B19F';});
  primary.forEach(m=>{colorsByMuscle[m.id]=colors.accent;});
  const description=normalizeExerciseDetailText(exercise.description);
  const instructions=normalizeExerciseDetailText(exercise.instructions);
  const tips=normalizeExerciseDetailText(exercise.tips);
  const area=exercise.area||exerciseRegionLabel(exercise.bodyRegion);
  const prescription=dose?.prescription_json??dose??{};
  const kg=prescription.load_kg??dose?.load_kg;
  const load=kg!=null?`${kg} kg${prescription.load_scope==='per_implement'?' par élément':''}`:prescription.band_resistance_label?`Élastique ${prescription.band_resistance_label}`:null;
  const meta=[exercise.area??exerciseRegionLabel(exercise.bodyRegion),exerciseMovementLabel(exercise.movementPattern)].filter(Boolean).join(' · ');
  async function toggleFavorite(){
    setFavoriteBusy(true);
    setFavoriteError(false);
    try{await onToggleFavorite(!favorite);}
    catch{setFavoriteError(true);}
    finally{setFavoriteBusy(false);}
  }
  const content = <SafeAreaView style={styles.screen}>
      <StatusBar style={isDark?'light':'dark'}/>
      <View style={styles.header}>
        <Pressable accessibilityRole="button" accessibilityLabel="Retour aux mouvements" onPress={onClose} style={styles.iconButton}><Ionicons name="arrow-back" size={22} color={colors.text}/></Pressable>
        <View style={styles.headerCenter}>{brandIcon?<Image source={brandIcon} style={styles.logo} resizeMode="contain"/>:null}<Text style={styles.headerTitle}>Fiche exercice</Text></View>
        <Pressable accessibilityRole="button" accessibilityLabel="Fermer la fiche" onPress={onClose} style={styles.iconButton}><Ionicons name="close" size={22} color={colors.text}/></Pressable>
      </View>
      <ScrollView showsVerticalScrollIndicator={false} contentContainerStyle={styles.scroll}>
        <View style={{gap:8}}>
          <View style={styles.hero}>
            {imageUri&&failedUri!==imageUri?<Image key={imageUri} source={{uri:imageUri}} resizeMode="contain" style={styles.heroImage} onError={()=>setFailedUri(imageUri)} accessibilityLabel={'Démonstration de '+exercise.name+(frames.length>1?' · '+frames[frameIndex].label:'')}/>:<View style={styles.placeholder}><Ionicons name="image-outline" size={34} color={colors.textMuted}/><Text style={styles.muted}>Visuel non disponible</Text>{imageUri?<Pressable accessibilityRole="button" onPress={()=>setFailedUri(null)}><Text style={styles.link}>Réessayer</Text></Pressable>:null}</View>}
          </View>
          {frames.length>1?<View style={styles.frameTabs}>{frames.map((frame,i)=><Pressable key={frame.key} accessibilityRole="radio" accessibilityState={{checked:i===frameIndex}} accessibilityLabel={'Position : '+frame.label} onPress={()=>{setFrameChoice({key:frameKey,index:i});setFailedUri(null);}} style={[styles.frameTab,i===frameIndex&&{backgroundColor:colors.surfacePressed,borderColor:colors.accent}]}><Text style={[styles.frameLabel,{color:i===frameIndex?colors.text:colors.textSecondary}]}>{frame.label}</Text></Pressable>)}</View>:null}
        </View>
        <View style={{gap:5}}>
          {Number.isInteger(index)&&count>0?<Text style={styles.kicker}>EXERCICE {index+1}/{count}</Text>:null}
          <ExerciseName exercise={exercise} detail accessibilityRole="header" style={styles.title}/>
          {doseLabel?<Text style={styles.dose}>{doseLabel}</Text>:null}
          {meta?<Text style={styles.muted}>{meta}</Text>:null}
          {onToggleFavorite?<Pressable accessibilityRole="checkbox" accessibilityState={{checked:favorite,disabled:favoriteBusy}} disabled={favoriteBusy} onPress={toggleFavorite} style={styles.secondaryClose}>
            <Ionicons name={favorite?'heart':'heart-outline'} size={19} color={colors.accent}/>
            <Text style={styles.link}>{favorite?'Retirer des favoris':'Ajouter aux favoris'}</Text>
          </Pressable>:null}
          {favoriteError?<Text accessibilityRole="alert" style={styles.muted}>Impossible de modifier le favori. Réessaie.</Text>:null}
        </View>
        {exercise.warning?<View style={styles.warning}><Ionicons name="alert-circle-outline" size={18} color={colors.secondaryAccent}/><Text style={[styles.body,{flex:1}]}>{exercise.recommendationReason||'Mouvement similaire déjà sélectionné'}</Text></View>:null}
        <View style={styles.panel}>
          {description?<View style={styles.section}><Text style={styles.sectionTitle}>Objectif du mouvement</Text><ExerciseDetailText value={description} style={styles.body} markerStyle={styles.number}/></View>:null}
          {instructions&&instructions!==description?<View style={styles.section}><Text style={styles.sectionTitle}>Consignes</Text><ExerciseDetailText value={instructions} style={styles.body} markerStyle={styles.number}/></View>:null}
          {tips&&tips!==description&&tips!==instructions?<View style={styles.section}><Text style={styles.sectionTitle}>Point d’attention</Text><ExerciseDetailText value={tips} style={styles.body} markerStyle={styles.number}/></View>:null}
          {!description&&!instructions&&!tips?<View style={styles.section}><Text style={styles.sectionTitle}>Objectif du mouvement</Text><Text style={styles.muted}>Consignes détaillées non renseignées.</Text></View>:null}
          <View style={styles.section}>
            <Text style={styles.sectionTitle}>Zones ciblées</Text>
            {muscleState==='loading'?<ActivityIndicator color={colors.accent}/>:muscleState==='error'?<Pressable onPress={()=>setRetry(v=>v+1)}><Text style={styles.link}>Zones indisponibles · Réessayer</Text></Pressable>:null}
            {muscleState==='ready'&&!primary.length&&!secondary.length?<>{area?<Text style={styles.body}>{area}</Text>:null}<Text style={styles.muted}>Cartographie musculaire non renseignée.</Text></>:null}
            {primary.length||secondary.length?<><View style={styles.maps} pointerEvents="none">
              <View style={styles.mapColumn}><View style={styles.map}><AthleticMuscleMap side="front" colorsByMuscle={colorsByMuscle}/></View><Text style={styles.muted}>Face</Text></View>
              <View style={styles.mapColumn}><View style={styles.map}><AthleticMuscleMap side="back" colorsByMuscle={colorsByMuscle}/></View><Text style={styles.muted}>Dos</Text></View>
            </View>
            {primary.length?<Text style={styles.body}><Text style={styles.strong}>Principaux · </Text>{primary.map(m=>MUSCLE_NAMES[m.id]).join(' · ')}</Text>:null}
            {secondary.length?<Text style={styles.body}><Text style={styles.strong}>Secondaires · </Text>{secondary.map(m=>MUSCLE_NAMES[m.id]).join(' · ')}</Text>:null}</>:null}
          </View>
          <View style={styles.section}><Text style={styles.sectionTitle}>Matériel</Text><Text style={styles.body}>{Array.isArray(exercise.equipmentNames)?exercise.equipmentNames.join(' · ')||'Poids du corps':'Matériel non renseigné'}</Text>
            {load?<Text style={styles.body}><Text style={styles.strong}>Charge conseillée · </Text>{load}</Text>:null}
            {exercise.missingEquipment?.length?<Text style={styles.muted}>Matériel manquant : {exercise.missingEquipment.join(' · ')}</Text>:null}
          </View>
        </View>
        {(onPrevious||onNext)?<View style={styles.navigation}>
          {onPrevious?<Pressable accessibilityRole="button" onPress={onPrevious} style={styles.navButton}><Ionicons name="chevron-back" size={17} color={colors.accent}/><Text style={styles.link}>Précédent</Text></Pressable>:<View/>}
          {onNext?<Pressable accessibilityRole="button" onPress={onNext} style={styles.navButton}><Text style={styles.link}>Suivant</Text><Ionicons name="chevron-forward" size={17} color={colors.accent}/></Pressable>:null}
        </View>:null}
      </ScrollView>
      <View style={styles.footer}>
        {editable?<View style={styles.actions}>
          {onReplace?<Pressable accessibilityRole="button" accessibilityLabel={'Remplacer '+exercise.name} onPress={onReplace} style={styles.secondary}><Ionicons name="swap-horizontal-outline" size={18} color={colors.accent}/><Text style={styles.link}>Remplacer</Text></Pressable>:null}
          {onRemove?<Pressable accessibilityRole="button" accessibilityLabel={'Retirer '+exercise.name} onPress={onRemove} style={styles.secondary}><Ionicons name="trash-outline" size={17} color={colors.textSecondary}/><Text style={styles.muted}>Retirer</Text></Pressable>:null}
        </View>:null}
        {onSelect?<>
          {selectHint?<Text style={styles.muted}>{selectHint}</Text>:null}
          <Pressable accessibilityRole="button" accessibilityState={{disabled:selectDisabled}} disabled={selectDisabled} onPress={onSelect} style={[styles.done,selectDisabled&&{opacity:.45}]}><Text style={styles.doneText}>{selectLabel}</Text></Pressable>
          <Pressable accessibilityRole="button" onPress={onClose} style={styles.secondaryClose}><Text style={styles.link}>{closeLabel}</Text></Pressable>
        </>:<Pressable accessibilityRole="button" onPress={onClose} style={styles.done}><Text style={styles.doneText}>{closeLabel}</Text></Pressable>}
      </View>
    </SafeAreaView>;
  return embedded ? (visible ? content : null) : <Modal visible={visible} animationType="slide" presentationStyle="fullScreen" onRequestClose={onClose}>{content}</Modal>;
}
function makeStyles(c){return StyleSheet.create({
  screen:{flex:1,backgroundColor:c.background},
  header:{width:'100%',maxWidth:820,alignSelf:'center',paddingHorizontal:16,paddingVertical:8,flexDirection:'row',alignItems:'center',justifyContent:'space-between',borderBottomWidth:1,borderBottomColor:c.border},
  iconButton:{width:44,height:44,justifyContent:'center',alignItems:'center'},
  headerCenter:{flexDirection:'row',alignItems:'center',gap:8},logo:{width:26,height:26},
  headerTitle:{fontFamily:fontFamilies.semiBold,fontSize:14,color:c.text},
  scroll:{width:'100%',maxWidth:820,alignSelf:'center',padding:16,gap:16,paddingBottom:24},
  hero:{width:'100%',aspectRatio:16/9,maxHeight:340,borderRadius:12,overflow:'hidden',backgroundColor:c.surfaceElevated??c.surface},
  heroImage:{width:'100%',height:'100%'},placeholder:{flex:1,alignItems:'center',justifyContent:'center',gap:9},
  frameTabs:{flexDirection:'row',gap:6},
  frameTab:{flex:1,minHeight:44,borderWidth:1,borderColor:c.border,borderRadius:9,alignItems:'center',justifyContent:'center',paddingHorizontal:4},
  frameLabel:{fontFamily:fontFamilies.semiBold,fontSize:12,lineHeight:17,textAlign:'center'},
  kicker:{fontFamily:fontFamilies.bold,fontSize:10,letterSpacing:1,color:c.accent},
  title:{fontFamily:fontFamilies.bold,fontSize:24,lineHeight:30,color:c.text},
  dose:{fontFamily:fontFamilies.semiBold,fontSize:14,lineHeight:20,color:c.text},
  muted:{fontFamily:fontFamilies.medium,fontSize:12,lineHeight:17,color:c.textSecondary},
  body:{fontFamily:fontFamilies.regular,fontSize:14,lineHeight:21,color:c.textSecondary},
  strong:{fontFamily:fontFamilies.semiBold,color:c.text},
  panel:{borderRadius:14,borderWidth:1,borderColor:c.border,backgroundColor:c.surface,paddingHorizontal:14},
  section:{paddingVertical:13,gap:7,borderBottomWidth:StyleSheet.hairlineWidth,borderBottomColor:c.border},
  sectionTitle:{fontFamily:fontFamilies.bold,fontSize:15,lineHeight:21,color:c.text},
  step:{flexDirection:'row',alignItems:'flex-start',gap:8},number:{fontFamily:fontFamilies.bold,fontSize:13,lineHeight:21,color:c.accent},
  maps:{flexDirection:'row',justifyContent:'center',gap:18},mapColumn:{alignItems:'center',width:'43%',maxWidth:150,gap:4},map:{width:'100%',aspectRatio:220/432,maxHeight:220},
  warning:{flexDirection:'row',alignItems:'flex-start',gap:8},
  navigation:{flexDirection:'row',justifyContent:'space-between'},navButton:{minHeight:44,flexDirection:'row',alignItems:'center',gap:4},
  link:{fontFamily:fontFamilies.semiBold,fontSize:13,lineHeight:18,color:c.accent},
  footer:{width:'100%',maxWidth:820,alignSelf:'center',paddingHorizontal:16,paddingVertical:10,gap:8,borderTopWidth:1,borderTopColor:c.border,backgroundColor:c.background},
  actions:{flexDirection:'row',gap:8},secondary:{flex:1,minHeight:44,flexDirection:'row',alignItems:'center',justifyContent:'center',gap:7,borderWidth:1,borderColor:c.border,borderRadius:10},
  secondaryClose:{minHeight:44,alignItems:'center',justifyContent:'center'},
  done:{minHeight:44,borderRadius:12,backgroundColor:c.accent,alignItems:'center',justifyContent:'center'},doneText:{fontFamily:fontFamilies.bold,fontSize:14,color:c.textOnAccent},
});}
