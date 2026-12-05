import PlayerExerciseArtwork from '../exercises/PlayerExerciseArtwork';
import ExerciseName from '../exercises/ExerciseName';
import {useExerciseNamePreference} from '../../contexts/ExerciseNameContext';
import {resolveExerciseNames} from '../../utils/exerciseNames';
import {exerciseRegionLabel} from '../../utils/exerciseCatalogue';
import {Ionicons} from '@expo/vector-icons';
import {LinearGradient} from 'expo-linear-gradient';
import {useEffect,useRef,useState} from 'react';
import {DurationControl,PhotoChoiceGrid} from '../creation/CreationFrameControls';
import ExerciseDetailText from '../exercises/ExerciseDetailText';
import ExerciseDetail from '../exercises/ExerciseDetail';
import MechanicCarousel,{MechanicSignature} from '../creation/MechanicCarousel';
import {getRoutineExerciseById} from '../../services/routineCatalogueService';
import {readRoutineSuggestionContext} from '../../services/routineSuggestionContext';
import {hasRoutineSuggestions,selectRoutineSuggestions,routineSuggestionBudget,visibleRoutineSuggestions,nextSuggestedTabataBlock} from '../../services/routineSuggestions';
import {routineCatalogueDoseModes,routineCatalogueSideChoices,routinePrescriptionFor} from '../../services/routineCatalogue';
import {ActivityIndicator,Animated,FlatList,Keyboard,PanResponder,Platform,Pressable,ScrollView,StyleSheet,Text,TextInput,View} from 'react-native';
import Svg,{Circle,Rect,Path} from 'react-native-svg';
import {useUgerodTheme} from '../../contexts/UgerodThemeContext';
import {fontFamilies} from '../../constants/typography';
import ExerciseArtwork from '../exercises/ExerciseArtwork';
import CategoryNavigation from '../navigation/CategoryNavigation';
import CoverArtwork from '../covers/CoverArtwork';
import CoverChangeButton from '../covers/CoverChangeButton';
import {ROUTINE_PHOTOS} from '../../utils/personalCoverPresets';
import RoutineGoalEditor from './RoutineGoalEditor';
import {intervalFormatPreview,changeFormatCounter} from './routineFormatPreview';
import {intervalConfiguration,intervalExerciseCaption,reorderIntervalExercises,intervalDropTarget,circuitConfiguration,circuitPositionLabel,seriesConfiguration,seriesVisualSet,seriesSequenceLayout,seriesTileLabel} from './routineIntervalConfiguration';
import {duplicateRoutineExercise} from './routinePickerSelection';
import {routineSidePlan,splitRoutineSideEntries,routineSideWarnings} from '../../services/routineSidePlanning';
import {tabataPreview,editTabataExercise,tabataDropTarget,tabataDragScrollDelta} from './routineTabataPreview';
import {readRoutineGoals,setRoutineGoal} from '../../services/routineGoals';
import {routinePracticeWeek} from '../../services/routineRegularity';
import {listWeeklyRoutineRealizations} from '../../services/routineService';
import {ROUTINE_CATEGORIES,ROUTINE_DAYS,ROUTINE_MECHANICS,isIntervalRoutine,advanceRoutinePhase,isBlockTabata,availableTabataBlocks,routineTimeLimit,routineKnownSeconds,routineSideChoice,routineSideChoiceValue,routineSideLabel,routineStepReps,routineStepWorkSeconds,routineDoseUnit,routineCatalogGuidance,routineCountUnits,routineSetRecoverySeconds,circuitDefaultDose,setDefaultsAvailable,personalRoutineDoseMode} from '../../services/routineContract';

import {initialRoutineEditorState,openRoutineEditorSection,advanceRoutineEditor,routineEditorIssue,ROUTINE_EDITOR_SECTIONS} from './routineEditorNavigation';

const ROUTINE_DURATION_VALUES=Array.from({length:30},(_,i)=>i+1);
const routineCategories=Object.entries(ROUTINE_CATEGORIES).map(([code,label])=>({code,label}));
const categoryIcons={MOBILITY:'body-outline',CORE:'shield-checkmark-outline',PHYSIO:'heart-outline',CONDITIONING:'flame-outline'};
const order=[1,2,3,4,5,6,0];
const clock=n=>Math.floor(n/60)+':'+String(n%60).padStart(2,'0');
function theme(c){
 const text={color:c.text,fontFamily:fontFamilies.regular,fontSize:14,lineHeight:20};
 return {text,muted:{...text,color:c.textSecondary,fontSize:12,lineHeight:17},label:{...text,fontFamily:fontFamilies.semiBold},heading:{color:c.text,fontFamily:fontFamilies.display,fontSize:30,lineHeight:33,letterSpacing:0.6},eyebrow:{color:c.textMuted,fontFamily:fontFamilies.bold,fontSize:10,letterSpacing:1.2},panel:{backgroundColor:c.surface,borderRadius:16,borderWidth:1,borderColor:c.border,padding:15,gap:12},row:{flexDirection:'row',alignItems:'center',gap:10},field:{...text,backgroundColor:c.surfacePressed,borderRadius:10,borderWidth:1,borderColor:c.border,minHeight:48,paddingHorizontal:12,paddingVertical:9},action:{minHeight:48,borderRadius:12,paddingHorizontal:15,paddingVertical:10,flexDirection:'row',justifyContent:'center',alignItems:'center',gap:8}};
}
function Button({title,onPress,primary=false,icon,disabled=false,compact=false}){
 const {colors:c}=useUgerodTheme(),s=theme(c);
 return <Pressable accessibilityRole="button" disabled={disabled} onPress={onPress} style={({pressed})=>[s.action,{minHeight:compact?44:52,backgroundColor:primary?c.accent:c.surface,borderWidth:1,borderColor:primary?c.accent:c.border,opacity:disabled?0.45:pressed?0.78:1}]}>{icon?<Ionicons name={icon} size={20} color={primary?c.textOnAccent:c.text}/>:null}<Text style={{...s.label,color:primary?c.textOnAccent:c.text}}>{title}</Text></Pressable>;
}
function IconButton({icon,label,onPress,disabled=false,danger=false}){
 const {colors:c}=useUgerodTheme();
 return <Pressable accessibilityRole="button" accessibilityLabel={label} disabled={disabled} onPress={onPress} style={({pressed})=>({width:44,height:44,borderRadius:11,alignItems:'center',justifyContent:'center',backgroundColor:c.surfacePressed,opacity:disabled?0.35:pressed?0.7:1})}><Ionicons name={icon} size={21} color={danger?c.error:c.text}/></Pressable>;
}
function CategoryMark({category,size=50}){
 const {colors:c}=useUgerodTheme();
 return <View style={{width:size,height:size,borderRadius:15,backgroundColor:category==='CONDITIONING'?c.secondaryAccentSoft:c.accentSoft,alignItems:'center',justifyContent:'center',borderWidth:1,borderColor:c.border}}><Ionicons name={categoryIcons[category]??'repeat-outline'} size={size>=60?34:25} color={category==='CONDITIONING'?c.secondaryAccent:c.text}/></View>;
}
function DayStrip({days=[],onChange}){
 const {colors:c}=useUgerodTheme(),s=theme(c);
 return <View style={{flexDirection:'row',gap:5}}>{order.map(day=>{
 const active=days.includes(day);
 const style={flex:1,minWidth:0,minHeight:onChange?44:31,borderRadius:9,alignItems:'center',justifyContent:'center',backgroundColor:active?c.accent:c.surfacePressed,borderWidth:1,borderColor:active?c.accent:c.border};
 const content=<Text style={{...s.label,fontSize:11,color:active?c.textOnAccent:c.textMuted}}>{ROUTINE_DAYS[day].slice(0,1)}</Text>;
 return onChange?<Pressable key={day} accessibilityRole="checkbox" accessibilityLabel={ROUTINE_DAYS[day]} accessibilityState={{checked:active}} onPress={()=>onChange(day)} style={style}>{content}</Pressable>:<View key={day} style={style}>{content}</View>;
 })}</View>;
}
function doseText(e,routine,index=routine.exercises.indexOf(e)){
 if(isIntervalRoutine(routine.mechanic)){
  const {work_seconds,rest_seconds}=routine.parameters??{};
  const fixed=isBlockTabata(routine);
  return (fixed?'Tabata '+(e.tabata_block??1)+' · ':'')+(fixed?20:work_seconds||'—')+' s effort'
   +' · '+(fixed?10:rest_seconds===''?'—':rest_seconds??'—')+' s repos'+routineSideLabel(e);
 }
 const unit=routineDoseUnit(e);
 const field={duration:['duration_seconds','s'],distance:['distance_meters','m'],count:['execution_target_count',e.count_unit??''],reps:['reps','reps']}[unit];
 if(!e[field[0]]||routine.mechanic==='SETS_REPS'&&!e.sets)return 'À prescrire';
 if(e.requires_side&&!e.execution_side_mode)return 'Choisir le côté';
 const dose=e[field[0]]+' '+field[1]+routineSideLabel(e);
 const rest=index>=0?routineSetRecoverySeconds(routine,index):0;
 return routine.mechanic==='CIRCUIT'?dose:e.sets+' × '+dose+(rest?' · '+rest+' s repos':'');
}
function FormatCounter({label,value,onChange,unit,step=1,min=1,icon,iconColor,busy}){
 const {colors:c}=useUgerodTheme(),s=theme(c);
 const numeric=value===''||value==null?null:Number(value);
 return <View style={{...s.row,gap:5,minHeight:48}}>
  <Ionicons name={icon} size={19} color={iconColor??c.accent} accessible={false}/>
  <Text style={{...s.label,flex:1,fontSize:13}}>{label}</Text>
  <IconButton icon="remove" label={'Réduire '+label.toLowerCase()} disabled={busy||numeric===null||numeric<=min} onPress={()=>onChange(changeFormatCounter(value,-1,min,step))}/>
  <View style={{width:70,flexDirection:'row',alignItems:'center',gap:2}}>
   <TextInput accessibilityLabel={label+(unit?' en secondes':'')} keyboardType="number-pad" editable={!busy} value={String(value??'')} placeholder="—" placeholderTextColor={c.textMuted}
    onChangeText={v=>{if(/^\d{0,4}$/.test(v))onChange(v===''?'':String(Number(v)));}}
    style={{...s.heading,fontSize:25,lineHeight:29,flex:1,minWidth:0,minHeight:44,padding:0,textAlign:'center',fontVariant:['tabular-nums']}}/>
   {unit?<Text style={s.muted}>{unit}</Text>:null}
  </View>
  <IconButton icon="add" label={'Augmenter '+label.toLowerCase()} disabled={busy||numeric>=9999} onPress={()=>onChange(changeFormatCounter(value,1,min,step))}/>
 </View>;
}
function Choice({title,icon,selected,onPress}){
 const {colors:c}=useUgerodTheme(),s=theme(c);
 return <Pressable accessibilityRole="radio" accessibilityState={{selected}} onPress={onPress} style={({pressed})=>({flex:1,minWidth:0,minHeight:58,borderWidth:1,borderColor:selected?c.accent:c.border,borderRadius:12,backgroundColor:selected?c.accentSoft:c.surface,flexDirection:'row',alignItems:'center',gap:8,padding:10,opacity:pressed?0.75:1})}>{icon?<Ionicons name={icon} size={22} color={selected?c.text:c.textMuted}/>:null}<Text style={{...s.label,flex:1,fontSize:13}}>{title}</Text>{selected?<Ionicons name="checkmark-circle" size={17} color={c.secondaryAccent}/>:null}</Pressable>;
}
function displayedExercise(exercise,catalogue){
 return catalogue?.find(row=>row.routineOnly&&row.id===exercise?.exercise_id)??exercise;
}

function RoutineCounter({label,value,onChange,unit,step=1,min=1}){
 const {colors:c}=useUgerodTheme(),s=theme(c);
 const numeric=value===''||value==null?0:Number(value);
 const move=delta=>onChange(String(Math.min(9999,Math.max(min,(Number.isFinite(numeric)?numeric:0)+delta))));
 return <View style={{flexGrow:1,flexBasis:145,minWidth:132,gap:3}}>
  <Text style={s.muted}>{label}</Text>
  <View style={{flexDirection:'row',alignItems:'center',borderRadius:10,borderWidth:1,borderColor:c.border,backgroundColor:c.surfacePressed}}>
   <IconButton icon="remove" label={'Réduire '+label.toLowerCase()} onPress={()=>move(-step)} disabled={numeric<=min}/>
   <TextInput accessibilityLabel={label} keyboardType="number-pad" value={String(value??'')} placeholder="—"
    placeholderTextColor={c.textMuted} onChangeText={value=>{if(/^\d{0,4}$/.test(value))onChange(value);}}
    style={{...s.label,flex:1,minWidth:25,minHeight:44,padding:0,textAlign:'center',fontVariant:['tabular-nums']}}/>
   {unit?<Text style={s.muted}>{unit}</Text>:null}
   <IconButton icon="add" label={'Augmenter '+label.toLowerCase()} onPress={()=>move(step)} disabled={numeric>=9999}/>
  </View>
 </View>;
}

function RoutineSegments({label,options,value,onChange}){
 const {colors:c}=useUgerodTheme(),s=theme(c);
 return <View style={{gap:4}}>
  {label?<Text style={s.muted}>{label}</Text>:null}
  <View style={{flexDirection:'row',flexWrap:'wrap',gap:4}} accessibilityRole="radiogroup" accessibilityLabel={label}>
   {options.map(([id,text])=>{
    const checked=id===value;
    return <Pressable key={id} accessibilityRole="radio" accessibilityState={{checked}} onPress={()=>onChange(id)}
     style={{flexGrow:1,minHeight:44,minWidth:68,justifyContent:'center',alignItems:'center',paddingHorizontal:6,borderRadius:8,
      borderWidth:1,borderColor:checked?c.accent:c.border,backgroundColor:checked?c.accentSoft:c.surface}}>
     <Text style={{...s.label,fontSize:12,textAlign:'center'}}>{text}</Text>
    </Pressable>;
   })}
  </View>
 </View>;
}

const doseFields={
 REPS:{label:'Répétitions',field:'reps',step:1},
 TIME:{label:'Temps',field:'duration_seconds',unit:'s',step:5},
 DISTANCE:{label:'Distance',field:'distance_meters',unit:'m',step:5},
 COUNT:{label:'Quantité',field:'execution_target_count',step:1},
};

