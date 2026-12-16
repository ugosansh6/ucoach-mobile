// Read-only session presentation. Never recompute prescriptions or eligibility.
const labels={Upper:'Haut du corps',Back:'Dos',Lower:'Jambes',Core:'Abdos/gainage','Full Body':'Full Body'};
export function overviewRegions(w={}){
 const m=w?.meta??{},s=w?.preparationSnapshot??{};
 const a=[m.composer_preferences?.preferred_regions,m.target_regions,m.preferred_regions,s.dayPreferredRegions,s.targetRegions,s.preferred_regions,m.day_preferred_regions,w?.stimulus?.target_regions].find(Array.isArray);
 const known=[...new Set((a??[m.target_region??s.region??w?.stimulus?.target_region]).filter(x=>Object.hasOwn(labels,x)))];
 return known.includes('Full Body')?'Full Body':known.map(x=>labels[x]).join(' · ');
}
// The displayed inventory is the session's declared availability, not a
// fabricated list of required equipment or the user's complete profile.
export function overviewEquipment(w={}){
 const values=Array.isArray(w?.overviewEquipment)?w.overviewEquipment:[];
 const names=[...new Set(values.filter(x=>typeof x==='string').map(x=>x.trim()).filter(Boolean))];
 const equipment=names.filter(x=>!['aucun','poids du corps'].includes(x.toLowerCase()));
 return equipment.length?equipment.join(' · '):names.some(x=>['aucun','poids du corps'].includes(x.toLowerCase()))?'Sans matériel':'';
}
export function overviewCanChangeWod(workout,block,recordedInstances=new Set()){
 return Boolean(workout?.sessionId && !workout.sessionClosed &&
  !['completed','abandoned'].includes(workout.status) &&
  !workout.wodStarted && !workout.wodStartedAt && !workout.wodRuntime?.started &&
  !workout.wodRuntime?.finished && !workout.timedRuntimes?.wod?.started &&
  !workout.formatLocked && block?.key==='wod' && block.exercises?.length &&
  !block.done && !(workout.validatedBlocks??[]).includes('wod') &&
  block.exercises.every(e=>!recordedInstances.has(e.sessionExerciseId) &&
    !['completed','adapted','skipped','not_completed'].includes(e.userExecutionStatus??e.status)));
}
export function duration(v){return v!=null&&v!==''&&Number.isFinite(Number(v))&&Number(v)>0?Number(v):null}
export function minutes(v){return Number.isFinite(v)&&v>=0?String(Math.round(v*100)/100).replace('.',',')+' min':null}
const colors={unlock:'#A8B5A2',tabata:'#C4B28F',warmup:'#93A88B',skill:'#879675',strength:'#646F5E',gym:'#646F5E',street_gym:'#646F5E',conditioning:'#CB965C',wod:'#FF6B19',cardio:'#E8A15D',cooldown:'#B5BDAF'};
export function timeline(blocks){let offset=0,known=true;return blocks.map(b=>{const d=duration(b.duration),start=known?offset:null;if(d==null)known=false;else offset+=d;return {key:b.key,start,duration:d,color:colors[b.key]??'#A0AA9D'}})}
// Read exactly the persisted WOD protocol, with the normalized Player block
// as a fallback for older sessions. Never substitute duration for rounds.
function normalizedMechanic(value){return String(value??'').trim().toUpperCase().replace(/[\s/-]+/g,'_');}
function mechanicOf(block){return normalizedMechanic(block?.mechanic??block?.mechanicJson?.mechanic_key??block?.mechanic_json?.mechanic_key);}
function protocolOf(block){return block?.parameters??block?.mechanicJson?.parameters??block?.mechanic_json?.parameters??null;}
function explicitCount(value){
 if(typeof value!=='number'&&typeof value!=='string')return null;
 const n=Number(value);return Number.isSafeInteger(n)&&n>0?n:null;
}
function countLabel(value,singular,plural){
 const n=explicitCount(value);return n==null?null:n+' '+(n===1?singular:plural);
}
export function overviewWodTarget(source,workout={}){
 const mapped=Array.isArray(workout?.blocks)?workout.blocks.find(b=>String(b?.block_key??b?.blockKey??b?.key??b?.id??'').toLowerCase()==='wod'):workout?.blocks?.wod;
 const mechanic=mechanicOf(source)||mechanicOf(mapped)||normalizedMechanic(workout?.mechanic??workout?.format);
 // A different/stale normalized mechanic cannot lend its parameters to the new WOD.
 const mappedMechanic=mechanicOf(mapped);
 const p=protocolOf(source)??(!mappedMechanic||mappedMechanic===mechanic?protocolOf(mapped):null)??{};
 if(mechanic==='AMRAP')return 'Maximum de tours';
 if(['FOR_TIME','CIRCUIT','HIIT'].includes(mechanic)){
  return countLabel(p.rounds,'tour','tours')??'Tours non renseignés';
 }
 if(['EMOM','ODD_EVEN','EVERY_X_MINUTES'].includes(mechanic)){
  return countLabel(p.cycles,'cycle','cycles')??'Cycles non renseignés';
 }
 if(['LADDER','COUPLET'].includes(mechanic))return countLabel(p.rungs,'étape','étapes')??'';
 if(mechanic==='PYRAMID'&&Array.isArray(p.multipliers))return countLabel(p.multipliers.length,'passage','passages')??'';
 if(mechanic==='CHIPPER')return '1 passage';
 return '';
}
export function summary(b,masked){
 if(masked)return 'À découvrir pendant la séance';
 const p=b.source?.mechanic_json?.parameters??b.source?.mechanicJson?.parameters??b.source?.parameters??{};
 const rounds=Number(b.source?.rounds??p.rounds??(b.key==='warmup'?b.exercises?.[0]?.prescriptionJson?.warmup_rounds:null));
 const parts=[];
 if(['warmup','tabata'].includes(b.key)&&Number.isInteger(rounds)&&rounds>0)parts.push(rounds+(b.key==='tabata'?' intervalles':rounds===1?' tour':' tours'));
 if(b.key==='wod'&&b.wodTarget)parts.push(b.wodTarget);
 const count=b.exercises?.length??0;
 if(count)parts.push(count+(count===1?' exercice':' exercices'));
 return parts.join(' · ');
}
export function dose(e,key){const text=typeof e?.prescription==='string'?e.prescription.trim():'';if(!text||!['skill','strength','gym','street_gym'].includes(key)||/repos|récup|rest|recovery/i.test(text))return text;const p=e.prescriptionJson??e.prescription_json??{};const r=p.rest_between_sets_seconds??p.rest_seconds;if(r==null||r===''||!Number.isFinite(Number(r))||Number(r)<0||Number(p.sets)===1)return text;return text+' · Repos '+Number(r)+' s'}
export function briefingText(data){const t=typeof data?.briefing?.text==='string'&&data.briefing.text.trim()?data.briefing.text:data?.briefing_text;return typeof t==='string'?t.trim():''}
export function defaultOpen(b,masked,underway,active){return !masked&&(underway?active&&!b.done:['skill','strength','gym','street_gym','wod'].includes(b.key))}

