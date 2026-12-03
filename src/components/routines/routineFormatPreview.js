// UI-only preview. Match the existing routine editor's integer contract.
const positive=value=>/^[1-9][0-9]{0,3}$/.test(String(value));
const nonnegative=value=>String(value)==='0'||positive(value);
export function intervalFormatPreview(parameters={}){
 const rounds=positive(parameters.rounds)?Number(parameters.rounds):null;
 const configured=positive(parameters.work_seconds)&&nonnegative(parameters.rest_seconds);
 const work=configured?Number(parameters.work_seconds):40;
 const rest=configured?Number(parameters.rest_seconds):20;
 return {rounds,configured,work,rest,visibleCycles:Math.min(rounds??4,8),
  secondsPerExercise:configured&&rounds!==null?rounds*(work+rest):null};
}
export function changeFormatCounter(value,delta,min,step){
 const current=/^\d{1,4}$/.test(String(value))?Number(value):null;
 return String(Math.min(9999,Math.max(min,current===null?(delta>0?Math.max(min,step):min):current+delta*step)));
}
