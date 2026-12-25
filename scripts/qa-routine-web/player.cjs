const {launch,waitText,screenshot}=require('./manual.cjs');
const assert=require('node:assert/strict');

const id='00000000-0000-0000-0000-000000000828';
const owner='00000000-0000-0000-0000-000000000821';
const personalId='00000000-0000-0000-0000-000000000829';
const base={name:'Parcours personnel',id,user_id:owner,category:'CORE',planned_minutes:15,recurrence_days:[],archived_at:null,created_at:'2026-12-01T10:00:00Z'};
const step=(name,patch)=>({exercise_id:null,name,...patch});
const personal=(tracking_mode,movement_side,patch)=>({...step('Mouvement personnel',patch),personal_exercise:{id:personalId,categories:['CORE'],tracking_mode,movement_side,instructions:'Utilise mes repères personnels.'}});
const samples=[
 {mechanic:'SETS_REPS',parameters:{},exercises:[personal('reps','unilateral',{sets:1,reps:5,execution_side_mode:'successive',reps_semantics:'per_side',rest_between_sides_seconds:2}),step('Texte libre ancien',{sets:1,reps:7})]},
 {mechanic:'CIRCUIT',parameters:{rounds:2,rest_seconds:1},exercises:[personal('distance','bilateral',{sets:1,distance_meters:32}),step('Texte libre ancien',{sets:1,reps:7})]},
 {mechanic:'HIIT',parameters:{rounds:1,work_seconds:3,rest_seconds:1},exercises:[personal('reps','unilateral',{execution_side_mode:'split_interval',duration_semantics:'total'}),step('Texte libre ancien',{})]},
 {mechanic:'TABATA',parameters:{blocks:1,work_seconds:20,rest_seconds:10},exercises:[personal('time','alternating',{tabata_block:1,execution_side_mode:'alternating',duration_semantics:'total'}),step('Texte libre ancien',{tabata_block:1})]},
];

async function test(sample){
 const {page,browser,state,errors}=await launch({width:390,height:844},sample.mechanic==='TABATA'?'dark':'light',state=>state.routines.push({...base,...sample}));
 const click=label=>page.getByText(label,{exact:true}).last().click();
 const localCheckpoint=()=>page.evaluate(owner=>JSON.parse(localStorage.getItem('ugerod.routine.active.v2:'+owner)||'null'),owner);
 try{
  await page.getByRole('button',{name:'Voir Parcours personnel',exact:true}).click();
  await click('Lancer la routine');
  await waitText(page,'Mouvement personnel');
  if(process.env.UGEROD_QA_ARTIFACTS)await page.screenshot({path:screenshot('routine-'+sample.mechanic.toLowerCase()+'.png')});
  await click('Consignes');
  await waitText(page,'Utilise mes repères personnels.');
  assert.equal(state.requests.user_personal_exercises,undefined,'Player must use the stored snapshot');
  if(sample.mechanic==='SETS_REPS'){
   await waitText(page,'Côté gauche');
   await click('Valider ce côté');
   await waitText(page,'RÉCUPÉRATION');
   await click('Mettre de côté');
   assert.equal(state.realizations.length,0);
   await page.reload();
   await page.getByText('Routine à reprendre · Parcours personnel',{exact:true}).waitFor();
   await page.getByText('Reprendre',{exact:true}).first().click();
   await waitText(page,'RÉCUPÉRATION');
   assert.equal((await localCheckpoint()).step.restKind,'side');
   await page.clock.install();
   await click('Démarrer le chrono');
   await page.clock.fastForward(2100);
   await waitText(page,'Côté droit');
   await click('Valider ce côté');
   await waitText(page,'Texte libre ancien');
   await click('Valider la série');
   await waitText(page,'ROUTINE TERMINÉE');
   await click('Valider ma routine');
   await page.waitForFunction(owner=>!localStorage.getItem('ugerod.routine.active.v2:'+owner),owner);
   assert.equal(state.realizations.length,1);
  } else if(sample.mechanic==='CIRCUIT'){
   await waitText(page,'MÈTRES');
   await waitText(page,'32');
   await click('Valider l’exercice');
   await waitText(page,'Texte libre ancien');
   await click('Valider l’exercice');
   await waitText(page,'RÉCUPÉRATION');
   await page.clock.install();
   await click('Démarrer le chrono');
   await page.clock.fastForward(1100);
   await waitText(page,'TOUR 2 / 2');
   await waitText(page,'MÈTRES');
  } else {
   const tabata=sample.mechanic==='TABATA';
   await waitText(page,tabata?'Alterne les côtés pendant l’effort':'Côté gauche');
   if(tabata)await waitText(page,'CYCLE 1 / 8');
   await page.clock.install();
   await click('Démarrer le chrono');
   await page.clock.fastForward(tabata?30100:1100);
   if(tabata)await waitText(page,'CYCLE 2 / 8');
   else{
    await waitText(page,'Côté droit');
    await page.clock.fastForward(3100);
    await page.waitForFunction(owner=>JSON.parse(localStorage.getItem('ugerod.routine.active.v2:'+owner)).step.index===1,owner);
   }
   await waitText(page,'Texte libre ancien');
   assert.equal(state.realizations.length,0);
  }
  if(sample.mechanic!=='SETS_REPS'){
   await click('Abandonner');
   await click('Confirmer');
   await page.waitForFunction(owner=>!localStorage.getItem('ugerod.routine.active.v2:'+owner),owner);
   assert.equal(state.realizations.length,0);
  }
  assert.deepEqual(errors,[]);
  console.log('PASS Player '+sample.mechanic+' · private snapshot, phases, '+(sample.mechanic==='SETS_REPS'?'resume and completion':'abandon without completion'));
 }catch(e){console.error((await page.locator('body').innerText()).slice(-4000));throw e;}
 finally{await browser.close();}
}
(async()=>{for(const sample of samples)await test(sample);})().catch(error=>{console.error(error);process.exitCode=1;});
