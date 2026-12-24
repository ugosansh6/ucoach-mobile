const fs=require('node:fs'),assert=require('node:assert/strict'),parser=require('@babel/parser');
const catalogue=require('../src/constants/exerciseNamesV6.json');
assert.equal(Object.keys(catalogue).length,360);
assert.ok(Object.values(catalogue).every(e=>e.fr&&e.en&&['fr','en'].includes(e.priority)));
const qualification=require('../src/constants/exerciseCatalogueV23.json');
const source=fs.readFileSync('src/utils/exerciseNames.js','utf8').replace(/^import .*$/gm,'').replace(/export /g,'');
const {resolveExerciseNames,exerciseSearchMatches,normalizeExerciseNameMode,matchingExerciseNameIds,exerciseNameText}=new Function('catalogue','qualification',source+';return {resolveExerciseNames,exerciseSearchMatches,normalizeExerciseNameMode,matchingExerciseNameIds,exerciseNameText};')(catalogue,qualification);
const curlId=Object.keys(qualification).find(id=>qualification[id].names.en==='Seated Leg Curl');
assert.ok(curlId);
assert.ok(matchingExerciseNameIds('seated leg curl').includes(curlId));
assert.equal(resolveExerciseNames(curlId,'fr').primary,'Leg Curl assis');
assert.deepEqual(resolveExerciseNames({id:'EX081',name:'Old name'}),{primary:'Dead Bug',secondary:'Extensions croisées sur le dos'});
assert.ok(exerciseSearchMatches({id:'EX081'},'Extension bras et jambe opposés sur le dos'));
assert.equal(resolveExerciseNames({id:'EX081'},'fr').primary,'Extensions croisées sur le dos');
assert.deepEqual(resolveExerciseNames({id:'EX411'}),{primary:'Tractions scapulaires',secondary:'Scapular Pull-up'});
assert.equal(resolveExerciseNames({id:'EX081'},'fr').secondary,null);
assert.equal(resolveExerciseNames({id:'EX081'},'fr',{detail:true}).secondary,'Dead Bug');
assert.equal(resolveExerciseNames({id:'EX081'},'en').primary,'Dead Bug');
assert.deepEqual(resolveExerciseNames({id:'EX144'}),{primary:'Sprawl',secondary:null});
assert.deepEqual(resolveExerciseNames({exercise_id:null,name:'Dead Bug'}),{primary:'Dead Bug',secondary:null});
assert.deepEqual(resolveExerciseNames({id:'unknown',name:'Historic'}),{primary:'Historic',secondary:null});
assert.ok(exerciseSearchMatches({id:'EX411'},'tractions scapulaires'));
assert.ok(exerciseSearchMatches({id:'EX411'},'scapular pullup'));
assert.ok(exerciseSearchMatches({id:'EX043'},'TRX'));
assert.ok(exerciseSearchMatches({id:'EX416'},'rotation diagonale avec elastique'));
assert.equal(exerciseSearchMatches({id:'EX411'},'zzzz'),false);
assert.equal(normalizeExerciseNameMode('invalid'),'bilingual');
assert.equal(exerciseNameText({exerciseId:'EX081',name:'Old name'}),'Dead Bug\n'+catalogue.EX081.fr);
assert.equal(exerciseNameText({exerciseId:'EX081'},'fr'),catalogue.EX081.fr);
assert.equal(exerciseNameText({exerciseId:'EX081'},'en'),'Dead Bug');
assert.equal(exerciseNameText({exercise_id:null,name:'Mon exercice personnel'}),'Mon exercice personnel');
assert.equal(exerciseNameText({id:'EX144'}),'Sprawl');
assert.equal(exerciseNameText('Ancien nom sans ID','en',{fallback:'Ancien nom sans ID'}),'Ancien nom sans ID');