function RoutineTimedSideEditor({draft,index,onChange,onSeparate,busy=false}){
 const {colors:c}=useUgerodTheme(),s=theme(c);
 const exercise=draft.exercises[index],selected=routineSideChoiceValue(exercise);
 const [showBoth,setShowBoth]=useState(['alternate_sets','split_interval'].includes(selected));
 const both=showBoth||['alternate_sets','split_interval'].includes(selected);
 const plan=routineSidePlan(draft,index),work=plan.work;
 const select=value=>{setShowBoth(false);onChange(routineSideChoice({...exercise,doseMode:'TIME'},value));};
 function choice(id,label,description,enabled,action){
  const active=selected===id;
  return <Pressable key={id} accessibilityRole="button" accessibilityState={{selected:active,disabled:busy||!enabled}} disabled={busy||!enabled} onPress={action} style={{borderRadius:9,borderWidth:1,borderColor:active?c.accent:c.border,backgroundColor:active?c.accentSoft:c.surfaceElevated,padding:9,gap:3,opacity:enabled?1:0.6}}>
   <View style={s.row}><Text style={{...s.label,fontSize:13,flex:1}}>{label}</Text>{active?<Ionicons name="checkmark-circle" size={18} color={c.accent}/>:null}</View>
   <Text style={s.muted}>{description}</Text>
   {enabled&&plan.recommended===id&&draft.category!=='PHYSIO'&&!exercise.personal_exercise?<Text style={{...s.muted,color:c.accent,fontFamily:fontFamilies.semiBold}}>Recommandé par le coach</Text>:null}
  </Pressable>;
 }
 return <View style={{gap:7}}>
  <View style={s.row}><Text style={{...s.label,flex:1}}>Côté à travailler</Text>{exercise.requires_side&&!exercise.execution_side_mode?<Text style={{...s.muted,color:c.error}}>Obligatoire</Text>:null}</View>
  <View style={{flexDirection:'row',gap:5}}>
   {[['left','Gauche'],['right','Droite'],['both','Les deux']].map(([value,label])=>{
    const checked=value==='both'?both:!both&&selected===value;
    return <Pressable key={value} accessibilityRole="radio" accessibilityState={{checked,disabled:busy}} disabled={busy} onPress={()=>value==='both'?setShowBoth(true):select(value)} style={{flex:1,minHeight:44,borderRadius:8,borderWidth:1,borderColor:checked?c.accent:c.border,backgroundColor:checked?c.accent:c.surfaceElevated,alignItems:'center',justifyContent:'center'}}><Text style={{...s.label,fontSize:12,color:checked?c.textOnAccent:c.text}}>{label}</Text></Pressable>;
   })}
  </View>
  {both?<View style={{gap:6}}>
   <Text style={s.muted}>Comment répartir l’effort ?</Text>
   {choice('separate','Deux passages distincts',plan.separateAllowed?'G '+work+' s · D '+work+' s · une position supplémentaire':plan.separateReason,plan.separateAllowed,onSeparate)}
   {choice('alternate_sets','Alterner entre les passages',plan.alternateAllowed?'G '+work+' s, puis D au passage suivant'+(plan.rounds%2?' · nombre de passages impair':''):'Prévois au moins deux passages ou ajuste le format.',plan.alternateAllowed||selected==='alternate_sets',()=>onChange(routineSideChoice({...exercise,doseMode:'TIME'},'alternate_sets')))}
   {draft.mechanic==='HIIT'?choice('split_interval','Dans le même passage',plan.splitAllowed?'G '+Math.floor(work/2)+' s · D '+Math.ceil(work/2)+' s'+(work<60?' · effort court par côté':''):'Augmente la durée d’effort.',plan.splitAllowed,()=>onChange(routineSideChoice({...exercise,doseMode:'TIME'},'split_interval'))):null}
   {!plan.recommended?<Text style={{...s.muted,color:c.error}}>Pour travailler les deux côtés, ajuste le nombre de passages ou le format. Tu peux conserver un seul côté si c’est ton objectif.</Text>:null}
  </View>:null}
  {selected==='split_interval'&&!plan.splitAllowed?<Text style={{...s.muted,color:c.error}}>La durée ne permet plus de répartir les deux côtés. Reconfigure ce mouvement.</Text>:null}
 </View>;
}
function RoutineExerciseDose({exercise,mechanic,onChange,draft,index,onSeparate,busy=false}){
 const {colors:c}=useUgerodTheme(),s=theme(c);
 const [advanced,setAdvanced]=useState(false);
 const interval=isIntervalRoutine(mechanic);
 const countUnits=routineCountUnits(exercise.exercise_id);
 const selected=routineSideChoiceValue(exercise);
 const personal=exercise.personal_exercise;
 const movement={id:exercise.exercise_id,movementSide:personal?.movement_side};
 const profile=routinePrescriptionFor(exercise.exercise_id);
 const personalMode=personal&&personalRoutineDoseMode(personal,mechanic);
 const modes=personalMode?[personalMode]:routineCatalogueDoseModes(movement)??['REPS','TIME','DISTANCE',...(countUnits.length?['COUNT']:[])];
 const doseMode=exercise.doseMode??'REPS';
 const fields=doseFields[doseMode];
 const permitted=routineCatalogueSideChoices(movement,doseMode,interval);
 const can=side=>!permitted||permitted.includes(side);
 const withScope=interval?{...exercise,doseMode:'TIME'}:exercise;
 const sideOptions=[['left','Gauche'],['successive','Les deux'],['right','Droite']].filter(([key])=>can(key)&&(!interval||key!=='successive'));
 const alternating=doseMode==='REPS'&&can('alternating_per_side');
 const countByArm=doseMode==='COUNT'&&exercise.exercise_id==='EXW026';
 const contextualSides=interval&&draft&&(profile?.side==='one'||personal?.movement_side==='unilateral');
 const applicableSide=selected==='total'||can(selected)||contextualSides&&selected==='split_interval';
 const legacy=(!interval&&Boolean(doseMode)&&!modes.includes(doseMode))||!applicableSide;
 const openAdvanced=countByArm||(!profile||profile.side==='mixed'||can('alternate_sets')||selected==='successive')&&
   (doseMode!=='COUNT'&&(selected==='successive'||can('alternate_sets')||profile?.side==='mixed'||!profile&&can('alternating')));
 const recovery=Number(exercise.set_recovery_seconds??0);
 const sets=Number(exercise.sets);
 const bySide=selected==='successive'&&!interval;
 const quantity=Number(exercise.duration_seconds);
 const setSide=value=>onChange(routineSideChoice(withScope,value));
 function changeUnit(mode){
  if(mode===doseMode)return;
  const next=routineCatalogueSideChoices(movement,mode,false);
  const scope=personal?.movement_side==='alternating'?(next?.includes(selected)&&selected!=='total'?selected:'alternating')
    :next?.includes(selected)?selected:exercise.requires_side?null:'total';
  onChange({doseMode:mode,...(mode==='COUNT'?{count_unit:countUnits[0]}:{}),
   ...routineSideChoice({...exercise,doseMode:mode},scope)});
 }
 const unitLabel=doseMode==='TIME'&&profile?.hold?'Maintien':fields?.label;
 return <View style={{gap:9}}>
  {legacy?<Text style={s.muted}>Prescription enregistrée · {doseText(exercise,{mechanic,exercises:[exercise]})}</Text>:null}
  {interval?<>
   {doseMode==='COUNT'?<RoutineSegments label="Prescription" options={ [['TIME','Temps du format']] } onChange={()=>changeUnit('TIME')}/>:null}
   {contextualSides?<RoutineTimedSideEditor draft={draft} index={index} onChange={onChange} onSeparate={onSeparate} busy={busy}/>:null}
   {!contextualSides&&(sideOptions.length>0&&doseMode!=='COUNT')?<RoutineSegments label="Côté par passage"
      options={[...(!exercise.requires_side?[['total','Libre']]:[]),...sideOptions]} value={exercise.duration_semantics==='total'?selected:selected==='total'?'total':null} onChange={setSide}/>:null}
  </>:<>
   {modes.length>1||!modes.includes(doseMode)?<RoutineSegments label="Unité" options={modes.map(mode=>[mode,mode==='COUNT'?'Comptage':doseFields[mode].label])} value={doseMode} onChange={changeUnit}/>:null}
   {fields?<View style={{flexDirection:'row',flexWrap:'wrap',gap:8}}>
    {mechanic==='SETS_REPS'?<RoutineCounter label="Séries" value={exercise.sets} onChange={sets=>onChange({sets})}/>:null}
    <RoutineCounter label={unitLabel+(bySide?(countByArm?' par bras':' par côté'):'')} value={exercise[fields.field]}
      unit={fields.unit} step={fields.step} onChange={value=>onChange({[fields.field]:value})}/>
    {mechanic==='SETS_REPS'&&sets>1?<RoutineCounter label="Repos entre séries" value={exercise.set_recovery_seconds??'0'} unit="s" step={5} min={0} onChange={set_recovery_seconds=>onChange({set_recovery_seconds})}/>:null}
   </View>:null}
   {doseMode==='COUNT'?<>
    {countUnits.length>1?<RoutineSegments label="Comptage" options={countUnits.map(unit=>[unit,unit])} value={exercise.count_unit} onChange={count_unit=>onChange({count_unit})}/>:countUnits[0]?<Text style={s.muted}>{countUnits[0]}</Text>:null}
   </>:<>
    {sideOptions.length>0?<RoutineSegments label={exercise.requires_side?'Côté à travailler · obligatoire':'Côté'} options={exercise.requires_side&&can('alternate_sets')?[...sideOptions,['alternate_sets',mechanic==='CIRCUIT'?'Alterner les tours':'Alterner les séries']]:sideOptions} value={exercise.requires_side&&selected==='total'?null:selected} onChange={setSide}/>:null}
    {alternating&&sideOptions.length===0?<RoutineSegments label="Comptage" options={[['alternating','Au total'],['alternating_per_side',exercise.exercise_id==='EX588'?'Par jambe':'Par côté']]} value={selected==='total'?'alternating':selected} onChange={setSide}/>:null}
   </>}
   {bySide&&doseMode==='TIME'&&quantity>0?<Text style={s.muted}>{quantity} s à gauche, {quantity} s à droite{recovery>0&&sets>1?', puis récupération.':'.'}</Text>:null}
  </>}
  {openAdvanced&&!contextualSides?<Pressable accessibilityRole="button" accessibilityState={{expanded:advanced}} onPress={()=>setAdvanced(value=>!value)}
   style={{minHeight:44,flexDirection:'row',gap:5,alignItems:'center'}}>
   <Ionicons name={advanced?'chevron-up':'chevron-down'} size={15} color={c.accent}/><Text style={s.label}>Options</Text>
  </Pressable>:null}
  {advanced&&openAdvanced&&!contextualSides?<View style={{gap:8}}>
   {countByArm?<RoutineSegments label="Comptage" options={[['total','Pas au total'],['successive','Pas par bras']]} value={selected} onChange={setSide}/>:null}
   {doseMode!=='COUNT'&&can('alternate_sets')&&!exercise.requires_side?<RoutineSegments label="Passages" options={[
    ...(!exercise.requires_side?[['total','Sans consigne de côté']]:[]),
    ['alternate_sets',interval?'Alterner entre passages':mechanic==='CIRCUIT'?'Alterner entre tours':'Alterner entre séries'],
   ]} value={selected} onChange={setSide}/>:null}
   {!interval&&alternating&&sideOptions.length>0&&doseMode!=='COUNT'?<RoutineSegments label="En alternant"
    options={[['alternating','Au total'],['alternating_per_side','Par côté']]} value={selected} onChange={setSide}/>:null}
   {bySide?<RoutineCounter label={countByArm?'Repos entre bras':'Repos entre côtés'} value={exercise.rest_between_sides_seconds??'0'}
      unit="s" step={5} min={0} onChange={rest_between_sides_seconds=>onChange({rest_between_sides_seconds})}/>:null}
  </View>:null}
 </View>;
}

function RoutineExerciseInstructions({exerciseId,catalogue}){
 const {colors:c}=useUgerodTheme(),s=theme(c);
 const cached=catalogue?.find(row=>row.id===exerciseId);
 const [result,setResult]=useState(null);
 useEffect(()=>{
  if(!exerciseId||cached)return;
  let active=true;
  getRoutineExerciseById(exerciseId).then(entry=>{if(active)setResult({id:exerciseId,entry});})
   .catch(()=>{if(active)setResult({id:exerciseId,entry:null});});
  return ()=>{active=false;};
 },[exerciseId,cached]);
 const entry=cached??(result?.id===exerciseId?result.entry:null);
 if(!entry)return result?.id===exerciseId?<Text style={s.muted}>Consignes indisponibles.</Text>:<ActivityIndicator color={c.accent}/>;
 const value=entry.instructions||entry.description;
 return value?<ExerciseDetailText value={value} style={s.muted}/>:null;
}

const libraryCategories=[{code:'',label:'Toutes'},{code:'MOBILITY',label:'Mobilité'},{code:'CORE',label:'Gainage'},{code:'PHYSIO',label:'Kiné'},{code:'CONDITIONING',label:'Conditioning'}];

export function RoutineList({rows,loading,checkpoint,busy,coverLibrary,onOpen,onStart,onEdit,onCopy,onArchive}){
 const {colors:c}=useUgerodTheme(),s=theme(c);
 const [category,setCategory]=useState(''),[menuId,setMenuId]=useState(null);
 const visible=rows.filter(row=>!category||row.category===category);
 if(loading)return <ActivityIndicator color={c.accent}/>;
 function action(fn,row){setMenuId(null);fn(row);}
 return <View style={{gap:14}}>
  <CategoryNavigation label="Catégories de routines" items={libraryCategories} value={category} disabled={busy}
   onChange={code=>{setCategory(code);setMenuId(null);}}/>
  {visible.length===0?<View style={{...s.panel,alignItems:'center',paddingVertical:24}}><CategoryMark category={category||undefined} size={52}/><Text style={s.label}>{rows.length?'Aucune routine dans cette catégorie':'Aucune routine pour l’instant'}</Text>{rows.length?<Button title="Voir toutes les routines" compact onPress={()=>{setCategory('');setMenuId(null);}}/>:<Text style={{...s.muted,textAlign:'center'}}>Crée ta première routine pour la retrouver ici.</Text>}</View>:visible.map(row=>{
   const resume=checkpoint?.routine?.id===row.id,menuOpen=menuId===row.id;
   const mechanic=isBlockTabata(row)?'Tabata '+row.parameters.blocks:row.mechanic==='SETS_REPS'?'Séries & maintien':row.mechanic==='HIIT'?'Intervalles':ROUTINE_MECHANICS[row.mechanic];
   return <View key={row.id} style={{backgroundColor:c.surface,borderRadius:16,borderWidth:1,borderColor:c.border,overflow:'hidden'}}>
    <View style={{backgroundColor:'#151D17',position:'relative'}}>
     <Pressable accessibilityRole="button" accessibilityLabel={'Voir '+row.name} disabled={busy} onPress={()=>action(onOpen,row)} style={({pressed})=>({minHeight:172,justifyContent:'flex-end',paddingTop:58,paddingHorizontal:15,paddingBottom:15,opacity:pressed?0.86:1})}>
      <CoverArtwork entry={coverLibrary?.get("routine",row.id)} defaultPhoto={ROUTINE_PHOTOS[row.category]??ROUTINE_PHOTOS.MOBILITY}/>
      <LinearGradient colors={['rgba(8,13,10,0.12)','rgba(8,13,10,0.62)','rgba(8,13,10,0.95)']} style={StyleSheet.absoluteFillObject} pointerEvents="none"/>
      <View style={{gap:3}}>
       <Text style={{...s.eyebrow,color:c.secondaryAccent}}>{ROUTINE_CATEGORIES[row.category]?.toUpperCase()}</Text>
       <Text style={{...s.heading,fontSize:34,lineHeight:37,color:'#F4F5F1'}}>{row.name}</Text>
       <View style={{flexDirection:'row',alignItems:'center',flexWrap:'wrap',columnGap:9,rowGap:4}}>
        <View style={{flexDirection:'row',alignItems:'center',gap:4}}><Ionicons name="time-outline" size={15} color={c.secondaryAccent} accessible={false}/><Text style={{...s.muted,color:'#E0E5DB'}}>{row.planned_minutes} min</Text></View>
        <Text style={{...s.muted,color:'#E0E5DB'}}>{row.exercises.length} exercice{row.exercises.length===1?'':'s'}{mechanic?' · '+mechanic:''}</Text>
       </View>
      </View>
     </Pressable>
     <Pressable accessibilityRole="button" accessibilityLabel={'Gérer '+row.name} accessibilityState={{expanded:menuOpen}} disabled={busy} onPress={()=>setMenuId(menuOpen?null:row.id)} style={({pressed})=>({position:'absolute',top:10,right:10,width:44,height:44,alignItems:'center',justifyContent:'center',borderRadius:22,backgroundColor:'rgba(8,13,10,0.68)',opacity:pressed?0.72:1})}><Ionicons name="ellipsis-vertical" size={21} color="#F4F5F1"/></Pressable>
    </View>
    <View style={{padding:12,gap:10}}>
    {menuOpen?<View style={{borderRadius:12,borderWidth:1,borderColor:c.border,backgroundColor:c.surfacePressed,overflow:'hidden'}}>{[{label:'Modifier',icon:'create-outline',fn:onEdit},{label:'Dupliquer',icon:'copy-outline',fn:onCopy},{label:'Supprimer',icon:'trash-outline',fn:onArchive,danger:true}].map((item,i)=><Pressable key={item.label} accessibilityRole="button" disabled={busy} onPress={()=>action(item.fn,row)} style={({pressed})=>({minHeight:46,flexDirection:'row',alignItems:'center',gap:10,paddingHorizontal:13,borderTopWidth:i?1:0,borderTopColor:c.border,opacity:pressed?0.65:1})}><Ionicons name={item.icon} size={19} color={item.danger?c.error:c.text}/><Text style={{...s.label,color:item.danger?c.error:c.text}}>{item.label}</Text></Pressable>)}</View>:null}
     <View style={{gap:4}}>
      {row.recurrence_days?.length?<View style={{flexDirection:'row',alignItems:'center',gap:5}}><Ionicons name="calendar-outline" size={14} color={c.secondaryAccent} accessible={false}/><Text style={{...s.muted,flexShrink:1}}>{row.recurrence_days.length} fois par semaine</Text></View>:null}
      <View style={{flexDirection:'row',alignItems:'center',gap:10}}>
       {row.recurrence_days?.length?<View style={{flex:1,minWidth:0,flexDirection:'row',alignItems:'center',gap:2}}>{order.map(day=>{
        const active=row.recurrence_days.includes(day);
        return <View key={day} accessible accessibilityLabel={ROUTINE_DAYS[day]+(active?', prévu':', non prévu')} style={{flex:1,minWidth:0,minHeight:44,justifyContent:'center',alignItems:'center',gap:3}}>
         <View style={{height:6}}/>
         <Text style={{...s.label,fontFamily:active?fontFamilies.semiBold:fontFamilies.regular,fontSize:12,color:active?c.text:c.textSecondary}}>{ROUTINE_DAYS[day].slice(0,1)}</Text>
         <View style={{width:6,height:6,borderRadius:3,backgroundColor:active?c.accent:'transparent'}}/>
        </View>;
       })}</View>:<View style={{flex:1,minWidth:0,minHeight:44,justifyContent:'center'}}><Text style={s.muted}>À la demande</Text></View>}
       <Pressable accessibilityRole="button" disabled={busy} onPress={()=>onStart(row)} style={({pressed})=>({minHeight:44,flexShrink:0,paddingHorizontal:12,borderRadius:22,flexDirection:'row',alignItems:'center',justifyContent:'center',gap:6,backgroundColor:c.accent,opacity:busy?0.45:pressed?0.78:1})}>
        <Ionicons name="play" size={16} color={c.textOnAccent} accessible={false}/><Text style={{...s.label,fontSize:13,color:c.textOnAccent}}>{resume?'Reprendre':'Lancer'}</Text>
       </Pressable>
      </View>
     </View>
    </View>
   </View>;
  })}
 </View>;
}

export {default as RoutineRegularity} from './RoutineRegularity';

