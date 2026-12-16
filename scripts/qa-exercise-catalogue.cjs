const fs=require('node:fs'),assert=require('node:assert/strict');
const src=fs.readFileSync('src/utils/exerciseCatalogue.js','utf8').replaceAll('export const ','const ').replaceAll('export function ','function ');
const f=new Function(src+'\nreturn {filterExerciseCatalogue,exerciseRegionLabel,exerciseMovementLabel,describeExerciseEquipment};')();
const rows=[{id:'one',name:'Élévation',bodyRegion:'Upper',movementPattern:'push_vertical',trainingFocus:'Strength',equipmentNames:['Haltères']},{id:'two',name:'Squat',bodyRegion:'Lower',movementPattern:'squat',trainingFocus:'Strength',equipmentNames:[]}];
assert.equal(f.filterExerciseCatalogue(rows,{search:'elevation'}).length,1);assert.equal(f.filterExerciseCatalogue(rows,{region:'Lower'})[0].id,'two');
assert.equal(f.filterExerciseCatalogue(rows,{family:'push_vertical',focus:'Strength'})[0].id,'one');assert.equal(f.filterExerciseCatalogue(rows,{favoritesOnly:true},['two'])[0].id,'two');
const catalogueV23=require('../src/constants/exerciseCatalogueV23.json');
const backRows=[{id:'upper-back',bodyRegion:'Upper',isBack:true},{id:'upper-push',bodyRegion:'Upper',isBack:false},{id:'dedicated-back',bodyRegion:'Back'}];
assert.deepEqual(f.filterExerciseCatalogue(backRows,{region:'Back'}).map(e=>e.id),['upper-back','dedicated-back']);
assert.deepEqual(f.filterExerciseCatalogue(backRows,{region:'Upper'}).map(e=>e.id),['upper-back','upper-push']);
assert.deepEqual(f.filterExerciseCatalogue(backRows,{search:'dos'}).map(e=>e.id),['upper-back','dedicated-back']);
assert.equal(f.exerciseMovementLabel('Ankle Dorsiflexion'),'Flexion dorsale de cheville');
assert.equal(f.exerciseMovementLabel('Grip Isometric'),'Préhension isométrique');
assert.equal(f.exerciseMovementLabel('Scapular Elevation'),'Élévation des omoplates');
const gearNames=[{id:'E03',name:'Haltères'},{id:'E10',name:'Box'},{id:'E11',name:'Step'},{id:'E21',name:'Banc'},{id:'E01',name:'Tapis'}];
const makeRequirement=(option_group,equipment_id,min_quantity=1,is_optional=false)=>({option_group,equipment_id,min_quantity,is_optional});
const stepContract=f.describeExerciseEquipment([makeRequirement(1,'E03',2),makeRequirement(1,'E10'),makeRequirement(2,'E03',2),makeRequirement(2,'E11'),makeRequirement(3,'E01',1,true)],gearNames,[{equipment_id:'E03',symmetric_load:true,expected_implement_count:2}]);
assert.equal(stepContract.required.length,2);
assert.ok(stepContract.required.every(g=>g.items.some(i=>i.id==='E03'&&i.quantity===2&&i.symmetric)));
assert.equal(stepContract.optional[0].id,'E01');
assert.equal(f.describeExerciseEquipment([makeRequirement(1,'E01',1,true)],gearNames).required.length,0);
assert.equal(f.describeExerciseEquipment([],gearNames),null);
assert.equal(f.describeExerciseEquipment([makeRequirement(1,'UNKNOWN')],gearNames),null);
assert.equal(f.describeExerciseEquipment([makeRequirement(1,'E03',0)],gearNames),null);
console.log('PASS library back filter and translations, required equipment alternatives, quantities, optional groups and unknown data');
const artworkSource=fs.readFileSync('src/utils/exerciseArtwork.js','utf8').replace(/^import .*$/gm,'').replaceAll('export const ','const ').replaceAll('export function ','function ');
const artwork=new Function('catalogueV23',artworkSource+'\nreturn {EXERCISE_ARTWORK,UGEROD_FEMALE_ARTWORK,UGEROD_ANIMATED_ARTWORK,exerciseArtworkPath,exerciseArtworkFrames,playerExerciseArtworkFrames};')(catalogueV23);
assert.equal(Object.keys(artwork.EXERCISE_ARTWORK).length,210);
assert.equal(Object.keys(artwork.EXERCISE_ARTWORK).filter(id=>id.startsWith('RTN_')).length,24);
for(const [id,value] of Object.entries(artwork.EXERCISE_ARTWORK)){assert.match(value,/^images\/[a-z0-9-]+\/(?:start|end|mid|hold)\.webp$/);if(!Object.hasOwn(artwork.UGEROD_FEMALE_ARTWORK,id))assert.ok(artwork.exerciseArtworkPath(id).endsWith(value));}
assert.equal(artwork.exerciseArtworkPath('RTN_HIGH_PLANK').split('/').at(-1),'start.webp');
assert.equal(artwork.exerciseArtworkPath('EX583'),null);
assert.equal(artwork.exerciseArtworkPath('EX587'),null);
assert.equal(artwork.exerciseArtworkPath('constructor'),null);
assert.equal(artwork.exerciseArtworkPath('EX585','https://example.com/owned.webp'),'https://example.com/owned.webp');

