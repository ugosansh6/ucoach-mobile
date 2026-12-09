#!/usr/bin/env python3
"""Validate the approved workbook and export an offline review dossier."""

import argparse
import csv
import hashlib
import json
import re
from collections import Counter, defaultdict
from pathlib import Path
from urllib.parse import urlparse

from openpyxl import load_workbook


AUDITS = Path(__file__).resolve().parents[1] / 'docs' / 'audits'
WORKBOOK = AUDITS / 'UGEROD_Audit_Extension_Catalogue_2026-12-06.xlsx'
REVIEW = AUDITS / 'catalogue-2026-12-06'
WORKBOOK_SHA = '0b02728cf83ed2cc5d45e6463362356a2e55d1c0f10a5f8ce6133308f44cf3f9'
MEDIA_REVISION = '2786aefa4b36a08faeca8114e0d1eb0af3ef6732'
SOURCE_PATH = '/hitmanrepo/open-exercise-illustrations/'
PINNED_MEDIA = f'https://raw.githubusercontent.com{SOURCE_PATH}{MEDIA_REVISION}/'
POSITIONS = ('start', 'mid', 'end', 'hold')
ORIENTATIONS = {'créer', 'enrichir', 'variante', 'bloqué'}
SHEETS = ('Synthèse', 'Fiches exercices', 'Mapping technique', 'Sources et médias', 'Points de validation')
TESTED_TYPES = {'reps_standard', 'reps_unilateral', 'load_reps', 'metabolic_high', 'isometric', 'time', 'time_hold', 'distance'}
TESTED_MODES = {'reps', 'load', 'rpe', 'time', 'distance'}


def require(condition, message):
    if not condition:
        raise SystemExit(message)


def numbered_rows(sheet):
    values = iter(sheet.values)
    columns = next(values)
    data = [dict(zip(columns, row)) for row in values if row and row[0] is not None]
    require(len(data) == 112, f'{sheet.title} doit contenir 112 lignes.')
    require([row['N°'] for row in data] == list(range(1, 113)), f'Numérotation incohérente dans {sheet.title}.')
    return data


def read_csv(path):
    with path.open(encoding='utf-8', newline='') as stream:
        return list(csv.DictReader(stream))


def media_index(path):
    ledger = read_csv(path)
    by_row = defaultdict(dict)
    for frame in ledger:
        number = int(frame['numero'])
        position = frame['position']
        require(position in POSITIONS and position not in by_row[number], f'Position média invalide ou dupliquée, ligne {number}.')
        require(re.fullmatch(r'[0-9a-f]{64}', frame['sha256']), f'Empreinte invalide, ligne {number}.')
        require(all(int(frame[key]) > 0 for key in ('octets', 'largeur', 'hauteur')), f'Dimensions ou poids invalides, ligne {number}.')
        require(frame['personnage'] in {'male', 'female'} and frame['avis_visuel'], f'Personnage ou avis média absent, ligne {number}.')
        by_row[number][position] = frame
    require(len(ledger) == 206 and set(by_row) == set(range(1, 113)), 'Le relevé doit couvrir les 206 médias et les 112 lignes.')
    return by_row


def review_frames(source, actual):
    number, slug = source['N°'], source['ID source']
    expected = [position for position in POSITIONS if source[f'Image {position}']]
    require(len(expected) == source['Nb images'] and set(actual) == set(expected), f'Nombre ou positions médias incohérents, ligne {number}.')
    require(len({frame['personnage'] for frame in actual.values()}) == 1, f'Série à harmoniser, ligne {number}.')
    frames = []
    for position in expected:
        uri = urlparse(source[f'Image {position}'])
        frame = actual[position]
        expected_path = f'images/{slug}/{position}.webp'
        require(uri.scheme == 'https' and uri.netloc == 'raw.githubusercontent.com' and uri.path == f'{SOURCE_PATH}main/{expected_path}', f'URL source inattendue, ligne {number}.')
        require(frame['source'] == slug and frame['chemin'] == expected_path, f'Média non conforme au classeur, ligne {number}.')
        frames.append({**frame, 'url_epinglee': PINNED_MEDIA + expected_path})
    return frames


