// Linguistic concepts carry evidence, not catalogue identities or prescriptions.
// Context and negation are resolved before composing a movement hypothesis.
const actionWords={
  extend:/\b(?:exten(?:sion|[ds]\w*)|tend(?:s|u\w*|re|ant)?|depli\w*|redress\w*|allong\w*|straighten\w*|extend\w*)\b/g,
  flex:/\b(?:fl[ée]ch\w*|flexion|pli(?:e\w*|ant)|repli\w*|courb\w*|bend\w*|curl\w*)\b/g,
  abduction:/\b(?:abduc\w*|ecart\w*|eloign\w*|ouvr\w*|ouvre\w*|spread\w*)\b/g,
  adduction:/\b(?:adduc\w*|rapproch\w*|resserr\w*|serr\w*|squeez\w*)\b/g,
  rotate:/\b(?:rotat\w*|tourn\w*|pivot\w*|retourn\w*)\b/g,
  retract:/\b(?:retract\w*|recule\w*|rentre\w*|tir\w* en arriere|pull\w* back)\b/g,
  protrude:/\b(?:protract\w*|avanc\w*|pouss\w* en avant|reach\w* forward)\b/g,
  elevate:/\b(?:elev\w*|soulev\w*|hausse\w*|decoll\w*|leve\w*|m(?:onte|onter)|rais\w*)\b/g,
  depress:/\b(?:abaisse\w*|descend\w*|redescend\w*|lower\w*)\b/g,
  maintain:/\b(?:maintien\w*|tiens?|soutiens?|immobile|maintenant la position|reste en place|hold\w*|keep\w* still)\b/g,
  glide:/\b(?:gliss\w*|couliss\w*|slide\w*)\b/g,
  grasp:/\b(?:saisi\w*|agripp\w*|attrap\w*|pinc\w*|press\w*|grip\w*|grasp\w*)\b/g,
};
const segments={
  toes:/\b(?:orteils?|toes?|hallux)\b/g,
  fingers:/\b(?:doigts?|phalanges?|fingers?|pouces?|thumbs?|index|auriculaire)\b/g,
  wrist:/\b(?:poignets?|wrists?)\b/g,
  forearm:/\b(?:avant bras|forearms?|paumes?)\b/g,
  elbow:/\b(?:coudes?|elbows?)\b/g,
  shoulder:/\b(?:epaules?|shoulders?|bras|arms?)\b/g,
  scapula:/\b(?:omoplates?|scapul\w*|shoulder blades?)\b/g,
  neck:/\b(?:cervic\w*|cou|menton|neck|chin|tete)\b/g,
  thorax:/\b(?:thorac\w*|cage thoracique|haut du dos|thorax|cotes|sternum)\b/g,
  trunk:/\b(?:tronc|buste|colonne|dos|spine|lumbar|lombair\w*)\b/g,
  pelvis:/\b(?:bassin|pubis|pelv\w*)\b/g,
  hip:/\b(?:hanches?|cuisses?|hips?|thighs?)\b/g,
  knee:/\b(?:genou[x]?|knees?)\b/g,
  leg:/\b(?:jambes?|legs?)\b/g,
  heel:/\b(?:talons?|heels?|mollets?|calf|calves)\b/g,
  ankle:/\b(?:chevilles?|ankles?|tibia[sx]?|pieds?|feet|foot|plante)\b/g,
};
const anatomical={
  toes:['des orteils','Lower'], fingers:['des doigts','Upper'], wrist:['du poignet','Upper'],
  forearm:['de l’avant-bras','Upper'], elbow:['du coude','Upper'],shoulder:['de l’épaule','Upper'],
  scapula:['des omoplates','Upper'], neck:['cervicale','Upper'],thorax:['thoracique','Back'],
  trunk:['du tronc','Back'],pelvis:['du bassin','Back'],hip:['de hanche','Lower'],
  knee:['du genou','Lower'],leg:['de la jambe','Lower'],heel:['du mollet','Lower'],ankle:['de cheville','Lower'],
};
const directions={
  external:/\b(?:vers l exterieur|vers dehors|external|externe|outward\w*)\b/g,
  internal:/\b(?:vers l interieur|vers le milieu|vers le nombril|vers le ventre|internal|interne|inward\w*)\b/g,
  away:/\b(?:sur le cote|lateralement|vers le cote|sideways|de cote|lateral\w*)\b/g,
  towards:/\b(?:vers (?:le milieu|l autre jambe|l autre pied|la ligne mediane)|towards? the midline)\b/g,
  back:/\b(?:derriere|vers l arriere|backwards?|backward|behind)\b/g,
  forward:/\b(?:devant|vers l avant|forward)\b/g,
  up:/\b(?:vers le (?:haut|plafond|ciel|tibia)|upward\w*|toward the ceiling)\b/g,
  down:/\b(?:vers le (?:sol|bas)|downward\w*|toward the floor)\b/g,
};
const qualifiers={
  static:/\b(?:statique|static|immobile|isometrique|isometric|sans bouger|sans mouvement)\b/,
  eccentric:/\b(?:excentrique|eccentric|je freine|ralent\w* la descente|descen\w* lent\w*)\b/,
  concentric:/\b(?:concentrique|concentric)\b/,
  assistance:/\b(?:aide|aider|assiste\w*|assist\w*|me soutiens|me retiens|guide\w*|accompagn\w*|pour m equilibrer)\b/,
  resistance:/\b(?:resistance|resist\w*|contre (?:la|l|le) (?:bande|elastique|traction|poids)|lest\w*)\b/,
};
const supports=/\b(?:mains?|paumes?|avant bras|coudes?|genoux?|pieds?|orteils?|talons?) (?:rest\w* |sont |est |bien )?(?:pose\w*|plaque\w*|colle\w*|fix\w*|cale\w*|au sol|en appui|contre le mur)\b/g;
const negatedPrefix=/\b(?:sans|without|ne pas|pas de|evit\w*|jamais) (?:(?:un |une |de |la |le |les )?)(?:\w+ ){0,2}$/;
const fixedPrefix=/\b(?:immobilis\w*|stabili\w*|en appui sur|main sur|caler|garde|fixe\w*|pose\w*|bloqu\w*) (?:un |une |mon |ma |mes |la |le |les )?$/;
const keys = Object.keys;
const feature = (value=null,source='unknown')=>({value,source});

