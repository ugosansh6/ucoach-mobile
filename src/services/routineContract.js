import {skillExecutionUnits} from '../utils/composerSkillExecution';
// Pure configuration and daily adherence rules. No training-engine dependency.
export const ROUTINE_CATEGORIES={MOBILITY:'Mobilité',CORE:'Abdos & gainage',PHYSIO:'Kiné',CONDITIONING:'Conditioning'};
export const ROUTINE_MECHANICS={SETS_REPS:'Séries / répétitions ou maintien',CIRCUIT:'Circuit',HIIT:'Intervalles personnalisés',TABATA:'Tabata 20/10'};
export const ROUTINE_DAYS=['Dim','Lun','Mar','Mer','Jeu','Ven','Sam'];
const integer=(value,max,label)=>{
  if(!/^[1-9][0-9]*$/.test(String(value))||!Number.isSafeInteger(Number(value))||Number(value)>max)throw new Error(label+' : nombre entier positif attendu.');
  return Number(value);
};
export const isIntervalRoutine=mechanic=>['HIIT','TABATA'].includes(mechanic);
export const PERSONAL_EXERCISE_TRACKING = Object.freeze({reps:'Répétitions',time:'Temps',distance:'Distance'});
export const PERSONAL_EXERCISE_SIDES = Object.freeze({bilateral:'Bilatéral',unilateral:'Unilatéral',alternating:'Alterné'});
export const PERSONAL_EXERCISE_TEXT_LIMIT = 4000;
const personalDoseModes = Object.freeze({reps:'REPS',time:'TIME',distance:'DISTANCE'});
const own = (values, value) => Object.prototype.hasOwnProperty.call(values, value);

export function normalizePersonalExerciseCategories(categories = []) {
  if (!Array.isArray(categories) || categories.some(category => !own(ROUTINE_CATEGORIES, category))) {
    throw new Error('Choisis des catégories de routine valides.');
  }
  const selected = [...new Set(categories)];
  if (selected.includes('PHYSIO') && selected.length > 1) {
    throw new Error('La catégorie Kiné s’utilise seule.');
  }
  return selected;
}

function personalChoice(options, value) {
  if (value == null || value === '') return null;
  if (!own(options, value)) throw new Error('Vérifie les caractéristiques de l’exercice personnel.');
  return value;
}

export function normalizePersonalExerciseTraits({categories, tracking_mode, movement_side}) {
  return {
    categories: normalizePersonalExerciseCategories(categories),
    tracking_mode: personalChoice(PERSONAL_EXERCISE_TRACKING, tracking_mode),
    movement_side: personalChoice(PERSONAL_EXERCISE_SIDES, movement_side),
  };
}

export function personalRoutineExerciseIssue(exercise, category, mechanic) {
  if (exercise.categories?.length && !exercise.categories.includes(category)) {
    return 'Cet exercice est classé dans une autre catégorie de routine.';
  }
  if (exercise.tracking_mode === 'distance' && isIntervalRoutine(mechanic)) {
    return 'Une distance se prescrit dans Séries ou Circuit.';
  }
  return '';
}

export function personalRoutineDoseMode(exercise,mechanic) {
  return isIntervalRoutine(mechanic)?'TIME':personalDoseModes[exercise.tracking_mode]??'';
}

export function personalRoutineOccurrence(row, routine) {
  const personal_exercise={id:row.id,...normalizePersonalExerciseTraits(row),instructions:row.instructions??row.original_description??null};
  const doseMode=personalRoutineDoseMode(personal_exercise,routine.mechanic);
  const occurrence={name:row.name,exercise_id:null,personal_exercise,doseMode,requires_side:row.movement_side==='unilateral'};
  if(row.movement_side==='alternating'&&doseMode)Object.assign(occurrence,routineSideChoice(occurrence,'alternating'));
  if(routine.mechanic==='CIRCUIT')return inheritCircuitDose(occurrence,routine.parameters,true);
  if(routine.mechanic==='SETS_REPS')return inheritSetDefaults(occurrence,routine.parameters,true);
  return occurrence;
}

