// Recognition of written movement only. The output carries no dose or coaching decision.
const terms = {
  foot:/\b(?:pieds?|foot|feet|avant pied|cheville)\b/,
  toe:/\b(?:orteils?|toes?)\b/,
  heel:/\b(?:talons?|heels?)\b/,
  knee:/\b(?:genoux?|knees?)\b/,
  fingers:/\b(?:doigts?|phalanges?|fingers?)\b/,
  elbow:/\b(?:coudes?|elbows?)\b/,
  forearm:/\b(?:avant bras|forearms?)\b/,
  hip:/\b(?:hanches?|bassin|hips?|pelvis)\b/,
  thigh:/\b(?:cuisses?|jambes?|thighs?|legs?)\b/,
  arm:/\b(?:bras|arms?)\b/,
  trunk:/\b(?:cotes|cage|buste|torse|tronc|thorax|poitrine)\b/,
  raise:/\b(?:decoll\w*|soulev\w*|lev(?:e|er|ee)|mont\w*|relev\w*|remont\w*|raise\w*)\b/,
  lower:/\b(?:redescend\w*|descend\w*|rabaisse\w*|abaisse\w*|lower\w*)\b/,
  bend:/\b(?:pli\w*|flechi\w*|flexion|bent|bend\w*)\b/,
  straight:/\b(?:tends?|tendu\w*|droite?|raide|verrouill\w*|straight)\b/,
  outward:/\b(?:vers l exterieur|sur le cote|lateralement|vers l epaule opposee|outward\w*)\b/,
  inward:/\b(?:vers l interieur|vers le nombril|vers le ventre|vers le milieu|inward\w*)\b/,
  opposite:/\b(?:opposee?s?|contralater\w*|opposite)\b/,
  sides:/\b(?:j echange|je change|puis l autre|puis j inverse|altern\w*|gauche puis|avant puis arriere)\b/,
  hold:/\b(?:maintien\w*|immo\w*|tiens?|bloqu\w*|j attends?|sans (?:aucun )?mouvement|reste\w*)\b/,
  compress:/\b(?:pouss\w*|appui\w*|press\w*|serr\w*|comprim\w*|ecras\w*)\b/,
  turn:/\b(?:tourn\w*|rotat\w*|pivot\w*|ouvr\w*|ouvre\w*|ouvre)\b/,
  circle:/\b(?:ronds?|cercles?|cercle complet|circumduction|circles?)\b/,
  back:/\b(?:derriere|vers l arriere|retir\w*|recul\w*|backwards?|backward)\b/,
  forward:/\b(?:devant|vers l avant|avance\w*|forward)\b/,
  slide:/\b(?:gliss\w*|couliss\w*|slides?)\b/,
  walk:/\b(?:march\w*|j avance|pas de cote|petits pas|walk\w*)\b/,
  jump:/\b(?:sauts?|saut\w*|bond\w*|jump\w*)\b/,
  floor:/\b(?:au sol|par terre|plancher|on the floor)\b/,
  wall:/\b(?:mur|wall)\b/,
};
const has = (text,...keys)=>keys.every(key=>terms[key].test(text));
const motion = (family,name,region,details={})=>({family,name,region,...details});
const seated = e=>e.positions.includes('seated');
const lying = e=>e.positions.some(p=>['lying','supine','prone','sideLying'].includes(p));
const onBack = e=>e.positions.includes('supine');
const band = e=>e.gear.mentioned.some(item=>item.id==='E05');
const knownGear = (e,id)=>e.gear.mentioned.some(item=>item.id===id);
const object = (e,label)=>e.gear.free.some(item=>item.label===label);

