#!/usr/bin/env node
'use strict';

const assert = require('node:assert/strict');
const path = require('node:path');
const { chromium } = require(process.env.UGEROD_PLAYWRIGHT_PATH || 'playwright');

const directory = path.resolve(process.argv[2] || '.');
const origin = 'http://127.0.0.1:3116/';
const views = { face: 0, dos: Math.PI, profil: Math.PI / 2, 'trois-quarts': .52 };
const regions = ['M17', 'M18', 'M19'];
const extended = process.argv.includes('--v2');
const referenceOnly = process.argv.includes('--reference');
const councilReview = process.argv.includes('--council');
const surface = ['M01', 'M02', 'M03', 'M04', 'M05', 'M06', 'M07', 'M08', 'M09', 'M10', 'M11', 'M12', 'M13', ...regions];
const posterior = new Set(['M02', 'M05', 'M07', 'M08', 'M09', 'M12', 'M13']);
// Interior points of the rendered masks at the review camera's three-quarter view.
const models = [
  { name: 'male', viewer: 'viewer.html', triangles: 27490, points: [[343, 267], [245, 385], [309, 486]] },
  { name: 'female', viewer: 'viewer-female.html', triangles: 39114, points: [[339, 296], [232, 437], [298, 477]] },
];

async function pose(page, { azimuth, pitch = .036, zoom = 1.105, targetY = .865, ...state }) {
  const frames = await page.evaluate(({ camera, state }) => {
    const viewer = window.BodyMapViewer;
    const count = viewer.metrics().frames;
    viewer.configure({ mode: 'visualization', clothOnly: false, skinOnly: false, primaryColor: '#FF6B19', ...state });
    viewer.frame(camera);
    return count;
  }, { camera: { azimuth, pitch, zoom, targetY }, state });
  await page.waitForFunction(count => window.BodyMapViewer.metrics().frames > count, frames);
}

async function observePicks(page) {
  await page.evaluate(() => {
    window.pickedMuscles = [];
    addEventListener('message', ({ data }) => {
      if (data?.channel === 'ugerod-body-map-3d' && data.type === 'musclePress') window.pickedMuscles.push(data.id);
    });
  });
}

async function reviewMusclesV2(page, model) {
  const capture = async (label, azimuth, primary, secondary, theme = 'dark', extra = {}) => {
    await pose(page, { azimuth, theme, primary, secondary, ...extra });
    await page.screenshot({ path: path.join(directory, `${model.name}-${label}.png`) });
  };
  const female = model.name === 'female';
  const thigh = female ? .62 : .68;
  const waist = female ? .80 : .88;
  const closeups = [
    ['halo', Math.PI - .28, ['M08'], [], 2.26, waist],
    ['avant-bras-face', .12, ['M17'], [], 1.82, female ? .89 : .97],
    ['avant-bras-dos', Math.PI - .19, ['M17'], [], 1.82, female ? .89 : .97],
    ['adducteurs-face', 0, ['M18'], [], 2.13, thigh],
    ['adducteurs-trois-quarts', .52, ['M18'], [], 2.13, thigh],
    ['lombaires', Math.PI, ['M12'], [], 2.27, female ? 1.025 : 1.09],
  ];
  for (const [label, azimuth, primary, secondary, zoom, targetY] of closeups) {
    await capture(`comparatif-${label}`, azimuth, primary, secondary, 'dark', { zoom, targetY });
  }
  if (referenceOnly) return;

  for (const id of surface) {
    const azimuth = posterior.has(id) ? Math.PI : id === 'M11' ? .64 : id === 'M18' ? .52 : 0;
    await capture(`v2-${id}`, azimuth, [id], []);
  }
  const scenarios = [
    ['fessiers', views.dos, ['M08'], []],
    ['fessiers-et-ischios', Math.PI - .52, ['M08'], ['M07']],
    ['fessiers-secondaires', Math.PI, [], ['M08']],
    ['fessiers-secondaires-quadriceps', Math.PI / 2 + .20, ['M06'], ['M08']],
    ['quadriceps-et-adducteurs', views.face, ['M06'], ['M18']],
    ['adducteurs', views['trois-quarts'], [], ['M18']],
    ['pectoraux', views['trois-quarts'], ['M01'], []],
    ['dos-brassiere', Math.PI - .27, ['M13'], ['M02']],
  ];
  const exercises = [
    ['hip-thrust', Math.PI - .34, ['M08'], ['M07']],
    ['squat', -1.02, ['M06', 'M08'], ['M18']],
    ['tractions', Math.PI - .42, ['M02'], ['M04', 'M17']],
    ['developpe-couche', .28, ['M01'], ['M03', 'M05']],
    ['russian-twist', .62, ['M11'], ['M10']],
    ['machine-adducteurs', .40, ['M18'], []],
  ];
  for (const theme of ['dark', 'light']) {
    for (const [label, azimuth, primary, secondary] of scenarios) {
      await capture(`halo-${theme}-${label}`, azimuth, primary, secondary, theme);
    }
    for (const [label, azimuth, primary, secondary] of exercises) {
      await capture(`exercice-${theme}-${label}`, azimuth, primary, secondary, theme);
    }
  }
  for (const [view, azimuth] of [['face', 0], ['dos', Math.PI]]) {
    await capture(`cloth-${view}-neutre`, azimuth, [], []);
    for (const id of ['M01', 'M02', 'M06', 'M07', 'M08', 'M13', 'M18']) {
      await capture(`cloth-${view}-${id}`, azimuth, [id], [], 'dark', { clothOnly: true, primaryColor: '#FFFFFF' });
    }
  }
}

