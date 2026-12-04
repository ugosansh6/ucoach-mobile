const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const {execFileSync} = require('node:child_process');
const {
  root,dir:baselineDir,previous,categories,formats,quotas:baselineQuotas,snapshot,sha,normalize,
  validateSnapshot,sourceLoader,sourceDigest,
} = require('./qa-routine-recognition-common.cjs');

const independent=process.argv.includes('--independent');
const dir=independent?path.join(baselineDir,'../reconnaissance-amelioration/independant'):baselineDir;
const quotas=independent?{PHYSIO:200,MOBILITY:100,CORE:75,CONDITIONING:75,AMBIGU:50}:baselineQuotas;
assert.ok(!fs.existsSync(path.join(dir,'figement.json')),'Corpus déjà figé. Conserver le corpus et ses preuves.');
const text=filename=>fs.readFileSync(path.join(dir,filename),'utf8');
const write=(filename,data)=>fs.writeFileSync(path.join(dir,filename),data);
const writeJson=(filename,value)=>write(filename,JSON.stringify(value,null,2)+'\n');
const writeLines=(filename,rows)=>write(filename,rows.map(value=>JSON.stringify(value)).join('\n')+'\n');
const seed = independent?525002026:5210002026;
let state = seed;
function random() {
  // Numerical Recipes LCG, unsigned 32-bit state.
  state = (Math.imul(state, 1664525) + 1013904223) >>> 0;
  return state / 0x100000000;
}
function shuffle(values) {
  const copy = values.slice();
  for (let i=copy.length-1;i>0;i--) {
    const j = Math.floor(random()*(i+1));
    [copy[i],copy[j]]=[copy[j],copy[i]];
  }
  return copy;
}

