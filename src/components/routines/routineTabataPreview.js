import {tabataBlockExerciseIndices,tabataCycleExerciseIndices,TABATA_CYCLES,MAX_TABATA_BLOCKS} from '../../services/routineContract';

// The preview reads the same ordered indices as the Player. No parallel execution rule.
export function tabataPreview(routine){
 const count=Number(routine.parameters?.blocks);
 const blocks=Number.isInteger(count)&&count>=1&&count<=MAX_TABATA_BLOCKS?Array.from({length:count},(_,i)=>{
  const block=i+1,indices=tabataBlockExerciseIndices(routine,block),cycles=tabataCycleExerciseIndices(routine,block);
  return {block,indices,cycles,balanced:indices.length>0&&TABATA_CYCLES%indices.length===0,startSeconds:i*240,
   passages:indices.map(index=>cycles.filter(cycle=>cycle===index).length)};
 }):[];
 const assigned=new Set(blocks.flatMap(b=>b.indices));
 return {blocks,unassigned:(routine.exercises??[]).map((_,i)=>i).filter(i=>!assigned.has(i)),duration:blocks.length*240};
}

// Reorder within the block even when the underlying list interleaves other blocks.
// Moving to another block appends to that block, preserving all other relative orders.
export function editTabataExercise(routine,index,action,value){
 const list=routine.exercises??[],exercise=list[index];
 if(!exercise)return list;
 const {blocks}=tabataPreview(routine);
 const current=blocks.find(b=>b.indices.includes(index));
 if(action==='move'){
  const target=blocks.find(b=>b.block===value);
  if(!target||target===current||target.indices.length>=TABATA_CYCLES)return list;
  const next=list.filter((_,i)=>i!==index);
  const last=target.indices[target.indices.length-1];
  const insertion=last===undefined?next.length:last+1-(index<last?1:0);
  next.splice(insertion,0,{...exercise,tabata_block:target.block});
  return next;
 }
 if(action==='order'&&current&&(value===-1||value===1)){
  const target=current.indices[current.indices.indexOf(index)+value];
  if(target===undefined)return list;
  const next=[...list];[next[index],next[target]]=[next[target],next[index]];return next;
 }
 return list;
}

// Drop geometry uses the same content coordinates for touch and mouse, independent of scrolling.
export function tabataDropTarget(blocks,layouts,sourceIndex,y){
 if(!Number.isFinite(y))return null;
 const target=blocks.find(b=>{const box=layouts[b.block];return box&&y>=box.y&&y<=box.y+box.height;});
 return target&&!target.indices.includes(sourceIndex)&&target.indices.length<TABATA_CYCLES?target.block:null;
}
export function tabataDragScrollDelta(y,top,height){
 if(![y,top,height].every(Number.isFinite)||height<=0)return 0;
 const edge=Math.min(64,height/4);
 const distance=y<top+edge?-(top+edge-y):y>top+height-edge?y-(top+height-edge):0;
 return Math.sign(distance)*Math.min(18,Math.ceil(Math.abs(distance)/4));
}
