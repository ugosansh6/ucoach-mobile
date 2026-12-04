import {normalizeExerciseSearch} from '../utils/exerciseNames';

const spelling = {
  abdo:'abdos', crunsh:'crunch', planch:'planche', plance:'planche', montain:'mountain',
  elastik:'elastique', elast:'elastique', chevile:'cheville',
  thoracik:'thoracique', thorac:'thoracique', gn:'genou', pgn:'poignet',
  rott:'rotation', rot:'rotation', flx:'flexion', ext:'extension',
};
const functionWords = new Set(['sans','dans','vers','plus','moins','apres','alors','tous','puis','sous','corps','dos','fais','tiens','mets']);
export const languageText = value => normalizeExerciseSearch(value)
  .replace(/\b(\d+)\s*(secs?|secondes?|s|mins?|minutes?|reps?|m|km|metres?|kilometres?)\b/g,'$1 $2')
  .replace(/\b(jambe|bras|pied|main|genou|epaule|coude) ([gd])(?= |$)/g,(_,part,letter)=>
    part+' '+(letter==='g'?'gauche':'droite'))
  .replace(/\b[a-z]+\b/g,word=>spelling[word]??word);

const singular = word => word.length>3&&!functionWords.has(word) ? word.replace(/s$/,'') : word;
export const lexicalPhrase = text => languageText(text).split(' ').map(singular).join(' ');
const ignored = new Set(('a au aux avec c ce ces comme d dans de des du en et for i je j la le les l ma me mes mon of on par pendant pour puis que s sa sans se son sur the to un une vais vers y fais fait passe mouvement exercice repetitions repetition maintiens maintien distance repetition secondes seconde minutes minute chrono chronometre droite gauche reps').split(' '));
export const lexicalTerms = value => lexicalPhrase(value).split(' ').filter(token=>token&&!ignored.has(token)&&!/^[0-9]+$/.test(token));
export const hasWords = (text,part) => Boolean(part)&&(' '+text+' ').includes(' '+part+' ');
const hits = (dictionary,text) => Object.keys(dictionary).filter(key=>dictionary[key].test(text));