const gear = {
  none:['E00','sans matériel','no equipment'], tapis:['E01','tapis','mat'], corde:['E02','corde à sauter','jump rope'],
  haltère:['E03','haltère','dumbbell'],kb:['E04','kettlebell','kb'],band:['E05','élastique','band'],
  'mini-band':['E05','mini-band','mini-bande','band'],barre:['E07','barre de traction','barre','hanging'],
  banc:['E08','banc','bench'],medball:['E09','medball','ballon lesté','ballon lourd'],
  box:['E10','box'],step:['E11','step'],foam:['E12','foam roller','rouleau'],
  rameur:['E15','rameur','erg row'],velo:['E16','vélo','bike'],airbike:['E17','air bike','assault bike','vélo à ventilateur'],
  chaise:['E20','chaise','chair','dossier','siège'],appui:['E20','support stable','appui','supported'],
  marche:['E21','marche','step down','step-down','escalier'],ski:['E23','SkiErg','simulateur de ski'],
  sled:['E24','traîneau','sled'],sandbag:['E25','sac de sable','sandbag'],battle:['E26','battle rope','corde lourde'],
  'tapis-course':['E27','tapis de course','tapis réglé','treadmill'],poulie:['E28','poulie','câble','cable'],
  roue:['E45','roue abdominale','roue','ab wheel'],mur:['E49','mur','wall'],
  serviette:[null,'serviette','tissu','towel'],billes:[null,'billes','bille','marble'],rouleau:[null,'rouleau de soutien','rouleau'],
  lest:[null,'lest de cheville','lest','weighted'],sangle:[null,'sangle','strap'],coussin:[null,'coussin','pillow','foam'],
  swiss:[null,'Swiss ball','ballon','swiss'],bâton:[null,'bâton','dowel'],laser:[null,'pointeur laser','pointeur'],
  table:[null,'table'],ballon:[null,'ballon','ball'],balle:[null,'balle','ball'],
  marteau:[null,'marteau','hammer'],pince:[null,'pince à linge','clothespin'],plateau:[null,'plateau proprioceptif','plateau','wobble board'],
  obstacles:[null,'obstacles','objets bas','obstacle'],objet:[null,'objet'],cale:[null,'cale','plan incliné','slant board'],
  porte:[null,'encadrement de porte','porte','montants','doorframe','doorway'],
  sacfrappe:[null,'sac de frappe','sac','heavy bag'],haies:[null,'haies basses','haies','hurdle'],
  bouteille:[null,'bouteille','bottles','bottle'],sacados:[null,'sac à dos','backpack'],
  livres:[null,'livre','books'],patins:[null,'patins glissants','sliders','serviette'],
  portehaute:[null,'encadrement de porte','porte'],ruban:[null,'ruban adhésif','ruban','tape'],
  pouf:[null,'pouf','ottoman'],boite:[null,'boîte à chaussures','shoebox'],
  ballonmousse:[null,'ballon en mousse','balle en mousse','foam ball'],
};
const side = {U:'unilateral', B:'bilateral', A:'alternating'};
const categoryLabel = {PHYSIO:'Kiné', MOBILITY:'Mobilité', CORE:'Gainage', CONDITIONING:'Conditioning'};
const signal = (value=null,source='inconnue',extra={}) => ({value, source, ...extra});
const raw = snapshot();
validateSnapshot(raw);
// Only the published editorial selections, profiles and name reference are loaded for annotation.
// The analysis module is never imported here.
const load = sourceLoader();
const {ROUTINE_CATALOGUE_IDS} = load('services/routineCatalogue.js');
const profiles = load('services/routinePrescriptionProfiles.json');
const {exerciseNameEntry} = load('utils/exerciseNames.js');
const reference = new Map([
  ...raw.sport.map(row=>[row.id,{row, names:[row.name,row.display_name,...Object.values(exerciseNameEntry(row.id)??{}).flat()]
    .filter(value=>typeof value==='string'&&!['fr','en'].includes(value))}]),
  ...raw.dedicated.map(row=>[row.id,{row,names:[row.name_fr,row.name_en,...row.aliases]}]),
]);
const catalogueNames = [...reference].map(([id,{row,names}])=>({id,names,region:row.body_region}));
const availability = Object.fromEntries(categories.map(category=>[category,Object.fromEntries(formats.map(format=>[
  format,catalogueNames.filter(({id})=>{
    const row=reference.get(id).row;
    const eligible=row.categories?.includes(category)??ROUTINE_CATALOGUE_IDS[category].includes(id);
    return eligible && (!['HIIT','TABATA'].includes(format)||profiles[id]?.units?.some(unit=>['REPS','TIME'].includes(unit)));
  }).map(({id})=>id).sort(),
]))]));
const knownOld = ['calibration','evaluation'].flatMap(stage=>JSON.parse(fs.readFileSync(path.join(previous,'corpus-'+stage+'.json'))));
assert.equal(knownOld.length,100);
const baselineCases=independent?fs.readFileSync(path.join(baselineDir,'corpus.jsonl'),'utf8').trimEnd().split('\n').map(JSON.parse):[];
if(independent)assert.equal(baselineCases.length,1000);
const legacy = new Set([...knownOld.map(item=>normalize(item.text)),...baselineCases.map(item=>normalize(item.input))]);
const normalizedCases = new Set();
const hardVariants = [
  [/adduction de hanche couché/iu,['RTN_SIDE_LYING_HIP_ABDUCTION']],
  [/abduction de hanche allongé/iu,[]],
  [/clamshell inversé/iu,['EX431']],
  [/serviette.*assisté|glissé du talon assisté/iu,['RTN_HEEL_SLIDE']],
  [/extension du genou assis avec lest/iu,['RTN_SEATED_KNEE_EXTENSION']],
  [/abaissement contrôlé du bassin/iu,['RTN_BOX_STEP_OVER']],
  [/pont fessier pied unique/iu,['EX402','EX404']],
  [/dess?cente de marche/iu,['RTN_BOX_STEP_OVER','EX152']],
  [/yeux fermés|équilibre sur coussin|avec rotation de tête/iu,['RTN_SUPPORTED_SINGLE_LEG_BALANCE']],
  [/unipodal sur coussin/iu,['RTN_SUPPORTED_SINGLE_LEG_BALANCE']],
  [/relevé de pointes debout/iu,['RTN_SUPPORTED_CALF_RAISE']],
  [/montée sur pointes unipodale/iu,['RTN_SUPPORTED_CALF_RAISE']],
  [/stretch.*tibial|étirement debout du tibial/iu,['RTN_STANDING_CALF_STRETCH']],
  [/pigeon sur banc/iu,['EX163']],
  [/planche à levier long/iu,['RTN_HIGH_PLANK','RTN_FOREARM_PLANK']],
  [/planche haute$/iu,['RTN_FOREARM_PLANK','RTN_LONG_LEVER_PLANK']],
  [/planche sur les avant-bras$/iu,['RTN_HIGH_PLANK','RTN_LONG_LEVER_PLANK']],
  [/planche latérale sur les genoux/iu,['RTN_STRAIGHT_LEG_SIDE_PLANK','RTN_SIDE_PLANK_HIP_LIFT']],
  [/planche latérale jambes tendues/iu,['RTN_BENT_KNEE_SIDE_PLANK','RTN_SIDE_PLANK_HIP_LIFT']],
  [/planche latérale avec montées/iu,['RTN_BENT_KNEE_SIDE_PLANK','RTN_STRAIGHT_LEG_SIDE_PLANK']],
  [/Copenhagen cheville/iu,['RTN_COPENHAGEN_SHORT']],
  [/ciseaux verticaux|ciseaux horizontaux/iu,['EX316']],
  [/gainage creux statique/iu,['EX089']],
  [/balancements en gainage creux/iu,['EX087']],
  [/pallof à genou|pallof à la poulie/iu,['EX141']],
  [/dead bug pression/iu,['EX081','EX433']],
  [/porté valise unilatéral/iu,['EX301','EX576']],
  [/maintien unilatéral valise/iu,['EX302','EX301','EX576']],
  [/burpee complet/iu,['EX145','EX147']],
  [/burpee sans pompe/iu,['EX146','EX147']],
  [/burpee latéral/iu,['EX145','EX146','EX147']],
  [/franchissement de box sans saut/iu,['EX152','EX542','EX543']],
  [/saut sur box$/iu,['RTN_BOX_STEP_OVER','EX542','EX543']],
  [/saut par-dessus la box/iu,['RTN_BOX_STEP_OVER','EX152','EX543']],
  [/step jack/iu,['EX148']],
  [/montées de genoux en planche inclinée/iu,[]],
  [/mountain climber croisé/iu,['RTN_INCLINE_MOUNTAIN_CLIMBER']],
  [/marche inclinée/iu,['RTN_BRISK_WALKING']],
  [/doubles tours|bras croisés/iu,[]],
  [/porté du fermier avec haltères/iu,['EX576','EX302']],
  [/porté du fermier avec kettlebells/iu,['EX301','EX302']],
  [/poussée de traîneau/iu,['EX574','EX508']],
  [/traîneau en marche arrière/iu,['EX507','EX574']],
  [/tirage de traîneau à la corde/iu,['EX507','EX508']],
  [/vélo stationnaire/iu,['EX503']],
  [/air bike bras/iu,['EX502']],
];
const cleanLines = filename => text(filename).split('\n').map(line=>line.trim()).filter(line=>line&&!line.startsWith('#'));
const motions = [];
let header;
for (const line of cleanLines('mouvements.txt')){
  if(line.startsWith('@')){header=line.slice(1).split('|');continue;}
  const [name,alias,description,gearText,lateral,effort,ids=''] = line.split('|');
  const [group,area,region] = header;
  const gearKeys=gearText==='-'?[]:gearText.split('+');
  const official=ids?ids.split(','):[];
  assert.ok(categories.includes(group)&&name&&alias&&description&&gearKeys.every(key=>gear[key])&&(side[lateral]||lateral==='M')&&effort, line);
  assert.ok(official.every(id=>reference.has(id)), line);
  motions.push({id:'M'+String(motions.length+1).padStart(3,'0'),group,area,region,name,alias,description,gearKeys,lateral,effort,official});
}
assert.ok(motions.length>=(independent?150:250));
assert.equal(new Set(motions.map(motion=>normalize(motion.name))).size,motions.length);