export function RoutineDetail({routine,catalogue,ownerId,busy,coverLibrary,onEdit}){
 const {colors:c,isDark}=useUgerodTheme(),s=theme(c);
 const [goalState,setGoalState]=useState(null),[goalAttempt,setGoalAttempt]=useState(0);
 const [editingGoal,setEditingGoal]=useState(false),[target,setTarget]=useState(1),[savingGoal,setSavingGoal]=useState(false),[goalError,setGoalError]=useState(false);
 const goalLock=useRef(false);
 const [metadata,setMetadata]=useState({}),[detail,setDetail]=useState(null),[detailLoading,setDetailLoading]=useState(null),[detailError,setDetailError]=useState('');
 const detailRequest=useRef(0);
 const recurring=Boolean(routine.recurrence_days?.length);
 const week=routinePracticeWeek(new Date()),nextWeek=routinePracticeWeek(new Date(),1);
 const weekKey=week.start,nextWeekKey=nextWeek.start;
 const section={...s.label,fontSize:19,lineHeight:26};
 const shortDate=new Intl.DateTimeFormat('fr-FR',{day:'numeric',month:'short'});
 useEffect(()=>{
  if(!ownerId||!recurring)return;
  let live=true;
  Promise.all([readRoutineGoals(ownerId),listWeeklyRoutineRealizations({start:weekKey,end:week.end},ownerId)])
   .then(([goals,rows])=>{if(live)setGoalState({ownerId,weekKey,versions:goals[routine.id]??[],count:new Set(rows.filter(r=>r.routine_id===routine.id).map(r=>r.local_date)).size});})
   .catch(()=>{if(live)setGoalState({ownerId,weekKey,error:true});});
  return()=>{live=false;};
 },[ownerId,routine.id,recurring,weekKey,goalAttempt]);
 const current=goalState?.ownerId===ownerId&&goalState?.weekKey===weekKey?goalState:null;
 const versions=current?.versions??[];
 const activeGoal=[...versions].reverse().find(v=>v.starts<=weekKey);
 const pending=versions.at(-1)?.starts>weekKey?versions.at(-1):null;
 useEffect(()=>{
  let live=true;
  const ids=[...new Set(routine.exercises.map(e=>e.exercise_id).filter(Boolean))];
  const known=Object.fromEntries((catalogue??[]).filter(row=>ids.includes(row.id)).map(row=>[row.id,row]));
  setMetadata(known);
  async function load(){
   const missing=ids.filter(id=>!known[id]);
   for(let i=0;i<missing.length&&live;i+=5){
    const batch=await Promise.all(missing.slice(i,i+5).map(async id=>[id,await getRoutineExerciseById(id).catch(()=>null)]));
    if(live)setMetadata(previous=>({...previous,...Object.fromEntries(batch.filter(([,row])=>row))}));
   }
  }
  void load();
  return()=>{live=false;};
 },[routine.id,routine.exercises,catalogue,ownerId]);
 useEffect(()=>()=>{detailRequest.current+=1;},[]);
 async function openDetail(e,index){
  if(!e.exercise_id||detailLoading!==null)return;
  const request=++detailRequest.current;
  setDetailError('');setDetailLoading(index);
  try{
   const exercise=metadata[e.exercise_id]??await getRoutineExerciseById(e.exercise_id);
   if(request!==detailRequest.current)return;
   if(!exercise)throw new Error('Fiche exercice indisponible.');
   setMetadata(previous=>({...previous,[e.exercise_id]:exercise}));
   setDetail({exercise,index});
  }catch{if(request===detailRequest.current)setDetailError('Fiche exercice indisponible. Réessaie en touchant le mouvement.');}
  finally{if(request===detailRequest.current)setDetailLoading(null);}
 }
 function openGoal(){
  if(!current||current.error||savingGoal)return;
  setTarget(versions.at(-1)?.target??Math.max(1,Math.min(7,routine.recurrence_days.length)));
  setGoalError(false);setEditingGoal(true);
 }
 async function saveGoal(){
  if(goalLock.current||!ownerId||!current||current.error)return;
  goalLock.current=true;setSavingGoal(true);setGoalError(false);
  try{
   const goals=await setRoutineGoal(ownerId,routine.id,target,weekKey,nextWeekKey);
   setGoalState(old=>({...old,versions:goals[routine.id]??[]}));setEditingGoal(false);
  }catch{setGoalError(true);}
  finally{goalLock.current=false;setSavingGoal(false);}
 }
 const mechanic=isBlockTabata(routine)?'Tabata '+routine.parameters.blocks:routine.mechanic==='SETS_REPS'?'Séries & maintien':routine.mechanic==='HIIT'?'Intervalles':ROUTINE_MECHANICS[routine.mechanic];
 return <View style={{gap:18}}>
  <View style={{borderRadius:16,overflow:'hidden',backgroundColor:'#151D17',minHeight:180,justifyContent:'flex-end',paddingTop:58,paddingHorizontal:15,paddingBottom:15}}>
   <CoverArtwork entry={coverLibrary?.get("routine",routine.id)} defaultPhoto={ROUTINE_PHOTOS[routine.category]??ROUTINE_PHOTOS.MOBILITY}/>
   <LinearGradient colors={['rgba(8,13,10,0.12)','rgba(8,13,10,0.62)','rgba(8,13,10,0.95)']} style={StyleSheet.absoluteFillObject} pointerEvents="none"/>
   <View style={{gap:4}}>
    <Text style={{...s.eyebrow,color:c.secondaryAccent}}>{ROUTINE_CATEGORIES[routine.category]?.toUpperCase()}</Text>
    <Text style={{...s.heading,fontSize:39,lineHeight:42,color:'#F4F5F1'}}>{routine.name}</Text>
    <View style={{...s.row,flexWrap:'wrap',columnGap:12,rowGap:4}}>
     <View style={{...s.row,gap:4}}><Ionicons name="time-outline" size={15} color={c.secondaryAccent}/><Text style={{...s.muted,color:'#E0E5DB'}}>{routine.planned_minutes} min</Text></View>
     <View style={{...s.row,gap:4}}><Ionicons name="list-outline" size={15} color={c.secondaryAccent}/><Text style={{...s.muted,color:'#E0E5DB'}}>{routine.exercises.length} exercice{routine.exercises.length===1?'':'s'}</Text></View>
    </View>
    <Text style={{...s.muted,color:'#E0E5DB'}}>{mechanic}</Text>
   </View>
   {coverLibrary&&ownerId?<CoverChangeButton library={coverLibrary} kind="routine" contentId={routine.id}
    defaultPhoto={ROUTINE_PHOTOS[routine.category]??ROUTINE_PHOTOS.MOBILITY}
    disabled={busy} style={{position:'absolute',top:10,right:10}}/>:null}
  </View>
  <View style={{gap:10}}>
   <View style={s.row}>
    <Text accessibilityRole="header" style={{...section,flex:1}}>Mon objectif</Text>
    {recurring&&current&&!current.error&&!editingGoal?<Pressable accessibilityRole="button" disabled={busy} onPress={openGoal} style={{...s.row,minHeight:44,gap:5,paddingHorizontal:6}}>
     <Ionicons name="create-outline" size={17} color={c.secondaryAccent}/><Text style={s.label}>{versions.length?'Modifier':'Définir'}</Text>
    </Pressable>:null}
   </View>
   {!recurring?<Text style={s.muted}>À la demande</Text>:!current?<ActivityIndicator color={c.accent} accessibilityLabel="Chargement de l’objectif"/>:current.error?<View style={{gap:6}}><Text accessibilityRole="alert" style={s.muted}>Objectif indisponible.</Text><Button title="Réessayer" compact onPress={()=>setGoalAttempt(n=>n+1)}/></View>:<>
    {activeGoal?<View style={{...s.row,gap:8}}>
     <Ionicons name="locate-outline" size={26} color={c.secondaryAccent} accessible={false}/>
     <Text style={{...s.heading,fontSize:36,lineHeight:39}}>{activeGoal.target}</Text>
     <Text style={{...s.muted,flex:1}}>fois par semaine</Text>
     <View style={{alignItems:'flex-end',gap:2}}>
      <Text style={{...s.heading,fontSize:26,lineHeight:28}}>{current.count}/{activeGoal.target}</Text><Text style={s.muted}>Cette semaine</Text>
     </View>
    </View>:<Text style={s.muted}>Aucun objectif défini · {current.count} réalisation{current.count===1?'':'s'} cette semaine</Text>}
    {pending?<Text style={s.muted}>Dès le {shortDate.format(nextWeek.days[0].date)} · {pending.target}/sem</Text>:null}
    {editingGoal?<View style={{backgroundColor:c.surface,borderRadius:12,padding:12}}>
     <RoutineGoalEditor target={target} onChange={setTarget} onSave={saveGoal} saving={savingGoal} error={goalError}
      effectiveLabel={versions.length?'Dès le '+shortDate.format(nextWeek.days[0].date):'Dès cette semaine'} onCancel={()=>setEditingGoal(false)}/>
    </View>:null}
   </>}
   {recurring?<View style={{gap:5}}>
    <Text style={s.muted}>Jours prévus</Text>
    <View style={{flexDirection:'row',gap:4}}>{order.map(day=>{
     const active=routine.recurrence_days.includes(day);
     return <View key={day} accessible accessibilityLabel={ROUTINE_DAYS[day]+(active?', prévu':', non prévu')} style={{flex:1,alignItems:'center',gap:4}}>
      <Text style={{...s.muted,color:active?c.text:c.textSecondary,fontFamily:active?fontFamilies.semiBold:fontFamilies.regular}}>{ROUTINE_DAYS[day]}</Text>
      <View style={{width:6,height:6,borderRadius:3,backgroundColor:active?c.accent:'transparent'}}/>
     </View>;
    })}</View>
   </View>:null}
  </View>
  <View style={{height:StyleSheet.hairlineWidth,backgroundColor:c.border}}/>
  <View style={{gap:9}}>
   <View style={s.row}><Text accessibilityRole="header" style={{...section,flex:1}}>Les exercices</Text><Text style={s.muted}>{routine.exercises.length} mouvement{routine.exercises.length===1?'':'s'}</Text></View>
   {routine.exercises.map((e,index)=>{
    const entry=metadata[e.exercise_id];
    const content=<>
     <ExerciseArtwork imagePath={entry?.imagePath} colors={c} size={62}/>
     <View style={{flex:1,minWidth:0,gap:4}}>
      <ExerciseName exercise={entry??e} fallback={e.name} style={s.label}/>
      <Text style={{...s.muted,color:c.text}}>{doseText(e,routine,index)}</Text>
      {!e.exercise_id?<Text style={s.muted}>Exercice personnel</Text>:null}
     </View>
     {detailLoading===index?<ActivityIndicator color={c.accent}/>:e.exercise_id?<Ionicons name="chevron-forward" size={18} color={c.textSecondary}/>:null}
    </>;
    const card={...s.row,backgroundColor:c.surface,borderRadius:12,padding:9,minHeight:80};
    return e.exercise_id?<Pressable key={index} accessibilityRole="button" accessibilityLabel={'Fiche de '+e.name} disabled={busy||detailLoading!==null} onPress={()=>openDetail(e,index)} style={({pressed})=>({...card,opacity:pressed?0.7:1})}>{content}</Pressable>:<View key={index} style={card}>{content}</View>;
   })}
   {detailError?<Text accessibilityRole="alert" style={s.muted}>{detailError}</Text>:null}
  </View>
  <Pressable accessibilityRole="button" disabled={busy} onPress={onEdit} style={{...s.row,justifyContent:'center',minHeight:44}}>
   <Ionicons name="create-outline" size={18} color={c.textSecondary}/><Text style={s.label}>Modifier ma routine</Text>
  </Pressable>
  {detail?<ExerciseDetail key={detail.exercise.id} exercise={detail.exercise}
   index={detail.index} count={routine.exercises.length} colors={c} isDark={isDark} onClose={()=>setDetail(null)} closeLabel="Retour à ma routine"/>:null}
 </View>;
}

function ProgressiveSection({index,title,shortTitle,summary,active,completed,onOpen,onLayout,children}){
 const {colors:c}=useUgerodTheme(),s=theme(c);
 const entrance=useRef(new Animated.Value(0)).current;
 useEffect(()=>{const animation=Animated.timing(entrance,{toValue:1,duration:180,useNativeDriver:true});animation.start();return()=>animation.stop();},[entrance]);
 return <Animated.View onLayout={onLayout} style={{opacity:entrance,transform:[{translateY:entrance.interpolate({inputRange:[0,1],outputRange:[5,0]})}],gap:10}}>
  <Pressable accessibilityRole="button" accessibilityState={{expanded:active}} accessibilityLabel={title+(active?'':', modifier')} onPress={onOpen}
   style={({pressed})=>({flexDirection:'row',alignItems:'center',minHeight:active?44:49,paddingVertical:active?3:7,gap:11,
    borderBottomWidth:active?0:StyleSheet.hairlineWidth,borderBottomColor:c.border,opacity:pressed?0.76:1})}>
   <View style={{width:32,height:32,borderRadius:9,backgroundColor:completed&&!active?c.accent:'transparent',alignItems:'center',justifyContent:'center'}}>
    {completed&&!active?<Ionicons name="checkmark" size={18} color={c.textOnAccent} accessible={false}/>:<Text style={{...s.heading,fontSize:23,lineHeight:26,color:active?c.secondaryAccent:c.textMuted}}>{String(index+1).padStart(2,'0')}</Text>}
   </View>
   <View style={{flex:1,minWidth:0,gap:1}}>
    <Text style={active?{...s.label,fontSize:18,lineHeight:25}:s.muted}>{active?title:shortTitle}</Text>
    {!active&&summary?<Text style={s.label}>{summary}</Text>:null}
   </View>
   <Ionicons name={active?'chevron-down':'create-outline'} size={18} color={c.textMuted} accessible={false}/>
  </Pressable>
  {active?<View style={{gap:12}}>{children}</View>:null}
 </Animated.View>;
}
// A dedicated handle avoids hijacking scrolling or exercise detail taps.
function TabataDragHandle({index,label,disabled,onStart,onMove,onEnd,onCancel,children,hint='Glisse vers un autre Tabata. Le menu Options permet aussi de déplacer cet exercice.'}){
 const latest=useRef(null);
 latest.current={index,disabled,onStart,onMove,onEnd,onCancel};
 const responder=useRef(null);
 if(!responder.current)responder.current=PanResponder.create({
  onStartShouldSetPanResponder:()=>!latest.current.disabled,
  onMoveShouldSetPanResponder:()=>!latest.current.disabled,
  onPanResponderGrant:(event,gesture)=>latest.current.onStart(latest.current.index,gesture.x0,gesture.y0),
  onPanResponderMove:(event,gesture)=>latest.current.onMove(gesture.moveX,gesture.moveY),
  onPanResponderRelease:(event,gesture)=>latest.current.onEnd(gesture.moveX||gesture.x0,gesture.moveY||gesture.y0),
  onPanResponderTerminate:()=>latest.current.onCancel(),
  onPanResponderTerminationRequest:()=>false,
  onShouldBlockNativeResponder:()=>true,
 });
 return <View {...responder.current.panHandlers} accessible accessibilityRole="adjustable" accessibilityLabel={label} accessibilityHint={hint} accessibilityState={{disabled}} style={{width:44,minHeight:44,alignItems:'center',justifyContent:'center',gap:2,...(Platform.OS==='web'?{touchAction:'none',cursor:disabled?'default':'grab',userSelect:'none'}:{})}}>{children}</View>;
}
function TabataConfiguration({draft,catalogue,busy,onChange,onRemove,onDetail,onFormat,onEditExercises,routineScrollRef,routineScrollMetrics,onDragActive}){
 const {colors:c}=useUgerodTheme(),s=theme(c);
 const [menu,setMenu]=useState(null),[drag,setDrag]=useState(null),[manualMove,setManualMove]=useState(null);
 const configRef=useRef(null),blockLayouts=useRef({}),dragRef=useRef(null),dragTimer=useRef(null),latest=useRef(null);
 const preview=tabataPreview(draft),planned=Number(draft.planned_minutes)*60;
 const remaining=Math.max(0,planned-preview.duration);
 const validTime=Number.isFinite(planned)&&planned>0;
 const letter=i=>String.fromCharCode(65+i);
 // Local exercise identity colors; the brand theme and effort/rest semantics are unchanged.
 const cycleColors=[c.accent,c.secondaryAccent,'#365F91','#795080','#286F70','#886321','#9C4B50','#52647B'];
 const letterStyle=i=>({backgroundColor:cycleColors[i]??c.surfacePressed,color:i<8?c.textOnAccent:c.text});
 latest.current={draft,preview,busy,onEditExercises,onDragActive};
 function stopDrag(){
  if(dragTimer.current!==null){clearInterval(dragTimer.current);dragTimer.current=null;}
  const active=dragRef.current;dragRef.current=null;
  if(active)latest.current.onDragActive?.(false);
  setDrag(null);
 }
 useEffect(()=>()=>{if(dragTimer.current!==null)clearInterval(dragTimer.current);if(dragRef.current)latest.current.onDragActive?.(false);dragRef.current=null;},[]);
 useEffect(()=>{if(busy&&dragRef.current)stopDrag();},[busy]);
 function refreshDrag(){
  const d=dragRef.current;
  if(!d||d.originY===null)return;
  const offset=routineScrollMetrics?.current?.offset??d.startOffset;
  const y=d.y-d.originY+offset-d.startOffset;
  const target=tabataDropTarget(latest.current.preview.blocks,blockLayouts.current,d.index,y);
  setDrag({index:d.index,y,target,visible:true});
  return target;
 }
 function startDrag(index,x,y){
  if(busy||dragRef.current||!Number.isFinite(y))return;
  // Do not collapse an open menu during measurement: it would change block geometry.
  const metrics=routineScrollMetrics?.current;
  const d={index,x,y,originY:null,startOffset:metrics?.offset??0,viewportTop:null,moved:false,startY:y,startX:x,exercises:draft.exercises};
  dragRef.current=d;
  onDragActive?.(true);
  configRef.current?.measure((_,__,w,h,pageX,pageY)=>{
   if(dragRef.current!==d)return;
   d.originY=pageY;d.startOffset=routineScrollMetrics?.current?.offset??0;
   if(d.moved)refreshDrag();
  });
  const scrollView=routineScrollRef?.current;
  const native=scrollView?.getNativeScrollRef?.()??scrollView;
  native?.measure?.((_,__,w,h,pageX,pageY)=>{if(dragRef.current===d)d.viewportTop=pageY;});
  dragTimer.current=setInterval(()=>{
   if(dragRef.current!==d||!d.moved||d.viewportTop===null)return;
   const m=routineScrollMetrics?.current;
   if(!m)return;
   const delta=tabataDragScrollDelta(d.y,d.viewportTop,m.height);
   const max=Math.max(0,m.contentHeight-m.height);
   const next=Math.max(0,Math.min(max,m.offset+delta));
   if(delta&&next!==m.offset){scrollView?.scrollTo({y:next,animated:false});}
   refreshDrag();
  },32);
 }
 function moveDrag(x,y){
  const d=dragRef.current;
  if(!d||!Number.isFinite(y))return;
  d.x=x;d.y=y;
  if(Math.abs(y-d.startY)+Math.abs(x-d.startX)>6)d.moved=true;
  if(d.moved)refreshDrag();
 }
 function endDrag(x,y){
  const d=dragRef.current;
  if(!d)return;
  if(Number.isFinite(y)){d.x=x;d.y=y;}
  const current=latest.current;
  const target=d.moved?refreshDrag():null;
  if(target!=null&&!current.busy&&current.draft.exercises===d.exercises){
   const next=editTabataExercise(current.draft,d.index,'move',target);
   if(next!==current.draft.exercises){current.onEditExercises(next);setMenu(null);}
  }
  stopDrag();
 }
 function apply(index,action,value){if(busy)return;const next=editTabataExercise(draft,index,action,value);if(next!==draft.exercises)onEditExercises(next);setMenu(null);}
 function letterTile(i,large=false){
  const color=letterStyle(i);
  return <View style={{...(large?{flex:1,minWidth:0,height:30}:{width:24,height:24}),borderRadius:5,alignItems:'center',justifyContent:'center',backgroundColor:color.backgroundColor}}><Text style={{...s.label,fontSize:12,color:color.color}}>{letter(i)}</Text></View>;
 }
 function action(label,icon,fn,disabled=false,danger=false){
  return <Pressable key={label} accessibilityRole="button" disabled={busy||disabled} onPress={fn} style={({pressed})=>({...s.row,minHeight:44,paddingHorizontal:6,opacity:busy||disabled?0.35:pressed?0.65:1})}><Ionicons name={icon} size={19} color={danger?c.error:c.accent}/><Text style={{...s.label,flex:1,fontSize:13,color:danger?c.error:c.text}}>{label}</Text></Pressable>;
 }
 function exerciseRow(index,block,position){
  const e=draft.exercises[index],entry=catalogue?.find(row=>row.id===e.exercise_id),open=menu===index;
  const incompatible=e.interval_allowed===false;
  const needsSide=e.requires_side&&!e.execution_side_mode;
  const sideOptions=routineCatalogueSideChoices({id:e.exercise_id,movementSide:e.personal_exercise?.movement_side},'TIME',true);
  const hasSide=!sideOptions||sideOptions.some(v=>v!=='total');
  return <View key={index} style={{gap:5,paddingVertical:4}}>
   <View style={{...s.row,gap:7,minHeight:46,opacity:drag?.index===index?0.35:1}}>
    <TabataDragHandle index={index} label={'Déplacer '+(e.name||'l’exercice personnel')} disabled={busy||preview.blocks.length<2&&!preview.unassigned.length} onStart={startDrag} onMove={moveDrag} onEnd={endDrag} onCancel={stopDrag}>
     {block?letterTile(position):<Ionicons name="alert-circle-outline" size={23} color={c.error}/>}
     <Ionicons name="reorder-two-outline" size={17} color={c.textMuted}/>
    </TabataDragHandle>
    {e.exercise_id?<Pressable accessibilityRole="button" accessibilityLabel={'Fiche de '+e.name} onPress={()=>onDetail(e)} style={{...s.row,flex:1,minWidth:0,gap:8,minHeight:44}}>
      <ExerciseArtwork imagePath={entry?.imagePath} colors={c} size={40}/>
      <View style={{flex:1,minWidth:0}}><ExerciseName exercise={displayedExercise(e,catalogue)} fallback={e.name} bilingualPrimary="fr" style={{...s.label,fontSize:13}}/>
       <Text style={{...s.muted,color:incompatible?c.error:c.textSecondary}}>{incompatible?'Prescription à vérifier':block?block.passages[position]+' passage'+(block.passages[position]!==1?'s':'')+routineSideLabel(e):'Bloc à choisir'}</Text>
      </View>
     </Pressable>:<View style={{flex:1,minWidth:0}}><Text style={s.label}>{e.name||'Exercice personnel'}</Text><Text style={s.muted}>{block?block.passages[position]+' passages':'Bloc à choisir'}</Text></View>}
    <Pressable accessibilityRole="button" accessibilityLabel={'Options de '+(e.name||'l’exercice personnel')} accessibilityState={{expanded:open}} disabled={busy} onPress={()=>setMenu(open?null:index)} style={{width:44,minHeight:44,alignItems:'center',justifyContent:'center'}}><Ionicons name="ellipsis-vertical" size={20} color={c.text}/></Pressable>
   </View>
   {needsSide&&!open?<Pressable accessibilityRole="button" accessibilityLabel={'Choisir le côté de '+e.name} onPress={()=>setMenu(index)} disabled={busy} style={{...s.row,minHeight:44,marginLeft:48,gap:5}}><Ionicons name="alert-circle-outline" size={17} color={c.error}/><Text style={{...s.label,fontSize:12,color:c.error}}>Choisir le côté · obligatoire</Text></Pressable>:null}
   {open?<View style={{backgroundColor:c.surface,borderRadius:10,padding:10,gap:8}}>
    {!e.exercise_id&&!e.personal_exercise?<TextInput accessibilityLabel="Nom de l’exercice personnel" value={e.name} onChangeText={name=>onChange(index,{name})} placeholder="Nom de l’exercice" placeholderTextColor={c.textMuted} style={s.field} maxLength={200}/>:null}
    {incompatible?<Text accessibilityRole="alert" style={{...s.muted,color:c.error}}>Ce mouvement nécessite un format non chronométré.</Text>:null}
    {hasSide&&!incompatible?<RoutineExerciseDose exercise={e} mechanic="TABATA" draft={draft} index={index} busy={busy} onSeparate={()=>{const next=splitRoutineSideEntries(draft,index);if(next!==draft.exercises){onEditExercises(next);setMenu(null);setManualMove(null);}}} onChange={value=>onChange(index,value)}/>:null}
    <View style={{height:StyleSheet.hairlineWidth,backgroundColor:c.border}}/>
    <View style={{...s.row,gap:4}}>
     {e.exercise_id?<Pressable accessibilityRole="button" onPress={()=>onDetail(e)} style={{...s.row,flex:1,minHeight:44,gap:5}}><Ionicons name="information-circle-outline" size={18} color={c.accent}/><Text style={{...s.label,fontSize:12}}>Fiche exercice</Text></Pressable>:<View style={{flex:1}}/>}
     <IconButton icon="swap-horizontal-outline" label="Déplacer ou réordonner manuellement" disabled={busy} onPress={()=>setManualMove(manualMove===index?null:index)}/>
     <IconButton icon="copy-outline" label="Dupliquer l’exercice" disabled={busy||duplicateRoutineExercise(draft,index,nextSuggestedTabataBlock)===draft.exercises} onPress={()=>{onEditExercises(duplicateRoutineExercise(draft,index,nextSuggestedTabataBlock));setMenu(null);setManualMove(null);}}/>
     <IconButton icon="trash-outline" label="Retirer l’exercice" danger disabled={busy} onPress={()=>{setMenu(null);setManualMove(null);onRemove(index);}}/>
    </View>
    {manualMove===index?<View style={{gap:5}}>
     {preview.blocks.filter(target=>target.block!==block?.block).map(target=>action('Tabata '+target.block+(target.indices.length>=8?' (complet)':''),'swap-horizontal-outline',()=>{apply(index,'move',target.block);setManualMove(null);},target.indices.length>=8))}
     {block?<View style={s.row}><IconButton icon="arrow-up-outline" label="Monter dans le bloc" disabled={busy||position===0} onPress={()=>{apply(index,'order',-1);setManualMove(null);}}/><IconButton icon="arrow-down-outline" label="Descendre dans le bloc" disabled={busy||position===block.indices.length-1} onPress={()=>{apply(index,'order',1);setManualMove(null);}}/></View>:null}
    </View>:null}
    <Button title="Valider" compact primary disabled={busy||needsSide||incompatible} onPress={()=>{setMenu(null);setManualMove(null);}}/>
   </View>:null}
  </View>;
 }
 return <View ref={configRef} collapsable={false} style={{gap:12,position:'relative'}}>
  <View style={{...s.panel,padding:12,gap:10}}>
   <Pressable accessibilityRole="button" accessibilityLabel="Modifier le format Tabata" disabled={busy} onPress={onFormat} style={{...s.row,minHeight:48,gap:9}}>
    <Svg viewBox="0 0 140 76" width={94} height={48} accessible={false}>{Array.from({length:8},(_,i)=><ReactTabataMark key={i} index={i} colors={c}/>)}</Svg>
    <View style={{flex:1,minWidth:0}}><Text style={{...s.heading,fontSize:25,lineHeight:29}}>{preview.blocks.length} TABATA</Text><Text style={s.muted}>20 s effort · 10 s repos</Text></View><Ionicons name="create-outline" size={20} color={c.textSecondary}/>
   </Pressable>
   <View style={{height:StyleSheet.hairlineWidth,backgroundColor:c.border}}/>
   <View style={{...s.row,justifyContent:'space-between',gap:4}}>{[[preview.duration/60+' min','Durée'],[preview.blocks.length*8,'Cycles'],[draft.exercises.length,'Exercices']].map(([value,label])=><View key={label} style={{flex:1,alignItems:'center'}}><Text style={{...s.heading,fontSize:27,lineHeight:30}}>{value}</Text><Text style={s.muted}>{label}</Text></View>)}</View>
   {validTime?<><View style={{height:6,borderRadius:3,backgroundColor:c.border,overflow:'hidden'}}><View style={{height:6,width:Math.min(100,preview.duration/planned*100)+'%',backgroundColor:preview.duration>planned?c.error:c.accent,borderRadius:3}}/></View>
   <View style={{...s.row,justifyContent:'space-between',flexWrap:'wrap',gap:4}}><Text style={s.muted}>{preview.duration/60} / {planned/60} min</Text><Text style={{...s.muted,color:preview.duration>planned?c.error:c.textSecondary}}>{preview.duration>planned?(preview.duration-planned)/60+' min de dépassement':remaining/60+' min non utilisées'}</Text></View></>:null}
  </View>
  {preview.blocks.map(block=><View key={block.block} onLayout={event=>{blockLayouts.current[block.block]=event.nativeEvent.layout;}} style={{...s.panel,backgroundColor:drag?.target===block.block?c.accentSoft:c.surfaceElevated,borderColor:drag?.target===block.block?c.accent:c.border,padding:12,gap:8}}>
   <View style={s.row}><Text style={{...s.heading,fontSize:23,lineHeight:27,flex:1}}>TABATA {block.block}</Text><Text style={s.muted}>4 min · {block.indices.length}/8 positions</Text></View>
   {block.indices.map((index,position)=>exerciseRow(index,block,position))}
   {drag?.target===block.block?<View pointerEvents="none" style={{...s.row,position:'absolute',top:7,right:8,backgroundColor:c.surfaceElevated,borderColor:c.accent,borderWidth:1,borderStyle:'dashed',borderRadius:8,padding:6,zIndex:1}}><Ionicons name="arrow-down-outline" size={16} color={c.accent}/><Text style={s.muted}>Déposer dans ce Tabata</Text></View>:null}
   {block.indices.length?<><View style={{height:StyleSheet.hairlineWidth,backgroundColor:c.border}}/>
    <View accessibilityLabel={'Ordre : '+block.cycles.map(index=>letter(block.indices.indexOf(index))).join(' ')} style={{...s.row,gap:3}}>{block.cycles.map((index,cycle)=><View key={cycle} style={{flex:1,minWidth:0}}>{letterTile(block.indices.indexOf(index),true)}</View>)}</View>
    {block.indices.length>8?<Text style={{...s.muted,color:c.error}}>8 mouvements maximum dans un bloc de 8 cycles.</Text>:<Text style={{...s.muted,textAlign:'center'}}>{block.balanced?'Répartition équilibrée':'Répartition inégale des passages'}</Text>}
   </>:<Text style={{...s.muted,color:c.error}}>Ajoute ou déplace un exercice vers ce bloc.</Text>}
  </View>)}
  {preview.unassigned.length?<View style={s.panel}><Text style={{...s.label,color:c.error}}>Mouvements à affecter</Text>{preview.unassigned.map(index=>exerciseRow(index,null,0))}</View>:null}
  {drag?.visible?<View pointerEvents="none" style={{position:'absolute',left:8,right:8,top:drag.y-25,zIndex:99,elevation:8,backgroundColor:c.surfaceElevated,borderColor:c.accent,borderWidth:1,borderRadius:10,padding:10,...s.row,shadowColor:c.shadow,shadowOpacity:0.18,shadowRadius:8,shadowOffset:{width:0,height:3}}}><Ionicons name="reorder-two-outline" size={20} color={c.accent}/><Text numberOfLines={1} style={{...s.label,flex:1}}>{draft.exercises[drag.index]?.name||'Exercice personnel'}</Text>{drag.target!=null?<Text style={s.muted}>Tabata {drag.target}</Text>:null}</View>:null}
 </View>;
}
function ReactTabataMark({index,colors:c}){
 const x=7+index*16;
 return <><Rect x={x} y={10} width={10} height={33} rx={2} fill={c.secondaryAccent}/><Rect x={x} y={46} width={10} height={16} rx={2} fill={c.accent}/></>;
}

