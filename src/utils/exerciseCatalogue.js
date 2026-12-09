export const exerciseRegionLabel = (value) => ({Upper:'Haut du corps',Lower:'Bas du corps',Core:'Abdos et gainage','Full Body':'Corps entier','Full body':'Corps entier',Back:'Dos'}[value] ?? value ?? '');
const normalized = (value) => String(value??'').normalize('NFD').replace(/[\u0300-\u036f]/g,'').toLowerCase();
export function filterExerciseCatalogue(rows, { search='', region='', family='', focus='', favoritesOnly=false }={}, favoriteIds=[],nameMatches=null) {
  const favorites=new Set(favoriteIds);const query=normalized(search.trim());
  return (rows??[]).filter((e)=>(!region||(region==='Back'?(e.isBack===true||e.bodyRegion==='Back'):e.bodyRegion===region))&&(!family||e.movementPattern===family)&&(!focus||e.trainingFocus===focus)
    &&(!favoritesOnly||favorites.has(e.id))&&(!query||nameMatches?.(e,search)||normalized([e.name,e.bodyRegion,exerciseRegionLabel(e.bodyRegion),e.isBack?'Dos':'',e.movementPattern,exerciseMovementLabel(e.movementPattern),e.trainingFocus,exerciseFocusLabel(e.trainingFocus),...(e.equipmentNames??[])].join(' ')).includes(query)));
}
export function exerciseMovementLabel(value) {
  const raw=String(value??'').trim();const key=raw.toLowerCase().replace(/[_-]+/g,' ');
  return ({squat:'Squat',lunge:'Fente',hinge:'Charnière',push:'Poussée',pull:'Tirage',carry:'Porté',core:'Gainage',rotation:'Rotation','anti rotation':'Anti-rotation','push horizontal':'Poussée horizontale','pull horizontal':'Tirage horizontal','push vertical':'Poussée verticale','pull vertical':'Tirage vertical',jump:'Saut',mobility:'Mobilité',conditioning:'Conditionnement',locomotion:'Déplacement',step:'Montée sur support','ankle extension':'Extension de cheville','ankle dorsiflexion':'Flexion dorsale de cheville','grip isometric':'Préhension isométrique','scapular elevation':'Élévation des omoplates','anti extension':'Anti-extension','elbow extension':'Extension du coude','elbow flexion':'Flexion du coude','hip abduction':'Abduction de hanche','hip adduction':'Adduction de hanche','knee extension':'Extension du genou','knee flexion':'Flexion du genou','shoulder abduction':'Abduction de l’épaule'}[key]??raw.replace(/[_-]+/g,' '));
}
export const exerciseFocusLabel=value=>({Strength:'Force',Conditioning:'Conditionnement','General Fitness':'Forme générale',Skill:'Technique'}[value]??value);

export function exerciseImageUri(exercise) {
  const value = exercise?.imagePath ?? exercise?.image_path ?? exercise?.imageUrl ?? exercise?.image_url;
  return typeof value === 'string' && /^https?:\/\//i.test(value) ? value : null;
}

// Read-only description of the existing OR-of-AND equipment contract.
// Optional-only groups do not become an alternative to required equipment.
// Unknown data stays unknown; this helper does not decide eligibility.
export function describeExerciseEquipment(requirements, equipment, loadSemantics=[]) {
  if (!Array.isArray(requirements)||!requirements.length) return null;
  const names=new Map((equipment??[]).map(row=>[String(row.id),row.name]));
  const loads=new Map((loadSemantics??[]).map(row=>[String(row.equipment_id),row]));
  const groups=new Map();
  for (const row of requirements) {
    const id=String(row.equipment_id);
    const group=Number(row.option_group);
    if (!Number.isInteger(group)||!names.get(id)||!Number.isInteger(row.min_quantity)||row.min_quantity<1||typeof row.is_optional!=='boolean') return null;
    const load=loads.get(id);
    const symmetric=load?.symmetric_load===true;
    const quantity=symmetric?Math.max(row.min_quantity,Number(load.expected_implement_count)||1):row.min_quantity;
    const item={id,name:names.get(id),quantity,optional:row.is_optional,symmetric:symmetric&&quantity>1};
    if (!groups.has(group)) groups.set(group,[]);
    groups.get(group).push(item);
  }
  const required=[],optional=[];
  for (const [key,items] of [...groups.entries()].sort((a,b)=>a[0]-b[0])) {
    if(items.some(item=>!item.optional)) required.push({key,items});
    else for(const item of items) if(!optional.some(other=>other.id===item.id&&other.quantity===item.quantity)) optional.push(item);
  }
  return {required,optional};
}
