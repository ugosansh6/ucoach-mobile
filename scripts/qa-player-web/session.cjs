const assert = require('node:assert/strict');
const fs = require('node:fs/promises');
const path = require('node:path');
const { chromium } = require(process.env.UGEROD_QA_PLAYWRIGHT ?? 'playwright-core');

const origin = new URL(process.env.UGEROD_QA_ORIGIN ?? 'http://127.0.0.1:3000/');
const artifacts = process.env.UGEROD_QA_ARTIFACTS;
const sessionId = '00000000-0000-0000-0000-000000000311';
const user = {
  id: '00000000-0000-0000-0000-000000000312',
  aud: 'authenticated',
  role: 'authenticated',
  app_metadata: {},
  user_metadata: {},
};
const encode = (value) => Buffer.from(JSON.stringify(value)).toString('base64url');
const token = {
  access_token: `${encode({ alg: 'HS256' })}.${encode({ sub: user.id, role: 'authenticated', exp: 2100000000 })}.fixture`,
  token_type: 'bearer',
  expires_at: 2100000000,
  expires_in: 36000,
  refresh_token: 'fixture-refresh',
  user,
};
const movement = (id, name, index) => ({
  exercise_id: id,
  session_exercise_id: `00000000-0000-0000-0001-${String(index).padStart(12, '0')}`,
  name,
  instructions: 'Garde le tronc stable.',
  tracking_modes: ['reps'],
  prescription: { reps: 6, sets: 2 },
});

async function capture(page, name) {
  if (!artifacts) return;
  await fs.mkdir(artifacts, { recursive: true });
  await page.screenshot({ path: path.join(artifacts, name + '.png') });
}

function workout(place, blocks) {
  return {
    id: sessionId,
    status: 'in_progress',
    started_at: new Date().toISOString(),
    planned_environment_code: place,
    duration_minutes: 20,
    generated_workout: { meta: { environment_code: place }, blocks },
  };
}

async function openPlayer(browser, { place, theme, width, row, motion = 'reduce', brokenMedia = false, respond }) {
  const context = await browser.newContext({
    viewport: { width, height: 844 },
    deviceScaleFactor: 1,
    isMobile: true,
    hasTouch: true,
    reducedMotion: motion,
    serviceWorkers: 'block',
  });
  const calls = [];
  await context.addInitScript(({ theme, token, storageKey }) => {
    localStorage.setItem('ugerod.ui.theme.mode.v1', theme);
    localStorage.setItem(storageKey, JSON.stringify(token));
  }, { theme, token, storageKey: process.env.UGEROD_QA_AUTH_KEY ?? `sb-${origin.hostname.split('.')[0]}-auth-token` });
  await context.route('**/*', async (route) => {
    const request = route.request();
    const url = new URL(request.url());
    const endpoint = url.pathname.split('/').at(-1);
    const json = (body, status = 200) => route.fulfill({ json: body, status });
    if (url.pathname.includes('/auth/v1/')) {
      return json(endpoint === 'user' ? user : token);
    }
    if (url.pathname.includes('/rest/v1/') || url.pathname.includes('/functions/v1/')) {
      calls.push({ endpoint, method: request.method(), body: request.postDataJSON() });
      if (endpoint === 'workout_sessions') return json(row);
      if (endpoint === 'exercises') return json(row.generated_workout.blocks.flatMap((block) =>
        block.exercises.map((exercise) => ({ id: exercise.exercise_id, name: exercise.name,
          instructions: exercise.instructions, tracking_modes: exercise.tracking_modes }))
      ));
      if (endpoint === 'workout_session_exercises') return json([]);
      const fixture = await respond?.(endpoint, request, row);
      if (fixture) return json(fixture.body, fixture.status);
      return json(endpoint.startsWith('load_') || url.pathname.includes('/rpc/') ? null : []);
    }
    if (url.hostname === 'raw.githubusercontent.com') {
      const file = decodeURIComponent(url.pathname).match(/\/assets\/exercices\/(EX111 American KB Swing\/EX111_(?:start|end|animation)\.webp)$/)?.[1];
      if (!file || brokenMedia) return route.fulfill({ status: 404 });
      return route.fulfill({ path: path.join(__dirname, '../../assets/exercices', file) });
    }
    if (url.origin === origin.origin) return route.continue();
    return route.abort();
  });
  const page = await context.newPage();
  page.setDefaultTimeout(15000);
  const errors = [];
  page.on('pageerror', (error) => errors.push(error.message));
  try {
    await page.goto(new URL(`workout/session?sessionId=${sessionId}`, origin).href, { waitUntil: 'domcontentloaded', timeout: 45000 });
    await page.getByRole('button', { name: 'Voir ma séance' }).waitFor();
    const close = page.getByRole('button', { name: 'Fermer le programme' });
    if (await close.isVisible()) await close.click();
  } catch (error) {
    console.error(await page.locator('body').innerText(), errors, calls.map(({ endpoint }) => endpoint));
    await context.close();
    throw error;
  }
  return { context, page, errors, calls, place };
}

