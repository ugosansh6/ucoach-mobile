#!/usr/bin/env node
'use strict';
const fs=require('node:fs');
const { parse }=require('@babel/parser');
const strip=s=>s.replace(/import[\s\S]*?from\s+['"][^'"]+['"];\s*/g,'').replaceAll('export const ','const ').replaceAll('export async function ','async function ').replaceAll('export function ','function ');
const load=(path,names)=>new Function(strip(fs.readFileSync(path,'utf8'))+';return {'+names.join(',')+'};')();

async function exerciseEditorFallback(helper, check) {
 const editor=fs.readFileSync('src/workout/WeekComposerV7.js','utf8');
 const ast=parse(editor,{sourceType:'module',plugins:['jsx']});
 const component=ast.program.body.map(node=>node.declaration ?? node)
  .find(node=>node.type==='FunctionDeclaration' && node.id.name==='WeekComposerV7');
 const handler=component.body.body.find(node=>node.type==='FunctionDeclaration' && node.id.name==='goToExercises');
 const run=async ({stale=false,catalogueUnavailable=false,freeSelection=true}={})=>{
  const state={};
  const latestComposition={current:'original'};
  const selectionMap={SKILL:['existing-b','existing-a']};
  const selectedItem={planItemId:'fixture-model-draft'};
  const environment={
   architecture:{blocks:[{type:'SKILL',minutes:15},{type:'WARMUP',minutes:8}]},
   latestComposition,selectedItem,selectionMap,freeSelection,
   candidateMap:{SKILL:[{id:'existing-a'},{id:'existing-b'}]},
   guidedComposer:false,composerPreferences:null,outdoorEngine:false,outdoorContext:null,skillTargetPath:null,skillEngineVersion:null,
   environmentCode:'HOME',targetRegion:'Lower',equipmentIds:[],intent:{focus:'Strength'},dateKey:'2026-12-11',
   getComposerExerciseCandidates:async({blockType})=>{
    if(catalogueUnavailable)throw Error('catalogue unavailable');
    return [{id:blockType==='SKILL'?'new-skill':'new-warmup'}];
   },
   getComposerCandidateEvidence:async args=>{
    state.historyRequest=args;
    if(stale)latestComposition.current='changed';
    throw Error('history unavailable');
   },
   composerManualEvidenceFallback:helper,
   composerExerciseSlotLimit:()=>3,
   selectComposerDefaultExercises:()=>{
    state.ranked=true;
    return {SKILL:['new-skill'],WARMUP:['new-warmup']};
   },
   console:{warn:()=>{}},
  };
  for(const name of ['Busy','Error','CandidateMap','CandidateEvidence','SelectionMap','AutomaticSeriesSelections',
   'StrengthAssessment','StrengthAssessmentError','StrengthAssessmentSignature','PreviewSignature','PrescriptionPreview',
   'PreviewIssue','RecapEditingBlock','ExerciseBlockIndex','ExpandedExerciseId','Step']){
   environment[`set${name}`]=value=>{state[name]=value;};
  }
  const execute=new Function(...Object.keys(environment),`${editor.slice(handler.start,handler.end)}\nreturn goToExercises();`);
  await execute(...Object.values(environment));
  check(state.Busy===false,'editor exits busy state');
  check(selectionMap.SKILL.join(',')==='existing-b,existing-a','editor keeps the restored draft immutable');
  return state;
 };
 const manual=await run();
 check(manual.Step===3 && manual.SelectionMap.SKILL.join(',')==='existing-b,existing-a'
  && manual.SelectionMap.WARMUP.length===0 && manual.CandidateMap.SKILL.some(row=>row.id==='existing-b')
  && !manual.ranked && !Object.keys(manual.AutomaticSeriesSelections).length && manual.PrescriptionPreview===null
  && manual.historyRequest.planItemId==='fixture-model-draft','editor opens the restored draft manually in original order');
 const stale=await run({stale:true});
 check(stale.Step===undefined && stale.SelectionMap===undefined && !stale.ranked,'stale history response cannot load the former draft');
 const catalogue=await run({catalogueUnavailable:true});
 check(catalogue.Step===undefined && catalogue.historyRequest===undefined
  && catalogue.Error.includes('Impossible de charger'),'catalogue failure keeps the editor on its prior step');
 const legacy=await run({freeSelection:false});
 check(legacy.Step===3 && legacy.ranked && legacy.SelectionMap.SKILL.join(',')==='existing-b,existing-a',
  'historical composer retains its ranking and restored selection');
}