def prepare(workbook_path):
    sha = hashlib.sha256(workbook_path.read_bytes()).hexdigest()
    require(sha == WORKBOOK_SHA, 'Le classeur doit être identique à la version originale du 6 décembre 2026.')
    workbook = load_workbook(workbook_path, read_only=True, data_only=True)
    try:
        require(tuple(workbook.sheetnames) == SHEETS, 'Les cinq onglets du classeur sont requis.')
        fiches, mappings, sources = (numbered_rows(workbook[sheet]) for sheet in SHEETS[1:4])
    finally:
        workbook.close()

    reconciled = read_csv(REVIEW / 'rapprochement.csv')
    require([int(row['numero']) for row in reconciled] == list(range(1, 113)), 'Le rapprochement doit couvrir les 112 lignes dans l’ordre.')
    decisions_v2 = read_csv(REVIEW / 'rapprochement-v2.csv')
    anatomy_v2 = {
        row['id']: row for row in read_csv(REVIEW / 'audit-anatomique-v2.csv')
        if row['id'].startswith('CAND-')
    }
    require(len(decisions_v2) == len(anatomy_v2) == 112, 'Le dossier V2 doit couvrir les 112 candidats.')
    media = media_index(REVIEW / 'medias.csv')
    candidates = []
    by_priority = defaultdict(Counter)
    for fiche, mapping, source, decision, release in zip(fiches, mappings, sources, reconciled, decisions_v2, strict=True):
        number, slug, label, priority = fiche['N°'], fiche['ID source GitHub'], fiche['Nom affiché FR'], fiche['Priorité']
        require((number, slug, label) == (mapping['N°'], mapping['ID source'], mapping['Nom affiché FR']) == (source['N°'], source['ID source'], source['Nom proposé FR']), f'Identité divergente entre onglets, ligne {number}.')
        require((str(number), slug, label, priority, fiche['Décision proposée']) == tuple(decision[key] for key in ('numero', 'source', 'nom', 'priorite', 'decision_audit')), f'Identité divergente dans le rapprochement, ligne {number}.')
        orientation = decision['orientation']
        require(orientation in ORIENTATIONS and decision['motif'], f'Orientation invalide, ligne {number}.')
        require(orientation == 'créer' or decision['reference'], f'Référence de rapprochement requise, ligne {number}.')
        require((int(release['numero']), release['source'], release['exercice']) == (number, slug, label), f'Identité divergente dans la décision V2, ligne {number}.')
        anatomy = anatomy_v2.get(f'CAND-{number:03}')
        require(anatomy and anatomy['exercice'] == label, f'Anatomie V2 absente, ligne {number}.')
        principal = anatomy['principaux_proposes'].split()
        secondary = anatomy['secondaires_proposes'].split()
        require(not set(principal) & set(secondary) and all(re.fullmatch(r'M(?:0[1-9]|1\d)', code) for code in principal + secondary),
                f'Association V2 ambiguë, ligne {number}.')
        by_priority[priority][orientation] += 1
        candidates.append({
            'rapprochement': decision,
            'integration_v2': release,
            'anatomie_v2': {'principaux': principal, 'secondaires': secondary, 'nature': anatomy['nature'],
                            'justification': anatomy['justification'], 'confiance': anatomy['confiance']},
            'fiche_proposee': fiche,
            'mapping_a_valider': mapping,
            'medias_controles': review_frames(source, media[number]),
        })

    priorities = {priority: sum(counts.values()) for priority, counts in by_priority.items()}
    require(priorities == {'P1': 44, 'P2': 68}, 'Découpage des priorités incohérent.')
    return {
        'statut': 'Dossier de recette hors ligne, aucune instruction d’écriture ni autorisation de publication.',
        'classeur_sha256': sha,
        'revision_medias': MEDIA_REVISION,
        'repartition': by_priority,
        'candidats': candidates,
    }


def c2_fixture(candidate):
    mapping = candidate['mapping_a_valider']
    number = mapping['N°']
    prescription = mapping['prescription_type — proposition']
    modes = [part.strip() for part in mapping['tracking_modes — proposition'].split(';')]
    side = mapping['movement_side']
    uses = mapping['usable_for — proposition']
    if prescription not in TESTED_TYPES or side not in {'Bilateral', 'Unilateral', 'Alternating'}:
        skip = 'Prescription ou latéralité à arbitrer'
    elif set(modes) - TESTED_MODES or {'reps', 'time'} <= set(modes):
        skip = 'Mode de suivi à qualifier'
    else:
        skip = None
    mechanic = {'Warm-up': 'WARMUP', 'WOD': 'CIRCUIT'}.get(uses, 'STRENGTH')
    if uses.startswith('À arbitrer'):
        mechanic = 'ROUTINE'
    return {
        'number': number, 'id': f'EXQX{number:03}', 'slug': mapping['ID source'],
        'prescription_type': prescription, 'tracking_modes': modes, 'side': side, 'mechanic': mechanic,
        'complexity': mapping['technical_complexity (proposé)'], 'skip': skip,
    }


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument('--classeur', type=Path, default=WORKBOOK)
    cli.add_argument('--sortie', type=Path, help='Fichier JSON de recette facultatif, créé uniquement s’il est absent.')
    cli.add_argument('--sql-c2', type=Path, help='Script de qualification C2 à exécuter dans une transaction annulée en DEV.')
    args = cli.parse_args()
    dossier = prepare(args.classeur)
    if args.sortie:
        with args.sortie.open('x', encoding='utf-8') as stream:
            json.dump(dossier, stream, ensure_ascii=False, indent=2)
            stream.write('\n')
    if args.sql_c2:
        template = AUDITS.parents[1] / 'supabase' / 'qa' / 'catalogue_extension_20261206_c2.sql.in'
        payload = json.dumps([c2_fixture(candidate) for candidate in dossier['candidats']], ensure_ascii=False)
        require('$fixture$' not in payload, 'Délimiteur SQL inattendu dans les données de recette.')
        with args.sql_c2.open('x', encoding='utf-8') as stream:
            stream.write(template.read_text(encoding='utf-8').replace('__CATALOGUE_CANDIDATES__', payload))
    print('112 lignes et 206 références vérifiées. ' + json.dumps(dossier['repartition'], ensure_ascii=False, sort_keys=True))


if __name__ == '__main__':
    main()
