// Selection is transactional: original occurrences retain identity, dose and order.
export function initialRoutineSelection(exercises){
 return exercises.map((exercise,index)=>({key:'existing:'+index,index,id:exercise.personal_exercise?.id??exercise.exercise_id??null,name:exercise.name}));
}
export function toggleRoutineSelection(selection,original,row){
 if(selection.some(e=>e.id===row.id))return selection.filter(e=>e.id!==row.id);
 const restore=original.filter(e=>e.id===row.id);
 if(!restore.length)return [...selection,{key:'new:'+row.id,id:row.id,name:row.name,row}];
 return [...selection,...restore].sort((a,b)=>(a.index??Infinity)-(b.index??Infinity));
}
export function removeRoutineSelection(selection,key){return selection.filter(e=>e.key!==key);}
// Validate retained occurrences before allocating new ones; removal frees a slot.
const fixedTabata=draft=>draft.mechanic==='TABATA'&&draft.parameters?.blocks!=null&&draft.parameters.blocks!=='';
export function routineSelectionCapacity(draft){
 return fixedTabata(draft)?Math.max(0,Number(draft.parameters.blocks)||0)*8:null;
}
export function routineSelectionIssue(draft,selection,chooseBlock){
 if(!fixedTabata(draft))return '';
 const blocks=Number(draft.parameters.blocks);
 if(!Number.isInteger(blocks)||blocks<1||blocks>7)return 'Choisis un nombre de blocs Tabata valide.';
 const exercises=selection.filter(e=>e.index!=null).map(e=>draft.exercises[e.index]).filter(Boolean);
 const counts=Array.from({length:blocks},(_,i)=>exercises.filter(e=>Number(e.tabata_block??1)===i+1).length);
 if(counts.some(n=>n>8)||counts.reduce((sum,n)=>sum+n,0)!==exercises.length)return 'Vérifie la répartition des exercices dans les blocs Tabata.';
 for(const entry of selection.filter(e=>e.index==null&&e.row)){
  const block=chooseBlock({...draft,exercises});
  if(!Number.isInteger(block)||block<1||block>blocks||counts[block-1]>=8)return 'Tous les créneaux Tabata sont occupés. Retire un exercice pour en ajouter un autre.';
  counts[block-1]++;
  exercises.push({tabata_block:block});
 }
 return '';
}
export function applyRoutineSelection(draft,selection,createExercise,chooseBlock){
 const issue=routineSelectionIssue(draft,selection,chooseBlock);
 if(issue)throw new Error(issue);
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
