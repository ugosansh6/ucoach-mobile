#!/usr/bin/env node
'use strict';

const assert = require('node:assert/strict');
const path = require('node:path');
const { stat } = require('node:fs/promises');
const { chromium } = require(process.env.UGEROD_PLAYWRIGHT_PATH || 'playwright');

const [baseline, changed] = process.argv.slice(2).map(dir => path.resolve(dir));
const views = { male: 'viewer.html', female: 'viewer-female.html' };
const average = values => values.reduce((total, value) => total + value, 0) / values.length;
const median = values => [...values].sort((a, b) => a - b)[Math.floor(values.length / 2)];
const display = ms => Math.round(ms * 100) / 100;
const trials = 5;

async function trial(browser, directory, viewer) {
  const context = await browser.newContext({ viewport: { width: 390, height: 420 }, deviceScaleFactor: 2 });
  try {
    const page = await context.newPage();
    await page.route('http://body-map.test/' + viewer, route => route.fulfill({ path: path.join(directory, viewer) }));
    await page.goto('http://body-map.test/' + viewer);
    await page.waitForFunction(() => window.BodyMapViewer.metrics()?.firstFrameMs > 0);
    return await page.evaluate(async () => {
      const body = window.BodyMapViewer;
      const firstFrameMs = body.metrics().firstFrameMs;
      body.configure({ primary: ['M01', 'M06', 'M08', 'M17'], secondary: ['M02', 'M05', 'M07', 'M13', 'M18'] });
      await new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve)));
      const start = body.metrics().frames;
      for (let step = 0; step < 25; step++) {
        body.frame({ azimuth: step * .14, pitch: .07, zoom: 1.05, targetY: .865 });
        await new Promise(resolve => requestAnimationFrame(resolve));
      }
      const result = body.metrics();
      const times = result.frameTimes.slice(start);
      return {
        firstFrameMs,
        triangles: result.triangles,
        drawCalls: result.drawCalls,
        rotationSubmissionMs: result.renderTimes.slice(start),
        rotationFrameIntervalMs: times.slice(1).map((value, index) => value - times[index]),
      };
    });
  } finally {
    await context.close();
  }
}

async function run() {
  if (!baseline || !changed) throw new Error('Provide baseline and updated viewer directories.');
  const browser = await chromium.launch({
    executablePath: process.env.UGEROD_CHROMIUM || undefined,
    args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader'],
  });
  try {
    const result = {};
    for (const [character, viewer] of Object.entries(views)) {
      const reports = [[], []];
      for (let run = 0; run < trials; run++) {
        for (const index of run % 2 ? [1, 0] : [0, 1]) {
          reports[index].push(await trial(browser, [baseline, changed][index], viewer));
        }
      }
      const [before, after] = await Promise.all(reports.map(async (runs, index) => {
        const { triangles, drawCalls } = runs[0];
        assert(runs.every(run => run.triangles === triangles && run.drawCalls === drawCalls));
        return {
          htmlBytes: (await stat(path.join([baseline, changed][index], viewer))).size,
          firstFrameMedianMs: display(median(runs.map(run => run.firstFrameMs))),
          rotationSubmissionMedianMs: display(median(runs.map(run => average(run.rotationSubmissionMs)))),
          rotationFrameIntervalMedianMs: display(median(runs.map(run => average(run.rotationFrameIntervalMs)))),
          triangles, drawCalls,
        };
      }));
      result[character] = { before, after };
    }
    console.log(JSON.stringify({ environment: 'Chromium / SwiftShader, 390 × 420 CSS, DPR 2', trials, result }, null, 2));
  } finally {
    await browser.close();
  }
}

run().catch(error => { console.error(error); process.exitCode = 1; });
