#!/usr/bin/env node
'use strict';
// Render the actual new controls with React Native Web in both existing themes.
// Icons, static silhouettes, the Expo animated-image renderer and WebGL host are stubs.
// ExerciseDetail, ExerciseArtworkGallery and CatalogueMuscleMap are real; SSR checks wiring, not actual media playback or WebGL.
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const babel=require('@babel/core');
const React=require('react');
const {renderToStaticMarkup}=require('react-dom/server');
const RN=require('react-native-web');
const cache=new Map();
const galleryStillSources=[];
let exerciseNameMode='bilingual',exerciseNameColors={text:'#222'};
function load(file){
  const filename=path.resolve(file);
  if(cache.has(filename))return cache.get(filename).exports;
  const mod={exports:{}};cache.set(filename,mod);
  const code=babel.transformSync(fs.readFileSync(filename,'utf8'),{
    filename,babelrc:false,configFile:false,presets:[['@babel/preset-react',{runtime:'automatic'}]],
    plugins:['@babel/plugin-transform-modules-commonjs'],
  }).code;
  const requireLocal=(id)=>{
    if(id==='react')return React;
    if(id==='react-native')return {...RN,
      Modal:({visible,children})=>visible?React.createElement('section',null,children):null,
      // RN Web fills the actual image URL after mount. Observe the source prop
      // while retaining its real SSR component and accessible labels.
      ...(filename.endsWith('/ExerciseArtworkGallery.js')?{Image:props=>{
        galleryStillSources.push(props.source?.uri);
        return React.createElement(RN.Image,props);
      }}:{})
    };
    if(id.endsWith('ExerciseNameContext'))return {useExerciseNamePreference:()=>({mode:exerciseNameMode})};
    if(id.endsWith('UgerodThemeContext'))return {useUgerodTheme:()=>({colors:exerciseNameColors})};
    if(id.startsWith('.')&&id.endsWith('.json'))return require(path.resolve(path.dirname(filename),id));
    if(id==='expo-status-bar')return {StatusBar:()=>null};
    // Expo's TypeScript/native entry point is not a Node SSR module. Keep the
    // real gallery and record the animated renderer's source, label and autoplay.
    if(id==='expo-image')return {Image:({source,accessibilityLabel,contentFit,autoplay})=>React.createElement('img',{
      src:source?.uri,alt:accessibilityLabel,'data-animated-webp':autoplay?'true':'false','data-content-fit':contentFit
    })};
    if(id.endsWith('services/exerciseService'))return {getExerciseMuscles:async()=>[],getExerciseEquipmentDetail:async()=>null};
    if(id==='@expo/vector-icons')return {Ionicons:()=>React.createElement('span',{'aria-hidden':true})};
    if(id.endsWith('AthleticMuscleMap'))return {default:()=>React.createElement('span',{'data-unchanged-silhouette':true}),__esModule:true};
    if(id.endsWith('MannequinMuscleMap'))return {default:({character})=>React.createElement('span',{['data-'+character+'-silhouette']:true}),__esModule:true};
    if(id==='./ViewerHost' && filename.endsWith('/CatalogueMuscleMap.js'))return {default:React.forwardRef(({character},ref)=>React.createElement('div',{'data-catalogue-model':character})),__esModule:true};
    if(id.startsWith('.'))return load(path.resolve(path.dirname(filename),id+'.js'));
    return require(id);
  };
  new Function('require','module','exports',code)(requireLocal,mod,mod.exports);
  return mod.exports;
}
const Target=load('src/workout/ComposerSkillTargetSelector.js').default;
const Zones=load('src/workout/ComposerMuscleSelector.js').default;
const {toggleDailyRegion}=load('src/utils/composerPreferences.js');
const {ugerodThemes}=load('src/constants/uxTheme.js');
const props={fontFamilies:{regular:'regular',medium:'medium',bold:'bold'},
  onOpen(){},onChange(){},onRetry(){},onRemove(){},loading:false,error:false};