const frameCounts={1:0,2:0,3:0};
const externalIds=Object.keys(artwork.EXERCISE_ARTWORK).filter(id=>!Object.hasOwn(artwork.UGEROD_FEMALE_ARTWORK,id));
assert.equal(externalIds.length,201);
for(const id of externalIds){const frames=artwork.exerciseArtworkFrames(id,artwork.exerciseArtworkPath(id));frameCounts[frames.length]++;assert.ok(frames.every(frame=>/^https:\/\/raw\.githubusercontent\.com\/hitmanrepo\/open-exercise-illustrations\//.test(frame.uri)));if(frames.length>1)assert.deepEqual(frames.map(f=>f.key),frames.length===3?['start','mid','end']:['start','end']);}
assert.deepEqual(frameCounts,{"1":38,"2":154,"3":9});
assert.equal(artwork.exerciseArtworkFrames('EX146').length,3);
assert.equal(artwork.exerciseArtworkFrames('EX009').length,2);
for(const id of ["EX_C03","EX412","EX430","EX450","EX470","EX562","RTN_HIGH_PLANK","EX458","EX471"])assert.equal(artwork.exerciseArtworkFrames(id).length,1,id);
assert.equal(artwork.exerciseArtworkFrames('EX583').length,0);
assert.equal(artwork.exerciseArtworkFrames('EX587').length,0);
assert.equal(artwork.exerciseArtworkFrames('constructor').length,0);
assert.deepEqual(artwork.exerciseArtworkFrames('EX009','https://example.com/owned.webp'),[{key:'position',label:'Position',uri:'https://example.com/owned.webp'}]);
console.log('PASS ordered artwork positions, exact IDs, position-only variants and explicit image precedence');

const artworkProfiles=require('../src/utils/exerciseArtworkCharacters.json');
const profileCode=fs.readFileSync('src/utils/exerciseArtworkCharacter.js','utf8')
  .replace(/^import .*\n/,'').replace(/^export /gm,'');
const character=new Function('verifiedArtwork',profileCode+'\nreturn exerciseArtworkCharacter;')(artworkProfiles);
const reviewedUris=new Set(externalIds.flatMap(id=>artwork.exerciseArtworkFrames(id).map(f=>f.uri)));
assert.equal(reviewedUris.size,337);
assert.equal(Object.keys(artworkProfiles).length,351);
for(const uri of reviewedUris) assert.ok(Object.hasOwn(artworkProfiles,uri),uri);
for(const uri of reviewedUris) assert.equal(character({uri,availability:'ready'}),'male');
const media='https://example.test/illustration.webp';
assert.equal(character({uri:media,availability:'ready'},{[media]:'female'}),'female');
assert.equal(character({uri:media,availability:'ready'}),null);
assert.equal(character({uri:media,availability:'pending'},{[media]:'male'}),null);
assert.equal(character({uri:media,availability:'unavailable'},{[media]:'male'}),'female');
assert.equal(character({availability:'unavailable'}),'female');
assert.equal(character({uri:media+'?replacement=2',availability:'ready'},{[media]:'male'}),null);
console.log('PASS verified frame identity drives the mannequin, including unavailable and unclassified artwork');
const ownIds=Object.keys(artwork.UGEROD_FEMALE_ARTWORK);
assert.equal(ownIds.length,62);
assert.equal(ownIds.filter(id=>id.startsWith('RTN_')).length,8);
assert.deepEqual(ownIds.filter(id=>Object.hasOwn(artwork.EXERCISE_ARTWORK,id)).sort(),["EX427","EX432","EX479","EX518","EX541","GYM017","GYM024","GYM025","GYM026"]);
const newOwnIds=["EX427","EX428","EX432","EX478","EX479","EX510","EX518","EX541","EX573","EX577","GYM017","GYM024","GYM025","GYM026"];
for(const id of newOwnIds){const frames=artwork.exerciseArtworkFrames(id);assert.deepEqual(frames.map(f=>f.key),['start','end'],id);assert.ok(frames.every(f=>f.uri.includes('/47f1f3319213febcc62c20adca28465d91a59816/')),id);}
let ownCount=0;
for(const id of ownIds){
 const frames=artwork.exerciseArtworkFrames(id,artwork.exerciseArtworkPath(id));
 assert.deepEqual(frames,artwork.playerExerciseArtworkFrames({exerciseId:id}),id);
 const staticFrames=frames.filter(frame=>frame.key!=='animation');
 assert.equal(artwork.exerciseArtworkPath(id),staticFrames[0].uri,id);
 for(const frame of staticFrames){
  const path=decodeURIComponent(frame.uri.split(/\/[0-9a-f]{40}\//)[1]);
  assert.ok(path.startsWith('assets/exercices/'),id);
  assert.ok(fs.existsSync(path),path);
  assert.equal(frame.character,'female',id);
  assert.equal(character({...frame,availability:'ready'}),'female',id);
  assert.equal(character({...frame,availability:'pending'}),null,id);
  ownCount++;
 }
}
assert.equal(ownCount,85);
assert.deepEqual(artwork.exerciseArtworkFrames('EX422').map(f=>f.key),['animation','start','end']);
assert.deepEqual(artwork.exerciseArtworkFrames('EX559').map(f=>f.key),['start','mid','end']);
assert.equal(artwork.exerciseArtworkFrames('EX480').length,1);
assert.equal(artwork.exerciseArtworkFrames('EX480','https://example.com/owned.webp')[0].uri,'https://example.com/owned.webp');
assert.equal(character({...artwork.exerciseArtworkFrames('EX480','https://example.com/owned.webp')[0],availability:'ready'}),null);
assert.equal(artwork.playerExerciseArtworkFrames({exercise_id:null,id:'EX480'}).length,0);
console.log('PASS UGEROD female artwork: 62 exact IDs, 85 existing static assets, ordered positions and matching muscle map');

const animatedIds=['EX111','EX145','EX322','EX422','EX529','EXW014'];
assert.deepEqual(Object.keys(artwork.UGEROD_ANIMATED_ARTWORK).sort(),animatedIds);
const animationBytes={"EXW014":{"sha":"45c32878945c94818a18b5ae23db623fb6fdb388","bytes":427574},"EX529":{"sha":"54b6d16060b72693aa9115f5436822fa6ba95d08","bytes":369084},"EX145":{"sha":"4ef5e83c9052cba7adf599401a020e52812d41a0","bytes":371750},"EX322":{"sha":"f7169a4aa32185add627282cc6077f09671538ea","bytes":409810},"EX111":{"sha":"f64a18351b6864fc6cd258d8c3a3301fade8266e","bytes":321634},"EX422":{"sha":"134134ffc40c558a7366963432b534e33567c573","bytes":383102}};
for(const id of animatedIds){
 const frames=artwork.exerciseArtworkFrames(id);
 const animation=frames[0];
 assert.deepEqual(frames.map(f=>f.key),['EX111','EX422'].includes(id)?['animation','start','end']:['animation'],id);
 assert.equal(animation.label,'Animation');
 assert.equal(animation.character,'female');
 assert.equal(character({...animation,availability:'ready'}),'female');
 assert.equal(animation.posterUri,artwork.exerciseArtworkPath(id),id);
 assert.ok(fs.existsSync(decodeURIComponent(animation.posterUri.split(/\/[0-9a-f]{40}\//)[1])),id);
 const file=fs.readFileSync(artwork.UGEROD_ANIMATED_ARTWORK[id].path);
 const hash=require('node:crypto').createHash('sha1').update('blob '+file.length+'\0').update(file).digest('hex');
 assert.equal(file.length,animationBytes[id].bytes,id);
 assert.equal(hash,animationBytes[id].sha,id);
 assert.equal(file.toString('ascii',8,12),'WEBP',id);
 assert.equal(file.includes(Buffer.from('ANIM')),true,id);
 assert.deepEqual(artwork.exerciseArtworkFrames(id,artwork.exerciseArtworkPath(id)),frames,id);
 assert.deepEqual(artwork.playerExerciseArtworkFrames({exerciseId:id}),frames,id);
 assert.deepEqual(artwork.exerciseArtworkFrames(id,'https://example.com/owned.webp').map(f=>f.key),['animation','position'],id);
}
const gallerySource=fs.readFileSync('src/components/exercises/ExerciseArtworkGallery.js','utf8');
assert.match(gallerySource,/from 'expo-image'/);
assert.match(gallerySource,/<AnimatedImage[^>]*autoplay/);
assert.match(gallerySource,/i===index&&!paused/);
require('@babel/parser').parse(gallerySource,{sourceType:'module',plugins:['jsx']});
console.log('PASS six exact WebP animations, immutable original bytes, static thumbnails, animation-first gallery and preserved stills');


// Session instance IDs, routine snapshots, and replacements must select the exact movement.
const playerFrames=artwork.playerExerciseArtworkFrames;
assert.deepEqual(playerFrames({id:'session-instance',exerciseId:'EX009'}),artwork.exerciseArtworkFrames('EX009'));
assert.deepEqual(playerFrames({exercise_id:'RTN_HIGH_PLANK'}),artwork.exerciseArtworkFrames('RTN_HIGH_PLANK'));
assert.deepEqual(playerFrames({id:'EX009',exerciseId:'EX146',imagePath:artwork.exerciseArtworkPath('EX009')}),artwork.exerciseArtworkFrames('EX146'));
assert.deepEqual(playerFrames({id:'EX009',exerciseId:'EX583',imagePath:artwork.exerciseArtworkPath('EX009')}),[]);
assert.deepEqual(playerFrames({id:'EX009',exercise_id:null,name:'Pompes'}),[]);
assert.deepEqual(playerFrames({id:'EX009',personal_exercise:{id:'private'}}),[]);
assert.deepEqual(playerFrames({name:'Pompes'}),[]);
for(const file of ["app/workout/session-focused-core.js","app/workout/session-arena-core.js","app/workout/environment-session-core.js","src/components/workout/ComposerSkillPlayer.js","src/components/workout/WodProtocolPlayerV3.js","src/components/workout/WodProtocolPlayer.js","src/components/routines/RoutinePresentation.js"]){const body=fs.readFileSync(file,'utf8');assert.match(body,/<PlayerExerciseArtwork\b/,file);require('@babel/parser').parse(body,{sourceType:'module',plugins:['jsx']});}
const playerArtworkSource=fs.readFileSync('src/components/exercises/PlayerExerciseArtwork.js','utf8');assert.match(playerArtworkSource,/if \(!frames.length\) return null/);assert.match(playerArtworkSource,/expanded initialIndex=\{viewer\}/);assert.match(playerArtworkSource,/onOpen=\{setViewer\}/);require('@babel/parser').parse(playerArtworkSource,{sourceType:'module',plugins:['jsx']});
console.log('PASS player catalogue identity, occurrence replacement, private/unknown guard and player wiring');
// Council-approved files and reviewed poses enter through the same resolver.
const v23Bundle=require('../supabase/qualification/catalogue-v23.json');
const approvedV23=v23Bundle.media_audit.filter(row=>row.state==='approved');
for(const row of v23Bundle.items.filter(row=>row.kind==='routine')){
 assert.equal(catalogueV23[row.id].tips,row.tips,row.id);
}
const libraryUI=fs.readFileSync('app/(tabs)/library.js','utf8');
assert.match(libraryUI,/getExercises\(\{pickerMetadata:true\}\)/);
assert.match(libraryUI,/getDedicatedRoutineCatalogue\(\{manual:false\}\)/);
assert.match(libraryUI,/getRoutineExerciseFavorites\(\)/);
assert.match(libraryUI,/setRoutineExerciseFavorite\(id,next,routineOwner\)/);
const routineService=fs.readFileSync('src/services/routineCatalogueService.js','utf8');
assert.match(routineService,/getDedicatedRoutineCatalogue\(\{ manual: true \}\)/);
assert.match(routineService,/tips: Object.hasOwn\(catalogueV23,row.id\)/);
const detailRoute=fs.readFileSync('app/exercise/[exerciseId].js','utf8');
assert.match(detailRoute,/getRoutineExerciseById\(id\)/);
assert.match(detailRoute,/setRoutineExerciseFavorite\(exercise.id,next,routineOwner\)/);
console.log('PASS separate routine consultation, preserved manual picker, exact precaution text and favorite routing');
assert.equal(approvedV23.length,8);
assert.equal(Object.keys(catalogueV23).length,88);
assert.equal(Object.values(catalogueV23).flatMap(entry=>entry.frames).length,161);
for(const media of approvedV23){
 const buffer=fs.readFileSync(media.git_path);
 const hash=require('node:crypto').createHash('sha1').update(`blob ${buffer.length}\0`).update(buffer).digest('hex');
 assert.equal(buffer.length,media.octets,media.git_path);
 assert.equal(hash,media.git_blob_sha1,media.git_path);
 const frames=artwork.exerciseArtworkFrames(media.catalogue_id);
 assert.deepEqual(frames.map(frame=>frame.key),['start','end']);
 const selected=frames.find(frame=>frame.key===media.position);
 assert.equal(selected.uri,media.uri);
 assert.equal(character({...selected,availability:'ready'}),'male');
 assert.equal(character({...selected,availability:'unavailable'}),'female');
}
for(const entry of v23Bundle.items){
 const frames=artwork.exerciseArtworkFrames(entry.id);
 assert.deepEqual(frames.map(({key,uri,character})=>({key,uri,character})),entry.media,entry.id);
 assert.deepEqual(artwork.playerExerciseArtworkFrames({exerciseId:entry.id}),frames,entry.id);
 assert.ok(frames.every(frame=>character({...frame,availability:'ready'})===frame.character),entry.id);
}
for(const row of v23Bundle.media_audit.filter(r=>['withheld','superseded'].includes(r.state))){
 assert.ok(artwork.exerciseArtworkFrames(row.catalogue_id).every(frame=>frame.uri!==row.uri),row.uri);
}
const legCurl=v23Bundle.items.find(entry=>entry.number===35);
assert.deepEqual(artwork.exerciseArtworkFrames(legCurl.id),[]);
assert.equal(character({availability:'unavailable'}),'female');
console.log('PASS V2.3 exact IDs, eight Git blobs, approved positions, and male/female fallback');

const source=fs.readFileSync('src/services/exerciseService.js','utf8').replace(/import[\s\S]*?from\s+['"][^'"]+['"];\s*/g,'').replaceAll('export const ','const ').replaceAll('export async function ','async function ');
const calls=[];const data={exercise_muscles:[{exercise_id:'one',muscle_id:'M02',priority:'primary'}],exercises:[{id:'one',name:'Real exercise',body_region:'Upper'}],exercise_equipment:[{exercise_id:'one',equipment_id:'E01'}],equipment:[{id:'E01',name:'Haltère'}],user_exercise_preferences:[{exercise_id:'one',preference_state:'FAVORI'}]};
data.exercise_library_v23=data.exercises;
data.exercise_manual_v23=[];
data.exercise_equipment_requirements_v2=[{option_group:1,equipment_id:'E01',min_quantity:2,is_optional:false}];
data.exercise_load_semantics=[{equipment_id:'E01',expected_implement_count:2,symmetric_load:true}];
let profileRpcReady=false;
const supabase={from(table){let id=null;return {select(){return this},order(){return this},range(){return this},in(){return this},eq(k,v){calls.push([table,k,v]);if(k==='id')id=v;return this},maybeSingle(){return Promise.resolve((data[table]??[]).find(e=>e.id===id)??null)},then(resolve){resolve(data[table]??[])}}},rpc:async(name,args)=>{
 if(name==='catalogue_exercise_back_links_v22'){
  if(!profileRpcReady)throw Object.assign(new Error('RPC absente'),{code:'PGRST202'});
  assert.deepEqual(args,{p_exercise_ids:['one']});
  return [];
 }
 if(name==='catalogue_exercise_muscles_v22'){
  if(!profileRpcReady)throw Object.assign(new Error('RPC absente'),{code:'PGRST202'});
  assert.deepEqual(args,{p_exercise_id:'RTN_TEST',p_routine:true});
  return [{muscle_id:'M19',priority:'primary'}];
 }
 assert.equal(name,'set_user_exercise_preference_v1');assert.equal(args.p_user_id,'athlete');calls.push([name,args.p_preference_state]);return {status:'SAVED',preference_state:args.p_preference_state};
}};
const authority=fs.readFileSync('src/services/catalogueVisibility.js','utf8').replace(/^export /gm,'');
const readCatalogueSurface=new Function(authority+';return readCatalogueSurface;')();
const api=new Function('supabase','getAuthenticatedUserWithRetry','runSupabaseRequestWithAuthRetry','exerciseArtworkPath',source+'\n'+authority+'\nreturn {getExercises,getExerciseById,getExercisesByIds,getExerciseFavorites,setExerciseFavorite,getExerciseMuscles,getExerciseEquipmentDetail};')(supabase,async()=>({id:'athlete'}),fn=>fn(),artwork.exerciseArtworkPath);
(async()=>{const result=await api.getExercises();assert.equal(result.length,1);assert.equal(result[0].name,'Real exercise');assert.deepEqual(result[0].equipmentNames,['Haltère']);assert.equal(result[0].sets,undefined);assert.equal(await api.getExerciseById('missing'),null,'No silent Air Squat fallback');assert.deepEqual(await api.getExerciseFavorites(),['one']);assert.deepEqual(await api.getExerciseMuscles('one'),[{id:'M02',priority:'primary'}]);assert.ok(calls.some(c=>c[0]==='exercise_muscles'&&c[1]==='exercise_id'&&c[2]==='one'));
  const equipmentDetail=await api.getExerciseEquipmentDetail('one');
  assert.equal(equipmentDetail.requirements[0].min_quantity,2);
  assert.equal(equipmentDetail.equipment[0].name,'Haltère');
  assert.equal(equipmentDetail.loadSemantics[0].symmetric_load,true);
  assert.deepEqual(await api.getExerciseMuscles('RTN_TEST',{routine:true}),[]);
  assert.deepEqual(await api.getExercises({manual:true}),[]);
  assert.deepEqual((await api.getExercisesByIds(['one'])).map(row=>row.id),['one']);
  const guardedReads=[];
  const guarded=await readCatalogueSurface('exercise_library_v23','exercises',async (table,qualified,column)=>{
    guardedReads.push([table,qualified,column]);
    if (table==='exercise_library_v23') throw {code:'PGRST205'};
    return column==='library_visible' ? ['visible'] : ['visible','withdrawn'];
  },'library_visible');
  assert.deepEqual(guarded,['visible']);
  assert.deepEqual(guardedReads,[['exercise_library_v23',true,undefined],['exercises',true,'library_visible']]);
  await assert.rejects(readCatalogueSurface('exercise_library_v23','exercises',async table=>{
    assert.equal(table,'exercise_library_v23');
    throw Object.assign(new Error('Permission denied'),{code:'42501'});
  },'library_visible'),{code:'42501'});
  assert.equal((await api.getExercises({pickerMetadata:true}))[0].isBack,true);
  profileRpcReady=true;
  assert.deepEqual(await api.getExerciseMuscles('RTN_TEST',{routine:true}),[{id:'M19',priority:'primary'}]);
  assert.equal((await api.getExercises({pickerMetadata:true}))[0].isBack,false);
  assert.equal(await api.setExerciseFavorite('one',true),true);assert.equal(await api.setExerciseFavorite('one',false),false);assert.ok(calls.some(c=>c[0]==='user_exercise_preferences'&&c[1]==='user_id'&&c[2]==='athlete'));console.log('PASS real catalogue adapter, exact detail ID, no fake dosage, authenticated shared favorites and guided filters');})().catch(e=>{console.error(e);process.exitCode=1});

const pickerSrc=fs.readFileSync('src/utils/composerPickerPresentation.js','utf8').replaceAll('export const ','const ').replaceAll('export function ','function ');
const picker=new Function(pickerSrc+'\nreturn {pickerType,filterPickerRows,pickerEquipmentMatches,pickerEquipmentFacetMatches,pickerEquipmentOptions,pickerAddableEquipment,pickerAddSessionEquipment};')();
const sample=[{id:'a',name:'Push-ups',originalName:'Pompe classique',bodyRegion:'Upper',exerciseType:'strength'},{id:'b',name:'Tractions',bodyRegion:'Upper',exerciseType:'Gymnastique',isBack:true},{id:'c',name:'Rameur',bodyRegion:'Full Body',exerciseType:'Cardio'},{id:'d',name:'Autre',exerciseType:'new_type'}];
assert.equal(picker.filterPickerRows(sample).length,4);
assert.deepEqual(picker.filterPickerRows(sample,{zone:'Upper',type:'skill'}).map(x=>x.id),['b']);
assert.deepEqual(picker.filterPickerRows(sample,{zone:'Back'}).map(x=>x.id),['b']);
assert.deepEqual(picker.filterPickerRows(sample,{search:'pompe'}).map(x=>x.id),['a']);
assert.equal(picker.pickerType(sample[2]),'conditioning');assert.equal(picker.pickerType(sample[3]),'general');

const gearRows=[{id:'push',equipmentIds:[]},{id:'body',equipmentIds:['E00']},{id:'band',equipmentIds:['band']},{id:'bar',equipmentIds:['bar']},{id:'assisted',equipmentIds:['bar','band']},{id:'dips',equipmentIds:['dip']},{id:'bench',equipmentIds:['bench','band']},{id:'unknown'}];
const compatible=(ids)=>gearRows.filter(row=>picker.pickerEquipmentMatches(row,ids)).map(row=>row.id);
assert.deepEqual(compatible(['band','bar']),['push','body','band','bar','assisted']);
assert.deepEqual(compatible(['band']),['push','body','band']);
assert.deepEqual(compatible([]),['push','body']);
assert.deepEqual(compatible(['bar']),['push','body','bar']);
const detailUI=fs.readFileSync('src/components/exercises/ExerciseDetail.js','utf8');
assert.match(detailUI,/import CatalogueMuscleMap from/);
assert.match(detailUI,/<CatalogueMuscleMap character=\{character\} primary=\{primary\} secondary=\{secondary\}/);
assert.match(detailUI,/fallback=\{flatMap\}/);
assert.match(detailUI,/character && \(!enlarged\?<CatalogueMuscleMap/);
assert.doesNotMatch(detailUI,/onToggleFavorite, MuscleMap/);
assert.match(detailRoute,/<ExerciseDetail\b/);
assert.doesNotMatch(detailRoute,/MuscleMap=|import CatalogueMuscleMap/);
for(const body of [detailUI,detailRoute])require('@babel/parser').parse(body,{sourceType:'module',plugins:['jsx']});
console.log('PASS common exercise detail owns interactive 3D and fallback, independent of entry route');
const pickerUI=fs.readFileSync('src/workout/ComposerExercisePickerPage.js','utf8');
assert.match(pickerUI,/const available=rows.filter\(row=>\(unrestricted\|\|pickerEquipmentMatches\(row,equipmentIds\)\)/);assert.match(pickerUI,/unrestricted=false/);
const selectAvailable=new Function('rows','unrestricted','pickerEquipmentMatches','equipmentIds','selectedIds',pickerUI.match(/const available=rows.filter\([^\n]+;/)[0]+'return available;');
assert.deepEqual(selectAvailable(gearRows,false,picker.pickerEquipmentMatches,['band'],['push']).map(r=>r.id),['body','band']);
assert.deepEqual(selectAvailable(gearRows,true,picker.pickerEquipmentMatches,[],['push']).map(r=>r.id),gearRows.map(r=>r.id),'Free routine catalogue is not restricted by session equipment or duplicate movements');
assert.match(pickerUI,/filterPickerRows\(available,/);
const composerUI=fs.readFileSync('src/workout/WeekComposerV7.js','utf8');
 // Both picker presentations and the recap must use the exact-ID artwork resolver,
 // even when the database's image_path is null. Never borrow another movement's image.
 assert.match(pickerUI,/import \{ exerciseArtworkPath \} from/);
 assert.match(pickerUI,/<ExerciseArtwork imagePath=\{exerciseArtworkPath\(row.id,row.imagePath\)\}/);
 assert.doesNotMatch(pickerUI,/inlineFilters\?<ExerciseArtwork/);
 assert.match(composerUI,/<ExerciseArtwork imagePath=\{exerciseArtworkPath\(exercise.id,exercise.imagePath\)\}/);
 for(const id of ['EX009','EX427']){
   assert.match(artwork.exerciseArtworkPath(id,null),/^https:\/\//,id);
 }
 assert.equal(artwork.exerciseArtworkPath('EX009','https://example.com/owned.webp'),'https://example.com/owned.webp');
 assert.equal(artwork.exerciseArtworkPath('EX583',null),null);
 for(const body of [pickerUI,composerUI]) require('@babel/parser').parse(body,{sourceType:'module',plugins:['jsx']});
 console.log('PASS shared artwork resolver for both picker modes and Composer recap; exact-ID and missing-image fallback');
assert.match(composerUI,/!pickerEquipmentMatches\(exercise, equipmentIds\)/);
assert.match(composerUI,/const pickerRows = pickerCatalogue.map/);
console.log('PASS equipment-scoped picker: bodyweight, single and combined gear, exclusion of missing requirements, no fallback to unfiltered candidates');

const sessionGear=gearRows.filter(row=>picker.pickerEquipmentMatches(row,['band','bar']));
assert.deepEqual(picker.filterPickerRows(sessionGear,{equipment:'band'}).map(r=>r.id),['band','assisted']);
assert.deepEqual(picker.filterPickerRows(sessionGear,{equipment:'bar'}).map(r=>r.id),['bar','assisted']);
assert.deepEqual(picker.filterPickerRows(sessionGear,{equipment:'E00'}).map(r=>r.id),['push','body']);
assert.deepEqual(picker.filterPickerRows(sessionGear,{equipment:'dip'}),[]);
assert.deepEqual(picker.pickerEquipmentOptions(['band','bar','band','E00'],[{id:'band',name:'Élastiques'},{id:'bar',name:'Barre de traction'},{id:'dip',name:'Dips'}]).map(e=>[e.key,e.label]),[['E00','Poids du corps'],['band','Élastiques'],['bar','Barre de traction']]);
const mixed=[{id:'row',equipmentIds:['band'],bodyRegion:'Upper',exerciseType:'strength',name:'Rowing'},{id:'pull',equipmentIds:['bar','band'],bodyRegion:'Upper',exerciseType:'skill',name:'Tractions assistées'},{id:'squat',equipmentIds:['band'],bodyRegion:'Lower',exerciseType:'strength',name:'Squat'}];
assert.deepEqual(picker.filterPickerRows(mixed,{equipment:'band',zone:'Upper',type:'strength',search:'rowing',favoritesOnly:true},['row','squat']).map(r=>r.id),['row']);
assert.match(pickerUI,/setView\('equipment'\)/);assert.match(pickerUI,/setEquipment\(''\)/);assert.match(composerUI,/referenceEquipment=\{referenceEquipment\}/);
console.log('PASS optional equipment facet, bodyweight, multi-equipment moves, combined filters and session-only equipment options');

const presetGear=[{id:'E00',name:'Poids du corps'},{id:'band',name:'Élastiques'},{id:'bar',name:'Barre de traction'},{id:'dip',name:'Barres de dips'}];
assert.deepEqual(picker.pickerAddableEquipment(presetGear,['band']).map(e=>e.id),['bar','dip']);
assert.deepEqual(picker.pickerAddSessionEquipment(['band'],['bar','bar','E00','unknown'],presetGear),['band','bar']);
const added=picker.pickerAddSessionEquipment(['band'],['bar'],presetGear);
assert.deepEqual(gearRows.filter(row=>picker.pickerEquipmentMatches(row,added)).map(row=>row.id),['push','body','band','bar','assisted']);
assert.match(pickerUI,/Ajouter du matériel/);assert.match(pickerUI,/onAddEquipment\(pendingEquipment\)/);assert.match(composerUI,/setPickerCatalogue\(rows\)/);assert.match(composerUI,/openExercisePicker\(replacementId,nextEquipmentIds\)/);assert.match(composerUI,/onAddEquipment=\{addPickerEquipment\}/);
console.log('PASS session-only additions from preset, no duplicate or unknown equipment, newly compatible exercises available');

assert.match(pickerUI,/import ExerciseDetail from/);
assert.match(pickerUI,/accessibilityLabel=\{'Détails de '\+row.name\}/);
assert.match(pickerUI,/onPress=\{\(\)=>setDetailId\(row.id\)\}/);
assert.match(pickerUI,/onSelect=\{selectFromDetail\}/);
assert.match(pickerUI,/if\(!detailExercise\|\|!canSelect\)return/);
assert.match(pickerUI,/onPress=\{\(\)=>onSelect\(row\)\}/);
assert.match(pickerUI,/selectDisabled=\{!canSelect\}/);
console.log('PASS separate browse and selection actions, shared detail, capacity protection');

const alt={id:'step',equipmentIds:['E11','E21'],equipmentCompatibility:{equipmentOk:true,environmentOk:true,selectedIds:['E11']}};
assert.equal(picker.pickerEquipmentMatches(alt,['E11']),true,'Server alternative group is authoritative');
assert.equal(picker.pickerEquipmentMatches(alt,['E21']),false,'Stale response must not authorize a different selection');
assert.equal(picker.pickerEquipmentMatches({...alt,equipmentCompatibility:{...alt.equipmentCompatibility,equipmentOk:false}},['E11']),false);
console.log('PASS authoritative compatibility and stale equipment response guard');