function hasLabel(phrase,label) {
  const singular = value => normalize(value).replace(/([a-z]{3,})s\b/g,'$1');
  return (' '+singular(phrase)+' ').includes(' '+singular(label)+' ');
}
function gearEvidence(keys,input) {
  return keys.map(key=>{
    const [id,label,...alternatives]=gear[key];
    return {key,id,label,mentioned:[label,...alternatives].some(value=>hasLabel(input,value))};
  });
}
function distanceOrReps(motion) {
  if (motion.effort==='isométrique') return 'time';
  if (/march(?:e|ant)|porté|course|traîneau|rameur|vélo|navette|ski/i.test(motion.name)) return 'distance';
  return 'reps';
}
const measureSentence={time:'Je le note en secondes.',reps:'Je compte les répétitions.',distance:'Je note la distance en mètres.'};
function typo(value) {
  const options = [...value.matchAll(/[\p{L}]{5,}/gu)].filter(match=>!['contre','assis','allongé','debout','avant','après'].includes(match[0].toLowerCase()));
  const word = options.at(Math.floor(random()*options.length));
  if(!word)return value.replace(/ /,'  ');
  const chars=Array.from(word[0]);
  const positions=chars.slice(1,-1).map((_,i)=>i+1).filter(i=>chars[i]!==chars[i+1]);
  const i=positions.at(Math.floor(random()*positions.length));
  if(i==null)return value;
  [chars[i],chars[i+1]]=[chars[i+1],chars[i]];
  return value.slice(0,word.index)+chars.join('')+value.slice(word.index+word[0].length);
}
function details(motion, suffix='') {
  const missing=gearEvidence(motion.gearKeys,motion.description).filter(item=>!item.mentioned);
  const accessories=missing.length? ' Accessoire utilisé : '+missing.map(item=>item.label).join(' et ')+'.':'';
  return motion.description.replace(/[.!?]$/u,'')+'.'+accessories+suffix;
}
const descriptorTypes=['titre anglais','faute de frappe','bilingue','registre familier',
  'contexte parasite','négation valide','abréviation','terme technique et mesure'];