const options=[{key:'HANDSTAND_HSPU',name:'Handstand / HSPU'},{key:'PULL_UP_MUSCLE_UP',name:'Tractions / Chest-to-Bar'}];
let cases=0;
for(const [mode,theme] of Object.entries(ugerodThemes)){
  const base={...props,colors:theme.colors};
  const closed=renderToStaticMarkup(React.createElement(Target,{...base,visible:false}));
  assert.match(closed,/Ajouter un objectif technique/);
  assert.doesNotMatch(closed,/Mouvement à travailler/);
  const automatic=renderToStaticMarkup(React.createElement(Target,{...base,visible:true,options,selectedPath:null}));
  assert.match(automatic,/Mouvement à travailler/);assert.match(automatic,/Handstand/);
  const selected=renderToStaticMarkup(React.createElement(Target,{...base,visible:true,optional:true,options,selectedPath:'HANDSTAND_HSPU'}));
  assert.match(selected,/Retirer l’objectif technique/);assert.match(selected,/Tu conserves ta dominante/);
  assert.match(selected,/aria-checked="true"/);
  const unavailable=renderToStaticMarkup(React.createElement(Target,{...base,visible:true,optional:true,options:[],error:true,selectedPath:'OLD_PATH'}));
  assert.match(unavailable,/OLD_PATH/);assert.match(unavailable,/Réessayer/);
  const zones=renderToStaticMarkup(React.createElement(Zones,{...base,values:['Back','Lower']}));
  assert.equal((zones.match(/aria-checked="true"/g)||[]).length,2,mode+' must display both selected zones');
  const legacy=renderToStaticMarkup(React.createElement(Zones,{...base,value:'Back'}));
  assert.match(legacy,/role="radio"/);
  assert.match(legacy,/data-unchanged-silhouette/);
  for(const character of ['male','female']){
    const today=renderToStaticMarkup(React.createElement(Zones,{...base,value:'Lower',use3D:true,character,isDark:mode==='dark'}));
    assert.match(today,new RegExp('data-catalogue-model="'+character+'"'));
    assert.doesNotMatch(today,/data-unchanged-silhouette/);
    assert.match(today,/Chargement du mannequin 3D/);
    assert.equal((today.match(/aria-checked="true"/g)||[]).length,1);
    const combined=renderToStaticMarkup(React.createElement(Zones,{...base,values:['Upper','Lower'],use3D:true,character,isDark:mode==='dark'}));
    assert.equal((combined.match(/aria-checked="true"/g)||[]).length,2);
    assert.match(combined,new RegExp('data-catalogue-model="'+character+'"'));
    const stacked=renderToStaticMarkup(React.createElement(Zones,{...base,values:['Upper','Lower'],use3D:true,stacked:true,character,isDark:mode==='dark'}));
    assert.equal((stacked.match(/aria-checked="true"/g)||[]).length,2);
    assert.ok(stacked.indexOf('data-catalogue-model')<stacked.indexOf('Haut du corps'));
    assert.match(stacked,/UGEROD choisit/);
    const dailyMix=renderToStaticMarkup(React.createElement(Zones,{...base,values:['Upper','Back','Lower','Core'],
      regionToggle:toggleDailyRegion,use3D:true,stacked:true,showExtendedMuscles:true,character,isDark:mode==='dark'}));
    assert.equal((dailyMix.match(/aria-checked="true"/g)||[]).length,4);
    assert.match(dailyMix,new RegExp('data-catalogue-model="'+character+'"'));
    const planned=renderToStaticMarkup(React.createElement(Zones,{...base,values:['Back','Lower'],use3D:true,character,readOnly:true}));
    assert.equal((planned.match(/aria-checked="true"/g)||[]).length,2);
    assert.match(planned,/aria-disabled="true"/);
  }
  cases+=6;
}
console.log('PASS: '+cases+' actual-control SSR cases, both themes; icons/SVG stubbed, not interactive device validation');

