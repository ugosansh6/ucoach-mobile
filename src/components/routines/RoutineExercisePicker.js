import {useEffect,useState,useRef} from 'react';
import {ActivityIndicator,Modal,Pressable,ScrollView,StyleSheet,Text,TextInput,View} from 'react-native';
import {SafeAreaView} from 'react-native-safe-area-context';
import {Ionicons} from '@expo/vector-icons';
import {Image as ExpoImage} from 'expo-image';
import {StatusBar} from 'expo-status-bar';
import {fontFamilies} from '../../constants/typography';
import ExerciseArtwork from '../exercises/ExerciseArtwork';
import ExerciseName from '../exercises/ExerciseName';
import ExerciseDetail from '../exercises/ExerciseDetail';
import {exerciseSearchMatches} from '../../utils/exerciseNames';
import {pickerZones,filterPickerRows,pickerEquipmentOptions} from '../../utils/composerPickerPresentation';
import {initialRoutineSelection,toggleRoutineSelection,removeRoutineSelection,routineSelectionCapacity,routineSelectionIssue} from './routinePickerSelection';
import {nextSuggestedTabataBlock} from '../../services/routineSuggestions';
import {personalRoutineExerciseIssue} from '../../services/routineContract';
import {archivePersonalRoutineExercise,listPersonalRoutineExercises} from '../../services/personalRoutineExerciseService';
import PersonalRoutineExerciseScreen from './PersonalRoutineExerciseScreen';
import PersonalRoutineExerciseLibrary from './PersonalRoutineExerciseLibrary';