function SeriesSequence({draft,index,prescription}){
 const {colors:c}=useUgerodTheme(),s=theme(c);
 const [width,setWidth]=useState(0);
 if(!prescription.ready||prescription.needsSide)return <Text style={s.muted}>{prescription.needsSide?'Choisir le côté':'Prescription à définir'}</Text>;
 const count=prescription.sets,first=seriesVisualSet(draft,index,1);
 if(!first)return <Text style={s.muted}>Prescription à vérifier</Text>;
 const layout=seriesSequenceLayout(first,count,width);
 const render=({item:ordinal})=>{
  const visual=seriesVisualSet(draft,index,ordinal);if(!visual)return null;
  return <View style={{flexDirection:'row',gap:layout.gap,alignItems:'flex-end'}}>
    <View style={{gap:3,width:layout.workWidth}}>
     <Text style={{...s.muted,fontSize:10,textAlign:'center'}}>S{ordinal}</Text>
     <View style={{flexDirection:'row',gap:layout.gap,height:32}}>
      {visual.units.map((unit,j)=><View key={j} style={{flexDirection:'row',gap:layout.gap,flex:1,minWidth:0}}>
       <View style={{flex:1,minWidth:0,borderRadius:5,backgroundColor:unit.side==='right'?c.secondaryAccent:c.accent,alignItems:'center',justifyContent:'center',paddingHorizontal:2}}><Text style={{...s.label,fontSize:10,color:c.textOnAccent,textAlign:'center'}}>{seriesTileLabel(unit)}</Text></View>
       {j<visual.units.length-1&&unit.sideRest>0?<View style={{backgroundColor:c.surfacePressed,borderRadius:5,paddingHorizontal:3,alignItems:'center',justifyContent:'center'}}><Text style={{...s.muted,fontSize:10}}>{unit.sideRest} s</Text></View>:null}
      </View>)}
     </View>
    </View>
    {visual.rest>0?<View style={{width:layout.restWidth,height:32,backgroundColor:c.surfacePressed,borderRadius:5,alignItems:'center',justifyContent:'center'}}><Text style={{...s.muted,fontSize:10}}>{visual.rest} s</Text></View>:null}
   </View>;
 };
 return <View onLayout={event=>setWidth(event.nativeEvent.layout.width)}>
  {width>0?(layout.horizontal?<FlatList horizontal nestedScrollEnabled data={Array.from({length:count},(_,i)=>i+1)} keyExtractor={String} renderItem={render} initialNumToRender={5} showsHorizontalScrollIndicator style={{flexGrow:0}} contentContainerStyle={{gap:layout.gap,paddingBottom:3}} accessibilityLabel="Déroulement des séries et récupérations"/>:<View style={{flexDirection:'row',gap:layout.gap,alignItems:'flex-end'}}>{Array.from({length:count},(_,i)=><View key={i}>{render({item:i+1})}</View>)}</View>):null}
 </View>;
}

function SeriesRoutinePreview({draft,prescriptions,catalogue}){
 const {colors:c}=useUgerodTheme(),s=theme(c);
 const [expanded,setExpanded]=useState(true);
 return <View style={{...s.panel,padding:12,gap:10}}>
  <Pressable accessibilityRole="button" accessibilityState={{expanded}} onPress={()=>setExpanded(v=>!v)} style={{...s.row,minHeight:44,gap:8}}>
   <Ionicons name="list-outline" size={20} color={c.accent}/><Text style={{...s.label,flex:1}}>Aperçu de ta routine</Text><Ionicons name={expanded?'chevron-up':'chevron-down'} size={18} color={c.textSecondary}/>
  </Pressable>
  {expanded?<><View style={{height:StyleSheet.hairlineWidth,backgroundColor:c.border}}/>
   {draft.exercises.map((e,i)=><View key={i} style={{gap:5}}>
    {i>0?<View style={{height:StyleSheet.hairlineWidth,backgroundColor:c.border,marginBottom:4}}/>:null}
    <ExerciseName exercise={displayedExercise(e,catalogue)} fallback={e.name||'Exercice personnel'} bilingualPrimary="fr" prefix={(i+1)+'. '} style={{...s.label,fontSize:13}}/>
    <SeriesSequence draft={draft} index={i} prescription={prescriptions[i]}/>
   </View>)}
   <View style={{...s.row,justifyContent:'center',gap:12}}><View style={{...s.row,gap:4}}><View style={{width:10,height:10,borderRadius:2,backgroundColor:c.accent}}/><Text style={s.muted}>Travail</Text></View><View style={{...s.row,gap:4}}><View style={{width:10,height:10,borderRadius:2,backgroundColor:c.surfacePressed,borderWidth:1,borderColor:c.border}}/><Text style={s.muted}>Repos</Text></View></View>
  </>:null}
 </View>;
}

