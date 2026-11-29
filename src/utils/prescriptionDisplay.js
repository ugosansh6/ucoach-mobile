// Presentation only. Never infer dosage from anatomy or names.
const positive = value => value != null && Number.isFinite(Number(value)) && Number(value)>0 ? Number(value) : null;

export function prescriptionScopeSuffix(p,unit,showTotal=false){
  const scope=p?.[unit+'_semantics'];
  return scope==='per_side'?' / côté':scope==='total'&&(showTotal||(unit==='reps'&&p?.direction_semantics==='total'))?' au total':'';
}

export function explicitScopedWork(p,{showTotal=false}={}){
  if(!p||p.test_score_required||p.skill_objective_type==='TEST'||positive(p.execution_target_count))return null;
  const mechanic=String(p.mechanic??p.block_mechanic??'').toUpperCase();
  if(['TABATA','HIIT','DECK'].includes(mechanic)||p.mechanic_overlay?.type==='hiit_station'||p.mechanic_overlay?.type==='deck_suit')return null;
  for(const [unit,target,scalar,label] of [
    ['reps','execution_target_reps','reps','reps'],
    ['duration','execution_target_duration_seconds','duration_seconds','s'],
    ['distance','execution_target_distance_meters','distance_meters','m'],
  ]){
    const value=positive(p[target])??positive(p[scalar]);
    const lo=value??positive(p[scalar+'_min'])??positive(p[scalar+'_max']);
    const hi=value??positive(p[scalar+'_max'])??lo;
    if(lo==null)continue;
    const suffix=prescriptionScopeSuffix(p,unit,showTotal);
    if(!suffix)return null; // No secondary unit or historical inference.
    return {unit,scope:p[unit+'_semantics'],label:(lo===hi?String(lo):lo+'–'+hi)+' '+label+suffix};
  }
  return null;
}

export function hasSideMention(text){
  return /(?:par\s+(?:côté|coté|bras|jambe)|\/\s*(?:côté|coté|bras|jambe)|per\s+side|each\s+side)/i.test(String(text??''));
}

export function executionModeLabel(p){
  switch(p?.execution_side_mode){
    case 'alternate_sets': return 'alterner le côté à chaque série';
    case 'alternating': return 'alterner les côtés pendant la série';
    case 'single_side': return p.execution_side==='left'?'côté gauche uniquement':p.execution_side==='right'?'côté droit uniquement':null;
    case 'successive': return 'un côté puis l’autre';
    default: return p?.direction_semantics==='total'&&Array.isArray(p.execution_directions)&&p.execution_directions.length===2&&typeof p.direction_instruction==='string'?p.direction_instruction:null;
  }
}
