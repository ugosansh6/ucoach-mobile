// Read-only session presentation. Never recompute prescriptions or eligibility.
const labels={Upper:'Haut du corps',Back:'Dos',Lower:'Jambes',Core:'Abdos/gainage','Full Body':'Full Body'};
export function overviewRegions(w={}){
 const m=w?.meta??{},s=w?.preparationSnapshot??{};
 const a=[m.composer_preferences?.preferred_regions,m.target_regions,m.preferred_regions,s.dayPreferredRegions,s.targetRegions,s.preferred_regions,m.day_preferred_regions,w?.stimulus?.target_regions].find(Array.isArray);
 const known=[...new Set((a??[m.target_region??s.region??w?.stimulus?.target_region]).filter(x=>Object.hasOwn(labels,x)))];
 return known.includes('Full Body')?'Full Body':known.map(x=>labels[x]).join(' · ');
}
export function duration(v){return v!=null&&v!==''&&Number.isFinite(Number(v))&&Number(v)>0?Number(v):null}
export function minutes(v){return Number.isFinite(v)&&v>=0?String(Math.round(v*100)/100).replace('.',',')+' min':null}
const colors={unlock:'#A8B5A2',tabata:'#C4B28F',warmup:'#93A88B',skill:'#879675',strength:'#646F5E',gym:'#646F5E',street_gym:'#646F5E',conditioning:'#CB965C',wod:'#FF6B19',cardio:'#E8A15D',cooldown:'#B5BDAF'};
export function timeline(blocks){let offset=0,known=true;return blocks.map(b=>{const d=duration(b.duration),start=known?offset:null;if(d==null)known=false;else offset+=d;return {key:b.key,start,duration:d,color:colors[b.key]??'#A0AA9D'}})}
export function summary(b,masked){if(masked)return 'À découvrir pendant la séance';const p=b.source?.mechanic_json?.parameters??b.source?.mechanicJson?.parameters??b.source?.parameters??{};const rounds=Number(b.source?.rounds??p.rounds??(b.key==='warmup'?b.exercises?.[0]?.prescriptionJson?.warmup_rounds:null));const parts=[];if(['warmup','tabata'].includes(b.key)&&Number.isInteger(rounds)&&rounds>0)parts.push(rounds+(b.key==='tabata'?' intervalles':rounds===1?' tour':' tours'));const count=b.exercises?.length??0;if(count)parts.push(count+(count===1?' exercice':' exercices'));return parts.join(' · ')}
export function dose(e,key){const text=typeof e?.prescription==='string'?e.prescription.trim():'';if(!text||!['skill','strength','gym','street_gym'].includes(key)||/repos|récup|rest|recovery/i.test(text))return text;const p=e.prescriptionJson??e.prescription_json??{};const r=p.rest_between_sets_seconds??p.rest_seconds;if(r==null||r===''||!Number.isFinite(Number(r))||Number(r)<0||Number(p.sets)===1)return text;return text+' · Repos '+Number(r)+' s'}
export function briefingText(data){const t=typeof data?.briefing?.text==='string'&&data.briefing.text.trim()?data.briefing.text:data?.briefing_text;return typeof t==='string'?t.trim():''}
export function defaultOpen(b,masked,underway,active){return !masked&&(underway?active&&!b.done:['skill','strength','gym','street_gym','wod'].includes(b.key))}

// Visual focus is independent of progress and of the reveal contract.
export function timelineFocusStyle(key,selectedKey){return {height:key===selectedKey?14:8,opacity:selectedKey&&key!==selectedKey?0.34:1}}