function normalizeRoutinePersonalExercise(snapshot, occurrence, category, mechanic) {
  const snapshotId = snapshot?.id;
  if (typeof snapshotId !== 'string' || !/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(snapshotId) || occurrence.exercise_id != null) {
    throw new Error('Référence d’exercice personnel invalide.');
  }
  const traits = normalizePersonalExerciseTraits(snapshot);
  const issue = personalRoutineExerciseIssue(traits, category, mechanic);
  if (issue) throw new Error(issue);
  const unit = routineDoseUnit(occurrence);
  if (!isIntervalRoutine(mechanic)) {
    const expected = {reps:'reps',time:'duration',distance:'distance'}[traits.tracking_mode];
    if (occurrence.doseMode === '' || unit === 'count' || (expected && unit !== expected)) {
      throw new Error('Choisis une unité de prescription pour '+occurrence.name+'.');
    }
  }
  const mode = occurrence.execution_side_mode;
  if (traits.movement_side === 'unilateral' && !['single_side','successive','alternate_sets','split_interval'].includes(mode)) {
    throw new Error('Choisis le côté à travailler pour '+occurrence.name+'.');
  }
  if ((traits.movement_side === 'alternating' && mode !== 'alternating') || (traits.movement_side === 'bilateral' && mode)) {
    throw new Error('Vérifie la latéralité de '+occurrence.name+'.');
  }
  const instructions = snapshot.instructions ?? null;
  if (instructions !== null && (typeof instructions !== 'string' || instructions.length > PERSONAL_EXERCISE_TEXT_LIMIT)) {
    throw new Error('Consignes de l’exercice personnel invalides.');
  }
  return {id:snapshotId,...traits,instructions};
}
export const TABATA_CYCLES=8;
export const TABATA_BLOCK_MINUTES=4;
export const MAX_TABATA_BLOCKS=Math.floor(30/TABATA_BLOCK_MINUTES);
export function availableTabataBlocks(minutes){const m=Number(minutes);return Number.isInteger(m)&&m>=TABATA_BLOCK_MINUTES&&m<=30?Array.from({length:Math.floor(m/TABATA_BLOCK_MINUTES)},(_,i)=>i+1):[];}
export const isBlockTabata=r=>r?.mechanic==='TABATA'&&r.parameters?.blocks!=null&&r.parameters.blocks!=='';
export function tabataBlockExerciseIndices(r,block){return (r.exercises??[]).map((e,i)=>({e,i})).filter(({e})=>Number(e.tabata_block??1)===block).map(({i})=>i);}
export function tabataCycleExerciseIndices(r,block){const indices=tabataBlockExerciseIndices(r,block);return indices.length?Array.from({length:8},(_,i)=>indices[i%indices.length]):[];}
export function tabataIndexForCycle(r,cycle){return tabataCycleExerciseIndices(r,Math.floor((cycle-1)/8)+1)[(cycle-1)%8];}
export function routineTimeLimit(minutes){return Math.min(30,Number(minutes)+2)*60;}
const nonnegative=(v,max,label)=>String(v)==='0'?0:integer(v,max,label);
// Routine-only extension of the shared prescription vocabulary; no inferred sides.
const ROUTINE_COUNT_UNITS=Object.freeze({EX583:['barreaux','traversées'],EXW011:['cycles'],EX432:['pas'],EXW026:['pas']});
export function routineCountUnits(id){return Object.prototype.hasOwnProperty.call(ROUTINE_COUNT_UNITS,id)?[...ROUTINE_COUNT_UNITS[id]]:[];}
export function routineDoseUnit(e){return e.doseMode==='COUNT'||(e.doseMode==null&&e.execution_target_count!=null)?'count':e.doseMode==='DISTANCE'||(e.doseMode==null&&e.distance_meters!=null)?'distance':e.doseMode==='TIME'||(e.doseMode==null&&e.duration_seconds!=null)?'duration':'reps';}
export function routineSideConfig(e,unit=routineDoseUnit(e)){
 const mode=e.execution_side_mode??'';
 if(!mode)return {};
 if(unit==='count'){
   if(e.exercise_id==='EXW026'&&mode==='successive'&&e.count_semantics==='per_side'&&e.count_unit==='pas')return {execution_side_mode:'successive',count_semantics:'per_side',rest_between_sides_seconds:nonnegative(e.rest_between_sides_seconds??0,9999,'Repos entre bras')};
   throw new Error('Ce comptage est total ; le côté doit être précisé séparément.');
 }
 const scope=e[unit+'_semantics'];
 if(!['successive','alternating','single_side','alternate_sets','split_interval'].includes(mode))throw new Error('Choisis un mode de travail disponible.');
 if(mode==='successive'){
   if(scope!=='per_side')throw new Error('Indique une dose par côté.');
   return {execution_side_mode:mode,[unit+'_semantics']:'per_side',rest_between_sides_seconds:nonnegative(e.rest_between_sides_seconds??0,9999,'Repos entre côtés')};
 }
 if(mode==='split_interval'){
   if(unit!=='duration'||scope!=='total'||e.execution_side!=null||e.rest_between_sides_seconds!=null)throw new Error('Choisis un intervalle partagé sans repos entre côtés.');
   return {execution_side_mode:mode,duration_semantics:'total'};
 }
 if(mode==='single_side'){
   if(scope!=='total'||!['left','right'].includes(e.execution_side))throw new Error('Indique le côté à travailler.');
   return {execution_side_mode:mode,[unit+'_semantics']:'total',execution_side:e.execution_side};
 }
 if(mode==='alternate_sets'&&scope!=='total')throw new Error('Une alternance entre séries exige une dose totale.');
 if(scope!=='total'&&!(scope==='per_side'&&unit==='reps'))throw new Error('Indique une dose totale pour un maintien alterné.');
 return {execution_side_mode:mode,[unit+'_semantics']:scope};
}
export function routineSideChoice(e,choice){
 const unit=routineDoseUnit(e);
 const clean={execution_side_mode:undefined,execution_side:undefined,reps_semantics:undefined,duration_semantics:undefined,distance_semantics:undefined,count_semantics:undefined,rest_between_sides_seconds:undefined};
 if(choice==='successive')return {...clean,execution_side_mode:'successive',[unit+'_semantics']:'per_side',rest_between_sides_seconds:e.rest_between_sides_seconds??'0'};
 if(choice==='left'||choice==='right')return {...clean,execution_side_mode:'single_side',[unit+'_semantics']:'total',execution_side:choice};
 if(choice==='split_interval')return {...clean,execution_side_mode:'split_interval',duration_semantics:'total'};
 if(choice==='alternate_sets')return {...clean,execution_side_mode:'alternate_sets',[unit+'_semantics']:'total'};
 if(choice==='alternating'||choice==='alternating_per_side')return {...clean,execution_side_mode:'alternating',[unit+'_semantics']:choice==='alternating_per_side'&&unit==='reps'?'per_side':'total'};
 return clean;
}
export function routineSideChoiceValue(e){
 if(e.execution_side_mode==='single_side')return e.execution_side;
 if(e.execution_side_mode==='alternating'&&e.reps_semantics==='per_side'&&routineDoseUnit(e)==='reps')return 'alternating_per_side';
 return e.execution_side_mode??'total';
}
export function routineSideLabel(e){
 if(e.execution_side_mode==='successive')return routineDoseUnit(e)==='count'?' par bras':' par côté';
 if(e.execution_side_mode==='split_interval')return ' · deux côtés dans le même effort';
 if(e.execution_side_mode==='alternate_sets')return ' · changer de côté à chaque passage';
 if(e.execution_side_mode==='single_side')return e.execution_side==='left'?' · gauche uniquement':' · droite uniquement';
 if(e.execution_side_mode==='alternating')return e.reps_semantics==='per_side'?(e.exercise_id==='EX588'?' par jambe':' par côté')+' en alternant':' au total en alternant';
 return '';
}
// Reuse the main Player's actual prescription expansion. A routine has no
// workout-session IDs, engine results, or capability updates.
export function routineExecutionUnits(e,ordinal=1,workSeconds=null){
 const interval=workSeconds!=null,unit=interval?'duration':routineDoseUnit(e);
 const mode=e.execution_side_mode;
 if(mode==='split_interval'){
   if(!interval||!Number.isInteger(Number(workSeconds))||Number(workSeconds)<2)throw new Error('Deux côtés exigent un intervalle d’au moins deux secondes.');
   routineSideConfig(e,'duration');
   const left=Math.floor(Number(workSeconds)/2);
   return ['left','right'].flatMap(side=>routineExecutionUnits({...e,execution_side_mode:'single_side',execution_side:side,duration_semantics:'total'},ordinal,side==='left'?left:Number(workSeconds)-left));
 }
 const p={...routineSideConfig(e,unit),sets:mode==='alternate_sets'?2:1};
 if(unit==='reps')p.reps=Number(e.reps);
 if(unit==='duration')p.duration_seconds=interval?Number(workSeconds):Number(e.duration_seconds);
 if(unit==='distance')p.distance_meters=Number(e.distance_meters);
 if(unit==='count'){p.execution_target_count=Number(e.execution_target_count);p.count_unit=e.count_unit;}
 const units=skillExecutionUnits([{sessionExerciseId:'routine-unit',exerciseId:e.exercise_id,name:e.name,prescriptionJson:p}]);
 return mode==='alternate_sets'?units.filter(u=>u.setIndex===((ordinal-1)%2)+1):units;
}
export function routineStepReps(e){return routineExecutionUnits(e)[0].reps;}
function routineOrdinal(r,index,setNumber,round){
 if(isBlockTabata(r)){
   const block=Math.floor((round-1)/8)+1;
   return tabataCycleExerciseIndices(r,block).slice(0,(round-1)%8+1).filter(i=>i===index).length;
 }
 return r.mechanic==='SETS_REPS'?setNumber:round;
}
function executionUnitsAt(r,index,setNumber,round){
 return routineExecutionUnits(r.exercises[index],routineOrdinal(r,index,setNumber,round),isIntervalRoutine(r.mechanic)?r.parameters.work_seconds:null);
}

