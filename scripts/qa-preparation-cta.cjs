#!/usr/bin/env node
'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const source = fs.readFileSync(path.join(__dirname, '../src/utils/preparationPrimaryActionLabel.js'), 'utf8');
const fn = new Function(source.replaceAll('export function ', 'function ') + '\nreturn preparationPrimaryActionLabel;')();
assert.equal(fn({ hasComposer: true, canGenerate: true }), 'LANCER LA SÉANCE');
assert.equal(fn({ hasComposer: true, canGenerate: false }), 'FINALISER LA SÉANCE');
assert.equal(fn({ hasComposer: false, canGenerate: true }), 'Voir ma séance');
assert.equal(fn({ hasComposer: false, canGenerate: false }), 'Voir ma séance');
const prep = fs.readFileSync(path.join(__dirname, '../src/workout/PreparationCheckinV4.js'), 'utf8');
assert.match(prep, /preparationPrimaryActionLabel\(\{ hasComposer: Boolean\(todayComposer\), canGenerate \}\)/);
assert.match(prep, /const canGenerate\s*=\s*!equipmentLoading\s*&&\s*!composerLoading\s*&&\s*!composerReadError\s*&&\s*!composerSelectionRequired\s*&&\s*equipmentConfirmed\s*&&\s*painConfirmedToday\s*&&\s*outdoorContextComplete/);
assert.match(prep,/import \{ DurationControl, PhotoChoiceGrid \} from '\.\.\/components\/creation\/CreationFrameControls'/);
assert.doesNotMatch(prep,/function DurationControl\(|PanResponder/);
assert.match(prep,/<DurationControl[\s\S]*?value=\{duration\}[\s\S]*?updatePreparation\(\{ duration: next \}\)[\s\S]*?durations=\{DURATIONS\}/);
assert.match(prep,/<ComposerMuscleSelector values=\{preferredRegions\} onChange=\{\(regions\) => updatePreparation\(dailyRegionPatch\(regions\)\)\}[^>]*regionToggle=\{toggleDailyRegion\} readOnly=\{Boolean\(todayComposer\)\}[^>]*use3D character=\{mannequinCharacter\} isDark=\{isDark\} stacked/);
assert.match(prep,/readDailyRegions\(preparation\)/);
assert.match(prep,/dayPreferredRegions: null/);
assert.match(prep,/todayComposer \? \{ region: focus \} : dailyRegionPatch\(preferredRegions\)/);
assert.doesNotMatch(prep,/UGEROD préparera une séance corps entier/);
const generation=fs.readFileSync(path.join(__dirname,'../src/services/workoutGenerationService.js'),'utf8');
assert.match(generation,/target_region: preparation\?\.region \?\? null/);
assert.match(generation,/preferred_regions: regions/);
assert.match(generation,/p_preferred_regions: regions/);
assert.match(prep,/profile\?\.gender === 'female' \? 'female' : 'male'/);
const selector=fs.readFileSync(path.join(__dirname,'../src/workout/ComposerMuscleSelector.js'),'utf8');
assert.match(selector,/use3D = false/);
assert.match(selector,/<CatalogueMuscleMap compact=\{!stacked\} training=\{stacked\} character=\{character\} primary=\{primary\} secondary=\{secondary\}/);
assert.match(selector,/onMusclePress=\{readOnly \? undefined : selectMuscle\}/);
assert.match(selector,/regionToggle\(selectedRegions, next\)/);
assert.match(selector,/regionToggle\(selectedRegions, category\)/);
assert.match(selector,/fallback=\{fallbackMap\}/);
assert.match(selector,/onChange\(multiple \? toggleComposerRegion\(selectedRegions, category\) : category\)/);
const viewer=fs.readFileSync(path.join(__dirname,'../src/components/body/mannequin/CatalogueMuscleMap.js'),'utf8');
assert.match(viewer,/compact \? 260 : Math\.max/);
assert.match(viewer,/mode: onMusclePress \? 'selection' : 'visualization'/);
assert.match(viewer,/musclePressRef\.current\?\.\(id\)/);
assert.match(prep,/<PhotoChoiceGrid items=\{ENVIRONMENTS\} photos=\{ENVIRONMENT_PHOTOS\}/);
assert.match(prep,/source=\{EQUIPMENT_PHOTO\}/);
assert.doesNotMatch(prep,/function SummaryCard|visible=\{sheet === 'equipment'\}|visible=\{sheet === 'readiness'\}/);
assert.ok(prep.indexOf('<ComposerMuscleSelector values=')<prep.indexOf('{i===5?<View'));
assert.ok(prep.indexOf('{i===5?<View')<prep.indexOf('title={i===5?'));
assert.match(prep,/if \(!equipmentConfirmed\) \{[\s\S]*?return;/);
assert.match(prep,/if \(!painConfirmedToday\) \{[\s\S]*?return;/);
assert.match(prep,/dailyEquipmentPatch\(\[\],code,localDateKey\(\)\)/);
assert.match(prep,/dailyEquipmentRestore\(accountContext, environment, localDateKey\(\), \[\.\.\.allowedNames\], rememberedNames\)/);
assert.match(prep,/readRememberedDailyEquipment\(user\.id,environment\)/);
assert.match(prep,/rememberDailyEquipment\(equipmentAccountRef\.current,environmentCode,current\)/);
assert.match(prep,/if\(!todayComposer && !composerLoading && !composerReadError && !composerSelectionRequired\)/);
assert.match(prep,/equipmentCheckinVersion:null, \/\/ Fresh context/);
assert.doesNotMatch(prep,/styles\.equipmentPreview/);
assert.match(prep,/sectionSummaries/);
assert.doesNotMatch(prep,/setEquipmentExpanded/);
assert.match(prep,/<EquipmentGrid items=\{referenceEquipment\} equipment=\{equipment\}[\s\S]*?onPress=\{toggleEquipment\}/);
assert.match(prep,/function EquipmentGrid[\s\S]*?<EquipmentChoice/);
assert.match(prep,/accessibilityRole=\{preview\?'button':'checkbox'\}/);
assert.match(prep,/current\.equipmentCheckinUserId!==user\.id/);
assert.match(prep,/painConfirmationRevision \?\? 0\) !== pending\.revision/);
const injuries=fs.readFileSync(path.join(__dirname,'../app/workout/injuries.js'),'utf8');
assert.match(injuries,/painConfirmationRevision: \(preparation\?\.painConfirmationRevision \?\? 0\)\+1/);
const dailySource=fs.readFileSync(path.join(__dirname,'../src/utils/dailyEquipmentCheckin.js'),'utf8');
const daily=new Function(dailySource.replaceAll('export const ','const ').replaceAll('export function ','function ')+'\nreturn {dailyEquipmentPatch,dailyEquipmentValues,dailyEquipmentReconcile,dailyEquipmentToggle,dailyEquipmentConfirmed,dailyEquipmentRestore,dailyEquipmentMemoryKey,dailyEquipmentPreview};')();
const date='2026-12-14',env='HOME',available=['Haltères','Élastiques','Rameur'];
const fresh=daily.dailyEquipmentReconcile({equipment:available,equipmentSelectionSource:'preset'},env,date,available);
assert.deepEqual(fresh.equipment,[]);
assert.equal(daily.dailyEquipmentConfirmed(fresh,env,date),false);
const old=daily.dailyEquipmentReconcile({equipment:available,equipmentSelectionSource:'session_override',equipmentEnvironmentCode:env,equipmentSelectionDate:date},env,date,available);
assert.deepEqual(old.equipment,[]);
const picked=daily.dailyEquipmentPatch(['Haltères','Rameur'],env,date);
assert.equal(daily.dailyEquipmentConfirmed(picked,env,date),false);
const confirmed=daily.dailyEquipmentPatch(picked.equipment,env,date,true);
assert.equal(daily.dailyEquipmentConfirmed(confirmed,env,date),true);
assert.deepEqual(daily.dailyEquipmentReconcile(confirmed,env,date,available),confirmed);
const removed=daily.dailyEquipmentReconcile(confirmed,env,date,['Rameur']);
assert.deepEqual(removed.equipment,['Rameur']);
assert.equal(daily.dailyEquipmentConfirmed(removed,env,date),false);
assert.deepEqual(daily.dailyEquipmentValues(confirmed,'BOX',date),[]);
assert.deepEqual(daily.dailyEquipmentValues(confirmed,env,'2026-12-15'),[]);
assert.deepEqual(daily.dailyEquipmentToggle(['Haltères'],'Haltères'),[]);
assert.deepEqual(daily.dailyEquipmentToggle(['Poids du corps'],'Rameur'),['Rameur']);
assert.equal(daily.dailyEquipmentConfirmed(daily.dailyEquipmentPatch([],env,date,true),env,date),false);
const body=daily.dailyEquipmentPatch(['Poids du corps'],env,date,true);
assert.equal(daily.dailyEquipmentConfirmed(body,env,date),true);
assert.deepEqual(daily.dailyEquipmentReconcile(body,env,date,[]).equipment,['Poids du corps']);
const remembered=['Haltères','Rameur'];
const restored=daily.dailyEquipmentRestore({},env,date,available,remembered);
assert.deepEqual(restored.equipment,remembered);
assert.equal(daily.dailyEquipmentConfirmed(restored,env,date),false);
assert.deepEqual(daily.dailyEquipmentRestore({},env,date,['Rameur'],remembered).equipment,['Rameur']);
assert.deepEqual(daily.dailyEquipmentRestore({},env,date,available,[]).equipment,[]);
assert.deepEqual(daily.dailyEquipmentRestore({},env,date,[],['Poids du corps']).equipment,['Poids du corps']);
assert.deepEqual(daily.dailyEquipmentRestore(fresh,env,date,available,remembered).equipment,[]);
assert.deepEqual(daily.dailyEquipmentRestore(picked,env,date,available,['Élastiques']).equipment,picked.equipment);
assert.deepEqual(daily.dailyEquipmentRestore(confirmed,env,'2026-12-15',available,remembered).equipment,remembered);
assert.deepEqual(daily.dailyEquipmentRestore({...fresh,equipmentCheckinVersion:null},env,date,available,remembered).equipment,remembered);
assert.equal(daily.dailyEquipmentPreview(remembered),'Haltères · Rameur');
assert.equal(daily.dailyEquipmentPreview(['Poids du corps']),'');
assert.ok(daily.dailyEquipmentMemoryKey('account-a','HOME')!==daily.dailyEquipmentMemoryKey('account-b','HOME'));
assert.ok(daily.dailyEquipmentMemoryKey('account-a','HOME')!==daily.dailyEquipmentMemoryKey('account-a','BOX'));
assert.equal(daily.dailyEquipmentMemoryKey(null,'HOME'),null);
console.log('PASS: preparation V2, visible equipment names, account/location memory, explicit check-in and safety gates');

const navSource=fs.readFileSync(path.join(__dirname,'../src/utils/dailyCheckinNavigation.js'),'utf8');
const navModel=new Function(navSource.replace(/export /g,'')+';return {initialCheckinNav,openCheckinStep,advanceCheckinStep,invalidateCheckinSteps,firstIncompleteCheckinStep,gotoRequiredCheckinStep}')();
let nav=navModel.initialCheckinNav();
assert.equal(navModel.openCheckinStep(nav,4),nav);
for(let i=0;i<5;i++)nav=navModel.advanceCheckinStep(nav);
assert.equal(nav.active,5);assert.equal(navModel.firstIncompleteCheckinStep(nav),-1);
nav=navModel.openCheckinStep(nav,1);nav=navModel.invalidateCheckinSteps(nav,[2]);
assert.equal(navModel.firstIncompleteCheckinStep(nav),1);
nav=navModel.advanceCheckinStep(nav);assert.equal(navModel.firstIncompleteCheckinStep(nav),2);
assert.equal(navModel.gotoRequiredCheckinStep(nav,2).active,2);
assert.match(prep,/if\(nav.active===2&&!confirmEquipment\(\)\)return/);
assert.match(prep,/const incomplete=firstIncompleteCheckinStep\(nav\)/);
assert.match(prep,/<CreationProgressiveSection/);
assert.match(prep,/locked=\{i>nav.revealed\}/);
assert.match(prep,/selectionStyle="routine"/);
assert.match(prep,/showTitle=\{false\}/);
assert.match(prep,/if \(!painConfirmedToday\) \{/);
for(const file of ['src/workout/PreparationCheckinV4.js','src/components/creation/CreationProgressive.js','src/utils/dailyCheckinNavigation.js','src/components/routines/RoutinePresentation.js'])require('@babel/parser').parse(fs.readFileSync(path.join(__dirname,'..',file),'utf8'),{sourceType:'module',plugins:['jsx']});
console.log('PASS progressive daily check-in: shared routine controls, sequential confirmation, invalidation and generation gates');

const progressiveVisual=fs.readFileSync(path.join(__dirname,'../src/components/creation/CreationProgressive.js'),'utf8');
assert.match(prep,/<CreationProgressiveSection key=\{key\} variant="daily"/);
assert.doesNotMatch(prep,/Prépare ton entraînement du jour\./);
assert.doesNotMatch(prep,/<Text style=\{styles.stepMetaText\}>\{sectionTitles\[nav.active\]\}/);
assert.match(prep,/\{nav.active\+1\}\/\{CHECKIN_STEPS.length\}/);
assert.match(prep,/stepTrack:\{flex:1,/);
assert.match(progressiveVisual,/variant='routine'/);
assert.match(progressiveVisual,/const daily=variant==='daily'/);
assert.match(progressiveVisual,/daily\?\{\.\.\.s.heading,fontSize:active\?28:22/);
assert.match(progressiveVisual,/daily\?<Text style=\{\{\.\.\.s.heading,fontSize:active\?28:24/);
assert.match(progressiveVisual,/daily\?\(active\|\|completed\?<Ionicons name=\{active\?'chevron-down':'checkmark-circle-outline'\}[^>]*\/>:null\):<Ionicons name=\{locked\?'lock-closed-outline':active\?'chevron-down':'create-outline'\}/);
assert.doesNotMatch(progressiveVisual,/ellipse-outline/);
assert.match(prep,/contentContainerStyle=\{\[styles.content, showCheckin && styles.checkinContent\]\}/);
assert.match(prep,/checkinContent:\{flexGrow:1,paddingBottom:16\}/);
assert.match(prep,/progressiveCheckin:\{marginTop:12,gap:8,flexGrow:1,justifyContent:'space-between'\}/);
assert.match(prep,/\{!showCheckin \? <View style=\{styles.bottomSpace\} \/> : null\}/);
assert.match(progressiveVisual,/disabled=\{locked\}/);
assert.match(progressiveVisual,/!daily&&completed&&!active\?c.accent/);
console.log('PASS daily-only typography, persistent step numbers, active chevron, completed checkmark, no pending circles, adaptive spacing, compact progress, locked navigation retained');

assert.doesNotMatch(prep,/equipmentPreview|styles\.equipmentStatus/);
assert.match(prep,/\{selectedEquipmentCount\}\/\{referenceEquipment.length\} équipements sélectionnés/);
assert.match(prep,/const sections = groupProfileEquipmentItems\(items\)/);
assert.match(prep,/section\.items\.slice\(index\*2,index\*2\+2\)/);
assert.match(prep,/equipmentChoice:\{[^\n]*minHeight:44[^\n]*backgroundColor:colors.equipmentNeutral/);
assert.doesNotMatch(prep,/equipmentChoice(?:Selected)?:\{[^\n]*border(?:Width|Color)/);
assert.match(prep,/equipmentChoiceSelected:\{backgroundColor:colors.equipmentSelected\}/);
assert.match(prep,/equipmentChoiceTitle:\{[^\n]*color:colors.textSecondary,textAlign:'left'/);
assert.match(prep,/equipmentChoiceTitleSelected:\{color:colors.text\}/);
assert.match(prep,/selected \? <Ionicons name="checkmark" size=\{18\} color=\{colors.secondaryAccent\}/);
assert.match(prep,/selected=\{equipment.includes\(item.name\)\}/);
assert.match(prep,/onPress=\{\(\)=>onPress\(item.name\)\}/);
assert.match(prep,/addEquipmentButton:\{[^\n]*borderWidth:1,borderColor:colors.accent,backgroundColor:colors.background/);
assert.match(prep,/pathname:'\/profile\/equipment',params:\{returnTo:'\/workout\/preparation',environment:environmentCode,view:'categories'\}/);
assert.match(prep,/>Ajouter du matériel<\/Text>/);
assert.doesNotMatch(prep,/equipmentDot/);
console.log('PASS shared equipment categories, two columns, borderless selection and visible add button');

assert.match(prep,/equipmentSummaryCount:\{fontFamily:MANROPE.medium,fontSize:14,lineHeight:20/);
assert.match(prep,/equipmentSummaryTitle:\{fontFamily:MANROPE.bold,fontSize:16,lineHeight:22/);
assert.match(prep,/equipmentQuickText:\{fontFamily:MANROPE.semiBold,fontSize:15,lineHeight:20/);
assert.match(prep,/equipmentCategoryTitle:\{fontFamily:MANROPE.bold,fontSize:14,lineHeight:20,letterSpacing:0.2,color:colors.text\}/);
assert.match(prep,/equipmentChoiceTitle:\{fontFamily:MANROPE.semiBold,fontSize:15,lineHeight:20,color:colors.textSecondary,textAlign:'left'\}/);
assert.match(prep,/equipmentChoiceDetail:\{marginTop:2,fontFamily:MANROPE.medium,fontSize:12,lineHeight:17/);
assert.match(prep,/addEquipmentButtonText:\{fontFamily:MANROPE.semiBold,fontSize:15,lineHeight:20/);
assert.match(prep,/equipmentChoice:\{[^\n]*minHeight:44/);
assert.match(prep,/equipmentChoiceSelected:\{backgroundColor:colors.equipmentSelected\}/);
assert.match(prep,/section\.items\.slice\(index\*2,index\*2\+2\)/);
console.log('PASS readable equipment type matching location labels, flexible tile height and unchanged selection styling');


// Daily-only questions: run the real shared JSX component with native element stubs.
const questionSource=prep.match(/const sectionQuestions=\[([\s\S]*?)\];/)[1];
const questions=new Function('todayComposer','return ['+questionSource+']');
const free=questions(null),planned=questions({});
const titles=new Function('return ['+prep.match(/const sectionTitles=\[([\s\S]*?)\];/)[1]+']')();
assert.deepEqual(free,[
  'Combien de temps as-tu pour t’entraîner ?',
  'Où t’entraînes-tu ?',
  'Quel matériel as-tu à disposition ?',
  'Comment te sens-tu aujourd’hui ?',
  'Quelles zones veux-tu travailler ?',
  'Ressens-tu une douleur ou une gêne aujourd’hui ?',
]);
assert.deepEqual(planned,free.map((question,index)=>index===4?'Quelles zones sont prévues ?':question));
assert.match(prep,/question=\{sectionQuestions\[i\]\}/);
for(const question of free)assert.equal(prep.split(question).length,2,'Question repeated: '+question);
assert.doesNotMatch(prep,/Avant de commencer\./);
const {transformSync}=require('esbuild');
const themeSource=fs.readFileSync(path.join(__dirname,'../src/constants/uxTheme.js'),'utf8');
const themes=new Function(themeSource.replace(/export /g,'')+';return ugerodThemes;')();
const typeSource=fs.readFileSync(path.join(__dirname,'../src/constants/typography.js'),'utf8');
const fonts=new Function(typeSource.replace(/export /g,'')+';return fontFamilies;')();
const jsx=(type,props)=>({type,props});
let palette;
const mocks={
  'react':{useEffect(){},useRef(value){return {current:value}}},
  'react/jsx-runtime':{jsx,jsxs:jsx},
  'react-native':{Animated:{View:'AnimatedView',Value:class{interpolate(){return 0}}},Pressable:'Pressable',StyleSheet:{hairlineWidth:1},Text:'Text',View:'View'},
  '@expo/vector-icons':{Ionicons:'Ionicons'},
  '../../contexts/UgerodThemeContext':{useUgerodTheme:()=>({colors:palette})},
  '../../constants/typography':{fontFamilies:fonts},
};
const moduleStub={exports:{}};
new Function('require','module','exports',transformSync(progressiveVisual,{loader:'jsx',format:'cjs',jsx:'automatic'}).code)(
  (name)=>{assert.ok(Object.hasOwn(mocks,name),'Unexpected import: '+name);return mocks[name]},moduleStub,moduleStub.exports);
const {CreationProgressiveSection:Section}=moduleStub.exports;
function nodes(node){
  if(Array.isArray(node))return node.flatMap(nodes);
  if(!node||typeof node!=='object'||!node.props)return [];
  return [node,...nodes(node.props.children)];
}
function relativeLuminance(color){
  const rgb=color.slice(1).match(/.{2}/g).map(channel=>parseInt(channel,16)/255).map(v=>v<=0.04045?v/12.92:((v+0.055)/1.055)**2.4);
  return rgb[0]*0.2126+rgb[1]*0.7152+rgb[2]*0.0722;
}
for(const mode of ['light','dark']){
  palette=themes[mode].colors;
  const contrast=[relativeLuminance(palette.background),relativeLuminance(palette.textSecondary)].sort((a,b)=>b-a);
  assert.ok((contrast[0]+0.05)/(contrast[1]+0.05)>=4.5,mode+' question contrast');
  for(const [index,question] of free.entries()){
    for(const state of [
      {active:true,completed:false,locked:false,visible:true},
      {active:true,completed:true,locked:false,visible:true},
      {active:false,completed:false,locked:true,visible:false},
      {active:false,completed:false,locked:false,visible:false},
      {active:false,completed:true,locked:false,visible:false},
    ]){
      let opened=0;
      const rendered=Section({variant:'daily',index,title:titles[index],shortTitle:titles[index],summary:state.locked?null:'Réponse',question,...state,onOpen:()=>opened++});
      const all=nodes(rendered),header=all.find(node=>node.type==='Pressable').props;
      const questionNode=all.find(node=>node.type==='Text'&&node.props.children===question);
      assert.equal(Boolean(questionNode),state.visible);
      assert.equal(header.accessibilityLabel.includes(question),state.visible);
      assert.equal(header.disabled,state.locked);
      assert.equal(header.accessibilityState.expanded,state.active);
      if(!state.locked){header.onPress();assert.equal(opened,1);}
      assert.equal(all.some(node=>node.type==='Text'&&node.props.children==='Réponse'),!state.active&&!state.locked);
      if(!state.active&&!state.locked)assert.ok(header.accessibilityLabel.includes('Réponse'));
      if(questionNode){
        assert.equal(questionNode.props.style.color,palette.textSecondary);
        assert.equal(questionNode.props.style.fontFamily,fonts.medium);
        assert.equal(questionNode.props.style.fontSize,14);
        assert.equal(questionNode.props.style.flex,1);
        assert.equal(questionNode.props.style.minWidth,0);
        assert.equal(questionNode.props.numberOfLines,undefined);
        const titleNode=all.find(node=>node.type==='Text'&&node.props.children===titles[index].toLocaleUpperCase('fr-FR'));
        const sameRow=all.find(node=>node.type==='View'&&Array.isArray(node.props.children)&&node.props.children.includes(titleNode)&&node.props.children.includes(questionNode));
        assert.ok(sameRow,'Question must be next to its title');
        assert.equal(sameRow.props.style.flexDirection,'row');
        assert.equal(sameRow.props.style.alignItems,'center');
        assert.equal(titleNode.props.style.maxWidth,'54%');
        assert.equal(titleNode.props.style.flexShrink,1);
        assert.equal(titleNode.props.numberOfLines,undefined);
      }
    }
  }
  for(const state of [{active:true,completed:false,locked:false},{active:false,completed:false,locked:true},{active:false,completed:true,locked:false}]){
    const routine=nodes(Section({index:0,title:'Routine',shortTitle:'Routine',question:free[0],summary:'Réponse',...state}));
    assert.ok(!routine.some(node=>node.type==='Text'&&node.props.children===free[0]));
    assert.ok(!routine.find(node=>node.type==='Pressable').props.accessibilityLabel.includes(free[0]));
  }
  console.log('PASS active-only questions alongside actual titles, accessible summaries, real shared component states, routine isolation and contrast: '+mode);
}



// Real generation screen: flat progress list and status, same states and behavior.
{
  const generating=fs.readFileSync(path.join(__dirname,'../app/workout/generating-themed.js'),'utf8');
  assert.match(fs.readFileSync(path.join(__dirname,'../app/workout/generating.js'),'utf8'),/GeneratingThemedScreen/);
  assert.doesNotMatch(generating,/stepsCard|statusCard/);
  const cjs=transformSync(generating,{loader:'jsx',format:'cjs',jsx:'automatic'}).code;
  const labels=['Analyse de tes paramètres','Temps disponible','Matériel','Forme du jour','Construction de la séance'];
  let theme,platformLabel,env,activeStep,stateCursor=0,modeParam,nav=[];
  const native={Image:'Image',Pressable:'Pressable',SafeAreaView:'SafeAreaView',ScrollView:'ScrollView',Text:'Text',View:'View',StyleSheet:{create:x=>x}};
  const hooks={
    useState(initial){const i=stateCursor++;return [i===4?activeStep:i===5?12:initial,()=>{}]},
    useCallback:fn=>fn,useMemo:fn=>fn(),useRef:value=>({current:value}),useEffect(){},
  };
  const loaderMocks={
    'react':hooks,'react/jsx-runtime':{jsx,jsxs:jsx},'react-native':native,
    '@expo/vector-icons':{Ionicons:'Ionicons'},'expo-linear-gradient':{LinearGradient:'Gradient'},
    'expo-router':{router:{replace:v=>nav.push(v)},useLocalSearchParams:()=>modeParam},
    'expo-status-bar':{StatusBar:'StatusBar'},
    '../../src/constants':{spacing:{sm:8,md:12,lg:16,xl:24},typography:{display:{fontFamily:'BebasNeue_400Regular'}}},
    '../../src/contexts/UgerodThemeContext':{useUgerodTheme:()=>({colors:theme.colors,isDark:theme.isDark})},
    '../../src/contexts/WorkoutContext':{useWorkout:()=>({preparation:{environmentCode:env,outdoorPlaceCode:'PARK',surfaceCode:'ROAD'},workout:{exercises:[]},setGeneratedWorkout(){},setGeneratedWorkoutPreservingProgress(){}})},
    '../../src/services/workoutGenerationService':{},
    '../../src/utils/playerSessionHydration':{resolveControlResumeSessionId:()=>null},
    '../../src/utils/composerPreferences':{},
    '../../assets/branding/ugerod-icon.png':'dark-logo','../../assets/branding/LOGO VERSION NOIR.png':'light-logo',
  };
  const loaderModule={exports:{}};
  new Function('require','module','exports',cjs)(name=>{assert.ok(Object.hasOwn(loaderMocks,name),name);return loaderMocks[name]},loaderModule,loaderModule.exports);
  for(const name of ['light','dark']){
    theme=themes[name];
    for(const [code,label] of [['HOME','MAISON'],['BOX','BOX'],['GYM','SALLE'],['OUTDOOR','EXTÉRIEUR']]){
      env=code;platformLabel=label;
      for(const fixtureMode of [{},{mode:'composer',planItemId:'fixture',date:'2026-12-16'}]){
        modeParam=fixtureMode;
        for(const active of [0,2,4]){
          activeStep=active;stateCursor=0;nav=[];
          const rendered=loaderModule.exports.default(), all=nodes(rendered);
          const list=all.find(n=>n.type==='View'&&n.props.style?.width==='100%'&&labels.every(l=>nodes(n).some(t=>t.type==='Text'&&t.props.children===l)));
          assert.ok(list);
          for(const k of ['borderWidth','borderRadius','backgroundColor'])assert.equal(list.props.style[k],undefined);
          assert.equal(nodes(list).filter(n=>n.type==='Ionicons'&&n.props.name==='checkmark').length,active);
          const status=all.find(n=>n.type==='Text'&&Array.isArray(n.props.children)&&n.props.children.includes(platformLabel)&&n.props.children.includes(12));
          assert.ok(status);
          const statusRow=all.find(n=>n.type==='View'&&n.props.style?.minHeight===48&&nodes(n).includes(status));
          assert.ok(statusRow);
          for(const k of ['borderWidth','borderRadius','backgroundColor'])assert.equal(statusRow.props.style[k],undefined);
          assert.ok(all.some(n=>n.type==='Gradient'));
          const back=all.find(n=>n.type==='Pressable'&&nodes(n).some(t=>t.type==='Ionicons'&&t.props.name==='arrow-back'));
          assert.ok(back);back.props.onPress();assert.equal(nav.length,1);
          assert.equal(typeof nav[0]==='string'?nav[0]:nav[0].pathname,'/workout/preparation');
        }
      }
    }
  }
  console.log('PASS borderless real generation JSX: 4 places, 2 themes, daily/Composer, 3 progress states, timer and return');
}
