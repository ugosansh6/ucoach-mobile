const assert = require('node:assert/strict');
const fs = require('node:fs/promises');
const path = require('node:path');
const { chromium } = require(process.env.UGEROD_QA_PLAYWRIGHT ?? 'playwright-core');
const { movement, openPlayer, workout } = require('./session.cjs');

const artifacts = process.env.UGEROD_QA_ARTIFACTS;
async function capture(page, name) {
  if (!artifacts) return;
  await fs.mkdir(artifacts, { recursive: true });
  await page.screenshot({ path: path.join(artifacts, name + '.png') });
}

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

async function startWod(browser, place, theme, block) {
  const started = Date.now();
  const row = { ...workout(place, [block]), wod_revealed_at: new Date(started - 1000).toISOString() };
  const state = await openPlayer(browser, {
    place, theme, width: 390, row,
    respond: (endpoint) => {
      if (endpoint === 'mark_wod_started') {
        row.wod_started_at = new Date(started).toISOString();
        return { body: { status: 'WOD_STARTED', wod_started_at: row.wod_started_at } };
      }
    },
  });
  const button = (label) => state.page.getByRole('button', { name: label, exact: true });
  await state.page.clock.install();
  await button('Démarrer le WOD').click();
  await button('Vue mouvement').waitFor();
  return { ...state, button, timer: state.page.getByRole('timer') };
}

async function continuous(browser, mechanic, place, theme) {
  const { page, context, calls, errors, button, timer } = await startWod(
    browser, place, theme, wodBlock(mechanic, { time_cap_seconds: 90, duration_seconds: 90, rounds: 2 }),
  );
  try {
    await page.clock.fastForward(7000);
    const before = await timer.innerText();
    await button('Vue mouvement').click();
    assert.equal(await button('Vue mouvement').getAttribute('aria-pressed'), 'true');
    assert.equal(await timer.innerText(), before);
    await button('Mouvement suivant').click();
    await page.getByText('Deuxième exercice', { exact: true }).waitFor();
    assert.equal(await button('Exercice terminé').count(), 0, 'grouped WOD validates a round');
    await button('Description').click();
    await page.clock.fastForward(6000);
    assert.notEqual(await timer.innerText(), before);
    assert.equal(await page.getByText('En pause', { exact: true }).count(), 0);
    await button('Masquer la description').click();
    await capture(page, `wod-${mechanic.toLowerCase()}-mouvement-${theme}`);
    const after = await timer.innerText();
    await button('Vue liste').click();
    assert.equal(await button('Vue liste').getAttribute('aria-pressed'), 'true');
    assert.equal(await timer.innerText(), after);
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

async function main() {
  const browser = await chromium.launch({
    executablePath: process.env.UGEROD_QA_CHROMIUM ?? '/usr/bin/chromium',
    args: ['--no-sandbox', '--disable-dev-shm-usage'],
  });
  try {
    await continuous(browser, 'AMRAP', 'HOME', 'dark');
    await continuous(browser, 'FOR_TIME', 'BOX', 'light');
    await circuit(browser);
  } finally {
    await browser.close();
  }
}

main().catch((error) => { console.error(error); process.exitCode = 1; });
