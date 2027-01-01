#!/usr/bin/env bash
# Checks one or more demos in headless Chrome (WebGPU on SwiftShader) via the
# DevTools protocol.
#
#   tools/check_demo.sh                 # every registered demo (01..08 all modes)
#   tools/check_demo.sh 01-clear        # one demo
#   tools/check_demo.sh 04-environment  # all 04-environment modes
#   tools/check_demo.sh 05-gltf-viewer  # default + instancing modes
#   tools/check_demo.sh 06-shadows      # ESM / PCF / spot / point / picking modes
#
# Generic per page:
#   1. #<prefix>-status reaches the case's OK text (fails fast on _FAIL).
#   2. #<prefix>-pixel (sampled point) differs from #<prefix>-corner.
#   3. A real CDP mouse drag on the canvas changes #<prefix>-hash.
# Per-demo / per-mode extras:
#   01-clear      : geometry vs clear background.
#   02-lit-sphere : centre pixel chromatic (diffuse texture sampled).
#   03-pbr-sphere : smooth vs rough metal differ (>=20), composite chromatic.
#   04-environment:
#     hdr      : smooth vs rough metal differ, real prefilter copy/compute calls,
#                rotation & blur sliders dynamically change the image, all
#                network on local origin.
#     lighting : lighting-rotation slider changes lighting/frame hash while the
#                skybox sample stays fixed, prefilter calls verified.
#     env      : `.env` default image processing side-effects (tm=1,exp=0.8,con=1.2).
#     standard : load_skybox + load_cube_texture share cache, cube reflection
#                differs from plain Standard, reflection toggle rebuilds cleanly.
#     ktx      : real KTX2 decoder default caps + forceRGBA (rgba8unorm) + real
#                decode error retry succeed; self-hosted decoder/WASM requests
#                all hit local origin with HTTP 200 (no CDN, no 404s).

set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
site="${SMOKE_SITE:-$root/_site}"

chrome="${CHROME:-}"
if [ -z "$chrome" ]; then
  for candidate in google-chrome google-chrome-stable chromium chromium-browser; do
    if command -v "$candidate" >/dev/null 2>&1; then
      chrome="$(command -v "$candidate")"
      break
    fi
  done
fi
if [ -z "$chrome" ]; then
  echo "check_demo: no Chrome/Chromium found (set CHROME=...)" >&2
  exit 1
fi

if [ -z "${SKIP_BUILD:-}" ]; then
  "$root/tools/build_demo_site.sh" "$site" >/dev/null
fi

demos=("$@")
if [ "${#demos[@]}" -eq 0 ]; then
  demos=(01-clear 02-lit-sphere 03-pbr-sphere 04-environment 05-gltf-viewer 06-shadows 07-animated-gltf 08-embed)
fi

export CHECK_DEMO_SITE_DIR="$site" CHECK_DEMO_CHROME_BIN="$chrome" CHECK_DEMO_SCREENSHOT="${DEMO_SCREENSHOT:-}"
export CHECK_DEMO_LIST="${demos[*]}" CHECK_DEMO04_MODE="${CHECK_DEMO04_MODE:-}"
exec node - <<'JS'
const http = require('node:http');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { spawn } = require('node:child_process');

const site = process.env.CHECK_DEMO_SITE_DIR;
const chromeBin = process.env.CHECK_DEMO_CHROME_BIN;
const screenshotPath = process.env.CHECK_DEMO_SCREENSHOT;
const demoList = (process.env.CHECK_DEMO_LIST || '').split(/\s+/).filter(Boolean);
const onlySub = process.env.CHECK_DEMO04_MODE || '';
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const MIME = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.map': 'application/json',
  '.wasm': 'application/wasm',
  '.png': 'image/png',
  '.hdr': 'image/vnd.radiance',
  '.env': 'application/octet-stream',
  '.glb': 'model/gltf-binary',
  '.gltf': 'model/gltf+json',
  '.bin': 'application/octet-stream',
};

const DEMOS = {
  '01-clear': { prefix: 'demo01', ok: 'MOONBABY_DEMO01_OK' },
  '02-lit-sphere': { prefix: 'demo02', ok: 'MOONBABY_DEMO02_OK' },
  '03-pbr-sphere': { prefix: 'demo03', ok: 'MOONBABY_DEMO03_OK' },
  '04-environment': { prefix: 'demo04', ok: 'MOONBABY_DEMO04_OK' },
  '05-gltf-viewer': { prefix: 'demo05', ok: 'MOONBABY_DEMO05_OK' },
  '06-shadows': { prefix: 'demo06', ok: 'MOONBABY_DEMO06_OK' },
  '07-animated-gltf': { prefix: 'demo07', ok: 'MOONBABY_DEMO07_OK' },
  '08-embed': { prefix: 'demo08', ok: 'MOONBABY_DEMO08_OK' },
};

// `?probe=1` is the test-only screenshot probe: it makes a demo read back a
// frame continuously (per-frame DOM contract sampling). Normal demo visits
// keep the probe off and only sample the HUD at startup and after input
// settles. Demos are showcases first; never make the probe resident behavior.
const DEMO04_CASES = [
  { label: '04-environment', sub: 'hdr', urlPath: '/04-environment/?probe=1', prefix: 'demo04', ok: 'MOONBABY_DEMO04_OK', kind: 'hdr', shot: true, netStrict: true },
  { label: '04-environment?mode=env', sub: 'env', urlPath: '/04-environment/?mode=env&probe=1', prefix: 'demo04', ok: 'MOONBABY_DEMO04_ENV_OK', kind: 'env', shot: false, netStrict: true },
  { label: '04-environment?mode=standard', sub: 'standard', urlPath: '/04-environment/?mode=standard&probe=1', prefix: 'demo04', ok: 'MOONBABY_DEMO04_STD_OK', kind: 'standard', shot: false, netStrict: true },
  { label: '04-environment?mode=ktx', sub: 'ktx', urlPath: '/04-environment/?mode=ktx&probe=1', prefix: 'demo04', ok: 'MOONBABY_DEMO04_KTX_OK', kind: 'ktx', shot: false, netStrict: true },
  { label: '04-environment?mode=lighting', sub: 'lighting', urlPath: '/04-environment/?mode=lighting&probe=1', prefix: 'demo04', ok: 'MOONBABY_DEMO04_LIGHTING_OK', kind: 'lighting', shot: false, netStrict: true },
];

const DEMO05_FIXTURE_SPECS = [
  ['tex-transform', 'MOONBABY_DEMO05_EXT_TEX_TRANSFORM_OK'],
  ['webp', 'MOONBABY_DEMO05_EXT_WEBP_OK'],
  ['basisu', 'MOONBABY_DEMO05_EXT_BASISU_OK'],
  ['basisu-orm', 'MOONBABY_DEMO05_EXT_BASISU_ORM_OK'],
  ['emissive', 'MOONBABY_DEMO05_EXT_EMISSIVE_OK'],
  ['normal-scale', 'MOONBABY_DEMO05_EXT_NORMAL_SCALE_OK'],
  ['unlit', 'MOONBABY_DEMO05_EXT_UNLIT_OK'],
  ['lights', 'MOONBABY_DEMO05_EXT_LIGHTS_OK'],
  ['visibility', 'MOONBABY_DEMO05_EXT_VISIBILITY_OK'],
  ['interleave', 'MOONBABY_DEMO05_EXT_INTERLEAVE_OK'],
  ['external', 'MOONBABY_DEMO05_EXT_EXTERNAL_OK'],
  ['bytes', 'MOONBABY_DEMO05_EXT_BYTES_OK'],
  ['blob', 'MOONBABY_DEMO05_EXT_BLOB_OK'],
];

const DEMO05_ERROR_SPECS = [
  ['error-light', 'invalid light type area'],
  ['baseless-error', 'baseless'],
  ['line-loop-error', 'LINE_LOOP'],
];

