const {chromium}=require(process.env.UGEROD_QA_PLAYWRIGHT??'playwright-core');
const fs=require('node:fs');
const os=require('node:os');
const path=require('node:path');
const origin=new URL(process.env.UGEROD_QA_ORIGIN??'http://127.0.0.1:3000/');
const diagnosticDirectory=process.env.UGEROD_QA_ARTIFACTS??path.join(os.tmpdir(),'ugerod-routine-web-qa');
fs.mkdirSync(diagnosticDirectory,{recursive:true});
const screenshot=filename=>path.join(diagnosticDirectory,filename);
const assert=require('node:assert/strict');
const user={id:'00000000-0000-0000-0000-000000000821',aud:'authenticated',role:'authenticated',app_metadata:{},user_metadata:{},created_at:'2026-01-01T10:00:00Z'};
const b64=data=>Buffer.from(JSON.stringify(data)).toString('base64url');
const session={access_token:b64({alg:'HS256'})+'.'+b64({sub:user.id,role:'authenticated',exp:2000000000})+'.fixture',token_type:'bearer',expires_at:2000000000,expires_in:36000,refresh_token:'fixture-refresh',user};
const fixtures={
 equipment:[{id:'E00',name:'Aucun',category:'corps'},{id:'E05',name:'Élastiques',category:'petit matériel'},{id:'E03',name:'Haltères',category:'petit matériel'}],
 exercises:[{id:'EX095',name:'Plank',display_name:'Planche',exercise_type:'stability',body_region:'Core',movement_pattern:'Core',description:'En planche sur les avant-bras.',instructions:'Garde le tronc stable.',tracking_modes:['time']}],
 routine_catalogue_exercises:[{id:'RTN_TEST',name_fr:'Planche haute',name_en:'High plank',aliases:['planche sur les mains'],categories:['CORE'],body_region:'Core',area:'Abdos et gainage',family:'Anti-extension',difficulty:'beginner',description:'Planche sur les mains.',instructions:'Tiens la position.',equipment_id:null,tracking_modes:['time'],movement_side:'bilateral'}],
};
async function mock(context){
 const state={definitions:[],routines:[],realizations:[],serviceWrites:[],failOnce:false,catalogueUnavailable:false,attempts:[],requests:{}};
 await context.route(/\/(?:auth|rest|functions)\/v1\//,async route=>{
  const req=route.request(),u=new URL(req.url()),method=req.method(),table=u.pathname.split('/').at(-1);
  const object=req.headers().accept?.includes('vnd.pgrst.object');
  const json=(data,status=200)=>route.fulfill({status,contentType:'application/json',body:JSON.stringify(data)});
  if(u.pathname.endsWith('/auth/v1/user'))return json({user});
  if(u.pathname.includes('/auth/v1/'))return json(session);
  state.requests[table]=(state.requests[table]??0)+1;
  if(state.catalogueUnavailable&&['exercises','routine_catalogue_exercises'].includes(table)){
   return json({code:'PGRST000',message:'Catalogue indisponible'},503);
  }
  const rows={
   user_routines:state.routines,user_routine_realizations:state.realizations,user_personal_exercises:state.definitions,
   equipment_catalog_v2:fixtures.equipment, ...fixtures,
  }[table]??[];
  const filters=Object.fromEntries([...u.searchParams].filter(([,v])=>v.startsWith('eq.')).map(([k,v])=>[k,v.slice(3)]));
  const select=()=>rows.filter(row=>Object.entries(filters).every(([k,v])=>String(row[k])===v))
    .filter(row=>!u.searchParams.has('archived_at')||!row.archived_at);
  if(method==='GET') return json(object?select()[0]??null:select());
  if(!['user_routines','user_routine_realizations','user_personal_exercises'].includes(table)) {
   if(table!=='week_composer_exercise_compatibility_v1')state.serviceWrites.push(table);
   return json(null);
  }
  const input=req.postDataJSON();
  if(table==='user_personal_exercises'&&method==='POST'){
   state.attempts.push(input.id);
   if(state.failOnce){state.failOnce=false;return json({code:'PGRST000',message:'Erreur simulée'},503);}
  }
  if(method==='POST'&&rows.some(r=>input.id&&r.id===input.id))return json([],201);
  const base={...(table==='user_personal_exercises'?{scope:'ROUTINE'}:{}),user_id:user.id,created_at:'2026-12-01T09:00:00Z',updated_at:new Date().toISOString(),archived_at:null};
  const item=method==='POST'?{...base,id:input.id??'00000000-0000-0000-0000-00000000'+String(821+rows.length+1).padStart(4,'0'),...input}
   :select().length?Object.assign(select()[0],input,{updated_at:new Date().toISOString()}):null;
  if(item&&table==='user_personal_exercises')item.equipment=fixtures.equipment.find(e=>e.id===item.equipment_id)??null;
  if(item&&method==='POST')rows.push(item);
  return json(object?item:item?[item]:[],method==='POST'?201:200);
 });
 return state;
}
async function createDraft(page,category='Abdos & gainage'){
 await page.getByText('Créer une routine',{exact:true}).last().click();
 await page.getByText(category,{exact:true}).last().click();
 await page.getByText('Continuer',{exact:true}).last().click();
 await page.getByText('Choisir ce format',{exact:true}).last().click();
}
const waitText=(page,text)=>page.getByText(text,{exact:true}).last().waitFor({state:'visible'});
async function launch(viewport,theme,seed=()=>{}){
 const browser=await chromium.launch({executablePath:process.env.UGEROD_QA_CHROMIUM??'/usr/bin/chromium',headless:true,args:['--no-sandbox','--disable-dev-shm-usage']});
 const context=await browser.newContext({viewport,isMobile:true,hasTouch:true,deviceScaleFactor:1,serviceWorkers:'block'});
 const storageKey=process.env.UGEROD_QA_AUTH_KEY??`sb-${origin.hostname.split('.')[0]}-auth-token`;
 await context.addInitScript(({theme,session,storageKey})=>{
  localStorage.setItem('ugerod.ui.theme.mode.v1',theme);
  localStorage.setItem(storageKey,JSON.stringify(session));
 },{theme,session,storageKey});
 const state=await mock(context);
 seed(state);
 const page=await context.newPage();
 page.setDefaultTimeout(15000);
 const errors=[];
 page.on('pageerror',e=>errors.push(e.message));
 await page.goto(new URL('routines',origin).toString(),{waitUntil:'domcontentloaded',timeout:45000});
 return {browser,context,state,page,errors};
}
async function manual(width,theme){
 const {browser,page,state,errors}=await launch({width,height:844},theme);
 try{
  await createDraft(page);
  await page.getByText('Exercice personnel',{exact:true}).last().click();
  await page.getByRole('button',{name:'Créer et ajouter',exact:true}).click();
  await waitText(page,'Renseigne le nom du mouvement.');
  await page.getByRole('textbox',{name:'Nom du mouvement'}).fill('Mouvement annulé');
  await page.getByRole('button',{name:'Retour',exact:true}).last().click();
  assert.equal(state.definitions.length,0);
  await page.getByText('Exercice personnel',{exact:true}).last().click();
  const name=page.getByRole('textbox',{name:'Nom du mouvement'});
  assert.equal(await name.inputValue(),'');
  await name.fill('Mouvement personnel QA');
  await page.waitForFunction(()=>Array.from(document.querySelectorAll('[role="heading"]')).some(node=>node.textContent==='EXERCICE PERSONNEL'&&node.getBoundingClientRect().top<90));
  await page.screenshot({path:screenshot('manual-'+theme+'.png')});
  state.failOnce=true;
  await page.getByRole('button',{name:'Créer et ajouter',exact:true}).click();
  await page.getByRole('alert').last().waitFor({state:'visible'});
  assert.equal(await name.inputValue(),'Mouvement personnel QA');

  await page.getByRole('button',{name:'Créer et ajouter',exact:true}).click();
  await waitText(page,'1 exercice sélectionné');
  assert.equal(state.definitions.length,1);
  assert.equal(state.definitions[0].tracking_mode,null);
  assert.equal(state.attempts[0],state.attempts[1]);
  await page.getByText('Configurer mes exercices',{exact:true}).last().click();
  await page.getByText('Continuer',{exact:true}).last().click();
  await waitText(page,'Choisis une unité de prescription pour Mouvement personnel QA.');
  await page.getByRole('button',{name:/options.*Mouvement personnel QA/i}).click();
  await page.getByText('Répétitions',{exact:true}).last().click();
  await page.getByText('Continuer',{exact:true}).last().click();
  await page.getByRole('textbox',{name:'Nom de la routine'}).fill('Routine personnelle QA');
  if(theme==='light'){
   await page.getByRole('tab',{name:'Chaque semaine'}).click();
   assert.equal(await page.getByRole('button',{name:/Créer ma routine/}).isDisabled(),true);
   await page.getByRole('checkbox',{name:'Lun',exact:true}).click();
   await page.getByRole('switch',{name:'Définir un engagement hebdomadaire'}).click();
   await page.getByRole('button',{name:'Augmenter l’objectif'}).click();
   await page.getByText('Modifier',{exact:true}).last().click();
   await page.getByText('Exercices',{exact:true}).last().click();
   await waitText(page,'1 exercice sélectionné');
   await page.getByText('Configurer mes exercices',{exact:true}).last().click();
   await page.getByText('Continuer',{exact:true}).last().click();
   assert.equal(await page.getByRole('textbox',{name:'Nom de la routine'}).inputValue(),'Routine personnelle QA');
  }
  await page.getByText('Créer ma routine',{exact:true}).last().click();
  await waitText(page,'MA ROUTINE');
  assert.deepEqual(state.routines.map(row=>row.exercises[0].exercise_id),[null]);
  assert.equal(state.routines[0].exercises[0].personal_exercise.id,state.definitions[0].id);
  if(theme==='light'){
   const [created]=state.routines;
   assert.deepEqual(created.recurrence_days,[1]);
   const goals=await page.evaluate(owner=>JSON.parse(localStorage.getItem('ugerod.routine.goals.v1:'+owner)),user.id);
   assert.equal(goals[created.id][0].target,4);
  }
  assert.deepEqual(state.serviceWrites,[]);
  assert.deepEqual(errors,[]);
  console.log('PASS manual '+width+'px '+theme+' · name, cancel, retry without duplication, optional fields, step 05, routine save');
 }catch(e){console.error((await page.locator('body').innerText()).slice(-4000));await page.screenshot({path:screenshot('manual-error.png')});throw e;}
 finally{await browser.close();}
}
if(require.main===module) (async()=>{await manual(390,'light');await manual(320,'dark');})().catch(error=>{console.error(error);process.exitCode=1;});
module.exports={launch,createDraft,waitText,fixtures,screenshot};
