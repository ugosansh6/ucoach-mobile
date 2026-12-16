const fs=require('node:fs'),assert=require('node:assert/strict');
const model=fs.readFileSync('src/utils/sessionOverviewPresentation.js','utf8');
const m=new Function(model.replace(/export /g,'')+';return {overviewRegions,duration,minutes,timeline,summary,dose,briefingText,defaultOpen,timelineFocusStyle,overviewTimeSummary,overviewComposerTransitionReserve}')();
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
assert.equal(m.summary({key:'warmup',exercises:[{prescriptionJson:{warmup_rounds:3}},{}]},false),'3 tours · 2 exercices');
assert.equal(m.dose({prescription:'3 × 6 reps · 0 kg assistance',prescriptionJson:{rest_seconds:90}},'strength'),'3 × 6 reps · 0 kg assistance · Repos 90 s');
assert.equal(m.dose({prescription:'3 × 6 reps · Repos 90 s',prescriptionJson:{rest_seconds:90}},'strength'),'3 × 6 reps · Repos 90 s');
assert.equal(m.dose({prescription:'20 s',prescriptionJson:{rest_seconds:10}},'tabata'),'20 s');
assert.equal(m.defaultOpen({key:'wod'},true,false,false),false);
assert.equal(m.defaultOpen({key:'strength'},false,false,false),true);
assert.equal(m.defaultOpen({key:'warmup'},false,false,false),false);
assert.equal(m.briefingText({briefing:{text:' vrai message '}}),'vrai message');
assert.equal(m.briefingText({}), '');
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
 './WorkoutSwapSheet':'Swap','./SessionPlanBPanel':'PlanB','../exercises/ExerciseDetail':'Detail','../exercises/ExerciseName':'Name','../exercises/ExerciseArtwork':'Art','../exercises/ExerciseArtworkGallery':'Gallery',
};
const mod={exports:{}};
new Function('require','module','exports',transformSync(sheet,{loader:'jsx',format:'cjs',jsx:'automatic'}).code)(
 name=>{assert.ok(Object.hasOwn(mocks,name),name);return mocks[name]},mod,mod.exports);
function elements(n){if(Array.isArray(n))return n.flatMap(elements);if(!n||typeof n!=='object'||!n.props)return [];return [n,...elements(n.props.children)]}
for(const mode of ['light','dark']){
 palette=themes[mode].colors; isDark=mode==='dark';
 for(const env of ['HOME','BOX','GYM','OUTDOOR']){
  fixture={meta:{source:'c4_auto',environment_code:env,architecture:{transition_recovery_minutes:4}},plannedDuration:45,format:'AMRAP',wodRevealed:false,rawBlocks:[{block_key:'warmup',duration_minutes:6},{block_key:'wod',duration_minutes:33}],exercises:[
   {id:'EX01',name:'Warm-up example',sessionExerciseId:'done',blockKey:'warmup',prescription:'2 × 10 reps'},
   {id:'EX02',name:'WOD example',sessionExerciseId:'pending',blockKey:'wod',prescription:'10 reps'}]};
  state=[];index=0;let closed=0;
  let all=elements(mod.exports.default({visible:true,lifecycleReady:true,onClose:()=>closed++}));
  const textNode=t=>all.find(n=>n.type==='Text'&&n.props.children===t);
  assert.ok(textNode('39 min'));assert.ok(textNode('Temps d’entraînement'));
  assert.ok(textNode('AMRAP'));assert.ok(textNode('WOD example'));
  assert.ok(all.some(n=>n.type==='Pressable'&&n.props.accessibilityLabel==='Remplacer WOD example'));
  assert.ok(!all.some(n=>n.type==='Pressable'&&n.props.accessibilityLabel==='Remplacer Warm-up example'));
  assert.equal(textNode('Voir le premier bloc').props.style[0].fontFamily,'Manrope_600SemiBold');
  const footer=all.find(n=>n.type==='Pressable'&&elements(n).includes(textNode('Voir le premier bloc')));
  footer.props.onPress();assert.equal(closed,1);
  const wodHeader=all.find(n=>n.type==='Pressable'&&n.props.accessibilityLabel?.startsWith('WOD,'));
  assert.equal(wodHeader.props.accessibilityState.expanded,true);
  wodHeader.props.onPress();index=0;all=elements(mod.exports.default({visible:true,lifecycleReady:true,onClose(){}}));
  assert.ok(!textNode('WOD example'));
  assert.equal(all.find(n=>n.type==='Pressable'&&n.props.accessibilityLabel?.startsWith('WOD,')).props.accessibilityState.expanded,false);
 }
 console.log('PASS real overview JSX: four environments, '+mode+', WOD toggle, action and protected movement');
}
