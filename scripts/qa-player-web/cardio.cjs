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

async function cardio(browser, { place, mechanic, theme, parameters, modes, nextBlock }) {
  const block = {
    block_key: 'cardio',
    block_name: 'Cardio',
    duration_minutes: 4,
    mechanic,
    mechanic_json: { mechanic_key: mechanic, parameters },
    exercises: [{ ...movement('QA-CARDIO', place === 'GYM' ? 'Machine de cardio' : 'Course sur terrain plat', 1),
      tracking_modes: modes, prescription: { duration_seconds: parameters.duration_seconds } }],
  };
  if (mechanic === 'CARDIO_MIXED_INTERVALS') block.exercises.push(movement('QA-SUPPORT', 'Mouvement de soutien', 2));
  const blocks = nextBlock ? [block, nextBlock] : [block];
  const state = await openPlayer(browser, { place, theme, width: 390, row: workout(place, blocks) });
  await state.page.clock.install();
  return { ...state, button: (label) => state.page.getByRole('button', { name: label, exact: true }) };
}

async function gymContinuous(browser) {
  const { page, context, errors, button } = await cardio(browser, {
    place: 'GYM', mechanic: 'CARDIO_CONTINUOUS', theme: 'light', modes: ['time'],
    parameters: { duration_seconds: 45, protocol_family: 'CONTINUOUS' },
    nextBlock: { block_key: 'strength', block_name: 'Renforcement', duration_minutes: 4,
      exercises: [movement('QA-STRENGTH', 'Tirage horizontal', 3)] },
  });
  const chrono = page.getByRole('timer');
  try {
    assert.equal(await chrono.innerText(), '0:45');
    await button('Démarrer le cardio').click();
    await page.clock.fastForward(11000);
    await button('Mettre le cardio en pause').click();
    assert.equal(await chrono.innerText(), '0:11');
    await page.clock.fastForward(5000);
    assert.equal(await chrono.innerText(), '0:11');
    await capture(page, 'cardio-salle-continu-pause-clair');
    await button('Terminer le cardio').click();
    await page.getByText('Résultat', { exact: true }).waitFor();
    assert.equal(await page.getByRole('textbox').count(), 0, 'machine sans contrat distance ni calories');
    await button('Valider le bloc cardio').click();
    await page.getByRole('heading', { name: 'Renforcement' }).waitFor();
    assert.equal(await page.getByRole('progressbar', { name: 'Progression de la séance' }).getAttribute('aria-valuenow'), '1');
    assert.deepEqual(errors, []);
    console.log('PASS Cardio Salle continu, chrono + pause, métriques indisponibles masquées et passage au renforcement');
  } finally { await context.close(); }
}

async function gymIntervals(browser, mechanic) {
  const mixed = mechanic === 'CARDIO_MIXED_INTERVALS';
  const { page, context, errors, button } = await cardio(browser, {
    place: 'GYM', mechanic, theme: 'dark', modes: ['time', 'distance', 'calories'],
    parameters: mixed
      ? { duration_seconds: 40, machine_seconds: 10, support_seconds: 10, repeats: 2 }
      : { duration_seconds: 40, work_seconds: 10, recovery_seconds: 10, repeats: 2 },
  });
  try {
    await button('Démarrer le cardio').click();
    await page.clock.fastForward(10000);
    const label = mixed ? 'EXERCICE' : 'RÉCUPÉRATION';
    await page.getByText(label, { exact: true }).waitFor();
    await capture(page, mixed ? 'cardio-salle-mixte-sombre' : 'cardio-salle-intervalles-sombre');
    await button('Terminer le cardio').click();
    assert.equal(await page.getByRole('textbox', { name: 'Distance affichée par la machine (m)' }).inputValue(), '');
    assert.equal(await page.getByRole('textbox', { name: 'Calories affichées par la machine' }).inputValue(), '');
    assert.deepEqual(errors, []);
    console.log(`PASS ${mechanic} Salle, transition automatique et seules mesures disponibles proposées`);
  } finally { await context.close(); }
}

async function outdoor(browser) {
  const { page, context, errors, button } = await cardio(browser, {
    place: 'OUTDOOR', mechanic: 'RUN_INTERVALS', theme: 'light', modes: ['time', 'distance'],
    parameters: { duration_seconds: 240, work_seconds: 60, recovery_seconds: 60, repeats: 2 },
  });
  try {
    await button('Démarrer la course').click();
    await page.clock.fastForward(60000);
    await page.getByText('RÉCUPÉRATION · 1/2', { exact: true }).waitFor();
    await page.getByText('À suivre · Course 2/2', { exact: true }).waitFor();
    assert.equal(await page.getByText(/Allure moyenne/).count(), 0);
    await page.getByRole('textbox', { name: 'Distance mesurée (m)' }).fill('200');
    await button('Mettre la course en pause').click();
    await page.getByText('Allure moyenne · 5:00 min/km', { exact: true }).waitFor();
    await capture(page, 'cardio-exterieur-allure-clair');
    await button('Reprendre la course').click();
    await page.clock.fastForward(60000);
    await page.getByText('EFFORT · 2/2', { exact: true }).waitFor();
    assert.deepEqual(errors, []);
    console.log('PASS Extérieur, reprise d’intervalle et allure uniquement avec temps et distance saisis');
  } finally { await context.close(); }
}

async function main() {
  const browser = await chromium.launch({
    executablePath: process.env.UGEROD_QA_CHROMIUM ?? '/usr/bin/chromium',
    args: ['--no-sandbox', '--disable-dev-shm-usage'],
  });
  try {
    await gymContinuous(browser);
    await gymIntervals(browser, 'CARDIO_INTERVALS');
    await gymIntervals(browser, 'CARDIO_MIXED_INTERVALS');
    await outdoor(browser);
  } finally { await browser.close(); }
}

main().catch((error) => { console.error(error); process.exitCode = 1; });