const introductions=['','J’essaie de retrouver le nom. ','Dans mon carnet j’ai écrit ça : ','Ce que je fais, concrètement : '];
function draftOf(motion,kind,index) {
  const metric=distanceOrReps(motion);
  if(kind==='titre exact') return {input:motion.name};
  if(kind==='description libre'){
    const explicit=index%3!==0;
    return {input:introductions[index%introductions.length]+details(motion,explicit?' '+measureSentence[metric]:''),metric:explicit?metric:null,rich:true};
  }
  if(kind==='titre anglais')return {input:motion.alias};
  if(kind==='faute de frappe')return {input:typo(motion.name),perturbed:true};
  if(kind==='bilingue')return {input:motion.alias+' — '+details(motion),rich:true};
  if(kind==='registre familier')return {input:'C’est mon truc '+motion.alias.toLowerCase()+'. '+details(motion),rich:true};
  if(kind==='contexte parasite')return {input:'Je le fais d’habitude le soir. '+motion.name+'. '+details(motion),rich:true};
  if(kind==='négation valide'){
    const off=motion.gearKeys.includes('haltère')?'poulie':'haltère';
    return {input:details(motion)+' Je le fais sans '+gear[off][1]+'.',rich:true,negatedEquipment:gear[off][0]};
  }
  if(kind==='abréviation'){
    const replacements={élastique:'élast.',rotation:'rot.',extension:'ext.',flexion:'flx.',genou:'gn.',abdominale:'abdo.',
      unipodal:'1 pied',poignets:'pgn.',haltères:'halt.',gainage:'gain.',latérale:'lat.',thoracique:'thorac.'};
    const brief=motion.name.replace(/\p{L}+/gu,word=>replacements[word.toLowerCase()]??word);
    return {input:brief===motion.name?motion.alias+' (var.)':brief};
  }
  return {input:categoryLabel[motion.group]+' : '+motion.name+'. '+measureSentence[metric],metric,categoryExplicit:true};
}