// Visual focus is independent of progress and of the reveal contract.
export function timelineFocusStyle(key,selectedKey){return {height:key===selectedKey?14:8,opacity:selectedKey&&key!==selectedKey?0.34:1}}

// All durations here are read-only estimates from the compiled plan, not actuals.
function nonNegativeMinutes(value){
 return (typeof value==='number'||typeof value==='string'&&value.trim()!=='')&&Number.isFinite(Number(value))&&Number(value)>=0?Number(value):null;
}
function sumKnownMinutes(values){
 if(!values.length||values.some(v=>v==null))return null;
 return Math.round(values.reduce((sum,v)=>sum+v,0)*100)/100;
}
// The authored Composer architecture reserves the difference between its own
// estimated total and allocated blocks. Never derive this reserve from today's
// requested slot minus compiled work (which may be intentionally underfilled).
export function overviewComposerTransitionReserve(draft){
 const explicit=nonNegativeMinutes(draft?.architecture?.transitionReserveMinutes??draft?.architecture?.transition_reserve_minutes);
 if(explicit!=null)return explicit;
 if(draft?.personal_program_version||!Array.isArray(draft?.architecture?.blocks))return null;
 const estimate=duration(draft.estimated_minutes);
 const allocated=sumKnownMinutes(draft.architecture.blocks.map(b=>duration(b?.minutes)));
 return estimate!=null&&allocated!=null&&estimate>=allocated?Math.round((estimate-allocated)*100)/100:null;
}

export function overviewTimeSummary(segments,workout,plannedDuration){
 const training=sumKnownMinutes(segments.map(segment=>duration(segment.duration)));
 const available=duration(plannedDuration);
 const architecture=workout?.meta?.architecture;
 const legacy=workout?.meta?.session_architecture;
 let transition=nonNegativeMinutes(architecture?.transition_recovery_minutes??legacy?.transition_budget_minutes);
 if(transition==null&&String(workout?.meta?.source??'').toLowerCase()==='w11_composer'){
  const reserve=nonNegativeMinutes(workout.overviewComposerTransitionMinutes);
  // Compiler EMOM/HIIT remainder is explicitly outside the block duration;
  // include it only when identified by the Composer authority.
  const inside=(Array.isArray(workout.rawBlocks)?workout.rawBlocks:[]).filter(b=>{
   const params=b?.mechanic_json?.parameters??{};
   return b?.mechanic_json?.source==='W11_COMPOSER_DAY_J'&&duration(params.duration_minutes)===duration(b.duration_minutes)&&duration(b.duration_minutes)!=null;
  }).map(b=>nonNegativeMinutes(b.mechanic_json.parameters.transition_budget_minutes)).filter(v=>v!=null);
  if(reserve!=null||inside.length)transition=(reserve??0)+inside.reduce((sum,v)=>sum+v,0);
 }
 // Incomplete or stale durations never produce an invented balance.
 if(training==null)return {training:null,transition:null,remaining:null};
 if(transition!=null&&available!=null&&training+transition>available+0.01)return {training,transition:null,remaining:null};
 const remaining=available!=null&&available>=training?Math.round((available-training-(transition??0))*100)/100:null;
 return {training,transition,remaining:remaining!=null&&remaining>=0?remaining:null};
}