for(const id of Object.keys(catalogue)){assert.ok(resolveExerciseNames({id}).primary,id);assert.ok(exerciseSearchMatches({id},catalogue[id].fr),id);assert.ok(exerciseSearchMatches({id},catalogue[id].en),id);}
assert.deepEqual(matchingExerciseNameIds(''),[]);
assert.deepEqual(matchingExerciseNameIds('zzzz'),[]);
assert.ok(matchingExerciseNameIds('TRX').includes('EX043'));
assert.ok(matchingExerciseNameIds('rotation diagonale avec elastique').includes('EX416'));
for(const id of Object.keys(catalogue)){
  const {primary,secondary}=resolveExerciseNames(id);
  assert.ok(matchingExerciseNameIds(primary).includes(id),id+' primary');
  if(secondary)assert.ok(matchingExerciseNameIds(secondary).includes(id),id+' secondary');
}
const files=['app/_layout.js','app/profile/index.js','app/(tabs)/library.js','app/exercise/[exerciseId].js','src/components/exercises/ExerciseName.js','src/components/exercises/ExerciseDetail.js','src/contexts/ExerciseNameContext.js','src/workout/ComposerExercisePickerPage.js','src/components/routines/RoutinePresentation.js','src/components/workout/ComposerSkillPlayer.js','src/components/workout/WodProtocolPlayerV3.js','src/components/workout/WodProtocolPlayer.js','app/workout/session-focused-core.js','app/workout/session-arena-core.js','app/workout/environment-session-core.js','src/components/workout/SessionOverviewSheet.js','src/workout/WeekComposerV7.js','src/workout/PersonalModelsPage.js','app/workout/[sessionId].js','app/workout/completion-core.js','app/progression/detail.js','app/(tabs)/progression.js','app/progression/records.js','app/workout/external.js','app/(tabs)/planning.js','app/workout/debrief.js','src/components/workout/EnvironmentSwapOverlay.js','src/services/performanceRecordService.js','src/services/externalSessionService.js','src/services/userSessionBuilderService.js','src/utils/exerciseNames.js'];
for(const p of files){const body=fs.readFileSync(p,'utf8');parser.parse(body,{sourceType:'module',plugins:['jsx']});}
console.log('PASS 360 bilingual catalogue entries, mode switching, detail, no duplicate identical labels, personal/legacy fallback, accents and aliases, JSX syntax');

// Secondary screen coverage: keep identifiers through the actual render paths.
const coverage = [
  ['app/workout/debrief.js','exerciseNameText(item,nameMode)'],
  ['app/workout/debrief.js','<ExerciseName exercise={coachRecommendation.targetExercise}'],
  ['src/components/workout/SessionOverviewSheet.js','prefix={block.mixedProtocolDoses[index]'],
  ['app/(tabs)/planning.js','<ExerciseName key={index} exercise={example}'],
  ['app/workout/session-focused-core.js','<EnvironmentSwapOverlay variant="inline"'],
  ['app/workout/session-arena-core.js','<WorkoutSwapSheet'],
  ['src/components/workout/EnvironmentSwapOverlay.js','<WorkoutSwapSheet'],
  ['src/components/workout/WorkoutSwapSheet.js','<ExerciseName exercise={candidate}'],
  ['src/components/workout/WodProtocolPlayer.js','<ExerciseName style={styles.deckExercise} exercise={exercise}'],
  ['src/components/workout/WodProtocolPlayer.js','<ExerciseName style={styles.nextExercise} exercise={nextExercise}'],
  ['app/workout/environment-session-core.js','<ExerciseName exercise={machineExercise} fallback="Machine" prefix='],
  ['app/workout/environment-session-core.js','<ExerciseName exercise={supportExercise} prefix='],
  ['app/(tabs)/progression.js','<ExerciseName style={styles.evidenceTitle} exercise={item.exercise}'],
  ['app/(tabs)/progression.js','<ExerciseName style={styles.capTitle} exercise={goalGap.targetExercise}'],
  ['app/(tabs)/progression.js','<ExerciseName style={styles.equipmentOpportunityTitle} exercise={equipmentOpportunity.targetExercise}'],
];
for(const [path,needle] of coverage)assert.ok(fs.readFileSync(path,'utf8').includes(needle),path+' '+needle);
console.log('PASS secondary screen bilingual wiring: deck, next exercise, mixed cardio, progression evidence, cap and opportunity');
async function testBuilderSearch() {
  const builderSource=fs.readFileSync('src/services/userSessionBuilderService.js','utf8').replace(/^import .*?;\s*/gm,'').replace(/export /g,'');
  const calls=[];
  let responseMode='v3';
  const supabase={rpc:async(name,args)=>{
    calls.push({name,args});
    if(name.endsWith('_v3')) {
      if(responseMode==='missing')return {error:{code:'PGRST202'}};
      if(responseMode==='denied')return {error:{code:'42501',message:'Forbidden'}};
      return {data:{results:[{exercise_id:'EX043',selectable:false}]}};
    }
    return {data:{results:[]}};
  }};
  const getExercises=new Function('supabase','exerciseSearchMatches','matchingExerciseNameIds',builderSource+';return getUserSessionBuilderExercises;')(supabase,exerciseSearchMatches,matchingExerciseNameIds);
  const input={draftId:'test',moduleCode:'STRENGTH',query:'TRX',includeUnavailable:true};
  const result=await getExercises(input);
  assert.equal(calls.length,1);
  assert.equal(calls[0].name,'get_user_session_builder_exercises_v3');
  assert.ok(calls[0].args.p_bilingual_match_ids.includes('EX043'));
  assert.equal(calls[0].args.p_include_unavailable,true);
  assert.equal(result.results[0].selectable,false);
  calls.length=0;
  await getExercises({...input,query:null});
  assert.equal(calls.length,1);
  assert.equal(calls[0].name,'get_user_session_builder_exercises_v2');
  calls.length=0;responseMode='missing';
  await getExercises(input);
  assert.equal(calls.length,3);
  assert.equal(calls[1].name,'get_user_session_builder_exercises_v2');
  calls.length=0;responseMode='denied';
  await assert.rejects(getExercises(input),/Forbidden/);
  assert.equal(calls.length,1);
  console.log('PASS complete bilingual candidate IDs, server eligibility preserved, no-query legacy path, old-environment fallback and forbidden error');
}
testBuilderSearch().catch(error=>{console.error(error);process.exitCode=1;});