const Overview=load('src/components/workout/ComposerMovementOverview.js');
const Detail=load('src/components/exercises/ExerciseDetail.js').default;
const Gallery=load('src/components/exercises/ExerciseArtworkGallery.js').default;
const {exerciseArtworkFrames}=load('src/utils/exerciseArtwork.js');
for(const theme of Object.values(ugerodThemes)){
 const colors=theme.colors;
 const summary=renderToStaticMarkup(React.createElement(Overview.default,{minutes:60,environment:'Maison',intent:{focus:'Strength'},regions:['Haut du corps'],colors}));
 assert.match(summary,/60 min/);assert.match(summary,/Maison/);assert.match(summary,/Force/);assert.match(summary,/Haut du corps/);
 const solo=renderToStaticMarkup(React.createElement(Overview.ComposerMovementTabs,{blocks:[{type:'STRENGTH',label:'Musculation',minutes:45}],colors}));
 assert.match(solo,/Musculation/);assert.match(solo,/45 min/);assert.doesNotMatch(solo,/role="tab"/);
 const mixed=renderToStaticMarkup(React.createElement(Overview.ComposerMovementTabs,{blocks:[{type:'STRENGTH',label:'Musculation',minutes:20},{type:'WOD',label:'WOD',minutes:15}],selectedIndex:1,colors}));
 assert.match(mixed,/WOD/);assert.match(mixed,/aria-selected="true"/);
 const detail=renderToStaticMarkup(React.createElement(Detail,{exercise:{id:'EX321',name:'Band Row',description:'Tirage',instructions:'1. Fixe l’élastique.\n2. Tire.',tips:'Contrôle',equipmentNames:['Élastiques']},context:'player',doseLabel:'5 séries × 5 reps · repos 75 s',index:0,count:4,colors,editable:true,onReplace(){},onRemove(){},onClose(){},onNext(){}}));
 assert.match(detail,/Band Row/);assert.ok(detail.includes("Tirage horizontal avec élastique"));assert.match(detail,/Séries/);assert.match(detail,/Répétitions/);assert.match(detail,/75 s/);assert.match(detail,/Repos/);assert.ok(detail.indexOf('Consignes')<detail.indexOf('Muscles sollicités')&&detail.indexOf('Muscles sollicités')<detail.indexOf('Matériel'));assert.doesNotMatch(detail,/data-unchanged-silhouette/);assert.ok(detail.includes('>01<'));assert.match(detail,/Fixe l’élastique/);assert.match(detail,/Élastiques/);assert.match(detail,/Remplacer/);assert.match(detail,/Retirer/);assert.match(detail,/Démonstration de Band Row · Départ/);assert.match(detail,/Galerie des illustrations/);assert.match(detail,/Agrandir : Band Row · Départ/);assert.match(detail,/Agrandir : Band Row · Arrivée/);assert.match(detail,/Afficher la position : Départ/);assert.match(detail,/Afficher la position : Arrivée/);assert.doesNotMatch(detail,/Afficher la position : Intermédiaire/);assert.doesNotMatch(detail,/Visuel non disponible/);assert.doesNotMatch(detail,/Commencer l’exercice/);
 const readonly=renderToStaticMarkup(React.createElement(Detail,{exercise:{id:'cardio',name:'Cardio'},colors,onClose(){}}));assert.doesNotMatch(readonly,/Remplacer|Retirer/);assert.match(readonly,/Visuel non disponible/);assert.doesNotMatch(readonly,/Démonstration de Cardio/);assert.doesNotMatch(readonly,/Agrandir :|Afficher la position :/);
 const three=renderToStaticMarkup(React.createElement(Detail,{exercise:{id:'EX146',name:'Burpee'},colors,onClose(){}}));
 assert.match(three,/Agrandir : Burpee · Départ/);assert.match(three,/Agrandir : Burpee · Intermédiaire/);assert.match(three,/Agrandir : Burpee · Arrivée/);assert.match(three,/Afficher la position : Intermédiaire/);
 const hold=renderToStaticMarkup(React.createElement(Detail,{exercise:{id:'RTN_HIGH_PLANK',name:'Planche haute',routineOnly:true},colors,onClose(){}}));
 assert.match(hold,/Démonstration de Planche haute/);assert.match(hold,/Agrandir : Planche haute · Position/);assert.doesNotMatch(hold,/Afficher la position :/);
 const floorTuck=renderToStaticMarkup(React.createElement(Detail,{exercise:{id:'EX480',name:'Floor Tuck L-Sit'},colors}));
 assert.match(floorTuck,/Démonstration de Floor Tuck L-Sit/);
 assert.doesNotMatch(floorTuck,/data-catalogue-model|data-(?:male|female)-silhouette/);
 const floorLSit=renderToStaticMarkup(React.createElement(Detail,{exercise:{id:'EX091',name:'Floor L-Sit'},colors}));
 assert.match(floorLSit,/Démonstration de Floor L-Sit/);
 assert.doesNotMatch(floorLSit,/data-catalogue-model|data-(?:male|female)-silhouette/);
 const imagePending=renderToStaticMarkup(React.createElement(Detail,{exercise:{id:'EX009',name:'Push-Up'},colors}));
 assert.match(imagePending,/Démonstration de Push-Up/);
 assert.doesNotMatch(imagePending,/data-catalogue-model|data-(?:male|female)-silhouette/);
 const missing=renderToStaticMarkup(React.createElement(Detail,{exercise:{id:'EX583',name:'Monkey Bars'},colors}));
 assert.match(missing,/data-catalogue-model="female"/);
 assert.doesNotMatch(missing,/data-(?:male|female)-silhouette/,'Static fallback is not rendered before a 3D failure');
 assert.match(missing,/Chargement du mannequin 3D/);
 const missingEmbedded=renderToStaticMarkup(React.createElement(Detail,{embedded:true,exercise:{id:'EX583',name:'Monkey Bars'},colors,onClose(){}}));
 assert.match(missingEmbedded,/data-catalogue-model="female"/);
 const missingPicker=renderToStaticMarkup(React.createElement(Detail,{exercise:{id:'EX583',name:'Monkey Bars'},colors,onClose(){},onSelect(){}}));
 assert.match(missingPicker,/data-catalogue-model="female"/);assert.match(missingPicker,/Ajouter à la séance/);
 assert.match(missing,/Visuel non disponible/);
 const hipSwitch=renderToStaticMarkup(React.createElement(Detail,{exercise:{id:'EX422',name:'90\/90 Hip Switch'},colors}));
 assert.doesNotMatch(hipSwitch,/data-catalogue-model|data-(?:male|female)-silhouette/);
 assert.match(hipSwitch,/Afficher la position : Départ/);
 assert.match(hipSwitch,/Afficher la position : Arrivée/);
 assert.match(hipSwitch,/Afficher l’animation/);
 assert.match(hipSwitch,/data-animated-webp="true"/);
 assert.match(hipSwitch,/data-content-fit="contain"/);
 assert.match(hipSwitch,/EX422_animation\.webp/);
 assert.match(hipSwitch,/alt="Animation de 90\/90 Hip Switch"/);
 assert.ok(hipSwitch.indexOf('data-animated-webp="true"')<hipSwitch.indexOf('Agrandir : 90/90 Hip Switch · Départ'));
 const animationOnly=renderToStaticMarkup(React.createElement(Detail,{exercise:{id:'EX145',name:'No-Push-up Burpee'},colors}));
 assert.match(animationOnly,/data-animated-webp="true"/);
 assert.match(animationOnly,/EX145_animation\.webp/);
 assert.doesNotMatch(animationOnly,/Afficher la position :|Afficher l’animation/);
 const galleryProps={frames:exerciseArtworkFrames('EX422'),name:'90/90 Hip Switch',colors};
 const expectedStillSources=[galleryProps.frames[0].posterUri,...galleryProps.frames.slice(1).map(f=>f.uri)];
 galleryStillSources.length=0;
 const paused=renderToStaticMarkup(React.createElement(Gallery,{...galleryProps,paused:true}));
 assert.doesNotMatch(paused,/data-animated-webp|EX422_animation\.webp/);
 assert.deepEqual(galleryStillSources,expectedStillSources);
 galleryStillSources.length=0;
 const laterPosition=renderToStaticMarkup(React.createElement(Gallery,{...galleryProps,initialIndex:1}));
 assert.doesNotMatch(laterPosition,/data-animated-webp|EX422_animation\.webp/);
 assert.deepEqual(galleryStillSources,expectedStillSources);
 const expandedMotion=renderToStaticMarkup(React.createElement(Gallery,{...galleryProps,expanded:true}));
 assert.match(expandedMotion,/data-animated-webp="true"/);
 assert.match(expandedMotion,/EX422_animation\.webp/);
}
console.log('PASS compact movement header, solo/mixed tabs, reusable exercise detail and animation/positions in both themes (SSR with media stub, not device playback)');

