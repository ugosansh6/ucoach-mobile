const fs=require('node:fs'),assert=require('node:assert/strict');
const model=fs.readFileSync('src/utils/sessionOverviewPresentation.js','utf8');
const m=new Function(model.replace(/export /g,'')+';return {overviewRegions,overviewEquipment,overviewCanChangeWod,overviewWodTarget,duration,minutes,timeline,summary,dose,briefingText,defaultOpen,timelineFocusStyle,overviewTimeSummary,overviewComposerTransitionReserve}')();
assert.equal(m.overviewRegions({meta:{target_regions:['Upper','Back','Core']}}),'Haut du corps · Dos · Abdos/gainage');
assert.equal(m.overviewRegions({meta:{composer_preferences:{preferred_regions:[]},target_region:'Full Body'}}),'');
assert.equal(m.overviewRegions({preparationSnapshot:{dayPreferredRegions:['Upper','Lower'],region:'Full Body'}}),'Haut du corps · Jambes');
assert.equal(m.overviewRegions({meta:{target_region:'Lower'}}),'Jambes');
assert.equal(m.overviewRegions({title:'Full Body'}),'');
assert.deepEqual(m.timeline([{key:'warmup',duration:10},{key:'strength',duration:45},{key:'cardio',duration:20}]).map(x=>x.start),[0,10,55]);
assert.deepEqual(m.timeline([{key:'warmup',duration:null},{key:'skill',duration:5}]).map(x=>x.start),[0,null]);
assert.equal(m.minutes(null),null);
assert.equal(m.minutes(0),'0 min');
assert.equal(m.summary({key:'wod',exercises:[{},{}]},true),'À découvrir pendant la séance');
const forTime={mechanic_json:{mechanic_key:'FOR_TIME',parameters:{rounds:4,cap_seconds:1200}}};
assert.equal(m.overviewWodTarget(forTime,{}),'4 tours');
assert.equal(m.overviewWodTarget({mechanic:'FOR TIME',parameters:{rounds:1}},{}),'1 tour');
assert.equal(m.overviewWodTarget({mechanic:'FOR_TIME',duration_minutes:20},{}),'Tours non renseignés');
assert.equal(m.overviewWodTarget({mechanic:'FOR_TIME',parameters:{rounds:0}},{}),'Tours non renseignés');
assert.equal(m.overviewWodTarget({mechanic:'FOR_TIME',parameters:{rounds:true}},{}),'Tours non renseignés');
assert.equal(m.overviewWodTarget({mechanic:'FOR_TIME'},{blocks:{wod:{mechanic:'FOR_TIME',parameters:{rounds:'3'}}}}),'3 tours');
assert.equal(m.overviewWodTarget({mechanic:'FOR_TIME'},{blocks:{wod:{mechanic:'CIRCUIT',parameters:{rounds:8}}}}),'Tours non renseignés');
assert.equal(m.overviewWodTarget({mechanic:'AMRAP',parameters:{rounds:99}},{}),'Maximum de tours');
assert.equal(m.overviewWodTarget({mechanic:'EMOM',parameters:{cycles:5,rounds:9}},{}),'5 cycles');
assert.equal(m.overviewWodTarget({mechanic:'CIRCUIT',parameters:{rounds:3}},{}),'3 tours');
assert.equal(m.overviewWodTarget({mechanic:'HIIT',parameters:{rounds:2}},{}),'2 tours');
assert.equal(m.overviewWodTarget({mechanic:'ODD_EVEN',parameters:{cycles:4}},{}),'4 cycles');
assert.equal(m.overviewWodTarget({mechanic:'CHIPPER'},{}),'1 passage');
assert.equal(m.overviewWodTarget({mechanic:'LADDER',parameters:{rungs:4}},{}),'4 étapes');
assert.equal(m.overviewWodTarget({mechanic:'PROGRESSIVE_INTERVAL',parameters:{rounds:9}},{}),'');
assert.equal(m.summary({key:'wod',wodTarget:m.overviewWodTarget(forTime),exercises:[{},{},{}]},false),'4 tours · 3 exercices');

