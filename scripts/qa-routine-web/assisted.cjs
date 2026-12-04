const {launch,createDraft,waitText,fixtures,screenshot}=require('./manual.cjs');
const assert=require('node:assert/strict');

fixtures.routine_catalogue_exercises.push({
 id:'RTN_SIDE_LYING_HIP_ABDUCTION',name_fr:'Abduction de hanche allongé sur le côté',
 name_en:'Side-Lying Hip Abduction',aliases:['Abduction de hanche au sol'],categories:['PHYSIO'],
 body_region:'Lower',area:'Hanche',family:'Mobilisation active',difficulty:'beginner',
 description:'Allongé sur le côté, la jambe du dessus se soulève latéralement avec le genou tendu.',
 equipment_id:'E01',equipment_optional:true,tracking_modes:['reps'],movement_side:'unilateral',
});
fixtures.equipment.push({id:'E01',name:'Tapis',category:'support'});
fixtures.exercise_equipment=[{exercise_id:'EX095',equipment_id:'E01'}];

const source='Debout, je passe un élastique entre mes jambes, je lève la jambe gauche latéralement puis je passe à l’autre jambe.';
async function begin(page,category,text){
 await createDraft(page,category);
 await page.getByText('Exercice personnel',{exact:true}).last().click();
 await page.getByRole('textbox',{name:'Décris ton exercice'}).fill(text);
}
async function analyze(page){
 await page.getByText('Analyser mon exercice',{exact:true}).click();
 await page.getByRole('heading',{name:'TON EXERCICE',exact:true}).waitFor();
}
async function run(width,theme,scenario){
 const {page,browser,state,errors}=await launch({width,height:844},theme);
 try{
  if(scenario==='variant'){
   await begin(page,'Kiné',source);
   await page.getByRole('textbox',{name:'Consignes personnelles'}).fill('Mes repères existants.');
   await analyze(page);
   await waitText(page,'Abduction de hanche debout avec élastique');
   await waitText(page,'Unilatéral');
   await waitText(page,'Élastiques');
   await waitText(page,'Contexte de ta routine');
   await waitText(page,'Non renseigné');
   assert.equal(await page.getByText('Cet exercice pourrait te convenir',{exact:true}).count(),0);
   assert.equal(state.definitions.length,0);
   await page.screenshot({path:screenshot('assisted-'+theme+'.png')});
   await page.getByRole('button',{name:'Ajouter ou modifier des informations'}).click();
   await page.getByRole('textbox',{name:'Nom du mouvement'}).fill('Mon abduction debout');
   assert.equal(await page.getByRole('textbox',{name:'Consignes personnelles'}).inputValue(),'Mes repères existants.');
   await page.getByRole('radio',{name:'Répétitions',exact:true}).click();
   await page.getByText('Revenir au résultat',{exact:true}).click();
   await waitText(page,'Mon abduction debout');
   await waitText(page,'Renseigné par toi');
   await page.getByText('Confirmer et ajouter',{exact:true}).click();
   await waitText(page,'1 exercice sélectionné');
   assert.equal(state.definitions.length,1);
   const item=state.definitions[0];
   assert.equal(item.original_description,source);
   assert.equal(item.instructions,'Mes repères existants.');
   assert.equal(item.name,'Mon abduction debout');
   assert.equal(item.tracking_mode,'reps');
   assert.equal(item.movement_side,'unilateral');
   assert.equal(item.equipment_id,'E05');
   assert.deepEqual(item.categories,['PHYSIO']);
  } else if(scenario==='offline-catalogue'){
   state.catalogueUnavailable=true;
   const unknown='Le petit pingouin cosmique du matin';
   await begin(page,'Conditioning',unknown);
   await analyze(page);
   await waitText(page,'Catalogue indisponible. Tu peux compléter et créer ton exercice.');
   assert.equal(await page.getByText('Cet exercice pourrait te convenir',{exact:true}).count(),0);
   await page.getByText('Confirmer et ajouter',{exact:true}).click();
   await waitText(page,'1 exercice sélectionné');
   assert.equal(state.definitions[0].original_description,unknown);
   assert.equal(state.definitions[0].tracking_mode,null);
  } else if(scenario==='needs-name'){
   const unknown='Je monte et je redescends mais je ne sais pas de quel geste il s’agit.';
   await begin(page,'Kiné',unknown);
   await analyze(page);
   await waitText(page,unknown);
   await waitText(page,'À renseigner');
   await page.getByText('Confirmer et ajouter',{exact:true}).click();
   await waitText(page,'Renseigne le nom du mouvement.');
   assert.equal(state.definitions.length,0);
   assert.equal(await page.getByText('Cet exercice pourrait te convenir',{exact:true}).count(),0);
   await page.getByRole('button',{name:'Ajouter ou modifier des informations'}).click();
   await page.getByRole('textbox',{name:'Nom du mouvement'}).fill('Mouvement personnel');
   await page.getByText('Revenir au résultat',{exact:true}).click();
   await page.getByText('Confirmer et ajouter',{exact:true}).click();
   await waitText(page,'1 exercice sélectionné');
   assert.equal(state.definitions[0].original_description,unknown);
  } else {
   await begin(page,'Abdos & gainage','Plank');
   await analyze(page);
   await waitText(page,'Cet exercice pourrait te convenir');
   await page.getByRole('button',{name:/Voir la fiche de Planche/}).click();
   await waitText(page,'Fiche exercice');
   assert.equal(state.definitions.length,0);
   await page.getByText('Retour à ton exercice',{exact:true}).click();
   await waitText(page,'Confirmer et ajouter');
   await page.screenshot({path:screenshot('suggestion-'+theme+'.png')});
   if(scenario==='official'){
    await page.getByRole('button',{name:/Voir la fiche de Planche/}).click();
    await page.getByText('Ajouter l’exercice officiel',{exact:true}).click();
    await waitText(page,'1 exercice sélectionné');
    assert.equal(state.definitions.length,0);
   } else {
    await page.getByText('Confirmer et ajouter',{exact:true}).click();
    await waitText(page,'1 exercice sélectionné');
    assert.equal(state.definitions.length,1);
    assert.equal(state.definitions[0].original_description,'Plank');
    assert.equal(state.definitions[0].tracking_mode,'time');
   }
  }
  assert.deepEqual(errors,[]);
  console.log('PASS assisted '+scenario+' '+width+'px '+theme);
 }catch(e){console.error((await page.locator('body').innerText()).slice(-4000));await page.screenshot({path:screenshot('assisted-error.png')});throw e;}
 finally{await browser.close();}
}
(async()=>{
 await run(390,'light','variant');
 await run(320,'dark','official');
 await run(390,'light','private-despite-suggestion');
 await run(320,'dark','offline-catalogue');
 await run(320,'dark','needs-name');
})()
 .catch(e=>{console.error(e);process.exitCode=1;});
