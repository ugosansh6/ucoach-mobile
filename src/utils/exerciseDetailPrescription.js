// Presentation only: split explicit, already formatted prescriptions.
 // Unknown or complex phrases stay visible verbatim; never infer a quantity.
export function exerciseDetailPrescription(label,context) {
  if(context!=='player'||typeof label!=='string'||!label.trim())return {metrics:[],notes:[]};
  const metrics=[],notes=[];
  // Legacy session labels include "rounds", "20s travail", and an
  // explicit two-duration interval pair. Normalize presentation only.
  const normalized=label.trim().replace(/(\d+)\s*rounds?\b/gi,'$1 tours')
    .replace(/(\d+)\s*(s|sec|secondes?)\s+(?:de\s+)?travail\b/gi,'$1 s effort')
    .replace(/(\d+)\s*(s|sec|secondes?)\s*\/\s*(\d+)\s*(s|sec|secondes?)(?=\s*(?:·|$))/gi,'$1 s effort / $3 s repos');
  const pieces=normalized.split(/\s*·\s*|\s*\/\s*(?=\d+\s*(?:s|min)\s*(?:repos|récupération))/i);
  function add(value,caption){metrics.push({value,caption});}
  for(const raw of pieces){
    const part=raw.trim();if(!part)continue;
    let m=part.match(/^(\d+)\s*(?:séries?)?\s*[×x]\s*(\d+(?:[.,]\d+)?(?:[–-]\d+)?)\s*(reps?|répétitions?|s|m)(\s*(?:\/ côté|au total))?$/i);
    if(m){add(m[1],'Séries');add(m[2]+(/^(s|m)$/i.test(m[3])?' '+m[3]:'')+(m[4]??''),/^s$/i.test(m[3])?'Durée':/^m$/i.test(m[3])?'Distance':'Répétitions');continue;}
    m=part.match(/^(\d+)\s*(tours?|séries?|passages?)$/i);
    if(m){add(m[1],/^tour/i.test(m[2])?'Tours':/^série/i.test(m[2])?'Séries':'Passages');continue;}
    m=part.match(/^(\d+(?:[.,]\d+)?(?:[–-]\d+)?)\s*(s|min|m|km|kg|reps?|répétitions?)(?:\s+(effort|repos|récupération))?(\s*(?:\/ côté|au total|\/ haltère|par élément|\/ tour))?$/i);
    if(m){const u=m[2].toLowerCase();const c=m[3]?(/^effort$/i.test(m[3])?'Effort':'Repos'):/^rep|^rép/.test(u)?'Répétitions':u==='kg'?'Charge':u==='m'||u==='km'?'Distance':'Durée';add(m[1]+(c==='Répétitions'?'':' '+m[2])+(m[4]??''),c);continue;}
    m=part.match(/^(?:repos|récupération)\s+(\d+)\s*(s|min)$/i);
    if(m){add(m[1]+' '+m[2],'Repos');continue;}
    notes.push(part);
  }
  return {metrics,notes};
}