assert.equal(m.summary({key:'warmup',exercises:[{prescriptionJson:{warmup_rounds:3}},{}]},false),'3 tours · 2 exercices');
assert.equal(m.dose({prescription:'3 × 6 reps · 0 kg assistance',prescriptionJson:{rest_seconds:90}},'strength'),'3 × 6 reps · 0 kg assistance · Repos 90 s');
assert.equal(m.dose({prescription:'3 × 6 reps · Repos 90 s',prescriptionJson:{rest_seconds:90}},'strength'),'3 × 6 reps · Repos 90 s');
assert.equal(m.dose({prescription:'20 s',prescriptionJson:{rest_seconds:10}},'tabata'),'20 s');
assert.equal(m.defaultOpen({key:'wod'},true,false,false),false);
assert.equal(m.defaultOpen({key:'strength'},false,false,false),true);
assert.equal(m.defaultOpen({key:'warmup'},false,false,false),false);
assert.equal(m.briefingText({briefing:{text:' vrai message '}}),'vrai message');
assert.equal(m.briefingText({}), '');
assert.equal(m.overviewEquipment({overviewEquipment:['Aucun']}),'Sans matériel');
assert.equal(m.overviewEquipment({overviewEquipment:['Haltères','Haltères','Barre','Aucun']}),'Haltères · Barre');
assert.equal(m.overviewEquipment({preparationSnapshot:{equipment:['Poids du corps']}}),'');
const wod={key:'wod',exercises:[{sessionExerciseId:'wod-id',status:'pending'}]};
const workout={sessionId:'fixture',status:'generated'};
assert.equal(m.overviewCanChangeWod(workout,wod),true);
assert.equal(m.overviewCanChangeWod({...workout,wodRevealed:true,sessionStarted:true},wod),true);
for(const patch of [{wodStarted:true},{wodStartedAt:'started'},{wodRuntime:{started:true}},{wodRuntime:{finished:true}},{timedRuntimes:{wod:{started:true}}},{formatLocked:true},{sessionClosed:true},{status:'completed'},{validatedBlocks:['wod']}])assert.equal(m.overviewCanChangeWod({...workout,...patch},wod),false);
assert.equal(m.overviewCanChangeWod(workout,wod,new Set(['wod-id'])),false);
assert.equal(m.overviewCanChangeWod(workout,{...wod,key:'conditioning'}),false);
assert.equal(m.overviewCanChangeWod(workout,{...wod,exercises:[]}),false);
const sheet=fs.readFileSync('src/components/workout/SessionOverviewSheet.js','utf8');
const hero=fs.readFileSync('src/components/workout/SessionOverviewEditorial.js','utf8');
for(const code of [sheet,hero])require('@babel/parser').parse(code,{sourceType:'module',plugins:['jsx']});
for(const needle of ['const expanded=expandedBlocks[block.key]??defaultOpen(block,false,underway,active)','{expanded?<View','!recordedInstances.has(exercise.sessionExerciseId)','onSelect={applySwap}','onPress={onClose}','playerExerciseArtworkFrames(exercise)','ExerciseArtworkGallery','<SessionPlanBPanel','<ExerciseDetail'])assert.ok(sheet.includes(needle),needle);
assert.ok(hero.includes('w3_session_why_v1'));assert.ok(hero.includes('numberOfLines={expanded&&overflow?undefined:2}'));assert.ok(hero.includes('if(live)'));
assert.deepEqual(m.timelineFocusStyle('warmup',null),{height:8,opacity:1});
assert.deepEqual(m.timelineFocusStyle('warmup','warmup'),{height:14,opacity:1});
assert.deepEqual(m.timelineFocusStyle('skill','warmup'),{height:8,opacity:0.34});
assert.ok(sheet.includes('setSelectedBlock(block.key)'));
assert.ok(sheet.includes('setExpandedBlocks(old=>({...old,[key]:true}))'));
assert.ok(sheet.includes('setExpandedBlocks(old=>({...old,[block.key]:!expanded}))'));
assert.doesNotMatch(sheet,/shouldShowWodContent|maskedWod|markWorkoutWodRevealed|markWorkoutWodStarted/);
assert.ok(hero.includes('width=known?'));
assert.ok(hero.includes('accessibilityState={{selected:segment.key===selectedKey}}'));
console.log('PASS session overview presentation and wiring, timeline focus and unrestricted overview WOD');

