#!/usr/bin/env python3
"""Reconcile the approved V2.3 dossier without applying it to a database."""

import argparse
import csv
import hashlib
import json
import re
import subprocess
from collections import Counter, defaultdict
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
SQL_DIR = ROOT / 'supabase/qualification'
MEDIA_DIR = ROOT / 'src/constants'
MEDIA_REVISION = '2786aefa4b36a08faeca8114e0d1eb0af3ef6732'
APPROVED_REVISION = '47f1f3319213febcc62c20adca28465d91a59816'
BASELINE = 'a805217039394c1ddd5bd6e80da4fee41a814748'
NEW_POSES = {30, 36, 56, 60}
SCORE_COLUMNS = (
    'technical_complexity', 'fatigue_score', 'cardio_score', 'joint_impact',
    'stability_requirement', 'mobility_requirement', 'transition_cost', 'selection_weight',
)
ENVIRONMENTS = {'H': 'HOME', 'B': 'BOX', 'G': 'GYM', 'O': 'OUTDOOR'}
PATTERNS = {
    12: ('P17', 'Ankle Dorsiflexion', 'Relèvement actif de l’avant-pied vers le tibia'),
    93: ('P18', 'Grip Isometric', 'Maintien en préhension sans mouvement articulaire prescrit'),
    100: ('P19', 'Scapular Elevation', 'Élévation active de la ceinture scapulaire'),
}
SPORT_NUMBERS = (
    1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 16, 17, 18, 19, 20, 21, 22, 23, 24,
    25, 26, 27, 28, 29, 30, 31, 32, 33, 34, 35, 36, 41, 42, 54, 55, 56, 57, 58, 60,
    61, 63, 64, 65, 66, 67, 69, 70, 73, 75, 76, 77, 79, 80, 81, 84, 85, 86, 87, 88,
    89, 90, 91, 92, 93, 96, 97, 98, 99, 100, 101, 102, 104, 105, 106, 107, 108, 109,
    110, 111, 112,
)
ROUTINE_IDS = {
    38: 'RTN_COBRA_STRETCH', 45: 'RTN_STANDING_HAMSTRING_STRETCH',
    47: 'RTN_THORACIC_EXTENSIONS', 52: 'RTN_NINETY_NINETY_HIP_STRETCH',
    103: 'RTN_FOAM_ROLLING_UPPER_BACK',
}
EXERCISE_IDS = {number: f'EX{index}' for index, number in enumerate(SPORT_NUMBERS, 601)} | ROUTINE_IDS

