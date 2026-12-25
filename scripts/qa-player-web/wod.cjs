const assert = require('node:assert/strict');
const { chromium } = require(process.env.UGEROD_QA_PLAYWRIGHT ?? 'playwright-core');
const { capture, movement, openPlayer, workout } = require('./session.cjs');


function wodBlock(mechanic, parameters) {
  return {
    block_key: 'wod',
    block_name: 'WOD',
    duration_minutes: 5,
    mechanic,
    mechanic_json: { mechanic_key: mechanic, parameters },
    exercises: [
      { ...movement('EX111', 'Swing', 1), prescription: { execution_target_reps: 8, reps_min: 8 } },
      { ...movement('QA-SECOND', 'Deuxième exercice', 2), prescription: { execution_target_reps: 5, reps_min: 5 } },
    ],
  };
}

function clockValue(value) {
  const [minutes, seconds] = value.split(':').map(Number);
  return minutes * 60 + seconds;
}

async function switchWhileRunning(button, timer, view, mechanic) {
  const started = Date.now();
  const before = clockValue(await timer.innerText());
  await button(view).click();
  assert.equal(await button(view).getAttribute('aria-pressed'), 'true');
  const after = clockValue(await timer.innerText());
  const moved = mechanic === 'AMRAP' ? before - after : after - before;
  assert.ok(moved >= 0 && moved <= Math.ceil((Date.now() - started) / 1000) + 1,
    `${view} must preserve the live clock (${before} → ${after})`);
}

async function startWod(browser, place, theme, block, composer = false) {
  const started = Date.now();
  const row = { ...workout(place, [block]), wod_revealed_at: new Date(started - 1000).toISOString() };
  if (composer) row.generated_workout.meta.source = 'w11_composer';
  let checkpoint = null;
  let revision = 0;
  const state = await openPlayer(browser, {
    place, theme, width: 390, row,
    respond: (endpoint, request) => {
      if (endpoint === 'mark_wod_started') {
        row.wod_started_at = new Date(started).toISOString();
        return { body: { status: 'WOD_STARTED', wod_started_at: row.wod_started_at } };
      }
      if (endpoint === 'composer_player_progress_read_v1') {
        return { body: { status: 'READY', contract_key: 'qa-wod', revision, progress: checkpoint, closed: false } };
      }
      if (endpoint === 'composer_player_progress_save_v1') {
        const input = request.postDataJSON();
        assert.equal(input.p_expected_revision, revision);
        checkpoint = input.p_progress;
        revision += 1;
        return { body: { status: 'SAVED', revision } };
      }
    },
  });
  const button = (label) => state.page.getByRole('button', { name: label, exact: true });
  await state.page.clock.install();
  await button('Démarrer le WOD').click();
  await button('Vue mouvement').waitFor();
  return { ...state, button, timer: state.page.getByRole('timer'), checkpoint: () => checkpoint };
}

async function continuous(browser, mechanic, place, theme) {
  const { page, context, calls, errors, button, timer } = await startWod(
    browser, place, theme, wodBlock(mechanic, { time_cap_seconds: 90, duration_seconds: 90, rounds: 2 }),
  );
  try {
    await page.clock.fastForward(7000);
    const before = await timer.innerText();
    await switchWhileRunning(button, timer, 'Vue mouvement', mechanic);
    await button('Mouvement suivant').click();
    await page.getByText('Deuxième exercice', { exact: true }).waitFor();
    assert.equal(await button('Exercice terminé').count(), 0, 'grouped WOD validates a round');
    await button('Description').click();
    await page.clock.fastForward(6000);
    assert.notEqual(await timer.innerText(), before);
    assert.equal(await page.getByText('En pause', { exact: true }).count(), 0);
    await button('Masquer la description').click();
    await capture(page, `wod-${mechanic.toLowerCase()}-mouvement-${theme}`);
    await switchWhileRunning(button, timer, 'Vue liste', mechanic);
    await page.getByText('American Kettlebell Swing', { exact: true }).waitFor();
    await capture(page, `wod-${mechanic.toLowerCase()}-liste-${theme}`);
    await button('Tour terminé').click();
    await page.getByText(mechanic === 'AMRAP' ? '1' : '1 / 2', { exact: true }).waitFor();
    await button('Mettre le WOD en pause').click();
    const pausedAt = await timer.innerText();
    await button('Vue mouvement').click();
    await page.clock.fastForward(7000);
    assert.equal(await timer.innerText(), pausedAt);
    await page.getByText('En pause', { exact: true }).waitFor();
    await button('Reprendre le WOD').click();
    await page.clock.fastForward(2000);
    assert.notEqual(await timer.innerText(), pausedAt);
    assert.equal(calls.filter(({ endpoint }) => endpoint === 'mark_wod_started').length, 1);
    assert.deepEqual(errors, []);
    console.log(`PASS ${mechanic} ${place} ${theme}, deux vues, consultation continue, validation par tour et reprise explicite`);
  } finally { await context.close(); }
}

