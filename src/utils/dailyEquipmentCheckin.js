// UI check-in only: absence of selection is not an explicit bodyweight choice.
// Never turn an inventory preset into the day's selection. No profile writes.
export const DAILY_EQUIPMENT_VERSION=2;
export function dailyEquipmentMatches(preparation,environment,date){
  return preparation?.equipmentCheckinVersion===DAILY_EQUIPMENT_VERSION &&
    preparation?.equipmentEnvironmentCode===environment && preparation?.equipmentSelectionDate===date;
}
export function dailyEquipmentPatch(names,environment,date,confirmed=false){
  const values=[...new Set((Array.isArray(names)?names:[]).filter(Boolean))];
  const equipment=values.includes('Poids du corps')?['Poids du corps']:values;
  return {equipment,equipmentEnvironmentCode:environment,equipmentSelectionDate:date,
    equipmentCheckinVersion:DAILY_EQUIPMENT_VERSION,
    equipmentSelectionSource:confirmed&&equipment.length?'session_override':'session_draft'};
}
export function dailyEquipmentValues(preparation,environment,date){
  return dailyEquipmentMatches(preparation,environment,date)?dailyEquipmentPatch(preparation?.equipment,environment,date).equipment:[];
}
export function dailyEquipmentReconcile(preparation,environment,date,allowedNames){
  const before=dailyEquipmentValues(preparation,environment,date);
  const allowed=new Set(allowedNames);
  const after=before.filter(name=>name==='Poids du corps'||allowed.has(name));
  return dailyEquipmentPatch(after,environment,date,
    dailyEquipmentMatches(preparation,environment,date)&&preparation.equipmentSelectionSource==='session_override'&&before.length===after.length);
}
export function dailyEquipmentToggle(names,name){
  if(name==='Poids du corps')return names.includes(name)?[]:[name];
  return names.includes(name)?names.filter(item=>item!==name):[...names.filter(item=>item!=='Poids du corps'),name];
}
export function dailyEquipmentConfirmed(preparation,environment,date){
  return dailyEquipmentMatches(preparation,environment,date)&&preparation?.equipmentSelectionSource==='session_override'&&dailyEquipmentValues(preparation,environment,date).length>0;
}

// Remembered equipment is a preference, not today's confirmation.
// Only restore on a fresh context; an intentional empty draft stays empty.
export function dailyEquipmentRestore(preparation,environment,date,allowedNames,rememberedNames){
  if(dailyEquipmentMatches(preparation,environment,date)){
    return dailyEquipmentReconcile(preparation,environment,date,allowedNames);
  }
  const allowed=new Set(allowedNames);
  const names=(Array.isArray(rememberedNames)?rememberedNames:[])
    .filter(name=>name==='Poids du corps'||allowed.has(name));
  return dailyEquipmentPatch(names,environment,date);
}
export function dailyEquipmentMemoryKey(userId,environment){
  if(!userId||!['HOME','BOX','GYM','OUTDOOR'].includes(environment))return null;
  return 'ugerod.daily-equipment.v1:'+encodeURIComponent(userId)+':'+environment;
}
export function dailyEquipmentPreview(names){
  return (Array.isArray(names)?names:[]).filter(name=>name&&name!=='Poids du corps').join(' · ');
}