function footAndHand(t,e){
  if(has(t,'foot')&&/\b(?:alphabet|lettres(?: de l alphabet)?|abecedaire)\b/.test(t)&&/\b(?:dessin\w*|trace\w*|ecris|fais)\b/.test(t)){
    return motion('ankle-circumduction','Alphabet de cheville'+(seated(e)||/\bdans le vide\b/.test(t)?' en décharge':''),'Lower',{side:'unilateral'});
  }
  if(has(t,'toe')&&/\b(?:ramass\w*|attrap\w*|saisis|repli\w*|froiss\w*)\b/.test(t)){
    if(object(e,'billes'))return motion('toe-flexion','Ramassage de billes avec les orteils','Lower');
    if(object(e,'serviette'))return motion('toe-flexion','Froissement de serviette avec les orteils','Lower');
  }
  if(has(t,'toe','raise')&&/\bgros orteil\b/.test(t)&&/\b(?:reste\w* plaque|reste\w* colle|uniquement|seulement)\b/.test(t)){
    return motion('toe-extension',/\b(?:soulev\w*|lev\w*)\b.*\b(?:quatre petits|quatre autres)\b/.test(t)?
      'Extension des quatre petits orteils':'Extension isolée du gros orteil','Lower',{side:'unilateral'});
  }
  if(has(t,'toe')&&/\becart\w*\b/.test(t)&&/\b(?:eventail|tous les|ouvrir)\b/.test(t)){
    return motion('toe-abduction','Ouverture active des orteils','Lower');
  }
  if(has(t,'foot','turn')&&/\bplante (?:du pied|de mon pied)\b/.test(t)){
    if(has(t,'outward'))return motion('ankle-eversion','Éversion de cheville'+(band(e)?' contre élastique':''),'Lower');
    if(has(t,'inward'))return motion('ankle-inversion','Inversion de cheville'+(band(e)?' contre élastique':''),'Lower');
  }
  if(has(t,'foot')&&/\b(?:orteils?|avant pied)\b.*\b(?:vers (?:le|mon) tibia|en direction du tibia)\b/.test(t)){
    return motion('ankle-dorsiflexion','Dorsiflexion de cheville'+(band(e)?' contre élastique':object(e,'serviette')?' assistée à la serviette':''),'Lower');
  }
  if(has(t,'foot')&&/\b(?:pedale|pointe vers le bas|vers le bas dans la bande)\b/.test(t)&&!has(t,'walk')){
    return motion('ankle-plantarflexion','Flexion plantaire de cheville'+(band(e)?' contre élastique':''),'Lower');
  }
  if(has(t,'fingers','compress')&&object(e,'balle')&&/\b(?:paume|toute la main)\b/.test(t)){
    return motion('grip','Serrage de balle souple dans la paume','Upper');
  }
  if(has(t,'fingers')&&/\bpouce\b/.test(t)&&/\b(?:touche|contact)\b/.test(t)&&has(t,'sides')){
    return motion('thumb-opposition','Opposition séquentielle du pouce','Upper',{side:'alternating'});
  }
  if(has(t,'fingers')&&/\bphalange du milieu\b.*\b(?:bout du doigt|extremite)\b/.test(t)&&has(t,'bend')){
    return motion('finger-flexion','Flexion isolée de l’interphalangienne distale','Upper');
  }
  return null;
}

