const assert = require('node:assert/strict');
const fs = require('node:fs/promises');
const path = require('node:path');
const { chromium } = require(process.env.UGEROD_QA_PLAYWRIGHT ?? 'playwright-core');
const { movement, openPlayer, workout } = require('./session.cjs');

const artifacts = process.env.UGEROD_QA_ARTIFACTS;
const purpose = 'Tes réponses m’aident à adapter tes prochaines séances à ton niveau et à ta récupération.';
async function capture(page, name) {
  if (!artifacts) return;
  await fs.mkdir(artifacts, { recursive: true });
  await page.screenshot({ path: path.join(artifacts, name + '.png') });
}

async function cardioCompletion(browser, theme) {
  const block = {
    block_key: 'cardio',
    block_name: 'Cardio',
    mechanic: 'CARDIO_CONTINUOUS',
    mechanic_json: { mechanic_key: 'CARDIO_CONTINUOUS', parameters: { duration_seconds: 24 } },
    exercises: [{ ...movement('EX501', 'Rameur', 1), tracking_modes: ['time', 'distance'],
      prescription: { duration_seconds: 24 } }],
  };
  let saves = 0;
  let committed = 0;
  let releaseAnalysis;
  const analysis = new Promise((resolve) => { releaseAnalysis = resolve; });
  const row = workout('GYM', [block]);
  const { page, context, calls, errors } = await openPlayer(browser, {
    place: 'GYM', theme, width: theme === 'dark' ? 390 : 320, row, motion: theme === 'dark' ? 'no-preference' : 'reduce',
    respond: async (endpoint, request) => {
      if (endpoint === 'complete_workout_session_v2') {
        saves += 1;
        if (!committed) {
          committed += 1;
          row.status = 'completed';
          return { status: 503, body: { message: 'Réponse de sauvegarde interrompue (test)' } };
        }
        return { body: { status: 'ALREADY_COMPLETED', completed_at: new Date().toISOString() } };
      }
      if (endpoint === 'run_capability_live_session') {
        await analysis;
        return { status: 503, body: { message: 'Analyse indisponible (test)' } };
      }
      if (endpoint === 'd_finalize_weekly_session') return { body: { status: 'OK' } };
    },
  });
  const button = (label) => page.getByRole('button', { name: label, exact: true });
  const questionOne = page.getByRole('heading', { name: 'Comment as-tu trouvé la séance ?' });
  const questionTwo = page.getByRole('heading', { name: 'Comment te sens-tu physiquement ?' });
  try {
    await page.clock.install();
    await button('Démarrer le cardio').click();
    await page.clock.fastForward(11000);
    await button('Terminer le cardio').click();
    await page.getByRole('textbox', { name: 'Distance affichée par la machine (m)' }).fill('185');
    await button('Valider le bloc cardio').click();
    await questionOne.waitFor();
    assert.equal(await questionTwo.count(), 0);
    assert.equal(await page.getByRole('button', { pressed: true }).count(), 0);
    await page.getByText(purpose, { exact: true }).waitFor();
    assert.equal(saves, 0);
    await capture(page, `fin-question-1-${theme}`);

    await button('Bien dosée').click();
    await questionTwo.waitFor();
    assert.equal(await questionOne.count(), 0);
    assert.equal(await page.getByRole('button', { pressed: true }).count(), 0);
    await capture(page, `fin-question-2-${theme}`);

    await button('Question précédente').click();
    await questionOne.waitFor();
    assert.equal(await button('Bien dosée').getAttribute('aria-pressed'), 'true');
    await button('Difficile').click();
    await button('En forme').click();
    assert.equal(await page.getByText('Compléter mes données', { exact: true }).count(), 0);
    assert.equal(await page.getByText('Dernière étape du WOD', { exact: true }).count(), 0);
    const save = button('Enregistrer et voir mon débrief');
    // Simulate two activations before React can repaint the disabled control.
    await save.evaluate((node) => { node.click(); node.click(); });
    await page.getByText('Réponse de sauvegarde interrompue (test)', { exact: true }).waitFor();
    assert.equal(saves, 1);
    assert.equal(calls.filter(({ endpoint }) => endpoint === 'run_capability_live_session').length, 0);
    assert.equal(await page.getByRole('heading', { name: 'Séance enregistrée' }).count(), 0);
    await capture(page, `fin-erreur-sauvegarde-${theme}`);

    await button('Réessayer l’enregistrement').click();
    await page.getByRole('heading', { name: 'Séance enregistrée' }).waitFor();
    await capture(page, `fin-enregistree-${theme}`);
    const submissions = calls.filter(({ endpoint }) => endpoint === 'complete_workout_session_v2');
    assert.equal(submissions.length, 2);
    assert.equal(committed, 1);
    assert.deepEqual(submissions[0].body, submissions[1].body);
    assert.equal(submissions[1].body.p_global_rpe, 8);
    assert.equal(submissions[1].body.p_post_workout_feeling, 8);
    const [result] = submissions[1].body.p_exercises;
    assert.equal(result.user_execution_status, 'adapted');
    assert.equal(result.duration_seconds, 11);
    assert.equal(result.distance_meters, 185);

    releaseAnalysis();
    await page.waitForURL(/workout\/debrief/);
    assert.equal(saves, 2);
    assert.deepEqual(errors, []);
    console.log(`PASS Fin de séance ${theme}, questions successives, mesures conservées, retry identique et débrief malgré l’échec d’analyse simulé`);
  } finally { releaseAnalysis(); await context.close(); }
}