const DEMO05_CASES = [
  { label: '05-gltf-viewer', sub: 'default', urlPath: '/05-gltf-viewer/?probe=1', prefix: 'demo05', ok: 'MOONBABY_DEMO05_OK', kind: 'gltf', shot: true, netStrict: true },
  { label: '05-gltf-viewer?mode=instancing', sub: 'instancing', urlPath: '/05-gltf-viewer/?mode=instancing&probe=1', prefix: 'demo05', ok: 'MOONBABY_DEMO05_INSTANCING_OK', kind: 'instancing', shot: false, netStrict: true },
  ...DEMO05_FIXTURE_SPECS.map(([name, ok]) => ({
    label: `05-gltf-viewer?mode=fixture&name=${name}`,
    sub: name,
    urlPath: `/05-gltf-viewer/?mode=fixture&name=${encodeURIComponent(name)}&probe=1`,
    prefix: 'demo05',
    ok,
    kind: 'gltf-ext',
    tag: name,
    shot: false,
    netStrict: true,
  })),
  ...DEMO05_ERROR_SPECS.map(([name, expect]) => ({
    label: `05-gltf-viewer?mode=fixture&name=${name}`,
    sub: name,
    urlPath: `/05-gltf-viewer/?mode=fixture&name=${encodeURIComponent(name)}&probe=1`,
    prefix: 'demo05',
    ok: 'MOONBABY_DEMO05_ERROR_OK',
    kind: 'gltf-error',
    tag: name,
    expect,
    shot: false,
    netStrict: true,
  })),
];

const DEMO07_CASES = [
  { label: '07-animated-gltf', sub: 'default', urlPath: '/07-animated-gltf/?probe=1', prefix: 'demo07', ok: 'MOONBABY_DEMO07_OK', kind: 'animation', shot: true, netStrict: true },
  { label: '07-animated-gltf?mode=blend', sub: 'blend', urlPath: '/07-animated-gltf/?mode=blend&probe=1', prefix: 'demo07', ok: 'MOONBABY_DEMO07_BLEND_OK', kind: 'animation', shot: false, netStrict: true },
  { label: '07-animated-gltf?mode=property', sub: 'property', urlPath: '/07-animated-gltf/?mode=property&probe=1', prefix: 'demo07', ok: 'MOONBABY_DEMO07_PROPERTY_OK', kind: 'animation', shot: false, netStrict: true },
  { label: '07-animated-gltf?mode=pick', sub: 'pick', urlPath: '/07-animated-gltf/?mode=pick&probe=1', prefix: 'demo07', ok: 'MOONBABY_DEMO07_PICK_OK', kind: 'animation', shot: false, netStrict: true },
  { label: '07-animated-gltf?mode=std-skel', sub: 'std-skel', urlPath: '/07-animated-gltf/?mode=std-skel&probe=1', prefix: 'demo07', ok: 'MOONBABY_DEMO07_STD_SKEL_OK', kind: 'animation', shot: false, netStrict: true },
];

const DEMO06_CASES = [
  { label: '06-shadows', sub: 'default', urlPath: '/06-shadows/?probe=1', prefix: 'demo06', ok: 'MOONBABY_DEMO06_ESM_OK', kind: 'shadows', shot: true, netStrict: true, algo: 'esm' },
  { label: '06-shadows?mode=pcf', sub: 'pcf', urlPath: '/06-shadows/?mode=pcf&probe=1', prefix: 'demo06', ok: 'MOONBABY_DEMO06_PCF_OK', kind: 'shadows', shot: false, netStrict: true, algo: 'pcf' },
  { label: '06-shadows?mode=spot', sub: 'spot', urlPath: '/06-shadows/?mode=spot&probe=1', prefix: 'demo06', ok: 'MOONBABY_DEMO06_SPOT_OK', kind: 'shadows', shot: false, netStrict: true, algo: 'spot' },
  { label: '06-shadows?mode=point', sub: 'point', urlPath: '/06-shadows/?mode=point&probe=1', prefix: 'demo06', ok: 'MOONBABY_DEMO06_POINT_OK', kind: 'shadows', shot: false, netStrict: true, algo: 'point' },
  { label: '06-shadows?mode=pick', sub: 'pick', urlPath: '/06-shadows/?mode=pick&probe=1', prefix: 'demo06', ok: 'MOONBABY_DEMO06_PICK_OK', kind: 'picking', shot: false, netStrict: true },
];

let chrome = null;
let ws = null;
let server = null;
let profile = null;
let netUrls = [];
let badHttp = [];
let trackNet = false;
let baseOrigin = '';
const consoleErrors = [];

function cleanup() {
  try { if (ws) ws.close(); } catch (_) {}
  try { if (chrome) chrome.kill(); } catch (_) {}
  try { if (server) server.close(); } catch (_) {}
  try { if (profile) fs.rmSync(profile, { recursive: true, force: true }); } catch (_) {}
}

async function fail(message) {
  console.error(`check_demo: FAIL: ${message}`);
  if (consoleErrors.length) {
    console.error('browser console errors:\n' + consoleErrors.slice(-14).join('\n'));
  }
  cleanup();
  process.exit(1);
}