const positions = {
  standing:/\b(?:debout|standing)\b/, seated:/\b(?:assis|assise|seated|sitting)\b/,
  supine:/\b(?:sur le dos|supine|dos au sol)\b/, prone:/\b(?:sur le ventre|ventre au sol|a plat ventre|prone)\b/,
  sideLying:/\b(?:allong[eé]e? sur le cote|couchee? sur le cote|decubitus lateral|side lying)\b/,
  lying:/\b(?:allongee?|couchee?|lying|decubitus)\b/,
  kneeling:/\b(?:a genoux|un genou au sol|kneeling)\b/,
  quadruped:/\b(?:quatre pattes|quatre appuis|quadruped|mains et genoux)\b/,
};
export function movementPositions(text){
  const found=hits(positions,text);
  return found.filter(value=>value!=='lying'||!found.some(x=>['supine','prone','sideLying'].includes(x)))
    .sort((a,b)=>text.search(positions[a])-text.search(positions[b]));
}
export const opposedDirections = [
  [/\babduction\b/, /\badduction\b/],
  [/\b(?:rotation externe|external rotation|eversion)\b/, /\b(?:rotation interne|internal rotation|inversion)\b/],
  [/\b(?:dorsiflexion|flexion dorsale|vers (?:le|mon) tibia)\b/,
    /\b(?:flexion plantaire|plantarflexion|point\w* vers le bas)\b/],
  [/\b(?:pronation|paume vers le sol)\b/, /\b(?:supination|paume vers le plafond)\b/],
];
const categories = {
  MOBILITY:/\b(?:mobilite|mobility)\b/,CORE:/\b(?:abdos?|gainage|core(?! dump))\b/,
  PHYSIO:/\b(?:kine|physio|physiotherapie|reeducation)\b/,
  CONDITIONING:/\b(?:cardio|conditionn?ing|conditionnement)\b/,
};
const bodyAreas = {
  Back:/\b(?:lombaires?|thoracique|colonne|vertebr\w*|dorsal|spinal|lower trunk rotation|dos rond)\b/,
  Core:/\b(?:abdos?|abdomin\w*|obliques?|ventre|gainage|tronc|core(?! dump)|pallof|crunch|hollow|dead bug|bird dog)\b/,
  Lower:/\b(?:hanches?|jambes?|chevil\w*|genoux?|mollets?|talons?|pieds?|fess\w*|orteils?|achille|quadriceps|ischios?|adducteurs?|voute plantaire|hip|ankle|knee|leg|calf|feet|foot|hamstring|toe\w*)\b/,
  Upper:/\b(?:epaules?|coudes?|poignets?|bras|mains?|doigts?|pouces?|omoplates?|scapu\w*|coiffe|cervica\w*|cou|menton|man[du]\w*|machoire|pectoraux|pectoral|serratus|delto\w*|triceps|biceps|shoulder|wrist|elbow|arm|thumb|neck|jaw)\b/,
  'Full Body':/\b(?:corps entier|full body|burpee|battle rope|rameur|rowing erg|wall ball|skierg)\b/,
};
export function writtenRegion(text) {
  const relevant=text.replace(/\b(?:a genoux|un genou au sol|mains? (?:au|sur le) sol|paumes? au sol|entre (?:les|mes) genoux|sur les (?:avant bras|coudes)|dos au mur|sur le dos|a plat ventre|sur le ventre|une main sur|sur les mains)\b/g,' ');
  if(/\b(?:gainage|planche(?! d equilibre| proprioceptive)|dead bug|bird dog|crunch|hollow|abdos?|pallof)\b/.test(relevant))return 'Core';
  if(bodyAreas.Back.test(relevant)&&!/\b(?:gainage|abdominaux|core)\b/.test(relevant))return 'Back';
  if(bodyAreas['Full Body'].test(relevant))return 'Full Body';
  const areas=hits(bodyAreas,relevant);
  return areas.length===1?areas[0]:null;
}

export function writtenSide(text) {
  const effort=text.replace(/\b(?:avec|a) (?:les )?deux mains\b|\bun pied reste (?:pose |toujours )?au sol\b/g,' ');
  const phases=/\b(?:monte|montee|descente|redescends|redescente)\b.*\b(?:descends|descente|redescends|monte|montee)\b/.test(text);
  const two=/\b(?:bilater\w*|pieds joints|deux (?:bras|jambes|mains|pieds|talons)|simultanement|simultaneously|ensemble|en meme temps|two foot)\b/.test(effort);
  const alternates=/\b(?:altern\w*|tour a tour|(?:un|une|l un|l une|un pied|un bras) apres l autre|d un pied sur l autre|d un cote puis de l autre|gauche puis (?:de |a |la )?droite|droite puis (?:de |a |la )?gauche|puis j inverse|puis je change|je change de pied|avant de changer|tandis que l autre|puis l autre|et j alterne)\b/.test(effort);
  const one=/\b(?:unilater\w*|unipodal\w*|single (?:leg|arm|foot)|un seul|une seule|une jambe a la fois|un bras a la fois|un pied|un cote|un bras|une jambe|un talon|un coude)\b/.test(effort)||
    /\b(?:jambe|pied|bras|main|genou|coude|epaule) (?:gauche|droite|droit)\b/.test(effort);
  const specific=/\b(?:jambe|pied|bras|main|genou|coude|epaule) (?:gauche|droite|droit)\b/.test(effort)&&!alternates;
  const lateralSupport=/\b(?:sur un coude|sur le cote|de profil)\b/.test(effort)&&
    /\b(?:planche|genou du dessus|bassin (?:haut|decolle)|bassin et le garde haut)\b/.test(effort);
  const mixed=(two&&one&&phases)||(/\b(?:unilater\w*|un seul|une seule)\b/.test(text)&&two)||
    (/\bou\b/.test(text)&&[two,alternates,one].filter(Boolean).length>1);
  if(mixed)return {value:null,mixed:true,specific};
  return {value:alternates?'alternating':lateralSupport?'unilateral':two?'bilateral':one?'unilateral':null,mixed:false,specific};
}

