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
