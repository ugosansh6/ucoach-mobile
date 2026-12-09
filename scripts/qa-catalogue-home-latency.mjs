import { readFile } from 'node:fs/promises';
import { performance } from 'node:perf_hooks';

const configPath = process.argv[2];
if (!configPath) throw new Error('Indique le fichier JSON des comptes de recette locaux.');
const { endpoint, apiKey, cases } = JSON.parse(await readFile(configPath, 'utf8'));
const url = new URL(endpoint);
if (!['http:', 'https:'].includes(url.protocol) || !['localhost', '127.0.0.1', '[::1]'].includes(url.hostname)
    || url.username || url.password || url.search || url.hash || url.pathname !== '/functions/v1/coach-handler') {
  throw new Error('Utilise le coach-handler du stack Supabase de recette local.');
}
if (typeof apiKey !== 'string' || !apiKey || !Array.isArray(cases) || cases.length < 1
    || cases.some(item => !item.label || !item.accessToken)
    || new Set(cases.map(item => item.accessToken)).size !== cases.length) {
  throw new Error('Renseigne la clé publique locale et un compte de recette distinct par mesure.');
}

const round = value => Math.round(value * 100) / 100;
const timingFields = ['edge', 'generation_rpc', 'postgres_transaction'];
const samples = [];

for (const { label, accessToken, body } of cases) {
  const request = JSON.stringify({ ...body, environment_code: 'HOME' });
  const start = performance.now();
  const response = await fetch(url, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', apikey: apiKey, Authorization: `Bearer ${accessToken}` },
    body: request,
    redirect: 'error',
    signal: AbortSignal.timeout(90000),
  });
  const headersAt = performance.now();
  const text = await response.text();
  const bodyAt = performance.now();
  let result;
  try {
    result = JSON.parse(text);
  } catch {
    result = {};
  }
  const parsedAt = performance.now();
  const serverTiming = new Map(
    (response.headers.get('Server-Timing') ?? '').split(',').flatMap(metric => {
      const match = /^(\w+);\s*dur=(\d+(?:\.\d+)?)$/.exec(metric.trim());
      return match ? [[match[1], Number(match[2])]] : [];
    }),
  );
  const fresh = response.ok && result?.status === 'generated' && Boolean(result.session_id)
    && !result.generation_control_status && !result.meta?.resumed_existing_session;
  const edge = serverTiming.get('edge');
  samples.push({
    label,
    httpStatus: response.status,
    freshGeneration: fresh,
    clientMs: round(parsedAt - start),
    responseHeadersMs: round(headersAt - start),
    responseBodyMs: round(bodyAt - headersAt),
    jsonParseMs: round(parsedAt - bodyAt),
    gatewayAndTransportMs: edge === undefined ? null : round(headersAt - start - edge),
    serverTimingMs: Object.fromEntries(timingFields.map(key => [key, serverTiming.get(key) ?? null])),
  });
}

function summarize(values) {
  const durations = values.filter(Number.isFinite).sort((a, b) => a - b);
  if (!durations.length) return null;
  const percentile = fraction => {
    const index = fraction * (durations.length - 1);
    const left = Math.floor(index);
    return round(durations[left] + (durations[Math.ceil(index)] - durations[left]) * (index - left));
  };
  return { samples: durations.length, median: percentile(0.5), p95: percentile(0.95), max: durations.at(-1) };
}

const summaryByCase = Object.fromEntries([...new Set(samples.map(sample => sample.label))].map(label => {
  const matched = samples.filter(sample => sample.label === label && sample.freshGeneration);
  return [label, {
    clientMs: summarize(matched.map(sample => sample.clientMs)),
    gatewayAndTransportMs: summarize(matched.map(sample => sample.gatewayAndTransportMs)),
    serverTimingMs: Object.fromEntries(timingFields.map(key => [
      key, summarize(matched.map(sample => sample.serverTimingMs[key])),
    ])),
  }];
}));

console.log(JSON.stringify({ samples, summaryByCase }, null, 2));
if (samples.some(sample => !sample.freshGeneration || timingFields.some(key => sample.serverTimingMs[key] === null))) {
  process.exitCode = 1;
}