for(const theme of Object.values(ugerodThemes)){
 const exercise={id:'EX321',name:'Band Row',instructions:'Tire avec contrôle',equipmentNames:['Élastiques']};
 const browse=renderToStaticMarkup(React.createElement(Detail,{exercise,colors:theme.colors,onClose(){},onSelect(){},doseLabel:'999 séries × 888 reps · repos 777 s',closeLabel:'Retour aux exercices'}));
 assert.doesNotMatch(browse,/999|888 reps|777 s|Répétitions/);assert.match(browse,/Ajouter à la séance/);assert.match(browse,/Retour aux exercices/);assert.doesNotMatch(browse,/Retour à la séance|Remplacer|Retirer|Dosage à calibrer/);
 const full=renderToStaticMarkup(React.createElement(Detail,{exercise,colors:theme.colors,onClose(){},onSelect(){},selectDisabled:true,selectHint:'Bloc complet'}));
 assert.match(full,/Bloc complet/);assert.match(full,/aria-disabled="true"/);
 const replacement=renderToStaticMarkup(React.createElement(Detail,{exercise,colors:theme.colors,onClose(){},onSelect(){},selectLabel:'Choisir ce remplacement'}));
 assert.match(replacement,/Choisir ce remplacement/);
}
console.log('PASS shared detail catalogue actions in both themes, capacity guard, no invented prescription');

