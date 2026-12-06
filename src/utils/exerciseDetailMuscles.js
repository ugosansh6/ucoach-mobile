// IDs 01-13 are the only real muscle regions drawn on AthleticMuscleMap.
// M14 is deep; M15/M16 describe systemic/global effort, not surface muscles.
export const MUSCLE_NAMES={M01:'Pectoraux',M02:'Grands dorsaux',M03:'Épaules',M04:'Biceps',M05:'Triceps',M06:'Quadriceps',M07:'Ischio-jambiers',M08:'Fessiers',M09:'Mollets',M10:'Sangle abdominale',M11:'Obliques',M12:'Lombaires',M13:'Trapèzes',M14:'Psoas',M15:'Mobilité globale',M16:'Cardiovasculaire'};
export const SECONDARY_MUSCLE_COLOR='#A7B19F';
export function exerciseDetailMuscles(rows,primaryColor,secondaryColor=SECONDARY_MUSCLE_COLOR){
 const known=(rows??[]).filter(m=>Object.prototype.hasOwnProperty.call(MUSCLE_NAMES,m.id));
 const primary=known.filter(m=>m.priority==='primary'),secondary=known.filter(m=>m.priority==='secondary');
 const mapped=m=>/^M(?:0[1-9]|1[0-3])$/.test(m.id);
 const colorsByMuscle={};
 secondary.filter(mapped).forEach(m=>{colorsByMuscle[m.id]=secondaryColor;});
 primary.filter(mapped).forEach(m=>{colorsByMuscle[m.id]=primaryColor;});
 return {primary,secondary,colorsByMuscle,unmapped:known.filter(m=>!mapped(m)).map(m=>MUSCLE_NAMES[m.id])};
}
