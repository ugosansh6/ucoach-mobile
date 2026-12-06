#!/usr/bin/env node
'use strict';

const assert = require('node:assert/strict');
const path = require('node:path');
const { chromium } = require(process.env.UGEROD_PLAYWRIGHT_PATH || 'playwright');

const directory = path.resolve(process.argv[2] || '.');
const origin = 'http://127.0.0.1:3116/';
const views = { face: 0, dos: Math.PI, profil: Math.PI / 2, 'trois-quarts': .52 };
const regions = ['M17', 'M18', 'M19'];
// Interior points of the rendered masks at the review camera's three-quarter view.
const models = [
  { name: 'male', viewer: 'viewer.html', triangles: 27490, points: [[343, 267], [245, 385], [309, 486]] },
  { name: 'female', viewer: 'viewer-female.html', triangles: 39114, points: [[339, 296], [232, 437], [298, 477]] },
];

async function pose(page, { azimuth, theme, primary, secondary, mode = 'visualization' }) {
  const frames = await page.evaluate(({ azimuth, theme, primary, secondary, mode }) => {
    const viewer = window.BodyMapViewer;
    const count = viewer.metrics().frames;
    viewer.configure({ theme, primary, secondary, mode });
    viewer.frame({ azimuth, pitch: .036, zoom: 1.105, targetY: .865 });
    return count;
  }, { azimuth, theme, primary, secondary, mode });
  await page.waitForFunction(count => window.BodyMapViewer.metrics().frames > count, frames);
}

async function review(page, model) {
  await page.goto(origin + model.viewer);
  await page.waitForFunction(() => window.BodyMapViewer.metrics()?.firstFrameMs > 0);
  assert.equal(await page.evaluate(() => window.BodyMapViewer.metrics().triangles), model.triangles);
  await page.evaluate(() => {
    window.pickedMuscles = [];
    addEventListener('message', ({ data }) => {
      if (data?.channel === 'ugerod-body-map-3d' && data.type === 'musclePress') window.pickedMuscles.push(data.id);
    });
  });
  for (const [view, azimuth] of Object.entries(views)) {
    const overlays = [['neutre', [], []], ...regions.map(id => [id, [id], []]), ['combines', ['M18', 'M19'], ['M17']]];
    for (const [label, primary, secondary] of overlays) {
      await pose(page, { azimuth, primary, secondary, theme: 'dark' });
      await page.screenshot({ path: path.join(directory, `${model.name}-${view}-${label}.png`) });
    }
  }
  for (const theme of ['dark', 'light']) {
    await page.evaluate(() => { window.pickedMuscles.length = 0; });
    await pose(page, { azimuth: views['trois-quarts'], primary: regions, secondary: [], theme, mode: 'selection' });
    for (const [index, [x, y]] of model.points.entries()) {
      await page.mouse.click(x, y);
      await page.waitForFunction(id => window.pickedMuscles.at(-1) === id, regions[index]);
    }
    await page.mouse.move(310, 267);
    await page.mouse.down();
    await page.mouse.move(255, 266, { steps: 5 });
    await page.mouse.up();
    await page.waitForFunction(start => Math.abs(window.BodyMapViewer.metrics().view.azimuth - start) > .2, views['trois-quarts']);
    assert.deepEqual(await page.evaluate(() => window.pickedMuscles), regions);
    console.log(model.name, theme, regions.join(' '), 'rotation sans sélection');
  }
}

async function run() {
  const browser = await chromium.launch({
    executablePath: process.env.UGEROD_CHROMIUM || undefined,
    args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader'],
  });
  try {
    const page = await browser.newPage({ viewport: { width: 520, height: 640 } });
    const errors = [];
    page.on('pageerror', error => errors.push(error.message));
    await page.route(origin + '**', route => route.fulfill({ path: path.join(directory, path.basename(new URL(route.request().url()).pathname)) }));
    for (const model of models) await review(page, model);
    assert.deepEqual(errors, []);
  } finally {
    await browser.close();
  }
}

run().catch(error => { console.error(error); process.exitCode = 1; });
