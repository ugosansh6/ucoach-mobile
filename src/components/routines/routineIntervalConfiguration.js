import {routineKnownSeconds,routineSideChoiceValue} from '../../services/routineContract';

// Read the authored order and exact interval duration; no extra exercise or recovery.
export function intervalConfiguration(draft){
 const p=draft.parameters??{},work=Number(p.work_seconds),rest=Number(p.rest_seconds),rounds=Number(p.rounds);
 const valid=[work,rest,rounds].every(Number.isInteger)&&work>0&&rest>=0&&rounds>0&&p.rest_seconds!==''&&p.rest_seconds!=null;
 const count=draft.exercises.length;
 const planned=Number(draft.planned_minutes)*60;
 return {work,rest,rounds,count,valid,planned,seconds:valid?routineKnownSeconds(draft):null,roundSeconds:valid?count*(work+rest):null};
}
export function intervalExerciseCaption(e,work){
 const side=routineSideChoiceValue(e);
 if(side==='left'||side==='right')return (side==='left'?'Gauche':'Droite')+' · '+work+' s';
 if(side==='split_interval')return Math.floor(work/2)+' s gauche · '+Math.ceil(work/2)+' s droite';
 if(side==='alternate_sets')return 'Un côté par tour';
 if(side==='alternating')return 'Alterner pendant l’effort';
 return '';
}
export function reorderIntervalExercises(list,from,to){
 if(!Number.isInteger(from)||!Number.isInteger(to)||from<0||to<0||from>=list.length||to>=list.length||from===to)return list;
 const next=[...list];const [item]=next.splice(from,1);next.splice(to,0,item);return next;
}
// Each row is measured in the same list coordinates. Gaps are assigned to the nearest row.
export function intervalDropTarget(layouts,count,y){
 if(!Number.isFinite(y)||count<=0)return null;
 const rows=Array.from({length:count},(_,i)=>({i,box:layouts[i]})).filter(x=>x.box&&Number.isFinite(x.box.y)&&Number.isFinite(x.box.height)&&x.box.height>0);
 if(rows.length!==count)return null;
 if(y<rows[0].box.y-36||y>rows[count-1].box.y+rows[count-1].box.height+36)return null;
 return rows.reduce((best,row)=>Math.abs(y-row.box.y-row.box.height/2)<Math.abs(y-best.box.y-best.box.height/2)?row:best).i;
}