// Real shared component: exercise identity, layout order and all three display modes.
const Name=load('src/components/exercises/ExerciseName.js').default;
let nameCases=0;
for(const theme of Object.values(ugerodThemes)){
  exerciseNameColors=theme.colors;
  for(const mode of ['bilingual','fr','en']){
    exerciseNameMode=mode;
    for(const detail of [false,true]){
      for(const fixture of [
        {exercise:{exercise_id:'EX081',name:'Old stored label'},fr:require('../src/constants/exerciseNamesV6.json').EX081.fr,en:'Dead Bug',priority:'en'},
        {exercise:{exerciseId:'EX411',name:'Old stored label'},fr:'Tractions scapulaires',en:'Scapular Pull-up',priority:'fr'},
        {exercise:{id:'EX144',name:'Old stored label'},fr:'Sprawl',en:'Sprawl',priority:'fr'},
        {exercise:{exercise_id:null,name:'Exercice personnel libre'},fr:'Exercice personnel libre',en:'Exercice personnel libre',priority:'fr'},
        {exercise:{id:'unknown',name:'Ancien libellé'},fr:'Ancien libellé',en:'Ancien libellé',priority:'fr'},
      ]){
        const language=mode==='bilingual'?fixture.priority:mode;
        const primary=fixture[language],secondary=fixture[language==='fr'?'en':'fr'];
        const html=renderToStaticMarkup(React.createElement(Name,{exercise:fixture.exercise,detail,style:{fontSize:15,color:theme.colors.text},prefix:'Suivant · '}));
        assert.ok(html.includes('Suivant · '+primary),mode+' '+primary);
        assert.ok(!html.includes('Old stored label'));
        if(primary!==secondary){
          if(detail||mode==='bilingual')assert.ok(html.indexOf(secondary)>html.indexOf(primary),mode+' order '+primary);
          else assert.ok(!html.includes(secondary),mode+' unwanted alternate');
        }else assert.equal(html.split(primary).length-1,1,mode+' duplicate '+primary);
        nameCases++;
      }
    }
  }
}
exerciseNameMode='bilingual';
console.log('PASS '+nameCases+' real ExerciseName SSR cases: 3 modes, detail/compact, 2 themes, both editorial orders, identical, personal and legacy fallback');