function authoredSetRecovery(routine,index){
 const exercise=routine.exercises[index];
 return Object.prototype.hasOwnProperty.call(exercise,'set_recovery_seconds')
   ? exercise.set_recovery_seconds
   : routine.set_recovery?.seconds?.[index];
}
export function routineSetRecoverySeconds(routine,index){
 if(routine.mechanic!=='SETS_REPS'||!routine.exercises?.[index]||Number(routine.exercises[index].sets)<=1)return 0;
 const value=Number(authoredSetRecovery(routine,index));
 return Number.isInteger(value)&&value>=0&&value<=9999?value:0;
}
export function routineKnownSeconds(routine){
  const p=routine.parameters??{},es=routine.exercises??[];
  if(isBlockTabata(routine))return Number(p.blocks)*240;
  if(isIntervalRoutine(routine.mechanic))return Number(p.rounds)*es.length*(Number(p.work_seconds)+Number(p.rest_seconds));
  const holds=es.reduce((sum,e)=>{const paired=e.execution_side_mode==='successive';return sum+((routineDoseUnit(e)==='duration'?Number(e.duration_seconds)||0:0)*(paired?2:1)+(paired?Number(e.rest_between_sides_seconds)||0:0))*(routine.mechanic==='CIRCUIT'?1:Number(e.sets)||1);},0);
  if(routine.mechanic==='CIRCUIT')return holds*p.rounds+(p.rounds-1)*p.rest_seconds;
  return holds+es.reduce((sum,e,index)=>sum+routineSetRecoverySeconds(routine,index)*Math.max(0,(Number(e.sets)||1)-1),0);
}
// Circuit defaults are editor preferences, not extra execution phases.
export const CIRCUIT_DOSE_DEFAULTS=Object.freeze({default_duration_seconds:'40',default_reps:'12'});
const circuitDefaultField=e=>e.personal_exercise&&e.doseMode===''?null:({duration:['duration_seconds','default_duration_seconds'],reps:['reps','default_reps']}[routineDoseUnit(e)]??null);
const validCircuitDefault=v=>/^[1-9][0-9]{0,3}$/.test(String(v));
export function circuitDefaultDose(e,parameters={}){
 const fields=circuitDefaultField(e);
 if(!fields||!validCircuitDefault(parameters[fields[1]]))return null;
 return {field:fields[0],value:String(parameters[fields[1]])};
}
export function inheritCircuitDose(e,parameters={},fillBlank=false){
 const fields=circuitDefaultField(e);
 if(!fields)return {...e,dose_inherited:undefined};
 if(e.dose_inherited!==true&&!(fillBlank&&(e[fields[0]]==null||e[fields[0]]==='')))return e;
 const dose=circuitDefaultDose(e,parameters);
 return {...e,[fields[0]]:dose?.value??'',dose_inherited:true};
}
export function editCircuitDose(e,patch,parameters={}){
 let next={...e,...patch};
 if(patch.dose_inherited===true)return inheritCircuitDose(next,parameters);
 if(patch.doseMode&&patch.doseMode!==e.doseMode){
   const fields=circuitDefaultField(next);
   if(!fields)return {...next,dose_inherited:undefined};
   if(e.dose_inherited===true||next[fields[0]]==null||next[fields[0]]==='')return inheritCircuitDose({...next,dose_inherited:true},parameters);
   return {...next,dose_inherited:undefined};
 }
 const fields=circuitDefaultField(next);
 if(fields&&Object.prototype.hasOwnProperty.call(patch,fields[0]))next.dose_inherited=undefined;
 return next;
}
export function updateCircuitDefaults(draft,previous){
 if(draft.mechanic!=='CIRCUIT')return draft;
 const entering=previous.mechanic!=='CIRCUIT';
 const parameters={...draft.parameters};
 if(entering&&!draft.original_mechanic&&draft.category!=='PHYSIO'){
   for(const [key,value] of Object.entries(CIRCUIT_DOSE_DEFAULTS))if(parameters[key]==null)parameters[key]=value;
 }
 const changed=entering||['default_duration_seconds','default_reps'].some(k=>parameters[k]!==previous.parameters?.[k]);
 if(!changed)return draft;
 return {...draft,parameters,exercises:draft.exercises.map(e=>inheritCircuitDose(e,parameters,true))};
}

