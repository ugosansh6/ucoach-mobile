// Selection is transactional: original occurrences retain identity, dose and order.
export function initialRoutineSelection(exercises){
 return exercises.map((exercise,index)=>({key:'existing:'+index,index,id:exercise.exercise_id??null,name:exercise.name}));
}
export function toggleRoutineSelection(selection,original,row){
 if(selection.some(e=>e.id===row.id))return selection.filter(e=>e.id!==row.id);
 const restore=original.filter(e=>e.id===row.id);
 if(!restore.length)return [...selection,{key:'new:'+row.id,id:row.id,name:row.name,row}];
 return [...selection,...restore].sort((a,b)=>(a.index??Infinity)-(b.index??Infinity));
}
export function removeRoutineSelection(selection,key){return selection.filter(e=>e.key!==key);}
export function applyRoutineSelection(draft,selection,createExercise,chooseBlock){
 const exercises=selection.filter(e=>e.index!=null).map(e=>draft.exercises[e.index]).filter(Boolean);
 for(const entry of selection.filter(e=>e.index==null&&e.row)){
  const current={...draft,exercises},block=chooseBlock(current);
  exercises.push({...createExercise(entry.row,current),...(block!=null?{tabata_block:block}:{})});
 }
 return exercises;
}
export function duplicateRoutineExercise(draft,index,chooseBlock){
 const source=draft.exercises[index];if(!source)return draft.exercises;
 const copy={...source};
 if(draft.mechanic==='TABATA'){
  const same=Number(source.tabata_block??1),count=draft.exercises.filter(e=>Number(e.tabata_block??1)===same).length;
  const valid=Number.isInteger(same)&&same>=1&&same<=Number(draft.parameters?.blocks??1);
  const block=valid&&count<8?same:chooseBlock(draft);
  // A full Tabata has no extra execution position; do not silently overflow it.
  if(block==null)return draft.exercises;
  copy.tabata_block=block;
 }
 const next=[...draft.exercises];next.splice(index+1,0,copy);return next;
}