function previousCollision(input, group) {
  if(!legacy.has(normalize(input))&&!normalizedCases.has(normalize(input)))return input;
  // Preserve the movement with a natural category cue when an older intake had the same title.
  for(const candidate of [categoryLabel[group]+' : '+input, 'Je cherche le nom de cet exercice : '+input]) {
    const key=normalize(candidate);
    if(!legacy.has(key)&&!normalizedCases.has(key))return candidate;
  }
  throw Error('Saisie non inédite : '+input);
}
function nameAliases(motion,draft,kind) {
  const aliases = [...new Set([motion.name,motion.alias,...motion.official.flatMap(id=>reference.get(id).names)])];
  if(kind==='abréviation')aliases.push(draft.input);
  return aliases;
}
function equipmentField(motion,draft,input) {
  const items = gearEvidence(motion.gearKeys,input).map(item=>({...item,evidence:item.mentioned?'explicite':'déduite'}));
  const selected = items.filter(item=>item.mentioned||draft.rich||motion.official.some(id=>{
    const row=reference.get(id).row;
    return (item.id&&row.equipment_id===item.id&&!row.equipment_optional)||
      raw.links.some(link=>link.exercise_id===id&&link.equipment_id===item.id);
  }));
  const ids = [...new Set(selected.map(item=>item.id).filter(Boolean))];
  const outside = selected.some(item=>item.id==null);
  if(selected.length===0)return signal(null,'inconnue',{physical:items});
  if(ids.length===1&&!outside)return signal(ids[0],selected.some(item=>item.mentioned)?'explicite':'déduite',{physical:items});
  return signal(null,selected.some(item=>item.mentioned)?'explicite':'déduite',{
    physical:items,limitation:ids.length>1?'plusieurs identifiants':outside?'matériel hors référentiel':'',
    partialValues:ids,
  });
}
const bodyTerms = {
  Upper:['épaule','coude','poignet','main','doigt','cervical','cou','menton','shoulder','wrist','elbow','arm','thumb'],
  Lower:['genou','mollet','cheville','pied','orteil','hanche','jambe','talon','hip','ankle','knee','leg','foot'],
  Back:['dos','lombaire','thoracique','colonne','thoracic','spinal','back'],
  Core:['abdos','abdominal','tronc','core','gainage'],
  'Full Body':['corps entier','full body'],
};
function fieldSide(input,motion) {
  if(motion.lateral==='M')return signal(null,'explicite',{limitation:'latéralité mixte',partialValues:[]});
  const pattern={U:/\b(?:unilatéral|unipodal|un seul|une seule|single|un bras|un genou|une jambe|un pied|un talon)\b/iu,
    B:/\b(?:bilatéral|les deux|pieds joints|simultanément|simultaneously|two-foot|ensemble)\b/iu,
    A:/\b(?:alternés?|alternating|tour à tour|puis l'autre|puis l’autre|je change|puis de l'autre)\b/iu};
  const value=side[motion.lateral];
  if(pattern[motion.lateral].test(input))return signal(value,'explicite');
  const definedInCatalogue=motion.official.some(id=>normalize(reference.get(id).row.movement_side)===value);
  const impliedByDescription={
    U:/\b(?:du dessus|du dessous|un côté|une hanche|un œil|une oreille|unilatéral|du pied libre)\b/iu,
    B:/\b(?:pieds écartés|deux mains|deux pieds|deux bras|bras en Y|bras en T|pieds espacés)\b/iu,
    A:/\b(?:puis je change|puis j’échange|puis à droite|gauche droite|l’un après l’autre|main puis)\b/iu,
  }[motion.lateral].test(input);
  return definedInCatalogue||impliedByDescription?signal(value,'déduite'):signal();
}
function timingField(motion,draft) {
  if(draft.metric)return signal(draft.metric,'explicite');
  const explicit=/\b(?:maintien|tiens|hold|immobile|isométrique|secondes)\b/iu.test(draft.input);
  if(explicit&&motion.effort==='isométrique') return signal('time','explicite');
  const unique=[...new Set(motion.official.flatMap(id=>reference.get(id).row.tracking_modes??[])
    .filter(value=>['reps','time','distance'].includes(value)))];
  if(unique.length===1) return signal(unique[0],'déduite');
  return signal();
}
function nearbyNames(motion) {
  const skip=new Set(['sur','dans','des','les','une','with','the','and','sans','avec','raise','maintien','stretch','band','debout','assis']);
  const terms=labels=>new Set(labels.flatMap(label=>normalize(label).split(' ')).filter(token=>token.length>3&&!skip.has(token))
    .map(token=>token.replace(/s$/,'')));
  const target=terms([motion.name,motion.alias]);
  return catalogueNames.map(row=>[row.id,[...terms(row.names)].filter(token=>target.has(token)).length])
    .filter(([,n])=>n>=2).sort((a,b)=>b[1]-a[1]||a[0].localeCompare(b[0])).slice(0,5).map(([id])=>id);
}