function mentions(dictionary,text,clause){
  return Object.entries(dictionary).flatMap(([concept,regex])=>[...text.matchAll(regex)].map(match=>({
    concept,clause,index:match.index,end:match.index+match[0].length,text:match[0],
    negative:negatedPrefix.test(text.slice(Math.max(0,match.index-28),match.index)),
  })));
}
function parts(evidence){
  const clauses=evidence.clauses??[evidence.positive];
  return clauses.map((text,index)=>{
    const supportsHere=[...text.matchAll(supports)];
    const segment=mentions(segments,text,index).filter(item=>!item.negative).map(item=>({
      ...item,support:supportsHere.some(match=>item.index>=match.index&&item.index<match.index+match[0].length)||
        fixedPrefix.test(text.slice(Math.max(0,item.index-25),item.index)),
    }));
    return {text,actions:mentions(actionWords,text,index).filter(item=>!item.negative),
      directions:mentions(directions,text,index).filter(item=>!item.negative),segment,
      supports:supportsHere.map(match=>match[0])};
  });
}
function closest(action, terms) {
  function distance(item){
    return item.index>=action.end?item.index-action.end:action.index-item.end+7;
  }
  return terms.filter(item=>!item.support&&distance(item)<=28).sort((a,b)=>distance(a)-distance(b))[0];
}
function conceptScore(action,part){
  const text=part.text;
  const target=closest(action,part.segment);
  const direction=closest(action,part.directions)?.concept;
  if(!target)return null;
  if(target.end<=action.index&&action.index-target.end<3&&
    /(?:ecarte[es]*|allonge[es]*|tendu[es]*|plie[es]*)$/.test(action.text))return null;
  let joint=target.concept, move=action.concept, specificity=2;
  const contains=(pattern)=>pattern.test(text);

  if(move==='extend'||move==='flex'){
    if(joint==='leg'&&contains(/\b(?:assis|seated|talon|pied|genou)\b/)&&contains(/\b(?:depli\w*|tend\w*|redress\w*|plie\w*|straighten\w*)\b/)){
      if(!contains(/\b(?:leve|soulev\w*) (?:la|une|ma) jambe\b/)){
        joint='knee';specificity=3;
      }
    }
    if(joint==='forearm'&&contains(/\b(?:coude|elbow)\b/)&&!contains(/\bpaume\b/)){joint='elbow';specificity=3;}
    if(joint==='hip'&&direction==='back'){move='extend';specificity=3;}
    if(['leg','ankle','heel','shoulder','scapula'].includes(joint)&&specificity<3)return null;
  } else if(move==='rotate'){
    if(['shoulder','forearm','elbow'].includes(joint)&&contains(/\b(?:paume|palm)\b.*\b(?:vers le (?:sol|plafond)|vers le haut|face (?:au sol|au plafond))\b/)){
      joint='forearm';
      move=contains(/\b(?:vers le sol|face au sol)\b/)?'pronation':'supination';
      specificity=4;
    }else if(['hip','shoulder','forearm','elbow'].includes(joint)&&['external','internal'].includes(direction)){
      if(['forearm','elbow'].includes(joint)&&!contains(/\b(?:coude au corps|coude colle|coude comme axe|epaule)\b/))return null;
      joint=joint==='hip'?'hip':'shoulder';
      move='rotate-'+direction;specificity=4;
    }else if(['neck','thorax','trunk','pelvis'].includes(joint)){specificity=3;}
    else return null;
  } else if(move==='abduction'||move==='adduction'){
    if(joint==='scapula'){move=move==='abduction'?'protrude':'retract';specificity=4;}
    else if(joint==='knee'&&contains(/\b(?:ballon|coussin|oreiller|entre les genoux)\b/)&&move==='adduction'){
      joint='hip';specificity=4;
    }else if(joint==='leg'&&['away','towards','external','internal'].includes(direction)){
      joint='hip';specificity=4;
    }else if(!['hip','shoulder','toes','fingers'].includes(joint))return null;
    else if(['away','towards','external','internal'].includes(direction)||contains(/\b(?:abduction|adduction|en eventail)\b/))specificity=4;
    else return null;
  } else if(move==='retract'||move==='protrude'){
    if(!['neck','scapula','pelvis'].includes(joint))return null;
    if(joint==='neck'&&contains(/\b(?:menton|chin)\b/)&&move==='retract')specificity=4;
    else if(joint==='scapula')specificity=4;
    else return null;
  } else if(move==='elevate'||move==='depress'){
    if(joint==='heel'&&contains(/\b(?:pointe[s]?|talon[s]?|heel)\b/)){move='calf-raise';specificity=3;}
    else if(joint==='scapula'){specificity=4;}
    else if(joint==='shoulder'&&['away','external','up','forward'].includes(direction)){
      move=direction==='away'||direction==='external'?'abduction':'elevate';specificity=3;
    }else return null;
  } else if(move==='glide'){
    if(joint==='heel'&&contains(/\b(?:genou|fesse[s]?|knee|heel slide)\b/)){move='heel-slide';specificity=4;}
    else return null;
  } else if(move==='grasp'){
    if(joint==='fingers'&&contains(/\b(?:balle|ball|pince|pinch|phalange)\b/)){specificity=3;}
    else return null;
  } else return null;

  if(contains(/\b(?:pousse|poing|ferme|arrondis|serre)\b/)&&joint==='trunk'&&move==='flex'&&
    !contains(/\b(?:colonne|lombaire|buste|tronc)\b/))return null;
  // A posture qualifier strengthens the relation only where it resolves an actual ambiguity.
  const direct=target.index>=action.end?1:0;
  const explicit=/\b(?:extension|flexion|abduction|adduction|rotation|pronation|supination|retraction|protraction)\b/.test(action.text);
  const score=specificity*2+direct+(explicit?1:0);
  return {joint,move,direction:direction??null,score,explicit,
    span:{clause:action.clause,action:action.text,segment:target.text}};
}