module.exports=async function run(){
 const p=load('src/utils/composerFreeSelection.js',['composerInitialFreeSelectionVersion','composerFreeSelectionLimit','composerFreeSeriesMode','composerFreeCoachNotes','composerFreeSelectionActive','composerFreeSeriesPreviewExercise','composerManualEvidenceFallback']);
 const runtime=load('src/utils/composerSkillExecution.js',['usesSequentialStrengthExecution','skillExecutionUnits']);
 const check=(v,m)=>{if(!v)throw Error(m)};
 const common={version:'COMPOSER_FREE_SELECTION_V1',environmentCode:'HOME',legacyLimit:3};
 for(const type of ['SKILL','STRENGTH','WARMUP'])check(p.composerFreeSelectionLimit({...common,type})===Infinity,type+' max');
 check(p.composerFreeSelectionLimit({...common,type:'SKILL',skillTarget:'HANDSTAND_HSPU'})===3,'technical');
 check(p.composerFreeSelectionLimit({...common,type:'TABATA',legacyLimit:2})===2,'tabata');
 check(p.composerFreeSelectionLimit({...common,type:'WOD',contracts:[{found:true,min_exercises:2,max_exercises:6}]})===6,'wod');
 check(p.composerFreeSelectionLimit({...common,type:'WOD'})===Infinity,'no invented fallback');
 check(p.composerFreeSelectionLimit({...common,type:'SKILL',version:null})===3,'legacy');
 check(p.composerFreeSelectionLimit({...common,type:'SKILL',environmentCode:'OUTDOOR'})===3,'legacy Outdoor');
 check(p.composerFreeSelectionLimit({...common,type:'SKILL',environmentCode:'OUTDOOR',outdoorEngine:true})===Infinity,'versioned Outdoor');
 check(p.composerInitialFreeSelectionVersion()===common.version,'DEV release gate enabled');
 check(p.composerInitialFreeSelectionVersion(false)===null,'explicit closed gate');
 check(p.composerInitialFreeSelectionVersion(true)===common.version,'explicit open gate');
 check(p.composerFreeSeriesMode('SKILL',['a','b'],{SKILL:['a','b']},{})==='AUTOMATIC','auto');
 check(p.composerFreeSeriesMode('SKILL',['a','b'],{SKILL:['a','b']},{SKILL:{exercises:{a:{sets:3}}}})==='MANUAL','manual');
 const ex=Array.from({length:12},(_,i)=>({name:'fixture '+i,sessionExerciseId:String(i),prescriptionJson:{composer_series_version:'COMPOSER_FREE_SERIES_V1',sets:2,execution_target_reps:5,rest_seconds:75}}));
 check(runtime.usesSequentialStrengthExecution(ex,null,{},null),'new strength runtime');
 check(runtime.skillExecutionUnits(ex).length===24,'no exercise truncation');
 const read=load('src/utils/composerPreferences.js',['readComposerPreferences']).readComposerPreferences;
 const source=strip(fs.readFileSync('src/services/composerService.js','utf8'));
 const rows=Array.from({length:12},(_,i)=>({id:'m'+i,bodyRegion:'Lower',movementPattern:'pattern'+i,score:12-i,wodRole:'wod'}));
 const rpc=async(name,args)=>{if(name!=='week_composer_skill_authority_v1')throw Error(name);
  if(args.p_context.selection_mode!=='AUTOMATIC'||args.p_context.candidates.length!==12)throw Error('automatic shortlist truncated');
  return {data:{status:'READY',time:{prescribed_seconds:3500},exercises:args.p_context.candidates.slice(0,10)}};};
 const api=new Function('supabase','getAuthenticatedUserWithRetry','runSupabaseRequestWithAuthRetry','readComposerPreferences','composerFreeSelectionActive','composerFreeSeriesPreviewExercise',source+';return {getComposerAutomaticTrainingComposition};')({rpc},async()=>({id:'synthetic'}),async fn=>(await fn()).data,read,p.composerFreeSelectionActive,p.composerFreeSeriesPreviewExercise);
 const result=await api.getComposerAutomaticTrainingComposition({context:{free_selection_version:'COMPOSER_FREE_SELECTION_V1',environment_code:'HOME',focus:'Strength',preferences:{preferred_regions:['Lower']},session_minutes:75,block_minutes:60},candidateMap:{SKILL:rows}});
 check(result.status==='CANDIDATE'&&result.selectionMap.SKILL.length===10,'auto result');
 const prior={SKILL:['b','a'],STRENGTH:['removed']};
 const fallback=p.composerManualEvidenceFallback([{type:'SKILL'},{type:'WOD'},{type:'WARMUP'},{type:'CARDIO'}],prior,{SKILL:[{id:'c'}],WOD:[{id:'d'}],WARMUP:[{id:'e'}],CARDIO:[{id:'run'}]});
 check(JSON.stringify(fallback)===JSON.stringify({SKILL:['b','a'],WOD:[],WARMUP:[],CARDIO:['run']}),'manual fallback preserves choices; no fabricated auto proposal');
 fallback.SKILL.push('x'); check(prior.SKILL.length===2,'manual fallback immutable');
 check(p.composerManualEvidenceFallback([{type:'CARDIO'}],{CARDIO:['old']},{CARDIO:[{id:'run'}]}).CARDIO[0]==='old','existing cardio preserved');
 check(p.composerManualEvidenceFallback([{type:'STRENGTH'}],{},{}).STRENGTH.length===0,'new free block starts empty');
 await exerciseEditorFallback(p.composerManualEvidenceFallback,check);
 const notes=p.composerFreeCoachNotes({blocks:[{type:'SKILL',exercises:[{id:'a',prescription_json:{sets:3}}]},{type:'WOD',exercises:[{id:'b',prescription_json:{execution_target_reps:10}}]}]},{SKILL:[{id:'a',bodyRegion:'Lower'}],WOD:[{id:'b',bodyRegion:'Lower'}]});
 check(notes.length===1&&notes[0].text.includes('Jambes')&&!notes[0].text.includes('haut du corps'),'neutral legs advice');
 return {status:'PASS',playerUnits:24,automaticCandidates:12,selected:10,editorScenarios:4};
};
if(require.main===module)module.exports().then(result=>console.log(JSON.stringify(result))).catch(error=>{console.error(error);process.exitCode=1;});