const DetailText=load('src/components/exercises/ExerciseDetailText.js').default;
for(const theme of Object.values(ugerodThemes)){
  const html=renderToStaticMarkup(React.createElement(DetailText,{value:'1. Marche sur place.\\n2. Monte les genoux à hauteur confortable.\\n3. Garde un rythme facile et régulier.',style:{color:theme.colors.text}}));
  assert.doesNotMatch(html,/\\n/);
  assert.match(html,/Marche sur place/);
  assert.match(html,/Monte les genoux/);
  assert.match(html,/Garde un rythme/);
  assert.equal((html.match(/>[\d]\.<\/(?:div|span)>/g)||[]).length,3);
}
console.log('PASS actual exercise detail list render, two themes');

const {exerciseDetailPrescription}=load('src/utils/exerciseDetailPrescription.js');
assert.deepEqual(exerciseDetailPrescription('8 tours · 20 s effort / 10 s repos','player'),{metrics:[{value:'8',caption:'Tours'},{value:'20 s',caption:'Effort'},{value:'10 s',caption:'Repos'}],notes:[]});
assert.deepEqual(exerciseDetailPrescription('3 × 10 reps / côté · alterner les côtés','player'),{metrics:[{value:'3',caption:'Séries'},{value:'10 / côté',caption:'Répétitions'}],notes:['alterner les côtés']});
assert.deepEqual(exerciseDetailPrescription('Protocole cardio','player'),{metrics:[],notes:['Protocole cardio']});
assert.deepEqual(exerciseDetailPrescription('8 tours · 20 s effort','catalogue'),{metrics:[],notes:[]});
console.log('PASS premium exercise detail: exact prescription display, context gating and preserved source text');

// Real DEV screenshot / EX523 source regression in both themes.
const {premiumExerciseSteps}=load('src/utils/exerciseDetailText.js');
const situpInstructions="Allonge-toi sur le dos, fléchis les genoux, puis redresse le buste de manière contrôlée avant de revenir au sol.";
const situpDose="8 rounds · 20s travail / 10s repos";
assert.deepEqual(exerciseDetailPrescription(situpDose,'player'),{metrics:[{value:'8',caption:'Tours'},{value:'20 s',caption:'Effort'},{value:'10 s',caption:'Repos'}],notes:[]});
assert.deepEqual(exerciseDetailPrescription('8 rounds · 20s / 10s','player'),exerciseDetailPrescription(situpDose,'player'));
assert.deepEqual(premiumExerciseSteps(situpInstructions).map(x=>x.marker),['01','02','03']);
assert.deepEqual(premiumExerciseSteps('Maintiens une cadence régulière.').map(x=>x.marker),['01']);
assert.deepEqual(premiumExerciseSteps('1. Place les pieds.\\n2. Descends puis remonte.').map(x=>x.text),['Place les pieds.','Descends puis remonte.']);
const {exerciseDetailMuscles}=load('src/utils/exerciseDetailMuscles.js');
const actualMuscles=exerciseDetailMuscles([{id:'M10',priority:'primary'},{id:'M14',priority:'secondary'}],'#FF6B19');
assert.deepEqual(actualMuscles.colorsByMuscle,{M10:'#FF6B19'});assert.deepEqual(actualMuscles.unmapped,['Psoas / fléchisseurs de hanche']);assert.equal(actualMuscles.secondary[0].id,'M14');
for(const theme of Object.values(ugerodThemes)){
 const html=renderToStaticMarkup(React.createElement(Detail,{exercise:{id:'EX523',name:'Sit-up',instructions:situpInstructions,equipmentNames:[]},context:'player',doseLabel:situpDose,colors:theme.colors,onClose(){}}));
 for(const t of ['Tours','Effort','Repos','>01<','>02<','>03<'])assert.ok(html.includes(t),t);
 assert.doesNotMatch(html,/8 rounds|20s travail/);
 const design=renderToStaticMarkup(React.createElement(Detail,{exercise:{id:'EX523',name:'Sit-up',instructions:situpInstructions},doseLabel:situpDose,colors:theme.colors,onClose(){}}));assert.doesNotMatch(design,/Tours|Effort|Repos/);
}
console.log('PASS actual EX523 screenshot labels, prose steps, mapped/deep muscle distinction and design gating');
