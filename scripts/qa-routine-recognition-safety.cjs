const assert = require('node:assert/strict');
const {sourceLoader,lines,snapshot} = require('./qa-routine-recognition-common.cjs');
const raw=snapshot();
const movementCatalogue=raw.dedicated.map(row=>({
  id:row.id,name:row.name_fr,originalName:row.name_en,routineOnly:true,routineCategories:row.categories,
  nameEntry:{fr:row.name_fr,en:row.name_en,aliases:row.aliases,priority:'fr'},
  bodyRegion:row.body_region,trackingModes:row.tracking_modes,movementSide:row.movement_side,
  description:row.description,instructions:row.instructions,variantOf:row.variant_of,
  equipmentIds:row.equipment_id?[row.equipment_id]:[],equipmentOptional:row.equipment_optional,
})).concat(raw.sport.map(row=>({
  id:row.id,name:row.display_name??row.name,originalName:row.name,bodyRegion:row.body_region,
  trackingModes:row.tracking_modes,movementSide:row.movement_side,description:row.description,instructions:row.instructions,
  equipmentIds:raw.links.filter(link=>link.exercise_id===row.id).map(link=>link.equipment_id),
})));
const equipmentCalls=[];
const table={
  equipment_catalog_v23:raw.equipmentView,
  equipment:raw.equipment,
};
const from=name=>{
  let rows=table[name];
  assert.ok(rows);
  equipmentCalls.push(name);
  return {
    select(){return this;},
    order(){return this;},
    eq(key,value){rows=rows.filter(row=>row[key]===value);return this;},
    then(resolve,reject){return Promise.resolve({data:rows,error:null}).then(resolve,reject);},
  };
};
const load=sourceLoader({
  'src/lib/supabase.js':{supabase:{from}},
  'src/lib/supabaseAuthRetry.js':{
    getAuthenticatedUserWithRetry:async()=>({id:'routine-test'}),
    runSupabaseRequestWithAuthRetry:async request=>(await request()).data,
  },
});
const {analyzePersonalRoutineExercise}=load('services/personalRoutineExerciseAnalysis.js');
const {getEquipmentCatalog,getPersonalRoutineEquipmentCatalog}=load('services/equipmentService.js');
async function run(){
  assert.equal((await getEquipmentCatalog()).length,52);
  assert.deepEqual(equipmentCalls,['equipment_catalog_v23']);
  const equipment=await getPersonalRoutineEquipmentCatalog();
  assert.equal(equipment.length,53);
  assert.equal(equipment.filter(item=>item.id==='E00').length,1);
  assert.deepEqual(equipmentCalls,['equipment_catalog_v23','equipment_catalog_v23','equipment']);
  const analyze=(text,category='PHYSIO',mechanic='SETS_REPS',catalogue=movementCatalogue)=>
    analyzePersonalRoutineExercise(text,{category,mechanic,catalogue,equipment});
  const inputs=lines('corpus.jsonl');
  const expected=lines('attendus.jsonl');
  for(const [index,row] of inputs.entries()){
    const excluded=expected[index].negatedEquipment;
    if(excluded){
      assert.notEqual(analyze(row.input,row.category,row.format).fields.equipment_id.value,excluded,row.id);
    }
    if(['AMB-043','PHY-0100','COR-0634','COR-0636'].includes(row.id)){
      for(const category of ['PHYSIO','MOBILITY','CORE','CONDITIONING'])
        for(const format of ['SETS_REPS','CIRCUIT','HIIT','TABATA'])
          assert.equal(analyze(row.input,category,format).suggestion,null,row.id+'/'+category+'/'+format);
    }
  }
  assert.equal(analyze('Je serre un ballon entre mes genoux, sans élastique.').fields.equipment_id.value,null);
  assert.equal(analyze('Flexion assise, sans haltère et kettlebell.').fields.equipment_id.value,null);
  assert.equal(analyze('Avec un élastique, mais pas d’haltère.').fields.equipment_id.value,'E05');
  assert.equal(analyze('Cardio : je marche sans matériel.').fields.equipment_id.value,'E00');
  assert.equal(analyze('Squat avec ou sans élastique.').fields.equipment_id.value,null);
  assert.equal(analyze('Burpee sans pompe','CONDITIONING').suggestion.id,'EX145');
  assert.equal(analyze('Planche sur les avant-bras','CORE','HIIT').suggestion.id,'RTN_FOREARM_PLANK');
  assert.equal(analyze('Planche sur les avant-bras','CORE').fields.body_region.value,'Core');
  assert.equal(analyze('Planche haute, 30s','CORE').fields.tracking_mode.value,'time');
  assert.equal(analyze('Marche rapide 50m','CONDITIONING').fields.tracking_mode.value,'distance');
  assert.equal(analyze('CrUnSh, 10rep','CORE').fields.tracking_mode.value,'reps');
  assert.equal(analyze('Jambe G uniquement').fields.movement_side.value,'unilateral');
  assert.equal(analyze('Je tourne d’un côté puis de l’autre.').fields.movement_side.value,'alternating');
  const mixed=analyze('Je monte sur les deux pieds puis je redescends sur une seule jambe.');
  assert.equal(mixed.fields.movement_side.value,null);
  assert.equal(mixed.preserveInstructions,true);
  assert.equal(analyze('Je reste assis sans bouger le buste et mon geste exact est introuvable.').fields.name.value,null);
  const ball=analyze('Je suis allongé, je mets un ballon entre mes genoux et je serre.');
  assert.equal(ball.fields.name.value,'Adduction de hanche allongée avec ballon');
  assert.equal(ball.fields.equipment_id.value,null);
  assert.equal(ball.preserveInstructions,true);
  assert.equal(analyze("Je fais les lettres de l'alphabet avec mon pied.").fields.name.value,'Alphabet de cheville');
  assert.equal(analyze('Je rentre le menton sans baisser la tête.').fields.name.value,'Rétraction cervicale');
  assert.equal(analyze('Je ramasse une serviette avec mes orteils.').fields.name.value,'Froissement de serviette avec les orteils');
  assert.equal(analyze("Coude collé au corps, je tire l'élastique vers l'extérieur.").fields.name.value,'Rotation externe de l’épaule avec élastique');
  assert.ok(['Chat-vache','Dos rond / dos creux'].includes(analyze('Je fais le dos rond puis le dos creux.').fields.name.value));
  assert.ok(['Bird Dog','Extension bras et jambe opposés à quatre pattes'].includes(
    analyze('À quatre pattes, je tends le bras et la jambe opposés.').fields.name.value));
  assert.equal(analyze('Je marche avec un poids dans chaque main.').fields.name.value,'Porté du fermier');
  assert.equal(analyze('Je marche avec un poids dans chaque main.').fields.equipment_id.value,null);
  assert.equal(analyze('Je marche sur le tapis de course, 30 sec.').fields.equipment_id.value,'E27');
  assert.equal(analyze('Je pose un tapis de sol.').fields.equipment_id.value,'E01');
  assert.equal(analyze('Debout je soulève la jambe latéralement, sans bande.').original,'Debout je soulève la jambe latéralement, sans bande.');
  assert.equal(analyze('Je remonte mon haltère.').fields.tracking_mode.value,null);
  assert.equal(analyze('Assault Bike, bras seuls et pieds hors pédales','CONDITIONING').suggestion,null);
  assert.equal(analyze('Je ramène les orteils vers mon tibia ou je pointe vers le bas.').fields.name.value,null);
  assert.equal(analyze('Sur une chaise, je serre un livre devant le sternum et j’ouvre le haut du dos autour du dossier.','MOBILITY').suggestion,null);
  console.log('PASS negations, official safety contexts, bodyweight loader, movement grammar, units, side combinations and original evidence');
}
run().catch(error=>{console.error(error);process.exitCode=1;});