const ZONE_PHOTOS={'':require('../../../assets/picker-zones/all.webp'),Upper:require('../../../assets/picker-zones/upper.webp'),Lower:require('../../../assets/picker-zones/lower.webp'),Back:require('../../../assets/picker-zones/back.webp'),Core:require('../../../assets/picker-zones/core.webp'),'Full Body':require('../../../assets/picker-zones/full.webp')};
export default function RoutineExercisePicker({colors:c,isDark,categoryLabel,ownerId,rows,draft,referenceEquipment,favoriteIds,onToggleFavorite,routineFilters,loading,error,onRetry,onConfirm,onClose}){
 const [original]=useState(()=>initialRoutineSelection(draft.exercises));
 const [selection,setSelection]=useState(original);
 const [search,setSearch]=useState(''),[zone,setZone]=useState(''),[equipment,setEquipment]=useState(''),[movement,setMovement]=useState('');
 const [favoritesOnly,setFavoritesOnly]=useState(false),[filtersOpen,setFiltersOpen]=useState(false),[limit,setLimit]=useState(40),[detailId,setDetailId]=useState(null);
 const [personalOnly,setPersonalOnly]=useState(false),[personalSearch,setPersonalSearch]=useState('');
 const [personalLibrary,setPersonalLibrary]=useState({rows:[],loading:false,error:false}),[personalRetry,retryPersonal]=useState(0);
 const [editingPersonal,setEditingPersonal]=useState(null);
 const editingLock=useRef(false);
 useEffect(()=>{
  if(!personalOnly)return;
  let active=true;
  setPersonalLibrary(previous=>({...previous,loading:true,error:false}));
  listPersonalRoutineExercises(ownerId).then(rows=>{
   if(active)setPersonalLibrary({rows:rows.map(row=>({...row,personal:true})),loading:false,error:false});
  }).catch(()=>{if(active)setPersonalLibrary({rows:[],loading:false,error:true});});
  return ()=>{active=false;};
 },[ownerId,personalOnly,personalRetry]);
 const [favoriteBusy,setFavoriteBusy]=useState(false),[favoriteError,setFavoriteError]=useState(false);
 const lock=useRef(false),s=styles(c);
 const fav=new Set(favoriteIds??[]),chosen=new Set(selection.map(e=>e.id).filter(Boolean));
 const movementOptions=routineFilters??[],equipmentOptions=pickerEquipmentOptions(referenceEquipment.map(e=>e.id),referenceEquipment);
 const facet=movementOptions.find(e=>e.key===movement);
 const filtered=filterPickerRows(facet?rows.filter(e=>facet.exerciseIds.has(e.id)):rows,{zone,equipment,search,favoritesOnly},favoriteIds,exerciseSearchMatches);
 const detailIndex=filtered.findIndex(e=>e.id===detailId),detail=detailIndex>=0?filtered[detailIndex]:null;
 const activeFilters=Boolean(equipment||movement);
 const capacity=routineSelectionCapacity(draft);
 const selectionIssue=routineSelectionIssue(draft,selection,nextSuggestedTabataBlock);
 const [confirmError,setConfirmError]=useState('');
 function toggleIssue(row,from=selection){
  if(from.some(e=>e.id===row.id))return '';
  const compatibility=row.personal&&personalRoutineExerciseIssue(row,draft.category,draft.mechanic);
  if(compatibility)return compatibility;
  return routineSelectionIssue(draft,toggleRoutineSelection(from,original,row),nextSuggestedTabataBlock);
 }
 function toggle(row){setConfirmError('');setSelection(old=>toggleIssue(row,old)?old:toggleRoutineSelection(old,original,row));}
 function confirm(){setConfirmError('');try{onConfirm(selection);}catch(e){setConfirmError(e?.message||'Impossible de valider la sélection.');}}
 function remove(key){setConfirmError('');setSelection(old=>removeRoutineSelection(old,key));}
 function reset(){setEquipment('');setMovement('');setZone('');setFavoritesOnly(false);setSearch('');setLimit(40);}
 async function toggleFavorite(row,value){if(lock.current)return;lock.current=true;setFavoriteBusy(true);setFavoriteError(false);try{await onToggleFavorite(row,value);}catch{setFavoriteError(true);}finally{lock.current=false;setFavoriteBusy(false);}}
 function close(){
  if(editingPersonal){
   if(editingLock.current)return;
   setEditingPersonal(null);
   retryPersonal(version=>version+1);
  }
  else onClose();
 }
 function updatedPersonal(saved){
  const row={...saved,personal:true};
  setPersonalLibrary(previous=>({...previous,rows:previous.rows.map(entry=>entry.id===row.id?row:entry)}));
  setSelection(previous=>previous.flatMap(entry=>{
   if(entry.id!==row.id||entry.index!=null)return [entry];
   return personalRoutineExerciseIssue(row,draft.category,draft.mechanic)?[]:[{...entry,row,name:row.name}];
  }));
  setEditingPersonal(null);
 }
 async function archivePersonal(row){
  await archivePersonalRoutineExercise(row,ownerId);
  setPersonalLibrary(previous=>({...previous,rows:previous.rows.filter(entry=>entry.id!==row.id)}));
  setSelection(previous=>previous.filter(entry=>entry.id!==row.id||entry.index!=null));
 }
 const chip=(key,label,value,onChange)=><Pressable key={key||'all'} accessibilityRole="radio" accessibilityState={{checked:value===key}} onPress={()=>{onChange(key);setLimit(40);}} style={[s.chip,value===key&&s.active]}><Text style={value===key?s.onAccent:s.label}>{label}</Text></Pressable>;
 return <Modal visible animationType="slide" presentationStyle="fullScreen" onRequestClose={close}>
 {editingPersonal?<PersonalRoutineExerciseScreen key={editingPersonal.id} embedded colors={c} isDark={isDark}
  ownerId={ownerId} initial={editingPersonal} onSaved={updatedPersonal} onClose={close} externalLock={editingLock}/>:
 <SafeAreaView style={s.screen}>
  <StatusBar style={isDark?'light':'dark'}/>
  <View style={s.header}><Pressable accessibilityRole="button" accessibilityLabel="Annuler la sélection" onPress={close} style={s.icon}><Ionicons name="arrow-back" size={23} color={c.text}/></Pressable><View style={{flex:1,minWidth:0}}><Text style={s.kicker}>ROUTINE · {categoryLabel.toUpperCase()}</Text><Text style={s.heading}>BIBLIOTHÈQUE</Text></View>{!personalOnly?<Pressable accessibilityRole="checkbox" accessibilityLabel="Afficher mes favoris" accessibilityState={{checked:favoritesOnly}} onPress={()=>{setFavoritesOnly(v=>!v);setLimit(40);}} style={[s.icon,favoritesOnly&&s.selected]}><Ionicons name={favoritesOnly?'heart':'heart-outline'} color={favoritesOnly?c.secondaryAccent:c.textSecondary} size={24}/></Pressable>:null}</View>
  <ScrollView style={{flex:1}} contentContainerStyle={s.content} keyboardShouldPersistTaps="handled">
   <View style={s.chips}>
    {chip('official','Catalogue',personalOnly?'personal':'official',()=>setPersonalOnly(false))}
    {chip('personal','Mes exercices',personalOnly?'personal':'official',()=>setPersonalOnly(true))}
   </View>
   {personalOnly?<PersonalRoutineExerciseLibrary colors={c} s={s} library={personalLibrary}
    search={personalSearch} onSearch={setPersonalSearch} selected={chosen} toggleIssue={toggleIssue} onToggle={toggle}
    onEdit={setEditingPersonal} onArchive={archivePersonal} onRetry={()=>retryPersonal(version=>version+1)}/>:<>
   <View style={s.horizontal}><View style={[s.search,{flex:1}]}><Ionicons name="search-outline" size={20} color={c.textSecondary}/><TextInput value={search} onChangeText={v=>{setSearch(v);setLimit(40);}} placeholder="Rechercher un exercice" placeholderTextColor={c.textMuted} accessibilityLabel="Rechercher un exercice" autoCorrect={false} style={s.input}/>{search?<Pressable accessibilityLabel="Effacer la recherche" onPress={()=>setSearch('')}><Ionicons name="close-circle" size={20} color={c.textSecondary}/></Pressable>:null}</View><Pressable accessibilityRole="button" accessibilityLabel="Filtres" accessibilityState={{expanded:filtersOpen}} onPress={()=>setFiltersOpen(v=>!v)} style={[s.icon,(filtersOpen||activeFilters)&&s.active]}><Ionicons name="options-outline" color={filtersOpen||activeFilters?c.textOnAccent:c.text} size={23}/></Pressable></View>
   <ScrollView horizontal nestedScrollEnabled showsHorizontalScrollIndicator={false} contentContainerStyle={{gap:8}}>
    {[{key:'',label:'Toutes'},...pickerZones].map(z=><Pressable key={z.key||'all'} accessibilityRole="radio" accessibilityState={{checked:zone===z.key}} onPress={()=>{setZone(z.key);setLimit(40);}} style={{width:96,gap:5}}><View style={{borderRadius:10,overflow:'hidden',borderWidth:2,borderColor:zone===z.key?c.secondaryAccent:c.border}}><ExpoImage source={ZONE_PHOTOS[z.key]} contentFit="cover" style={{width:'100%',height:60}} accessible={false}/></View><Text style={[s.label,{fontSize:12,textAlign:'center',minHeight:32}]}>{z.label}</Text></Pressable>)}
   </ScrollView>
   {filtersOpen?<View style={s.panel}><View style={s.horizontal}><Text style={[s.label,{flex:1}]}>Filtres</Text><Pressable accessibilityRole="button" onPress={reset} style={{minHeight:44,justifyContent:'center'}}><Text style={s.label}>Réinitialiser</Text></Pressable></View><Text style={s.label}>Matériel</Text><View style={s.chips}>{chip('','Tous',equipment,setEquipment)}{equipmentOptions.map(e=>chip(e.key,e.label,equipment,setEquipment))}</View>{movementOptions.length?<><Text style={s.label}>Type de mouvement</Text><View style={s.chips}>{chip('','Tous',movement,setMovement)}{movementOptions.map(e=>chip(e.key,e.label,movement,setMovement))}</View></>:null}<Pressable accessibilityRole="button" onPress={()=>setFiltersOpen(false)} style={s.confirm}><Text style={s.onAccent}>Afficher les {filtered.length} exercices</Text></Pressable></View>:null}
   {!filtersOpen&&activeFilters?<View style={s.chips}>{equipment?<Pressable onPress={()=>setEquipment('')} style={s.chip}><Text style={s.label}>{equipmentOptions.find(e=>e.key===equipment)?.label}</Text><Ionicons name="close" size={16} color={c.text}/></Pressable>:null}{movement?<Pressable onPress={()=>setMovement('')} style={s.chip}><Text style={s.label}>{facet?.label}</Text><Ionicons name="close" size={16} color={c.text}/></Pressable>:null}</View>:null}
   {loading?<ActivityIndicator color={c.accent}/>:error?<Pressable accessibilityRole="button" onPress={onRetry} style={s.panel}><Text style={s.label}>Catalogue indisponible · Réessayer</Text></Pressable>:<Text style={s.muted}>{filtered.length} exercice{filtered.length!==1?'s':''}</Text>}
   {favoritesOnly?<Text style={s.muted}>Les favoris de la bibliothèque générale se modifient dans celle-ci.</Text>:null}
   {favoriteError?<Text accessibilityRole="alert" style={s.muted}>Impossible de modifier le favori. Réessaie.</Text>:null}
   {!loading&&!error&&!filtered.length?<Text style={s.muted}>Aucun exercice trouvé. Modifie tes filtres ou ta recherche.</Text>:null}
   {filtered.slice(0,limit).map(row=>{const selected=chosen.has(row.id),favorite=fav.has(row.id),blocked=Boolean(toggleIssue(row));return <View key={row.id} style={[s.exercise,selected&&s.selected]}><Pressable accessibilityRole="button" accessibilityLabel={'Fiche de '+row.name} onPress={()=>setDetailId(row.id)} style={{...s.horizontal,flex:1,minWidth:0,gap:8}}><ExerciseArtwork colors={c} imagePath={row.imagePath} size={48}/><View style={{flex:1,minWidth:0,gap:2}}><ExerciseName exercise={row} bilingualPrimary="fr" style={{...s.label,fontSize:13}}/><Text style={s.muted}>{(row.equipmentNames??[]).join(' · ')||'Sans matériel'}</Text></View></Pressable>{row.routineOnly?<Pressable accessibilityRole="checkbox" accessibilityLabel={'Favori : '+row.name} accessibilityState={{checked:favorite,disabled:favoriteBusy}} disabled={favoriteBusy} onPress={()=>toggleFavorite(row,!favorite)} style={s.favorite}><Ionicons name={favorite?'heart':'heart-outline'} color={favorite?c.secondaryAccent:c.textSecondary} size={19}/></Pressable>:<View style={s.favorite} accessible={favorite} accessibilityLabel={favorite?'Favori de la bibliothèque générale':undefined}>{favorite?<Ionicons name="heart" color={c.secondaryAccent} size={19}/>:null}</View>}<Pressable accessibilityRole="checkbox" accessibilityLabel={row.name+(selected?' · Retirer de la sélection':' · Sélectionner')} accessibilityState={{checked:selected,disabled:blocked}} disabled={blocked} onPress={()=>toggle(row)} style={[s.selectTouch,blocked&&{opacity:.45}]}><View style={[s.select,selected&&s.active]}><Ionicons name={selected?'checkmark':'add'} size={22} color={selected?c.textOnAccent:c.text}/></View></Pressable></View>;})}
   {filtered.length>limit?<Pressable accessibilityRole="button" onPress={()=>setLimit(v=>v+40)} style={s.panel}><Text style={s.label}>Afficher plus d’exercices</Text></Pressable>:null}
   </>}
  </ScrollView>
  <View style={s.footer}><View style={s.horizontal}><Text style={[s.label,{flex:1}]}>Ma sélection</Text><Text style={s.headingSmall}>{selection.length}{capacity!=null?' / '+capacity:''}</Text></View>
   {selection.length?<ScrollView horizontal nestedScrollEnabled showsHorizontalScrollIndicator={false} contentContainerStyle={{gap:8}}>{selection.map(entry=>{const row=rows.find(e=>e.id===entry.id)??entry.row;return <View key={entry.key} style={s.selectionCard}><View style={{alignItems:'center',justifyContent:'center',height:48}}><ExerciseArtwork colors={c} imagePath={row?.imagePath} size={44}/><Pressable accessibilityRole="button" accessibilityLabel={'Retirer '+entry.name} onPress={()=>remove(entry.key)} style={s.remove}><Ionicons name="close-circle" size={22} color={c.textSecondary}/></Pressable></View><ExerciseName exercise={row??{name:entry.name}} fallback={entry.name||'Exercice personnel'} bilingualPrimary="fr" style={{...s.label,fontSize:11}}/></View>;})}</ScrollView>:<Text style={s.muted}>Aucun exercice sélectionné</Text>}
   {selectionIssue||confirmError?<Text accessibilityRole="alert" style={s.muted}>{selectionIssue||confirmError}</Text>:capacity!=null&&selection.length>=capacity?<Text style={s.muted}>Tous les créneaux Tabata sont occupés. Retire un exercice pour en ajouter un autre.</Text>:null}
   <Pressable accessibilityRole="button" accessibilityState={{disabled:Boolean(selectionIssue)}} disabled={Boolean(selectionIssue)} onPress={confirm} style={[s.confirm,selectionIssue&&{opacity:.45}]}><Text style={s.onAccent}>Valider ma sélection ({selection.length})</Text></Pressable>
  </View>
  {detail?<ExerciseDetail key={detail.id} exercise={detail} colors={c} isDark={isDark} index={detailIndex} count={filtered.length} closeLabel="Retour aux exercices" onClose={()=>setDetailId(null)} onSelect={()=>{toggle(detail);setDetailId(null);}} selectLabel={chosen.has(detail.id)?'Retirer de la sélection':'Ajouter à la routine'} selectDisabled={Boolean(toggleIssue(detail))} selectHint={toggleIssue(detail)||null} favorite={fav.has(detail.id)} onToggleFavorite={detail.routineOnly?value=>onToggleFavorite(detail,value):null} onPrevious={detailIndex>0?()=>setDetailId(filtered[detailIndex-1].id):null} onNext={detailIndex<filtered.length-1?()=>setDetailId(filtered[detailIndex+1].id):null}/>:null}
 </SafeAreaView>}
 </Modal>;
}
function styles(c){const label={fontFamily:fontFamilies.semiBold,fontSize:13,color:c.text};return StyleSheet.create({
 screen:{flex:1,backgroundColor:c.background},header:{width:'100%',maxWidth:820,alignSelf:'center',flexDirection:'row',alignItems:'center',gap:9,paddingHorizontal:14,paddingVertical:9},heading:{fontFamily:fontFamilies.display,fontSize:30,lineHeight:34,color:c.text},headingSmall:{fontFamily:fontFamilies.display,fontSize:23,color:c.text},kicker:{fontFamily:fontFamilies.bold,fontSize:10,letterSpacing:0.6,color:c.textSecondary},
 content:{width:'100%',maxWidth:820,alignSelf:'center',paddingHorizontal:14,paddingBottom:16,gap:9},horizontal:{flexDirection:'row',alignItems:'center',gap:8},label,muted:{fontFamily:fontFamilies.regular,fontSize:12,lineHeight:16,color:c.textSecondary},onAccent:{...label,color:c.textOnAccent},icon:{width:44,height:44,borderWidth:1,borderColor:c.border,borderRadius:10,backgroundColor:c.surface,alignItems:'center',justifyContent:'center'},search:{flexDirection:'row',alignItems:'center',gap:7,minHeight:44,borderWidth:1,borderColor:c.border,borderRadius:10,paddingHorizontal:10,backgroundColor:c.surface},input:{flex:1,minWidth:0,fontFamily:fontFamilies.regular,fontSize:14,color:c.text,padding:0},panel:{gap:10,borderWidth:1,borderColor:c.border,borderRadius:12,padding:10,backgroundColor:c.surface},chips:{flexDirection:'row',flexWrap:'wrap',gap:6},chip:{minHeight:44,flexDirection:'row',alignItems:'center',gap:5,paddingHorizontal:9,borderRadius:8,borderWidth:1,borderColor:c.border,backgroundColor:c.surfacePressed},active:{backgroundColor:c.accent,borderColor:c.accent},exercise:{flexDirection:'row',alignItems:'center',gap:1,padding:6,borderRadius:10,borderWidth:1,borderColor:c.border,backgroundColor:c.background},selected:{backgroundColor:c.accentSoft,borderColor:c.accent},favorite:{width:44,height:44,alignItems:'center',justifyContent:'center'},selectTouch:{width:44,height:44,alignItems:'center',justifyContent:'center'},select:{width:34,height:34,borderWidth:1,borderColor:c.borderStrong,borderRadius:8,backgroundColor:c.background,alignItems:'center',justifyContent:'center'},
 footer:{width:'100%',maxWidth:820,alignSelf:'center',paddingHorizontal:14,paddingVertical:8,gap:7,borderTopWidth:1,borderColor:c.border,backgroundColor:c.background},selectionCard:{width:115,borderWidth:1,borderColor:c.border,borderRadius:10,padding:6,backgroundColor:c.surface,gap:3},remove:{position:'absolute',right:-4,top:-4,width:44,height:44,alignItems:'center',justifyContent:'center'},confirm:{minHeight:46,backgroundColor:c.accent,borderRadius:10,alignItems:'center',justifyContent:'center',paddingHorizontal:8}
 });}
