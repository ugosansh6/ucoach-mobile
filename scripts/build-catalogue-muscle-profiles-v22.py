#!/usr/bin/env python3
"""Compile the Council's reviewed CSV into a guarded load for local qualification."""

import argparse
import csv
import json
from collections import Counter
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / 'docs/audits/catalogue-2026-12-06/v22-profils-musculaires-proposes.csv'
FUNCTIONAL_IDS = {'M15', 'M16'}
MUSCLE_IDS = {f'M{number:02}' for number in range(1, 20)}
ASSOCIATION_FIELDS = ('muscle_id', 'visual_role', 'target_priority', 'relative_importance', 'exposure_policy')


def compile_profiles():
    with SOURCE.open(encoding='utf-8', newline='') as source:
        rows = list(csv.DictReader(source))
    profiles = []
    associations = []
    seen = set()
    for row in rows:
        exercise = row['id']
        if exercise in seen or row['referentiel'] not in {'sport', 'routine'}:
            raise ValueError(f'Identité catalogue invalide ou dupliquée : {exercise}')
        seen.add(exercise)
        links = json.loads(row['associations_proposees_json'])
        if any(set(entry) != set(ASSOCIATION_FIELDS) or not isinstance(entry['target_priority'], bool) for entry in links):
            raise ValueError(f'Format des associations invalide pour {exercise}')
        muscle_ids = [entry['muscle_id'] for entry in links]
        if len(set(muscle_ids)) != len(links) or not set(muscle_ids) <= MUSCLE_IDS:
            raise ValueError(f'Association invalide pour {exercise}')
        declared = set(row['cibles_prioritaires_locales'].split()) | set(row['cibles_fonctionnelles_prioritaires'].split())
        targets = [entry['muscle_id'] for entry in links if entry['target_priority']]
        if set(targets) != declared:
            raise ValueError(f'Priorités incohérentes avec la proposition pour {exercise}')

        def ids_for(role, policy):
            return [entry['muscle_id'] for entry in links
                    if entry['visual_role'] == role and entry['exposure_policy'] == policy
                    and entry['muscle_id'] not in FUNCTIONAL_IDS]

        profiles.append({
            'id': exercise,
            'exercise_id': exercise if row['referentiel'] == 'sport' else None,
            'routine_exercise_id': exercise if row['referentiel'] == 'routine' else None,
            'nature': row['nature_proposee'],
            'review_status': row['statut'],
            'anatomical_primary_ids': [entry['muscle_id'] for entry in links if entry['visual_role'] == 'primary'],
            'selection_target_ids': targets,
            'effective_primary_ids': ids_for('primary', 'effective_dose'),
            'effective_secondary_ids': ids_for('secondary', 'effective_dose'),
            'conditional_primary_ids': ids_for('primary', 'conditional_dose'),
            'conditional_secondary_ids': ids_for('secondary', 'conditional_dose'),
        })
        associations.extend({'profile_id': exercise, **{key: entry[key] for key in ASSOCIATION_FIELDS}} for entry in links)

    if Counter(row['referentiel'] for row in rows) != {'sport': 360, 'routine': 42}:
        raise ValueError('Le périmètre des exercices a changé')
    if {p['id'] for p in profiles if p['review_status'] == 'BLOCKED_EXPLICIT'} != {'EX555', 'EX574'}:
        raise ValueError('Les réserves d’exécution ont changé')
    return profiles, associations


def emit_insert(table, entries, key):
    fields = ','.join(entries[0])
    payload = json.dumps(entries, ensure_ascii=False, separators=(',', ':'))
    if '$v22_data$' in payload:
        raise ValueError('Délimiteur réservé dans les données')
    print(f'''insert into catalogue_v22.{table} ({fields})
select {fields} from jsonb_populate_recordset(null::catalogue_v22.{table}, $v22_data${payload}$v22_data$::jsonb)
on conflict ({key}) do nothing;''')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--migration', action='store_true',
                        help='Generate the reviewable, inactive catalogue migration without a local socket check.')
    args = parser.parse_args()
    profiles, associations = compile_profiles()
    if not args.migration:
        print('''-- Généré depuis le CSV du Product Council. Exécution locale uniquement.
do $v22_fixture$
begin
  if inet_server_addr() is not null or current_database() !~ '^ugerod_v22_fixture(_[a-z0-9]+)?$' then
    raise exception 'Le jeu de recette doit être chargé sur une base isolée via un socket Unix';
  end if;
end $v22_fixture$;''')
    print('''-- Charge les propositions dans le référentiel versionné sans activer la V2.2.
do $v22_reference$
declare legacy_fingerprint text;
begin
  select md5(string_agg(exercise_id||':'||muscle_id||':'||priority,',' order by exercise_id collate "C",muscle_id collate "C"))
    into legacy_fingerprint from public.exercise_muscles;
  if (select count(*) from public.exercises)<>360
     or (select count(*) from public.routine_catalogue_exercises)<>42
     or legacy_fingerprint is distinct from 'b29b128fcc20c54b02daf6ab805e141c' then
    raise exception 'Le catalogue initial doit être rapproché de la référence V2.2';
  end if;
  if catalogue_v22.active_at() then raise exception 'Le chargement doit précéder l’activation'; end if;
end $v22_reference$;

insert into public.muscles (id,name,semantic_type,local_fatigue_eligible) values
  ('M17','Avant-bras','local_muscle',true),
  ('M18','Adducteurs','local_muscle',true),
  ('M19','Tibial antérieur','local_muscle',true)
on conflict (id) do nothing;
do $groups$
begin
  if (select count(*) from public.muscles where (id,name) in (
     ('M17','Avant-bras'), ('M18','Adducteurs'), ('M19','Tibial antérieur')
  ) and semantic_type='local_muscle' and local_fatigue_eligible) <> 3 then
     raise exception 'Une référence M17–M19 entre en conflit avec le référentiel';
  end if;
end $groups$;''')
    emit_insert('profiles', profiles, 'id')
    emit_insert('associations', associations, 'profile_id,muscle_id')