// Set defaults are independently inherited; an edit to one field never freezes the others.
export const SET_DOSE_DEFAULTS=Object.freeze({default_sets:'3',default_reps:'12',default_duration_seconds:'30',default_set_rest_seconds:'45'});
const setDefaultFields=e=>({sets:'default_sets',
 ...((e.personal_exercise&&e.doseMode==='')?{}:({reps:{reps:'default_reps'},duration:{duration_seconds:'default_duration_seconds'}}[routineDoseUnit(e)]??{})),
 set_recovery_seconds:'default_set_rest_seconds'});
const setDefaultValid=(field,v)=>field==='set_recovery_seconds'?String(v)==='0'||validCircuitDefault(v):validCircuitDefault(v);
export function inheritSetDefaults(e,parameters={},fillBlank=false,reset=false){
 const next={...e},fields=setDefaultFields(e),flags=[];
 for(const [field,key] of Object.entries(fields)){
  const valid=setDefaultValid(field,parameters[key]);
  const inherited=Array.isArray(e.set_inherited)&&e.set_inherited.includes(field);
  if(inherited||valid&&(reset||fillBlank&&(e[field]==null||e[field]===''))){
   flags.push(field);
   next[field]=valid?String(parameters[key]):'';
  }
 }
 next.set_inherited=flags.length?flags:undefined;
 return next;
}
export function editSetDefaults(e,patch,parameters={}){
 const next={...e,...patch},fields=setDefaultFields(next);
 if(patch.set_defaults_reset===true){
  delete next.set_defaults_reset;
  return inheritSetDefaults(next,parameters,true,true);
 }
 const flags=(e.set_inherited??[]).filter(field=>Object.prototype.hasOwnProperty.call(fields,field)&&!Object.prototype.hasOwnProperty.call(patch,field));
 if(patch.doseMode&&patch.doseMode!==e.doseMode){
  const field=Object.keys(fields).find(f=>f!=='sets'&&f!=='set_recovery_seconds');
  const oldDoseInherited=(e.set_inherited??[]).some(f=>f==='reps'||f==='duration_seconds');
  if(field&&(oldDoseInherited||next[field]==null||next[field]==='')&&setDefaultValid(field,parameters[fields[field]]))flags.push(field);
 }
 return inheritSetDefaults({...next,set_inherited:[...new Set(flags)]},parameters);
}
export function updateSetDefaults(draft,previous){
 if(draft.mechanic!=='SETS_REPS')return draft;
 const entering=previous.mechanic!=='SETS_REPS',parameters={...draft.parameters};
 if(entering&&!draft.original_mechanic&&draft.category!=='PHYSIO'){
  for(const [key,value] of Object.entries(SET_DOSE_DEFAULTS))if(parameters[key]==null)parameters[key]=value;
 }
 const changed=entering||Object.keys(SET_DOSE_DEFAULTS).some(k=>parameters[k]!==previous.parameters?.[k]);
 return changed?{...draft,parameters,exercises:draft.exercises.map(e=>inheritSetDefaults(e,parameters,true))}:draft;
}
export function setDefaultsAvailable(e,parameters={}){
 return Object.entries(setDefaultFields(e)).some(([f,k])=>setDefaultValid(f,parameters[k]));
}

