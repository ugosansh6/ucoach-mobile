import {Ionicons} from '@expo/vector-icons';
import {router,useFocusEffect,useLocalSearchParams} from 'expo-router';
import {useCallback,useEffect,useMemo,useRef,useState} from 'react';
import {AppState,Image,Pressable,ScrollView,Text,View} from 'react-native';
import {SafeAreaView} from 'react-native-safe-area-context';
import {useUgerodTheme} from '../src/contexts/UgerodThemeContext';
import {fontFamilies} from '../src/constants/typography';
import {useTrainingSubflow} from '../src/components/navigation/TrainingNavigation';
import {setRoutineGoal} from '../src/services/routineGoals';
import {routinePracticeWeek} from '../src/services/routineRegularity';
import {RoutineList,RoutineDetail,RoutineEditor,RoutinePlayer,RoutineRegularity} from '../src/components/routines/RoutinePresentation';
import RoutineWeekPreview from '../src/components/routines/RoutineWeekPreview';
import usePersonalCovers from '../src/components/covers/usePersonalCovers';
import {copyPersonalCoverPreset} from '../src/services/personalCoverService';
import RoutineExercisePicker from '../src/components/routines/RoutineExercisePicker';
import PersonalRoutineExerciseScreen from '../src/components/routines/PersonalRoutineExerciseScreen';
import {applyRoutineSelection,initialRoutineSelection,routineSelectionIssue} from '../src/components/routines/routinePickerSelection';
import {routineSuggestionBudget,nextSuggestedTabataBlock} from '../src/services/routineSuggestions';
import {isDedicatedRoutineExerciseId,selectRoutineCatalogue,routineCatalogueDoseMode,routineCatalogueFilters,routinePrescriptionFor,routineIntervalCompatible,adaptRoutineExerciseFormat} from '../src/services/routineCatalogue';
import {getDedicatedRoutineCatalogue,getRoutineCatalogue,getRoutineExerciseFavorites,setRoutineExerciseFavorite} from '../src/services/routineCatalogueService';
import {ROUTINE_CATEGORIES,isIntervalRoutine,initialRoutineStep,advanceRoutinePhase,consumeRoutineSeconds,localRoutineDate,normalizeRoutineDraft,routineSetRecoverySeconds,routineSideChoice,routineCountUnits,inheritCircuitDose,editCircuitDose,updateCircuitDefaults,inheritSetDefaults,editSetDefaults,updateSetDefaults,personalRoutineExerciseIssue,personalRoutineOccurrence} from '../src/services/routineContract';
import {archiveRoutine,canStartRoutine,completeRoutine,loadRoutineScreen,saveRoutine,writeRoutineCheckpoint,clearRoutineCheckpoint} from '../src/services/routineService';

const darkBrandIcon=require('../assets/branding/ugerod-icon.png');
const lightBrandIcon=require('../assets/branding/LOGO VERSION NOIR.png');
const blank=()=>({name:'',category:'',mechanic:'',parameters:{blocks:'',rounds:'',rest_seconds:'',work_seconds:''},planned_minutes:'',recurrence_days:[],exercises:[]});
const personal=()=>({name:'',exercise_id:null,sets:'',reps:'',duration_seconds:'',distance_meters:'',execution_target_count:'',count_unit:'',doseMode:'REPS'});
function fieldDraft(row){
 const interval=isIntervalRoutine(row.mechanic);
 return {
   ...row,
   parameters:{rounds:'',work_seconds:'',rest_seconds:'',...Object.fromEntries(Object.entries(row.parameters??{}).map(([k,v])=>[k,String(v)]))},
   planned_minutes:String(row.planned_minutes),
   original_mechanic:row.mechanic,
   exercises:row.exercises.map((e,index)=>{const entry={
     ...personal(),...e,
     set_recovery_seconds:String(routineSetRecoverySeconds(row,index)),
     requires_side:e.personal_exercise?.movement_side==='unilateral'||routinePrescriptionFor(e.exercise_id)?.side==='one',
     interval_allowed:e.personal_exercise?e.personal_exercise.tracking_mode!=='distance':e.exercise_id?routineIntervalCompatible(e.exercise_id,row.mechanic,row.category):undefined,
     sets:String(e.sets??''),reps:String(e.reps??''),duration_seconds:String(e.duration_seconds??''),
     distance_meters:String(e.distance_meters??''),execution_target_count:String(e.execution_target_count??''),
     doseMode:interval?'TIME':e.execution_target_count!=null?'COUNT':e.distance_meters!=null?'DISTANCE':e.duration_seconds!=null?'TIME':'REPS',
   };return row.mechanic==='SETS_REPS'?inheritSetDefaults(entry,row.parameters):entry;}),
 };
}

