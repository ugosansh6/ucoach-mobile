#!/usr/bin/env node
'use strict';

const assert = require('node:assert/strict');
const path = require('node:path');
const fs = require('node:fs/promises');
const { chromium, devices } = require(process.env.UGEROD_PLAYWRIGHT_PATH || 'playwright');

async function run() {
  const origin = process.env.UGEROD_PREVIEW_ORIGIN || 'http://127.0.0.1:3000';
  const pictures = path.resolve(process.argv[2]);
  const maleImages = process.env.UGEROD_RECIPE_IMAGES;
  await fs.mkdir(pictures, { recursive: true });
  const browser = await chromium.launch({
    executablePath: process.env.UGEROD_CHROMIUM || undefined,
    args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader'],
  });
  try {
    const page = await browser.newPage({ ...devices['iPhone 13'] });
    const errors = [];
    page.on('pageerror', error => errors.push(error.message));
    if (maleImages) await page.route('https://raw.githubusercontent.com/**', async route => {
      const uri = new URL(route.request().url());
      const pathname = decodeURIComponent(uri.pathname);
      if (/\/push-up\/(start|end)\.webp$/.test(pathname)) {
        if (pathname.endsWith('/end.webp')) await route.fulfill({ status: 404, body: 'Position indisponible en recette' });
        else await route.fulfill({ path: path.join(maleImages, path.basename(pathname)) });
      } else if (pathname.endsWith('/assets/exercices/EX480/EX480.jpg')) {
        await route.fulfill({ path: path.join(__dirname, '../../assets/exercices/EX480/EX480.jpg') });
      } else await route.abort();
    });
    assert.equal((await page.goto(origin + '/recette-catalogue')).status(), 200);
    await page.getByRole('heading', { name: 'Recette UGEROD' }).waitFor();
    await page.screenshot({ path: path.join(pictures, 'menu.png'), fullPage: true, scale: 'css' });
    const stage = page.locator('iframe[title="Mannequin 3D interactif"]');
    const detail = async (label, model) => {
      await page.getByRole('button', { name: label, exact: true }).tap();
      await stage.scrollIntoViewIfNeeded();
      await page.getByRole('button', { name: 'Réinitialiser la caméra', exact: true }).waitFor();
      assert.match(await stage.getAttribute('src'), model === 'female' ? /viewer-female\.html/ : /\/viewer\.html/);
    };
    const step = () => page.getByRole('button', { name: 'Confirmer ce côté', exact: true }).tap();
    const execution = async () => {
      await page.getByRole('button', { name: 'Essayer dans le Player' }).tap();
      await page.getByRole('heading', { name: 'Recette du Player' }).waitFor();
    };
    const home = () => page.getByRole('button', { name: 'Retour à la recette', exact: true }).tap();

    await detail('Pompes classiques', 'male');
    await stage.screenshot({ path: path.join(pictures, 'masculin.png'), scale: 'css' });
    const maleView = page.frames().find(frame => /\/viewer\.html/.test(frame.url()));
    const measured = await maleView.evaluate(() => window.BodyMapViewer.metrics());
    await page.getByRole('button', { name: 'Agrandir', exact: true }).tap();
    await maleView.waitForFunction(() => window.BodyMapViewer.metrics().view.zoom > 1);
    await page.getByRole('button', { name: 'Réinitialiser la caméra', exact: true }).tap();
    await maleView.waitForFunction(() => window.BodyMapViewer.metrics().view.zoom === 1);
    if (maleImages) {
      await page.getByRole('button', { name: 'Afficher la position : Arrivée' }).tap();
      await page.getByText('Visuel non disponible', { exact: true }).waitFor();
      await page.getByText('Arrivée · 2/2', { exact: true }).waitFor();
      await stage.scrollIntoViewIfNeeded();
      await page.locator('iframe[src*="viewer-female.html"]').waitFor();
    }
    await page.getByRole('button', { name: 'Fermer la fiche' }).tap();

    await detail('L-Sit groupé au sol', 'female');
    await stage.screenshot({ path: path.join(pictures, 'feminin.png'), scale: 'css' });
    const femaleView = page.frames().find(frame => /viewer-female\.html/.test(frame.url()));
    const measuredFemale = await femaleView.evaluate(() => window.BodyMapViewer.metrics());
    await femaleView.evaluate(() => document.querySelector('canvas').getContext('webgl2').getExtension('WEBGL_lose_context').loseContext());
    await page.getByText('Vue 3D indisponible', { exact: true }).waitFor();
    assert.equal(await stage.count(), 0);
    await page.waitForFunction(() => [...document.images].filter(img => /female-(face|dos)-dark/.test(img.src) && img.naturalWidth > 200).length === 2);
    const contained = await page.locator('img[src*="female-face-dark"]').evaluate(img => {
      const box = img.parentElement.getBoundingClientRect();
      return box.width <= 160 && box.height <= 221;
    });
    assert(contained,'The 2D portrait must fit the column on a narrow phone');
    await page.getByText('Face', { exact: true }).scrollIntoViewIfNeeded();
    await page.screenshot({ path: path.join(pictures, 'repli-feminin.png'), scale: 'css' });
    await page.getByRole('button', { name: 'Fermer la fiche' }).tap();

    await detail('Step-up haltères', 'female');
    await execution();
    for (const side of ['gauche','droit','gauche','droit','gauche','droit']) {
      await page.getByText(new RegExp('série [1-3] / 3 · côté ' + side), { exact: false }).waitFor();
      await step();
    }
    await page.getByText('36 répétitions au total', { exact: true }).waitFor();
    await page.screenshot({ path: path.join(pictures, 'step-up.png'), scale: 'css' });
    await home();

    await detail('Copenhagen Plank à levier long', 'female');
    await execution();
    await page.getByRole('button', { name: 'Lancer le chrono' }).tap();
    await page.getByText('1 / 30 s', { exact: true }).waitFor();
    await page.getByRole('button', { name: 'Pause', exact: true }).tap();
    for (let index = 0; index < 6; index++) {
      await page.getByLabel('Résultat de la série').fill('30');
      await step();
    }
    await page.getByText('180 secondes de travail', { exact: true }).waitFor();
    await page.screenshot({ path: path.join(pictures, 'copenhagen.png'), scale: 'css' });
    await home();

    await detail('Tractions assistées machine', 'female');
    await execution();
    await page.getByLabel('Poids d’assistance facultatif (kg)').fill('60');
    await page.getByRole('button', { name: 'Confirmer la série réalisée' }).tap();
    await page.getByLabel('Poids d’assistance facultatif (kg)').fill('50');
    await page.getByRole('button', { name: 'Confirmer la série réalisée' }).tap();
    for (const value of [60, 50]) await page.getByText(new RegExp(value + ' kg d’assistance')).waitFor();
    await page.screenshot({ path: path.join(pictures, 'assistance.png'), scale: 'css' });
    await home();

    await detail('Marche inclinée sur tapis', 'female');
    await execution();
    await page.getByLabel('Résultat de la série').fill('90');
    await page.getByRole('button', { name: 'Confirmer la série réalisée' }).tap();
    await page.getByText('90 secondes de travail', { exact: true }).waitFor();
    assert.equal(await page.getByText(/m mesurés/).count(),0);
    await page.getByRole('button', { name: 'Recommencer', exact: true }).tap();
    await page.getByLabel('Résultat de la série').fill('90');
    await page.getByLabel('Distance facultative (m)').fill('125');
    await page.getByRole('button', { name: 'Confirmer la série réalisée' }).tap();
    await page.getByText('125 m mesurés', { exact: true }).waitFor();
    await home();

    await page.getByRole('button', { name: 'Thème clair' }).tap();
    await page.getByRole('button', { name: 'Atlas des 16 zones' }).tap();
    await page.getByRole('button', { name: 'Vérifier le repli 2D' }).tap();
    for (const model of ['Féminin','Masculin']) {
      await page.getByRole('button', { name: model, exact: true }).tap();
      await page.getByRole('button', { name: 'Fessiers', exact: true }).tap();
      await page.getByRole('button', { name: 'Passer en secondaire' }).tap();
      await page.waitForFunction(prefix => [...document.images].some(img =>
        img.src.includes(`/${prefix}-back-M08.`) && img.naturalWidth === 320), model === 'Féminin' ? 'female' : 'male');
      await page.screenshot({ path: path.join(pictures, `halo-repli-${model}.png`), scale: 'css' });
      await page.getByRole('button', { name: 'Passer en principal' }).tap();
    }
    assert.deepEqual(errors, []);
    console.log(JSON.stringify({ exerciseDetail: ['male image', 'female image', 'no image', 'same-model 2D fallback'], runtime: [
      '3×6 each side = 36', '3×30s each side = 180', '60 and 50 kg assistance', '90s with and without distance',
    ], renderer: [measured, measuredFemale] }, null, 2));
  } finally {
    await browser.close();
  }
}

run().catch(error => { console.error(error); process.exitCode = 1; });
