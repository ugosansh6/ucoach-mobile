#!/usr/bin/env node
'use strict';
const fs=require('node:fs');
const check=(condition,message)=>{if(!condition)throw Error(message);};
module.exports=async function run(){
 const preferencesSource=fs.readFileSync('src/utils/composerPreferences.js','utf8');
 const read=new Function(preferencesSource.replaceAll('export const ','const ').replaceAll('export function ','function ')+';return readComposerPreferences;')();
 const service=fs.readFileSync('src/services/composerService.js','utf8').replace(/import[\s\S]*?from\s+['"][^'"]+['"];\s*/g,'').replaceAll('export async function ','async function ').replaceAll('export function ','function ');
 const calls=[];let skillMode='retry',wodMode='alternate',incomplete=false,skillCalls=0;
 const rpc=async(name,args)=>{
  calls.push({name,args});
  if(name==='week_composer_candidate_evidence_v1')return {data:{status:'OK',by_exercise:Object.fromEntries(args.p_exercise_ids.slice(incomplete?1:0).map(id=>[id,{}]))}};
  if(name==='week_composer_skill_authority_v1'){
   skillCalls++;
   const c=args.p_context;
   if(c.exercises.length)return {data:{status:'READY',exercises:c.exercises,time:{prescribed_seconds:900}}};
   if(skillMode==='retry'&&c.candidates.some(e=>e.id==='sbad'))return {data:{status:'READY',exercises:[{id:'su'}],time:{prescribed_seconds:450},trials:[{reason:'SKILL_CONTEXT_INCOMPATIBLE',exercise_id:'sbad'}]}};
   if(skillMode==='retry'&&skillCalls>1)return {data:{status:'READY',exercises:c.candidates.slice(0,2),time:{prescribed_seconds:900}}};
   if(skillMode==='preserve'&&skillCalls===1)return {data:{status:'READY',exercises:[{id:'su'}],time:{prescribed_seconds:450},trials:[{reason:'SKILL_CONTEXT_INCOMPATIBLE',exercise_id:'sbad'}]}};
   if(skillMode==='preserve')return {data:{status:'NEEDS_RECOMPOSITION',reason:'NO_FEASIBLE_RANKED_PREFIX'}};
   return {data:{status:'READY',exercises:c.candidates.slice(0,2),time:{prescribed_seconds:900}}};
  }
  if(name==='week_composer_mechanic_catalog_v2')return {data:{options:[{entitled:true,contract:{min_exercises:2,max_exercises:3}}]}};
  if(name==='week_composer_mechanic_recommendations_v2'){
   const ids=args.p_context.exercises.map(x=>x.id);
   const ok=wodMode==='alternate'&&!ids.includes('wu')&&ids.length===2;
   return {data:{options:ok?[{key:'CIRCUIT',recommended:true,score:75}]:[],unavailable:ok?[]:[{key:'CIRCUIT',reason_code:'C4_PROTOCOL_REJECTED'}]}};
  }
  throw Error('Unexpected RPC '+name);
 };
 const api=new Function('supabase','getAuthenticatedUserWithRetry','runSupabaseRequestWithAuthRetry','readComposerPreferences',service+';return {getComposerCandidateEvidence,buildComposerTrainingShortlist,getComposerAutomaticTrainingComposition};')({rpc},async()=>({id:'synthetic'}),async fn=>(await fn()).data,read);
 const ids=Array.from({length:360},(_,i)=>'e'+i);
 check(Object.keys(await api.getComposerCandidateEvidence({exerciseIds:ids,anchorDate:'2026-12-06',complete:true})).length===360,'complete evidence');
 check(calls.filter(c=>c.name==='week_composer_candidate_evidence_v1').map(c=>c.args.p_exercise_ids.length).join(',')==='160,160,40','batch guard');
 check(Object.keys(await api.getComposerCandidateEvidence({exerciseIds:ids,anchorDate:'2026-12-06'})).length===160,'legacy evidence unchanged');
 incomplete=true;let failed=false;try{await api.getComposerCandidateEvidence({exerciseIds:ids,anchorDate:'2026-12-06',complete:true});}catch(e){failed=/Incomplete/.test(e.message);}check(failed,'partial evidence not silently accepted');incomplete=false;
 const row=(id,region,pattern,score)=>({id,bodyRegion:region,movementPattern:pattern,score,wodRole:'wod'});
 const maps={SKILL:[row('su','Upper','Push',100),row('sbad','Upper','Pull',99),row('sl','Lower','Squat',98),row('savoid','Core','Core',200)],WOD:[row('wu','Upper','Vertical Push',100),row('wl','Lower','Hinge',99),row('wc','Core','Rotation',98),row('su','Upper','Push',97)]};
 const evidence={savoid:{explicit_preference_state:'EVITE_VOLONTAIREMENT'}};
 const ctx={training_skill_version:'C4_COMPOSER_TRAINING_SKILL_V1',preferences:{preferred_regions:['Upper','Lower']},focus:'Strength',environment_code:'HOME',session_minutes:60,block_minutes:27,equipment_names:[],readiness:'low',pain_zones:['fixture']};
 const args={context:ctx,candidateMap:maps,evidence,wodMinutes:18};
 const shortlist=api.buildComposerTrainingShortlist({blockType:'SKILL',candidateMap:maps,preferences:ctx.preferences,evidence});
 check(shortlist.slice(0,2).map(x=>x.id).join(',')==='su,sl','zone priority');check(!shortlist.some(x=>x.id==='savoid'),'explicit avoid');
 const mixed=await api.getComposerAutomaticTrainingComposition(args);
 check(mixed.status==='CANDIDATE'&&mixed.selectionMap.SKILL.join(',')==='su,sl','rebuild after explicit rejection');
 check(mixed.selectionMap.WOD.join(',')==='wl,wc','alternate WOD path after all first prefixes rejected');
 check(mixed.mechanic.key==='CIRCUIT'&&mixed.ready_for_player===false,'candidate only');
 check(calls.filter(c=>c.name==='week_composer_mechanic_recommendations_v2').every(c=>c.args.p_context.readiness==='low'&&c.args.p_context.pain_zones[0]==='fixture'),'context propagated');
 skillMode='preserve';skillCalls=0;
 const preserved=await api.getComposerAutomaticTrainingComposition({...args,wodMinutes:null});
 check(preserved.status==='CANDIDATE'&&preserved.selectionMap.SKILL.join(',')==='su','keep previously valid prefix');
 skillMode='normal';wodMode='none';
 const fixed=await api.getComposerAutomaticTrainingComposition({...args,fixedSelections:{SKILL:['su'],WOD:['wu','wl']}});
 check(fixed.status==='NEEDS_RECOMPOSITION'&&fixed.selectionMap.WOD.join(',')==='wu,wl','manual choices unchanged');
 check(fixed.trials.length===1,'manual WOD not retried');
 const before=calls.length;
 const legacy=await api.getComposerAutomaticTrainingComposition({...args,context:{...ctx,training_skill_version:null}});
 const technical=await api.getComposerAutomaticTrainingComposition({...args,context:{...ctx,preferences:{skill_target_path_key:'HANDSTAND_HSPU'}}});
 check(legacy.status==='NOT_APPLICABLE'&&technical.status==='NOT_APPLICABLE'&&calls.length===before,'legacy and technical not routed');
 return {status:'PASS',checks:15,skillSearchTrials:mixed.skillSearchTrials.length,wodTrials:mixed.trials.length};
};
if(require.main===module)module.exports().then(result=>console.log(JSON.stringify(result))).catch(error=>{console.error(error);process.exitCode=1;});