const pairs=[];
const plans=Object.fromEntries(categories.map(group=>{
  const pool=motions.filter(motion=>motion.group===group);
  const order=shuffle(pool);
  const extra=quotas[group]-2*pool.length;
  assert.ok(extra>=0&&extra<=pool.length);
  return [group,{pool,extras:new Map(order.slice(0,extra).map((motion,i)=>[motion.id,descriptorTypes[i%descriptorTypes.length]]))}];
}));
let cursor=0;
for(const group of categories){
  const {pool,extras}=plans[group];
  for(const motion of pool){
    const kinds=['titre exact','description libre',extras.get(motion.id)].filter(Boolean);
    const excluded=hardVariants.filter(([pattern])=>pattern.test(motion.name)).flatMap(([,ids])=>ids);
    assert.ok(excluded.every(id=>reference.has(id)));
    const nearby=nearbyNames(motion);
    for(const kind of kinds){
      const index=cursor++;
      const draft=draftOf(motion,kind,index);
      if(kind==='faute de frappe')assert.notEqual(normalize(draft.input),normalize(motion.name),motion.name);
      const input=previousCollision(draft.input,group);
      normalizedCases.add(normalize(input));
      const format=formats[(index+categories.indexOf(group))%formats.length];
      const id=(independent?'I-':'')+group.slice(0,3)+'-'+String(index+1).padStart(4,'0');
      const explicitCategory=draft.categoryExplicit||input.startsWith(categoryLabel[group]+' : ');
      const entry={id,input,group,category:group,format,variant:motion.id,area:motion.area,kind,
        difficulty:kind==='titre exact'&&motion.official.length?'facile':
          ['faute de frappe','négation valide','contexte parasite','description libre'].includes(kind)?'difficile':'intermédiaire',
        presence:motion.official.length?'référencé':'variante non référencée',equipment:motion.gearKeys};
      const acceptable=motion.official;
      const expected={id,fields:{
        name:signal(motion.name,['titre exact','titre anglais','faute de frappe','abréviation'].includes(kind)?'explicite':'déduite',
          {aliases:nameAliases(motion,draft,kind)}),
        categories:signal([group],explicitCategory?'explicite':'contexte'),
        body_region:signal(motion.region,bodyTerms[motion.region].some(value=>hasLabel(input,value))?'explicite':'déduite'),
        equipment_id:equipmentField(motion,draft,input),
        movement_side:fieldSide(input,motion),
        tracking_mode:timingField(motion,draft),
      }, effort:signal(motion.effort,draft.metric&&motion.effort==='isométrique'?'explicite':'déduite'),
      suggestions:{acceptable,incompatible:[...new Set(excluded)].filter(id=>!acceptable.includes(id)),nearby},
      ...(draft.negatedEquipment?{negatedEquipment:draft.negatedEquipment}:{})};
      pairs.push({entry,expected});
    }
  }
}