async function main() {
  const cases = [];
  for (const name of demoList) {
    if (!DEMOS[name]) await fail(`unknown demo '${name}'`);
    if (name === '04-environment') {
      cases.push(...DEMO04_CASES.filter((c) => !onlySub || c.sub === onlySub).map((c) => onlySub ? { ...c, shot: true } : c));
    } else if (name === '05-gltf-viewer') {
      cases.push(...DEMO05_CASES.filter((c) => !onlySub || c.sub === onlySub).map((c) => onlySub ? { ...c, shot: true } : c));
    } else if (name === '06-shadows') {
      cases.push(...DEMO06_CASES.filter((c) => !onlySub || c.sub === onlySub).map((c) => onlySub ? { ...c, shot: true } : c));
    } else if (name === '07-animated-gltf') {
      cases.push(...DEMO07_CASES.filter((c) => !onlySub || c.sub === onlySub).map((c) => onlySub ? { ...c, shot: true } : c));
    } else {
      const c = DEMOS[name];
      cases.push({ label: name, sub: '', urlPath: `/${name}/?probe=1`, prefix: c.prefix, ok: c.ok, kind: name, shot: true, netStrict: name === '08-embed' });
    }
  }

  server = http.createServer((req, res) => {
    let urlPath;
    try {
      urlPath = decodeURIComponent(req.url.split('?')[0]);
    } catch (_) {
      res.writeHead(400);
      res.end('bad URL encoding');
      return;
    }
    if (urlPath === '/favicon.ico') {
      res.writeHead(204);
      res.end();
      return;
    }
    if (urlPath.endsWith('/')) urlPath += 'index.html';
    const rootDir = path.resolve(site);
    const file = path.resolve(rootDir, `.${urlPath}`);
    const relative = path.relative(rootDir, file);
    if (relative === '..' || relative.startsWith(`..${path.sep}`) || path.isAbsolute(relative)) {
      res.writeHead(403);
      res.end();
      return;
    }
    fs.readFile(file, (err, data) => {
      if (err) {
        res.writeHead(404);
        res.end('not found');
        return;
      }
      res.writeHead(200, { 'content-type': MIME[path.extname(file)] || 'application/octet-stream' });
      res.end(data);
    });
  });
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const baseUrl = `http://127.0.0.1:${server.address().port}`;
  baseOrigin = new URL(baseUrl).origin;

  profile = fs.mkdtempSync(path.join(os.tmpdir(), 'moonbaby-demo-'));
  const dbgPort = 9800 + Math.floor(Math.random() * 400);
  chrome = spawn(chromeBin, [
    '--headless=new',
    '--window-size=960,720',
    '--disable-gpu-sandbox',
    '--enable-unsafe-webgpu',
    '--enable-unsafe-swiftshader',
    '--enable-features=Vulkan',
    '--use-vulkan=swiftshader',
    '--use-angle=swiftshader',
    `--remote-debugging-port=${dbgPort}`,
    `--user-data-dir=${profile}`,
    '--no-first-run',
    '--no-default-browser-check',
    'about:blank',
  ], { stdio: 'ignore' });

  let target = null;
  for (let i = 0; i < 100 && !target; i++) {
    try {
      const res = await fetch(`http://127.0.0.1:${dbgPort}/json/new?about:blank`, { method: 'PUT' });
      if (res.ok) target = await res.json();
    } catch (_) {}
    if (!target) await sleep(150);
  }
  if (!target) await fail('chrome did not expose a DevTools target');

  ws = new WebSocket(target.webSocketDebuggerUrl);
  let id = 0;
  const pending = new Map();
  ws.addEventListener('message', (ev) => {
    const msg = JSON.parse(ev.data);
    if (msg.id && pending.has(msg.id)) {
      pending.get(msg.id)(msg);
      pending.delete(msg.id);
    } else if (msg.method === 'Runtime.consoleAPICalled') {
      if (msg.params.type === 'error' || msg.params.type === 'warning') {
        const text = (msg.params.args || []).map((a) => a.value !== undefined ? String(a.value) : (a.description || '')).join(' ');
        consoleErrors.push(`[${msg.params.type}] ${text}`);
      }
    } else if (msg.method === 'Runtime.exceptionThrown') {
      const details = msg.params.exceptionDetails;
      consoleErrors.push(`[exception] ${details.exception && details.exception.description ? details.exception.description : details.text}`);
    } else if (msg.method === 'Network.requestWillBeSent') {
      if (trackNet) netUrls.push(msg.params.request.url);
    } else if (msg.method === 'Network.responseReceived') {
      if (trackNet && msg.params.response.status >= 400) {
        badHttp.push(`${msg.params.response.status} ${msg.params.response.url}`);
      }
    }
  });
  await new Promise((resolve) => ws.addEventListener('open', resolve));
  const send = (method, params = {}) => new Promise((resolve) => {
    const n = ++id;
    pending.set(n, resolve);
    ws.send(JSON.stringify({ id: n, method, params }));
  });

  await send('Page.enable');
  await send('Runtime.enable');
  await send('Network.enable')
  await send('Page.addScriptToEvaluateOnNewDocument', { source: `(() => {
    window.__prefilterCounts = { copies: 0, computeDispatches: 0, storageTexturesCreated: 0 };
    if (window.GPUCommandEncoder) {
      const oc = GPUCommandEncoder.prototype.copyTextureToTexture;
      GPUCommandEncoder.prototype.copyTextureToTexture = function(...a) { window.__prefilterCounts.copies++; return oc.apply(this, a); };
    }
    if (window.GPUComputePassEncoder) {
      const od = GPUComputePassEncoder.prototype.dispatchWorkgroups;
      GPUComputePassEncoder.prototype.dispatchWorkgroups = function(...a) { window.__prefilterCounts.computeDispatches++; return od.apply(this, a); };
    }
  })();` });
  await send('Emulation.setDeviceMetricsOverride', { width: 960, height: 720, deviceScaleFactor: 1, mobile: false });

  const evalText = async (expr) => {
    const r = await send('Runtime.evaluate', { expression: expr, returnByValue: true, awaitPromise: false });
    return r.result && r.result.result ? String(r.result.result.value ?? '') : '';
  };

  const parsePixel = (text) => {
    const parts = String(text || '').split(',').map((v) => Number(v));
    if (parts.length !== 4 || parts.some((v) => !Number.isFinite(v))) return null;
    return parts;
  };
  const maxDiff = (a, b) => {
    const pa = parsePixel(a);
    const pb = parsePixel(b);
    if (!pa || !pb) return -1;
    return Math.max(...[0, 1, 2].map((i) => Math.abs(pa[i] - pb[i])));
  };

  const setRangeAndFire = (idStr, value) => evalText(`(() => {
    const el = document.getElementById(${JSON.stringify(idStr)});
    if (!el) return 'missing';
    el.value = String(${JSON.stringify(String(value))});
    el.dispatchEvent(new Event('input', { bubbles: true }));
    return 'fired';
  })()`);

  const setField = (expr, prev) => evalText(`(() => {
    const el = document.getElementById(${JSON.stringify(expr)});
    return el ? el.textContent : '';
  })()`);

  for (const cfg of cases) {
    const readDom = () => evalText(`(() => {
      const t = (id) => { const el = document.getElementById(id); return el ? el.textContent : ''; };
      return JSON.stringify({
        status: t(${JSON.stringify(cfg.prefix + '-status')}),
        pixel: t(${JSON.stringify(cfg.prefix + '-pixel')}),
        lit: t(${JSON.stringify(cfg.prefix + '-lit')}),
        soft: t(${JSON.stringify(cfg.prefix + '-soft')}),
        corner: t(${JSON.stringify(cfg.prefix + '-corner')}),
        hash: t(${JSON.stringify(cfg.prefix + '-hash')}),
        smooth: t(${JSON.stringify(cfg.prefix + '-smooth')}),
        rough: t(${JSON.stringify(cfg.prefix + '-rough')}),
        composite: t(${JSON.stringify(cfg.prefix + '-composite')}),
        sky: t(${JSON.stringify(cfg.prefix + '-sky')}),
        seq: t(${JSON.stringify(cfg.prefix + '-seq')}),
        info: t(${JSON.stringify(cfg.prefix + '-info')}),
        frame: t(${JSON.stringify(cfg.prefix + '-frame')}),
        control: t(${JSON.stringify(cfg.prefix + '-control')}),
        pose: t(${JSON.stringify(cfg.prefix + '-pose')}),
        shadow: t(${JSON.stringify(cfg.prefix + '-shadow')}),
        rest: t(${JSON.stringify(cfg.prefix + '-rest')}),
        gpu: t(${JSON.stringify(cfg.prefix + '-gpu')}),
        instances: t(${JSON.stringify(cfg.prefix + '-instances')}),
        pick: t(${JSON.stringify(cfg.prefix + '-pick')}),
        lifecycle: t(${JSON.stringify(cfg.prefix + '-lifecycle')}),
      });
    })()`).then((s) => { try { return JSON.parse(s); } catch (_) { return { status: 'NO_DOM' }; } });

    trackNet = false;
    netUrls = [];
    badHttp = [];
    consoleErrors.length = 0;
    trackNet = true;
    await send('Page.navigate', { url: `${baseUrl}${cfg.urlPath}` });

    let state = {};
    let ready = false;
    for (let i = 0; i < 120; i++) {
      state = await readDom();
      if (String(state.status || '').includes('_FAIL')) await fail(`${cfg.label}: ${state.status}`);
      if (String(state.status || '').trim() === cfg.ok) { ready = true; break; }
      await sleep(400);
    }
    if (!ready) await fail(`${cfg.label}: timeout waiting for ${cfg.ok} (last status: ${state.status}, info=${state.info}, gpu=${state.gpu})`);

    // Error pages must stay quiet after the first callback: late on_done,
    // duplicate on_error, or uncaptured GPU errors flip the sticky FAIL status.
    if (cfg.kind === 'gltf-error') {
      await sleep(750);
      state = await readDom();
      if (String(state.status || '').includes('_FAIL')) await fail(`${cfg.label}: late callback/GPU error after first on_error (${state.status})`);
      if (String(state.status || '').trim() !== cfg.ok) await fail(`${cfg.label}: error status changed during quiescence (${state.status})`);
    }

    if (cfg.kind !== 'gltf-error' && (!state.pixel || !state.corner || state.pixel === state.corner)) {
      await fail(`${cfg.label}: centre pixel (${state.pixel}) equals corner pixel (${state.corner})`);
    }
    if (screenshotPath && cfg.shot) {
      const shot = await send('Page.captureScreenshot', { format: 'png' });
      if (shot.result && shot.result.data) {
        fs.writeFileSync(screenshotPath, Buffer.from(shot.result.data, 'base64'));
        console.log(`check_demo: screenshot saved to ${screenshotPath}`);
      }
    }
    if (cfg.kind === '02-lit-sphere') {
      if (maxDiff(state.pixel, '0,0,0,0') < 0) await fail(`${cfg.label}: invalid pixel`);
      const parts = parsePixel(state.pixel);
      const spread = Math.max(parts[0], parts[1], parts[2]) - Math.min(parts[0], parts[1], parts[2]);
      if (!(spread >= 20)) await fail(`${cfg.label}: centre pixel (${state.pixel}) is not chromatic`);
    }
    if (cfg.kind === '03-pbr-sphere') {
      const md = maxDiff(state.smooth, state.rough);
      if (md < 20) await fail(`${cfg.label}: smooth (${state.smooth}) and rough (${state.rough}) too close (${md})`);
      const c = parsePixel(state.composite);
      const spread = Math.max(c[0], c[1], c[2]) - Math.min(c[0], c[1], c[2]);
      if (!(spread >= 20 && c[0] + c[1] + c[2] >= 90)) await fail(`${cfg.label}: composite not chromatic/bright enough`);
    }

    console.log(`check_demo: ${cfg.label} initial render OK (pixel=${state.pixel}, corner=${state.corner}, sky=${state.sky})`);

    if (cfg.kind === '08-embed') {
      let cur = state;
      let elementOk = false;
      for (let i = 0; i < 100; i++) {
        const elementStatus = await evalText(`(() => { const el = document.getElementById('demo08-element-status'); return el ? el.textContent : ''; })()`);
        if (String(elementStatus).includes('_FAIL')) await fail(`${cfg.label}: element ${elementStatus}`);
        if (String(elementStatus).trim() === 'MOONBABY_DEMO08_ELEMENT_OK') { elementOk = true; break; }
        await sleep(100);
      }
      if (!elementOk) await fail(`${cfg.label}: <moonbaby-scene> did not mount`);
      if (!/^[0-9a-f]{8}$/.test(String(state.hash || ''))) await fail(`${cfg.label}: invalid hash (${state.hash})`);
      // Attribute edits must retry a failed element mount. The old shell only
      // reacted when an app already existed, so fixing invalid camera JSON left
      // the element permanently failed.
      await evalText(`(() => {
        const el = document.createElement('moonbaby-scene');
        el.id = 'demo08-retry';
        window.__demo08Retry = { errors: 0, ready: 0 };
        el.addEventListener('error', () => { window.__demo08Retry.errors++; });
        el.addEventListener('ready', () => { window.__demo08Retry.ready++; });
        el.setAttribute('camera', 'not-json');
        document.body.appendChild(el);
        return 'created';
      })()`);
      let retry = {};
      for (let i = 0; i < 100; i++) {
        const text = await evalText('JSON.stringify(window.__demo08Retry || {})');
        try { retry = JSON.parse(text); } catch (_) { retry = {}; }
        if (Number(retry.errors) >= 1) break;
        await sleep(100);
      }
      if (Number(retry.errors) !== 1) await fail(`${cfg.label}: invalid camera did not report exactly one element error (${JSON.stringify(retry)})`);
      await evalText(`(() => {
        document.getElementById('demo08-retry').setAttribute('camera', JSON.stringify({ alpha: 1.2, beta: 1.1, radius: 3 }));
        return 'updated';
      })()`);
      for (let i = 0; i < 150; i++) {
        const text = await evalText('JSON.stringify(window.__demo08Retry || {})');
        try { retry = JSON.parse(text); } catch (_) { retry = {}; }
        if (Number(retry.ready) >= 1) break;
        await sleep(100);
      }
      if (Number(retry.ready) !== 1) await fail(`${cfg.label}: correcting camera JSON did not retry the element mount (${JSON.stringify(retry)})`);
      await evalText(`(() => { document.getElementById('demo08-retry').remove(); return 'removed'; })()`);
      const centerStr = await evalText(`(() => { const c = document.getElementById('gpu'); const r = c.getBoundingClientRect(); return JSON.stringify({ x: r.left + r.width * 0.5, y: r.top + r.height * 0.5 }); })()`);
      const center = JSON.parse(centerStr);
      await send('Input.dispatchMouseEvent', { type: 'mousePressed', x: center.x, y: center.y, button: 'left', clickCount: 1, buttons: 1 });
      await send('Input.dispatchMouseEvent', { type: 'mouseReleased', x: center.x, y: center.y, button: 'left', clickCount: 1, buttons: 0 });
      let picked = false;
      for (let i = 0; i < 100; i++) {
        cur = await readDom();
        if (String(cur.pick || '').includes('hit=true')) { picked = true; break; }
        await sleep(100);
      }
      if (!picked) await fail(`${cfg.label}: onPick did not report a hit (${cur.pick})`);
      console.log(`check_demo: ${cfg.label} <moonbaby-scene> + mount() + onPick OK (${cur.pick})`);
    }

    if (cfg.kind === 'animation' && cfg.sub === 'pick') {
      let cur = state;
      for (let i = 0; i < 80; i++) {
        if (String(cur.pick || '').includes('hit=true')) break;
        await sleep(100);
        cur = await readDom();
      }
      if (!String(cur.pick || '').includes('hit=true')) {
        await fail(`${cfg.label}: deformed pick did not hit (pick=${cur.pick})`);
      }
      console.log(`check_demo: ${cfg.label} pick contract OK (${cur.pick})`);
    }

    if (cfg.kind === 'animation') {
      const click = async (idStr) => evalText(`(() => { document.getElementById(${JSON.stringify(idStr)}).click(); return 'clicked'; })()`);
      if (cfg.sub === 'default') {
        await click('demo07-freeze');
        await sleep(1500);
        let cur = await readDom();
        if (!String(cur.frame || '').includes('playing=false')) await fail(`${cfg.label}: seek did not pause (${cur.frame})`);
        const frozenHash = cur.hash;
        await sleep(400);
        cur = await readDom();
        if (!frozenHash || cur.hash !== frozenHash) await fail(`${cfg.label}: frozen hash is not stable (${frozenHash} -> ${cur.hash})`);
        if (!String(cur.shadow || '').includes('skeleton=true') || !String(cur.shadow || '').includes('morph=true')) await fail(`${cfg.label}: deformation shadow providers missing (${cur.shadow})`);
        console.log(`check_demo: ${cfg.label} deterministic seek/hash + deformation shadow OK (${frozenHash})`);
      } else if (cfg.sub === 'blend') {
        await click('demo07-blend-low');
        await click('demo07-blend-mask');
        await click('demo07-blend-additive');
        await click('demo07-blend-high');
        await sleep(400);
        const cur = await readDom();
        if (!String(cur.control || '').includes('crossfade=0.25->0.75')) await fail(`${cfg.label}: crossfade was not exercised (${cur.control})`);
        console.log(`check_demo: ${cfg.label} weight/mask/additive/crossfade controls OK (${cur.control})`);
      } else if (cfg.sub === 'property') {
        await click('demo07-property-curve');
        await click('demo07-property-fade');
        await click('demo07-property-interp');
        let cur = {};
        for (let i = 0; i < 40; i++) {
          cur = await readDom();
          if (String(cur.lifecycle || '').includes('interpolation=done')) break;
          await sleep(100);
        }
        if (!String(cur.lifecycle || '').includes('interpolation=done')) await fail(`${cfg.label}: interpolation did not finish (${cur.lifecycle})`);
        await click('demo07-property-interp');
        await click('demo07-property-cancel');
        cur = await readDom();
        if (!String(cur.lifecycle || '').includes('cancel/error')) await fail(`${cfg.label}: interpolation cancel missing (${cur.lifecycle})`);
        if (!String(cur.control || '').includes('fade=property-weight:0.25')) await fail(`${cfg.label}: property fade missing (${cur.control})`);
        console.log(`check_demo: ${cfg.label} curve/fade/interpolation/cancel OK (${cur.control})`);
      } else if (cfg.sub === 'pick') {
        await click('demo07-pick-ignore');
        await sleep(400);
        let cur = await readDom();
        if (String(cur.pick || '').includes('mesh=SkinnedCube')) await fail(`${cfg.label}: ignore did not filter the skinned mesh (${cur.pick})`);
        await click('demo07-pick-deform');
        cur = await readDom();
        if (!String(cur.control || '').includes('deformed=true')) await fail(`${cfg.label}: deformed CPU helper failed (${cur.control})`);
        await click('demo07-pick-dispose');
        await sleep(300);
        cur = await readDom();
        if (!String(cur.control || '').includes('disposed')) await fail(`${cfg.label}: disposed picker late callback missing (${cur.control})`);
        console.log(`check_demo: ${cfg.label} ignore/deform/dispose OK (${cur.control})`);
      } else if (cfg.sub === 'std-skel') {
        const click = async (idStr) => evalText(`(() => { document.getElementById(${JSON.stringify(idStr)}).click(); return 'clicked'; })()`);
        let prevSeq = Number((await readDom()).seq || 0);
        const runStage = async (buttonId, label) => {
          await click(buttonId);
          let cur = await readDom();
          for (let i = 0; i < 80; i++) {
            cur = await readDom();
            if (String(cur.status || '').includes('_FAIL')) await fail(`${cfg.label}: FAIL during ${label} (${cur.status})`);
            if (Number(cur.seq || 0) >= prevSeq + 2 && String(cur.control || '').startsWith(label + ',')) break;
            await sleep(100);
          }
          prevSeq = Number(cur.seq || 0);
          if (!String(cur.control || '').startsWith(label + ',')) await fail(`${cfg.label}: stage ${label} did not reach HUD (${cur.control})`);
          if (!String(cur.control || '').includes('errors=0')) await fail(`${cfg.label}: WebGPU error during ${label} (${cur.control})`);
          return cur;
        };
        const d0 = await runStage('demo07-stdskel-seek0', 'seek0');
        if (!d0.control.includes('enabled=false')) await fail(`${cfg.label}: expected disabled at start (${d0.control})`);
        const d30 = await runStage('demo07-stdskel-seek30', 'seek30');
        if (d0.hash !== d30.hash) await fail(`${cfg.label}: disabled Standard mesh changed with bone seek (${d0.hash} -> ${d30.hash})`);
        const e30 = await runStage('demo07-stdskel-enable', 'optin');
        if (!e30.control.includes('enabled=true')) await fail(`${cfg.label}: opt-in did not enable Standard skeleton (${e30.control})`);
        if (e30.hash === d30.hash) await fail(`${cfg.label}: late opt-in did not apply skeletal pose to image (${e30.hash})`);
        const e0 = await runStage('demo07-stdskel-seek0', 'seek0');
        if (e0.hash === e30.hash) await fail(`${cfg.label}: enabled Standard mesh did not react to bone seek (${e0.hash})`);
        const ec = await runStage('demo07-stdskel-check', 'check');
        if (!ec.control.includes('enabled=true') || ec.hash !== e0.hash) await fail(`${cfg.label}: repeated opt-in not idempotent (${ec.control}, ${ec.hash} vs ${e0.hash})`);
        console.log(`check_demo: ${cfg.label} Standard skeleton disabled/late-optin OK (disabledHash=${d30.hash}, enabled30=${e30.hash}, enabled0=${e0.hash})`);
      }
    }

    if (cfg.kind === 'hdr' || cfg.kind === 'lighting') {
      const countsStr = await evalText('JSON.stringify(window.__prefilterCounts || {})');
      const counts = JSON.parse(countsStr || '{}');
      if (!(Number(counts.copies) >= 1)) await fail(`${cfg.label}: mip0 exact copyTextureToTexture did not run (${countsStr})`);
      if (!(Number(counts.computeDispatches) >= 7)) await fail(`${cfg.label}: GGX blur compute dispatches did not run (${countsStr})`);
      if (!state.sky || state.sky === '—' || state.sky === '00000000') await fail(`${cfg.label}: skybox sample is zero/black (${state.sky})`);
      const md = maxDiff(state.smooth, state.rough);
      if (md < 15) await fail(`${cfg.label}: smooth (${state.smooth}) and rough (${state.rough}) IBL metal too close (max diff ${md})`);
      console.log(`check_demo: ${cfg.label} GPU pipeline verified (copies=${counts.copies}, computeDispatches=${counts.computeDispatches}; smooth=${state.smooth}, rough=${state.rough}, diff=${md}, sky=${state.sky})`);
    }

    const readOnce = async () => readDom();
    // Captures in demo04 are strictly sequential (one in flight at a time) and
    // `demo04-seq` is written last in each capture callback. After an input event
    // has already been dispatched, waiting for `before + 2` completed captures
    // guarantees at least one screenshot rendered AFTER the event is reflected
    // in all DOM fields (no reliance on wall-clock hash stability).
    const waitFreshCaptures = async (advance = 2) => {
      const b = Number((await readOnce()).seq);
      const before = Number.isFinite(b) ? b : 0;
      const target = before + advance;
      let cur = await readOnce();
      for (let i = 0; i < 200; i++) {
        if (cur.seq !== '' && cur.seq !== '—' && Number(cur.seq) >= target) return cur;
        if (String(cur.status || '').includes('_FAIL')) await fail(`${cfg.label}: ${cur.status}`);
        await sleep(100);
        cur = await readOnce();
      }
      await fail(`${cfg.label}: timed out waiting for fresh screenshot captures (seq=${cur.seq}, target=${target})`);
    };

    if (cfg.kind === 'hdr') {
      await setRangeAndFire('demo04-rotation', 0.0);
      await setRangeAndFire('demo04-blur', 0.0);
      const s0 = await waitFreshCaptures(2);
      await setRangeAndFire('demo04-rotation', 1.6);
      const sRot = await waitFreshCaptures(2);
      await setRangeAndFire('demo04-rotation', 0.0);
      const sRest = await waitFreshCaptures(2);
      if (sRot.sky === s0.sky) await fail(`${cfg.label}: rotation slider did not change skybox sample (sky ${s0.sky})`);
      if (sRest.sky !== s0.sky) await fail(`${cfg.label}: restoring rotation 0 did not restore skybox pixel (before=${s0.sky}, restored=${sRest.sky})`);

      await setRangeAndFire('demo04-blur', 0.85);
      const sBlur = await waitFreshCaptures(2);
      await setRangeAndFire('demo04-blur', 0.0);
      const sBlurRest = await waitFreshCaptures(2);
      if (sBlur.hash === s0.hash && sBlur.sky === s0.sky) {
        await fail(`${cfg.label}: blur slider did not change rendered skybox frame (hash ${s0.hash} -> ${sBlur.hash})`);
      }
      if (sBlurRest.hash !== s0.hash) {
        await fail(`${cfg.label}: blur restore did not return to baseline frame hash (hash ${s0.hash} vs ${sBlurRest.hash})`);
      }
      console.log(`check_demo: ${cfg.label} reversible rotation (sky ${s0.sky} -> ${sRot.sky} -> ${sRest.sky}) & blur sliders verified`);
    }

    if (cfg.kind === 'lighting') {
      await setRangeAndFire('demo04-lighting-rotation', 0.0);
      const s0 = await waitFreshCaptures(2);
      await setRangeAndFire('demo04-lighting-rotation', 1.8);
      const s1 = await waitFreshCaptures(2);
      if (s1.smooth === s0.smooth && s1.rough === s0.rough) {
        await fail(`${cfg.label}: lighting rotation did not update lighting reflections (smooth=${s1.smooth})`);
      }
      if (s1.sky !== s0.sky) await fail(`${cfg.label}: lighting rotation moved fixed skybox (sky ${s0.sky} -> ${s1.sky})`);
      console.log(`check_demo: ${cfg.label} lighting-only rotation verified (sky fixed at ${s1.sky}, smooth ${s0.smooth} -> ${s1.smooth})`);
    }

    if (cfg.kind === 'env') {
      if (String(state.info || '') !== 'tm=1,exp=0.8,con=1.2,sky=solid') {
        await fail(`${cfg.label}: unexpected .env info (${state.info})`);
      }
      const s0 = await waitFreshCaptures(2);
      await setRangeAndFire('demo04-exposure', 0.4);
      const sLow = await waitFreshCaptures(2);
      await setRangeAndFire('demo04-exposure', 0.8);
      const sRest = await waitFreshCaptures(2);
      if (sLow.hash === s0.hash) await fail(`${cfg.label}: exposure slider did not update rendered image (${s0.hash})`);
      if (sRest.hash !== s0.hash) await fail(`${cfg.label}: exposure restore did not reproduce baseline (${s0.hash} vs ${sRest.hash})`);
      console.log(`check_demo: ${cfg.label} .env defaults, solid skybox & reversible exposure verified`);
    }

    if (cfg.kind === 'standard') {
      if (!String(state.info || '').includes('shared_cache=1')) await fail(`${cfg.label}: cube cache not shared (${state.info})`);
      const rd = maxDiff(state.smooth, state.rough);
      if (rd < 10) await fail(`${cfg.label}: cube-reflection Standard (${state.smooth}) too close to plain Standard (${state.rough}, diff ${rd})`);
      const smInit = parsePixel(state.smooth);
      if (smInit[0] + smInit[1] + smInit[2] < 40) await fail(`${cfg.label}: reflection sphere sample too dark (${state.smooth})`);
      const initSmooth = state.smooth;
      await evalText(`(() => { document.getElementById('demo04-toggle-reflection').click(); return 'clicked'; })()`);
      const afterOff = await waitFreshCaptures(2);
      await evalText(`(() => { document.getElementById('demo04-toggle-reflection').click(); return 'clicked'; })()`);
      const afterOn = await waitFreshCaptures(2);
      if (afterOff.smooth === initSmooth) await fail(`${cfg.label}: Standard reflection clear did not change reflection sample (still ${initSmooth})`);
      if (afterOn.smooth === afterOff.smooth) await fail(`${cfg.label}: Standard reflection restore did not change sample back`);
      console.log(`check_demo: ${cfg.label} Standard cube reflection + clear/restore verified (smooth ${initSmooth} -> ${afterOff.smooth} -> ${afterOn.smooth})`);
    }

    if (cfg.kind === 'ktx') {
      const info = String(state.info || '');
      if (!info.includes('ktx1=bc1-rgba-unorm:5')) await fail(`${cfg.label}: real BC1 KTX1 with five authored mips did not load (${info})`);
      if (!info.includes('fb=rgba8unorm')) await fail(`${cfg.label}: KTX unknown-suffix PNG fallback did not load (${info})`);
      const defaultKtx2 = info.match(/ktx2=([^:,]+):(\d+)/);
      if (!defaultKtx2 || ['rgba8unorm', 'r8unorm', 'rg8unorm'].includes(defaultKtx2[1]) || Number(defaultKtx2[2]) !== 2) {
        await fail(`${cfg.label}: default device caps did not produce a compressed two-mip KTX2 texture (${info})`);
      }
      if (!info.includes('rgba=rgba8unorm:')) await fail(`${cfg.label}: forceRGBA did not upload rgba8unorm (${info})`);
      if (!info.includes('bc7=bc7-rgba-unorm:')) await fail(`${cfg.label}: UASTC->BC7 caps-override load did not upload bc7-rgba-unorm (${info})`);
      if (!info.includes(',retry=ok')) await fail(`${cfg.label}: real decoder error-retry path did not succeed (${info})`);
      if (info.includes(',tr=,') || info.includes(',trRgba=,')) await fail(`${cfg.label}: missing transcoder names in report (${info})`);
      const bm = String(state.gpu || '').match(/bright_px=(\d+)/);
      if (!bm || Number(bm[1]) < 5000) await fail(`${cfg.label}: KTX textured spheres did not render enough non-black pixels (gpu='${state.gpu}', pixel=${state.pixel})`);
      const mp = parsePixel(state.pixel);
      if (mp[0] + mp[1] + mp[2] < 30) await fail(`${cfg.label}: centre KTX2 sphere sample too dark (${state.pixel})`);
      // Same UASTC fixture decoded via default caps (compressed GPU path) and forceRGBA
      // (uncompressed RGBA8 path) must render the same colour on their spheres:
      if (maxDiff(state.smooth, state.rough) > 2) await fail(`${cfg.label}: default caps (${state.smooth}) and forceRGBA (${state.rough}) KTX2 renders differ`);
      console.log(`check_demo: ${cfg.label} real KTX2 decoder paths verified: ${info}; ${state.gpu}, pixel=${state.pixel}`);
    }

    if (cfg.kind === 'gltf') {
      const info = String(state.info || '');
      if (!info.includes('vertices=3575') || !info.includes('indices=18108') || !info.includes('textures=4')) {
        await fail(`${cfg.label}: BoomBox stats mismatch (${info})`);
      }
      if (String(state.instances || '') !== '1') await fail(`${cfg.label}: default instances must be 1 (${state.instances})`);
      if (!/^[0-9a-f]{8}$/.test(String(state.hash || ''))) await fail(`${cfg.label}: invalid hash (${state.hash})`);
      console.log(`check_demo: ${cfg.label} BoomBox glTF loaded (${info})`);
    }

    if (cfg.kind === 'instancing') {
      let cur = await waitFreshCaptures(2);
      if (!String(cur.instances || '').includes('gltf=9') || !String(cur.instances || '').includes('pbr=4') || !String(cur.instances || '').includes('std=4') || !String(cur.instances || '').includes('stdVa=true')) {
        await fail(`${cfg.label}: instancing initial summary wrong (${cur.instances})`);
      }
      const baseHash = cur.hash;
      await evalText(`(() => { document.getElementById('demo05-edit').click(); return 'clicked'; })()`);
      cur = await waitFreshCaptures(2);
      if (!String(cur.instances || '').includes('edited')) await fail(`${cfg.label}: edit control did not mark edited (${cur.instances})`);
      if (cur.hash === baseHash) await fail(`${cfg.label}: edit control did not change frame hash`);
      const beforeRemoveHash = cur.hash;
      await evalText(`(() => { document.getElementById('demo05-remove').click(); return 'clicked'; })()`);
      cur = await waitFreshCaptures(2);
      if (!String(cur.instances || '').includes('removed') || !String(cur.instances || '').includes('pbr=3')) {
        await fail(`${cfg.label}: remove control did not shrink instances (${cur.instances})`);
      }
      if (cur.hash === beforeRemoveHash) await fail(`${cfg.label}: remove did not change rendered frame hash`);
      const beforeAddHash = cur.hash;
      await evalText(`(() => { document.getElementById('demo05-remove').click(); return 'clicked'; })()`);
      cur = await waitFreshCaptures(2);
      if (String(cur.instances || '').includes('removed') || !String(cur.instances || '').includes('pbr=4')) {
        await fail(`${cfg.label}: re-add control did not restore instances (${cur.instances})`);
      }
      if (cur.hash === beforeAddHash) await fail(`${cfg.label}: re-add did not change rendered frame hash`);
      if (cur.hash !== beforeRemoveHash) await fail(`${cfg.label}: re-add did not restore the exact pre-remove frame (before=${beforeRemoveHash}, after=${cur.hash})`);
      const beforeZeroHash = cur.hash;
      await evalText(`(() => { document.getElementById('demo05-count').click(); return 'clicked'; })()`);
      cur = await waitFreshCaptures(3);
      if (!String(cur.instances || '').includes('pbr=0') || !String(cur.instances || '').includes('std=0')) {
        await fail(`${cfg.label}: count zero control did not hide instances (${cur.instances})`);
      }
      if (cur.hash === beforeZeroHash) await fail(`${cfg.label}: count zero did not change rendered frame hash (still ${cur.hash})`);
      const zeroHash = cur.hash;
      await evalText(`(() => { document.getElementById('demo05-count').click(); return 'clicked'; })()`);
      cur = await waitFreshCaptures(3);
      if (!String(cur.instances || '').includes('pbr=4') || !String(cur.instances || '').includes('std=4')) {
        await fail(`${cfg.label}: count restore control did not restore instances (${cur.instances})`);
      }
      if (cur.hash === zeroHash || cur.hash !== beforeZeroHash) {
        await fail(`${cfg.label}: count restore hash mismatch (zero=${zeroHash}, before=${beforeZeroHash}, after=${cur.hash})`);
      }
      const alphaBaseline = cur.hash;
      await evalText(`(() => { document.getElementById('demo05-alpha').click(); return 'clicked'; })()`);
      cur = await waitFreshCaptures(3);
      if (!String(cur.instances || '').includes('alpha=1') || cur.hash === alphaBaseline) {
        await fail(`${cfg.label}: Standard alpha reduction did not change blended frame (${cur.instances}, hash=${cur.hash})`);
      }
      await evalText(`(() => { document.getElementById('demo05-alpha').click(); return 'clicked'; })()`);
      cur = await waitFreshCaptures(3);
      if (!String(cur.instances || '').includes('alpha=2') || cur.hash !== alphaBaseline) {
        await fail(`${cfg.label}: PBR alpha reduction affected opaque pipeline (baseline=${alphaBaseline}, after=${cur.hash})`);
      }
      await evalText(`(() => { document.getElementById('demo05-alpha').click(); return 'clicked'; })()`);
      cur = await waitFreshCaptures(3);
      if (!String(cur.instances || '').includes('alpha=3') || cur.hash !== alphaBaseline) {
        await fail(`${cfg.label}: alpha restore did not return to baseline (baseline=${alphaBaseline}, after=${cur.hash})`);
      }
      console.log(`check_demo: ${cfg.label} EXT + manual thin instances (alpha/hash verified) controls verified (${cur.instances})`);
    }

    if (cfg.kind === 'shadows') {
      let cur = await waitFreshCaptures(2);
      const expectInfo = `algo=${cfg.algo}`;
      if (!String(cur.info || '').includes(expectInfo) || !String(cur.info || '').includes('ready=true')) {
        await fail(`${cfg.label}: shadow info wrong (${cur.info})`);
      }
      const rgba = /^\d+,\d+,\d+,\d+$/;
      if (!rgba.test(String(cur.pixel || '')) || !rgba.test(String(cur.lit || ''))) {
        await fail(`${cfg.label}: invalid shadow/lit samples (shadow=${cur.pixel}, lit=${cur.lit})`);
      }
      if (cur.pixel === cur.lit) await fail(`${cfg.label}: shadow and lit samples identical (${cur.pixel})`);
      if (cfg.algo === 'point' && !String(cur.info || '').includes('passes=6')) {
        await fail(`${cfg.label}: point shadow must report six face passes (${cur.info})`);
      }
      const baseHash = cur.hash;
      const basePixel = cur.pixel;
      const baseSoft = cur.soft;
      await evalText(`(() => { document.getElementById('demo06-toggle').click(); return 'clicked'; })()`);
      cur = await waitFreshCaptures(2);
      if (!String(cur.info || '').includes('enabled=false')) await fail(`${cfg.label}: toggle did not disable shadows (${cur.info})`);
      if (cur.hash === baseHash) await fail(`${cfg.label}: disabling shadows did not change frame hash`);
      if (cur.pixel === basePixel) await fail(`${cfg.label}: disabling shadows did not change the fixed shadow sample (${basePixel})`);
      if ((cfg.algo === 'esm' || cfg.algo === 'pcf') && cur.soft === baseSoft) {
        await fail(`${cfg.label}: disabling shadows did not change the soft-shadow sample (${baseSoft})`);
      }
      await evalText(`(() => { document.getElementById('demo06-toggle').click(); return 'clicked'; })()`);
      cur = await waitFreshCaptures(2);
      if (!String(cur.info || '').includes('enabled=true')) await fail(`${cfg.label}: toggle did not re-enable shadows (${cur.info})`);
      if (cur.hash !== baseHash) await fail(`${cfg.label}: re-enabling shadows did not restore baseline frame (before=${baseHash}, after=${cur.hash})`);
      if (cfg.algo === 'esm' || cfg.algo === 'pcf') {
        if (!String(cur.info || '').includes('override=true') || !String(cur.info || '').includes('casters=4')) {
          await fail(`${cfg.label}: default scene info mismatch (${cur.info})`);
        }
        await evalText(`(() => { document.getElementById('demo06-override').click(); return 'clicked'; })()`);
        cur = await waitFreshCaptures(2);
        if (!String(cur.info || '').includes('override=false')) await fail(`${cfg.label}: override toggle did not clear caster material (${cur.info})`);
        if (cur.hash === baseHash) await fail(`${cfg.label}: caster material override did not change rendered shadow`);
        await evalText(`(() => { document.getElementById('demo06-override').click(); return 'clicked'; })()`);
        cur = await waitFreshCaptures(2);
        if (!String(cur.info || '').includes('override=true') || cur.hash !== baseHash) {
          await fail(`${cfg.label}: override restore mismatch (info=${cur.info}, base=${baseHash}, after=${cur.hash})`);
        }
      }
      await evalText(`(() => { document.getElementById('demo06-lifecycle-shadow').click(); return 'clicked'; })()`);
      let drained = false;
      for (let i = 0; i < 80; i++) {
        cur = await readDom();
        if (String(cur.status || '').includes('_FAIL')) await fail(`${cfg.label}: ${cur.status}`);
        if (String(cur.lifecycle || '').includes('drain=ok')) { drained = true; break; }
        await sleep(100);
      }
      if (!drained) await fail(`${cfg.label}: unregister/re-register/drain lifecycle did not finish (${cur.lifecycle})`);
      console.log(`check_demo: ${cfg.label} shadows verified (${cur.info}; hash toggles, override, lifecycle drain)`);
    }

    if (cfg.kind === 'picking') {
      let cur = await waitFreshCaptures(2);
      const infoText = String(cur.info || '');
      if (!infoText.includes('mode=pick,detailed=')) {
        await fail(`${cfg.label}: picking info missing (${infoText})`);
      }
      const detailed = infoText.includes('detailed=true');
      const waitPick = async (pred, label) => {
        for (let i = 0; i < 100; i++) {
          cur = await readDom();
          if (String(cur.status || '').includes('_FAIL')) await fail(`${cfg.label}: ${cur.status}`);
          if (pred(String(cur.pick || ''), cur)) return cur;
          await sleep(100);
        }
        await fail(`${cfg.label}: timed out waiting for pick (${label}; pick=${cur.pick}, lifecycle=${cur.lifecycle})`);
      };
      await evalText(`(() => { document.getElementById('demo06-pick-btn').click(); return 'clicked'; })()`);
      cur = await waitPick((p) => p.includes('hit=true,mesh=front'), 'front hit');
      for (const frag of ['thin=-1', 'normal=', 'uv=']) {
        if (!cur.pick.includes(frag)) await fail(`${cfg.label}: pick missing '${frag}' (${cur.pick})`);
      }
      if (detailed) {
        if (cur.pick.includes('normal=none') || cur.pick.includes('uv=none')) {
          await fail(`${cfg.label}: detailed pick did not resolve normal/UV (${cur.pick})`);
        }
      }
      const canvasClick = async (fx, fy) => evalText(`(() => {
        const c = document.getElementById('gpu');
        const r = c.getBoundingClientRect();
        c.dispatchEvent(new MouseEvent('click', {
          clientX: r.left + r.width * ${fx}, clientY: r.top + r.height * ${fy}, bubbles: true,
        }));
        return 'clicked';
      })()`);
      await canvasClick(0.84, 0.53);
      cur = await waitPick((p) => p.includes('hit=true,mesh=thin-cube,thin=0'), 'actual off-centre thin-instance canvas click');
      await canvasClick(0.05, 0.05);
      cur = await waitPick((p) => p.includes('hit=false'), 'actual empty canvas click');
      await evalText(`(() => { document.getElementById('demo06-ignore').click(); return 'clicked'; })()`);
      cur = await waitPick((p, s) => p.includes('hit=true,mesh=interleave') && String(s.lifecycle || '').includes('ignore=true'), 'ignored front -> back hit');
      await evalText(`(() => { document.getElementById('demo06-stress').click(); return 'clicked'; })()`);
      cur = await waitPick((p, s) => String(s.lifecycle || '').includes('queue=2'), 'two queued picks');
      await evalText(`(() => { document.getElementById('demo06-lifecycle-pick').click(); return 'clicked'; })()`);
      cur = await waitPick((p, s) => String(s.lifecycle || '').includes('disposed=ok'), 'disposed picker rejected late pick');
      console.log(`check_demo: ${cfg.label} GPU picking verified (${cur.pick}; ignore, queue, dispose)`);
    }

    if (cfg.kind === 'gltf-ext') {
      const info = String(state.info || '');
      const inst = String(state.instances || '');
      if (!/^[0-9a-f]{8}$/.test(String(state.hash || '')) || state.hash === '00000000') await fail(`${cfg.label}: invalid render hash (${state.hash})`);
      const need = (frag) => { if (!info.includes(frag)) throw new Error(`${cfg.label}: info missing '${frag}' (${info})`); };
      try {
        if (cfg.tag === 'tex-transform') {
          need('baseUv2=true'); need('occUv2=true'); need('occStrength=0.75'); need('occTex=true');
        } else if (cfg.tag === 'webp') {
          need('texW=4,texH=4');
        } else if (cfg.tag === 'basisu') {
          if (!info.includes('tr=UniversalTranscoder_UASTC_') || info.includes('fmt=32856') || info.includes('texW=0')) {
            throw new Error(`${cfg.label}: basisu did not use a compressed UASTC target (${info})`);
          }
          if (!netUrls.some((u) => u.includes('/assets/ktx2-decoder/babylon.ktx2Decoder.js'))) throw new Error(`${cfg.label}: local KTX2 decoder script not requested`);
          if (!netUrls.some((u) => /\/assets\/ktx2-decoder\/uastc_[^/]+\.wasm$/.test(u))) throw new Error(`${cfg.label}: no local compressed UASTC transcoder WASM was requested`);
        } else if (cfg.tag === 'basisu-orm') {
          need('tr=UncompressedRGBA32Transcoder'); need('ormW=2'); need('occStrength=1');
          if (!netUrls.some((u) => u.includes('/assets/ktx2-decoder/babylon.ktx2Decoder.js'))) throw new Error(`${cfg.label}: local KTX2 decoder script not requested`);
        } else if (cfg.tag === 'emissive') {
          need('emissiveR=3.5'); need('emissiveTex=true');
          const m = inst.match(/bright=(\d+)/);
          const bright = m ? Number(m[1]) : 0;
          if (bright < 1000) throw new Error(`${cfg.label}: emissive cube not bright enough (bright=${bright}, inst=${inst})`);
        } else if (cfg.tag === 'normal-scale') {
          need('normalScale=0.35'); need('scaleBit=true'); need('uvTx=false');
        } else if (cfg.tag === 'unlit') {
          need('unlit=true');
          const px = parsePixel(state.pixel);
          if (!px || !(px[2] > px[0] + 30)) throw new Error(`${cfg.label}: unlit blue tint missing in pixel ${state.pixel}`);
        } else if (cfg.tag === 'lights') {
          need('lights=3,parented=3');
        } else if (cfg.tag === 'visibility') {
          need('hidden=true,parentHidden=true,sibling=true');
        } else if (cfg.tag === 'interleave') {
          need('meshes=2,shared=true');
        } else if (cfg.tag === 'external') {
          need('v=4,texW=2');
        } else if (cfg.tag === 'bytes') {
          need('v=3,src=bytes');
        } else if (cfg.tag === 'blob') {
          need('src=blob,unlit=true');
        }
      } catch (e) { await fail(String(e.message || e)); }
      console.log(`check_demo: ${cfg.label} browser evidence OK (${info}; pixel=${state.pixel}, instances=${inst})`);
    }

    if (cfg.kind === 'gltf-error') {
      const info = String(state.info || '');
      if (!info.includes(cfg.expect)) await fail(`${cfg.label}: expected error '${cfg.expect}' not reported (${info})`);
      if (!info.includes('onDone=0') || !info.includes('gpuErr=0') || !String(state.instances || '').includes('callbacks=1')) {
        await fail(`${cfg.label}: error callback/ownership summary wrong (${info}; ${state.instances})`);
      }
      console.log(`check_demo: ${cfg.label} expected on_error verified (${cfg.expect}, callbacks=1, done=0)`);
    }

    if (cfg.netStrict) {
      const external = netUrls.filter((u) => {
        if (u.startsWith('data:') || u.startsWith('blob:')) return false;
        try { return new URL(u).origin !== baseOrigin; } catch (_) { return true; }
      });
      if (external.length) await fail(`${cfg.label}: external network requests made: ${external.slice(0, 5).join(', ')}`);
      if (badHttp.length) await fail(`${cfg.label}: HTTP >=400 responses during demo: ${badHttp.slice(0, 5).join(', ')}`);
      if (cfg.kind === 'ktx') {
        const decoderReqs = netUrls.filter((u) => u.includes('/assets/ktx2-decoder/'));
        if (!decoderReqs.some((u) => u.endsWith('babylon.ktx2Decoder.js'))) {
          await fail(`${cfg.label}: local babylon.ktx2Decoder.js was not requested (${decoderReqs.join(', ')})`);
        }
        if (!decoderReqs.some((u) => u.endsWith('uastc_bc7.wasm')) || !decoderReqs.some((u) => u.endsWith('uastc_astc.wasm')) || !decoderReqs.some((u) => u.endsWith('uastc_rgba8_unorm_v2.wasm'))) {
          await fail(`${cfg.label}: expected local UASTC ASTC/BC7/RGBA WASM transcoders were not all loaded (${decoderReqs.join(', ')})`);
        }
        console.log(`check_demo: ${cfg.label} self-hosted network verified (${netUrls.length} requests, ${decoderReqs.length} decoder assets, 0 external, 0 HTTP errors)`);
      }
    }

    if (cfg.kind !== 'gltf-error') {
      // Real CDP mouse drag last (after pose-sensitive material and slider checks):
      // Real CDP mouse drag changes frame hash on every page.
      const boxStr = await evalText(`(() => { const c = document.getElementById('gpu'); const r = c.getBoundingClientRect(); return JSON.stringify({ x: r.left + r.width * 0.5, y: r.top + r.height * 0.5 }); })()`);
      const { x, y } = JSON.parse(boxStr);
      // Read the CURRENT post-control frame. Using the initial state here made
      // the lighting-mode drag assertion pass merely because its slider changed
      // the hash, even if orbit control was broken.
      const hashBefore = (await readDom()).hash;
      await send('Input.dispatchMouseEvent', { type: 'mousePressed', x, y, button: 'left', clickCount: 1, buttons: 1 });
      for (let step = 1; step <= 12; step++) {
        await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x: x + step * 18, y: y - step * 6, button: 'left', buttons: 1 });
        await sleep(40);
      }
      await send('Input.dispatchMouseEvent', { type: 'mouseReleased', x: x + 216, y: y - 72, button: 'left', clickCount: 1, buttons: 0 });

      let changed = false;
      for (let i = 0; i < 60; i++) {
        state = await readDom();
        if (String(state.status || '').includes('_FAIL')) await fail(`${cfg.label}: ${state.status}`);
        if (state.hash && state.hash !== hashBefore) { changed = true; break; }
        await sleep(300);
      }
      if (!changed) await fail(`${cfg.label}: frame hash did not change after orbit drag (still ${hashBefore})`);

      if (cfg.kind === '08-embed') {
        await evalText(`(() => { document.getElementById('demo08-dispose').click(); return 'clicked'; })()`);
        let lifecycle = '';
        for (let i = 0; i < 50; i++) {
          lifecycle = await evalText(`(() => { const el = document.getElementById('demo08-lifecycle'); return el ? el.textContent : ''; })()`);
          if (lifecycle.includes('disposed=true')) break;
          await sleep(100);
        }
        if (!lifecycle.includes('disposed=true')) await fail(`${cfg.label}: dispose button did not dispose the app`);
        await sleep(400);
        const errors = consoleErrors.filter((s) => s.startsWith('[exception]') || s.startsWith('[error]'));
        if (errors.length) await fail(`${cfg.label}: console errors after dispose: ${errors.slice(0, 3).join(' | ')}`);
        console.log(`check_demo: ${cfg.label} dispose() clean (console errors=${errors.length})`);
      }
    }

  }

  console.log('check_demo: OK');
  cleanup();
  process.exit(0);
}

main().catch(async (err) => { await fail(String(err && err.stack || err)); });
JS
