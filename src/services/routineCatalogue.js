// Ticket #52 — routine-only editorial selection from the 01/12/2026 audit.
// IDs refer to the existing shared catalogue. This module is NOT a sports eligibility rule.
// PHYSIO is a manual lookup, not a medical recommendation. Free-text remains available.
export const ROUTINE_CATALOGUE_IDS = Object.freeze({
  MOBILITY: Object.freeze(["EX045","EX135","EX158","EX159","EX160","EX161","EX162","EX163","EX164","EX166","EX323","EX324","EX406","EX421","EX422","EX423","EX424","EX425","EX426","EX427","EX428","EX435","EX436","EX437","EX438","EX439","EX441","EX444","EX519","EX520","EX521","EX588","EX589","EXW003","EXW005","EXW012","EXW013","EXW014","EXW015","EXW016","EXW019","EXW028","EXW030","EXW031","EXW032","EXW034","EXW035","EXW036","EXW037","EXW038","EXW039","EXW040"]),
  CORE: Object.freeze(["EX081","EX084","EX087","EX089","EX090","EX091","EX093","EX095","EX097","EX098","EX100","EX101","EX134","EX141","EX302","EX303","EX304","EX311","EX315","EX316","EX317","EX318","EX319","EX320","EX402","EX404","EX414","EX415","EX416","EX417","EX430","EX433","EX434","EX473","EX474","EX475","EX480","EX481","EX482","EX483","EX484","EX485","EX523","EX524","EX525","EX526","EX527","EX528","EX529","EX588","EX589","EXW024","EXW025","EXW027","EXW028","EX_C03"]),
  PHYSIO: Object.freeze(["EX001","EX003","EX006","EX030","EX033","EX045","EX048","EX051","EX081","EX093","EX095","EX098","EX101","EX104","EX135","EX141","EX158","EX159","EX160","EX161","EX162","EX163","EX164","EX166","EX322","EX323","EX324","EX401","EX402","EX404","EX406","EX407","EX410","EX421","EX422","EX423","EX424","EX425","EX426","EX427","EX428","EX429","EX430","EX431","EX432","EX433","EX434","EX435","EX436","EX437","EX438","EX439","EX440","EX441","EX444","EX517","EX518","EX519","EX520","EX521","EX588","EX589","EXW005","EXW010","EXW011","EXW012","EXW013","EXW014","EXW015","EXW016","EXW024","EXW025","EXW027","EXW028","EXW029","EXW030","EXW031","EXW032","EXW034","EXW035","EXW036","EXW037","EXW038","EXW039","EXW040","EX_L02","GYM015"]),
  CONDITIONING: Object.freeze(["EX033","EX061","EX110","EX111","EX129","EX130","EX144","EX145","EX146","EX147","EX148","EX149","EX150","EX151","EX152","EX153","EX155","EX156","EX157","EX301","EX305","EX306","EX311","EX312","EX313","EX314","EX418","EX419","EX442","EX443","EX492","EX501","EX502","EX503","EX506","EX507","EX508","EX509","EX511","EX512","EX516","EX517","EX518","EX522","EX539","EX542","EX543","EX574","EX575","EX576","EX577","EX578","EXW001","EXW002","EXW003","EXW004","EXW007","EXW023"]),
});
const GENERIC_PLANKS = new Set(['EX095', 'EX098']);
const DOSE_MODE = { reps: 'REPS', time: 'TIME', distance: 'DISTANCE' };

export const isDedicatedRoutineExerciseId = id => typeof id === 'string' && id.startsWith('RTN_');

export function selectRoutineCatalogue(rows,category){
  const ids=new Set(ROUTINE_CATALOGUE_IDS[category]??[]);
  const selected=(rows??[]).filter(row=>row.routineOnly ? row.routineCategories.includes(category) : ids.has(row.id));
  if(category!=='CORE')return selected;

  const explicit=selected.filter(row=>row.routineOnly&&GENERIC_PLANKS.has(row.variantOf));
  const explicitIds=new Set(explicit.map(row=>row.id));
  return [...explicit,...selected.filter(row=>!explicitIds.has(row.id))];
}

export function routineCatalogueDoseModes(row){
  return row?.routineOnly ? row.trackingModes.map(mode=>DOSE_MODE[mode]).filter(Boolean) : null;
}

export function routineCatalogueSideChoices(row,doseMode,interval){
  if(!row?.routineOnly)return null;
  if(row.movementSide==='bilateral')return ['total'];

  if(row.movementSide==='unilateral'){
    return interval
      ? ['total','left','right','alternate_sets']
      : ['total','successive','left','right','alternate_sets'];
  }

  return !interval&&doseMode==='REPS'
    ? ['total','alternating','alternating_per_side']
    : ['total','alternating'];
}

// Choose a unit only, never a dose or a side. Context-specific fixes leave sports data untouched.
// A timed interval remains governed by its existing format contract.
export function routineCatalogueDoseMode(row,mechanic){
  if(mechanic==='TABATA'||mechanic==='HIIT')return 'TIME';
  if(['EX161','EX163'].includes(row?.id))return 'TIME';
  const modes=(row?.trackingModes??[]).map(mode=>String(mode).toLowerCase());
  if(row?.routineOnly)return routineCatalogueDoseModes(row)[0]??'REPS';
  if(modes.includes('reps'))return 'REPS';
  if(modes.includes('time'))return 'TIME';
  if(modes.includes('distance'))return 'DISTANCE';
  return 'REPS';
}