async function circuit(browser) {
  const { page, context, errors, button, timer } = await startWod(
    browser, 'GYM', 'dark', wodBlock('CIRCUIT', { rounds: 2, rest_between_rounds_seconds: 4 }),
  );
  try {
    await button('Tour terminé').click();
    await page.getByText('Récupération', { exact: true }).waitFor();
    await page.getByText('À suivre · American Kettlebell Swing', { exact: true }).waitFor();
    assert.equal(await timer.innerText(), '0:04');
    assert.ok(await button('Tour terminé').isDisabled());
    await button('Vue mouvement').click();
    await page.clock.fastForward(4000);
    await button('Tour terminé').waitFor();
    assert.equal(await button('Tour terminé').isDisabled(), false);
    await button('Tour terminé').click();
    await page.getByText('WOD terminé', { exact: true }).waitFor();
    assert.deepEqual(errors, []);
    console.log('PASS Circuit Salle, départ, récupération prescrite, visualisation et deux tours validés');
  } finally { await context.close(); }
}

async function composerResume(browser) {
  const { page, context, calls, errors, button, timer, checkpoint } = await startWod(
    browser, 'BOX', 'light', wodBlock('FOR_TIME', { time_cap_seconds: 90, rounds: 2 }), true,
  );
  try {
    await page.clock.fastForward(8000);
    await button('Tour terminé').click();
    await button('Mettre le WOD en pause').click();
    await button('Vue mouvement').click();
    const frozenTime = await timer.innerText();
    if (!checkpoint()?.wodRuntime?.paused) {
      const response = page.waitForResponse((response) => response.url().endsWith('/composer_player_progress_save_v1') &&
        response.request().postDataJSON().p_progress.wodRuntime?.paused);
      await page.clock.fastForward(1000);
      await response;
    }
    assert.equal(checkpoint().wodRuntime.completedRounds, 1);
    assert.equal(checkpoint().wodRuntime.paused, true);
    await page.reload();
    await button('Reprendre le WOD').waitFor();
    assert.equal(await timer.innerText(), frozenTime);
    await page.getByText('1 / 2', { exact: true }).waitFor();
    await button('Vue mouvement').click();
    await button('Vue liste').click();
    assert.equal(await timer.innerText(), frozenTime);
    assert.equal(calls.filter(({ endpoint }) => endpoint === 'mark_wod_started').length, 1);
    assert.deepEqual(errors, []);
    console.log('PASS Reprise Composer Box sur checkpoint, chrono en pause et tour réalisé conservés après rechargement');
  } finally { await context.close(); }
}

async function main() {
  const browser = await chromium.launch({
    executablePath: process.env.UGEROD_QA_CHROMIUM ?? '/usr/bin/chromium',
    args: ['--no-sandbox', '--disable-dev-shm-usage'],
  });
  try {
    await continuous(browser, 'AMRAP', 'HOME', 'dark');
    await continuous(browser, 'FOR_TIME', 'BOX', 'light');
    await circuit(browser);
    await composerResume(browser);
  } finally {
    await browser.close();
  }
}

main().catch((error) => { console.error(error); process.exitCode = 1; });