function ankleRelations(part){
  const {text,segment}=part;
  const foot=segment.some(s=>['ankle','toes','heel'].includes(s.concept)&&!s.support);
  if(!foot)return [];
  const dorsal=/\b(?:dorsiflexion|flexion dorsale|orteils? (?:vers|en direction du) (?:le |mon )?tibia|(?:remont\w*|ramen\w*|tir\w*) (?:le |mon |l avant )?pied (?:vers moi|vers le tibia))\b/.test(text);
  const plantar=/\b(?:plantarflexion|flexion plantaire|poin[tç]\w* (?:les orteils? )?vers le bas|plante vers le bas|comme (?:sur |pour )?une pedale)\b/.test(text);
  const inversion=/\b(?:inversion|plante.*vers l interieur|sole.*inward)\b/.test(text);
  const eversion=/\b(?:eversion|plante.*vers l exterieur|sole.*outward)\b/.test(text);
  return Object.entries({dorsal,plantar,inversion,eversion}).filter(([,found])=>found).map(([move])=>
    ({joint:'ankle',move,direction:move,score:9,explicit:false,span:{clause:segment[0].clause,action:move,segment:'cheville'}}));
}
const actionNames={
  extend:'Extension',flex:'Flexion',abduction:'Abduction',adduction:'Adduction',rotate:'Rotation',
  'rotate-external':'Rotation externe','rotate-internal':'Rotation interne',
  retract:'Rétraction',protrude:'Protraction',elevate:'Élévation',depress:'Abaissement',
  pronation:'Pronation',supination:'Supination',grasp:'Préhension',dorsal:'Dorsiflexion',
  plantar:'Flexion plantaire',inversion:'Inversion',eversion:'Éversion',
};
const positionLabels={standing:'debout',seated:'assis',supine:'sur le dos',prone:'sur le ventre',
  sideLying:'allongé sur le côté',kneeling:'à genoux',quadruped:'à quatre pattes',lying:'allongé'};