function IntervalConfiguration({draft,catalogue,busy,onChange,onRemove,onDetail,onFormat,onEditExercises,routineScrollRef,routineScrollMetrics,onDragActive}){
 const {colors:c}=useUgerodTheme(),s=theme(c);
 const [menu,setMenu]=useState(null),[manual,setManual]=useState(null),[drag,setDrag]=useState(null);
 const listRef=useRef(null),layouts=useRef({}),active=useRef(null),timer=useRef(null),latest=useRef(null);
 const circuit=draft.mechanic==='CIRCUIT';
 const series=draft.mechanic==='SETS_REPS',free=circuit||series;
 const f=series?seriesConfiguration(draft):circuit?circuitConfiguration(draft):intervalConfiguration(draft);
 const cycleColors=[c.accent,c.secondaryAccent,'#365F91','#795080','#286F70','#886321','#9C4B50','#52647B'];
 const cycleColor=i=>cycleColors[i%cycleColors.length];
 latest.current={draft,busy,onEditExercises,onDragActive};
 const fmt=n=>Number.isFinite(n)?Math.floor(n/60)+' min'+(n%60?' '+n%60+' s':''):'—';
 const over=f.valid&&f.seconds!==null&&f.seconds>f.planned,limit=routineTimeLimit(draft.planned_minutes);
 function stop(){
  if(timer.current!==null){clearInterval(timer.current);timer.current=null;}
  const old=active.current;active.current=null;
  if(old)latest.current.onDragActive?.(false);
  setDrag(null);
 }
 useEffect(()=>()=>{if(timer.current!==null)clearInterval(timer.current);if(active.current)latest.current.onDragActive?.(false);active.current=null;},[]);
 useEffect(()=>{if(busy&&active.current)stop();},[busy]);
 function refresh(){
  const d=active.current;if(!d||d.originY===null||!d.moved)return null;
  const y=d.y-d.originY+(routineScrollMetrics?.current?.offset??d.startOffset)-d.startOffset;
  const target=intervalDropTarget(layouts.current,latest.current.draft.exercises.length,y);
  setDrag({index:d.index,y,target});return target;
 }
 function start(index,x,y){
  if(busy||active.current||!Number.isFinite(y))return;
  const d={index,x,y,startX:x,startY:y,originY:null,startOffset:routineScrollMetrics?.current?.offset??0,viewportTop:null,moved:false,exercises:draft.exercises};
  active.current=d;onDragActive?.(true);
  listRef.current?.measure((_,__,w,h,pageX,pageY)=>{if(active.current!==d)return;d.originY=pageY;d.startOffset=routineScrollMetrics?.current?.offset??0;refresh();});
  const scroll=routineScrollRef?.current,native=scroll?.getNativeScrollRef?.()??scroll;
  native?.measure?.((_,__,w,h,pageX,pageY)=>{if(active.current===d)d.viewportTop=pageY;});
  timer.current=setInterval(()=>{
   if(active.current!==d||!d.moved||d.viewportTop===null)return;
   const m=routineScrollMetrics?.current;if(!m)return;
   const delta=tabataDragScrollDelta(d.y,d.viewportTop,m.height),next=Math.max(0,Math.min(Math.max(0,m.contentHeight-m.height),m.offset+delta));
   if(delta&&next!==m.offset)scroll?.scrollTo({y:next,animated:false});
   refresh();
  },32);
 }
 function moveDrag(x,y){
  const d=active.current;if(!d||!Number.isFinite(y))return;
  d.x=x;d.y=y;if(Math.abs(y-d.startY)+Math.abs(x-d.startX)>6)d.moved=true;
  refresh();
 }
 function end(x,y){
  const d=active.current;if(!d)return;
  if(Number.isFinite(y)){d.x=x;d.y=y;}
  const target=refresh(),current=latest.current;
  if(target!=null&&!current.busy&&current.draft.exercises===d.exercises){
   const next=reorderIntervalExercises(current.draft.exercises,d.index,target);
   if(next!==current.draft.exercises){current.onEditExercises(next);setMenu(null);setManual(null);}
  }
  stop();
 }
 function reorder(from,to){
  if(busy)return;const next=reorderIntervalExercises(draft.exercises,from,to);
  if(next!==draft.exercises){onEditExercises(next);setMenu(null);setManual(null);}
 }
 function close(){setMenu(null);setManual(null);}
 const chunks=circuit?Array.from({length:Math.ceil(f.tiles.length/5)},(_,i)=>f.tiles.slice(i*5,(i+1)*5)):Array.from({length:Math.ceil(f.count/8)},(_,i)=>draft.exercises.slice(i*8,(i+1)*8));
 return <View style={{gap:12}}>
  <View style={{...s.panel,padding:12,gap:10}}>
   <Pressable accessibilityRole="button" accessibilityLabel={series?'Modifier le format Séries & maintien':circuit?'Modifier le format Circuit':'Modifier le format Intervalles'} disabled={busy} onPress={onFormat} style={{...s.row,minHeight:48,gap:9}}>

    {series?<Svg viewBox="0 0 140 76" width={94} height={48} accessible={false}>{[0,1].flatMap(row=>[0,1,2].map(col=><Rect key={row+'-'+col} x={14+39*col} y={13+28*row} width={33} height={20} rx={5} fill={row===0&&col===0?c.secondaryAccent:c.accent} opacity={row===1?0.45:1}/>))}</Svg>:circuit?<Svg viewBox="0 0 140 76" width={94} height={48} accessible={false}><Path d="M56 13 H95 Q113 13 113 31 V45 M100 58 H45 Q27 58 27 40 V29" stroke={c.accent} strokeWidth={2.5} fill="none" strokeLinecap="round"/><Path d="M106 39 L113 46 L120 39 M20 36 L27 29 L34 36" stroke={c.accent} strokeWidth={2.5} fill="none" strokeLinecap="round" strokeLinejoin="round"/><Rect x={20} y={5} width={30} height={20} rx={5} fill={c.secondaryAccent}/><Rect x={98} y={49} width={30} height={20} rx={5} fill={c.accent}/><Rect x={56} y={49} width={30} height={20} rx={5} fill={c.accent} opacity={0.6}/></Svg>:<Svg viewBox="0 0 140 76" width={94} height={48} accessible={false}>{[0,1,2].map(i=><Rect key={'effort'+i} x={7+44*i} y={14} width={25} height={48} rx={4} fill={c.secondaryAccent}/>)}{[0,1,2].map(i=><Rect key={'rest'+i} x={35+44*i} y={42} width={13} height={20} rx={3} fill={c.accent}/>)}</Svg>}
    <View style={{flex:1,minWidth:0}}><Text style={{...s.heading,fontSize:25,lineHeight:29}}>{series?'SÉRIES & MAINTIEN':circuit?'CIRCUIT':'INTERVALLES'}</Text><Text style={s.muted}>{free?draft.planned_minutes+' min prévues':(f.valid?f.rounds:'—')+' tours · '+f.count+' positions'}</Text></View><Ionicons name="create-outline" size={20} color={c.textSecondary}/>
   </Pressable>
   <View style={{height:StyleSheet.hairlineWidth,backgroundColor:c.border}}/>
   <View style={{...s.row,justifyContent:'space-between',gap:4}}>{(series?[[draft.parameters?.default_sets||'—','Séries',c.text],[(draft.parameters?.default_reps||'—')+' / '+(draft.parameters?.default_duration_seconds||'—')+' s','Reps / maintien',c.text],[(draft.parameters?.default_set_rest_seconds??'—')+' s','Repos',c.text]]:circuit?[[f.valid?f.rounds:'—','Tours',c.text],[f.valid?f.rest+' s':'—','Récupération',c.text],[f.count,'Exercices',c.text]]:[[f.valid?f.work+' s':'—','Effort',c.secondaryAccent],[f.valid?f.rest+' s':'—','Repos',c.accent],[f.valid?f.rounds:'—','Tours',c.text]]).map(([value,label,color])=><View key={label} style={{flex:1,alignItems:'center'}}><Text style={{...s.heading,fontSize:27,lineHeight:30,color}}>{value}</Text><Text style={s.muted}>{label}</Text></View>)}</View>
   {!free?(f.valid&&f.planned>0?<><View style={{height:6,borderRadius:3,backgroundColor:c.border,overflow:'hidden'}}><View style={{height:6,width:Math.min(100,f.seconds/f.planned*100)+'%',backgroundColor:over?c.error:c.accent,borderRadius:3}}/></View>
    <View style={{...s.row,justifyContent:'space-between',flexWrap:'wrap',gap:4}}><Text style={s.muted}>{fmt(f.seconds)} / {fmt(f.planned)}</Text><Text style={{...s.muted,color:over?c.error:c.textSecondary}}>{over?fmt(f.seconds-f.planned)+' de dépassement':fmt(f.planned-f.seconds)+' disponibles'}</Text></View>
    {over&&f.seconds<=limit?<Text style={s.muted}>Dépassement dans la tolérance existante du format.</Text>:null}
    {f.seconds>limit?<Text style={{...s.muted,color:c.error}}>Ajuste les paramètres ou la composition pour respecter la durée.</Text>:null}
   </>:<Text style={s.muted}>Complète les paramètres du format.</Text>):null}
  </View>
  <View style={{...s.panel,backgroundColor:c.surfaceElevated,padding:12,gap:9}}>
   <View style={s.row}><Text style={{...s.heading,fontSize:23,lineHeight:27,flex:1}}>{series?'EXERCICES':'ENCHAÎNEMENT'}</Text><Text style={s.muted}>{series?f.count+' mouvements':'× '+(f.valid?f.rounds:'—')+' tours'}</Text></View>
   <View ref={listRef} collapsable={false} style={{position:'relative',gap:7}}>
    {draft.exercises.map((e,i)=>{
     const entry=catalogue?.find(row=>row.id===e.exercise_id),open=menu===i,needsSide=e.requires_side&&!e.execution_side_mode,incompatible=!free&&e.interval_allowed===false;
     const prescription=free?f.prescriptions[i]:null;
     const caption=free?prescription.caption:intervalExerciseCaption(e,f.valid?f.work:'—'),sideOptions=routineCatalogueSideChoices({id:e.exercise_id,movementSide:e.personal_exercise?.movement_side},'TIME',true);
     const hasSide=!sideOptions||sideOptions.some(v=>v!=='total');
     return <View key={i} onLayout={event=>{layouts.current[i]=event.nativeEvent.layout;}} style={{gap:6,paddingVertical:4,borderRadius:8,...(series&&i>0?{borderTopWidth:StyleSheet.hairlineWidth,borderColor:c.border,paddingTop:9}:{})}}>
      <View style={{...s.row,gap:7,minHeight:48,opacity:drag?.index===i?0.35:1,borderRadius:8,backgroundColor:drag?.target===i&&drag.index!==i?c.accentSoft:'transparent'}}>
       <TabataDragHandle index={i} label={'Réordonner '+(e.name||'l’exercice personnel')} hint="Glisse vers une autre position. Les options permettent aussi de réordonner." disabled={busy||f.count<2} onStart={start} onMove={moveDrag} onEnd={end} onCancel={stop}>{circuit?<View style={{minWidth:24,height:24,paddingHorizontal:3,borderRadius:5,backgroundColor:cycleColor(i),alignItems:'center',justifyContent:'center'}}><Text style={{...s.label,color:c.textOnAccent,fontSize:12}}>{circuitPositionLabel(i)}</Text></View>:<Text style={{...s.label,fontSize:12,color:c.textSecondary}}>{String(i+1).padStart(2,'0')}</Text>}<Ionicons name="reorder-two-outline" size={18} color={c.textMuted}/></TabataDragHandle>
       {series?<View style={{...s.row,flex:1,minWidth:0,gap:8}}>
        {e.exercise_id?<Pressable accessibilityRole="button" accessibilityLabel={'Fiche de '+e.name} onPress={()=>onDetail(e)} style={{minHeight:44,justifyContent:'center'}}><ExerciseArtwork imagePath={entry?.imagePath} colors={c} size={40}/></Pressable>:<ExerciseArtwork colors={c} size={40}/>}
        <View style={{flex:1,minWidth:0,gap:2}}>
         {e.exercise_id?<Pressable accessibilityRole="button" accessibilityLabel={'Fiche de '+e.name} onPress={()=>onDetail(e)}><ExerciseName exercise={displayedExercise(e,catalogue)} fallback={e.name} bilingualPrimary="fr" style={{...s.label,fontSize:13}}/></Pressable>:<Text style={s.label}>{e.name||'Exercice personnel · à nommer'}</Text>}
         <Pressable accessibilityRole="button" accessibilityLabel={'Modifier la prescription de '+(e.name||'l’exercice personnel')} disabled={busy} onPress={()=>{setMenu(open?null:i);setManual(null);}} hitSlop={4} style={{paddingVertical:3}}><Text style={{...s.label,fontSize:12,lineHeight:17,color:!prescription.ready||needsSide?c.error:c.text}}>{caption}{prescription.sets>1?' · repos '+routineSetRecoverySeconds(draft,i)+' s':''} <Ionicons name="create-outline" size={13} color={c.textSecondary}/></Text></Pressable>
        </View>
       </View>:e.exercise_id?<Pressable accessibilityRole="button" accessibilityLabel={'Fiche de '+e.name} onPress={()=>onDetail(e)} style={{...s.row,flex:1,minWidth:0,gap:8,minHeight:44}}><ExerciseArtwork imagePath={entry?.imagePath} colors={c} size={40}/><View style={{flex:1,minWidth:0,gap:2}}><ExerciseName exercise={displayedExercise(e,catalogue)} fallback={e.name} bilingualPrimary="fr" style={{...s.label,fontSize:13}}/>{free?null:!needsSide&&caption?<Text style={s.muted}>{caption}</Text>:null}{incompatible?<Text style={{...s.muted,color:c.error}}>Prescription à vérifier</Text>:null}</View></Pressable>:<View style={{flex:1,minWidth:0}}><Text style={s.label}>{e.name||'Exercice personnel · à nommer'}</Text>{!free&&caption?<Text style={s.muted}>{caption}</Text>:null}</View>}
       <Pressable accessibilityRole="button" accessibilityLabel={'Options de '+(e.name||'l’exercice personnel')} accessibilityState={{expanded:open}} disabled={busy} onPress={()=>{setMenu(open?null:i);setManual(null);}} style={{width:44,minHeight:44,alignItems:'center',justifyContent:'center'}}><Ionicons name="ellipsis-vertical" size={20} color={c.text}/></Pressable>
      </View>
      {circuit?<Pressable accessibilityRole="button" accessibilityLabel={'Modifier la prescription de '+(e.name||'l’exercice personnel')} disabled={busy} onPress={()=>{setMenu(open?null:i);setManual(null);}} style={{...s.row,minHeight:44,marginLeft:48,gap:5}}><Text style={{...s.label,fontSize:13,color:!prescription.ready||needsSide?c.error:c.text}}>{caption}{series&&prescription.sets>1?' · repos '+routineSetRecoverySeconds(draft,i)+' s':''}</Text><Ionicons name="create-outline" size={15} color={c.textSecondary}/></Pressable>:null}
      {!free&&needsSide&&!open?<Pressable accessibilityRole="button" accessibilityLabel={'Choisir le côté de '+e.name} disabled={busy} onPress={()=>{setMenu(i);setManual(null);}} style={{...s.row,minHeight:44,marginLeft:48,gap:4}}><Text style={{...s.label,color:c.error,fontSize:12}}>Choisir le côté · obligatoire</Text><Ionicons name="chevron-forward" size={15} color={c.error}/></Pressable>:null}
      {open?<View style={{backgroundColor:c.surface,borderRadius:10,padding:10,gap:8}}>
       {!e.exercise_id&&!e.personal_exercise?<TextInput accessibilityLabel="Nom de l’exercice personnel" value={e.name} onChangeText={name=>onChange(i,{name})} placeholder="Nom de l’exercice" placeholderTextColor={c.textMuted} style={s.field} maxLength={200}/>:null}
       {incompatible?<Text accessibilityRole="alert" style={{...s.muted,color:c.error}}>Ce mouvement nécessite un format non chronométré. Vérifie la fiche ou modifie le format.</Text>:null}
       {circuit&&circuitDefaultDose(e,draft.parameters)?<View style={{...s.row,justifyContent:'space-between',gap:6}}><Text style={{...s.muted,flex:1}}>{e.dose_inherited===true?'Prescription du format':'Prescription personnalisée'}</Text>{e.dose_inherited!==true?<Pressable accessibilityRole="button" disabled={busy} onPress={()=>onChange(i,{dose_inherited:true})} style={{minHeight:44,justifyContent:'center',maxWidth:'60%'}}><Text style={{...s.label,fontSize:12,color:c.accent}}>Revenir à la valeur par défaut</Text></Pressable>:null}</View>:null}
       {series&&setDefaultsAvailable(e,draft.parameters)?<View style={{...s.row,justifyContent:'space-between',gap:6}}><Text style={{...s.muted,flex:1}}>{e.set_inherited?.length?'Valeurs héritées ou personnalisées':'Prescription personnalisée'}</Text><Pressable accessibilityRole="button" disabled={busy} onPress={()=>onChange(i,{set_defaults_reset:true})} style={{minHeight:44,justifyContent:'center',maxWidth:'60%'}}><Text style={{...s.label,fontSize:12,color:c.accent}}>Revenir aux valeurs par défaut</Text></Pressable></View>:null}
       {(free||hasSide)&&!incompatible?<RoutineExerciseDose exercise={e} mechanic={draft.mechanic} draft={draft} index={i} busy={busy} onSeparate={()=>{const next=splitRoutineSideEntries(draft,i);if(next!==draft.exercises){onEditExercises(next);close();}}} onChange={value=>onChange(i,value)}/>:null}
       <View style={{height:StyleSheet.hairlineWidth,backgroundColor:c.border}}/>
       <View style={{...s.row,gap:4}}>
        {e.exercise_id?<Pressable accessibilityRole="button" onPress={()=>onDetail(e)} style={{...s.row,flex:1,minHeight:44,gap:5}}><Ionicons name="information-circle-outline" size={18} color={c.accent}/><Text style={{...s.label,fontSize:12}}>Fiche exercice</Text></Pressable>:<View style={{flex:1}}/>}
        <IconButton icon="swap-vertical-outline" label="Réordonner manuellement" disabled={busy} onPress={()=>setManual(manual===i?null:i)}/>
        <IconButton icon="copy-outline" label="Dupliquer l’exercice" disabled={busy} onPress={()=>{onEditExercises(duplicateRoutineExercise(draft,i,nextSuggestedTabataBlock));close();}}/>
        <IconButton icon="trash-outline" label="Retirer l’exercice" danger disabled={busy} onPress={()=>{close();onRemove(i);}}/>
       </View>
       {manual===i?<View style={s.row}><IconButton icon="arrow-up-outline" label="Monter" disabled={busy||i===0} onPress={()=>reorder(i,i-1)}/><IconButton icon="arrow-down-outline" label="Descendre" disabled={busy||i===f.count-1} onPress={()=>reorder(i,i+1)}/></View>:null}
       <Button title="Valider" compact primary disabled={busy||needsSide||incompatible||!e.name?.trim()||free&&!prescription.ready} onPress={close}/>
      </View>:null}
     </View>;
    })}
    {drag?<View pointerEvents="none" style={{position:'absolute',left:0,right:0,top:drag.y-24,zIndex:99,elevation:8,backgroundColor:c.surfaceElevated,borderColor:c.accent,borderWidth:1,borderRadius:10,padding:10,...s.row,shadowColor:c.shadow,shadowOpacity:0.18,shadowRadius:8,shadowOffset:{width:0,height:3}}}><Ionicons name="reorder-two-outline" size={20} color={c.accent}/><Text numberOfLines={1} style={{...s.label,flex:1}}>{draft.exercises[drag.index]?.name||'Exercice personnel'}</Text>{drag.target!=null?<Text style={s.muted}>Position {circuit?circuitPositionLabel(drag.target):drag.target+1}</Text>:null}</View>:null}
   </View>
   {!series&&f.valid&&f.count>0?<><View style={{height:StyleSheet.hairlineWidth,backgroundColor:c.border}}/>
    <View style={s.row}><Text style={{...s.muted,flex:1}}>{circuit?'Déroulement d’un tour':'Un tour · '+fmt(f.roundSeconds)}</Text><Ionicons name="repeat-outline" size={20} color={c.accent}/><Text style={s.label}>× {f.rounds}</Text></View>
    {circuit?chunks.map((chunk,row)=><View key={row} style={{flexDirection:'row',gap:4}}>{chunk.map(tile=><View key={tile.label} style={{flex:1,minWidth:0,minHeight:44,borderRadius:6,backgroundColor:tile.index===null?c.surfacePressed:cycleColor(tile.index),alignItems:'center',justifyContent:'center',paddingHorizontal:2,paddingVertical:4}}>{tile.index===null?<Ionicons name="timer-outline" size={15} color={c.textSecondary}/>:<Text style={{...s.label,fontSize:12,color:c.textOnAccent}}>{tile.label}</Text>}<Text style={{...s.muted,fontSize:10,color:tile.index===null?c.text:c.textOnAccent,textAlign:'center'}}>{tile.short}</Text></View>)}</View>):chunks.map((chunk,row)=><View key={row} style={{flexDirection:'row',gap:4}}>{chunk.map((_,i)=><View key={i} style={{flex:1,minWidth:0,alignItems:'center',gap:4}}><Text style={{...s.muted,fontSize:10}}>{row*8+i+1}</Text><View style={{flexDirection:'row',height:22,width:'100%',borderRadius:5,overflow:'hidden'}}><View style={{flex:f.work,backgroundColor:c.secondaryAccent}}/>{f.rest>0?<View style={{flex:f.rest,backgroundColor:c.accent}}/>:null}</View></View>)}</View>)}
    {circuit?<Text style={{...s.muted,textAlign:'center'}}>{f.rounds>1&&f.rest>0?'Récupération entre les tours uniquement':'Sans récupération entre les tours'}</Text>:<View style={{...s.row,justifyContent:'center',gap:14}}>{[[c.secondaryAccent,'Effort'],[c.accent,'Repos']].map(([color,label])=><View key={label} style={{...s.row,gap:4}}><View style={{width:9,height:9,borderRadius:2,backgroundColor:color}}/><Text style={s.muted}>{label}</Text></View>)}</View>}
   </>:null}
  </View>
  {series&&f.count>0?<SeriesRoutinePreview draft={draft} prescriptions={f.prescriptions} catalogue={catalogue}/>:null}
  {free?<View style={{...s.panel,padding:12,gap:5}}><View style={s.row}><Text style={{...s.label,flex:1}}>Temps chronométré</Text><Text style={{...s.heading,fontSize:23,color:f.seconds>limit?c.error:c.text}}>{fmt(f.seconds)}</Text></View><Text style={s.muted}>Hors répétitions, distances, comptages et transitions.</Text>{!f.complete?<Text style={s.muted}>Certaines prescriptions restent à définir.</Text>:null}{f.seconds>limit?<Text style={{...s.muted,color:c.error}}>Ajuste les prescriptions ou la durée prévue.</Text>:null}</View>:null}
 </View>;
}

function RoutineSuggestions({draft,rows,ownerId,catalogueReady,catalogueError,onOpen,onAdd,onRemove,onDetail,detailLoading,picked,onPick,busy}){
 const {colors:c}=useUgerodTheme(),s=theme(c);
 const {category}=draft;
 const [open,setOpen]=useState(true),[result,setResult]=useState(null),[attempt,setAttempt]=useState(0);
 useEffect(()=>{if(open&&!catalogueReady&&!catalogueError)void onOpen();},[open,catalogueReady,catalogueError,onOpen]);
 useEffect(()=>{
  if(!open||!ownerId||!catalogueReady||!rows.length)return;
  let active=true;
  readRoutineSuggestionContext(category,rows)
   .then(context=>{if(active)setResult({rows,category,ownerId,context,attempt});})
   .catch(()=>{if(active)setResult({rows,category,ownerId,attempt});});
  return ()=>{active=false;};
 },[open,ownerId,catalogueReady,rows,category,attempt]);
 const current=result?.rows===rows&&result.category===category&&result.ownerId===ownerId&&result.attempt===attempt?result:null;
 const loading=open&&!catalogueError&&(!catalogueReady||(rows.length>0&&ownerId&&!current));
 const budget=routineSuggestionBudget(draft);
 const suggestions=selectRoutineSuggestions({...draft,rows,context:current?.context});
 const selectedIds=new Set(draft.exercises.map(e=>e.exercise_id));
 const retained=current?.context&&!current.context.restricted?picked.filter(item=>selectedIds.has(item.row.id)&&rows.some(row=>row.id===item.row.id)):[];
 const visible=visibleRoutineSuggestions(retained,suggestions);
 return <View style={{...s.panel,padding:12,gap:8}}>
  <Pressable accessibilityRole="button" accessibilityLabel="Suggestions du coach" accessibilityState={{expanded:open}} disabled={busy} onPress={()=>setOpen(v=>!v)}
   style={{...s.row,minHeight:44}}>
   <Ionicons name="bulb-outline" size={23} color={c.secondaryAccent}/>
   <Text style={{...s.label,fontSize:17,flex:1}}>Suggestions du coach</Text>
   <Ionicons name={open?'chevron-up':'chevron-down'} size={18} color={c.textSecondary}/>
  </Pressable>
  {open?<View style={{gap:8}}>
   {loading?<ActivityIndicator accessibilityLabel="Chargement des suggestions" color={c.accent}/>:<>
    {suggestions.length?<Text style={s.muted}>{budget.estimated?'Sélection selon le temps estimé · prescriptions à définir':'Mouvements adaptés au temps disponible'}</Text>:null}
    {visible.map(({row,reason},index)=>{
     const selected=selectedIds.has(row.id);
     return <View key={row.id} style={{...s.row,paddingVertical:6,borderTopWidth:index?StyleSheet.hairlineWidth:0,borderTopColor:c.border}}>
      <Pressable accessibilityRole="button" accessibilityLabel={'Fiche de '+row.name} onPress={()=>onDetail({exercise_id:row.id})} disabled={detailLoading===row.id} style={{...s.row,flex:1,minWidth:0,minHeight:48,gap:9}}>
       <ExerciseArtwork imagePath={row.imagePath} colors={c} size={48}/>
       <View style={{flex:1,minWidth:0,gap:2}}><ExerciseName exercise={row} bilingualPrimary="fr" style={{...s.label,fontSize:13}}/><Text style={s.muted}>{row.area?.trim()||exerciseRegionLabel(row.bodyRegion)||'Zone non renseignée'}</Text></View>
       {detailLoading===row.id?<ActivityIndicator color={c.accent}/>:<Ionicons name="chevron-forward" size={15} color={c.textMuted}/>}
      </Pressable>
      <Pressable accessibilityRole="checkbox" accessibilityLabel={(selected?'Retirer ':'Ajouter ')+row.name} accessibilityState={{checked:selected,disabled:busy}} disabled={busy} onPress={()=>{if(selected)onRemove(row.id);else{onPick({row,reason});onAdd(row);}}} style={({pressed})=>({width:44,height:44,borderRadius:11,backgroundColor:selected?c.accent:c.surfacePressed,alignItems:'center',justifyContent:'center',opacity:busy||pressed?0.65:1})}><Ionicons name={selected?'checkmark':'add-outline'} size={21} color={selected?c.textOnAccent:c.text}/></Pressable>
     </View>;
    })}
    {!visible.length?<Text style={s.muted}>
     {current?.context?.restricted?'Choisis tes exercices dans le catalogue en tenant compte de tes précautions.'
      :catalogueError||current&&!current.context?'Suggestions indisponibles pour l’instant.'
      :!budget.slots?(budget.estimated?'Budget estimé atteint. Tu peux ajuster tes prescriptions.':'Temps disponible utilisé pour ce format.')
      :'Aucune autre suggestion compatible.'}
    </Text>:null}
    {catalogueError||current&&!current.context?<Button title="Réessayer" compact onPress={()=>{if(catalogueError)void onOpen();else setAttempt(n=>n+1);}}/>:null}
   </>}
  </View>:null}
 </View>;
}

