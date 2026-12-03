import {routineKnownSeconds,routineSideChoiceValue,routineDoseUnit,routineSideLabel,routineExecutionUnits,routineSetRecoverySeconds} from '../../services/routineContract';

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

// Circuit: the known clock includes holds and authored rests only, never estimated repetitions.
const circuitFields={duration:['duration_seconds','s'],reps:['reps','reps'],distance:['distance_meters','m'],count:['execution_target_count','']};
export function circuitExercisePrescription(e){
 const unit=routineDoseUnit(e),[field,suffix]=circuitFields[unit];
 const raw=e[field],value=Number(raw),ready=raw!==''&&raw!=null&&Number.isInteger(value)&&value>0;
 const needsSide=Boolean(e.requires_side&&!e.execution_side_mode);
 const label=unit==='count'?e.count_unit||'':suffix;
 const short=ready?value+' '+(unit==='reps'?'r':label)+(e.execution_side_mode==='successive'?' ×2':e.reps_semantics==='per_side'?'/c':''):'—';
 return {ready,needsSide,short,caption:!ready?'À prescrire':needsSide?'Choisir le côté':value+' '+label+routineSideLabel(e),unit};
}
export function circuitPositionLabel(index){
 let n=index+1,s='';while(n>0){n--;s=String.fromCharCode(65+n%26)+s;n=Math.floor(n/26);}return s;
}
export function circuitConfiguration(draft){
 const p=draft.parameters??{},rounds=Number(p.rounds),rest=Number(p.rest_seconds),count=draft.exercises.length;
 const valid=Number.isInteger(rounds)&&rounds>0&&Number.isInteger(rest)&&rest>=0&&p.rest_seconds!==''&&p.rest_seconds!=null;
 const prescriptions=draft.exercises.map(circuitExercisePrescription);
 const known=valid?routineKnownSeconds(draft):null;
 const seconds=Number.isFinite(known)?known:null;
 const tiles=prescriptions.map((dose,index)=>({index,label:circuitPositionLabel(index),short:dose.short}));
 if(valid&&rounds>1&&rest>0)tiles.push({index:null,label:'Repos',short:rest+' s'});
 return {rounds,rest,count,valid,planned:Number(draft.planned_minutes)*60,seconds,prescriptions,tiles,complete:count>0&&prescriptions.every(p=>p.ready&&!p.needsSide)};
}

// Build a set's visual from exactly the same execution units as the Player.
export function seriesExercisePrescription(e){
 const dose=circuitExercisePrescription(e),sets=Number(e.sets);
 const validSets=Number.isInteger(sets)&&sets>=1&&sets<=9999;
 return {...dose,sets:validSets?sets:0,ready:dose.ready&&validSets,caption:!validSets||!dose.ready?'À prescrire':dose.needsSide?'Choisir le côté':sets+' × '+dose.caption};
}
export function seriesVisualSet(routine,index,ordinal){
 const e=routine.exercises[index],p=seriesExercisePrescription(e);
 if(!p.ready||p.needsSide||ordinal<1||ordinal>p.sets)return null;
 try{
  const units=routineExecutionUnits(e,ordinal).map(u=>({side:u.side,alternating:u.alternating,label:u.seconds!=null?u.seconds+' s':u.reps!=null?u.reps+' r':u.distance!=null?u.distance+' m':u.count+' '+u.countUnit,sideRest:u.restSeconds??0}));
  return {ordinal,units,rest:ordinal<p.sets?routineSetRecoverySeconds(routine,index):0};
 }catch{return null;}
}
export function seriesConfiguration(draft){
 const prescriptions=draft.exercises.map(seriesExercisePrescription);
 return {count:draft.exercises.length,valid:true,planned:Number(draft.planned_minutes)*60,seconds:routineKnownSeconds(draft),prescriptions,complete:prescriptions.length>0&&prescriptions.every(p=>p.ready&&!p.needsSide)};
}

// Fit the complete sequence when it genuinely fits. Keep legible tiles on narrow screens.
export function seriesTileLabel(unit){
 return (unit.side?(unit.side==='left'?'G ':'D '):'')+unit.label.replace(/ r$/,' reps');
}
export function seriesSequenceLayout(visual,count,width){
 const gap=3,units=visual?.units??[],restCount=visual?.rest>0?Math.max(0,count-1):0;
 const sideRestWidth=n=>Math.max(29,String(n+' s').length*6+5);
 const workMin=Math.max(40,units.reduce((sum,u,j)=>sum+Math.max(32,seriesTileLabel(u).length*6+6)+(j<units.length-1&&u.sideRest>0?sideRestWidth(u.sideRest)+gap:0),0)+Math.max(0,units.length-1)*gap);
 const restMin=Math.max(29,String((visual?.rest??0)+' s').length*6+5);
 const gaps=Math.max(0,count+restCount-1)*gap;
 const required=count*workMin+restCount*restMin+gaps;
 const horizontal=!Number.isFinite(width)||width<required;
 const extra=horizontal?0:Math.min(Math.max(0,width-required),count*Math.max(0,84-workMin)+restCount*Math.max(0,50-restMin));
 const weight=count*1.6+restCount;
 return {gap,horizontal,workWidth:workMin+(weight?extra*1.6/weight:0),restWidth:restMin+(weight?extra/weight:0)};
}