const detailSource=fs.readFileSync('src/utils/exerciseDetailText.js','utf8').replace(/export /g,'');
const {parseExerciseDetailText}=new Function(detailSource+';return {parseExerciseDetailText};')();
const expected=[
  {marker:'1.',text:'Marche sur place.'},
  {marker:'2.',text:'Monte les genoux à hauteur confortable.'},
  {marker:'3.',text:'Garde un rythme facile et régulier.'},
];
for(const separator of ['\\n','\n','\\r\\n','\r\n']){
  assert.deepEqual(parseExerciseDetailText(expected.map(r=>r.marker+' '+r.text).join(separator)),expected);
}
assert.deepEqual(parseExerciseDetailText('1.\nMarche sur place.\\n2. Monte les genoux à hauteur confortable.\\n3. Garde un rythme facile et régulier.'),expected);
assert.deepEqual(parseExerciseDetailText('• Premier\n- Deuxième'),[{marker:'•',text:'Premier'},{marker:'•',text:'Deuxième'}]);
assert.deepEqual(parseExerciseDetailText('30 secondes de maintien.\nRespire normalement.'),[{marker:null,text:'30 secondes de maintien.\nRespire normalement.'}]);
assert.deepEqual(parseExerciseDetailText(''),[]);
for(const p of ['src/components/exercises/ExerciseDetail.js','app/workout/session-arena-core.js','src/components/workout/PlayerControls.js']){
  const body=fs.readFileSync(p,'utf8');
  assert.match(body,/<ExerciseDetailText\b/,p);
  parser.parse(body,{sourceType:'module',plugins:['jsx']});
}
for(const p of ['app/workout/environment-session-core.js','app/workout/session-focused-core.js','src/components/workout/ComposerSkillPlayer.js']){
  assert.match(fs.readFileSync(p,'utf8'),/<PlayerDescription\b/,p);
}
console.log('PASS exercise detail formatting: escaped/real breaks, numbered rows, bullets, standalone marker, prose, shared detail and inline player surfaces');

// Full exercise sheets delegate to a single component. No substitute variant imagery.
const sharedDetail=fs.readFileSync('src/components/exercises/ExerciseDetail.js','utf8');
const gallery=fs.readFileSync('src/components/exercises/ExerciseArtworkGallery.js','utf8');
assert.match(sharedDetail,/<ExerciseArtworkGallery key=\{frameKey\} frames=\{frames\}/);
assert.match(sharedDetail,/<ExerciseArtworkGallery key=\{'expanded:'\+frameKey\} frames=\{frames\}[^\n]*expanded initialIndex=\{viewer.index\}/);
assert.match(gallery,/<ScrollView ref=\{scroll\} horizontal pagingEnabled/);
assert.match(gallery,/onPress=\{\(\)=>onOpen\?\.\(i\)\}/);
assert.match(gallery,/Visuel non disponible/);
assert.match(sharedDetail,/Fermer le visuel agrandi/);
parser.parse(gallery,{sourceType:'module',plugins:['jsx']});
assert.ok(!sharedDetail.includes('!exercise.routineOnly||imageUri'));
assert.ok(!sharedDetail.includes('!exercise.routineOnly?<View style={styles.section}'));
assert.ok(sharedDetail.includes('Cartographie musculaire non renseignée.'));
assert.match(sharedDetail,/hasMuscleQuery=Boolean\(id&&\(!routine\|\|isDedicatedRoutineExerciseId\(id\)\)\)/);
assert.match(sharedDetail,/getExerciseMuscles\(id,\{routine\}\)/);
assert.match(sharedDetail,/if\(!hasMuscleQuery\)return/);
assert.match(fs.readFileSync('app/exercise/[exerciseId].js','utf8'),/<ExerciseDetail key=\{exercise.id\} embedded/);
assert.match(fs.readFileSync('src/components/workout/SessionOverviewSheet.js','utf8'),/<ExerciseDetail key=\{id\?\?exercise.name\}/);
assert.match(fs.readFileSync('src/components/workout/SessionOverviewSheet.js','utf8'),/onReplace=\{canSwap\?onSwap:undefined\}/);
console.log('PASS unified full exercise sheets, missing-media placeholder, explicit unmapped muscle zone and preserved swap action');