function TabataBlockSelector({allowedTabatas,selectedTabata,busy,onChange}){
 const {colors:c}=useUgerodTheme(),s=theme(c);
 const [width,setWidth]=useState(0),scroll=useRef(null);
 const gap=7,count=allowedTabatas.length;
 const cardWidth=width>0?(count<=3?Math.max(1,(width-gap*(count-1))/Math.max(1,count)):Math.min(140,Math.max(96,(width-2*gap)/2.65))):110;
 const scrollable=count*cardWidth+Math.max(0,count-1)*gap>width+1;
 useEffect(()=>{
  if(!width||selectedTabata==null||!scrollable)return;
  const index=allowedTabatas.indexOf(selectedTabata);
  if(index<0)return;
  const frame=requestAnimationFrame(()=>scroll.current?.scrollTo({x:Math.max(0,Math.min(index*(cardWidth+gap)-(width-cardWidth)/2,count*cardWidth+(count-1)*gap-width)),animated:false}));
  return()=>cancelAnimationFrame(frame);
 },[width,cardWidth,count,selectedTabata,scrollable]);
 if(!count)return <Text style={s.muted}>Un Tabata nécessite au moins 4 minutes. Modifie la durée pour le choisir.</Text>;
 return <View style={{gap:4}} onLayout={event=>setWidth(event.nativeEvent.layout.width)}>
  <ScrollView ref={scroll} horizontal nestedScrollEnabled keyboardShouldPersistTaps="handled" showsHorizontalScrollIndicator={scrollable} accessibilityLabel="Nombre de Tabata" contentContainerStyle={{gap,alignItems:'stretch',paddingBottom:scrollable?5:0}} style={{flexGrow:0}}>
  {allowedTabatas.map(blocks=>{
   const selected=selectedTabata===blocks;
   return <Pressable key={blocks} accessibilityRole="radio" accessibilityLabel={blocks+' bloc'+(blocks>1?'s':'')+', '+blocks*4+' minutes, '+blocks*8+' cycles'} accessibilityState={{selected,disabled:busy}} disabled={busy} onPress={()=>{onChange(blocks);}}
    style={({pressed})=>({width:cardWidth,flexShrink:0,minWidth:0,borderRadius:12,borderWidth:1,borderColor:selected?c.secondaryAccent:c.border,backgroundColor:selected?c.surfacePressed:c.surface,padding:7,alignItems:'center',gap:6,opacity:busy||pressed?0.65:1})}>
    <Text style={s.label}>{blocks} bloc{blocks>1?'s':''}</Text>
    <View style={{flexDirection:'row',gap:2,alignItems:'center',width:'100%',justifyContent:'center',maxWidth:100}}>{Array.from({length:blocks},(_,i)=><View key={i} style={{flex:1,maxWidth:12,height:24,gap:2}}>
     <View style={{flex:2,borderRadius:2,backgroundColor:c.accent}}/><View style={{flex:1,borderRadius:2,backgroundColor:c.borderStrong}}/>
    </View>)}</View>
    <View style={{flexDirection:'row',alignItems:'baseline',gap:3}}><Text style={{...s.heading,fontSize:32,lineHeight:35}}>{blocks*4}</Text><Text style={s.muted}>min</Text></View>
    <Text style={s.muted}>{blocks*8} cycles</Text>
    <Ionicons name={selected?'checkmark-circle':'ellipse-outline'} size={19} color={selected?c.secondaryAccent:c.borderStrong} accessible={false}/>
   </Pressable>;
  })}
  </ScrollView>
  {scrollable?<View style={{...s.row,justifyContent:'center',gap:4}}><Ionicons name="swap-horizontal-outline" size={14} color={c.textMuted}/><Text style={s.muted}>Fais défiler pour voir les autres durées</Text></View>:null}
 </View>;
}


 // Read-only summary: the letters refer to occurrence indices, not catalogue IDs.
function RoutineFinalSummary({draft,catalogue,busy,open}){
 const {colors:c}=useUgerodTheme(),s=theme(c);
 const {mode:nameMode}=useExerciseNamePreference();
 const [editingSummary,setEditingSummary]=useState(false),[visibleRounds,setVisibleRounds]=useState(6);
 const p=draft.parameters??{},exercises=draft.exercises??[],count=exercises.length,fixed=isBlockTabata(draft),series=draft.mechanic==='SETS_REPS';
 const colors=[c.accent,c.secondaryAccent,'#365F91','#795080','#286F70','#886321','#9C4B50','#52647B'];
 const letterColor=i=>colors[i%colors.length];
 const letterText=i=>i%colors.length===1?'#171A15':'#FFFFFF';
 const tile=(i,key,flex=false,label=circuitPositionLabel(i))=><View key={key} style={{...(flex?{flex:1,minWidth:22}:{width:32}),height:31,borderRadius:6,backgroundColor:letterColor(i),alignItems:'center',justifyContent:'center',paddingHorizontal:1}}><Text numberOfLines={1} adjustsFontSizeToFit style={{...s.label,fontSize:11,color:letterText(i)}}>{label}</Text></View>;
 const rounds=Number(p.rounds)||0,sets=exercises.reduce((total,e)=>total+(Number(e.sets)||0),0);
 const metric=[['time-outline',draft.planned_minutes||'—','min prévues'],[series?'layers-outline':'repeat-outline',fixed?Number(p.blocks)||0:series?sets:rounds,fixed?'blocs':series?'séries':'tours'],['barbell-outline',count,'exercices']];
 const work=draft.mechanic==='TABATA'?20:Number(p.work_seconds)||0,rest=draft.mechanic==='TABATA'?10:Number(p.rest_seconds)||0;
 const interval=isIntervalRoutine(draft.mechanic);
 const roundRows=Array.from({length:Math.min(visibleRounds,rounds)},(_,i)=>i);
 const seriesCounts=[...new Set(exercises.map(e=>Number(e.sets)))],recoveries=[...new Set(exercises.map((_,i)=>routineSetRecoverySeconds(draft,i)))];
 const seriesCommon=seriesCounts.length===1,restCommon=recoveries.length===1;
 const blocks=fixed?tabataPreview(draft).blocks:[];
 const chip=(icon,value,label,effort)=><View style={{flex:1,minWidth:0,backgroundColor:effort?c.secondaryAccentSoft:c.accentSoft,borderRadius:10,paddingVertical:9,paddingHorizontal:5,alignItems:'center',justifyContent:'center',gap:2}}><View style={{...s.row,gap:4}}><Ionicons name={icon} size={16} color={effort?c.secondaryAccent:c.accent}/><Text style={{...s.label,fontSize:14,flexShrink:1}}>{value}</Text></View>{label?<Text style={{...s.muted,textAlign:'center',fontSize:11}}>{label}</Text>:null}</View>;
 const restLine=(seconds,key)=><View key={key} style={{...s.row,gap:6,marginLeft:43}}><View style={{flex:1,height:StyleSheet.hairlineWidth,backgroundColor:c.border}}/><Text style={{...s.muted,fontSize:11}}>{seconds} s</Text><View style={{flex:1,height:StyleSheet.hairlineWidth,backgroundColor:c.border}}/></View>;
 // Each full row shares available space. More than eight entries use a wrapping sequence.
 const previewRow=(label,indices,key)=><View key={key} style={{...s.row,gap:5}}><Text style={{...s.muted,width:38,fontSize:11}}>{label}</Text><View style={{flex:1,minWidth:0,flexDirection:'row',flexWrap:'wrap',gap:4}}>{indices.map((i,j)=>tile(i,j,true))}</View></View>;
 const conciseSide=e=>{
  if(e.execution_side_mode==='split_interval')return Math.floor(work/2)+' s gauche · '+Math.ceil(work/2)+' s droite';
  if(e.execution_side_mode==='alternate_sets')return 'Un côté par passage';
  if(e.execution_side_mode==='single_side')return e.execution_side==='left'?'Gauche uniquement':'Droite uniquement';
  if(e.execution_side_mode==='alternating')return 'Alterné'+(interval?'':e.reps_semantics==='per_side'?(e.exercise_id==='EX588'?' · par jambe':' · par côté'):' · total');
  return '';
 };
 const prescription=(e,i)=>{
  if(interval)return work+' s';
  const unit=routineDoseUnit(e),field={duration:['duration_seconds','s'],distance:['distance_meters','m'],count:['execution_target_count',e.count_unit??''],reps:['reps','reps']}[unit];
  if(!e[field[0]])return '—';
  return e[field[0]]+' '+field[1]+(e.execution_side_mode==='successive'?(unit==='count'?' / bras':' / côté'):'');
 };
 return <View style={{borderRadius:18,borderWidth:1,borderColor:c.border,backgroundColor:c.background,overflow:'hidden'}}>
  <View style={{backgroundColor:c.surface,paddingHorizontal:12,paddingTop:6,paddingBottom:16,gap:8}}>
   <View style={s.row}><Text style={{...s.eyebrow,flex:1,color:c.secondaryAccent}}>{ROUTINE_CATEGORIES[draft.category]?.toUpperCase()}</Text><Pressable accessibilityRole="button" accessibilityState={{expanded:editingSummary}} disabled={busy} onPress={()=>setEditingSummary(v=>!v)} style={{...s.row,minHeight:44,gap:5}}><Ionicons name="create-outline" size={17} color={c.accent}/><Text style={{...s.label,color:c.text}}>Modifier</Text></Pressable></View>
   {editingSummary?<View style={{backgroundColor:c.background,borderRadius:10,paddingHorizontal:10}}>{['Catégorie','Durée','Format','Exercices','Prescriptions'].map((label,i)=><Pressable key={label} accessibilityRole="button" disabled={busy} onPress={()=>{setEditingSummary(false);open(i);}} style={{...s.row,minHeight:44}}><Text style={{...s.label,flex:1}}>{label}</Text><Ionicons name="chevron-forward" size={16} color={c.textSecondary}/></Pressable>)}</View>:null}
   <View style={{flexDirection:'row',alignItems:'center'}}>{metric.map(([icon,value,label],i)=><View key={label} style={{flex:1,minWidth:0,alignItems:'center',borderLeftWidth:i?StyleSheet.hairlineWidth:0,borderLeftColor:c.border,paddingHorizontal:2,gap:2}}><Ionicons name={icon} size={19} color={c.secondaryAccent}/><Text style={{...s.heading,fontSize:29,lineHeight:31}} adjustsFontSizeToFit numberOfLines={1}>{value}</Text><Text style={{...s.muted,fontSize:11,textAlign:'center'}}>{label}</Text></View>)}</View>
  </View>
  <View style={{padding:12,gap:14}}>
   <View style={{...s.row,gap:10}}><MechanicSignature mechanic={draft.mechanic} colors={c} compact/><View style={{flex:1,minWidth:0,gap:4}}><Text style={{...s.label,fontSize:17,lineHeight:22}}>{fixed?'TABATA':draft.mechanic==='HIIT'?'INTERVALLES':series?'SÉRIES & MAINTIEN':ROUTINE_MECHANICS[draft.mechanic]?.toUpperCase()}</Text><View style={{width:25,height:3,borderRadius:2,backgroundColor:c.secondaryAccent}}/></View></View>
   <View style={{flexDirection:'row',gap:8}}>{series?<>{chip('layers-outline',seriesCommon?seriesCounts[0]+' séries / exo':'Séries variables','',true)}{chip('hourglass-outline',restCommon?recoveries[0]+' s':'Repos variable','Repos entre séries',false)}</>:interval?<>{chip('timer-outline',work+' s','Effort',true)}{chip('hourglass-outline',rest+' s','Repos',false)}</>:<>{chip('repeat-outline',rounds+' tours','',true)}{chip('hourglass-outline',rest+' s','Entre les tours',false)}</>}</View>
   {fixed?<View style={{gap:10}}>{tabataPreview(draft).blocks.map(b=><View key={b.block} style={{backgroundColor:c.surface,borderRadius:12,padding:9,gap:8}}><View style={{...s.row,justifyContent:'space-between',flexWrap:'wrap',gap:3}}><Text style={s.label}>Tabata {b.block}</Text><Text style={s.muted}>4 min · 8 cycles</Text></View><View style={{flexDirection:'row',gap:3}}>{b.cycles.map((i,j)=><View key={j} style={{flex:1,minWidth:0,gap:3}}><View style={{height:31,borderRadius:5,backgroundColor:letterColor(i),alignItems:'center',justifyContent:'center'}}><Text adjustsFontSizeToFit numberOfLines={1} style={{...s.label,fontSize:11,color:letterText(i)}}>{circuitPositionLabel(i)}</Text></View><View style={{height:10,borderRadius:3,backgroundColor:c.border}}/></View>)}</View></View>)}</View>:series?<View style={{gap:7}}>{exercises.map((e,i)=><View key={i} style={{...s.row,gap:5}}>{tile(i,'letter')}<View style={{flex:1,minWidth:0,flexDirection:'row',flexWrap:'wrap',gap:4}}>{Array.from({length:Math.min(6,Number(e.sets)||0)},(_,j)=>tile(i,j,true,'S'+(j+1)))}{Number(e.sets)>6?<Text style={s.muted}>+ {Number(e.sets)-6}</Text>:null}</View></View>)}</View>:<View style={{gap:6}}>{roundRows.map(i=><View key={i} style={{gap:5}}>{previewRow('Tour '+(i+1),exercises.map((_,j)=>j),i)}{!interval&&rest>0&&i<rounds-1?restLine(rest,'rest'):null}</View>)}{rounds>visibleRounds?<Pressable accessibilityRole="button" onPress={()=>setVisibleRounds(v=>Math.min(rounds,v+6))} style={{minHeight:44,alignItems:'center',justifyContent:'center'}}><Text style={s.label}>Voir les {rounds-visibleRounds} tours restants</Text></Pressable>:null}</View>}
   <View style={{height:StyleSheet.hairlineWidth,backgroundColor:c.border}}/>
   <Text style={{...s.label,fontSize:15}}>Mes exercices</Text>
   <View style={{gap:0}}>{exercises.map((e,i)=>{
    const primary=e.personal_exercise?e.name:resolveExerciseNames(displayedExercise(e,catalogue),nameMode==='bilingual'?'fr':nameMode,{fallback:e.name||'Exercice à nommer'}).primary;
    const block=fixed?blocks.find(b=>b.block===Number(e.tabata_block??1)):null;
    const passages=block?.cycles.filter(index=>index===i).length??0;
    const meta=[series?Number(e.sets)+(Number(e.sets)===1?' série':' séries')+(Number(e.sets)>1?' · '+routineSetRecoverySeconds(draft,i)+' s repos':''):fixed?'Tabata '+(e.tabata_block??1)+' · '+passages+' passages':null,conciseSide(e),!interval&&e.execution_side_mode==='successive'&&Number(e.rest_between_sides_seconds)>0?e.rest_between_sides_seconds+' s entre côtés':null].filter(Boolean).join(' · ');
    return <View key={i} accessible accessibilityLabel={primary+' · '+doseText(e,draft,i)} style={{...s.row,gap:8,paddingVertical:10,borderTopWidth:i?StyleSheet.hairlineWidth:0,borderTopColor:c.border}}>{tile(i,'label')}<View style={{flex:1,minWidth:0,gap:3}}><Text style={s.label}>{primary}</Text>{meta?<Text style={s.muted}>{meta}</Text>:null}</View><Text style={{...s.label,textAlign:'right',maxWidth:'30%',flexShrink:1}}>{prescription(e,i)}</Text></View>;
   })}</View>
  </View>
 </View>;
}
function RoutineFinalization({draft,catalogue,busy,patch,open,complete,creating,goal,setGoal,engaged,setEngaged,issue,finalIssue,editing}){
 const {colors:c}=useUgerodTheme(),s=theme(c);
 const [weekly,setWeekly]=useState(()=>draft.recurrence_days.length>0);
 const lastDays=useRef(draft.recurrence_days);
 function mode(value){if(value===weekly)return;if(value){patch({recurrence_days:lastDays.current});}else{lastDays.current=draft.recurrence_days;patch({recurrence_days:[]});}setWeekly(value);}
 function toggleDay(day){const days=draft.recurrence_days.includes(day)?draft.recurrence_days.filter(d=>d!==day):[...draft.recurrence_days,day];lastDays.current=days;patch({recurrence_days:days});}
 return <View style={{gap:18}}>
  <View style={{gap:5}}><Text style={s.muted}>Nom de ta routine</Text><TextInput accessibilityLabel="Nom de la routine" editable={!busy} value={draft.name} onChangeText={name=>patch({name})} placeholder="Ex. Mobilité du matin" maxLength={120} placeholderTextColor={c.textMuted} style={s.field}/></View>
  <RoutineFinalSummary draft={draft} catalogue={catalogue} busy={busy} open={open}/>
  <View style={{gap:10}}><View style={s.row}><Ionicons name="calendar-outline" size={23} color={c.secondaryAccent}/><Text style={{...s.label,fontSize:17}}>Ma programmation</Text></View>
   <View style={{flexDirection:'row',gap:4,padding:4,borderRadius:13,backgroundColor:c.surface}}>{[[false,'À la demande'],[true,'Chaque semaine']].map(([value,label])=><Pressable key={label} accessibilityRole="tab" accessibilityState={{selected:weekly===value}} disabled={busy} onPress={()=>mode(value)} style={{flex:1,minWidth:0,minHeight:44,flexDirection:'row',justifyContent:'center',alignItems:'center',gap:4,paddingHorizontal:3,borderRadius:10,borderWidth:1,borderColor:weekly===value?c.border:'transparent',backgroundColor:weekly===value?c.background:c.surface}}>{weekly===value?<Ionicons name="checkmark" size={15} color={c.accent}/>:null}<Text style={{...s.label,fontSize:12,flexShrink:1,color:weekly===value?c.text:c.textSecondary}}>{label}</Text></Pressable>)}</View>
   {weekly?<><DayStrip days={draft.recurrence_days} onChange={busy?undefined:toggleDay}/>{!draft.recurrence_days.length?<Text style={s.muted}>Choisis au moins un jour.</Text>:null}</>:null}
  </View>
  <View style={{height:StyleSheet.hairlineWidth,backgroundColor:c.border}}/>
  {creating?<View style={{gap:10}}><View style={s.row}><Ionicons name="flag-outline" color={c.secondaryAccent} size={23}/><View style={{flex:1}}><Text style={{...s.label,fontSize:17}}>Mon engagement</Text><Text style={s.muted}>Facultatif</Text></View><Pressable accessibilityRole="switch" accessibilityLabel="Définir un engagement hebdomadaire" accessibilityState={{checked:engaged,disabled:busy}} disabled={busy} onPress={()=>setEngaged(v=>!v)} style={{width:48,height:44,justifyContent:'center'}}><View style={{height:26,borderRadius:13,padding:4,flexDirection:'row',alignItems:'center',justifyContent:engaged?'flex-end':'flex-start',backgroundColor:engaged?c.accent:c.border}}><View style={{width:18,height:18,borderRadius:9,backgroundColor:'#FFFFFF'}}/></View></Pressable></View>
   {engaged?<View style={{gap:6}}><View style={{...s.row,borderWidth:1,borderColor:c.border,borderRadius:12,padding:8,backgroundColor:c.background}}><IconButton icon="remove" label="Diminuer l’objectif" disabled={busy||goal<=1} onPress={()=>setGoal(g=>Math.max(1,g-1))}/><View style={{flex:1,alignItems:'center'}}><Text style={{...s.heading,color:c.secondaryAccent}}>{goal}</Text><Text style={s.muted}>jours par semaine</Text></View><IconButton icon="add" label="Augmenter l’objectif" disabled={busy||goal>=7} onPress={()=>setGoal(g=>Math.min(7,g+1))}/></View><Text style={s.muted}>Sur cet appareil uniquement.</Text></View>:null}</View>:<View style={s.row}><Ionicons name="flag-outline" color={c.secondaryAccent} size={23}/><View style={{flex:1}}><Text style={{...s.label,fontSize:17}}>Mon engagement</Text><Text style={s.muted}>Modifiable depuis la fiche de ta routine.</Text></View></View>}
  {finalIssue&&draft.name.trim()&&finalIssue!==issue?<Text accessibilityRole="alert" style={{...s.muted,color:c.error}}>{finalIssue}</Text>:null}
  <Pressable accessibilityRole="button" disabled={busy||!draft.name.trim()||(weekly&&!draft.recurrence_days.length)} onPress={complete} style={({pressed})=>({minHeight:44,paddingHorizontal:13,paddingVertical:10,alignItems:'center',justifyContent:'center',flexDirection:'row',gap:7,borderRadius:9,borderWidth:1,borderColor:c.accent,backgroundColor:c.background,opacity:busy||!draft.name.trim()||(weekly&&!draft.recurrence_days.length)?0.5:pressed?0.75:1})}><Ionicons name={editing&&!creating?'checkmark-outline':'add-outline'} size={19} color={c.secondaryAccent}/><Text style={s.label}>{editing&&!creating?'Enregistrer la routine':'Créer ma routine'}</Text></Pressable>
 </View>;
}

