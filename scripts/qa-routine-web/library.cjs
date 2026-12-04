const {launch,createDraft,waitText}=require('./manual.cjs');
const assert=require('node:assert/strict');

(async()=>{
const {page,browser,state,errors}=await launch({width:390,height:844},'dark',state=>{
  const owner='00000000-0000-0000-0000-000000000821';
  const id='00000000-0000-0000-0000-000000000824';
  const id2='00000000-0000-0000-0000-000000000825';
  const saved={user_id:owner,scope:'ROUTINE',id,name:'Déplacement lent privé',body_region:'Core',tracking_mode:'reps',
    movement_side:'bilateral',categories:['CORE'],instructions:'Repère initial',equipment_id:null,updated_at:'2026-12-01T10:00:00Z',archived_at:null};
  state.definitions.push(saved,{...saved,id:id2,name:'Exercice privé à archiver'});
  const historical={...saved,id:'00000000-0000-0000-0000-000000000829',name:'Routine historique',planned_minutes:15,category:'CORE',
    mechanic:'SETS_REPS',parameters:{},recurrence_days:[],exercises:[{exercise_id:null,name:saved.name,sets:1,reps:5,personal_exercise:{
      id,categories:['CORE'],tracking_mode:'reps',movement_side:'bilateral',instructions:saved.instructions
    }}]};
  state.routines.push(historical);
});
const id='00000000-0000-0000-0000-000000000824';
try{
  await createDraft(page);
  await page.getByText('Catalogue',{exact:true}).last().click();
  await page.getByRole('radio',{name:'Mes exercices',exact:true}).click();
  await waitText(page,'Déplacement lent privé');
  const search=page.getByRole('textbox',{name:'Rechercher dans Mes exercices'});
  await search.fill('deplacement');
  assert.equal(await page.getByText('Exercice privé à archiver',{exact:true}).count(),0);
  await page.getByRole('button',{name:'Modifier Déplacement lent privé'}).click();
  await page.getByRole('textbox',{name:'Nom du mouvement'}).fill('Déplacement contrôlé privé');
  await page.getByText('Enregistrer',{exact:true}).click();
  await waitText(page,'Déplacement contrôlé privé');
  assert.equal(state.routines[0].exercises[0].name,'Déplacement lent privé');
  await search.fill('');
  await page.getByRole('button',{name:'Archiver Exercice privé à archiver'}).click();
  await page.getByText('Confirmer l’archivage',{exact:true}).click();
  await page.getByText('Exercice privé à archiver',{exact:true}).waitFor({state:'hidden'});
  assert.ok(state.definitions[1].archived_at);
  await page.getByRole('checkbox',{name:'Déplacement contrôlé privé · Sélectionner'}).click();
  await page.getByRole('radio',{name:'Catalogue',exact:true}).click();
  await page.getByRole('checkbox',{name:/^Planche.*Sélectionner/}).first().click();
  await page.getByText('Valider ma sélection (2)',{exact:true}).click();
  await waitText(page,'2 exercices sélectionnés');
  await page.getByText('Configurer mes exercices',{exact:true}).click();
  await page.getByText('Continuer',{exact:true}).last().click();
  await page.getByRole('textbox',{name:'Nom de la routine'}).fill('Routine mixte nouvelle');
  await page.getByText('Créer ma routine',{exact:true}).click();
  await waitText(page,'Routine mixte nouvelle');
  await waitText(page,'MA ROUTINE');
  assert.equal(state.routines.length,2);
  assert.equal(state.routines[1].exercises[0].name,'Déplacement contrôlé privé');
  assert.equal(state.routines[1].exercises[0].personal_exercise.id,id);
  assert.equal(state.routines[1].exercises[0].exercise_id,null);
  assert.ok(state.routines[1].exercises[1].exercise_id);
  assert.equal(state.routines[0].exercises[0].reps,5);
  assert.deepEqual(errors,[]);
  console.log('PASS library: accent-insensitive search, edit, archive, old snapshot, official + personal reuse');
}catch(e){console.error((await page.locator('body').innerText()).slice(-4000));throw e;}
finally{await browser.close();}
})().catch(error=>{console.error(error);process.exitCode=1;});
