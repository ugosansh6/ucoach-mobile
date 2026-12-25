const assert = require('node:assert/strict');
const { chromium } = require(process.env.UGEROD_QA_PLAYWRIGHT ?? 'playwright-core');
const { capture, movement, openPlayer, workout } = require('./session.cjs');


async function tabata(browser, place, theme) {
  const block = {
    block_key: 'tabata',
    block_name: 'Tabata',
    duration_minutes: 4,
    rounds: 8,
    work_seconds: 20,
    rest_seconds: 10,
    exercises: [movement('EX111', 'Swing', 1), movement('QA-SECOND', 'Mouvement suivant', 2)],
  };
  const { page, context, errors } = await openPlayer(browser, {
    place, theme, width: 390, row: workout(place, [block]),
  });
  const timer = page.getByRole('timer');
  const label = (name) => page.getByText(name, { exact: true });
  try {
    await page.clock.install();
    await page.getByRole('button', { name: 'Démarrer le Tabata' }).click();
    await label('Effort').waitFor();
    assert.equal(await timer.innerText(), '20');
    await label('Exercice suivant').waitFor();
    await capture(page, `tabata-effort-${theme}`);
    await page.clock.fastForward(11000);
    await page.getByRole('button', { name: 'Pause', exact: true }).click();
    await label('En pause').waitFor();
    const paused = Number(await timer.innerText());
    assert.ok(paused >= 7 && paused <= 9);
    await page.clock.fastForward(6000);
    assert.equal(Number(await timer.innerText()), paused);
    await capture(page, `tabata-pause-${theme}`);
    await page.getByRole('button', { name: 'Reprendre', exact: true }).click();
    await page.clock.fastForward(paused * 1000);
    await label('Récupération').waitFor();
    await label('À venir').waitFor();
    assert.equal(await timer.innerText(), '10');
    await capture(page, `tabata-recuperation-${theme}`);
    await page.clock.fastForward(10000);
    await label('Effort').waitFor();
    await label('Tour 2 / 8').waitFor();
    assert.equal(await timer.innerText(), '20');
    assert.deepEqual(errors, []);
    console.log(`PASS Tabata ${place} ${theme}, effort → pause/reprise → récupération → exercice et tour suivants`);
  } finally { await context.close(); }
}

async function skill(browser) {
  const block = {
    block_key: 'skill',
    block_name: 'Skill',
    duration_minutes: 8,
    exercises: [
      {
        ...movement('QA-SKILL', 'Équilibre sur un bras avec assistance et nom de mouvement long', 1),
        tracking_modes: ['time', 'assistance'],
        prescription: { sets: 2, execution_target_duration_seconds: 20, duration_semantics: 'per_side',
          execution_side_mode: 'successive', rest_between_sides_seconds: 4, assistance_kg: 15 },
      },
      movement('QA-SECOND', 'Mouvement de répétitions', 2),
    ],
  };
  const { page, context, errors } = await openPlayer(browser, {
    place: 'GYM', theme: 'light', width: 320, row: workout('GYM', [block]),
  });
  const text = (value) => page.getByText(value, { exact: true });
  try {
    await text('20 secondes / côté').waitFor();
    await text('Côté gauche').waitFor();
    const exercise = await text('Exercice 1/2').boundingBox();
    const series = await text('Série 1/2').boundingBox();
    assert.equal(exercise.y, series.y);
    assert.equal(await page.getByRole('textbox', { name: 'Poids d’assistance facultatif (kg)' }).inputValue(), '');
    assert.equal(await page.getByLabel('Galerie des illustrations').count(), 0);
    await page.getByRole('button', { name: 'Description', exact: true }).click();
    await text('Garde le tronc stable.').waitFor();
    await page.getByRole('button', { name: 'Masquer la description' }).click();
    await capture(page, 'skill-maintien-clair-320');
    await page.clock.install();
    await page.getByRole('button', { name: 'Lancer le chrono' }).click();
    await page.clock.fastForward(6000);
    await text('Maintien').waitFor();
    await page.getByRole('button', { name: 'Description', exact: true }).click();
    await page.clock.fastForward(3500);
    await text('Maintien').waitFor();
    await page.clock.fastForward(1800);
    await text('En pause').waitFor();
    const timer = page.getByRole('timer');
    const pausedAt = await timer.innerText();
    await page.getByRole('button', { name: 'Masquer la description' }).click();
    await page.clock.fastForward(6000);
    assert.equal(await timer.innerText(), pausedAt);
    await page.getByRole('button', { name: 'Reprendre le chrono' }).click();
    await page.clock.fastForward(20000);
    await text('Maintien terminé').waitFor();
    await page.getByRole('button', { name: 'Confirmer ce côté' }).click();
    await text('Récupération').waitFor();
    await text('À suivre · série 1/2 · côté droit').waitFor();
    await capture(page, 'skill-recuperation-cote-clair-320');
    await page.getByRole('button', { name: 'Écourter le repos' }).click();
    await text('Côté droit').waitFor();
    await text('Prêt').waitFor();
    assert.deepEqual(errors, []);
    console.log('PASS Skill Salle 320px, dose par côté, assistance vide, pause après consultation explicite, reprise et repos prescrit');
  } finally { await context.close(); }
}

async function main() {
  const browser = await chromium.launch({
    executablePath: process.env.UGEROD_QA_CHROMIUM ?? '/usr/bin/chromium',
    args: ['--no-sandbox', '--disable-dev-shm-usage'],
  });
  try {
    await tabata(browser, 'HOME', 'dark');
    await tabata(browser, 'BOX', 'light');
    await skill(browser);
  } finally { await browser.close(); }
}

main().catch((error) => { console.error(error); process.exitCode = 1; });