const segments=m.timeline([{key:'unlock',duration:2},{key:'tabata',duration:4},{key:'warmup',duration:6},{key:'skill',duration:9},{key:'wod',duration:18}]);
assert.deepEqual(m.overviewTimeSummary(segments,{meta:{architecture:{transition_recovery_minutes:4,unallocated_available_minutes:2}}},45),{training:39,transition:4,remaining:2});
assert.deepEqual(m.overviewTimeSummary(segments,{meta:{architecture:{transition_recovery_minutes:6}}},45),{training:39,transition:6,remaining:0});
assert.deepEqual(m.overviewTimeSummary(segments,{meta:{architecture:{unallocated_available_minutes:6}}},45),{training:39,transition:null,remaining:6});
assert.deepEqual(m.overviewTimeSummary(segments,{meta:{architecture:{transition_recovery_minutes:8}}},45),{training:39,transition:null,remaining:null});
assert.deepEqual(m.overviewTimeSummary(segments,{},30),{training:39,transition:null,remaining:null});
assert.deepEqual(m.overviewTimeSummary(m.timeline([{key:'warmup',duration:null},{key:'wod',duration:15}]),{meta:{architecture:{transition_recovery_minutes:4}}},45),{training:null,transition:null,remaining:null});
assert.deepEqual(m.overviewTimeSummary([],{},45),{training:null,transition:null,remaining:null});
assert.deepEqual(m.overviewTimeSummary(segments,{meta:{session_architecture:{transition_budget_minutes:'4'}}},45),{training:39,transition:4,remaining:2});
assert.deepEqual(m.overviewTimeSummary(segments,{meta:{architecture:{transition_recovery_minutes:0}}},45),{training:39,transition:0,remaining:6});
assert.equal(m.overviewComposerTransitionReserve({estimated_minutes:45,architecture:{blocks:[{minutes:15},{minutes:26}]}}),4);
assert.equal(m.overviewComposerTransitionReserve({estimated_minutes:30,architecture:{blocks:[{minutes:20},{minutes:15}]}}),null);
assert.equal(m.overviewComposerTransitionReserve({estimated_minutes:45,architecture:{blocks:[{minutes:null},{minutes:26}]}}),null);
assert.equal(m.overviewComposerTransitionReserve({personal_program_version:'PERSONAL_PROGRAM_V1',estimated_minutes:45,architecture:{blocks:[{minutes:10}]}}),null);
assert.deepEqual(m.overviewTimeSummary(segments,{meta:{source:'w11_composer'},overviewComposerTransitionMinutes:4,rawBlocks:[{duration_minutes:18,mechanic_json:{source:'W11_COMPOSER_DAY_J',parameters:{duration_minutes:18,transition_budget_minutes:2}}}]},45),{training:39,transition:6,remaining:0});
assert.match(fs.readFileSync('src/services/workoutService.js','utf8'),/overviewComposerTransitionReserve\(data.planning_context_json\?\.composer_draft\)/);
assert.equal(m.defaultOpen({key:'wod'},false,false,false),true);
assert.match(sheet,/primaryButtonText:\{fontFamily:'Manrope_600SemiBold'/);
assert.match(sheet,/title:\{fontFamily:'BebasNeue_400Regular'/);
assert.match(sheet,/blockTitle:\{[^}]*fontFamily:'BebasNeue_400Regular'/);
assert.doesNotMatch(hero,/hero:\{[^}]*borderWidth/);
console.log('PASS duration reconciliation and unknown/stale data, authored reserve, and display type');

// Execute the real rendered overview with simulated native elements; no lifecycle calls.
const {transformSync}=require('esbuild');
const ux=fs.readFileSync('src/constants/uxTheme.js','utf8');
const themes=new Function(ux.replace(/export /g,'')+';return ugerodThemes;')();
const jsx=(type,props)=>({type,props});
let palette,isDark,fixture;
let state=[],index=0;
const native={StyleSheet:{create:s=>s},Text:'Text',View:'View',Pressable:'Pressable',Modal:'Modal',SafeAreaView:'SafeAreaView',ScrollView:'ScrollView'};
const react={useState(value){const i=index++; if(!(i in state))state[i]=typeof value==='function'?value():value;return [state[i],next=>{state[i]=typeof next==='function'?next(state[i]):next}]},useMemo:fn=>fn(),useCallback:fn=>fn,useEffect(){},useRef:v=>({current:v})};
const mocks={
 'react':react,'react-native':native,'react/jsx-runtime':{jsx,jsxs:jsx},'@expo/vector-icons':{Ionicons:'Ionicons'},
 '../../contexts/UgerodThemeContext':{useUgerodTheme:()=>({colors:palette,isDark})},
 '../../contexts/WorkoutContext':{useWorkout:()=>({workout:fixture,setGeneratedWorkoutPreservingProgress(){}})},
 '../../contexts/ExerciseNameContext':{useExerciseNamePreference:()=>({mode:'bilingual'})},
 '../../utils/sessionOverviewPresentation':m,
 '../../utils/exerciseArtwork':{playerExerciseArtworkFrames:()=>[]},
 '../../utils/exerciseNames':{resolveExerciseNames:e=>({primary:e.name})},
 '../../utils/workoutSwapChoices':{workoutSwapTiming:()=>null},
 '../../utils/composerPlayerProgress':{composerSwapProtectedInstanceIds:()=>['done'],composerCanSwapFutureWodStation:()=>false},
 './SessionOverviewEditorial':{SessionOverviewHero:'Hero',SessionOverviewTimeline:'Timeline',useOverviewBriefing:()=>({text:''})},
 '../../services/exerciseService':{}, '../../services/workoutService':{}, '../../services/environmentSessionRuntimeService':{}, '../../services/composerPlayerProgressService':{},
 './WorkoutSwapSheet':'Swap','./SessionFormatSheet':'FormatSheet','./SessionPlanBPanel':'PlanB','../exercises/ExerciseDetail':'Detail','../exercises/ExerciseName':'Name','../exercises/ExerciseArtwork':'Art','../exercises/ExerciseArtworkGallery':'Gallery',
};
const mod={exports:{}};
new Function('require','module','exports',transformSync(sheet,{loader:'jsx',format:'cjs',jsx:'automatic'}).code)(
 name=>{assert.ok(Object.hasOwn(mocks,name),name);return mocks[name]},mod,mod.exports);
function elements(n){if(Array.isArray(n))return n.flatMap(elements);if(!n||typeof n!=='object'||!n.props)return [];return [n,...elements(n.props.children)]}
for(const mode of ['light','dark']){
 palette=themes[mode].colors; isDark=mode==='dark';
 for(const env of ['HOME','BOX','GYM','OUTDOOR']){
  fixture={sessionId:'fixture',overviewEquipment:['Barre','Haltères'],meta:{source:'c4_auto',environment_code:env,architecture:{transition_recovery_minutes:4}},plannedDuration:45,format:'FOR TIME',wodRevealed:false,rawBlocks:[{block_key:'warmup',duration_minutes:6},{block_key:'wod',duration_minutes:33,mechanic_json:{mechanic_key:'FOR_TIME',parameters:{rounds:4,cap_seconds:1980}}}],exercises:[
   {id:'EX01',name:'Warm-up example',sessionExerciseId:'done',blockKey:'warmup',prescription:'2 × 10 reps'},
   {id:'EX02',name:'WOD example',sessionExerciseId:'pending',blockKey:'wod',prescription:'10 reps'}]};
  state=[];index=0;let closed=0;
  let all=elements(mod.exports.default({visible:true,lifecycleReady:true,onClose:()=>closed++}));
  const textNode=t=>all.find(n=>n.type==='Text'&&n.props.children===t);
  const heroProps=all.find(n=>n.type==='Hero').props;
  assert.equal(heroProps.equipment,'Barre · Haltères');
  const formatButton=all.find(n=>n.type==='Pressable'&&n.props.accessibilityLabel==='Modifier la mécanique du WOD');
  assert.ok(formatButton);formatButton.props.onPress();
  index=0;all=elements(mod.exports.default({visible:true,lifecycleReady:true,onClose:()=>closed++}));
  const formatSheet=all.find(n=>n.type==='FormatSheet');
  assert.ok(formatSheet?.props.visible);formatSheet.props.onClose();
  index=0;all=elements(mod.exports.default({visible:true,lifecycleReady:true,onClose:()=>closed++}));
  assert.ok(!all.some(n=>n.type==='FormatSheet'));
  assert.ok(textNode('39 min'));assert.ok(textNode('Temps d’entraînement'));
  assert.ok(textNode('FOR TIME'));assert.ok(textNode('4 tours · 1 exercice'));assert.ok(textNode('WOD example'));
  assert.ok(all.some(n=>n.type==='Pressable'&&n.props.accessibilityLabel==='Remplacer WOD example'));
  assert.ok(!all.some(n=>n.type==='Pressable'&&n.props.accessibilityLabel==='Remplacer Warm-up example'));
  assert.equal(textNode('Voir le premier bloc').props.style[0].fontFamily,'Manrope_600SemiBold');
  const footer=all.find(n=>n.type==='Pressable'&&elements(n).includes(textNode('Voir le premier bloc')));
  footer.props.onPress();assert.equal(closed,1);
  const wodHeader=all.find(n=>n.type==='Pressable'&&n.props.accessibilityLabel?.startsWith('WOD,'));
  assert.equal(wodHeader.props.accessibilityState.expanded,true);
  wodHeader.props.onPress();index=0;all=elements(mod.exports.default({visible:true,lifecycleReady:true,onClose(){}}));
  assert.ok(!textNode('WOD example'));assert.ok(textNode('4 tours · 1 exercice'));
  assert.equal(all.find(n=>n.type==='Pressable'&&n.props.accessibilityLabel?.startsWith('WOD,')).props.accessibilityState.expanded,false);
  const original=fixture;
  fixture={...fixture,format:'EMOM',rawBlocks:[fixture.rawBlocks[0],{...fixture.rawBlocks[1],mechanic_json:{mechanic_key:'EMOM',parameters:{cycles:5}}}]};
  index=0;all=elements(mod.exports.default({visible:true,lifecycleReady:true,onClose(){}}));
  assert.ok(textNode('5 cycles · 1 exercice'));assert.ok(!textNode('4 tours · 1 exercice'));
  fixture=original;
  // A collapsed WOD still exposes the action; a started or locked WOD never does.
  assert.ok(all.some(n=>n.type==='Pressable'&&n.props.accessibilityLabel==='Modifier la mécanique du WOD'));
  for(const flags of [{wodStarted:true},{wodRuntime:{started:true}},{formatLocked:true},{sessionClosed:true}]){
   const before=fixture;fixture={...fixture,...flags};state=[];index=0;
   all=elements(mod.exports.default({visible:true,lifecycleReady:true,onClose(){}}));
   assert.ok(!all.some(n=>n.type==='Pressable'&&n.props.accessibilityLabel==='Modifier la mécanique du WOD'));
   fixture=before;
  }
 }
 console.log('PASS real overview JSX: four environments, '+mode+', WOD toggle, action and protected movement');
}


// Real header: photo/metadata are centered; the coach is outside the photo.
const editorialMod={exports:{}};
const editorialNative={...native,Image:'Image',StyleSheet:{create:x=>x,absoluteFillObject:{},absoluteFill:{}}};
const editorialMocks={...mocks,'react-native':editorialNative,'expo-linear-gradient':{LinearGradient:'Gradient'},
 '../../lib/supabase':{},'../../utils/editorialPhotos':{ENVIRONMENT_PHOTOS:{BOX:'photo'}}};
new Function('require','module','exports',transformSync(hero,{loader:'jsx',format:'cjs',jsx:'automatic'}).code)(
 name=>{assert.ok(Object.hasOwn(editorialMocks,name),name);return editorialMocks[name]},editorialMod,editorialMod.exports);
for(const mode of ['light','dark']){
 state=[];index=0;
 const tree=editorialMod.exports.SessionOverviewHero({colors:themes[mode].colors,environment:'BOX',duration:45,location:'Box',regions:'Haut du corps · Dos',equipment:'Barre · Haltères',briefing:{text:'Mot réel du coach'}});
 const nodes=elements(tree), title=nodes.find(n=>n.type==='Text'&&n.props.children==='45 MIN');
 assert.equal(title.props.style[0].textAlign,'center');
 assert.ok(nodes.some(n=>n.type==='Text'&&n.props.children==='Matériel disponible : Barre · Haltères'));
 const photoHeader=tree.props.children[0];
 assert.ok(!elements(photoHeader).some(n=>typeof n.type==='function'&&n.props.note==='Mot réel du coach'));
 assert.ok(elements(tree.props.children[1]).some(n=>n.props.note==='Mot réel du coach'));
}
console.log('PASS centered metadata and independent coach, both themes');

// Exercise the actual shared selector with mock Edge responses, without touching DEV sessions.
async function testFormatSelector(){
 const source=fs.readFileSync('src/components/workout/SessionFormatSheet.js','utf8');
 const valid={option_id:'EMOM',mechanic:'EMOM',selectable:true,classification:'FINAL_VALIDATION_ON_SELECTION'};
 const current={option_id:'AMRAP',mechanic:'AMRAP',current:true,selectable:false};
 const unavailable={option_id:'FOR_TIME',mechanic:'FOR_TIME',selectable:false,classification:'PREMIUM_REQUIRED'};
 for(const env of ['HOME','BOX','GYM','OUTDOOR']){
  const events=[];let values=[],refs=[],effects=[],ix=0,refreshFails=false,denied=false,lock=false,closed=0;
  let applied=null;
  const w={sessionId:'fixture',meta:{environment_code:env},format:'AMRAP',preparationSnapshot:{equipment:['Barre']},validatedBlocks:['warmup']};
  const React={useState(v){let pos=ix++;if(!(pos in values))values[pos]=typeof v==='function'?v():v;return [values[pos],next=>values[pos]=typeof next==='function'?next(values[pos]):next]},useRef(v){let pos=ix++;return refs[pos]??(refs[pos]={current:v})},useEffect(fn){effects.push(fn)},useCallback:fn=>fn,useMemo:fn=>fn()};
  const fm={
   ...mocks,react:React,'react-native':{...native,ActivityIndicator:'ActivityIndicator'},
   '../creation/MechanicCarousel':{MechanicSignature:'MechanicSignature'},
   '../../contexts/UgerodThemeContext':{useUgerodTheme:()=>({colors:themes.dark.colors})},
   '../../contexts/WorkoutContext':{useWorkout:()=>({workout:w,setGeneratedWorkoutPreservingProgress:(next,flags)=>{events.push('apply');applied={next,flags}}})},
   '../../services/composerPlayerProgressService':{checkpointComposerPlayerProgress:async()=>events.push('checkpoint')},
   '../../services/environmentSessionRuntimeService':{hydrateEnvironmentSessionExerciseIds:async refreshed=>{events.push('hydrate');return refreshed}},
   '../../services/sessionMutationService':{
    getWorkoutFormatOptions:async()=>{events.push('options');return {options:[current,valid,unavailable],formatLocked:lock}},
    changeWorkoutFormat:async args=>{events.push('mutate');assert.equal(args.sessionId,'fixture');assert.equal(args.mechanic,'EMOM');if(denied)throw Object.assign(new Error('Refus moteur'),{classification:'NOT_RECOMMENDED'});return {mutated:true,format_change_count:1,remaining_format_changes:2}},
    reloadWorkoutSession:async args=>{events.push('reload');assert.equal(args.confirmComposerProgressRebase,true);if(refreshFails)throw Error('offline');return {...w,format:'EMOM',exercises:[]}},
   }
  };
  const mod={exports:{}};
  new Function('require','module','exports',transformSync(source,{loader:'jsx',format:'cjs',jsx:'automatic'}).code)(
    name=>{assert.ok(Object.hasOwn(fm,name),name);return fm[name]},mod,mod.exports);
  function render(){ix=0;effects=[];return elements(mod.exports.default({visible:true,onClose:()=>closed++}));}
  function option(nodes,id){return nodes.find(n=>n.type==='Pressable'&&elements(n).some(t=>t.type==='Text'&&t.props.children===id));}
  render();effects[0]();await new Promise(r=>setImmediate(r));
  let nodes=render();
  assert.ok(option(nodes,'AMRAP').props.disabled);
  assert.ok(elements(option(nodes,'AMRAP')).some(n=>n.type==='MechanicSignature'&&n.props.mechanic==='AMRAP'&&n.props.compact));
  assert.ok(option(nodes,'FOR_TIME').props.disabled);
  assert.equal(option(nodes,'EMOM').props.disabled,false);
  // A refused candidate must not reload, apply, or consume a second client mutation.
  if(env==='HOME'){
   denied=true;await option(nodes,'EMOM').props.onPress();nodes=render();
   assert.ok(option(nodes,'EMOM').props.disabled);assert.equal(applied,null);assert.equal(closed,0);
   assert.deepEqual(events,['options','checkpoint','mutate']);continue;
  }
  // If the server commits but reload fails, retry only reload (never re-submit).
  if(env==='OUTDOOR')refreshFails=true;
  await option(nodes,'EMOM').props.onPress();
  if(refreshFails){
   assert.equal(applied,null);assert.equal(closed,0);
   nodes=render();assert.ok(option(nodes,'EMOM').props.disabled);
   refreshFails=false;
   const retry=nodes.find(n=>n.type==='Pressable'&&elements(n).some(t=>t.type==='Text'&&t.props.children==='Recharger la séance'));
   assert.ok(retry);await retry.props.onPress();
   assert.equal(events.filter(x=>x==='mutate').length,1);
  }
  assert.equal(closed,1);assert.equal(applied.next.format,'EMOM');
  assert.equal(applied.next.formatChangeCount,1);assert.equal(applied.next.remainingFormatChanges,2);
  assert.equal(applied.flags.resetUnstartedWodRuntime,true);
  assert.ok(events.indexOf('checkpoint')<events.indexOf('mutate'));
  assert.ok(events.indexOf('mutate')<events.indexOf('reload'));
  assert.ok(events.indexOf('reload')<events.indexOf('apply'));
  assert.equal(events.includes('hydrate'),['GYM','OUTDOOR'].includes(env));
 }
 console.log('PASS shared format sheet: options, denial, select/checkpoint/reload, specialized hydration, retry without resubmission');
}
testFormatSelector().catch(error=>{console.error(error);process.exitCode=1;});