export function normalizeRoutineDraft(draft){
  const name=String(draft.name??'').trim();
  if(!name||name.length>120)throw new Error('Renseigne un nom de routine.');
  if(!Object.prototype.hasOwnProperty.call(ROUTINE_CATEGORIES,draft.category))throw new Error('Choisis une catégorie.');
  const planned_minutes=integer(draft.planned_minutes,30,'Durée prévue (30 min maximum)');
  const recurrence_days=[...new Set(draft.recurrence_days??[])].sort((a,b)=>a-b);
  if(recurrence_days.some(n=>!Number.isInteger(n)||n<0||n>6))throw new Error('Jours de récurrence invalides.');
  if(!Array.isArray(draft.exercises)||!draft.exercises.length)throw new Error('Ajoute au moins un exercice.');
  const mechanic=draft.mechanic??'SETS_REPS';
  if(!Object.prototype.hasOwnProperty.call(ROUTINE_MECHANICS,mechanic))throw new Error('Choisis une mécanique disponible.');
  const raw=draft.parameters??{};
  const fixedTabata=isBlockTabata(draft);
  if(fixedTabata&&!availableTabataBlocks(planned_minutes).includes(Number(raw.blocks)))throw new Error('Choisis un nombre de Tabata compatible avec la durée prévue.');
  const parameters=fixedTabata?{blocks:integer(raw.blocks,MAX_TABATA_BLOCKS,'Nombre de Tabata'),work_seconds:20,rest_seconds:10}:mechanic==='SETS_REPS'?{}:{rounds:integer(raw.rounds,9999,'Tours'),rest_seconds:mechanic==='TABATA'?10:nonnegative(raw.rest_seconds,9999,'Récupération'),...(isIntervalRoutine(mechanic)?{work_seconds:mechanic==='TABATA'?20:integer(raw.work_seconds,9999,'Effort')}: {})};
  if(mechanic==='CIRCUIT')for(const key of ['default_duration_seconds','default_reps'])if(raw[key]!=null&&raw[key]!=='')parameters[key]=integer(raw[key],9999,'Prescription par défaut');
  if(mechanic==='SETS_REPS')for(const key of Object.keys(SET_DOSE_DEFAULTS))if(raw[key]!=null&&raw[key]!=='')parameters[key]=key==='default_set_rest_seconds'?nonnegative(raw[key],9999,'Repos par défaut'):integer(raw[key],9999,'Prescription par défaut');
  const exercises=draft.exercises.map((e,i)=>{
    const label=String(e.name??'').trim();
    if(!label||label.length>200)throw new Error('Renseigne le nom de l’exercice '+(i+1)+'.');
    const base={name:label,exercise_id:e.exercise_id??null};
    if (e.personal_exercise != null) {
      base.personal_exercise = normalizeRoutinePersonalExercise(e.personal_exercise,e,draft.category,mechanic);
    }
    if(e.requires_side&&!e.execution_side_mode)throw new Error('Choisis le côté à travailler pour '+label+'.');
    if(e.execution_side_mode==='split_interval'&&(mechanic!=='HIIT'||parameters.work_seconds<2))throw new Error(label+' : choisis deux passages ou une durée d’effort permettant les deux côtés.');
    if(isIntervalRoutine(mechanic)){
      if(e.interval_allowed===false&&(e.new_catalogue_pick||(draft.original_mechanic&&draft.original_mechanic!==mechanic)))throw new Error(label+' : comptage ou prescription non compatible avec les intervalles. Change le format ou retire ce mouvement.');
      if(routineDoseUnit(e)==='count')throw new Error('Choisis une dose chronométrée pour ce format à intervalles.');
      if(e.execution_side_mode==='successive'||(e.execution_side_mode&&e.duration_semantics!=='total'))throw new Error('Format à temps fixe : choisis une exécution compatible sans doubler le créneau.');
      return {...base,...(fixedTabata?{tabata_block:integer(e.tabata_block??1,parameters.blocks,'Bloc — '+label)}:{}),...routineSideConfig(e,'duration')};
    }
    const sets=mechanic==='CIRCUIT'?1:integer(e.sets,9999,'Séries — '+label);
    const unit=routineDoseUnit(e),field=unit==='duration'?'duration_seconds':unit==='distance'?'distance_meters':unit==='count'?'execution_target_count':'reps';
    if(unit==='count'&&!routineCountUnits(e.exercise_id).includes(e.count_unit))throw new Error('Choisis une unité de comptage autorisée pour ce mouvement.');
    const value=integer(e[field],9999,(unit==='duration'?'Maintien':unit==='distance'?'Distance':unit==='count'?'Quantité':'Répétitions')+' — '+label);
    const inherited=mechanic==='CIRCUIT'&&e.dose_inherited===true;
    if(inherited){const dose=circuitDefaultDose(e,parameters);if(!dose||Number(dose.value)!==value)throw new Error('Vérifie la prescription par défaut de '+label+'.');}
    const setFlags=mechanic==='SETS_REPS'?(e.set_inherited??[]):[];
    if(!Array.isArray(setFlags)||new Set(setFlags).size!==setFlags.length)throw new Error('Héritage des séries invalide.');
    for(const f of setFlags){
      const key=setDefaultFields(e)[f],actual=f==='sets'?sets:f==='set_recovery_seconds'?(sets===1?parameters[key]:Number(authoredSetRecovery(draft,i)??0)):f===field?value:null;
      if(!key||!setDefaultValid(f,parameters[key])||actual!==parameters[key])throw new Error('Vérifie la prescription par défaut de '+label+'.');
    }
    return {...base,sets,...routineSideConfig(e,unit),[field]:value,...(unit==='count'?{count_unit:e.count_unit}:{}),...(inherited?{dose_inherited:true}:{}),...(setFlags.length?{set_inherited:setFlags}:{})};
  });
  const seconds=mechanic==='SETS_REPS'?exercises.map((exercise,index)=>{
    const rest=authoredSetRecovery(draft,index);
    return exercise.sets>1&&rest!=null&&rest!==''?nonnegative(rest,9999,'Repos entre séries — '+exercise.name):0;
  }):[];
  const set_recovery=seconds.some(Boolean)?{exercises,seconds}:null;
  const routine={name,category:draft.category,mechanic,parameters,planned_minutes,recurrence_days,exercises,...(set_recovery?{set_recovery}:{})};
  if(fixedTabata){for(let b=1;b<=parameters.blocks;b++){const count=tabataBlockExerciseIndices(routine,b).length;if(count<1||count>8)throw new Error('Tabata '+b+' : choisis entre 1 et 8 mouvements.');}}
  const limit=mechanic==='TABATA'?planned_minutes*60:routineTimeLimit(planned_minutes);
  if(routineKnownSeconds(routine)>limit)throw new Error('Les temps prescrits dépassent la durée prévue. Ajuste la durée (30 min maximum) ou les prescriptions.');
  return routine;
}
export function localRoutineDate(date=new Date()){
  return [date.getFullYear(),String(date.getMonth()+1).padStart(2,'0'),String(date.getDate()).padStart(2,'0')].join('-');
}
export function buildRoutineDayRows(routines,realizations,date=new Date(),checkpoint=null){
  const done=new Set((realizations??[]).filter(r=>r.local_date===localRoutineDate(date)).map(r=>r.routine_id));
  const active=checkpoint?.routine?.id;
  return (routines??[]).filter(r=>done.has(r.id)||(!r.archived_at&&(r.id===active||(r.recurrence_days??[]).includes(date.getDay()))))
    .map(r=>({id:r.id,name:r.name,plannedMinutes:r.planned_minutes,completed:done.has(r.id),active:!r.archived_at&&r.id===active,archived:Boolean(r.archived_at)}));
}
export function advanceRoutineSet(exercises,index,setNumber){
  if(!exercises[index])throw new Error('Exercice indisponible.');
  if(setNumber<exercises[index].sets)return {index,setNumber:setNumber+1,finished:false};
  if(index+1<exercises.length)return {index:index+1,setNumber:1,finished:false};
  return {index,setNumber,finished:true};
}