async function reviewCouncil(page, model) {
  const female = model.name === 'female';
  const back = { azimuth: views.dos, zoom: 2.17, targetY: female ? 1.135 : 1.215 };
  const shorts = { azimuth: views.dos, zoom: 2.42, targetY: female ? .74 : .83 };
  const thighs = { azimuth: .69, zoom: 2.35, targetY: female ? .62 : .68 };
  const shoulders = { zoom: 2.28, targetY: female ? 1.23 : 1.32 };
  const capture = async (label, camera, primary, secondary = [], options = {}) => {
    await pose(page, { ...camera, primary, secondary, theme: 'dark', ...options });
    await page.waitForFunction(() => window.BodyMapViewer.metrics().size[0] === Math.floor(window.innerWidth * 1.25));
    await page.screenshot({ path: path.join(directory, `${model.name}-${label}.png`) });
  };
  for (const [label, camera, group] of [
    ['lats', back, 'M02'], ['upper-back', back, 'M13'], ['hamstrings', shorts, 'M07'],
    ['adductors', thighs, 'M18'], ['adductors-front', { ...thighs, azimuth: 0 }, 'M18'],
  ]) {
    await capture(`council-${label}`, camera, [group]);
  }
  for (const view of ['face', 'profil', 'dos']) {
    await capture(`council-shoulders-${view}`, { ...shoulders, azimuth: views[view] }, ['M03']);
  }
  if (referenceOnly) return;

  await observePicks(page);
  // Use exposed skin above the bra band for the female upper-back point.
  const backPoints = female ? [[321, 345], [282, 255], [284, 392]] : [[322, 324], [304, 214], [287, 424]];
  const backGroups = ['M02', 'M13', 'M12'];
  for (const theme of ['dark', 'light']) {
    for (const [label, camera, primary, secondary] of [
      ['back', back, ['M02'], ['M13', 'M12']],
      ['glutes', shorts, ['M08'], []],
      ['glutes-hamstrings', shorts, ['M08'], ['M07']],
      ['hamstrings-glutes', shorts, ['M07'], ['M08']],
      ['thighs-front', thighs, ['M06'], ['M18']],
      ['thighs-rear', { ...thighs, azimuth: Math.PI - .91 }, ['M07'], ['M18']],
    ]) await capture(`council-${theme}-${label}`, camera, primary, secondary, { theme });
    await page.evaluate(() => { window.pickedMuscles.length = 0; });
    await pose(page, { ...back, theme, primary: ['M02'], secondary: ['M13', 'M12'], mode: 'selection' });
    for (const [index, [x, y]] of backPoints.entries()) {
      await page.mouse.click(x, y);
      await page.waitForFunction(id => window.pickedMuscles.at(-1) === id, backGroups[index]);
    }
    assert.deepEqual(await page.evaluate(() => window.pickedMuscles), backGroups);
    console.log(model.name, theme, backGroups.join(' '), 'réponses distinctes dans le dos');
  }
  for (const view of ['face', 'dos']) {
    const camera = { azimuth: views[view] };
    await capture(`${view}-neutre`, camera, [], [], { skinOnly: true });
    await capture(`cloth-${view}-neutre`, camera, []);
    for (const id of ['M02', 'M13', 'M18']) {
      await capture(`${view}-${id}`, camera, [id], [], { skinOnly: true });
    }
    await capture(`cloth-${view}-M07`, camera, ['M07'], [], { clothOnly: true, primaryColor: '#FFFFFF' });
  }
}

async function review(page, model) {
  await page.goto(origin + model.viewer);
  await page.waitForFunction(() => window.BodyMapViewer.metrics()?.firstFrameMs > 0);
  assert.equal(await page.evaluate(() => window.BodyMapViewer.metrics().triangles), model.triangles);
  if (councilReview) {
    await reviewCouncil(page, model);
    return;
  }
  if (referenceOnly) {
    await reviewMusclesV2(page, model);
    return;
  }
  await observePicks(page);
  for (const [view, azimuth] of Object.entries(views)) {
    const overlays = [['neutre', [], []], ...['M06', 'M12', ...regions].map(id => [id, [id], []]), ['combines', ['M18', 'M19'], ['M17']]];
    for (const [label, primary, secondary] of overlays) {
      await pose(page, { azimuth, primary, secondary, theme: 'dark', skinOnly: label !== 'combines' });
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

    const fabricPose = { azimuth: views['trois-quarts'], theme, clothOnly: true, secondary: [] };
    const settledFabric = async (primary, azimuth = fabricPose.azimuth) => {
      await pose(page, { ...fabricPose, primary, azimuth });
      await page.waitForFunction(() => window.BodyMapViewer.metrics().size[0] === Math.floor(window.innerWidth * 1.25));
      return page.locator('canvas').screenshot();
    };
    const neutral = await settledFabric([]);
    const unrelated = await settledFabric(['M19']);
    assert(neutral.equals(unrelated), 'Un muscle découvert ne doit pas teinter le tissu');
    const activated = await settledFabric(['M08'], views.dos);
    assert(!activated.equals(await settledFabric([], views.dos)), 'Le halo des fessiers doit être visible');
    console.log(model.name, theme, regions.join(' '), 'rotation sans sélection et vêtement neutre hors sollicitation');
  }
  if (extended) await reviewMusclesV2(page, model);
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