const equipmentNames={E03:'haltère',E04:'kettlebell',E05:'élastique',E08:'banc',E12:'rouleau',E21:'marche',E28:'poulie',E45:'roue abdominale'};
function functionalName(candidate,evidence,modal,material,modifiers){
  const {joint,move}=candidate;
  const base=move==='calf-raise'?'Élévation du talon':move==='heel-slide'?'Glissé du talon':
    actionNames[move]+' '+anatomical[joint][0];
  const position=evidence.positions.length===1?positionLabels[evidence.positions[0]]:null;
  const withPosition=joint==='neck'&&move==='retract'&&position==='sur le dos'?base+' couchée':
    position&&(joint!=='toes'||position==='seated')?base+' '+position:base;
  const mode=modal==='eccentric'?' en descente excentrique':modal==='concentric'?' en phase concentrique':'';
  if(material==='sangle'&&move==='heel-slide'&&/\b(?:tire|tient|tiens) (?:la|une) sangle\b/.test(evidence.positive)){
    return withPosition+' assisté par sangle';
  }
  if(material==='serviette'&&joint==='neck'&&move==='rotate'&&modifiers.assistance)
    return withPosition+' assistée à la serviette';
  if(material==='élastique'&&['rotate-internal','rotate-external','dorsal','plantar'].includes(move)&&modifiers.resistance)
    return withPosition+mode+' contre élastique';
  return withPosition+mode+(material?' avec '+material:'');
}
function materialQualifier(evidence,modifiers){
  const accessories=evidence.gear.free.map(item=>item.label);
  const active=evidence.gear.mentioned.filter(item=>equipmentNames[item.id]);
  if(accessories.length===1&&!active.length)return accessories[0];
  if(!accessories.length&&active.length===1&&(
    ['E03','E04','E05','E12','E28','E45'].includes(active[0].id)||
    modifiers.assistance||active[0].role==='résistance'||active[0].role==='instabilité'
  ))return equipmentNames[active[0].id];
  return null;
}

