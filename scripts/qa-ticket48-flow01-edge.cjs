#!/usr/bin/env node
'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const { transformSync } = require('esbuild');

const userId = 'synthetic-user';
const fixture = { id: 'existing-session', planning_context_json: {}, available_equipment: [] };

const shared = { exports: {} };
const regionsFile = path.resolve(__dirname, '../supabase/functions/_shared/dailyPreferredRegions.ts');
const regionsModule = transformSync(fs.readFileSync(regionsFile, 'utf8'), { loader: 'ts', format: 'cjs' });
vm.runInNewContext(regionsModule.code, { module: shared }, { filename: regionsFile });

function loadHandler(slug, client) {
  const filename = path.resolve(__dirname, '../supabase/functions', slug, 'index.ts');
  const { code } = transformSync(fs.readFileSync(filename, 'utf8'), { loader: 'ts', format: 'cjs' });
  let handler;
  vm.runInNewContext(code, {
    Deno: { env: { get: key => key === 'UGEROD_QUALIFICATION_TIMING' ? undefined : 'local-fixture' } },
    Request,
    Response,
    console: { error() {}, log() {} },
    require(module) {
      if (module.includes('/http/server.ts')) return { serve: callback => { handler = callback; } };
      if (module.includes('@supabase/supabase-js')) return { createClient: () => client };
      if (module === '../_shared/dailyPreferredRegions.ts') return shared.exports;
      throw new Error(`Unexpected dependency ${module}`);
    },
  }, { filename });
  assert.equal(typeof handler, 'function');
  return handler;
}

function post(body) {
  return new Request('https://local-fixture.invalid', {
    method: 'POST', headers: { Authorization: 'Bearer fixture' }, body: JSON.stringify(body),
  });
}

function fixtureClient(environment, { exerciseId = 'exercise', requirement } = {}) {
  const reads = [];
  const writes = [];
  const calls = [];
  const table = {
    workout_sessions: [{ ...fixture, planned_environment_code: environment }],
    workout_session_exercises: [{ session_id: fixture.id, exercise_id: exerciseId, block_key: 'skill' }],
    exercise_environment_requirements: requirement ? [{ exercise_id: exerciseId, requirement_key: requirement }] : [],
    exercise_equipment_requirements_v2: [{ equipment_id: 'E03' }, { equipment_id: 'E11' }],
    equipment: [{ id: 'E03', name: 'Haltère' }, { id: 'E11', name: 'Step' }],
    user_equipment_inventory: [{ equipment_id: 'E03' }],
    profiles: [{ experience: 'intermediate' }],
  };
  const client = {
    auth: { getUser: async () => ({ data: { user: { id: userId } } }) },
    from(name) {
      assert.ok(Object.hasOwn(table, name), `Unexpected table ${name}`);
      reads.push(name);
      let data = table[name];
      const query = {
        select: () => query,
        eq: () => query,
        in(field, values) { data = data.filter(row => values.includes(row[field])); return query; },
        then(resolve) { return Promise.resolve({ data }).then(resolve); },
        single: async () => ({ data: data[0] }),
        maybeSingle: async () => ({ data: data[0] }),
        update(value) { writes.push([name, value]); return query; },
      };
      return query;
    },
    async rpc(name, args) {
      calls.push([name, args]);
      if (name === 'resolve_user_equipment_inventory') {
        return { error: { code: 'PGRST202', message: 'Fixture: missing inventory RPC' } };
      }
      assert.equal(name, 'c4_swap_session_exercise_v3');
      return { data: { status: 'NO_SAFE_SWAP' } };
    },
  };
  return { client, reads, writes, calls };
}

async function run() {
  for (const environment of ['HOME', 'BOX', 'GYM', 'OUTDOOR', 'UNKNOWN']) {
    const coach = fixtureClient(environment);
    const generate = loadHandler('coach-handler', coach.client);
    const failed = await generate(post({ environment_code: environment, available_equipment: ['E03'] }));
    assert.equal(failed.status, 400);
    assert.equal(coach.calls[0][1].p_environment_code, environment);
    const legacyFallback = environment === 'HOME' || environment === 'UNKNOWN';
    assert.equal(coach.calls.length, legacyFallback ? 2 : 1);
    if (legacyFallback) assert.equal(Object.hasOwn(coach.calls[1][1], 'p_environment_code'), false);

    const swap = fixtureClient(environment);
    const adapt = loadHandler('generate-workout', swap.client);
    const result = await adapt(post({ session_exercise_id: 'station', adaptation_reason: 'equipment' }));
    const body = await result.json();
    if (environment === 'UNKNOWN') {
      assert.ok(swap.reads.includes('user_equipment_inventory'));
      assert.deepEqual(Array.from(swap.writes[0][1].available_equipment), ['Aucun']);
      assert.equal(body.status, 'NO_SAFE_SWAP');
    } else {
      assert.equal(result.status, 409);
      assert.equal(body.code, 'EQUIPMENT_SELECTION_REQUIRED');
      assert.equal(swap.reads.includes('user_equipment_inventory'), false);
      assert.deepEqual(swap.writes, []);
      assert.deepEqual(swap.calls, []);
    }
  }
  console.log('PASS actual Edge handlers: missing RPC and empty session equipment in four venues and UNKNOWN');

  const catalogue = require('../supabase/qualification/catalogue-v23.json');
  const constrained = catalogue.items.flatMap(exercise => (exercise.sport?.environment_requirements ?? [])
    .map(requirement => ({ exerciseId: exercise.id, requirement })));
  assert.equal(constrained.length, 9);
  for (const entry of constrained) {
    const swap = fixtureClient('HOME', entry);
    const adapt = loadHandler('generate-workout', swap.client);
    const result = await adapt(post({ session_exercise_id: 'station', adaptation_reason: 'environment' }));
    assert.equal((await result.json()).status, 'NO_SAFE_SWAP');
    const stored = swap.writes[0][1].planning_context_json.runtime_environment;
    assert.deepEqual(Array.from(stored.unavailable_requirements), [entry.requirement]);
    assert.equal(stored.scope, 'current_session_only');
    assert.ok(swap.calls.length > 0);
    assert.ok(swap.calls.every(([, args]) => args.p_excluded_exercise_ids.includes(entry.exerciseId)));
  }
  console.log('PASS actual Edge handler: all nine physical requirements recorded before candidate selection');
}

run().catch(error => { console.error(error); process.exitCode = 1; });
