// Explicit draft version. Existing drafts and Today keep their contracts.
// Activate new drafts only after migration, swap and runtime QA qualify.
export const COMPOSER_FREE_SELECTION_VERSION='COMPOSER_FREE_SELECTION_V1';
export const COMPOSER_FREE_SELECTION_ENABLED=false;
export function composerInitialFreeSelectionVersion(enabled=COMPOSER_FREE_SELECTION_ENABLED){
  return enabled?COMPOSER_FREE_SELECTION_VERSION:null;
}
export function composerFreeSelectionActive(version,environmentCode,outdoorEngine=false){
  return version===COMPOSER_FREE_SELECTION_VERSION&&(
    ['HOME','BOX','GYM'].includes(environmentCode)||(environmentCode==='OUTDOOR'&&outdoorEngine)
  );
}
export function composerFreeSelectionLimit({type,version,environmentCode,outdoorEngine,skillTarget,contracts,legacyLimit}){
  if(!composerFreeSelectionActive(version,environmentCode,outdoorEngine))return legacyLimit;
  if(type==='STRENGTH'||type==='WARMUP'||(type==='SKILL'&&!skillTarget))return Infinity;
  if(type==='WOD'){
    const valid=(contracts??[]).filter(c=>c?.found===true&&Number.isInteger(c.max_exercises)&&c.max_exercises>=Number(c.min_exercises));
    return valid.length?Math.max(...valid.map(c=>c.max_exercises)):Infinity;
  }
  return legacyLimit;
}
export function composerFreeSeriesMode(type,ids,automaticSelections,manualEdits){
  const previous=automaticSelections?.[type];
  const manual=Object.keys(manualEdits?.[type]?.exercises??{}).some(id=>ids.includes(id));
  return !manual&&Array.isArray(previous)&&JSON.stringify(ids)===JSON.stringify(previous)?'AUTOMATIC':'MANUAL';
}
export function composerFreeSeriesPreviewExercise(row){
  const p=row.prescription??row.prescription_json??{};
  return {id:row.id??row.exercise_id,name:row.name,sets:p.sets,reps:p.execution_target_reps,
    reps_semantics:p.reps_semantics,duration_seconds:p.execution_target_duration_seconds,duration_semantics:p.duration_semantics,
    distance_meters:p.execution_target_distance_meters,distance_semantics:p.distance_semantics,
    rest_seconds:p.rest_seconds,load_kg:p.load_kg,load_scope:p.load_scope,band_resistance_label:p.band_resistance_label,
    prescription_json:p};
}
export function composerFreeCoachNotes(preview,candidateMap){
  if(!Array.isArray(preview?.blocks))return [];
  const notes=[];
  const series=preview.blocks.filter(b=>['SKILL','STRENGTH','WOD'].includes(b.type));
  const labels={Upper:'Haut du corps',Lower:'Jambes',Core:'Abdos / gainage',Back:'Dos'};
  // Facts about classified exercise exposure, not estimates of physiological
  // fatigue. No invented percentages and no judgment of intentional focus.
  for(const [region,label] of Object.entries(labels)){
    const affected=series.filter(b=>(b.exercises??[]).some(e=>{
      if(!e.prescription_json)return false;
      const row=(candidateMap[b.type]??[]).find(x=>x.id===e.id);
      if(region==='Back')return Number(row?.backMuscleEvidence??0)>0||row?.isBack===true;
      return row?.bodyRegion===region;
    })).map(b=>b.type==='STRENGTH'?'renforcement':b.type==='SKILL'?'Skill':'WOD');
    if(affected.length>1)notes.push({key:'region:'+region,text:label+' : sollicitations dans '+affected.join(' et ')+'.'});
  }
  const codes=new Set(series.flatMap(b=>b.advisories??[]));
  if(codes.has('HIGH_ESTIMATED_WORKLOAD'))notes.push({key:'workload',text:'Charge de travail estimée élevée par rapport à tes données disponibles. Ajuste ton effort selon ta récupération.'});
  if(codes.has('MAX_JUMP_COUNT')||codes.has('HIGH_JOINT_IMPACT_COUNT'))notes.push({key:'impact',text:'Plusieurs mouvements à impact sont présents. Tiens compte de ta tolérance et de ta récupération.'});
  if(codes.has('CONDITIONING_ANCHOR_REQUIRED'))notes.push({key:'conditioning',text:'Les mouvements retenus ne privilégient pas tous le conditionnement. Tu peux conserver cette orientation.'});
  return notes;
}

// History failure must not manufacture an automatic proposal or lose explicit choices.
export function composerManualEvidenceFallback(blocks, selectionMap, candidateMap) {
  return Object.fromEntries((blocks ?? []).map(({type}) => {
    const chosen=selectionMap?.[type];
    // Cardio is a producer-owned protocol, not a manually selectable movement.
    return [type, Array.isArray(chosen)&&chosen.length ? [...chosen]
      : type==='CARDIO' ? (candidateMap?.CARDIO??[]).map(row=>row.id) : []];
  }));
}
