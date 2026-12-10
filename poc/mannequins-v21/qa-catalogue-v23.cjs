#!/usr/bin/env node
'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs/promises');
const path = require('node:path');
const { chromium, devices } = require(process.env.UGEROD_PLAYWRIGHT_PATH || 'playwright');

async function run() {
  const origin = process.env.UGEROD_PREVIEW_ORIGIN || 'http://127.0.0.1:3000';
  const pictures = path.resolve(process.argv[2]);
  await fs.mkdir(pictures, { recursive: true });
  const browser = await chromium.launch({
    executablePath: process.env.UGEROD_CHROMIUM || undefined,
    args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader'],
  });
  try {
    const page = await browser.newPage({ ...devices['iPhone 13'], ignoreHTTPSErrors: true });
    const errors = [];
    page.on('pageerror', error => errors.push(error.message));
    await page.route(/raw\.githubusercontent\.com\/ugosansh6\/ucoach-mobile\/.+\/assets\/exercices\/(cable-lateral-raise\/(start|end)\.png|EX480\/EX480\.jpg)$/, route => {
      const pathname = new URL(route.request().url()).pathname;
      if (pathname.endsWith('/cable-lateral-raise/end.png')) return route.fulfill({ status: 404 });
      const local = pathname.slice(pathname.indexOf('/assets/exercices/') + 1);
      return route.fulfill({ path: path.join(__dirname, '../..', local) });
    });
    await page.goto(origin + '/recette-catalogue');
    await page.getByRole('heading', { name: 'Catalogue V2.3', exact: true }).waitFor();
    const button = name => page.getByRole('button', { name, exact: true });
    const stage = page.locator('iframe[title="Mannequin 3D interactif"]');
    const show = name => button(name).first().tap();
    const close = () => button('Fermer la fiche').tap();
    const photo = name => page.screenshot({path: path.join(pictures, name + '.png'), scale: 'css'});
    const model = async character => {
      const source = character === 'female' ? 'viewer-female.html' : '/viewer.html';
      await page.getByText('Muscles sollicités', { exact: true }).scrollIntoViewIfNeeded();
      await page.locator(`iframe[title="Mannequin 3D interactif"][src*="${source}"]`).waitFor();
      await button('Réinitialiser la caméra').waitFor();
    };
    const frame = async () => (await stage.elementHandle()).contentFrame();
    const forceFallback = async (character, theme) => {
      const current = await frame();
      await current.evaluate(() => document.querySelector('canvas').getContext('webgl2').getExtension('WEBGL_lose_context').loseContext());
      await page.getByText('Vue 3D indisponible', { exact: true }).waitFor();
      assert.equal(await stage.count(), 0);
      await page.locator(`img[src*="/${character}-face-${theme}"]`).waitFor();
    };
    const enterPlayer = async (label) => {
      await show(label);
      await button('Essayer dans le Player').tap();
    };
    const leavePlayer = async () => {
      await button('Retour à la fiche').tap();
      await close();
    };

    await show('Élévations latérales poulie');
    await model('male');
    const male = await frame();
    await button('Agrandir').tap();
    await male.waitForFunction(() => window.BodyMapViewer.metrics().view.zoom > 1);
    await button('Réinitialiser la caméra').tap();
    await male.waitForFunction(() => window.BodyMapViewer.metrics().view.zoom === 1);
    const section = await stage.boundingBox();
    const client = await page.context().newCDPSession(page);
    const touch = (x, y, id = 1) => ({
      x: Math.round(section.x + x * section.width), y: Math.round(section.y + y * section.height), id,
    });
    const gesture = (type, touchPoints) => client.send('Input.dispatchTouchEvent', { type, touchPoints });
    const before = await male.evaluate(() => window.BodyMapViewer.metrics().view);
    await gesture('touchStart', [touch(.59, .48)]);
    await gesture('touchMove', [touch(.34, .48)]);
    await gesture('touchEnd', []);
    await male.waitForFunction(azimuth => Math.abs(window.BodyMapViewer.metrics().view.azimuth - azimuth) > .3, before.azimuth);
    await gesture('touchStart', [touch(.40, .49), touch(.60, .49, 2)]);
    await gesture('touchMove', [touch(.28, .49), touch(.72, .49, 2)]);
    await gesture('touchEnd', []);
    await male.waitForFunction(() => window.BodyMapViewer.metrics().view.zoom > 1.2);
    await button('Réinitialiser la caméra').tap();
    await photo('v23-masculin');
    await button('Afficher la position : Arrivée').tap();
    await page.getByText('Visuel non disponible', { exact: true }).waitFor();
    await model('female');
    await close();

    await show('Élévations latérales poulie');
    await model('male');
    await forceFallback('male', 'dark');
    await photo('v23-repli-masculin');
    await close();

    await show('Floor Tuck L-Sit · illustration féminine');
    await model('female');
    await photo('v23-feminin');
    await close();
    await button('Thème clair').tap();
    await show('Leg Curl assis');
    await model('female');
    await forceFallback('female', 'light');
    await photo('v23-repli-feminin');
    await close();

    const search = page.getByRole('textbox', { name: 'Rechercher un mouvement' });
    await search.fill('plate pinch hold');
    assert.equal(await button('Maintien de disques en pince').count(), 2);
    await search.clear();
    await show('Step-up haltères');
    await model('female');
    await photo('v23-step-up-feminin-sans-media');
    await button('Essayer dans le Player').tap();
    await page.getByText('6 répétitions / côté', { exact: true }).waitFor();
    for (const side of ['gauche','droit','gauche','droit','gauche','droit']) {
      await page.getByText(new RegExp('série [1-3] / 3 · côté ' + side)).waitFor();
      await button('Confirmer ce côté').tap();
    }
    await page.getByText('36 répétitions au total', { exact: true }).waitFor();
    await photo('v23-step-up');
    await leavePlayer();

    await enterPlayer('Copenhagen Plank');
    await page.getByText('30 secondes / côté', { exact: true }).waitFor();
    await button('Lancer le chrono').tap();
    await page.getByText('1 / 30 s', { exact: true }).waitFor();
    await button('Pause').tap();
    await button('Reprendre le chrono').waitFor();
    for (let side = 0; side < 6; side++) {
      await page.getByLabel('Résultat de la série').fill('30');
      await button('Confirmer ce côté').tap();
    }
    await page.getByText('180 secondes de travail', { exact: true }).waitFor();
    await leavePlayer();

    await enterPlayer('Tractions assistées machine');
    for (const amount of ['60', '50']) {
      await page.getByLabel('Poids d’assistance facultatif (kg)').fill(amount);
      await button('Confirmer la série réalisée').tap();
    }
    for (const amount of [60, 50]) await page.getByText(new RegExp(amount + ' kg d’assistance')).waitFor();
    await photo('v23-assistance');
    await leavePlayer();

    await enterPlayer('Tractions assistées machine');
    for (let set = 0; set < 2; set++) {
      await page.getByLabel('Poids d’assistance facultatif (kg)').fill('0');
      await button('Confirmer la série réalisée').tap();
    }
    assert.equal(await page.getByText(/0 kg d’assistance/).count(), 2);
    await leavePlayer();

    await enterPlayer('Marche inclinée sur tapis');
    await page.getByLabel('Résultat de la série').fill('300');
    await button('Confirmer la série réalisée').tap();
    await page.getByText('300 secondes de travail', { exact: true }).waitFor();
    assert.equal(await page.getByText(/m mesurés/).count(), 0);
    await leavePlayer();
    await enterPlayer('Marche inclinée sur tapis');
    await page.getByLabel('Résultat de la série').fill('300');
    await page.getByLabel('Distance facultative (m)').fill('400');
    await button('Confirmer la série réalisée').tap();
    await page.getByText('400 m mesurés', { exact: true }).waitFor();
    assert.deepEqual(errors, []);
    console.log('PASS aperçus V2.3, recherche bilingue, concordance des illustrations, repli 2D et quatre cas Player.');
  } finally {
    await browser.close();
  }
}

run().catch(error => { console.error(error); process.exitCode = 1; });