export default function RoutinesScreen({trainingHeader=null}={}){
 const {colors,isDark}=useUgerodTheme();
 const params=useLocalSearchParams();const target=Array.isArray(params.routineId)?params.routineId[0]:params.routineId;
 const [rows,setRows]=useState([]),[loading,setLoading]=useState(true),[error,setError]=useState(''),[busy,setBusy]=useState(false);
 const [draft,setDraft]=useState(null),[editId,setEditId]=useState(null),[editingExisting,setEditingExisting]=useState(false),[catalogue,setCatalogue]=useState(null),[catalogueLoading,setCatalogueLoading]=useState(false),[catalogueError,setCatalogueError]=useState(false),[favoriteIds,setFavoriteIds]=useState([]),[showCatalogue,setShowCatalogue]=useState(false);
 const [personalForm,setPersonalForm]=useState(false),[personalNotice,setPersonalNotice]=useState('');
 const [playing,setPlaying]=useState(null),[step,setStep]=useState(null),[selected,setSelected]=useState(null);
 const [regularityOwner,setRegularityOwner]=useState(null);
 useTrainingSubflow(Boolean(trainingHeader&&(playing||draft||selected||regularityOwner)));
 const [detailMenu,setDetailMenu]=useState(false);
 useEffect(()=>{setDetailMenu(false);},[selected?.id]);
 const [dedicatedCatalogue,setDedicatedCatalogue]=useState(null);
 const [ownerId,setOwnerId]=useState(null),[checkpoint,setCheckpoint]=useState(null),[running,setRunning]=useState(false),[confirmAction,setConfirmAction]=useState(null);
 const coverLibrary=usePersonalCovers(ownerId,'routine');
 const copiedCover=useRef(null);
 const checkpointRef=useRef(null),writeQueue=useRef(Promise.resolve()),lastTick=useRef(0),runningRef=useRef(false),ownerRef=useRef(null);
 const changeRunning=useCallback(value=>{runningRef.current=value;setRunning(value);},[]);
 const favoriteWrite=useRef(false),favoriteRequest=useRef(0),catalogueRead=useRef(false);
 const lock=useRef(false),targetHandled=useRef(null),scrollRef=useRef(null),editorTop=useRef(0),editorBackRef=useRef(null);
 const routineScrollMetrics=useRef({offset:0,height:0,contentHeight:0});
 const [tabataDragging,setTabataDragging]=useState(false);
 const revealEditorSection=useCallback(y=>{scrollRef.current?.scrollTo({y:Math.max(0,editorTop.current+y-12),animated:true});},[]);
 const text={fontFamily:fontFamilies.regular,fontSize:14,color:colors.text};
 const label={...text,fontFamily:fontFamilies.semiBold};
 const muted={...text,fontSize:12,color:colors.textSecondary};
 const card={backgroundColor:colors.surface,borderRadius:12,borderWidth:1,borderColor:colors.border,padding:14,gap:10};
 const btn=(title,fn,{primary=false,disabled=false,icon=null,outline=false}={})=>{
   const fill=outline?colors.background:primary?colors.accent:colors.surface;
   const foreground=primary?colors.textOnAccent:colors.text;
   return <Pressable accessibilityRole="button" disabled={disabled||busy} onPress={fn} style={{minHeight:44,paddingHorizontal:13,paddingVertical:10,alignItems:'center',justifyContent:'center',flexDirection:'row',gap:7,borderRadius:9,borderWidth:1,borderColor:outline?colors.accent:primary?fill:colors.border,backgroundColor:fill,opacity:(disabled||busy)?0.5:1}}>{icon?<Ionicons name={icon} size={19} color={outline?colors.secondaryAccent:foreground}/>:null}<Text style={{...label,color:foreground}}>{title}</Text></Pressable>;
 };
 useFocusEffect(useCallback(()=>{let live=true;setLoading(true);setError('');writeQueue.current.catch(()=>{}).then(()=>loadRoutineScreen()).then(data=>{if(!live)return;if(ownerRef.current!==data.ownerId){setPlaying(null);setStep(null);setDraft(null);setSelected(null);setFavoriteIds([]);setShowCatalogue(false);setPersonalForm(false);setPersonalNotice('');targetHandled.current=null;}ownerRef.current=data.ownerId;setRows(data.rows);setOwnerId(data.ownerId);setCheckpoint(data.checkpoint);checkpointRef.current=data.checkpoint;if(target&&targetHandled.current!==target){targetHandled.current=target;setSelected(data.rows.find(r=>r.id===target)??null);}}).catch(()=>{if(live)setError('Impossible de charger tes routines.');}).finally(()=>{if(live)setLoading(false);});return()=>{live=false;changeRunning(false);};},[target,changeRunning]));
 useEffect(()=>{const sub=AppState.addEventListener('change',state=>{if(state!=='active')changeRunning(false);});return()=>sub.remove();},[changeRunning]);
 function persist(next){checkpointRef.current=next;setCheckpoint(next);setStep(next.step);const task=writeQueue.current.catch(()=>{}).then(()=>writeRoutineCheckpoint(ownerId,next));writeQueue.current=task;task.catch(()=>{changeRunning(false);setError('La reprise n’a pas pu être sauvegardée. Réessaie.');});return task;}
 useEffect(()=>{if(!running||!playing)return;lastTick.current=Date.now();const timer=setInterval(()=>{if(!runningRef.current)return;if(AppState.currentState!=='active'&&AppState.currentState!=null){changeRunning(false);return;}const elapsed=Math.floor((Date.now()-lastTick.current)/1000);if(elapsed<1)return;lastTick.current+=elapsed*1000;const cp=checkpointRef.current;if(!cp||cp.step.remaining==null||cp.step.phase==='done'){changeRunning(false);return;}const next=consumeRoutineSeconds(playing,cp.step,elapsed);void persist({...cp,step:next}).catch(()=>{});if(next.remaining==null||next.phase==='done'||(!isIntervalRoutine(playing.mechanic)&&next.phase==='work'&&(next.index!==cp.step.index||next.setNumber!==cp.step.setNumber||next.round!==cp.step.round||next.side!==cp.step.side||cp.step.phase==='rest')))changeRunning(false);},200);return()=>clearInterval(timer);},[running,playing,ownerId]);
 const displaysDedicated=(draft??selected??playing)?.exercises.some(e=>isDedicatedRoutineExerciseId(e.exercise_id));
 useEffect(()=>{
   if(!displaysDedicated||catalogue||dedicatedCatalogue)return;
   let active=true;
   getDedicatedRoutineCatalogue().then(entries=>{if(active)setDedicatedCatalogue(entries);}).catch(()=>{});
   return ()=>{active=false;};
 },[displaysDedicated,catalogue,dedicatedCatalogue]);
 const presentationCatalogue=catalogue??dedicatedCatalogue;
 const pickerRows=useMemo(()=>selectRoutineCatalogue(catalogue,draft?.category,draft?.mechanic),[catalogue,draft?.category,draft?.mechanic]);
 const movementFilters=useMemo(()=>routineCatalogueFilters(draft?.category,pickerRows),[draft?.category,pickerRows]);
 const pickerEquipment=useMemo(()=>{const names=new Map();for(const row of pickerRows){for(const item of row.equipmentOptions??[]){if(item.id!=='E00'&&!names.has(item.id))names.set(item.id,item.name);}}return [...names].map(([id,name])=>({id,name}));},[pickerRows]);
 function edit(row=null,copy=false){setPersonalNotice('');if(row&&!copy&&checkpointRef.current?.routine.id===row.id){setError('Termine ou abandonne la routine avant de la modifier.');return;}copiedCover.current=copy?coverLibrary.get('routine',row.id):null;setError('');setSelected(null);setDraft(row?{...fieldDraft(row),name:copy?row.name+' (copie)':row.name}:blank());setEditId(row&&!copy?row.id:null);setEditingExisting(Boolean(row));setShowCatalogue(false);}
 function patch(p){setDraft(d=>{const next={...d,...p};if(next.mechanic!==d.mechanic)next.exercises=next.exercises.map(e=>{const adapted=adaptRoutineExerciseFormat(e,d.mechanic,next.mechanic);if(next.mechanic==='SETS_REPS')delete adapted.dose_inherited;if(next.mechanic!=='SETS_REPS')delete adapted.set_inherited;return adapted.doseMode==='COUNT'&&!adapted.count_unit?{...adapted,count_unit:routineCountUnits(e.exercise_id)[0]}:adapted;});return updateSetDefaults(updateCircuitDefaults(next,d),d);});}
 function changeExercise(i,p){setDraft(d=>({...d,exercises:d.exercises.map((e,j)=>i===j?(d.mechanic==='CIRCUIT'?editCircuitDose(e,p,d.parameters):d.mechanic==='SETS_REPS'?editSetDefaults(e,p,d.parameters):{...e,...p}):e)}));}
 function move(i,delta){setDraft(d=>{const a=[...d.exercises];const j=i+delta;if(j<0||j>=a.length)return d;[a[i],a[j]]=[a[j],a[i]];return {...d,exercises:a};});}
 function catalogueExercise(e,current){
   const profile=routinePrescriptionFor(e.id);
   const doseMode=routineCatalogueDoseMode(e,current.mechanic);
   const exercise={...personal(),name:e.name,exercise_id:e.id,doseMode,count_unit:doseMode==='COUNT'?routineCountUnits(e.id)[0]:'',
     requires_side:profile?.side==='one',interval_allowed:routineIntervalCompatible(e.id,current.mechanic,current.category),new_catalogue_pick:true};
   const authored=profile?.side==='alternate'&&(doseMode==='REPS'||isIntervalRoutine(current.mechanic))
     ?{...exercise,...routineSideChoice(exercise,'alternating')}:exercise;
   return current.mechanic==='CIRCUIT'?inheritCircuitDose(authored,current.parameters,true):current.mechanic==='SETS_REPS'?inheritSetDefaults(authored,current.parameters,true):authored;
 }
 function buildPickedOccurrence(row,current){return row.personal?personalRoutineOccurrence(row,current):catalogueExercise(row,current);}
 function confirmCatalogueSelection(selection){if(!draft)throw new Error('Routine indisponible.');const exercises=applyRoutineSelection(draft,selection,buildPickedOccurrence,nextSuggestedTabataBlock);setDraft(d=>d?{...d,exercises}:d);setShowCatalogue(false);}
 function openPersonalExercise(){setPersonalNotice('');setPersonalForm(true);}
 function addSavedPersonalExercise(row){
   if(ownerRef.current!==ownerId||!draft)return;
   setPersonalForm(false);
   const issue=personalRoutineExerciseIssue(row,draft.category,draft.mechanic);
   if(issue){setPersonalNotice('Exercice enregistré dans Mes exercices. '+issue);return;}
   try{
     const selection=[...initialRoutineSelection(draft.exercises),{row}];
     const exercises=applyRoutineSelection(draft,selection,personalRoutineOccurrence,nextSuggestedTabataBlock);
     setDraft(current=>current?{...current,exercises}:current);
   }catch(problem){setPersonalNotice('Exercice enregistré dans Mes exercices. '+problem.message);}
 }
 const personalCapacityIssue=draft?routineSelectionIssue(draft,[...initialRoutineSelection(draft.exercises),{row:{}}],nextSuggestedTabataBlock):'';
 function officialAnalysisIssue(row){
   if(!draft||!selectRoutineCatalogue([row],draft.category,draft.mechanic).length
     ||isIntervalRoutine(draft.mechanic)&&!routineIntervalCompatible(row.id))return 'Exercice indisponible dans ce format.';
   if(draft.exercises.some(entry=>entry.exercise_id===row.id))return 'Exercice déjà sélectionné.';
   return personalCapacityIssue;
 }
 function addOfficialFromAnalysis(row){
   const issue=officialAnalysisIssue(row);
   if(issue)throw new Error(issue);
   const selection=[...initialRoutineSelection(draft.exercises),{row}];
   const exercises=applyRoutineSelection(draft,selection,catalogueExercise,nextSuggestedTabataBlock);
   setDraft(current=>current?{...current,exercises}:current);
   setPersonalForm(false);
 }
 function addRoutineSuggestion(e){
   setDraft(d=>{
     if(!d||d.category==='PHYSIO'||d.exercises.some(x=>x.exercise_id===e.id)||!routineSuggestionBudget(d).slots
       ||!selectRoutineCatalogue([e],d.category,d.mechanic).length||(isIntervalRoutine(d.mechanic)&&!routineIntervalCompatible(e.id)))return d;
     const exercise=catalogueExercise(e,d);
     const block=nextSuggestedTabataBlock(d);
     return {...d,exercises:[...d.exercises,{...exercise,...(block!=null?{tabata_block:block}:{})}]};
   });
 }
 function openCatalogue(){
   setShowCatalogue(true);
   const owner=ownerRef.current;
   if(!favoriteWrite.current){
     const request=++favoriteRequest.current;
     void getRoutineExerciseFavorites().then(ids=>{if(ownerRef.current===owner&&request===favoriteRequest.current)setFavoriteIds(ids);})
       .catch(()=>{if(ownerRef.current===owner&&request===favoriteRequest.current)setFavoriteIds([]);});
   }
   void loadCatalogue();
 }
 async function loadCatalogue(){
   if(catalogue||catalogueRead.current)return;
   catalogueRead.current=true;
   setCatalogueLoading(true);
   setCatalogueError(false);
   try{setCatalogue(await getRoutineCatalogue());}
   catch{setCatalogueError(true);}
   finally{catalogueRead.current=false;setCatalogueLoading(false);}
 }
 async function toggleCatalogueFavorite(row,favorite){
   if(!row.routineOnly||!isDedicatedRoutineExerciseId(row.id))throw new Error('Ce favori se modifie dans la bibliothèque générale.');
   if(favoriteWrite.current)return;
   const owner=ownerRef.current;
   favoriteWrite.current=true;
   favoriteRequest.current+=1;
   try{
     await setRoutineExerciseFavorite(row.id,favorite,owner);
     if(ownerRef.current===owner)setFavoriteIds(ids=>favorite?[...new Set([...ids,row.id])]:ids.filter(id=>id!==row.id));
   }finally{favoriteWrite.current=false;}
 }
 async function run(fn){if(lock.current)return;lock.current=true;setBusy(true);setError('');try{await fn();}catch(e){setError(e?.message||'Une erreur est survenue. Réessaie.');}finally{lock.current=false;setBusy(false);}}
 function save(goal=null){void run(async()=>{normalizeRoutineDraft(draft);const creating=!editId;const row=await saveRoutine(draft,editId);const preset=copiedCover.current;copiedCover.current=null;if(creating&&Number.isInteger(goal)&&goal>=1&&goal<=7){try{const now=new Date();await setRoutineGoal(ownerId,row.id,goal,routinePracticeWeek(now).start,routinePracticeWeek(now,1).start);}catch{setError('Routine enregistrée. L’engagement n’a pas pu être enregistré ; réessaie depuis la fiche de ta routine.');}}if(ownerRef.current!==ownerId)return;setRows(old=>editId?old.map(r=>r.id===row.id?row:r):[...old,row]);setDraft(null);setEditId(null);setSelected(row);if(preset?.mode==='preset'){try{await copyPersonalCoverPreset(ownerId,'routine',row.id,preset);await coverLibrary.refresh();}catch{setError('Routine copiée. Le visuel pourra être choisi depuis sa fiche.');}}});}
 function archive(row){setConfirmAction({label:'Supprimer la routine ?',note:'Tes jours de réalisation restent conservés.',perform:()=>run(async()=>{if(checkpointRef.current?.routine.id===row.id){await writeQueue.current.catch(()=>{});await clearRoutineCheckpoint(ownerId);setCheckpoint(null);checkpointRef.current=null;}await archiveRoutine(row.id);setRows(old=>old.filter(r=>r.id!==row.id));setSelected(null);})});}
 function start(row){void run(async()=>{if(!ownerId||loading)throw new Error('Compte indisponible.');if(!await canStartRoutine())throw new Error('Termine ou quitte ta séance en cours avant de lancer une routine.');const current=checkpointRef.current;if(current?.local_date===localRoutineDate()&&current.routine.id!==row.id)throw new Error('Une routine est à reprendre. Termine-la ou abandonne-la avant d’en lancer une autre.');const cp=current?.local_date===localRoutineDate()?current:{version:2,local_date:localRoutineDate(),routine:row,step:initialRoutineStep(row)};await persist(cp);setPlaying(cp.routine);changeRunning(false);setSelected(null);});}
 function abandon(){changeRunning(false);setConfirmAction({label:'Abandonner la routine ?',note:'Elle ne sera pas validée et la reprise sera effacée.',perform:()=>run(async()=>{changeRunning(false);await writeQueue.current.catch(()=>{});await clearRoutineCheckpoint(ownerId);checkpointRef.current=null;setCheckpoint(null);setPlaying(null);setStep(null);})});}
 function back(){if(playing){changeRunning(false);setPlaying(null);setStep(null);return;}if(draft){if(showCatalogue){setShowCatalogue(false);return;}if(editorBackRef.current?.())return;setConfirmAction({label:'Quitter la création ?',note:'Tes modifications non enregistrées seront perdues.',perform:()=>{setDraft(null);setShowCatalogue(false);}});return;}if(selected){setSelected(null);return;}router.canGoBack()?router.back():router.replace('/(tabs)');}
 function next(){void run(async()=>{const cp=checkpointRef.current;if(!cp||cp.step.phase!=='work'||cp.step.remaining!==null)return;const nextStep=advanceRoutinePhase(cp.routine,cp.step);
   await persist({...cp,step:nextStep});
   if(nextStep.restKind==='set')changeRunning(true);});}
 function finish(){void run(async()=>{const cp=checkpointRef.current;if(!cp||cp.step.phase!=='done')return;if(cp.local_date!==localRoutineDate())throw new Error('La routine a changé de jour. Abandonne la reprise et relance-la.');changeRunning(false);await writeQueue.current.catch(()=>{});await completeRoutine(cp.routine.id,new Date(),ownerId);await clearRoutineCheckpoint(ownerId);checkpointRef.current=null;setCheckpoint(null);setPlaying(null);setStep(null);router.replace('/(tabs)');});}
 const library=!playing&&!draft&&!selected;
 function createFromLibrary(){edit();scrollRef.current?.scrollTo({y:0,animated:false});}
 return <SafeAreaView style={{flex:1,backgroundColor:colors.background}}><ScrollView style={{flex:1}} ref={scrollRef} scrollEnabled={!tabataDragging} onScroll={event=>{routineScrollMetrics.current.offset=event.nativeEvent.contentOffset.y;}} scrollEventThrottle={16} onLayout={event=>{routineScrollMetrics.current.height=event.nativeEvent.layout.height;}} onContentSizeChange={(_,height)=>{routineScrollMetrics.current.contentHeight=height;}} keyboardShouldPersistTaps="handled" contentContainerStyle={{padding:18,paddingBottom:library?16:40,gap:18}}>
  {library&&trainingHeader?trainingHeader:<View style={{flexDirection:'row',alignItems:'center',gap:12}}><Pressable accessibilityRole="button" accessibilityLabel="Retour" onPress={back} disabled={busy} style={{minHeight:44,minWidth:44,justifyContent:'center'}}><Ionicons name="arrow-back" size={24} color={colors.text}/></Pressable><Text style={{...text,fontFamily:fontFamilies.display,fontSize:36,lineHeight:39,flex:1}}>{playing?'MA ROUTINE':draft?(editId?'MODIFIER MA ROUTINE':'CRÉER MA ROUTINE'):selected?'MA ROUTINE':'MES ROUTINES'}</Text>{library?<Image source={isDark?darkBrandIcon:lightBrandIcon} style={{width:46,height:46}} resizeMode="contain" accessibilityLabel="UGEROD"/>:selected?<Pressable accessibilityRole="button" accessibilityLabel="Gérer la routine" accessibilityState={{expanded:detailMenu}} disabled={busy} onPress={()=>setDetailMenu(v=>!v)} style={{width:44,height:44,alignItems:'center',justifyContent:'center'}}><Ionicons name="ellipsis-vertical" size={23} color={colors.text}/></Pressable>:null}</View>}
  {selected&&detailMenu?<View style={{...card,gap:0}}>{[{label:'Modifier la routine',icon:'create-outline',action:()=>edit(selected)},{label:'Dupliquer',icon:'copy-outline',action:()=>edit(selected,true)},{label:'Supprimer',icon:'trash-outline',danger:true,action:()=>archive(selected)}].map((item,index)=><Pressable key={item.label} accessibilityRole="button" disabled={busy} onPress={()=>{setDetailMenu(false);item.action();scrollRef.current?.scrollTo({y:0,animated:false});}} style={{flexDirection:'row',alignItems:'center',minHeight:44,gap:10,borderTopWidth:index?1:0,borderTopColor:colors.border}}><Ionicons name={item.icon} size={19} color={item.danger?colors.error:colors.text}/><Text style={{...label,color:item.danger?colors.error:colors.text}}>{item.label}</Text></Pressable>)}</View>:null}
  {error?<Text accessibilityRole="alert" style={{...text,color:colors.error}}>{error}</Text>:null}
  {draft&&personalNotice?<Text accessibilityRole="alert" style={text}>{personalNotice}</Text>:null}
  {confirmAction?<View style={card}><Text style={label}>{confirmAction.label}</Text><Text style={muted}>{confirmAction.note}</Text>{btn('Confirmer',()=>{const f=confirmAction.perform;setConfirmAction(null);void f();},{primary:true})}{btn('Annuler',()=>setConfirmAction(null))}</View>:null}
  {checkpoint&&!playing&&!draft?<View style={card}><Text style={label}>Routine à reprendre · {checkpoint.routine.name}</Text>{btn('Reprendre',()=>start(checkpoint.routine),{primary:true})}{btn('Abandonner',abandon)}</View>:null}
  {library&&!loading&&ownerId?<RoutineWeekPreview key={'preview:'+ownerId} ownerId={ownerId} disabled={busy} onOpen={()=>setRegularityOwner(ownerId)}/>:null}
  {library&&regularityOwner&&regularityOwner===ownerId?<RoutineRegularity key={ownerId} ownerId={ownerId} onClose={()=>setRegularityOwner(null)}/>:null}
  {playing&&step?<RoutinePlayer routine={playing} catalogue={presentationCatalogue} step={step} running={running} busy={busy} onToggle={()=>changeRunning(!runningRef.current)} onNext={next} onFinish={finish} onAside={back} onAbandon={abandon}/>
  :draft?<View onLayout={event=>{editorTop.current=event.nativeEvent.layout.y;}}><RoutineEditor routineScrollRef={scrollRef} routineScrollMetrics={routineScrollMetrics} onTabataDragActive={setTabataDragging} editorBackRef={editorBackRef} editing={editingExisting} creating={!editId} onReveal={revealEditorSection} draft={draft} busy={busy} patch={patch} changeExercise={changeExercise} move={move} addPersonal={openPersonalExercise} openCatalogue={openCatalogue} closeCatalogue={()=>setShowCatalogue(false)} save={save} catalogue={presentationCatalogue}
   suggestionRows={pickerRows} suggestionOwner={ownerId} suggestionCatalogueReady={catalogue!==null}
   suggestionCatalogueError={catalogueError} onOpenSuggestions={loadCatalogue} onAddSuggestion={addRoutineSuggestion}/></View>
  :selected?<RoutineDetail key={ownerId+':'+selected.id} routine={selected} catalogue={presentationCatalogue} ownerId={ownerId} busy={busy} coverLibrary={coverLibrary} onEdit={()=>{edit(selected);scrollRef.current?.scrollTo({y:0,animated:false});}}/>
  :<RoutineList rows={rows} coverLibrary={coverLibrary} loading={loading} checkpoint={checkpoint} busy={busy} onOpen={row=>{setSelected(row);scrollRef.current?.scrollTo({y:0,animated:false});}} onStart={start} onEdit={row=>{edit(row);scrollRef.current?.scrollTo({y:0,animated:false});}} onCopy={row=>{edit(row,true);scrollRef.current?.scrollTo({y:0,animated:false});}} onArchive={row=>{archive(row);scrollRef.current?.scrollTo({y:0,animated:true});}}/>}

 </ScrollView>{library?<View style={{backgroundColor:colors.background,borderTopWidth:1,borderTopColor:colors.border,paddingHorizontal:18,paddingTop:12,paddingBottom:10}}>{btn('Créer une routine',createFromLibrary,{outline:true,disabled:loading,icon:'add-outline'})}</View>:selected&&!draft&&!playing?<View style={{backgroundColor:colors.background,borderTopWidth:1,borderTopColor:colors.border,paddingHorizontal:18,paddingTop:12,paddingBottom:10}}>{btn(checkpoint?.routine?.id===selected.id?'Reprendre':'Lancer la routine',()=>start(selected),{primary:true,disabled:loading,icon:'play'})}</View>:null}{draft&&showCatalogue?<RoutineExercisePicker colors={colors} isDark={isDark} categoryLabel={ROUTINE_CATEGORIES[draft.category]??'Ma routine'} ownerId={ownerId} rows={pickerRows} draft={draft} referenceEquipment={pickerEquipment} routineFilters={movementFilters} favoriteIds={favoriteIds} onToggleFavorite={toggleCatalogueFavorite} loading={catalogueLoading} error={catalogueError} onRetry={openCatalogue} onConfirm={confirmCatalogueSelection} onClose={()=>setShowCatalogue(false)}/>:null}{draft&&ownerId&&personalForm?<PersonalRoutineExerciseScreen key={ownerId} colors={colors} isDark={isDark} ownerId={ownerId} category={draft.category} mechanic={draft.mechanic} capacityIssue={personalCapacityIssue} officialCatalogue={catalogue} onSelectOfficial={addOfficialFromAnalysis} officialIssue={officialAnalysisIssue} onSaved={addSavedPersonalExercise} onClose={()=>setPersonalForm(false)}/>:null}</SafeAreaView>;
}