function articulation(t,e){
  if(has(t,'knee','slide','heel')&&
    /\b(?:(?:gliss\w*|couliss\w*) (?:un|le|mon) talon|talon (?:qui )?(?:gliss\w*|couliss\w*))\b/.test(t)&&!has(t,'hip')){
    return motion('knee-flexion',object(e,'sangle')?'Glissé du talon assisté par sangle':'Glissé de talon'+(onBack(e)?' sur le dos':''),'Lower');
  }
  if(has(t,'knee','straight')&&seated(e)&&has(t,'raise')&&/\b(?:pied|talon|lest)\b/.test(t)){
    return motion('knee-extension','Extension du genou assis'+(object(e,'lest de cheville')?' avec lest de cheville':''),'Lower',{side:'unilateral'});
  }
  if(has(t,'knee','compress')&&/\b(?:arriere du genou|sous le genou)\b/.test(t)&&object(e,'serviette')){
    return motion('knee-extension','Contraction du quadriceps sur serviette','Lower',{effort:'static'});
  }
  if(has(t,'knee','compress')&&/\bentre (?:les|mes|ses|deux) genoux\b/.test(t)&&
    (object(e,'ballon')||object(e,'ballon suisse')||object(e,'coussin'))){
    const name=object(e,'coussin')?'Pression des adducteurs sur coussin':
      'Adduction de hanche'+(lying(e)?' allongée':'')+' avec ballon';
    return motion('hip-adduction',name,'Lower',{side:'bilateral',effort:'static'});
  }
  if(has(t,'thigh','straight','raise','outward')&&e.positions.includes('standing')&&!has(t,'turn')){
    return motion('hip-abduction','Abduction de hanche debout'+(band(e)?' avec élastique':''),'Lower',{side:'unilateral'});
  }
  if(has(t,'elbow')&&band(e)&&(has(t,'forearm')||/\b(?:tire|ramene|pousse)\b/.test(t))&&
    /\b(?:fix\w*|colle\w*|plaque\w*|au corps|au flanc)\b/.test(t)){
    if(has(t,'outward'))return motion('shoulder-external-rotation','Rotation externe de l’épaule avec élastique','Upper',{side:'unilateral'});
    if(has(t,'inward'))return motion('shoulder-internal-rotation','Rotation interne élastique coude au corps','Upper',{side:'unilateral'});
  }
  if(has(t,'elbow')&&object(e,'marteau')&&/\bpaume\b/.test(t)){
    if(/\bvers le sol\b/.test(t))return motion('forearm-pronation','Pronation d’avant-bras avec marteau','Upper');
    if(/\bvers le plafond\b/.test(t))return motion('forearm-supination','Supination d’avant-bras avec marteau','Upper');
  }
  if(/\bmenton\b/.test(t)&&/\b(?:rentr\w*|recul\w*|double menton)\b/.test(t)&&!has(t,'raise')){
    return motion('cervical-retraction','Rétraction cervicale'+(has(t,'wall')?' debout au mur':onBack(e)?' couchée':''),'Upper');
  }
  if(has(t,'heel','raise')&&has(t,'knee','bend')&&seated(e)&&knownGear(e,'E03')){
    return motion('plantar-flexion','Montée de mollet assis avec haltère','Lower');
  }
  if(has(t,'heel','lower')&&knownGear(e,'E21')&&/\b(?:lent\w*|bord|au dessous)\b/.test(t)&&has(t,'knee')){
    return motion('plantar-flexion',has(t,'bend')?'Descente excentrique du soléaire genou plié':
      'Descente excentrique du mollet genou tendu','Lower',{side:'unilateral',effort:'eccentric'});
  }
  if(has(t,'heel','knee','forward','wall')&&/\b(?:recule|reviens|jusqu au contact|touche le mur)\b/.test(t)&&
    /\b(?:talon (?:reste )?au sol|sans (?:lever|decoller) le talon|talon pose)\b/.test(t)){
    return motion('ankle-dorsiflexion','Dorsiflexion du genou au mur','Lower',{side:'unilateral'});
  }
  return null;
}