function workStep(routine,index=0,setNumber=1,round=1,side=null){
 const units=executionUnitsAt(routine,index,setNumber,round);
 const unit=side==null?units[0]:units.find(u=>u.side===side);
 if(!unit)throw new Error('Côté de reprise incompatible.');
 return {index,setNumber,round,phase:'work',remaining:unit.seconds??null,...(unit.side?{side:unit.side}:{})};
}
export function routineStepWorkSeconds(routine,step){return executionUnitsAt(routine,step.index,step.setNumber,step.round).find(u=>(u.side??null)===(step.side??null))?.seconds??null;}
export function initialRoutineStep(routine){return workStep(routine,isBlockTabata(routine)?tabataIndexForCycle(routine,1):0);}
function doneStep(s){return {...s,phase:'done',remaining:null};}
function nextStation(r,s){
 if(s.index+1<r.exercises.length)return workStep(r,s.index+1,1,s.round);
 if(s.round<r.parameters.rounds)return workStep(r,0,1,s.round+1);
 return doneStep(s);
}
export function advanceRoutinePhase(r,s){
 if(s.phase==='done')return s;
 const p=r.parameters??{};
 if(isIntervalRoutine(r.mechanic)){
   if(s.phase==='work'&&r.exercises[s.index].execution_side_mode==='split_interval'&&s.side==='left')return workStep(r,s.index,s.setNumber,s.round,'right');
   if(s.phase==='work'&&p.rest_seconds>0)return {...s,phase:'rest',remaining:p.rest_seconds};
   if(isBlockTabata(r)){const cycle=s.round+1;return cycle>p.blocks*8?doneStep(s):workStep(r,tabataIndexForCycle(r,cycle),1,cycle);}
   return nextStation(r,s);
 }
 const e=r.exercises[s.index];
 if(e.execution_side_mode==='successive'){
   if(s.phase==='rest'&&s.restKind==='side')return workStep(r,s.index,s.setNumber,s.round,'right');
   if(s.phase==='work'&&s.side==='left'){const rest=executionUnitsAt(r,s.index,s.setNumber,s.round)[0].restSeconds;return rest>0?{...s,phase:'rest',restKind:'side',remaining:rest}:workStep(r,s.index,s.setNumber,s.round,'right');}
 }
 if(r.mechanic==='CIRCUIT'){
   if(s.phase==='rest')return workStep(r,0,1,s.round+1);
   if(s.index+1<r.exercises.length)return workStep(r,s.index+1,1,s.round);
   if(s.round>=p.rounds)return doneStep(s);
   return p.rest_seconds>0?{...s,phase:'rest',remaining:p.rest_seconds}:workStep(r,0,1,s.round+1);
 }
 const recovery=routineSetRecoverySeconds(r,s.index);
 if(s.phase==='work'&&s.setNumber<e.sets&&recovery>0)return {...s,phase:'rest',restKind:'set',remaining:recovery};
 const next=advanceRoutineSet(r.exercises,s.index,s.setNumber);
 return next.finished?doneStep(s):workStep(r,next.index,next.setNumber,1);
}
export function consumeRoutineSeconds(r,s,seconds){
 let remaining=Math.max(0,Math.floor(seconds)),state=s;
 while(remaining>0&&state.phase!=='done'&&state.remaining!=null){
   if(remaining<state.remaining)return {...state,remaining:state.remaining-remaining};
   remaining-=state.remaining;state=advanceRoutinePhase(r,state);
   // Holds are individually initiated; do not silently credit the next hold.
   if(!isIntervalRoutine(r.mechanic)&&state.phase==='work')return state;
 }
 return state;
}
export function validRoutineCheckpoint(value,date=new Date()){
 try{
   if(value?.version!==2||value.local_date!==localRoutineDate(date)||typeof value.routine?.id!=='string')return null;
   const r={...value.routine,...normalizeRoutineDraft(value.routine)},s=value.step;
   const fixed=isBlockTabata(r),totalRounds=fixed?r.parameters.blocks*8:(r.parameters.rounds??1);
   if(!s||!['work','rest','done'].includes(s.phase)||!Number.isInteger(s.index)||s.index<0||s.index>=r.exercises.length||
      !Number.isInteger(s.round)||s.round<1||s.round>totalRounds||!Number.isInteger(s.setNumber)||s.setNumber<1||s.setNumber>(r.exercises[s.index].sets??1))return null;
   if(fixed&&(s.index!==tabataIndexForCycle(r,s.round)||s.setNumber!==1))return null;
   const e=r.exercises[s.index],mode=e.execution_side_mode;
   if(mode==='successive'||mode==='split_interval'){if(!['left','right'].includes(s.side)||((s.phase==='done'||(s.phase==='rest'&&s.restKind!=='side'))&&s.side!=='right'))return null;}
   else {const expectedSide=executionUnitsAt(r,s.index,s.setNumber,s.round)[0].side??null;if((s.side??null)!==expectedSide)return null;}
   if(s.restKind!=null&&(s.phase!=='rest'||!['side','set'].includes(s.restKind)))return null;
   if(s.restKind==='side'&&(mode!=='successive'||s.side!=='left'))return null;
   if(s.restKind==='set'&&(r.mechanic!=='SETS_REPS'||s.setNumber>=e.sets))return null;
   if(s.phase==='done'){if(s.remaining!==null||s.index!==(fixed?tabataIndexForCycle(r,totalRounds):r.exercises.length-1)||s.round!==totalRounds||s.setNumber!==(r.exercises[s.index].sets??1))return null;}
   else if(s.phase==='rest'&&s.restKind==='side'){
     if(!Number.isInteger(s.remaining)||s.remaining<1||s.remaining>e.rest_between_sides_seconds)return null;
   }else if(s.phase==='rest'&&s.restKind==='set'){
     const maximum=routineSetRecoverySeconds(r,s.index);
     if(!Number.isInteger(s.remaining)||s.remaining<1||s.remaining>maximum)return null;
   }else if(s.phase==='rest'){
     if(!r.parameters.rest_seconds||!Number.isInteger(s.remaining)||s.remaining<1||s.remaining>r.parameters.rest_seconds||
       (!isIntervalRoutine(r.mechanic)&&(r.mechanic!=='CIRCUIT'||s.index!==r.exercises.length-1||s.round>=r.parameters.rounds)))return null;
   }else{
     const expected=(executionUnitsAt(r,s.index,s.setNumber,s.round).find(u=>(u.side??null)===(s.side??null))?.seconds)??null;
     if(expected===null?s.remaining!==null:(!Number.isInteger(s.remaining)||s.remaining<1||s.remaining>expected))return null;
   }
   return {version:2,local_date:value.local_date,routine:r,step:s};
 }catch{return null;}
}

