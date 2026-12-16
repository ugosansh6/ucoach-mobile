import ExerciseName from './ExerciseName';
import { exerciseDetailPrescription } from '../../utils/exerciseDetailPrescription';
import ExerciseArtworkGallery from './ExerciseArtworkGallery';
import { exerciseArtworkFrames } from '../../utils/exerciseArtwork';
import { exerciseArtworkCharacter } from '../../utils/exerciseArtworkCharacter';
import ExerciseDetailText from './ExerciseDetailText';
import { normalizeExerciseDetailText } from '../../utils/exerciseDetailText';
import { useCallback, useEffect, useState } from 'react';
import { ActivityIndicator, BackHandler, Image, Modal, Pressable, SafeAreaView, ScrollView, StyleSheet, Text, View } from 'react-native';
import { Ionicons } from '@expo/vector-icons';
import { StatusBar } from 'expo-status-bar';
import { fontFamilies } from '../../constants/typography';
import MannequinMuscleMap from '../body/mannequin/MannequinMuscleMap';
import CatalogueMuscleMap from '../body/mannequin/CatalogueMuscleMap';
import { getExerciseMuscles, getExerciseEquipmentDetail } from '../../services/exerciseService';
import { isDedicatedRoutineExerciseId } from '../../services/routineCatalogue';
import { exerciseRegionLabel, exerciseImageUri, describeExerciseEquipment } from '../../utils/exerciseCatalogue';

import { MUSCLE_NAMES, PRIMARY_MUSCLE_COLOR, SECONDARY_MUSCLE_COLOR, exerciseDetailMuscles } from '../../utils/exerciseDetailMuscles';