function trunkMovement(t,e){
  if(/\b(?:arrondi\w*|dos rond)\b/.test(t)&&/\b(?:creus\w*|dos creux)\b/.test(t)){
    return motion('spinal-flexion-extension','Chat-vache','Back',{side:'bilateral',effort:'dynamic',reference:true});
  }
  if(e.positions.includes('quadruped')&&has(t,'arm','thigh','opposite')&&has(t,'straight')){
    if(has(t,'elbow','knee','bend')||/\b(?:ramene|rapproche).*coude.*genou\b/.test(t)){
      return motion('quadruped-contralateral','Bird dog coude genou sous le ventre','Core');
    }
    return motion('quadruped-contralateral','Bird Dog','Core',{side:has(t,'sides')?'alternating':null,effort:'dynamic',reference:true});
  }
  if(onBack(e)&&has(t,'arm','thigh','opposite','straight')&&/\b(?:lombaire|bas du dos|bassin)\b/.test(t)){
    return motion('supine-contralateral','Dead bug bras et jambe opposés','Core',{side:has(t,'sides')?'alternating':null,effort:'dynamic',reference:true});
  }
  if(onBack(e)&&has(t,'knee','raise','hip')&&/\b(?:enroul\w*|decolle\w* les fesses)\b/.test(t)&&
    !/\bsans (?:decoller|lever) (?:les|mes) fesses\b/.test(t)){
    return motion('trunk-flexion','Crunch inversé','Core',{effort:'dynamic',reference:true});
  }
  if(onBack(e)&&has(t,'elbow','knee','opposite','sides')&&/\b(?:rapproch\w*|ramen\w*|touche)\b/.test(t)){
    return motion('trunk-flexion-rotation','Crunch vélo','Core',{side:'alternating',effort:'dynamic',reference:true});
  }
  if(onBack(e)&&has(t,'trunk')&&/\b(?:decolle\w* (?:juste |seulement )?(?:les |mes )?epaules|rapproch\w* les cotes du bassin)\b/.test(t)){
    return motion('trunk-flexion',object(e,'ballon suisse')?'Crunch sur ballon suisse':'Crunch au sol','Core',
      {effort:'dynamic',reference:!object(e,'ballon suisse')});
  }
  if(onBack(e)&&has(t,'thigh','straight')&&/\b(?:sans toucher le sol|au dessus du sol)\b/.test(t)){
    if(/\b(?:crois\w*|l une au dessus de l autre)\b/.test(t))return motion('hip-scissors','Ciseaux horizontaux allongé','Core',{side:'alternating'});
    if(has(t,'raise','lower'))return motion('hip-scissors','Ciseaux verticaux allongé','Core',{side:'alternating'});
  }
  if(onBack(e)&&has(t,'hip')&&/\b(?:aplati\w* le bas du dos|lombaires? (?:colle\w*|plaque\w*)).*\b(?:sans (?:soulever|decoller)|fesses?)\b/.test(t)){
    return motion('pelvic-tilt','Rétroversion du bassin sur le dos','Back');
  }
  if(/\b(?:planche|corps (?:tout )?droit|corps aligne)\b/.test(t)&&has(t,'hold')&&
    /\b(?:orteils|pointes des pieds)\b/.test(t)&&!/\b(?:sur le cote|pivot\w*|avance|recul\w*)\b/.test(t)){
    if(has(t,'forearm')||/\bsur les coudes\b/.test(t)){
      const long=/\bcoudes? (?:loin )?devant les epaules\b/.test(t);
      return motion('plank',long?'Planche à levier long':'Planche sur les avant-bras','Core',
        {side:'bilateral',effort:'static',reference:true});
    }
    if(/\b(?:sur les mains|bras tendus)\b/.test(t)){
      return motion('plank','Planche haute','Core',{side:'bilateral',effort:'static',reference:true});
    }
  }
  if(has(t,'forearm','circle')&&object(e,'ballon suisse')&&has(t,'hip')){
    return motion('plank','Planche sur Swiss ball avec cercles','Core');
  }
  if(/\b(?:cage|thorax|haut du dos)\b/.test(t)&&/\b(?:ouvre|etends|extension)\b/.test(t)&&
    /\b(?:dossier|au dessus du dossier)\b/.test(t)&&seated(e)){
    const book=object(e,'livre');
    return motion('thoracic-extension','Extension thoracique assise'+(book?' avec livre':''),'Back',{reference:!book});
  }
  return null;
}