// Editorial guidance only, no dose inference or catalogue mutation.
const ROUTINE_CATALOG_GUIDANCE=Object.freeze({
  "EX160": "Choisis les répétitions ou le maintien, puis précise si le travail est total ou par côté. La dose n’est pas déduite du mouvement.",
  "EX162": "Choisis les répétitions ou le maintien, puis précise si le travail est total ou par côté. La dose n’est pas déduite du mouvement.",
  "EX159": "Choisis un maintien si tu réalises la posture statique, ou des répétitions si tu réalises une variante dynamique.",
  "EX161": "Si ta prescription indique un temps par jambe, sélectionne « Deux côtés successifs ». Pour un seul côté, sélectionne le côté prévu.",
  "EX163": "Si ta prescription indique un temps par jambe, sélectionne « Deux côtés successifs ». Pour un seul côté, sélectionne le côté prévu.",
  "EX519": "Si ta prescription indique un temps par jambe, sélectionne « Deux côtés successifs ». Pour un seul côté, sélectionne le côté prévu.",
  "EX520": "Si ta prescription indique un temps par jambe, sélectionne « Deux côtés successifs ». Pour un seul côté, sélectionne le côté prévu.",
  "EX153": "Distingue les répétitions en alternant les côtés du travail successif d’un côté puis de l’autre. Indique la quantité prévue, pas une quantité doublée automatiquement.",
  "EX517": "Distingue les répétitions en alternant les côtés du travail successif d’un côté puis de l’autre. Indique la quantité prévue, pas une quantité doublée automatiquement.",
  "EX518": "Distingue les répétitions en alternant les côtés du travail successif d’un côté puis de l’autre. Indique la quantité prévue, pas une quantité doublée automatiquement.",
  "EXW008": "Distingue les répétitions en alternant les côtés du travail successif d’un côté puis de l’autre. Indique la quantité prévue, pas une quantité doublée automatiquement.",
  "EX166": "Distingue les répétitions en alternant les côtés du travail successif d’un côté puis de l’autre. Indique la quantité prévue, pas une quantité doublée automatiquement.",
  "EX474": "La fiche prévoit de changer de jambe à chaque série. Choisis cette modalité si elle correspond à ta routine.",
  "EX040": "La position asymétrique de la kettlebell ne rend pas le squat unilatéral. Ne double pas les répétitions sans prescription distincte.",
  "GYM008": "Vérifie si ta variante utilise un membre ou les deux. Choisis ensuite la portée de la dose prescrite.",
  "GYM021": "Vérifie si ta variante utilise un membre ou les deux. Choisis ensuite la portée de la dose prescrite.",
  "GYM013": "Vérifie si ta variante utilise un membre ou les deux. Choisis ensuite la portée de la dose prescrite.",
  "EXW028": "Vérifie si ta variante utilise un membre ou les deux. Choisis ensuite la portée de la dose prescrite.",
  "EX481": "La fiche indique d’alterner les côtés sans préciser quand. Choisis l’alternance entre séries ou le travail successif selon ta prescription.",
  "EX551": "La fiche décrit une suspension. Un maintien ne doit pas être doublé simplement parce que les deux bras travaillent.",
  "EX426": "Le côté de la hanche et le sens de rotation sont deux choses distinctes. Précise le sens dans ta consigne personnelle ; ne le compte pas comme un côté supplémentaire.",
  "EX432": "Les pas latéraux ne sont ni des mètres ni des répétitions par jambe. Si tu as une distance prescrite, indique-la explicitement ; sinon conserve le comptage prévu.",
  "EXW026": "Distingue les pas de marche et le changement de bras. Choisis une quantité totale ou une quantité par bras si elle est prescrite.",
  "EXW032": "Un sens de déplacement ou de rotation n’est pas un côté anatomique. Ne sélectionne pas « par côté » uniquement pour changer de sens.",
  "EXW034": "Un sens de déplacement ou de rotation n’est pas un côté anatomique. Ne sélectionne pas « par côté » uniquement pour changer de sens.",
  "EXW035": "Un sens de déplacement ou de rotation n’est pas un côté anatomique. Ne sélectionne pas « par côté » uniquement pour changer de sens.",
  "EXW039": "Un sens de déplacement ou de rotation n’est pas un côté anatomique. Ne sélectionne pas « par côté » uniquement pour changer de sens.",
  "EXW037": "La fiche ne définit pas de prescription détaillée par sens. Garde la consigne validée pour ton mouvement ; aucune nouvelle rotation n’est proposée ici.",
  "EXW011": "La fiche enchaîne Y, T et W. Choisis « Comptage » : un cycle correspond à l’enchaînement Y + T + W.",
  "EX583": "Barreaux et traversées sont des unités spécifiques. Sélectionne le comptage puis les barreaux ou traversées ; aucune conversion en mètres ou répétitions."
});
export function routineCatalogGuidance(exerciseId){return Object.prototype.hasOwnProperty.call(ROUTINE_CATALOG_GUIDANCE,exerciseId)?ROUTINE_CATALOG_GUIDANCE[exerciseId]:'';}