async function progressiveCompletion(browser) {
  const block = {
    block_key: 'wod', block_name: 'WOD', duration_minutes: 2, mechanic: 'PROGRESSIVE_INTERVAL',
    mechanic_json: { mechanic_key: 'PROGRESSIVE_INTERVAL', parameters: { interval_seconds: 20, time_limit_seconds: 120 } },
    exercises: [{
      ...movement('QA-PROGRESSIVE', 'Premier mouvement', 1),
      prescription: { execution_target_reps: 6, reps_min: 6, mechanic_overlay: { start_reps: 6, increment_reps: 2 } },
    }],
  };
  const row = { ...workout('HOME', [block]), wod_revealed_at: new Date().toISOString() };
  const { page, context, calls, errors } = await openPlayer(browser, {
    place: 'HOME', theme: 'dark', width: 390, row,
    respond: (endpoint) => {
      if (endpoint === 'mark_wod_started') {
        row.wod_started_at = new Date().toISOString();
        return { body: { status: 'WOD_STARTED', wod_started_at: row.wod_started_at } };
      }
      if (endpoint === 'complete_workout_session_v2') return { body: { status: 'COMPLETED', completed_at: new Date().toISOString() } };
      if (['run_capability_live_session', 'apply_session_protocol_observation', 'd_finalize_weekly_session'].includes(endpoint)) return { body: { status: 'OK' } };
    },
  });
  const button = (label) => page.getByRole('button', { name: label, exact: true });
  try {
    await page.clock.install();
    await button('Démarrer le WOD').click();
    await page.clock.fastForward(23000);
    await button('Échec / arrêter ici').click();
    await page.getByText('Terminer la séance', { exact: true }).click();
    await button('Difficile').click();
    await button('Fatigué').click();
    await page.getByText('Dernière étape du WOD', { exact: true }).waitFor();
    const partial = page.getByRole('textbox', { name: 'Répétitions réalisées · Premier mouvement' });
    assert.equal(await partial.inputValue(), '');
    await partial.fill('3');
    await button('Enregistrer et voir mon débrief').click();
    await page.waitForURL(/workout\/debrief/);
    const data = calls.find(({ endpoint }) => endpoint === 'complete_workout_session_v2')?.body;
    assert.equal(data.p_global_rpe, 8);
    assert.equal(data.p_post_workout_feeling, 4);
    assert.equal(data.p_protocol_outcome.failed_stage, 2);
    assert.deepEqual(data.p_protocol_outcome.partial_reps_by_exercise, { 'QA-PROGRESSIVE': 3 });
    assert.deepEqual(errors, []);
    console.log('PASS Fin WOD progressif, complément conditionnel vide, résultat déclaré et étape exacte transmis au moteur');
  } finally { await context.close(); }
}

async function main() {
  const browser = await chromium.launch({
    executablePath: process.env.UGEROD_QA_CHROMIUM ?? '/usr/bin/chromium',
    args: ['--no-sandbox', '--disable-dev-shm-usage'],
  });
  try {
    await cardioCompletion(browser, 'dark');
    await cardioCompletion(browser, 'light');
    await progressiveCompletion(browser);
  } finally { await browser.close(); }
}

main().catch((error) => { console.error(error); process.exitCode = 1; });