function locomotion(t,e){
  if(/\b(?:bras seuls|seulement les bras|uniquement les bras|pieds hors pedales|sans pedaler|repose pieds|jambes seules|seulement les jambes|sans tirer (?:sur )?la poignee)\b/.test(t)&&
    (knownGear(e,'E15')||knownGear(e,'E16')||knownGear(e,'E17')||knownGear(e,'E23')))return null;
  if(has(t,'walk')&&/\b(?:poids|halt[eè]re\w*|kettlebell\w*|charges?)\b/.test(t)&&
    /\b(?:chaque main|chaque cote|un dans chaque|les deux mains|une dans chaque)\b/.test(t)){
    const label=knownGear(e,'E03')?' avec haltères':knownGear(e,'E04')?' avec kettlebells':'';
    return motion('carry','Porté du fermier'+label,'Full Body',{side:'bilateral',reference:Boolean(label)});
  }
  if(has(t,'walk')&&/\b(?:poids|halt[eè]re\w*|charge)\b/.test(t)&&/\bun seul cote\b/.test(t)){
    return motion('carry','Porté valise unilatéral','Core',{side:'unilateral'});
  }
  if(has(t,'walk')&&!has(t,'jump')&&/\b(?:talons?|pointes?)\b/.test(t)&&/\b(?:seulement|sans reposer|ne touchent pas)\b/.test(t)){
    if(/\bsans reposer les talons\b/.test(t))return motion('walk','Marche sur pointes'+(knownGear(e,'E03')?' avec haltères':''),'Lower');
    if(/\b(?:seulement les talons|pointes ne touchent pas)\b/.test(t))return motion('walk','Marche sur les talons','Lower',{side:'alternating'});
  }
  if(has(t,'jump')&&/\b(?:inverse|change) les jambes\b/.test(t)&&/\bfente\b/.test(t)){
    return motion('lunge','Fentes sautées','Full Body',{side:'alternating',effort:'dynamic',reference:true});
  }
  if(has(t,'jump')&&/\b(?:ecarte|ecarter) (?:les |mes )?pieds\b/.test(t)&&has(t,'arm')&&/\bpieds joints\b/.test(t)){
    return motion('jump','Jumping jack','Full Body',{side:'bilateral',effort:'dynamic',reference:true});
  }
  if(has(t,'jump')&&knownGear(e,'E02')&&/\b(?:sous les pieds|par passage|tour de corde)\b/.test(t)){
    if(/\b(?:deux fois|deux tours)\b/.test(t))return motion('jump-rope','Doubles tours à la corde','Full Body',{side:'bilateral'});
    if(has(t,'sides'))return motion('jump-rope','Corde à sauter en pas alternés','Full Body',{side:'alternating'});
    if(/\bpieds joints\b/.test(t))return motion('jump-rope','Corde à sauter pieds joints','Full Body',{side:'bilateral'});
  }
  if(has(t,'jump')&&/\b(?:fesses?|talons?)\b/.test(t)&&/\b(?:trottine|sur place)\b/.test(t)&&has(t,'sides')){
    return motion('run','Talons-fesses','Full Body',{side:'alternating',reference:true});
  }
  if(knownGear(e,'E10')&&/\b(?:de l autre cote|vers l autre cote)\b/.test(t)){
    if(/\b(?:sans saut|sans phase de saut|un pied apres l autre)\b/.test(t))return motion('box-cross','Franchissement de box sans saut','Lower',{side:'alternating',reference:true});
    if(has(t,'jump'))return motion('box-cross','Saut par-dessus la box avec appui dessus','Lower');
  }
  if(knownGear(e,'E15')&&/\b(?:siege coulissant|tire la poignee|je rame)\b/.test(t)){
    return motion('row-erg','Rameur','Full Body',{reference:true});
  }
  if(/\bpedal\w*\b/.test(t)){
    if(knownGear(e,'E17'))return motion('bike','Air Bike','Full Body',{reference:true});
    if(knownGear(e,'E16'))return motion('bike','Vélo stationnaire','Full Body',{reference:true});
  }
  return null;
}

export function interpretRoutineMovement(evidence,structured) {
  if(evidence.uncertain||evidence.side.mixed||evidence.gear.conflicting)return null;
  const text=evidence.positive;
  const named=[footAndHand(text,evidence),articulation(text,evidence),trunkMovement(text,evidence),locomotion(text,evidence)]
    .filter(Boolean);
  if(named.length===1)return {...named[0],reliability:'deduced'};
  if(named.length>1){
    const certified=named.filter(candidate=>candidate.reference===true);
    if(certified.length===1&&structured?.result?.region===certified[0].region)return {...certified[0],reliability:'deduced'};
    return null;
  }
  const indexed=structured?.result;
  if(!indexed||indexed.score<8)return null;
  return {name:indexed.name,region:indexed.region,family:indexed.family.value,reliability:'deduced',structured:true};
}