async function checkHeader(browser, theme, place, width, { hasMedia, brokenMedia = false }) {
  const current = movement(hasMedia ? 'EX111' : 'QA-NO-MEDIA', 'Mouvement au nom particulièrement long et descriptif', 1);
  const blocks = [
    { block_key: 'unlock', block_name: 'Unlock', duration_minutes: 2, exercises: [current] },
    { block_key: 'warmup', block_name: 'Échauffement', duration_minutes: 4, exercises: [movement('EX033', 'Squat', 2)] },
  ];
  const { context, page, calls, errors } = await openPlayer(browser, { place, theme, width, row: workout(place, blocks), brokenMedia });
  try {
    const overview = page.getByRole('button', { name: 'Voir ma séance' });
    const progress = page.getByRole('progressbar', { name: 'Progression de la séance' });
    await overview.waitFor();
    assert.equal(await progress.getAttribute('aria-valuemax'), '2');
    assert.equal(await progress.getAttribute('aria-valuenow'), '0');
    const header = await overview.boundingBox();
    assert.ok(Math.abs((header.x + header.width / 2) - width / 2) < 3, 'Ma séance centered on screen');
    await page.getByLabel('UGEROD', { exact: true }).waitFor();
    if (hasMedia && !brokenMedia) {
      await page.getByLabel('Galerie des illustrations').waitFor();
      await page.waitForFunction(() => Array.from(document.images).some((img) => img.complete && img.naturalWidth > 0 && img.src.includes('EX111')));
    } else {
      await page.getByLabel('Galerie des illustrations').waitFor({ state: 'hidden' });
      assert.equal(await page.getByText('Visuel non disponible').count(), 0);
    }
    assert.equal(await page.evaluate(() => document.documentElement.scrollWidth), width);
    await capture(page, `socle-${place.toLowerCase()}-${theme}-${width}${brokenMedia ? '-media-indisponible' : ''}`);
    await overview.click();
    await page.getByRole('button', { name: 'Fermer le programme' }).click();
    assert.equal(await progress.getAttribute('aria-valuenow'), '0');
    assert.deepEqual(errors, []);
    assert.deepEqual(calls.filter(({ endpoint }) => /^(complete|swap|mark|recompile)_/.test(endpoint)), []);
    console.log(`PASS socle ${place} ${theme} ${width}px, média ${hasMedia && !brokenMedia ? 'présent' : 'absent'}, progression et retour du programme`);
  } finally {
    await context.close();
  }
}

async function main() {
  const browser = await chromium.launch({
    executablePath: process.env.UGEROD_QA_CHROMIUM ?? '/usr/bin/chromium',
    args: ['--no-sandbox', '--disable-dev-shm-usage'],
  });
  try {
    await checkHeader(browser, 'dark', 'HOME', 320, { hasMedia: true });
    await checkHeader(browser, 'light', 'GYM', 390, { hasMedia: false });
    await checkHeader(browser, 'light', 'BOX', 768, { hasMedia: true, brokenMedia: true });
    await checkHeader(browser, 'dark', 'OUTDOOR', 430, { hasMedia: false });
  } finally {
    await browser.close();
  }
}

if (require.main === module) main().catch((error) => { console.error(error); process.exitCode = 1; });

module.exports = { capture, openPlayer, workout, movement, sessionId };