function measure(text){
  const units=[
    /\b(?:reps?|repetitions?)\b/.test(text)&&'reps',
    /\b(?:chronometre|secondes?|secs?|minutes?|maintien|isometrique|isometric|hold|immobile)\b|\b\d+ (?:s|min)\b/.test(text)&&'time',
    /\b(?:distance|metres?|kilometres?)\b|\b\d+ (?:m|km)\b/.test(text)&&'distance',
  ].filter(Boolean);
  return units;
}

const gearAliases = {
  E00:['sans matériel','poids du corps','bodyweight','no equipment','bw'],
  E01:['tapis','mat','tapis de sol'], E02:['corde à sauter','jump rope'],
  E03:['haltère','dumbbell','db'], E04:['kettlebell','kb'],
  E05:['élastique','resistance band','elastic band','mini band','miniband','mini bande','band'],
  E06:['sangle trx','suspension trainer'],E07:['barre de traction','pull-up bar'],
  E08:['banc','bench'], E09:['medball','med ball','ballon lesté','ballon lourd','medicine ball'],
  E10:['box','caisse de saut'],E11:['step','plateforme de step'],E12:['foam roller','rouleau de massage'],
  E14:['barre olympique','barbell'],E15:['rower','rowing machine','erg row'],E16:['vélo fixe','vélo stationnaire','stationary bike','vélo'],
  E17:['assault bike','air bike','vélo à ventilateur'],E20:['chaise','chair','support stable'],
  E21:['marche','escalier','stair','stairs'],E22:['anneau','rings','gymnastic rings'],
  E23:['ski erg','simulateur de ski'],E24:['sled','traîneau'],E25:['sac de sable','sandbag'],
  E26:['battle rope','corde lourde'],E27:['tapis de course','tapis roulant','tapis réglé en montée','treadmill'],
  E28:['poulie','câble','cable machine'],E29:['gilet lesté','weighted vest'],
  E30:['slam ball'],E45:['roue abdominale','ab wheel'],E49:['mur','wall','cible verticale'],
  E51:['serviette de suspension'],E52:['ancrage haut'],
};
// Objects can qualify a variant without becoming a selectable equipment ID.
const objects = {
  'lest de cheville':/\b(?:lest(?:e|ee)? (?:de |a la |aux )?cheville|cheville leste|ankle weights?|lest fixe|talon leste|pied leste|poids (?:attache|fixe|accroche) (?:a la |a ma |autour de la )?cheville)\b/,
  'ballon suisse':/\b(?:swiss ball|gros ballon|ballon suisse|ballon de gym|physio ball)\b/,
  ballon:/\b(?:ballon(?! lest| lourd| suisse| de gym)|balloon)\b/,
  serviette:/\b(?:serviette(?! de suspension)|towel|tissu)\b/,
  bâton:/\b(?:batons?|dowel|manche a balai)\b/,
  coussin:/\b(?:coussins?|pillow|foam pad)\b/,
  'plateau proprioceptif':/\b(?:plateau (?:instable|proprioceptif|d equilibre)|wobble board|planche proprioceptive)\b/,
  balle:/\b(?:petite balle|balle souple|balle de tennis|une balle|tennis ball)\b/,
  marteau:/\b(?:marteau|hammer)\b/,
  billes:/\b(?:billes?|marbles?)\b/,
  'pince à linge':/\b(?:pince a linge|clothespin)\b/,
  table:/\b(?:sur (?:la|une) table|table slide)\b/,
  sangle:/\b(?:sangle(?! trx)|strap)\b/,
  'sac de frappe':/\b(?:sac (?:de frappe|lourd)|heavy bag)\b/,
  'encadrement de porte':/\b(?:chambranle|encadrement|montants de la porte|doorway|doorframe)\b/,
  bouteille:/\b(?:bouteilles?|water bottle)\b/,
  'sac à dos':/\b(?:sac a dos|backpack)\b/,
  livre:/\b(?:(?:un |le |du |des |avec )livres?|avec (?:un |des )?livres?|books?)\b/,
  coussinets:/\b(?:patins? glissants?|sliders?|disques? glissants?)\b/,
};
const negation=/\b(?:sans|without|pas(?: de| d| du)?|ni|no|jamais|aucune?)\s+(?:(?:aucune?|un|une|le|la|les|de|d|the|mes|mon|ce|cette)\s+)?$/;
function excludesMention(prefix){
  if(negation.test(prefix))return true;
  const list=prefix.match(/\b(?:sans|without|ni|pas de|pas d) (.{1,55} (?:et|ou|and|or) )$/)?.[1];
  return Boolean(list&&!/\b(?:avec|with|mais|mais avec|j|je|on|puis)\b/.test(list));
}
const gearCache=new WeakMap();
function equipmentIndex(rows){
  if(gearCache.has(rows))return gearCache.get(rows);
  const available=new Map(rows.map(row=>[row.id,row.name]));
  const keys=new Map(Object.entries(gearAliases).map(([id,names])=>[id,names.slice()]));
  for(const [id,name] of available){
    if(id==='E00')continue;
    keys.set(id,[...(keys.get(id)??[]), name,...(name??'').split(' / ')]);
  }
  const phrases=[...keys].filter(([id])=>id!=='E00').flatMap(([id,labels])=>
    [...new Set(labels.map(lexicalPhrase).filter(Boolean))].map(phrase=>({id,phrase})));
  phrases.sort((a,b)=>b.phrase.length-a.phrase.length);
  gearCache.set(rows,{available,phrases});
  return gearCache.get(rows);
}
function gearRole(text,start){
  const before=text.slice(Math.max(0,start-42),start);
  if(/\b(?:assistee? (?:par|au|avec)|aide|retenu|accompagne)\b/.test(before))return 'assistance';
  if(/\b(?:contre|resistance|lest|charge)\b/.test(before))return 'résistance';
  if(/\b(?:appui|support|posee?|contre le|contre un|sur)\b/.test(before))return 'support';
  if(/\b(?:instable|equilibre)\b/.test(before))return 'instabilité';
  if(/\b(?:guid[ea]\w*|sui[st]\w*)\b/.test(before))return 'guidage';
  return null;
}
function readGear(clauses,rows){
  const {available,phrases}=equipmentIndex(rows);
  const optional=clauses.some(text=>/\b(?:avec ou sans|with or without)\b/.test(text));
  const noGear=!optional&&clauses.some(text=>gearAliases.E00.some(label=>hasWords(text,languageText(label))));
  const positives=new Map(),negatives=new Set(),free=new Map();
  for(const clause of clauses){
    const words=lexicalPhrase(clause);
    const spans=[];
    for(const {id,phrase} of phrases){
      if(!hasWords(words,phrase))continue;
      let start=0;
      const padded=' '+words+' ';
      const needle=' '+phrase+' ';
      while((start=padded.indexOf(needle,start))>=0){
        const index=start++;
        const end=index+phrase.length;
        if(spans.some(([a,b])=>index>=a&&end<=b))continue;
        // A step-up names a movement. A march in "je marche" names an action.
        if(id==='E11'&&phrase==='step'&&/\bstep (?:up|down|over|jack)\b/.test(words))continue;
        if(id==='E21'&&phrase==='marche'&&/\b(?:je|on) marche\b/.test(words)&&!/(?:sur|une|la|de) marche\b/.test(words))continue;
        spans.push([index,end]);
        const before=words.slice(0,index);
        if(excludesMention(before))negatives.add(id);
        else if(!positives.has(id))positives.set(id,gearRole(words,index));
      }
    }
    for(const [label,pattern] of Object.entries(objects)){
      const match=pattern.exec(clause);
      if(!match||excludesMention(clause.slice(0,match.index)))continue;
      if(label==='ballon'&&/\b(?:ballon suisse|gros ballon|medball)\b/.test(clause))continue;
      free.set(label,gearRole(clause,match.index));
    }
  }
  if(noGear)for(const id of available.keys())if(id!=='E00')negatives.add(id);
  const conflicting=noGear&&positives.size>0||[...positives.keys()].some(id=>negatives.has(id));
  const mentioned=[...positives].filter(([id])=>!negatives.has(id)).map(([id,role])=>({id,role}));
  const known=mentioned.filter(item=>available.has(item.id));
  const selectable=optional||conflicting?[]:noGear&&available.has('E00')?['E00']:known.map(item=>item.id);
  const unmatchedAccessory=clauses.some(clause=>{
    const tail=clause.match(/\bavec (?:un |une |des |mon |ma |mes )(.{2,55})$/)?.[1];
    if(!tail||/^(?:genou|jambe|pied|bras|coude|prise|main|mouvement|rotation|flexion|extension|maintien)\b/.test(tail))return false;
    return !phrases.some(({phrase})=>hasWords(lexicalPhrase(tail),phrase))&&!Object.values(objects).some(pattern=>pattern.test(tail));
  });
  return {selectable,mentioned,negatives,free:[...free].map(([label,role])=>({label,role})),
    noGear,optional,conflicting,unsupported:mentioned.some(item=>!available.has(item.id)),unmatchedAccessory};
}