# These are declarations in the existing inventory and options engine. No
# declaration is inferred from old equipment or added to a user's inventory.
# A capability such as a low pulley stays separate from a machine's bare ID.
ALL_LOCATIONS = 'HOME OUTDOOR GARAGE GYM_BOX'
INDOOR = 'HOME GARAGE GYM_BOX'
EQUIPMENT = {
    'E53': ('Machine à assistance', 'Machine', INDOOR, 'Contrepoids pour tractions, dips ou les deux selon la machine.'),
    'E54': ('Trap Bar', 'Poids libre', INDOOR, 'Barre hexagonale compatible avec les disques disponibles.'),
    'E55': ('Pivot Landmine', 'Support', INDOOR, 'Pivot fixé pour une barre compatible.'),
    'E56': ('GHD', 'Machine', INDOOR, 'Appareil glute-ham avec maintien des pieds.'),
    'E57': ('Barre EZ à charge fixe', 'Poids libre', INDOOR, 'Barre coudée préchargée.'),
    'E58': ('Pupitre à biceps', 'Support', INDOOR, 'Pupitre stable compatible avec la barre choisie.'),
    'E62': ('Stair Climber', 'Cardio', INDOOR, 'Machine à marches continues.'),
    'E63': ('Vélo elliptique', 'Cardio', INDOOR, 'Appareil elliptique.'),
    'E64': ('Ancrage bas pour élastique', 'Support', ALL_LOCATIONS, 'Fixation résistante proche du sol.'),
    'E65': ('Mur d’appui stable', 'Support', ALL_LOCATIONS, 'Surface résistante utilisable comme appui du corps.'),
    'E66': ('Disques compatibles', 'Poids libre', INDOOR, 'Disques compatibles avec la barre utilisée et la hauteur de départ requise.'),
    'E67': ('Leg Curl assis', 'Machine', 'GARAGE GYM_BOX', 'Machine assise avec maintien des cuisses et rouleau derrière le bas du mollet.'),
    'E69': ('Barre basse sécurisée', 'Support', ALL_LOCATIONS, 'Barre basse fixe ou barre immobilisée sur un rack prévu à cet effet.'),
    'E70': ('Prises neutres pour tractions', 'Accessoire', ALL_LOCATIONS, 'Poignées parallèles compatibles avec la station.'),
    'E71': ('Ancrage Nordic sécurisé', 'Support', ALL_LOCATIONS, 'Appui prévu pour immobiliser les chevilles.'),
    'E72': ('Partenaire pour le Nordic', 'Support', ALL_LOCATIONS, 'Partenaire présent et en mesure de stabiliser les chevilles.'),
    'E73': ('Serviette de glisse ou sliders', 'Accessoire', ALL_LOCATIONS, 'Accessoire de glisse adapté à la surface.'),
    'E74': ('Surface adaptée à la glisse', 'Support', ALL_LOCATIONS, 'Surface qui permet de glisser avec contrôle.'),
    'E75': ('Ancrage intermédiaire pour élastique', 'Support', ALL_LOCATIONS, 'Fixation résistante à hauteur du coude ou de la poitrine.'),
    'E76': ('Attache d’élastique pour cheville', 'Accessoire', ALL_LOCATIONS, 'Attache stable adaptée à la cheville et à l’élastique.'),
    'E77': ('Bande en boucle pour chevilles', 'Résistance', ALL_LOCATIONS, 'Bande fermée qui tient aux chevilles pendant le geste.'),
    'E78': ('Banc plat', 'Support', INDOOR, 'Banc en position horizontale.'),
    'E79': ('Banc incliné', 'Support', INDOOR, 'Banc stable avec inclinaison adaptée.'),
    'E80': ('Poulie réglable en position basse', 'Accessoire', INDOOR, 'Poulie utilisable près du sol.'),
    'E81': ('Poulie réglable en position haute', 'Accessoire', INDOOR, 'Poulie utilisable au-dessus du pratiquant.'),
    'E82': ('Poignée individuelle de poulie', 'Accessoire', INDOOR, 'Poignée compatible avec une colonne de poulie.'),
    'E83': ('Corde de poulie', 'Accessoire', INDOOR, 'Corde compatible avec la poulie.'),
    'E84': ('Barre de tirage de poulie', 'Accessoire', INDOOR, 'Barre compatible avec la poulie.'),
    'E85': ('Deux colonnes de poulie basse', 'Accessoire', INDOOR, 'Deux lignes de traction basses indépendantes et utilisables ensemble.'),
    'E86': ('Fonction Reverse Pec Deck', 'Accessoire', 'GARAGE GYM_BOX', 'Machine permettant l’écartement inversé ou station dédiée.'),
    'E87': ('Inclinaison réglable du tapis', 'Accessoire', INDOOR, 'Inclinaison utilisable à vitesse de marche.'),
    'E88': ('Poignée T-Bar', 'Accessoire', INDOOR, 'Poignée de rowing compatible avec le montage Landmine.'),
    'E89': ('Disques préhensibles en pince', 'Poids libre', ALL_LOCATIONS, 'Deux charges identiques et préhensibles de façon sûre.'),
    'E90': ('Ancrage de suspension sécurisé', 'Support', ALL_LOCATIONS, 'Point de fixation adapté à la traction en suspension.'),
    'E91': ('Ballon conçu pour le lancer', 'Poids libre', ALL_LOCATIONS, 'Medball conçu pour un lancer contre une cible.'),
    'E92': ('Cible autorisée pour le lancer', 'Support', ALL_LOCATIONS, 'Cible résistante avec dégagement suffisant.'),
    'E93': ('Presse utilisable à une jambe', 'Accessoire', 'GARAGE GYM_BOX', 'La machine permet une poussée unilatérale avec appuis stables.'),
    'E94': ('Fonction traction assistée', 'Accessoire', INDOOR, 'La machine à assistance comporte des prises pour les tractions.'),
    'E95': ('Supports de barre sécurisés', 'Support', INDOOR, 'Rack ou support de barre avec sécurités adaptées.'),
    'E96': ('Fonction dip assisté', 'Accessoire', INDOOR, 'La machine à assistance comporte des barres pour les dips.'),
    'E97': ('Barre droite à charge fixe', 'Poids libre', INDOOR, 'Barre droite préchargée compatible avec le geste.'),
    'E98': ('Barre EZ chargeable', 'Poids libre', INDOOR, 'Barre coudée à utiliser avec des disques compatibles.'),
    'E99': ('Ancrage pour Battle Rope', 'Support', ALL_LOCATIONS, 'Point d’ancrage adapté au mouvement des cordes.'),
    'E100': ('Poulie réglable à hauteur du tronc', 'Accessoire', INDOOR, 'Réglage à hauteur du tronc pour le tirage ou l’anti-rotation.'),
    'E101': ('Banc à prise sécurisée', 'Support', INDOOR, 'Banc stable permettant de tenir solidement l’extrémité pour le Dragon Flag.'),
}

