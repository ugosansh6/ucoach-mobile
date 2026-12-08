#!/usr/bin/env python3
"""Run V2.3 against the isolated a805217 PostgreSQL fixture and verify rollback."""

import argparse
import json
import subprocess
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
DATABASE = 'ugerod_v22_fixture_resolved'
SQL = ROOT / 'supabase'
PROJECTION = SQL / 'qualification/20261208190000_catalogue_v23.sql'
DOSE_CONTRACT = SQL / 'qualification/20261207110542_catalogue_durees_par_cote_et_cardio.sql'
BUNDLE = SQL / 'qualification/catalogue-v23.json'
BENCHMARK = SQL / 'qa/catalogue_v22_benchmark_local.sql'
QA = SQL / 'qa/catalogue_v23_local.sql'

# This includes published and historical catalogue tables, the V2.2 reference,
# and representative user tables. There are no real user rows in the fixture.
FINGERPRINT_SQL = """
select jsonb_object_agg(name, fingerprint) from (
  select 'sports' name, md5(string_agg(to_jsonb(e)::text,E'\n' order by e.id)) fingerprint from public.exercises e
  union all select 'routines',md5(string_agg(to_jsonb(r)::text,E'\n' order by r.id)) from public.routine_catalogue_exercises r
  union all select 'legacy_muscles',md5(string_agg(to_jsonb(m)::text,E'\n' order by m.exercise_id,m.muscle_id)) from public.exercise_muscles m
  union all select 'v22_profiles',md5(string_agg(to_jsonb(p)::text,E'\n' order by p.id)) from catalogue_v22.profiles p
  union all select 'v22_associations',md5(string_agg(to_jsonb(a)::text,E'\n' order by a.profile_id,a.muscle_id)) from catalogue_v22.associations a
  union all select 'equipment',md5(string_agg(to_jsonb(e)::text,E'\n' order by e.id)) from public.equipment e
  union all select 'equipment_locations',md5(coalesce(string_agg(to_jsonb(e)::text,E'\n' order by e.equipment_id,e.location_key),'')) from public.equipment_locations e
  union all select 'options',md5(string_agg(to_jsonb(r)::text,E'\n' order by r.exercise_id,r.option_group,r.equipment_id)) from public.exercise_equipment_requirements_v2 r
  union all select 'load_semantics',md5(string_agg(to_jsonb(r)::text,E'\n' order by r.exercise_id)) from public.exercise_load_semantics r
  union all select 'equipment_links',md5(string_agg(to_jsonb(r)::text,E'\n' order by r.exercise_id,r.equipment_id)) from public.exercise_equipment r
  union all select 'environments',md5(string_agg(to_jsonb(r)::text,E'\n' order by r.exercise_id,r.environment_code)) from public.exercise_environment_compatibility r
  union all select 'environment_requirements',md5(string_agg(to_jsonb(r)::text,E'\n' order by r.exercise_id,r.requirement_key)) from public.exercise_environment_requirements r
  union all select 'safety_zones',md5(string_agg(to_jsonb(r)::text,E'\n' order by r.exercise_id,r.body_zone_id)) from public.exercise_body_zones r
  union all select 'patterns',md5(string_agg(to_jsonb(p)::text,E'\n' order by p.id)) from public.movement_patterns p
  union all select 'policy',md5(string_agg(to_jsonb(p)::text,E'\n' order by p.policy_key)) from public.session_engine_policy p
  union all select 'dose_functions',md5(string_agg(pg_get_functiondef(p.oid),E'\n' order by p.proname))
    from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname in
      ('capability_family_from_tracking','c2_solver_prescription','c2_solver_prescription_pre_band_resistance_v1')
  union all select 'synthetic_profiles',count(*)::text from public.profiles
  union all select 'synthetic_auth',count(*)::text from auth.users
  union all select 'sessions',count(*)::text from public.workout_sessions
  union all select 'exercise_logs',count(*)::text from public.exercise_logs
  union all select 'favorites',count(*)::text from public.exercise_favorites
) sub;
"""

LOCAL_GUARD = """
do $local$
begin
  if inet_server_addr() is not null or current_database() <> 'ugerod_v22_fixture_resolved' then
    raise exception 'Ce test exige la base V2.2 isolée accessible par socket Unix.';
  end if;
end $local$;
"""


def fixture_sql():
    bundle = json.dumps(json.loads(BUNDLE.read_text()), ensure_ascii=False, separators=(',', ':'))
    delimiter = '$v23_bundle$'
    if delimiter in bundle:
        raise ValueError('Le dossier contient le délimiteur SQL réservé.')
    return ('create temp table v23_payload(bundle jsonb) on commit drop;\n'
            f'insert into pg_temp.v23_payload values ({delimiter}{bundle}{delimiter}::jsonb);\n'
            + PROJECTION.read_text() + DOSE_CONTRACT.read_text())


def execute(command, sql):
    completed = subprocess.run(command, input=sql, check=True, text=True, stdout=subprocess.PIPE)
    return [json.loads(line) for line in completed.stdout.splitlines() if line.startswith('{')]


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument('--socket', type=Path, required=True)
    cli.add_argument('--port', required=True, type=int)
    cli.add_argument('--psql', default='psql')
    cli.add_argument('--mode', choices=('qa', 'baseline', 'closed', 'candidate'), default='qa')
    cli.add_argument('--reps', type=int, default=3)
    cli.add_argument('--anchor', default='2026-12-08')
    cli.add_argument('--output', type=Path)
    args = cli.parse_args()
    if not args.socket.is_absolute() or not (args.socket / f'.s.PGSQL.{args.port}').is_socket():
        cli.error('Le socket PostgreSQL local est requis.')
    if args.reps < 1:
        cli.error('Il faut au moins un passage mesuré.')
    command = [args.psql, '-X', '-qAt', '-h', str(args.socket), '-p', str(args.port), '-d', DATABASE,
               '-v', 'ON_ERROR_STOP=1', '-v', f'reps={args.reps}', '-v', 'home_matrix=true',
               '-v', 'native_home_limits=true', '-v', 'active_profiles=true', '-v', f'anchor_date={args.anchor}']
    if args.mode == 'qa':
        recipe = QA.read_text()
    else:
        recipe = BENCHMARK.read_text().replace('\nbegin;\n', '\n', 1).removesuffix('rollback;\n')
        include_cases = '-- Additional V2.3 scenario marker.'
        recipe = recipe.replace(include_cases, (SQL / 'qa/catalogue_v23_bench_cases_local.sql').read_text())
    sql = 'begin;\n' + LOCAL_GUARD + FINGERPRINT_SQL
    if args.mode != 'baseline':
        sql += fixture_sql()
    if args.mode == 'candidate':
        sql += """
update pg_temp.v23_items set coach_open=true where item->>'kind'='sport';
select pg_temp.v23_project_coach();
"""
    results = execute(command, sql + recipe + '\nrollback;\n' + FINGERPRINT_SQL)
    before, evidence, after = results
    if before != after:
        raise RuntimeError(f'Rollback incomplet: {[key for key in before if before[key] != after.get(key)]}')
    report = {'mode': args.mode, 'rollback_equal': before == after, 'fingerprints': after, **evidence}
    output = json.dumps(report, ensure_ascii=False, indent=2) + '\n'
    if args.output:
        args.output.write_text(output, encoding='utf-8')
    else:
        print(output, end='')


if __name__ == '__main__':
    main()