export function RoutineEditor({draft,busy,patch,changeExercise,move,addPersonal,openCatalogue,closeCatalogue,save,catalogue,onReveal,editing=false,creating=!editing,editorBackRef,
 suggestionRows,suggestionOwner,suggestionCatalogueReady,suggestionCatalogueError,onOpenSuggestions,onAddSuggestion,routineScrollRef,routineScrollMetrics,onTabataDragActive,
}){
 const {colors:c}=useUgerodTheme(),s=theme(c);
 const [nav,setNav]=useState(()=>initialRoutineEditorState(editing));
 const [expanded,setExpanded]=useState(null),[issue,setIssue]=useState('');
 const [formatInfo,setFormatInfo]=useState(false);
 const [engaged,setEngaged]=useState(false),[goal,setGoal]=useState(3);
 const [coachPicked,setCoachPicked]=useState([]),[selectionOpen,setSelectionOpen]=useState(false);
 const [detail,setDetail]=useState(null),[detailLoading,setDetailLoading]=useState(null);
 const detailRequest=useRef(0);
 const {isDark}=useUgerodTheme();
 const layouts=useRef({}),pending=useRef(null),activeRef=useRef(nav.active);
 const interval=isIntervalRoutine(draft.mechanic),count=draft.exercises.length,p=draft.parameters??{};
 const previousCount=useRef(count);
 useEffect(()=>{if(count>previousCount.current){if(!draft.exercises[count-1]?.exercise_id)setExpanded(count-1);setIssue('');}previousCount.current=count;},[count]);
 const shownMechanic=draft.mechanic||'SETS_REPS',fixed=isBlockTabata(draft),allowedTabatas=availableTabataBlocks(draft.planned_minutes);
 const legacyTabata=draft.original_mechanic==='TABATA'&&!fixed&&Number(p.rounds)>0;
 const duration=fixed?Number(p.blocks)*240:interval?Number(p.rounds)*count*(draft.mechanic==='TABATA'?30:Number(p.work_seconds)+Number(p.rest_seconds)):0;
 activeRef.current=nav.active;
 function scrollTo(index){if(pending.current!==index||activeRef.current!==index||layouts.current[index]==null)return;pending.current=null;onReveal?.(layouts.current[index]);}
 useEffect(()=>{if(pending.current!==nav.active)return;const frame=requestAnimationFrame(()=>scrollTo(nav.active));return()=>cancelAnimationFrame(frame);},[nav.active,nav.revealed]);
 function layout(index,event){layouts.current[index]=event.nativeEvent.layout.y;if(pending.current===index&&activeRef.current===index)scrollTo(index);}
 function open(index){if(busy||index===nav.active)return;detailRequest.current+=1;setDetailLoading(null);setDetail(null);Keyboard.dismiss();setIssue('');setExpanded(null);closeCatalogue();if(nav.active===5||index===5)delete layouts.current[index];pending.current=index;setNav(old=>openRoutineEditorSection(old,index));}
 function proceed(candidate=draft){if(busy)return;const message=routineEditorIssue(candidate,nav.active);if(message){setIssue(message);return;}Keyboard.dismiss();setIssue('');if(nav.active===4&&!candidate.name.trim())patch({name:ROUTINE_CATEGORIES[candidate.category]+' — '+(candidate.mechanic==='SETS_REPS'?'Séries & maintien':ROUTINE_MECHANICS[candidate.mechanic])});setExpanded(nav.active===3?0:null);closeCatalogue();pending.current=Math.min(ROUTINE_EDITOR_SECTIONS.length-1,nav.active+1);if(pending.current===5)delete layouts.current[5];setNav(advanceRoutineEditor);}
 function selectCategory(category){if(busy)return;patch({category,...(!draft.planned_minutes?{planned_minutes:'15'}:{})});proceed({...draft,category});}
 function selectMechanic(mechanic){if(busy)return;setFormatInfo(false);patch({mechanic});setIssue('');}
 function confirmMechanic(){
  if(shownMechanic==='TABATA'&&!legacyTabata&&!allowedTabatas.includes(Number(p.blocks))){setIssue('Choisis un nombre de Tabata disponible.');return;}
  const updates={mechanic:shownMechanic};
  patch(updates);
  proceed({...draft,...updates});
 }
 useEffect(()=>{if(!editorBackRef)return;editorBackRef.current=()=>{if(detail){setDetail(null);return true;}if(nav.active===0)return false;open(nav.active-1);return true;};return()=>{editorBackRef.current=null;};},[nav.active,nav.revealed,busy,detail]);
 useEffect(()=>()=>{detailRequest.current+=1;},[]);
 async function openDetail(e){if(!e.exercise_id)return;const request=++detailRequest.current;setDetailLoading(e.exercise_id);setIssue('');try{const exercise=(catalogue??[]).find(x=>x.id===e.exercise_id)??await getRoutineExerciseById(e.exercise_id);if(request!==detailRequest.current)return;if(!exercise)throw new Error('Fiche exercice indisponible.');setDetail(exercise);}catch(error){if(request===detailRequest.current)setIssue(error.message||'Fiche exercice indisponible.');}finally{if(request===detailRequest.current)setDetailLoading(null);}}
 function openPersonal(){setIssue('');addPersonal();}
 function remove(i){patch({exercises:draft.exercises.filter((_,j)=>i!==j)});setExpanded(null);setIssue('');}
 function reorder(i,delta){move(i,delta);setExpanded(open=>open===i?i+delta:open===i+delta?i:open);}
 function complete(){const message=routineEditorIssue(draft,5);if(message){setIssue(message);return;}Keyboard.dismiss();setIssue('');save(creating&&engaged?goal:null);}
 const titles=['Quel type de routine ?','Combien de temps ?','Choisis ton format','Choisis tes exercices','Configure tes exercices','Finalise ta routine'];
 const shortTitles=['Type de routine','Durée','Format de la routine','Exercices','Configuration','Finalisation'];
 const summaries=[ROUTINE_CATEGORIES[draft.category]??'À choisir',draft.planned_minutes?draft.planned_minutes+' min':'À définir',fixed?'Tabata '+p.blocks:ROUTINE_MECHANICS[draft.mechanic]??'À choisir',count+' exercice'+(count===1?'':'s'),routineEditorIssue(draft,4)?'À configurer':'Prescriptions définies',draft.name||'À nommer'];
 const finalIssue=nav.active===5?routineEditorIssue(draft,5):'';
 const intervalPreview=intervalFormatPreview(p);
 const selectedTabata=allowedTabatas.includes(Number(p.blocks))?Number(p.blocks):null;
 const planned=Number(draft.planned_minutes);
 const updateFormatParameter=(key,value)=>{patch({parameters:{...p,[key]:value}});setIssue('');};
 const sections=[
 <View key="category" style={{gap:12}}><PhotoChoiceGrid items={routineCategories} photos={ROUTINE_PHOTOS} value={draft.category} onChange={selectCategory} colors={c} disabled={busy} reselect selectionStyle="routine"/></View>,
 <View key="duration" style={{gap:12}}><DurationControl value={Number(draft.planned_minutes)||15} durations={ROUTINE_DURATION_VALUES} onChange={value=>{patch({planned_minutes:String(value)});setIssue('');}} colors={c} showTitle={false} accessibilityLabel="Durée de la routine" colorForValue={(_,colors)=>colors.text}/><Text style={s.muted}>30 minutes maximum.</Text><Button title="Continuer" icon="arrow-down-outline" primary disabled={busy} onPress={()=>proceed()}/></View>,
 <View key="format" style={{gap:12}}>
 <MechanicCarousel value={shownMechanic} onChange={selectMechanic} colors={c} disabled={busy} parameters={p} compact/>
 {shownMechanic==='TABATA'?<View style={{gap:10}}>
  <View style={s.row}>
   <Text style={{...s.label,fontSize:17,flex:1}}>Nombre de blocs</Text>
   <Ionicons name="time-outline" size={16} color={c.accent} accessible={false}/><Text style={s.muted}>{draft.planned_minutes} min disponibles</Text>
  </View>
  <TabataBlockSelector allowedTabatas={allowedTabatas} selectedTabata={selectedTabata} busy={busy} onChange={blocks=>{patch({mechanic:'TABATA',parameters:{...p,blocks}});setIssue('');}}/>
  {selectedTabata!==null?<View style={{gap:6}}>
   <View style={{flexDirection:'row',gap:2}}>{Array.from({length:planned},(_,i)=><View key={i} style={{flex:1,height:7,borderRadius:2,backgroundColor:i<selectedTabata*4?c.accent:c.border}}/>)}</View>
   <View style={{...s.row,justifyContent:'space-between',flexWrap:'wrap',gap:4}}><Text style={{...s.label,flex:1}}>{selectedTabata*4} min de Tabata</Text><Text style={s.muted}>{planned-selectedTabata*4} min restantes</Text><Pressable accessibilityRole="button" accessibilityLabel="Information sur le temps restant" accessibilityState={{expanded:formatInfo}} onPress={()=>setFormatInfo(v=>!v)} style={{width:44,minHeight:44,alignItems:'center',justifyContent:'center'}}><Ionicons name="information-circle-outline" size={19} color={c.textSecondary}/></Pressable></View>
   {formatInfo?<Text style={s.muted}>Temps restant disponible pour la préparation ou la récupération, non ajouté automatiquement.</Text>:null}
  </View>:null}
 </View>:shownMechanic!=='SETS_REPS'?<View style={{gap:9}}>
  <Text style={{...s.label,fontSize:17}}>Paramètres</Text>
  <View style={{...s.panel,padding:9,gap:6}}>
   <FormatCounter label="Tours" icon="repeat-outline" value={p.rounds} busy={busy} onChange={v=>updateFormatParameter('rounds',v)}/>
   {shownMechanic==='HIIT'?<><View style={{height:StyleSheet.hairlineWidth,backgroundColor:c.border}}/>
    <FormatCounter label="Effort" icon="timer-outline" iconColor={c.accent} unit="s" step={5} value={p.work_seconds} busy={busy} onChange={v=>updateFormatParameter('work_seconds',v)}/>
   </>:null}
   <View style={{height:StyleSheet.hairlineWidth,backgroundColor:c.border}}/>
   <FormatCounter label={shownMechanic==='HIIT'?'Repos':'Repos entre tours'} icon="hourglass-outline" iconColor={c.accent} unit="s" step={5} min={0} value={p.rest_seconds} busy={busy} onChange={v=>updateFormatParameter('rest_seconds',v)}/>
  </View>
  {shownMechanic==='CIRCUIT'?<View style={{...s.panel,padding:12,gap:6}}>
   <Text style={{...s.label,fontSize:15}}>Prescriptions par défaut</Text>
   <FormatCounter label="Durée par exercice" icon="timer-outline" unit="s" step={5} value={p.default_duration_seconds} busy={busy} onChange={v=>updateFormatParameter('default_duration_seconds',v)}/>
   <View style={{height:StyleSheet.hairlineWidth,backgroundColor:c.border}}/>
   <FormatCounter label="Répétitions par exercice" icon="repeat-outline" value={p.default_reps} busy={busy} onChange={v=>updateFormatParameter('default_reps',v)}/>
   <Text style={s.muted}>Appliquées selon le type de mouvement. Modifiables individuellement.</Text>
  </View>:null}
  {shownMechanic==='HIIT'&&intervalPreview.secondsPerExercise!==null?<View style={{gap:4}}>
   <View style={{...s.row,gap:5}}>
    <Ionicons name="time-outline" size={20} color={c.accent} accessible={false}/>
    <Text style={{...s.muted,flex:1}}>Temps par exercice</Text>
    <Text style={{...s.heading,fontSize:24,lineHeight:28}}>{Math.floor(intervalPreview.secondsPerExercise/60)} min{intervalPreview.secondsPerExercise%60?' '+intervalPreview.secondsPerExercise%60+' s':''}</Text>
    <Pressable accessibilityRole="button" accessibilityLabel="Information sur la durée totale" accessibilityState={{expanded:formatInfo}} onPress={()=>setFormatInfo(v=>!v)} style={{width:44,minHeight:44,alignItems:'center',justifyContent:'center'}}><Ionicons name="information-circle-outline" size={19} color={c.textSecondary}/></Pressable>
   </View>
   {formatInfo?<Text style={s.muted}>La durée totale sera calculée après le choix des exercices.</Text>:null}
  </View>:null}
 </View>:<View style={{...s.panel,padding:12,gap:6}}><Text style={{...s.label,fontSize:15}}>Prescriptions par défaut</Text>{[['default_sets','Nombre de séries','layers-outline',1,1,undefined],['default_reps','Répétitions','repeat-outline',1,1,undefined],['default_duration_seconds','Temps de maintien','timer-outline',5,1,'s'],['default_set_rest_seconds','Repos entre séries','hourglass-outline',5,0,'s']].map(([key,label,icon,step,min,unit],i)=><View key={key} style={{gap:6}}>{i?<View style={{height:StyleSheet.hairlineWidth,backgroundColor:c.border}}/>:null}<FormatCounter label={label} icon={icon} step={step} min={min} unit={unit} value={p[key]} busy={busy} onChange={v=>updateFormatParameter(key,v)}/></View>)}<Text style={s.muted}>Appliquées selon le mouvement. Modifiables individuellement.</Text></View>}
 <Button title="Choisir ce format" icon="arrow-down-outline" primary disabled={busy||(shownMechanic==='TABATA'&&!legacyTabata&&!allowedTabatas.includes(Number(p.blocks)))} onPress={confirmMechanic}/>
 </View>,
 <View key="exercises" style={{gap:12}}>
   <View style={{...s.row,flexWrap:'wrap',columnGap:12,rowGap:4}}>
    <View style={{...s.row,gap:4}}><Ionicons name="time-outline" size={16} color={c.accent}/><Text style={s.muted}>{draft.planned_minutes} min</Text></View>
    <View style={{...s.row,gap:4}}><Ionicons name="repeat-outline" size={16} color={c.accent}/><Text style={s.muted}>{fixed?'Tabata '+p.blocks:draft.mechanic==='HIIT'?'Intervalles':draft.mechanic==='SETS_REPS'?'Séries & maintien':ROUTINE_MECHANICS[draft.mechanic]}</Text></View>
    <View style={{...s.row,gap:4}}><Ionicons name={categoryIcons[draft.category]} size={16} color={c.accent}/><Text style={s.muted}>{ROUTINE_CATEGORIES[draft.category]}</Text></View>
   </View>
   {hasRoutineSuggestions(draft.category)?<RoutineSuggestions draft={draft} rows={suggestionRows} ownerId={suggestionOwner}
    catalogueReady={suggestionCatalogueReady} catalogueError={suggestionCatalogueError} onOpen={onOpenSuggestions}
    onAdd={onAddSuggestion} onRemove={id=>{const i=draft.exercises.findIndex(e=>e.exercise_id===id);if(i>=0)remove(i);}} onDetail={openDetail} detailLoading={detailLoading} picked={coachPicked} onPick={item=>setCoachPicked(old=>[...old.filter(x=>x.row.id!==item.row.id),item])} busy={busy}/>:null}
   <View style={s.row}><View style={{flex:1}}><Button title="Catalogue" icon="search-outline" onPress={openCatalogue} disabled={busy}/></View><View style={{flex:1}}><Button title="Exercice personnel" icon="add-outline" onPress={openPersonal} disabled={busy}/></View></View>
   <View style={{height:StyleSheet.hairlineWidth,backgroundColor:c.border}}/>
   <Pressable accessibilityRole="button" accessibilityState={{expanded:selectionOpen}} disabled={!count} onPress={()=>setSelectionOpen(v=>!v)} style={{...s.row,minHeight:44}}><Ionicons name="list-outline" size={20} color={c.accent}/><Text style={{...s.label,flex:1}}>{count} exercice{count!==1?'s':''} sélectionné{count!==1?'s':''}</Text>{count?<Ionicons name={selectionOpen?'chevron-up':'chevron-down'} size={18} color={c.textSecondary}/>:null}</Pressable>
   {selectionOpen?draft.exercises.map((e,i)=>{
    const entry=catalogue?.find(row=>row.id===e.exercise_id);
    return <View key={i} style={{...s.row,minHeight:48,gap:8}}>
     {e.exercise_id?<Pressable accessibilityRole="button" accessibilityLabel={'Fiche de '+e.name} onPress={()=>openDetail(e)} style={{...s.row,flex:1,minWidth:0,minHeight:44,gap:8}}><ExerciseArtwork imagePath={entry?.imagePath} colors={c} size={40}/><View style={{flex:1,minWidth:0}}><ExerciseName exercise={displayedExercise(e,catalogue)} fallback={e.name} bilingualPrimary="fr" style={{...s.label,fontSize:13}}/></View><Ionicons name="chevron-forward" size={15} color={c.textMuted}/></Pressable>:<Text style={{...s.label,flex:1}}>{e.name||'Exercice personnel · à nommer'}</Text>}
     <IconButton icon="close-outline" label={'Retirer '+(e.name||'le mouvement')} disabled={busy} onPress={()=>remove(i)}/>
    </View>;
   }):null}
   <Button title="Configurer mes exercices" icon="arrow-down-outline" primary disabled={busy||count===0} onPress={()=>proceed()}/>
 </View>,
 <View key="prescriptions" style={{gap:12}}>
   {fixed?<TabataConfiguration draft={draft} catalogue={catalogue} busy={busy} routineScrollRef={routineScrollRef} routineScrollMetrics={routineScrollMetrics} onDragActive={onTabataDragActive} onChange={(i,value)=>{changeExercise(i,value);setIssue('');}} onRemove={remove} onDetail={openDetail} onFormat={()=>open(2)} onEditExercises={exercises=>{patch({exercises});setIssue('');}}/>:(draft.mechanic==='HIIT'||draft.mechanic==='CIRCUIT'||draft.mechanic==='SETS_REPS')?<IntervalConfiguration key={draft.mechanic} draft={draft} catalogue={catalogue} busy={busy} routineScrollRef={routineScrollRef} routineScrollMetrics={routineScrollMetrics} onDragActive={onTabataDragActive} onChange={(i,value)=>{changeExercise(i,value);setIssue('');}} onRemove={remove} onDetail={openDetail} onFormat={()=>open(2)} onEditExercises={exercises=>{patch({exercises});setIssue('');}}/>:<>
   <View style={s.row}><Text style={{...s.label,flex:1}}>{count} exercice{count!==1?'s':''}</Text><Ionicons name="time-outline" size={17} color={c.accent}/><Text style={s.muted}>{draft.planned_minutes} min prévues</Text></View>
   {draft.mechanic!=='SETS_REPS'?<View style={{...s.panel,padding:10}}><View style={{...s.row,justifyContent:'space-between'}}><Text style={{...s.label,flex:1}}>{fixed?'Tabata '+p.blocks:ROUTINE_MECHANICS[draft.mechanic]}</Text><Text style={s.muted}>{fixed||draft.mechanic==='TABATA'?'20 / 10 s':interval?p.work_seconds+' / '+p.rest_seconds+' s':p.rounds+' tours · '+p.rest_seconds+' s repos'}</Text></View><Pressable accessibilityRole="button" onPress={()=>open(2)} style={{...s.row,minHeight:44}}><Ionicons name="create-outline" size={17} color={c.accent}/><Text style={s.label}>Modifier les paramètres du format</Text></Pressable></View>:null}
   {draft.exercises.map((e,i)=>{
    const entry=catalogue?.find(row=>row.id===e.exercise_id);
    const open=expanded===i;
    return <View key={i} style={{...s.panel,padding:8,gap:open?10:0,borderRadius:12}}>
     <View style={{...s.row,gap:4}}>
      {e.exercise_id?<Pressable accessibilityRole="button" accessibilityLabel={'Fiche de '+e.name} onPress={()=>openDetail(e)} style={{minHeight:48,justifyContent:'center'}}><ExerciseArtwork imagePath={entry?.imagePath} colors={c} size={46}/></Pressable>:null}
      <Pressable accessibilityRole="button" accessibilityLabel={'Modifier '+(e.name||'exercice personnel')} accessibilityState={{expanded:open}}
       onPress={()=>setExpanded(open?null:i)} style={{...s.row,minHeight:52,flex:1,gap:7}}>
       <Text style={{...s.muted,width:21}}>{String(i+1).padStart(2,'0')}</Text>
       <View style={{flex:1,gap:1}}>
        <ExerciseName exercise={displayedExercise(e,catalogue)} fallback={e.name||'Exercice personnel'} bilingualPrimary="fr" style={{...s.label,fontSize:13}}/>
        <Text style={{...s.muted,color:interval&&e.interval_allowed===false?c.error:c.textSecondary}}>{interval&&e.interval_allowed===false?'Prescription à vérifier':e.requires_side&&!e.execution_side_mode?'Choisir le côté':doseText(e,draft,i)}</Text>
       </View>
       <Ionicons name={open?'chevron-up':'chevron-down'} size={16} color={c.textSecondary}/>
      </Pressable>
 
     </View>
     {open?<View style={{gap:9,borderTopWidth:1,borderTopColor:c.border,paddingTop:9}}>
      {!e.exercise_id&&!e.personal_exercise?<TextInput accessibilityLabel="Nom de l’exercice" value={e.name} onChangeText={name=>changeExercise(i,{name})}
       placeholder="Nom de l’exercice" placeholderTextColor={c.textMuted} style={s.field} maxLength={200}/>:null}
      {interval&&e.interval_allowed===false?<Text accessibilityRole="alert" style={{...s.muted,color:c.error}}>Ce mouvement nécessite un comptage ou une prescription non chronométrable. Change le format ou retire-le.</Text>:null}
      <RoutineExerciseDose exercise={e} mechanic={draft.mechanic} draft={draft} index={i} busy={busy} onSeparate={()=>{const next=splitRoutineSideEntries(draft,i);if(next!==draft.exercises){patch({exercises:next});setExpanded(null);setIssue('');}}} onChange={value=>{changeExercise(i,value);setIssue('');}}/>
      {e.exercise_id?<>
       <Text style={s.label}>Consignes</Text>
       <RoutineExerciseInstructions key={e.exercise_id} exerciseId={e.exercise_id} catalogue={catalogue}/>
       {routinePrescriptionFor(e.exercise_id)?.review&&routineCatalogGuidance(e.exercise_id)?<Text style={s.muted}>{routineCatalogGuidance(e.exercise_id)}</Text>:null}
      </>:null}
      <View style={s.row}>
       {e.exercise_id?<Pressable accessibilityRole="button" accessibilityLabel={'Fiche de '+e.name} disabled={detailLoading===e.exercise_id}
         onPress={()=>openDetail(e)} style={{...s.row,minHeight:44,flex:1}}>
        {detailLoading===e.exercise_id?<ActivityIndicator color={c.accent}/>:<Ionicons name="information-circle-outline" size={18} color={c.accent}/>}
        <Text style={s.label}>Fiche complète</Text>
       </Pressable>:<View style={{flex:1}}/>}
       <IconButton icon="arrow-up" label={'Monter '+(e.name||'le mouvement')} disabled={busy||i===0} onPress={()=>reorder(i,-1)}/><IconButton icon="arrow-down" label={'Descendre '+(e.name||'le mouvement')} disabled={busy||i===count-1} onPress={()=>reorder(i,1)}/><IconButton icon="trash-outline" label="Retirer l’exercice" danger disabled={busy} onPress={()=>remove(i)}/>
      </View>
     </View>:null}
    </View>;
   })}


 {!interval&&routineKnownSeconds(draft)>0?<Text style={{...s.label,color:routineKnownSeconds(draft)>routineTimeLimit(draft.planned_minutes)?c.error:c.text}}>Temps chronométré et repos connus : {Math.floor(routineKnownSeconds(draft)/60)} min {routineKnownSeconds(draft)%60} s · hors répétitions, distances et transitions</Text>:null}
 {interval&&Number.isFinite(duration)&&duration>0?<Text style={{...s.label,color:duration>(fixed?Number(draft.planned_minutes)*60:routineTimeLimit(draft.planned_minutes))?c.error:c.text}}>Durée calculée : {Math.floor(duration/60)} min {duration%60} s</Text>:null}
 </>}
 {routineSideWarnings(draft).map(w=><View key={w.name} style={{...s.row,alignItems:'flex-start',gap:6}}><Ionicons name="alert-circle-outline" size={17} color={c.warning}/><Text style={{...s.muted,flex:1}}>{w.name} : gauche {w.left} {w.unit}, droite {w.right} {w.unit}. Répartition inégale des côtés.</Text></View>)}
 <Button title="Ajouter des exercices" icon="add-outline" disabled={busy} onPress={()=>open(3)}/>
 <Button title="Continuer" icon="arrow-down-outline" primary disabled={busy||count===0} onPress={()=>proceed()}/>
 </View>,
 <RoutineFinalization key="final" draft={draft} catalogue={catalogue} busy={busy} patch={updates=>{patch(updates);setIssue('');}} open={open} complete={complete} creating={creating} goal={goal} setGoal={setGoal} engaged={engaged} setEngaged={setEngaged} issue={issue} finalIssue={finalIssue} editing={editing}/>];
 return <View style={{gap:12}}>
  <View style={{...s.row,justifyContent:'space-between'}}><Text style={s.muted}>{shortTitles[nav.active]}</Text><Text style={s.muted}>{nav.active+1} / {ROUTINE_EDITOR_SECTIONS.length}</Text></View>
  <View style={{flexDirection:'row',gap:5}}>{ROUTINE_EDITOR_SECTIONS.map((key,i)=><View key={key} style={{flex:1,height:4,borderRadius:3,backgroundColor:i===nav.active?c.secondaryAccent:i<=nav.revealed?c.accent:c.border}}/>)}</View>
  {ROUTINE_EDITOR_SECTIONS.slice(0,nav.revealed+1).map((key,i)=>nav.active===5&&i!==5?null:<ProgressiveSection key={key} index={i} title={titles[i]} shortTitle={shortTitles[i]} summary={summaries[i]} active={nav.active===i} completed={i<nav.revealed&&!routineEditorIssue(draft,Math.min(i,4))} onOpen={()=>open(i)} onLayout={event=>layout(i,event)}>{sections[i]}{nav.active===i&&issue?<Text accessibilityRole="alert" style={{...s.label,color:c.error}}>{issue}</Text>:null}</ProgressiveSection>)}
 {detail?<ExerciseDetail key={detail.id} exercise={detail} colors={c} isDark={isDark} onClose={()=>setDetail(null)} closeLabel="Retour à ma routine"/>:null}
 </View>;
}
export function RoutinePlayer({routine,catalogue,step,running,busy,onToggle,onNext,onFinish,onAside,onAbandon}){
 const {colors:c,isDark}=useUgerodTheme(),s=theme(c);
 const [instructionId,setInstructionId]=useState(null),[playerDetail,setPlayerDetail]=useState(null);
 const detailRequest=useRef(0);
 useEffect(()=>()=>{detailRequest.current+=1;},[]);
 function closePlayerDetail(){detailRequest.current+=1;setPlayerDetail(null);}
 async function openPlayerDetail(exercise,index){
  const request=++detailRequest.current;
  const id=exercise.exercise_id;
  const fallback={...exercise,id:id??exercise.personal_exercise?.id,name:exercise.name,routineOnly:!id||String(id).startsWith('RTN_'),instructions:exercise.personal_exercise?.instructions??exercise.instructions};
  const known=id?catalogue?.find(row=>row.id===id):null;
  const label=doseText(exercise,routine,index);
  setPlayerDetail({exercise:known??fallback,label,index});
  if(id&&!known){const row=await getRoutineExerciseById(id).catch(()=>null);if(row&&request===detailRequest.current)setPlayerDetail({exercise:row,label,index});}
 }

 if(step.phase==='done')return <View style={{...s.panel,alignItems:'stretch',gap:20,paddingVertical:28}}><View style={{alignItems:'center',gap:10}}><Ionicons name="checkmark-circle-outline" size={70} color={c.accent}/><Text style={{...s.heading,fontSize:40,lineHeight:44}}>ROUTINE TERMINÉE</Text><Text style={{...s.muted,textAlign:'center'}}>Seule ta réalisation du jour sera enregistrée.</Text></View><Button title="Valider ma routine" icon="checkmark-outline" primary onPress={onFinish} disabled={busy}/><Button title="Mettre de côté" onPress={onAside} disabled={busy}/><Button title="Abandonner" onPress={onAbandon} disabled={busy}/></View>;
 const current=routine.exercises[step.index],interval=isIntervalRoutine(routine.mechanic),rest=step.phase==='rest';
 const personalInstructions=current.personal_exercise?.instructions;
 const instructionKey=current.exercise_id??(personalInstructions?current.personal_exercise.id:null);
 const total=rest?(step.restKind==='side'?current.rest_between_sides_seconds:step.restKind==='set'
   ?routineSetRecoverySeconds(routine,step.index):routine.parameters?.rest_seconds):current.execution_side_mode==='split_interval'?routineStepWorkSeconds(routine,step):interval?routine.parameters?.work_seconds:current.duration_seconds;
 const fraction=total>0&&step.remaining!=null?Math.max(0,Math.min(1,step.remaining/total)):0;
 const nextStep=advanceRoutinePhase(routine,step);
 const nextTitle=nextStep.phase==='done'?'Fin de la routine':nextStep.phase==='rest'?'Récupération · '+nextStep.remaining+' s':routine.exercises[nextStep.index]?.name;
 const afterRest=nextStep.phase==='rest'?advanceRoutinePhase(routine,nextStep):null;
 const phaseLabel=rest?'RÉCUPÉRATION':interval?'EFFORT':step.remaining!=null?(routinePrescriptionFor(current.exercise_id)?.hold?'MAINTIEN':'TEMPS'):current.distance_meters!=null?'DISTANCE':current.execution_target_count!=null?'COMPTAGE':'RÉPÉTITIONS';
 const ringColor=rest?c.accent:c.secondaryAccent;
 const fixed=isBlockTabata(routine);
 const progressLabel=fixed?'TABATA '+(Math.floor((step.round-1)/8)+1)+' / '+routine.parameters.blocks:routine.mechanic==='SETS_REPS'?'SÉRIE '+step.setNumber+' / '+current.sets:'TOUR '+step.round+' / '+routine.parameters.rounds;
 return <View style={{gap:17}}>
  <Text style={s.eyebrow}>{routine.name.toUpperCase()}</Text>
  <View style={{...s.row,justifyContent:'space-between'}}><Text style={s.label}>{progressLabel}</Text><Text style={s.muted}>{fixed?'CYCLE '+((step.round-1)%8+1)+' / 8':'EXERCICE '+(step.index+1)+' / '+routine.exercises.length}</Text></View>
  <View style={{flexDirection:'row',gap:4}}>{fixed?Array.from({length:8},(_,i)=><View key={i} style={{flex:1,height:5,borderRadius:3,backgroundColor:i<(step.round-1)%8?c.accent:i===(step.round-1)%8?c.secondaryAccent:c.border}}/>):routine.exercises.length<=16?routine.exercises.map((_,i)=><View key={i} style={{flex:1,height:5,borderRadius:3,backgroundColor:i<step.index?c.accent:i===step.index?c.secondaryAccent:c.border}}/>):<View style={{flex:1,height:5,borderRadius:3,backgroundColor:c.border,overflow:'hidden'}}><View style={{width:((step.index+1)/routine.exercises.length*100)+'%',height:5,backgroundColor:c.secondaryAccent}}/></View>}</View>
  <View style={{...s.panel,gap:18,paddingVertical:24,alignItems:'stretch'}}>
   <View style={{alignItems:'center',gap:8}}><CategoryMark category={routine.category} size={62}/><Text style={s.eyebrow}>{phaseLabel}</Text>{rest?<Text style={{...s.heading,fontSize:36,lineHeight:39,textAlign:'center'}}>RÉCUPÉRATION</Text>:<ExerciseName exercise={displayedExercise(current,catalogue)} style={{...s.heading,fontSize:27,textAlign:'center'}}/>}{!rest&&current.execution_side_mode==='split_interval'?<Text style={s.muted}>{step.side==='left'?'1/2 · Puis changer de côté':'2/2 · Récupération ensuite'}</Text>:null}{!rest&&step.side?<Text style={{...s.label,color:c.secondaryAccent}}>{current.exercise_id==='EXW026'&&current.count_semantics==='per_side'?(step.side==='left'?'Bras gauche':'Bras droit'):(step.side==='left'?'Côté gauche':'Côté droit')}</Text>:null}{!rest&&current.execution_side_mode==='alternating'?<Text style={s.muted}>{interval?'Alterne les côtés pendant l’effort':'Alterne les côtés · quantité totale affichée'}</Text>:null}</View>
   {!rest?<><PlayerExerciseArtwork exercise={current}/><Pressable accessibilityRole="button" onPress={()=>openPlayerDetail(current,step.index)} style={{alignSelf:'center',flexDirection:'row',alignItems:'center',gap:7,minHeight:44}}><Ionicons name="information-circle-outline" size={18} color={c.accent}/><Text style={{...s.label,color:c.accent}}>Fiche exercice</Text></Pressable></>:null}
   {step.remaining!=null?<><View style={{width:220,height:220,alignSelf:'center',alignItems:'center',justifyContent:'center'}}><Svg width={220} height={220} viewBox="0 0 220 220" style={{position:'absolute'}}><Circle cx={110} cy={110} r={96} fill="none" stroke={c.borderStrong} strokeWidth={8}/><Circle cx={110} cy={110} r={96} fill="none" stroke={ringColor} strokeWidth={8} strokeLinecap="round" strokeDasharray={2*Math.PI*96} strokeDashoffset={2*Math.PI*96*(1-fraction)} rotation="-90" origin="110,110"/></Svg><Text style={{...s.eyebrow,color:c.textSecondary}}>{running?phaseLabel:'EN PAUSE'}</Text><Text style={{color:c.text,fontFamily:fontFamilies.display,fontSize:72,lineHeight:78,fontVariant:['tabular-nums']}}>{clock(step.remaining)}</Text><Text style={s.muted}>SUR {total} S</Text></View><Button title={running?'Pause':'Démarrer le chrono'} icon={running?'pause':'play'} primary onPress={onToggle} disabled={busy}/></>:<><View style={{alignItems:'center',paddingVertical:20}}><Text style={{color:c.text,fontFamily:fontFamilies.display,fontSize:96,lineHeight:100}}>{current.execution_target_count??current.distance_meters??routineStepReps(current)}</Text><Text style={s.eyebrow}>{current.execution_target_count!=null?current.count_unit.toUpperCase():current.distance_meters!=null?'MÈTRES':'RÉPÉTITIONS'}</Text></View><Button title={current.execution_side_mode==='successive'?'Valider ce côté':routine.mechanic==='SETS_REPS'?'Valider la série':'Valider l’exercice'} primary icon="checkmark-outline" onPress={onNext} disabled={busy}/></>}
  </View>
  {!rest&&instructionKey?<View style={{...s.panel,paddingVertical:0,gap:4}}>
   <Pressable accessibilityRole="button" accessibilityState={{expanded:instructionId===instructionKey}}
    onPress={()=>setInstructionId(id=>id===instructionKey?null:instructionKey)} style={{...s.row,minHeight:44}}>
    <Ionicons name="information-circle-outline" size={19} color={c.accent}/><Text style={s.label}>Consignes</Text>
    <Ionicons name={instructionId===instructionKey?'chevron-up':'chevron-down'} size={15} color={c.textSecondary}/>
   </Pressable>
   {instructionId===instructionKey?<View style={{paddingBottom:10}}>{personalInstructions?
     <ExerciseDetailText value={personalInstructions} style={s.muted}/>:
     <RoutineExerciseInstructions key={current.exercise_id} exerciseId={current.exercise_id} catalogue={catalogue}/>}</View>:null}
  </View>:null}
  <View style={{...s.panel,flexDirection:'row',alignItems:'center'}}><Ionicons name="arrow-forward-outline" size={24} color={c.accent}/><View style={{flex:1,gap:3}}><Text style={s.eyebrow}>À SUIVRE</Text>{nextStep.phase==='work'?<ExerciseName exercise={displayedExercise(routine.exercises[nextStep.index],catalogue)} fallback={nextTitle} style={s.label}/>:<Text style={s.label}>{nextTitle}</Text>}{nextStep.phase==='work'&&nextStep.side?<Text style={s.muted}>{nextStep.side==='left'?'Côté gauche':'Côté droit'}</Text>:null}{afterRest&&afterRest.phase!=='done'?<ExerciseName exercise={displayedExercise(routine.exercises[afterRest.index],catalogue)} prefix="Puis · " style={s.muted}/>:null}</View></View>
  <View style={s.row}><View style={{flex:1}}><Button title="Mettre de côté" onPress={onAside} disabled={busy}/></View><View style={{flex:1}}><Button title="Abandonner" onPress={onAbandon} disabled={busy}/></View></View>
  {playerDetail?<ExerciseDetail key={playerDetail.exercise.id??playerDetail.exercise.name} exercise={playerDetail.exercise} context="player" doseLabel={playerDetail.label} colors={c} isDark={isDark} onClose={closePlayerDetail} closeLabel="Retour à ma routine"/>:null}
 </View>;
}
