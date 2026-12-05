// Presentation only: preserve the text and explicit ordering of the source.
export function normalizeExerciseDetailText(value) {
  return String(value??'')
    .replace(/\\r\\n|\\n|\\r/g,'\n')
    .replace(/\r\n?/g,'\n')
    .trim();
}

export function parseExerciseDetailText(value) {
  const text=normalizeExerciseDetailText(value);
  if(!text)return [];
  const rows=[];
  for(const raw of text.split('\n')){
    const line=raw.trim();
    if(!line){
      const last=rows.at(-1);
      if(last?.text&&!last.text.endsWith('\n'))last.text+='\n';
      continue;
    }
    const match=line.match(/^(\d+[.)]|[-•–])(?:\s+|$)(.*)$/);
    if(match){
      const marker=/^\d/.test(match[1])?match[1].replace(/\)$/,'.'):'•';
      rows.push({marker,text:match[2].trim()});
    }else if(rows.length){
      const last=rows.at(-1);
      last.text+=(last.text?'\n':'')+line;
    }else{
      rows.push({marker:null,text:line});
    }
  }
  return rows.map(row=>({...row,text:row.text.trim()}))
    .filter(row=>row.text);
}


// The premium sheet numbers logical source actions, including legacy prose.
// Keep authored lists intact. Split only explicit sentence/sequence boundaries,
// not arbitrary commas, conditions, simultaneous movements or decimal values.
export function premiumExerciseSteps(value) {
  const rows=parseExerciseDetailText(value);
  if(!rows.length)return [];
  const steps=rows.flatMap(row=>{
    if(row.marker)return [row.text];
    return row.text
      // An explicit return to the floor is a separate action; retain its meaning.
      .replace(/\s+avant de revenir au sol(?=[.!?]|$)/gi,'. Reviens au sol')
      .split(/\n+|(?<=[.!?])\s+(?=[A-ZÀÂÉÈÊÎÔÙÇ])|;\s+|,?\s+(?=puis\s|ensuite\s)/gi)
      .map(s=>s.trim()).filter(Boolean);
  });
  return steps.map((text,i)=>({marker:String(i+1).padStart(2,'0'),text:text.charAt(0).toUpperCase()+text.slice(1)}));
}
