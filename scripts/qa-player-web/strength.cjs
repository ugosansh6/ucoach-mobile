const assert = require('node:assert/strict');
const { chromium } = require(process.env.UGEROD_QA_PLAYWRIGHT ?? 'playwright-core');
const { capture, movement, openPlayer, workout } = require('./session.cjs');

async function strength(browser, mechanic, theme) {
  const block = {
    block_key: 'strength', block_name: mechanic === 'CIRCUIT' ? 'Circuit' : mechanic === 'SUPERSETS' ? 'Superset' : 'Renforcement',
    duration_minutes: 8, mechanic,
    mechanic_json: { mechanic_key: mechanic, parameters: { sets: 3, rounds: 3, rest_seconds: 4 } },
    exercises: [
      { ...movement('QA-STRENGTH', 'Tirage horizontal', 1), group_key: 'A', tracking_modes: ['reps', 'load'],
        prescription: { sets: 3, execution_target_reps: 8, rest_between_sets_seconds: 4 } },
      { ...movement('EX111', 'Swing', 2), group_key: 'A', prescription: { sets: 3, execution_target_reps: 5 } },
    ],
  };
  const { page, context, errors } = await openPlayer(browser, {
    place: 'GYM', theme, width: 390, row: workout('GYM', [block]),
  });
  const title = page.getByRole('heading', { name: block.block_name });
  const series = mechanic === 'CIRCUIT' ? 'Tour' : 'Série';
  try {
    await title.waitFor();
    assert.equal(await page.getByRole('textbox', { name: 'Charge (kg)', exact: true }).first().inputValue(), '');
    const counter = page.getByText('Exercice 1/2', { exact: true });
    const set = page.getByText(series + ' 1/3', { exact: true }).first();
    assert.equal((await counter.boundingBox()).y, (await set.boundingBox()).y);
    if (mechanic === 'CIRCUIT') {
      await page.waitForFunction(() => Array.from(document.images).some((img) => img.complete && img.naturalWidth > 0 && img.src.includes('EX111')));
    }
    await page.getByRole('textbox', { name: 'Charge (kg)', exact: true }).first().fill('24');
    const firstSet = page.getByRole('checkbox', { name: series + ' 1', exact: true });
    await firstSet.check();
    await page.getByRole('heading', { name: 'Récupération' }).waitFor();
    await page.getByText('À suivre · ' + series.toLowerCase() + ' 2', { exact: true }).waitFor();
    await capture(page, `renforcement-${mechanic.toLowerCase()}-${theme}`);
    await page.getByRole('button', { name: 'Écourter le repos' }).click();
    assert.equal(await firstSet.isChecked(), true);
    await firstSet.uncheck();
    assert.equal(await firstSet.isChecked(), false);
    assert.equal(await page.getByRole('textbox', { name: 'Charge (kg)', exact: true }).first().inputValue(), '24');
    assert.deepEqual(errors, []);
    console.log(`PASS ${mechanic} Salle ${theme}, compteurs, charge réelle, validation, annulation et prochain travail lors du repos`);
  } finally { await context.close(); }
}

async function transition(browser) {
  const blocks = [
    { block_key: 'transition', block_name: 'Transition', exercises: [movement('QA-TRANSITION', 'Retour au calme', 1)] },
    { block_key: 'skill', block_name: 'Skill', exercises: [movement('QA-SKILL', 'Travail technique', 2)] },
  ];
  const { page, context, errors } = await openPlayer(browser, {
    place: 'OUTDOOR', theme: 'dark', width: 390, row: workout('OUTDOOR', blocks),
  });
  try {
    await page.getByText('À suivre · Skill', { exact: true }).waitFor();
    assert.equal(await page.getByRole('timer').count(), 0, 'no invented countdown');
    await page.getByText('Réalisé · terminer le bloc', { exact: true }).click();
    await page.getByRole('heading', { name: 'Skill' }).waitFor();
    const progress = page.getByRole('progressbar', { name: 'Progression de la séance' });
    assert.equal(await progress.getAttribute('aria-valuenow'), '1');
    assert.deepEqual(errors, []);
    console.log('PASS Transition existante Extérieur, prochain bloc annoncé, passage explicite et progression');
  } finally { await context.close(); }
}

async function main() {
  const browser = await chromium.launch({
    executablePath: process.env.UGEROD_QA_CHROMIUM ?? '/usr/bin/chromium',
    args: ['--no-sandbox', '--disable-dev-shm-usage'],
  });
  try {
    await strength(browser, 'SETS_REPS', 'light');
    await strength(browser, 'SUPERSETS', 'dark');
    await strength(browser, 'CIRCUIT', 'light');
    await transition(browser);
  } finally { await browser.close(); }
}

main().catch((error) => { console.error(error); process.exitCode = 1; });
