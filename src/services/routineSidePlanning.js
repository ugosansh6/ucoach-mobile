import {isBlockTabata,isIntervalRoutine,routineSideChoice,tabataBlockExerciseIndices,tabataCycleExerciseIndices,TABATA_CYCLES} from './routineContract';

export function routineSidePlan(draft,index){
 const e=draft.exercises[index],p=draft.parameters??{},fixed=isBlockTabata(draft);
 const work=draft.mechanic==='TABATA'?20:Number(p.work_seconds);
 const block=Number(e?.tabata_block??1);
 const count=fixed?tabataBlockExerciseIndices(draft,block).length:draft.exercises.length;
 const rounds=fixed?tabataCycleExerciseIndices(draft,block).filter(i=>i===index).length:Number(p.rounds);
 const max=Number(draft.planned_minutes)*60,rest=draft.mechanic==='TABATA'?10:Number(p.rest_seconds);
 const valid=Number.isInteger(work)&&work>0;
 const separateAllowed=Boolean(e&&isIntervalRoutine(draft.mechanic)&&(fixed?count<TABATA_CYCLES&&block>=1&&block<=Number(p.blocks):valid&&Number.isInteger(rounds)&&rounds>0&&p.rest_seconds!==''&&Number.isInteger(rest)&&rest>=0&&rounds*(count+1)*(work+rest)<=max));
 const splitAllowed=draft.mechanic==='HIIT'&&valid&&work>=2;
 const alternateAllowed=Number.isInteger(rounds)&&rounds>=2;
 // Coaching heuristic, not a medical threshold: no automatic dose or side.
 const recommended=splitAllowed&&work>=60?'split_interval':separateAllowed?'separate':alternateAllowed?'alternate_sets':splitAllowed?'split_interval':null;
 const separateReason=separateAllowed?'':fixed?'Bloc complet ou non affecté : déplace un exercice pour libérer une position.':'Deux passages dépasseraient la durée prévue. Ajuste les tours ou la durée, ou choisis une autre répartition.';
 return {work,rounds,count,separateAllowed,splitAllowed,alternateAllowed,recommended,separateReason};
}
export function splitRoutineSideEntries(draft,index){
 const e=draft.exercises[index];
 if(!e||!routineSidePlan(draft,index).separateAllowed)return draft.exercises;
 const base={...e,doseMode:'TIME',requires_side:true};
 const pair=['left','right'].map(side=>({...base,...routineSideChoice(base,side)}));
 return [...draft.exercises.slice(0,index),...pair,...draft.exercises.slice(index+1)];
}
export function routineSideWarnings(draft){
 const timed=isIntervalRoutine(draft.mechanic),fixed=isBlockTabata(draft),p=draft.parameters??{},work=draft.mechanic==='TABATA'?20:Number(p.work_seconds);
 const groups=new Map();
 draft.exercises.forEach((e,index)=>{
  const mode=e.execution_side_mode;
  if(!['single_side','alternate_sets','split_interval'].includes(mode))return;
  const count=fixed?tabataCycleExerciseIndices(draft,Number(e.tabata_block??1)).filter(i=>i===index).length:draft.mechanic==='SETS_REPS'?Number(e.sets):Number(p.rounds);
  if(!Number.isInteger(count)||count<=0)return;
  const key=e.exercise_id??'personal:'+e.name;
  const g=groups.get(key)??{name:e.name,left:0,right:0,both:false};
  const factor=timed?work:1;
  if(!Number.isFinite(factor)||factor<=0)return;
  if(mode==='single_side'&&['left','right'].includes(e.execution_side))g[e.execution_side]+=count*factor;
  if(mode==='alternate_sets'){g.left+=Math.ceil(count/2)*factor;g.right+=Math.floor(count/2)*factor;g.both=true;}
  if(mode==='split_interval'){g.left+=count*Math.floor(work/2);g.right+=count*Math.ceil(work/2);g.both=true;}
  groups.set(key,g);
 });
 return [...groups.values()].filter(g=>(g.both||g.left>0&&g.right>0)&&g.left!==g.right).map(g=>({...g,unit:timed?'s':'passages'}));
}