// The same presentation can be reused in another context by supplying its
// own actions. This component never saves, prescribes or starts a workout.
export default function ExerciseDetail({ visible=true, embedded=false, exercise, doseLabel, index, count, colors, isDark, brandIcon, context='catalogue',
  editable=false, onClose, onReplace, onRemove, onPrevious, onNext,
  closeLabel='Retour à la séance', onSelect, selectLabel='Ajouter à la séance', selectDisabled=false, selectHint=null, favorite=false, onToggleFavorite }) {
  const styles=makeStyles(colors);
  const [muscleResult,setMuscleResult]=useState(null),[retry,setRetry]=useState(0);
  const [equipmentResult,setEquipmentResult]=useState(null),[equipmentRetry,setEquipmentRetry]=useState(0);
  const [favoriteBusy,setFavoriteBusy]=useState(false),[favoriteError,setFavoriteError]=useState(false);
  const [viewer,setViewer]=useState(null);
  const [artwork,setArtwork]=useState(null);
  const id=exercise?.id;
  const routine=Boolean(exercise?.routineOnly);
  const muscleKey=JSON.stringify([id,routine,retry]);
  const hasMuscleQuery=Boolean(id&&(!routine||isDedicatedRoutineExerciseId(id)));
  const currentMuscles=muscleResult?.key===muscleKey?muscleResult:null;
  const muscleState=hasMuscleQuery?(currentMuscles?.state??'loading'):'ready';
  const frames=exerciseArtworkFrames(id,exerciseImageUri(exercise));
  const frameKey=JSON.stringify([id,frames.map(frame=>[frame.uri,frame.character])]);
  const onVisibleFrameChange=useCallback(frame=>setArtwork({key:frameKey,...frame}),[frameKey]);
  const visibleArtwork=artwork?.key===frameKey?artwork:{uri:frames[0]?.uri,availability:'pending'};
  const character=exerciseArtworkCharacter(visibleArtwork);
  const enlarged=visible&&viewer?.key===frameKey&&frames.length>0;
  useEffect(()=>{setViewer(null);},[frameKey,visible]);
  useEffect(()=>{
    if(!enlarged||!embedded)return;
    const listener=BackHandler?.addEventListener?.('hardwareBackPress',()=>{setViewer(null);return true;});
    return ()=>listener?.remove?.();
  },[enlarged,embedded]);
  useEffect(()=>{
    if(!hasMuscleQuery)return;
    let active=true;
    getExerciseMuscles(id,{routine}).then(rows=>{if(active)setMuscleResult({key:muscleKey,state:'ready',rows});})
      .catch(()=>{if(active)setMuscleResult({key:muscleKey,state:'error'});});
    return ()=>{active=false;};
  },[id,routine,hasMuscleQuery,muscleKey]);
  const equipmentKey=JSON.stringify([id,routine,equipmentRetry]);
  const hasEquipmentQuery=Boolean(id&&!routine&&visible);
  useEffect(()=>{
    if(!hasEquipmentQuery)return;
    let active=true;
    getExerciseEquipmentDetail(id).then(data=>{
      if(active)setEquipmentResult({key:equipmentKey,state:'ready',data});
    }).catch(()=>{if(active)setEquipmentResult({key:equipmentKey,state:'error'});});
    return ()=>{active=false;};
  },[id,hasEquipmentQuery,equipmentKey]);
  if(!exercise)return null;
  const {primary,secondary,colorsByMuscle,unmapped}=exerciseDetailMuscles(hasMuscleQuery?currentMuscles?.rows:[]);
  const description=normalizeExerciseDetailText(exercise.description);
  const instructions=normalizeExerciseDetailText(exercise.instructions);
  const tips=normalizeExerciseDetailText(exercise.tips);
  const area=exercise.area||exerciseRegionLabel(exercise.bodyRegion);
  const prescription=exerciseDetailPrescription(doseLabel,context);
  const equipment=Array.isArray(exercise.equipmentNames)?exercise.equipmentNames.filter(Boolean):null;
  const equipmentRows=equipment===null?[]:equipment.length?equipment:['Poids du corps'];
  const currentEquipment=equipmentResult?.key===equipmentKey?equipmentResult:null;
  const equipmentData=currentEquipment?.data;
  const equipmentContract=equipmentData?describeExerciseEquipment(equipmentData.requirements,equipmentData.equipment,equipmentData.loadSemantics):null;
  const renderEquipmentItem=(item,key)=><View key={key} style={styles.equipmentRow}>
    <View style={styles.equipmentIcon}><Ionicons name="barbell-outline" size={23} color={colors.text}/></View>
    <View style={{flex:1,gap:3}}><Text style={styles.strong}>{item.quantity>1?item.quantity+' × ':''}{item.name}</Text>
      {item.optional?<Text style={styles.muted}>Facultatif</Text>:null}
      {item.symmetric?<Text style={styles.muted}>Charges identiques</Text>:null}
    </View>
  </View>;
  const flatMap=<View style={styles.maps} pointerEvents="none">
    <View style={styles.mapColumn}><View style={styles.map}><MannequinMuscleMap character={character} side="front" colorsByMuscle={colorsByMuscle} isDark={isDark}/></View><Text style={styles.muted}>Face</Text></View>
    <View style={styles.mapColumn}><View style={styles.map}><MannequinMuscleMap character={character} side="back" colorsByMuscle={colorsByMuscle} isDark={isDark}/></View><Text style={styles.muted}>Dos</Text></View>
  </View>;
  async function toggleFavorite(){
    setFavoriteBusy(true);
    setFavoriteError(false);
    try{await onToggleFavorite(!favorite);}
    catch{setFavoriteError(true);}
    finally{setFavoriteBusy(false);}
  }
  const content = <View style={styles.screen}>
    <SafeAreaView style={styles.screen} accessibilityElementsHidden={enlarged} importantForAccessibility={enlarged?'no-hide-descendants':'auto'} pointerEvents={enlarged?'none':'auto'}>
      <StatusBar style={isDark?'light':'dark'}/>
      <View style={styles.header}>
        <Pressable accessibilityRole="button" accessibilityLabel="Retour aux mouvements" onPress={onClose} style={styles.iconButton}><Ionicons name="arrow-back" size={22} color={colors.text}/></Pressable>
        <View style={styles.headerCenter}>{brandIcon?<Image source={brandIcon} style={styles.logo} resizeMode="contain"/>:null}<Text style={styles.headerTitle}>Fiche exercice</Text></View>
        <Pressable accessibilityRole="button" accessibilityLabel="Fermer la fiche" onPress={onClose} style={styles.iconButton}><Ionicons name="close" size={22} color={colors.text}/></Pressable>
      </View>
      <ScrollView showsVerticalScrollIndicator={false} contentContainerStyle={styles.scroll}>
        <ExerciseArtworkGallery key={frameKey} frames={frames} name={exercise.name} colors={colors} onVisibleFrameChange={onVisibleFrameChange} paused={enlarged} onOpen={i=>setViewer({key:frameKey,index:i})}/>
        <View style={{gap:5}}>
          {Number.isInteger(index)&&count>0?<Text style={styles.kicker}>EXERCICE {index+1}/{count}</Text>:null}
          <ExerciseName exercise={exercise} detail accessibilityRole="header" style={styles.title}/>
          {prescription.metrics.length||prescription.notes.length?<View style={styles.prescription}>
            {Array.from({length:Math.ceil(prescription.metrics.length/3)},(_,row)=><View key={row} style={styles.metrics}>{prescription.metrics.slice(row*3,row*3+3).map((metric,i)=><View key={i} style={styles.metric}><Text style={styles.metricValue}>{metric.value}</Text><Text style={styles.metricLabel}>{metric.caption}</Text></View>)}</View>)}
            {prescription.notes.map((note,i)=><Text key={i} style={styles.body}>{note}</Text>)}
          </View>:null}
          {description&&instructions&&description!==instructions?<ExerciseDetailText value={description} style={styles.body}/>:null}
          {onToggleFavorite?<Pressable accessibilityRole="checkbox" accessibilityState={{checked:favorite,disabled:favoriteBusy}} disabled={favoriteBusy} onPress={toggleFavorite} style={styles.secondaryClose}>
            <Ionicons name={favorite?'heart':'heart-outline'} size={19} color={colors.accent}/>
            <Text style={styles.link}>{favorite?'Retirer des favoris':'Ajouter aux favoris'}</Text>
          </Pressable>:null}
          {favoriteError?<Text accessibilityRole="alert" style={styles.muted}>Impossible de modifier le favori. Réessaie.</Text>:null}
        </View>
        {exercise.warning?<View style={styles.warning}><Ionicons name="alert-circle-outline" size={18} color={colors.secondaryAccent}/><Text style={[styles.body,{flex:1}]}>{exercise.recommendationReason||'Mouvement similaire déjà sélectionné'}</Text></View>:null}
        <View style={styles.section}>
          <Text style={styles.sectionTitle}>Consignes</Text>
          {instructions?<ExerciseDetailText value={instructions} style={styles.body} markerStyle={styles.number} premiumSteps/>:
            !description&&!tips?<Text style={styles.muted}>Consignes détaillées non renseignées.</Text>:
            description?<ExerciseDetailText value={description} style={styles.body} markerStyle={styles.number} premiumSteps/>:<Text style={styles.muted}>Consignes détaillées non renseignées.</Text>}
          {tips&&tips!==description&&tips!==instructions?<View style={styles.attention}>
            <Ionicons name="alert-circle-outline" size={22} color={colors.secondaryAccent}/>
            <View style={{flex:1,minWidth:0,gap:5}}><Text style={styles.attentionTitle}>Point d’attention</Text><ExerciseDetailText value={tips} style={styles.body}/></View>
          </View>:null}
        </View>
        <View style={styles.dividedSection}>
          <Text style={styles.sectionTitle}>Muscles sollicités</Text>
          {muscleState==='loading'?<ActivityIndicator color={colors.accent}/>:muscleState==='error'?<Pressable onPress={()=>setRetry(v=>v+1)}><Text style={styles.link}>Zones indisponibles · Réessayer</Text></Pressable>:null}
          {character && (!enlarged?<CatalogueMuscleMap character={character} primary={primary} secondary={secondary} hasSurfaceMuscles={Object.keys(colorsByMuscle).length>0} fallback={flatMap} colors={colors} isDark={isDark}/>:flatMap)}
          {primary.length?<View style={styles.legend}><View style={[styles.swatch,{backgroundColor:PRIMARY_MUSCLE_COLOR}]}/><View style={{flex:1,gap:3}}><Text style={styles.muted}>Muscles principaux</Text><Text style={styles.strong}>{primary.map(m=>MUSCLE_NAMES[m.id]).join(' · ')}</Text></View></View>:null}
          {secondary.length?<View style={styles.legend}><View style={[styles.swatch,{backgroundColor:SECONDARY_MUSCLE_COLOR}]}/><View style={{flex:1,gap:3}}><Text style={styles.muted}>Muscles secondaires</Text><Text style={styles.strong}>{secondary.map(m=>MUSCLE_NAMES[m.id]).join(' · ')}</Text></View></View>:null}
          {unmapped.length?<Text style={styles.muted}>Non représenté sur les silhouettes : {unmapped.join(' · ')}.</Text>:null}
          {muscleState==='ready'&&!primary.length&&!secondary.length?<>{area?<Text style={styles.body}>{area}</Text>:null}<Text style={styles.muted}>Cartographie musculaire non renseignée.</Text></>:null}
        </View>
        <View style={styles.dividedSection}>
          <Text style={styles.sectionTitle}>Matériel</Text>
          {hasEquipmentQuery&&!currentEquipment?<ActivityIndicator accessibilityLabel="Chargement du détail matériel" color={colors.accent}/>:null}
          {currentEquipment?.state==='error'?<Pressable onPress={()=>setEquipmentRetry(v=>v+1)}><Text style={styles.link}>Détail matériel indisponible · Réessayer</Text></Pressable>:null}
          {!equipmentContract&&hasEquipmentQuery&&equipmentRows.length>0&&(!currentEquipment||currentEquipment.state==='error')?<Text style={styles.muted}>Matériel associé · détail des quantités et alternatives {currentEquipment?.state==='error'?'indisponible':'en cours de chargement'}</Text>:null}
          {equipmentContract?<>
            {equipmentContract.required.length>1?<Text style={styles.muted}>Choisis une combinaison complète parmi les alternatives.</Text>:null}
            {!equipmentContract.required.length?<Text style={styles.muted}>Aucun équipement obligatoire</Text>:null}
            {equipmentContract.required.map((group,i)=><View key={group.key} style={{gap:8}}>
              {equipmentContract.required.length>1?<Text style={styles.strong}>{i===0?'Option 1':'OU · Option '+(i+1)}</Text>:null}
              {group.items.map(item=>renderEquipmentItem(item,item.id))}
            </View>)}
            {equipmentContract.optional.length?<View style={{gap:8}}>
              <Text style={styles.muted}>Matériel facultatif</Text>
              {equipmentContract.optional.map((item,i)=>renderEquipmentItem(item,item.id+'-'+i))}
            </View>:null}
          </>:<>
            {equipmentRows.map((item,i)=><View key={i} style={styles.equipmentRow}>
              <View style={styles.equipmentIcon}><Ionicons name={item==='Poids du corps'?'body-outline':'barbell-outline'} size={23} color={colors.text}/></View>
              <View style={{flex:1,gap:3}}><Text style={styles.strong}>{item}</Text>{item==='Poids du corps'?<Text style={styles.muted}>Aucun équipement nécessaire</Text>:exercise.equipmentOptional===true?<Text style={styles.muted}>Facultatif</Text>:null}</View>
            </View>)}
            {equipment===null?<Text style={styles.muted}>Matériel non renseigné</Text>:null}
            {currentEquipment?.state==='ready'&&equipmentData&&!equipmentContract?<Text style={styles.muted}>Quantités et alternatives non renseignées.</Text>:null}
          </>}
          {exercise.missingEquipment?.length?<Text style={styles.muted}>Matériel manquant : {exercise.missingEquipment.join(' · ')}</Text>:null}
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
    </SafeAreaView>
    {enlarged?<SafeAreaView style={styles.viewer} accessibilityViewIsModal>
      <StatusBar style="light"/>
      <View style={styles.viewerHeader}>
        <Text numberOfLines={1} style={styles.viewerTitle}>{exercise.name}</Text>
        <Pressable accessibilityRole="button" accessibilityLabel="Fermer le visuel agrandi" onPress={()=>setViewer(null)} style={styles.viewerClose}><Ionicons name="close" size={26} color="#fff"/></Pressable>
      </View>
      <ExerciseArtworkGallery key={'expanded:'+frameKey} frames={frames} name={exercise.name} colors={colors} expanded initialIndex={viewer.index}/>
    </SafeAreaView>:null}
    </View>;
  return embedded ? (visible ? content : null) : <Modal visible={visible} animationType="slide" presentationStyle="fullScreen" onRequestClose={enlarged?()=>setViewer(null):onClose}>{content}</Modal>;
}
function makeStyles(c){return StyleSheet.create({
  screen:{flex:1,backgroundColor:c.background},
  header:{width:'100%',maxWidth:820,alignSelf:'center',paddingHorizontal:16,paddingVertical:8,flexDirection:'row',alignItems:'center',justifyContent:'space-between',borderBottomWidth:1,borderBottomColor:c.border},
  iconButton:{width:44,height:44,justifyContent:'center',alignItems:'center'},
  headerCenter:{flexDirection:'row',alignItems:'center',gap:8},logo:{width:26,height:26},
  headerTitle:{fontFamily:fontFamilies.semiBold,fontSize:14,color:c.text},
  scroll:{width:'100%',maxWidth:820,alignSelf:'center',padding:16,gap:16,paddingBottom:24},
  viewer:{...StyleSheet.absoluteFillObject,backgroundColor:'#101114',zIndex:100,elevation:20},
  viewerHeader:{flexDirection:'row',alignItems:'center',justifyContent:'space-between',paddingHorizontal:16,paddingVertical:8,gap:12},
  viewerTitle:{flex:1,color:'#fff',fontFamily:fontFamilies.semiBold,fontSize:16},
  viewerClose:{width:44,height:44,alignItems:'center',justifyContent:'center'},
  kicker:{fontFamily:fontFamilies.bold,fontSize:10,letterSpacing:1,color:c.accent},
  title:{fontFamily:fontFamilies.bold,fontSize:29,lineHeight:36,color:c.text},
  prescription:{backgroundColor:c.surface,borderRadius:14,padding:12,gap:8,marginTop:8},metrics:{flexDirection:'row',gap:6},metric:{flex:1,minWidth:0,alignItems:'center',paddingVertical:4,gap:3},metricValue:{fontFamily:fontFamilies.bold,fontSize:24,lineHeight:30,color:c.text,textAlign:'center'},metricLabel:{fontFamily:fontFamilies.medium,fontSize:12,color:c.textSecondary,textAlign:'center'},
  muted:{fontFamily:fontFamilies.medium,fontSize:12,lineHeight:17,color:c.textSecondary},
  body:{fontFamily:fontFamilies.regular,fontSize:14,lineHeight:21,color:c.textSecondary},
  strong:{fontFamily:fontFamilies.semiBold,fontSize:14,lineHeight:21,color:c.text},
  section:{gap:10},
  dividedSection:{gap:11,borderTopWidth:StyleSheet.hairlineWidth,borderTopColor:c.border,paddingTop:16},
  sectionTitle:{fontFamily:fontFamilies.bold,fontSize:18,lineHeight:24,color:c.text},
  number:{fontFamily:fontFamilies.bold,fontSize:25,lineHeight:30,color:c.background==='#07090C'?'#A7B19F':c.accent,minWidth:33},
  attention:{flexDirection:'row',alignItems:'flex-start',gap:10,padding:13,borderRadius:12,backgroundColor:c.surface},
  attentionTitle:{fontFamily:fontFamilies.semiBold,fontSize:14,color:c.text},
  maps:{flexDirection:'row',justifyContent:'center',gap:18},mapColumn:{alignItems:'center',flex:1,maxWidth:160,gap:5},map:{width:'100%',aspectRatio:220/432,maxHeight:220},
  legend:{flexDirection:'row',alignItems:'flex-start',gap:10},swatch:{width:10,height:10,borderRadius:5,marginTop:5},
  equipmentRow:{flexDirection:'row',alignItems:'center',gap:12},equipmentIcon:{width:46,height:46,borderRadius:12,backgroundColor:c.surface,alignItems:'center',justifyContent:'center'},
  warning:{flexDirection:'row',alignItems:'flex-start',gap:8},
  navigation:{flexDirection:'row',justifyContent:'space-between'},navButton:{minHeight:44,flexDirection:'row',alignItems:'center',gap:4},
  link:{fontFamily:fontFamilies.semiBold,fontSize:13,lineHeight:18,color:c.accent},
  footer:{width:'100%',maxWidth:820,alignSelf:'center',paddingHorizontal:16,paddingVertical:10,gap:8,borderTopWidth:1,borderTopColor:c.border,backgroundColor:c.background},
  actions:{flexDirection:'row',gap:8},secondary:{flex:1,minHeight:44,flexDirection:'row',alignItems:'center',justifyContent:'center',gap:7,borderWidth:1,borderColor:c.border,borderRadius:10},
  secondaryClose:{minHeight:44,alignItems:'center',justifyContent:'center'},
  done:{minHeight:44,borderRadius:12,backgroundColor:c.accent,alignItems:'center',justifyContent:'center'},doneText:{fontFamily:fontFamilies.bold,fontSize:14,color:c.textOnAccent},
});}