function sourceFeature(candidate,evidence){
  const {joint,move,direction,span}=candidate;
  const main=span?feature(span.action,candidate.explicit?'explicit':'deduced'):feature();
  return {action:main,joint:feature(joint,'deduced'),segment:feature(span.segment,'explicit'),
    family:feature(joint+'-'+move,'deduced'),direction:feature(direction,direction?'explicit':'unknown'),
    side:feature(evidence.side.mixed?'mixed':evidence.side.value,evidence.side.value||evidence.side.mixed?'explicit':'unknown')};
}

export function structuredMovement(evidence) {
  const syntax=parts(evidence);
  const isMatch=(regex)=>regex.test(evidence.positive);
  const modifiers=Object.fromEntries(keys(qualifiers).map(key=>[key,isMatch(qualifiers[key])]));
  const modal=modifiers.eccentric?'eccentric':modifiers.concentric?'concentric':modifiers.static?'static':null;
  const material=materialQualifier(evidence,modifiers);
  const ranked=evidence.uncertain||evidence.gear.conflicting||evidence.side.mixed?[]:
    syntax.flatMap(part=>[...part.actions.map(action=>conceptScore(action,part)).filter(Boolean),...ankleRelations(part)])
    .filter(candidate=>candidate.score>=7)
    .sort((a,b)=>b.score-a.score);
  const alternatives=[...new Map(ranked.slice().reverse().map(x=>[x.joint+'-'+x.move,x])).values()]
    .sort((a,b)=>b.score-a.score).slice(0,5);
  const best=alternatives[0];
  const rival=alternatives[1];
  const relatedSequence=alternatives.some(x=>x.joint===best?.joint&&(
    ['extend','flex'].includes(x.move)&&['extend','flex'].includes(best.move)&&x.move!==best.move
  ));
  const selected=best&&!relatedSequence&&(!rival||best.score>=rival.score+2)?best:null;
  const transition=evidence.positions.length>1&&!evidence.uncertain&&
    /\b(?:puis|jusqu|vers la position)\b/.test(evidence.positive);
  const start=evidence.positions.length===1||transition?evidence.positions[0]:null;
  const preciseSide=evidence.side.specific?
    evidence.positive.match(/\b(jambe|bras|main|pied|genou|epaule|coude) (gauche|droite?|droit)\b/)?.[0]:null;
  const common={
    startPosition:feature(start,start?'explicit':'unknown'),
    endPosition:feature(transition?evidence.positions.at(-1):null,transition?'deduced':'unknown'),
    supports:syntax.flatMap(part=>part.supports).map(value=>feature(value,'explicit')),
    equipment:evidence.gear.mentioned.map(item=>({...item,source:'explicit'})),
    accessories:evidence.gear.free.map(item=>({...item,source:'explicit'})),
    preciseSide:feature(preciseSide,preciseSide?'explicit':'unknown'),
    resistance:feature(modifiers.resistance||null,modifiers.resistance?'explicit':'unknown'),
    assistance:feature(modifiers.assistance||null,modifiers.assistance?'explicit':'unknown'),
    effort:feature(modal,modal?'explicit':'unknown'),
    mode:feature(evidence.units.length===1?evidence.units[0]:null,evidence.units.length===1?'explicit':'unknown'),
    exclusions:[...evidence.gear.negatives],
    contradictory:evidence.contradicted,
  };
  return {
    result:selected?{...sourceFeature(selected,evidence),...common,
      name:functionalName(selected,evidence,modal,material,modifiers),region:anatomical[selected.joint][1],score:selected.score}:null,
    partial:common,
    alternatives:alternatives.map(x=>({...sourceFeature(x,evidence),weight:x.score})),
  };
}
