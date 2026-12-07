#!/usr/bin/env node
'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs/promises');
const path = require('node:path');
const { chromium, devices } = require(process.env.UGEROD_PLAYWRIGHT_PATH || 'playwright');

async function run() {
  const origin = process.env.UGEROD_PREVIEW_ORIGIN || 'http://127.0.0.1:3000';
  const captures = path.resolve(process.argv[2]);
  const images = process.env.UGEROD_RECIPE_IMAGES;
  await fs.mkdir(captures, { recursive: true });
  const browser = await chromium.launch({
    executablePath: process.env.UGEROD_CHROMIUM || undefined,
    args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader'],
  });
  try {
    const page = await browser.newPage({ ...devices['iPhone 13'] });
    const errors = [];
    page.on('pageerror', error => errors.push(error.message));
    if (images) {
      await page.route('https://raw.githubusercontent.com/**', async route => {
        const pathname = decodeURIComponent(new URL(route.request().url()).pathname);
        if (pathname.endsWith('/push-up/end.webp')) return route.fulfill({ status: 404, body: 'Position manquante pour la recette' });
        if (pathname.endsWith('/push-up/start.webp')) return route.fulfill({ path: path.join(images, 'start.webp') });
        if (pathname.endsWith('/assets/exercices/EX480/EX480.jpg')) {
          return route.fulfill({ path: path.join(__dirname, '../../assets/exercices/EX480/EX480.jpg') });
        }
        return route.abort();
      });
    }

    await page.goto(origin + '/recette-catalogue');
    await page.getByRole('heading', { name: 'Atlas musculaire' }).waitFor();
    const button = name => page.getByRole('button', { name, exact: true });
    const stage = page.locator('iframe[title="Mannequin 3D interactif"]');
    const capture = async name => page.screenshot({ scale: 'css', path: path.join(captures, name + '.png') });
    const model = async character => {
      await stage.scrollIntoViewIfNeeded();
      await button('Réinitialiser la caméra').waitFor();
      assert.match(await stage.getAttribute('src'), character === 'female' ? /viewer-female\.html/ : /\/viewer\.html/);
    };
    const viewer = async () => (await stage.elementHandle()).contentFrame();
    const metrics = frame => frame.evaluate(() => window.BodyMapViewer.metrics());
    const loseContext = async () => (await viewer()).evaluate(() => {
      document.querySelector('canvas').getContext('webgl2').getExtension('WEBGL_lose_context').loseContext();
    });
    await model('female');
    await capture('atlas');
    assert.equal(await button('Quadriceps, principal').count(), 1);
    assert.equal(await button('Fessiers, principal').count(), 1);
    assert.equal(await button('Adducteurs, secondaire').count(), 1);
    await button('Secondaire').tap();
    await button('Avant-bras').tap();
    assert.equal(await button('Avant-bras, secondaire').count(), 1);
    await button('Principal').tap();
    await button('Avant-bras, secondaire').tap();
    assert.equal(await button('Avant-bras, principal').count(), 1);
    await button('Avant-bras, principal').tap();
    assert.equal(await button('Avant-bras').count(), 1);
    await stage.scrollIntoViewIfNeeded();

    const frame = await viewer();
    const start = await metrics(frame);
    const rect = await stage.boundingBox();
    const input = await page.context().newCDPSession(page);
    const sendTouch = (type, touchPoints) => input.send('Input.dispatchTouchEvent', { type, touchPoints });
    const touch = (x, y, id = 1) => ({ x: Math.round(rect.x + rect.width * x), y: Math.round(rect.y + rect.height * y), id });
    await sendTouch('touchStart', [touch(.59, .48)]);
    await sendTouch('touchMove', [touch(.34, .48)]);
    await sendTouch('touchEnd', []);
    await frame.waitForFunction(a => Math.abs(window.BodyMapViewer.metrics().view.azimuth - a) > .3, start.view.azimuth);
    await sendTouch('touchStart', [touch(.40, .49), touch(.60, .49, 2)]);
    await sendTouch('touchMove', [touch(.28, .49), touch(.72, .49, 2)]);
    await sendTouch('touchEnd', []);
    await frame.waitForFunction(z => window.BodyMapViewer.metrics().view.zoom > z * 1.2, start.view.zoom);
    assert.equal(await button('Fessiers, principal').count(), 1);
    await button('Réinitialiser la caméra').tap();
    await frame.waitForFunction(() => window.BodyMapViewer.metrics().view.zoom === 1);

    await frame.evaluate(() => {
      window.dispatchEvent(new PageTransitionEvent('pagehide', { persisted: true }));
      window.BodyMapViewer.configure({ paused: true });
    });
    const paused = await metrics(frame);
    await frame.evaluate(() => window.BodyMapViewer.command('zoomIn'));
    assert.deepEqual((await metrics(frame)).view, paused.view);
    await frame.evaluate(() => {
      window.BodyMapViewer.configure({ paused: false });
      window.dispatchEvent(new PageTransitionEvent('pageshow', { persisted: true }));
    });
    await frame.waitForFunction(n => window.BodyMapViewer.metrics().frames > n, paused.frames);

    await button('Voir en 2D').tap();
    assert.equal(await stage.count(), 0);
    await page.getByText('Dos', { exact: true }).waitFor();
    await page.waitForFunction(() => [...document.images].some(img =>
      img.src.includes('female-back-M08.') && img.naturalWidth === 320));
    await button('Thème clair').tap();
    await page.waitForFunction(() => [...document.images].some(img =>
      img.src.includes('female-face-light') && img.naturalWidth === 320));
    await capture('repli-feminin');
    await button('Masculin').tap();
    await page.waitForFunction(() => [...document.images].some(img =>
      img.src.includes('/male-face-light') && img.naturalWidth === 320));
    await button('Effacer').tap();
    assert.equal(await page.locator('img[src*="/garment-fallbacks/"]').count(), 0);
    await button('Hip Thrust').tap();
    assert.equal(await button('Ischio-jambiers, secondaire').count(), 1);
    await capture('repli-masculin');

    await button('Voir en 3D').tap();
    await model('male');
    await loseContext();
    await page.getByText('Vue 3D indisponible', { exact: true }).waitFor();
    assert.equal(await stage.count(), 0);
    assert.equal(await page.locator('img[src*="/male-face-light"]').count(), 1);
    await button('Réessayer la 3D').tap();
    await model('male');

    const open = async name => button(name).tap();
    const close = async () => button('Fermer la fiche').tap();
    await open('Illustration masculine');
    await model('male');
    await page.getByText('Pectoraux', { exact: true }).waitFor();
    await capture('illustration-masculine');
    if (images) {
      await button('Afficher la position : Arrivée').tap();
      await page.getByText('Arrivée · 2/2', { exact: true }).waitFor();
      await model('female');
    }
    await close();
    await open('Illustration masculine');
    await close();
    await open('Illustration féminine');
    await model('female');
    assert.equal(await page.locator('iframe[src*="/viewer.html"]').count(), 0);
    await capture('illustration-feminine');
    await loseContext();
    await page.getByText('Vue 3D indisponible', { exact: true }).waitFor();
    assert.equal(await page.locator('img[src*="/female-face-light"]').count(), 1);
    await close();
    await open('Sans illustration');
    await model('female');
    await page.getByText('Tibial antérieur', { exact: true }).waitFor();
    await capture('sans-illustration');
    assert.deepEqual(errors, []);
    console.log('Atlas multisélection, rotation et pincement tactiles, pause et reprise, repli 2D en deux thèmes, correspondance et bascule rapide vérifiés.');
  } finally {
    await browser.close();
  }
}

run().catch(error => { console.error(error); process.exitCode = 1; });
