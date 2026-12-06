import { createHash } from 'node:crypto';
import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { resolve, sep } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { build } from 'esbuild';

const root = new URL('../', import.meta.url);
const viewer = new URL('src/components/body/mannequin/', root);
const reviewDirectory = process.env.UGEROD_BODY_MAP_REVIEW_OUTPUT;
const [threeLicense, makeHumanNotice] = await Promise.all([
  readFile(new URL('node_modules/three/LICENSE', root), 'utf8'),
  readFile(new URL('assets/body-map/makehuman-cc0.md', root), 'utf8'),
]);
const variants = [
  { assets: 'assets/body-map/', html: 'viewer.html', module: 'viewer' },
  { assets: 'assets/body-map/female/', html: 'viewer-female.html', module: 'viewerFemale' },
];

async function buildViewer(assetFolder) {
  const directory = new URL(assetFolder, root);
  const [mannequin, muscleMask] = await Promise.all([
    readFile(new URL('mannequin.glb', directory), 'base64'),
    readFile(new URL('muscle-mask-extension.png', directory), 'base64'),
  ]);
  const result = await build({
    entryPoints: [fileURLToPath(new URL('viewer/main.js', viewer))],
    bundle: true,
    write: false,
    format: 'iife',
    target: ['safari15.4', 'chrome100'],
    minify: true,
    define: { __BODY_MAP_REVIEW__: JSON.stringify(Boolean(reviewDirectory)) },
    plugins: [{
      name: 'local-model',
      setup(builder) {
        builder.onResolve({ filter: /^virtual:assets$/ }, () => ({ path: 'body', namespace: 'local-model' }));
        builder.onLoad({ filter: /.*/, namespace: 'local-model' }, () => ({
          contents: JSON.stringify({ mannequin, muscleMask }), loader: 'json',
        }));
      },
    }],
  });
  const script = result.outputFiles[0].text.replace(/<\/script/gi, '<\\/script');
  return `<!doctype html>
<html lang="fr" data-theme="dark"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src data: blob:; connect-src blob:">
<title>Mannequin 3D UGEROD</title>
<style>
html,body,#viewport{width:100%;height:100%;margin:0;overflow:hidden}
#viewport{background:radial-gradient(ellipse at 50% 37%,#2a3339 0%,#1b242b 35%,#11171d 72%,#0b1014 100%)}
[data-theme=light] #viewport{background:radial-gradient(ellipse at 50% 35%,#f5f6f2 0%,#e8ece8 44%,#dce4df 100%)}
canvas{display:block;width:100%;height:100%;touch-action:none;cursor:grab}
canvas:active{cursor:grabbing}
canvas:focus-visible{outline:2px solid #ff6b19;outline-offset:-3px}
</style></head>
<body><div id="viewport"></div>
<!-- Three.js\n${threeLicense}-->
<!-- MakeHuman\n${makeHumanNotice}-->
<script>${script}</script></body></html>`;
}

const webDirectory = reviewDirectory
  ? pathToFileURL(resolve(reviewDirectory) + sep)
  : new URL('public/body-map/', root);
const generated = new URL('generated/', viewer);
await mkdir(webDirectory, { recursive: true });
if (!reviewDirectory) await mkdir(generated, { recursive: true });
await Promise.all(variants.map(async (variant) => {
  const html = await buildViewer(variant.assets);
  await writeFile(new URL(variant.html, webDirectory), html);
  if (reviewDirectory) return;
  const version = createHash('sha256').update(html).digest('hex').slice(0, 12);
  await Promise.all([
    writeFile(new URL(`${variant.module}Version.js`, generated), `export default '${version}';\n`),
    writeFile(new URL(`${variant.module}Html.js`, generated), `export default ${JSON.stringify(html)};\n`),
  ]);
}));