const rejectedAssertion=/^(?:(?:surtout |mais |non )?pas (?:le|la|les|un|une)|ni |no (?!equipment)|(?:je )?ne (?:fais|veux|mets) (?:plus|pas)|plus de )\b/;
const doubt=/\b(?:je ne sais (?:plus|pas)|je sais pas|j ai oublie|je ne me rappelle|je me rappelle plus|je ne vois pas la difference|a verifier|faut que je verifie|je verifie|note contradictoire|j ai melange|impossible de redire|je voulais noter les deux|j ai mis les deux noms|peut etre les deux|je change d avis|je cherche le nom de l exo de remplacement|exercice de remplacement|autre exercice|c est pour retrouver|ou au contraire)\b/;
const modeConflict=/\b(?:flexion|extension)\b.*\bou\b.*\b(?:flexion|extension)\b/;
export function readRoutineLanguage(original,equipment) {
  const clauses=original.split(/[.!?;…\n]+|\b(?:mais|but)\b/iu).map(languageText).filter(Boolean);
  const language=clauses.join(' ');
  const positiveClauses=clauses.filter(clause=>!rejectedAssertion.test(clause));
  const positive=positiveClauses.join(' ');
  const hasRejectedMovement=clauses.length!==positiveClauses.length;
  const positions=movementPositions(positive.replace(/\b(?:pas|non|not|sans) (?:debout|assis|assise|standing|seated|a genoux)\b/g,' '));
  const classEvidence=hits(categories,positive);
  const gear=readGear(positiveClauses,equipment);
  const units=measure(positive);
  const side=writtenSide(positive);
  const contradicted=/\bou\b/.test(positive)&&(
    opposedDirections.some(([a,b])=>a.test(positive)&&b.test(positive))||positions.length>1||classEvidence.length>1||modeConflict.test(positive)
  );
  const uncertain=hasRejectedMovement||doubt.test(positive)||contradicted;
  const classConflict=classEvidence.includes('PHYSIO')&&classEvidence.length>1||classEvidence.length>1&&/\bou\b/.test(positive);
  const ambiguousSide=contradicted||/\b(?:impossible de redire|peut etre les deux|je change d avis|les deux noms|je voulais noter les deux)\b/.test(positive);
  return {language,positive,clauses:positiveClauses,positions,gear,side:ambiguousSide?{...side,value:null}:side,units,
    region:positive?writtenRegion(classConflict?positive.replace(/\b(?:gainage|abdos?|core)\b/g,' '):positive):null,
    categories:classConflict?[]:classEvidence,
    uncertain,contradicted,needsOriginal:side.mixed||side.specific||gear.free.length>0||
      gear.mentioned.length>1||gear.unmatchedAccessory};
}
