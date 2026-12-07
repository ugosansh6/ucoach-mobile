// M14 is deep; M15 and M16 describe mobility and systemic effort.
export const MUSCLE_NAMES={M01:'Pectoraux',M02:'Grands dorsaux',M03:'Épaules',M04:'Biceps',M05:'Triceps',M06:'Quadriceps',M07:'Ischio-jambiers',M08:'Fessiers',M09:'Mollets',M10:'Abdominaux',M11:'Obliques',M12:'Lombaires',M13:'Haut du dos — trapèzes et rhomboïdes',M14:'Psoas / fléchisseurs de hanche',M15:'Mobilité globale',M16:'Cardiovasculaire',M17:'Avant-bras',M18:'Adducteurs',M19:'Tibial antérieur'};
export const LAST_MUSCLE_SURFACE_SLOT=19;
export const isSurfaceMuscle=id=>typeof id==='string'&&/^M(?:0[1-9]|1[0-3]|1[7-9])$/.test(id);
export const PRIMARY_MUSCLE_COLOR='#FF6B19';
export const SECONDARY_MUSCLE_COLOR='#29B6E9';
export function exerciseDetailMuscles(rows,primaryColor=PRIMARY_MUSCLE_COLOR,secondaryColor=SECONDARY_MUSCLE_COLOR){
 const known=(rows??[]).filter(m=>Object.prototype.hasOwnProperty.call(MUSCLE_NAMES,m.id));
 const primary=known.filter(m=>m.priority==='primary'),secondary=known.filter(m=>m.priority==='secondary');
 const mapped=m=>isSurfaceMuscle(m.id);
 const colorsByMuscle={};
 secondary.filter(mapped).forEach(m=>{colorsByMuscle[m.id]=secondaryColor;});
 primary.filter(mapped).forEach(m=>{colorsByMuscle[m.id]=primaryColor;});
 return {primary,secondary,colorsByMuscle,unmapped:known.filter(m=>!mapped(m)).map(m=>MUSCLE_NAMES[m.id])};
}