for(const [index,line] of cleanLines('ambigus.txt').entries()){
  const [family,input,region='',gearKey='',lateral='',mode='']=line.split('|').map(value=>value.trim());
  assert.ok(input&&!legacy.has(normalize(input))&&!normalizedCases.has(normalize(input)),input);
  normalizedCases.add(normalize(input));
  const id=(independent?'I-':'')+'AMB-'+String(index+1).padStart(3,'0');
  const prefix=/^(mobilité|cardio)\s*:/iu.exec(input)?.[1]?.toLowerCase();
  const namedCategory={mobilité:'MOBILITY',cardio:'CONDITIONING'}[prefix];
  const entry={id,input,group:'AMBIGU',category:categories[index%categories.length],
    format:formats[Math.floor(index/categories.length)%formats.length],
    variant:null,area:region||'non déterminée',kind:family,difficulty:'difficile',presence:'indéterminée',equipment:gearKey?[gearKey]:[]};
  const expected={id,fields:{
    name:signal(),categories:namedCategory?signal([namedCategory],'explicite'):signal(),
    body_region:region?signal(region,'explicite'):signal(),
    equipment_id:gearKey?equipmentField({gearKeys:[gearKey]},{rich:true},input):signal(),
    movement_side:lateral?signal(side[lateral],'explicite'):signal(),
    tracking_mode:mode?signal(mode,'explicite'):signal(),
  },effort:signal(),suggestions:{acceptable:[],incompatible:[],nearby:[]},requiresAbstention:true};
  pairs.push({entry,expected});
}

const mixed=shuffle(pairs);
assert.equal(mixed.length,independent?500:1000);
assert.equal(normalizedCases.size,mixed.length);
for(const [key,n] of Object.entries(quotas))assert.equal(mixed.filter(x=>x.entry.group===key).length,n);
writeLines('corpus.jsonl',mixed.map(pair=>pair.entry));
writeLines('attendus.jsonl',mixed.map(pair=>pair.expected));
writeJson('eligibilite.json',availability);
writeJson('figement.json',{
  seed, frozenAt:new Date().toISOString(), engineRevision:execFileSync('git',['rev-parse','HEAD'],{cwd:root,encoding:'utf8'}).trim(),
  cases:mixed.length, movementVariants:motions.length, historicalInputs:knownOld.length+baselineCases.length, volumes:quotas,
  catalogue:{project:'fjjhzzwupjhcasoyerym',sport:360,routine:42,equipment:53,equipmentUI:52,
    source:'lecture PostgreSQL DEV du 4 décembre 2026, transaction read only',missingFromUI:['E00']},
  hashes:Object.fromEntries(['corpus.jsonl','attendus.jsonl','eligibilite.json',...(independent?[]:['catalogue-dev.json.gz']),'mouvements.txt','ambigus.txt']
    .map(filename=>[filename,sha(path.join(dir,filename))])),
  engineFiles:sourceDigest(),
});
console.log(JSON.stringify({cases:mixed.length,motions:motions.length,legacy:knownOld.length,quotas,seed}));
