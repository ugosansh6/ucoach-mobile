import profiles from './routinePrescriptionProfiles.json';

// Ticket #52 — routine-only editorial selection from the 01/12/2026 audit.
// IDs refer to the existing shared catalogue. This module is NOT a sports eligibility rule.
// PHYSIO is a manual lookup, not a medical recommendation. Free-text remains available.
export const ROUTINE_CATALOGUE_IDS = Object.freeze({
  MOBILITY: Object.freeze(["EX045","EX135","EX158","EX159","EX160","EX161","EX162","EX163","EX164","EX166","EX323","EX324","EX406","EX421","EX422","EX423","EX424","EX425","EX426","EX427","EX428","EX435","EX436","EX437","EX438","EX439","EX441","EX444","EX519","EX520","EX521","EX588","EX589","EXW003","EXW005","EXW012","EXW013","EXW014","EXW015","EXW016","EXW019","EXW028","EXW030","EXW031","EXW032","EXW034","EXW035","EXW036","EXW037","EXW038","EXW039","EXW040"]),
  CORE: Object.freeze(["EX081","EX084","EX087","EX089","EX090","EX091","EX093","EX095","EX097","EX098","EX100","EX101","EX134","EX141","EX302","EX303","EX304","EX311","EX315","EX316","EX317","EX318","EX319","EX320","EX402","EX404","EX414","EX415","EX416","EX417","EX430","EX433","EX434","EX473","EX474","EX475","EX480","EX481","EX482","EX483","EX484","EX485","EX523","EX524","EX525","EX526","EX527","EX528","EX529","EX588","EX589","EXW024","EXW025","EXW027","EXW028","EX_C03"]),
  PHYSIO: Object.freeze(["EX001","EX003","EX006","EX030","EX033","EX045","EX048","EX051","EX081","EX093","EX095","EX098","EX101","EX104","EX135","EX141","EX158","EX159","EX160","EX161","EX162","EX163","EX164","EX166","EX322","EX323","EX324","EX401","EX402","EX404","EX406","EX407","EX410","EX421","EX422","EX423","EX424","EX425","EX426","EX427","EX428","EX429","EX430","EX431","EX432","EX433","EX434","EX435","EX436","EX437","EX438","EX439","EX440","EX441","EX444","EX517","EX518","EX519","EX520","EX521","EX588","EX589","EXW005","EXW010","EXW011","EXW012","EXW013","EXW014","EXW015","EXW016","EXW024","EXW025","EXW027","EXW028","EXW029","EXW030","EXW031","EXW032","EXW034","EXW035","EXW036","EXW037","EXW038","EXW039","EXW040","EX_L02","GYM015"]),
  CONDITIONING: Object.freeze(["EX033","EX061","EX110","EX111","EX129","EX130","EX144","EX145","EX146","EX147","EX148","EX149","EX150","EX151","EX152","EX153","EX155","EX156","EX157","EX301","EX305","EX306","EX311","EX312","EX313","EX314","EX418","EX419","EX442","EX443","EX492","EX501","EX502","EX503","EX506","EX507","EX508","EX509","EX511","EX512","EX516","EX517","EX518","EX522","EX539","EX542","EX543","EX574","EX575","EX576","EX577","EX578","EXW001","EXW002","EXW003","EXW004","EXW007","EXW023"]),
});
const FILTERS = {
  MOBILITY: {
    static:'Étirements statiques',dynamic:'Mobilité dynamique',joint:'Mobilisation articulaire',
    active:'Contrôle actif',rolling:'Automassage',
  },
  CORE: {
    abdominal:'Renforcement abdominal',oblique:'Obliques',stability:'Stabilité du tronc',
    extension:'Anti-extension',rotation:'Anti-rotation',dynamic:'Gainage dynamique',
  },
  CONDITIONING: {
    low:'Faible impact',stationary:'Cardio sur place',plyo:'Pliométrie',
    locomotion:'Locomotion',equipment:'Avec matériel',
  },
};
export const routinePrescriptionFor = id => Object.prototype.hasOwnProperty.call(profiles,id) ? profiles[id] : null;
// Controlled mobility repetitions can use a clock in a Mobility routine.
// This is not a sports/WOD or Tabata qualification, nor a change to the recorded dose units.
const MOBILITY_TIMED_MOVEMENTS=new Set(['EX158','EX422','EX425','EX444','EXW012','EXW035','EXW036','EXW038','EXW039']);
export const routineIntervalCompatible = (id,mechanic,category) => routinePrescriptionFor(id)?.interval===true
  ||(mechanic==='HIIT'&&category==='MOBILITY'&&MOBILITY_TIMED_MOVEMENTS.has(id));

export function routineCatalogueFilters(category,rows){
  return Object.entries(FILTERS[category]??{}).map(([id,label])=>{
    const key=category+':'+id;
    const exerciseIds=new Set(rows.filter(row=>routinePrescriptionFor(row.id)?.tags.includes(key)).map(row=>row.id));
    return {key,label,exerciseIds};
  }).filter(option=>option.exerciseIds.size>0);
}

const GENERIC_PLANKS = new Set(['EX095', 'EX098']);
const DOSE_MODE = { reps: 'REPS', time: 'TIME', distance: 'DISTANCE' };

export const isDedicatedRoutineExerciseId = id => typeof id === 'string' && id.startsWith('RTN_');

export function selectRoutineCatalogue(rows,category,mechanic){
  const ids=new Set(ROUTINE_CATALOGUE_IDS[category]??[]);
  const interval=mechanic==='HIIT'||mechanic==='TABATA';
  const selected=(rows??[]).filter(row=>(row.routineOnly ? row.routineCategories.includes(category) : ids.has(row.id))
    &&(!interval||routineIntervalCompatible(row.id,mechanic,category)));
  if(category!=='CORE')return selected;

  const explicit=selected.filter(row=>row.routineOnly&&GENERIC_PLANKS.has(row.variantOf));
  const explicitIds=new Set(explicit.map(row=>row.id));
  return [...explicit,...selected.filter(row=>!explicitIds.has(row.id))];
}

export function routineCatalogueDoseModes(row){
  return routinePrescriptionFor(row?.id)?.units??(row?.routineOnly?row.trackingModes.map(mode=>DOSE_MODE[mode]).filter(Boolean):null);
}

export function routineCatalogueSideChoices(row,doseMode,interval){
  const type=routinePrescriptionFor(row?.id)?.side??({bilateral:'none',unilateral:'one',alternating:'alternate'}[row?.movementSide]);
  if(!type)return null;
  if(type==='none')return ['total'];

  const one=interval?['left','right','alternate_sets']:['successive','left','right','alternate_sets'];
  const alternating=!interval&&doseMode==='REPS'?['alternating','alternating_per_side']:['alternating'];
  if(type==='one')return ['total',...one];
  if(type==='mixed')return ['total',...alternating,...one];
  return ['total',...alternating];
}

// Choose a unit only, never a dose or a side. Context-specific fixes leave sports data untouched.
// A timed interval remains governed by its existing format contract.
export function routineCatalogueDoseMode(row,mechanic){
  if(mechanic==='TABATA'||mechanic==='HIIT')return 'TIME';
  const qualified=routineCatalogueDoseModes(row);
  if(qualified?.length)return qualified[0];
  const modes=(row?.trackingModes??[]).map(mode=>String(mode).toLowerCase());
  if(modes.includes('reps'))return 'REPS';
  if(modes.includes('time'))return 'TIME';
  if(modes.includes('distance'))return 'DISTANCE';
  return 'REPS';
}