# Each tuple is one complete, interchangeable option. '*' is quantity and '?'
# is genuinely optional. An empty set of options is reserved for bodyweight.
REQUIREMENTS = {
    1: ('E69',), 2: ('E69 E10', 'E69 E11', 'E69 E20'), 3: ('E10', 'E11', 'E20'),
    4: ('E07 E70',), 5: ('E65',), 6: ('E71 E01?', 'E72 E01?'),
    7: ('E01?',), 8: ('E73 E74 E01?',), 9: ('E11', 'E21'),
    10: ('E11 E20?', 'E21 E20?'), 11: ('E11 E20? E03?', 'E21 E20? E03?'),
    12: ('E65',), 13: ('E08', 'E20'), 16: ('E101',), 17: ('E05 E75',),
    18: ('E05',), 19: ('E05',), 20: ('E05',), 21: ('E05 E52',), 22: ('E05',),
    23: ('E05 E64 E76 E01?',), 24: ('E05 E64 E76 E20',), 25: ('E77 E20?',),
    26: ('E53 E94',), 27: ('E53 E96',), 28: ('E14 E79 E95',), 29: ('E14 E78 E95',),
    30: ('E03 E79',), 31: ('E54 E66',), 32: ('E28 E81 E84', 'E28 E81 E83'),
    33: ('E86',), 34: ('E55 E14 E66',), 35: ('E67',), 36: ('E28 E80 E82',),
    41: ('E20', 'E65'), 42: ('E05',), 54: (), 55: (), 56: (), 57: (), 58: (),
    60: ('E91 E92',), 61: ('E26 E99',), 63: ('E27 E87',), 64: ('E62',), 65: ('E63',),
    66: ('E03*2 E78',), 67: ('E03*2 E79',), 69: ('E14 E66',), 70: ('E55 E14 E66 E88',),
    73: ('E03*2 E08',), 75: ('E28 E85 E82*2',), 76: ('E03*2 E79',),
    77: ('E58 E57', 'E58 E97', 'E58 E98 E66', 'E58 E14 E66'),
    79: ('E78 E57', 'E78 E97', 'E78 E98 E66', 'E78 E14 E66'),
    80: ('E03',), 81: ('E14',), 84: ('E04',), 85: ('E04 E08',), 86: ('E04',),
    87: ('E06 E90',), 88: ('E06 E90',), 89: ('E06 E90',),
    90: ('E28 E81 E82',), 91: ('E55 E14 E66',), 92: ('E01?',), 93: ('E89*2',),
    96: ('E05 E75',), 97: ('E28 E80 E83',), 98: ('E11*2', 'E20*2', 'E10*2'),
    99: ('E03*2',), 100: ('E03*2',), 101: ('E03*2 E11', 'E03*2 E10', 'E03*2 E21'),
    102: ('E01?',), 104: ('E56',), 105: ('E14 E95',), 106: ('E04',),
    107: ('E11', 'E21', 'E10'), 108: ('E28 E100 E82',), 109: ('E28 E100 E82',),
    110: ('E03',), 111: ('E32 E93',), 112: ('E06 E90',),
}
LOADS = {
    28: ('E14', 'total_external'), 29: ('E14', 'total_external'), 30: ('E03', 'single_implement'),
    31: ('E54', 'total_external'), 32: ('E28', 'total_external'), 33: ('E86', 'total_external'),
    34: ('E14', 'total_external'), 35: ('E67', 'total_external'), 36: ('E28', 'total_external'),
    66: ('E03', 'per_implement'), 67: ('E03', 'per_implement'), 69: ('E14', 'total_external'),
    70: ('E14', 'total_external'), 73: ('E03', 'per_implement'),
    76: ('E03', 'per_implement'), 80: ('E03', 'single_implement'), 81: ('E14', 'total_external'),
    84: ('E04', 'single_implement'), 85: ('E04', 'single_implement'), 86: ('E04', 'single_implement'),
    90: ('E28', 'total_external'), 91: ('E14', 'total_external'), 93: ('E89', 'per_implement'),
    97: ('E28', 'total_external'), 99: ('E03', 'per_implement'), 100: ('E03', 'per_implement'),
    101: ('E03', 'per_implement'), 105: ('E14', 'total_external'), 106: ('E04', 'single_implement'),
    108: ('E28', 'total_external'), 109: ('E28', 'total_external'), 110: ('E03', 'single_implement'),
    111: ('E32', 'total_external'),
}
ENVIRONMENT_REQUIREMENTS = {
    5: ['wall'], 12: ['wall'], 54: ['jumping_allowed'], 55: ['jumping_allowed'],
    56: ['travel_space'], 60: ['travel_space'], 84: ['overhead_clearance'],
    99: ['travel_space'], 110: ['overhead_clearance'],
}
ENGLISH = {
    3: 'Feet-Elevated Push-Up', 7: 'Reverse Nordic Curl', 25: 'Loop Band Glute Kickback',
    26: 'Machine-Assisted Pull-Up', 27: 'Machine-Assisted Dip', 30: 'Single-Arm Chest-Supported Dumbbell Row',
    38: 'Cobra Stretch', 42: 'Band Shoulder Pass-Through', 47: 'Thoracic Extension on Foam Roller',
    52: '90/90 Hip Stretch', 69: 'Pendlay Row', 75: 'Dual Low-Pulley Y Raise', 77: 'Barbell Preacher Curl',
    79: 'Lying Barbell Triceps Extension', 80: 'Overhead Dumbbell Triceps Extension',
    86: 'Kettlebell Goblet Lunge', 93: 'Plate Pinch Hold', 98: 'Deficit Push-Up',
    101: 'Double Dumbbell Step-Up', 103: 'Upper-Back Foam Rolling',
    106: 'Single-Kettlebell Romanian Deadlift', 108: 'Cable Pallof Press',
    109: 'Standing Single-Arm Cable Row', 110: 'Single-Arm Dumbbell Overhead Press',
}
TEXT_OVERRIDES = {
    16: {'tip': 'Garde le haut du dos en appui et le corps gainé. Limite la descente à l’amplitude que tu contrôles.'},
    35: {'step': ('Règle le siège, l\'axe du genou et le maintien des cuisses.',
                  'Règle le maintien des cuisses et place le rouleau derrière le bas du mollet, au-dessus de la cheville.')},
    77: {'name': 'Curl barre au pupitre', 'step': ('saisis la barre EZ', 'saisis une barre droite ou EZ compatible'),
         'description': 'Curl avec les bras soutenus par un pupitre, à la barre droite ou à la barre EZ compatible.'},
    79: {'name': 'Extension triceps à la barre sur banc', 'step': ('tiens la barre au-dessus', 'tiens une barre droite ou EZ compatible au-dessus'),
         'description': 'Extension des coudes allongé sur un banc plat, à la barre droite ou à la barre EZ compatible.'},
    98: {'step': ('Descends la poitrine entre les supports dans une amplitude maîtrisée.',
                  'Descends la poitrine sous le niveau des mains, dans l’amplitude que tu contrôles.')},
    101: {'step': ('Tiens les haltères', 'Tiens un haltère dans chaque main')},
}
NATURES = {
    'Renforcement dynamique': 'strength_active', 'Renforcement assisté': 'strength_active',
    'Technique chargée selon dose': 'technique_loaded', 'Cardio / mixte': 'cardio_mixed',
    'Mobilité active / préparation': 'preparation', 'Isométrie': 'isometric_loaded',
    'Étirement': 'stretch', 'Puissance': 'power', 'Activation régionale résistée': 'activation_resisted',
    'Automassage': 'self_massage',
}
LOCAL_ZONES = {
    'M01': 'chest', 'M02': 'upper_back_neck', 'M03': 'shoulder', 'M04': 'arm_elbow',
    'M05': 'arm_elbow', 'M06': 'quadriceps', 'M07': 'hamstring', 'M08': 'hip_glute_groin',
    'M09': 'calf_shin', 'M10': 'core_abdomen', 'M11': 'core_abdomen', 'M12': 'lower_back',
    'M13': 'upper_back_neck', 'M14': 'hip_glute_groin', 'M17': 'forearm_wrist_hand',
    'M18': 'hip_glute_groin', 'M19': 'calf_shin',
}
# The analogous rows explain calibration. Only these explicit relations may
# be evaluated for progression or substitution, and they remain proposals.
RELATIONS = {
    1: [('EX062', 'substitution')], 2: [('EX062', 'regression')],
    3: [('EX009', 'regression')], 4: [('EX071', 'substitution')],
    6: [('EX420', 'regression')], 9: [('EX153', 'substitution')],
    13: [('RTN_COPENHAGEN_SHORT', 'regression')], 16: [('EX087', 'regression')],
    17: [('EX515', 'substitution')], 26: [('EX071', 'progression')],
    27: [('EX472', 'progression')], 30: [('EX131', 'substitution')],
    35: [('GYM014', 'substitution')], 58: [('EX009', 'regression')],
    85: [('EX131', 'substitution')], 98: [('EX009', 'regression')],
    101: [('EX153', 'regression')], 104: [('EX420', 'regression')],
    108: [('EX141', 'substitution')], 109: [('EX513', 'substitution')],
    111: [('GYM012', 'regression')], 112: [('EX033', 'progression')],
}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def sha256(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def rows(path):
    with path.open(encoding='utf-8-sig', newline='') as stream:
        return list(csv.DictReader(stream))


def read_index(source_rows, key):
    index = {int(row[key]): row for row in source_rows}
    require(len(index) == len(source_rows), f'Clé dupliquée dans {key}')
    return index


def git(*args):
    return subprocess.check_output(['git', *args], cwd=ROOT, stderr=subprocess.PIPE)


def text_fields(number, slug, fiche):
    override = TEXT_OVERRIDES.get(number, {})
    instruction = fiche['Instructions FR']
    if 'step' in override:
        old, revised = override['step']
        require(old in instruction, f'Le texte arbitré a changé pour #{number}')
        instruction = instruction.replace(old, revised)
    require(len(re.findall(r'^\d+\. ', instruction, re.MULTILINE)) == 3, f'Étapes incomplètes pour #{number}')
    return {
        'name_fr': override.get('name', fiche['Nom affiché FR']),
        'name_en': ENGLISH.get(number, slug.replace('-', ' ').title()),
        'description': override.get('description', fiche['Description FR']),
        'instructions': instruction,
        'tips': override.get('tip', fiche['Conseil technique FR']),
    }


def equipment_rules(number):
    rules = []
    for group, option in enumerate(REQUIREMENTS[number], 1):
        for token in option.split():
            match = re.fullmatch(r'(E\d+)(?:\*(\d+))?(\?)?', token)
            require(match is not None, f'Matériel illisible pour #{number}')
            code, count, optional = match.groups()
            require(code in EQUIPMENT or re.fullmatch(r'E(?:0\d|[1-4]\d|5[0-2])', code),
                    f'Matériel inconnu pour #{number}: {code}')
            rules.append({'option_group': group, 'equipment_id': code,
                          'min_quantity': int(count or 1), 'is_optional': bool(optional)})
    return rules


def tracking(number, fiche):
    if number in (26, 27):
        return 'reps_standard', ['reps', 'assistance']
    if number in (56, 64):
        return 'time', ['time']
    if number in (63, 65):
        return 'time', ['time', 'distance']
    if number in (11, 93):
        return fiche['Type de prescription proposé'], ['reps'] if number == 11 else ['time']
    modes = fiche['Suivi proposé (non contractuel)'].split(';')
    return fiche['Type de prescription proposé'], [mode.strip() for mode in modes]


def profile(number, fiche, routine):
    primary = fiche['Muscles principaux'].split()
    secondary = fiche['Muscles secondaires'].split()
    targets = fiche['Cibles prioritaires (M15/M16 fonctionnelles)'].split()
    nature = NATURES[fiche['Nature de sollicitation']]
    if routine and nature == 'preparation':
        nature = 'mobility_control'
    require(primary and set(targets) <= set(primary) and not set(primary) & set(secondary),
            f'Cibles ou rôles incohérents pour #{number}')
    links = []
    for muscle in primary + secondary:
        require(muscle in LOCAL_ZONES or muscle in ('M15', 'M16'), f'Muscle inconnu pour #{number}: {muscle}')
        is_primary = muscle in primary
        is_target = muscle in targets
        if muscle in ('M15', 'M16'):
            policy = 'functional_only'
        elif number == 96:
            policy = 'regional_only'
        elif routine:
            policy = 'target_only'
        elif nature == 'preparation':
            policy = 'preparation_dose'
        elif nature in ('cardio_mixed', 'technique_loaded'):
            policy = 'conditional_dose'
        else:
            policy = 'effective_dose'
        importance = ('not_applicable' if policy in ('functional_only', 'regional_only') else
                      'dominant' if is_target else 'strong' if is_primary else 'moderate')
        links.append({'muscle_id': muscle, 'visual_role': 'primary' if is_primary else 'secondary',
                      'target_priority': is_target, 'relative_importance': importance, 'exposure_policy': policy})
    return {'nature': nature, 'selection_target_ids': targets, 'associations': links,
            'review_status': 'TAXONOMY_LIMIT_DOCUMENTED' if number == 96 else 'PROPOSED_QUALIFIED'}


def compile_media(media_rows, approved_rows, mapping, verify_assets):
    selected = defaultdict(list)
    ledger = []
    approved_positions = defaultdict(set)
    selected_sources = {
        'CONSERVER', 'CONSERVER_AVEC_PRECISION', 'CANDIDAT_POSITION_UNIQUE',
        'CONSERVER_POSITION_REPRESENTATIVE',
    }
    for row in media_rows:
        number = int(row['numero'])
        position = row['position']
        require(position in ('start', 'mid', 'end', 'hold'), f'Position inconnue pour #{number}')
        require(row['numero'] == str(number) and row['slug'] == mapping[number]['slug'], f'Slug média incompatible pour #{number}')
        expected = f'https://raw.githubusercontent.com/hitmanrepo/open-exercise-illustrations/{MEDIA_REVISION}/images/{row["slug"]}/{position}.webp'
        require(row['url_source_epinglee'] == expected, f'URL média hors manifeste pour #{number}')
        verdict = row['decision_media']
        available = number in EXERCISE_IDS and (verdict in selected_sources or number in (77, 79))
        if number in NEW_POSES:
            state = 'superseded'
        elif number not in EXERCISE_IDS:
            state = 'historical' if row['decision_catalogue'] == 'REUTILISER' else 'excluded'
        else:
            state = 'candidate' if available else 'withheld'
            if available:
                # The single illustrated ellipse/upper pose is a still, not a phase of a sequence.
                key = 'representative' if number in (16, 65) else position
                selected[number].append({'key': key, 'uri': expected, 'character': row['personnage_source']})
        ledger.append({'number': number, 'position': position, 'uri': expected, 'state': state,
                       'catalogue_id': mapping[number]['catalogue_id'], 'note': row['observation']})
    for row in approved_rows:
        number = int(row['numero_source'])
        slug, position = row['slug'], row['position']
        require(number in NEW_POSES and mapping[number]['slug'] == slug and position in ('start', 'end')
                and position not in approved_positions[number] and row['personnage'] == 'male'
                and row['commit_source'] == APPROVED_REVISION and row['statut'] == 'VALIDE_PO',
                f'Arbitrage médias inattendu pour #{number}')
        path = f'assets/exercices/{slug}/{position}.png'
        require(path == row['chemin_git'], f'Chemin approuvé incohérent pour #{number}')
        if verify_assets:
            spec = f'{APPROVED_REVISION}:{path}'
            content = git('show', spec)
            blob = hashlib.sha1(f'blob {len(content)}\0'.encode() + content).hexdigest()
            require(blob == row['git_blob_sha1'] and len(content) == int(row['octets']),
                    f'Empreinte PNG invalide pour #{number}, {position}')
            output = ROOT / path
            if output.exists():
                require(output.read_bytes() == content, f'Le fichier local diverge: {path}')
            else:
                output.parent.mkdir(parents=True, exist_ok=True)
                output.write_bytes(content)
        uri = f'https://raw.githubusercontent.com/ugosansh6/ucoach-mobile/{APPROVED_REVISION}/{path}'
        approved_positions[number].add(position)
        selected[number].append({'key': position, 'uri': uri, 'character': 'male'})
        ledger.append({'number': number, 'position': position, 'uri': uri, 'state': 'approved',
                       'catalogue_id': EXERCISE_IDS[number], 'git_blob_sha1': row['git_blob_sha1'],
                       'git_path': path, 'octets': int(row['octets'])})
    require(approved_positions == {number: {'start', 'end'} for number in NEW_POSES}, 'Huit PNG exacts attendus')
    order = {'start': 0, 'mid': 1, 'end': 2, 'hold': 3, 'representative': 4}
    for number, frames in selected.items():
        require(len({frame['character'] for frame in frames}) == 1
                and frames[0]['character'] in ('male', 'female'), f'Personnage indéterminé pour #{number}')
        frames.sort(key=lambda frame: order[frame['key']])
    return selected, ledger


def compile_sport(number, fiche, calibrated, mapping):
    result = {key: int(calibrated[key]) for key in SCORE_COLUMNS}
    require(all(1 <= result[key] <= 5 for key in SCORE_COLUMNS[:6]) and
            1 <= result['transition_cost'] <= 4 and 1 <= result['selection_weight'] <= 10,
            f'Scores hors contrat pour #{number}')
    for key in ('exercise_type', 'exercise_family', 'movement_pattern', 'body_region',
                'training_focus', 'starting_position', 'energy_system'):
        result[key] = calibrated[key + '_propose']
    if number in PATTERNS:
        result['movement_pattern'] = PATTERNS[number][1]
    require(all(result.values()) and not result['movement_pattern'].startswith('À qualifier'), f'Sport incomplet pour #{number}')
    result['difficulty'] = calibrated['difficulty']
    result['movement_side'] = fiche['Latéralité proposée']
    result['prescription_type'], result['tracking_modes'] = tracking(number, fiche)
    require(set(result['tracking_modes']) <= {'reps', 'time', 'distance', 'load', 'rpe', 'assistance'}
            and result['movement_side'] in ('Bilateral', 'Unilateral', 'Alternating'), f'Suivi invalide pour #{number}')
    result['requirements'] = equipment_rules(number)
    result['equipment_requirement'] = ('required' if any(not rule['is_optional'] for rule in result['requirements'])
                                       else 'optional' if result['requirements'] else 'none')
    result['environment_requirements'] = ENVIRONMENT_REQUIREMENTS.get(number, [])
    result['warmup'] = calibrated['warmup_eligible_propose'] == 'true'
    result['warmup_role'] = calibrated['warmup_role_propose'] or None
    result['warmup_intensity'] = int(calibrated['warmup_intensity_propose']) if result['warmup'] else None
    result['warmup_only'] = calibrated['warmup_only_propose'] == 'true'
    require(not result['warmup'] or
            (result['fatigue_score'] <= 2 and result['joint_impact'] <= 2 and
             result['warmup_role'] and result['warmup_only']), f'Échauffement incohérent pour #{number}')
    result['coach_mode'] = calibrated['coach_mode_propose']
    result['tabata_eligible'] = False
    target_use = calibrated['usage_cible_apres_qualification'].split(' (')[0]
    result['usable_for'] = [] if target_use.startswith('Conditioning continu') else target_use.split(';')
    result['wod_role'] = calibrated['wod_role_cible_apres_qualification']
    require(set(result['usable_for']) <= {'Core', 'Skill', 'STRENGTH', 'WOD', 'Warm-up'}, f'Usage inconnu pour #{number}')
    result['load'] = None
    if number in LOADS:
        equipment, scope = LOADS[number]
        result['load'] = {'equipment_id': equipment, 'load_scope': scope,
                          'expected_implement_count': 2 if scope == 'per_implement' else 1,
                          'symmetric_load': scope == 'per_implement'}
    result['analogue_ids'] = list(dict.fromkeys(re.findall(r'\b(?:EX\w+|GYM\d+|RTN_\w+)\b', calibrated['analogue_DEV'])))
    result['rationale'] = calibrated['rationale_calibration']
    result['dose_fixture'] = calibrated['dose_QA_exemple']
    result['rest_fixture'] = calibrated['repos_QA_exemple']
    result['condition'] = calibrated['condition_calibration']
    result['relations'] = [{'id': target, 'kind': kind} for target, kind in RELATIONS.get(number, ())]
    result['home_friendly'] = 'HOME' in mapping['environments']
    if number in (26, 27):
        result['manual_contract'] = {'unit': 'assistance_kg', 'progression': 'lower_at_equal_repetitions'}
    elif number in (63, 64, 65):
        result['manual_contract'] = {'unit': 'duration_seconds', 'example_targets': [300, 600, 900]}
    elif number == 75:
        result['manual_contract'] = {'unit': 'load_kg', 'scope': 'per_cable_column'}
    elif number == 93:
        result['manual_contract'] = {'unit': 'duration_seconds', 'load_scope_if_measured': 'per_implement'}
    return result


def compile_routine(calibrated):
    require(not any(calibrated[key] for key in SCORE_COLUMNS), 'Une routine contient des scores sportifs')
    return {'categories': calibrated['routine_categories'].split(), 'body_region': calibrated['routine_body_region'],
            'area': calibrated['routine_area'], 'family': calibrated['routine_family'],
            'difficulty': calibrated['routine_difficulty'], 'movement_side': calibrated['routine_side'],
            'tracking_modes': calibrated['routine_tracking'].split(),
            'equipment_id': calibrated['routine_equipment_id_propose'] or None,
            'equipment_optional': bool(calibrated['routine_equipment_id_propose'])
                                  and calibrated['routine_equipment_optional'] == 'true',
            'analogue_ids': list(dict.fromkeys(re.findall(r'\b(?:EX\w+|RTN_\w+)\b', calibrated['analogue_DEV'])))}


def compile_bundle(files, verify_assets):
    fiches = read_index(rows(files['01']), 'N° source')
    calibration = read_index(rows(files['07']), 'numero')
    decisions = read_index(rows(files['03']), 'numero')
    original = read_index(rows(files['04']), 'numero')
    visual = read_index(rows(files['06']), 'numero')
    media_rows = rows(files['02'])
    analogues = rows(files['08'])
    approved = rows(files['13'])
    controls = json.loads(files['10'].read_text(encoding='utf-8-sig'))
    require(set(decisions) == set(range(1, 113)) and set(fiches) == set(calibration) == set(EXERCISE_IDS) == set(original) == set(visual),
            'Les clés des sources ne concordent pas')
    require(len({(r['numero'], r['position']) for r in media_rows}) == len(media_rows) == 206, '206 positions sources uniques attendues')
    require(Counter(d['decision'] for d in decisions.values()) == {'AJOUT': 88, 'REUTILISER': 16, 'ECARTER': 8},
            'Le périmètre a changé')
    require(set(REQUIREMENTS) == set(SPORT_NUMBERS) and len(analogues) == 76, 'Cartographie sport incomplète')
    mapping = {}
    for number, d in decisions.items():
        existing_ids = re.findall(r'\b(?:EX\w+|GYM\d+|RTN_\w+)\b', d['id_existant'])
        mapping[number] = {'number': number, 'slug': d['slug'], 'name': d['nom'], 'decision': d['decision'],
                           'catalogue_id': EXERCISE_IDS.get(number) or (existing_ids[0] if existing_ids else None),
                           'other_existing_ids': existing_ids[1:], 'reason': d['remarque']}
    selected, ledger = compile_media(media_rows, approved, mapping, verify_assets)
    items = []
    app = {}
    for number, fiche in sorted(fiches.items()):
        calibrated = calibration[number]
        d = mapping[number]
        slug = fiche['ID source (slug)']
        require(d['decision'] == 'AJOUT' and slug == calibrated['slug'] == visual[number]['slug'] == d['slug'] == original[number]['slug']
                and calibrated['activation_authorisee'] == 'NON', f'Provenance incohérente pour #{number}')
        routine = number in ROUTINE_IDS
        require(calibrated['cible_table'] == ('routine_catalogue_exercises' if routine else 'exercises'),
                f'Table cible divergente pour #{number}')
        fields = text_fields(number, slug, fiche)
        frames = selected.get(number, [])
        item = {'id': EXERCISE_IDS[number], 'number': number, 'slug': slug, **fields,
                'kind': 'routine' if routine else 'sport', 'priority': fiche['Priorité audit'],
                'value': fiche['Valeur / analogue (audit initial)'], 'media': frames,
                'environments': {ENVIRONMENTS[flag[0]]: 'CONDITIONAL' if flag.endswith('*') else 'SUPPORTED'
                                 for flag in fiche['Environnements proposés'].split()},
                'proposed_equipment': fiche['Matériel requis / capacités (proposition)'],
                'source_review': fiche['Points de recette / arbitrages'],
                'profile': profile(number, fiche, routine)}
        if routine:
            item['routine'] = compile_routine(calibrated)
        else:
            item['sport'] = compile_sport(number, fiche, calibrated, item)
        items.append(item)
        app[item['id']] = {
            'names': {'fr': fields['name_fr'], 'en': fields['name_en'], 'priority': 'fr', 'aliases': []},
            'frames': frames,
            **({'tips': fields['tips']} if routine else {}),
        }
    coach_counts = Counter(x['sport']['coach_mode'] for x in items if x['kind'] == 'sport')
    require(coach_counts | {'ROUTINE_SEULE': 5} == controls['coach_status'], 'Statuts coach inattendus')
    return ({
        'baseline': BASELINE, 'source_files': {p.name: sha256(p) for p in files.values()},
        'media_revision': MEDIA_REVISION, 'approved_media_revision': APPROVED_REVISION,
        'mapping': list(mapping.values()), 'items': items, 'media_audit': ledger,
        'equipment': [{'id': id_, 'name': name, 'category': category, 'locations': places.split(), 'description': description}
                      for id_, (name, category, places, description) in EQUIPMENT.items()],
        'patterns': [{'id': id_, 'name': name, 'description': description} for id_, name, description in PATTERNS.values()],
        'analogues': analogues, 'analogues_md5': controls['analogues_dev_md5'],
    }, app)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('dossier', type=Path, help='Directory holding the Council files')
    parser.add_argument('--check', action='store_true', help='Compare generated bytes without writing any files')
    options = parser.parse_args()
    codes = ('01', '02', '03', '04', '06', '07', '08', '10', '13')
    files = {code: next(options.dossier.glob(f'{code}_*')) for code in codes}
    database, app = compile_bundle(files, verify_assets=not options.check)
    for path, data in ((SQL_DIR / 'catalogue-v23.json', database), (MEDIA_DIR / 'exerciseCatalogueV23.json', app)):
        output = json.dumps(data, ensure_ascii=False, indent=2) + '\n'
        if options.check:
            require(output == path.read_text(encoding='utf-8'), f'Le fichier généré diverge: {path.name}')
        else:
            path.write_text(output, encoding='utf-8')
    print(f'{len(database["items"])} fiches, {len(database["mapping"])} décisions et '
          f'{sum(len(entry["frames"]) for entry in app.values())} positions retenues.')


if __name__ == '__main__':
    main()
