#!/usr/bin/env bash
# Checks one or more demos in headless Chrome (WebGPU on SwiftShader) via the
# DevTools protocol.
#
#   tools/check_demo.sh                 # every registered demo
#   tools/check_demo.sh 01-clear        # one demo
#   tools/check_demo.sh 01-clear 02-lit-sphere 03-pbr-sphere
#
# For each demo:
#   1. #<prefix>-status reaches "MOONBABY_DEMO<N>_OK" (fails fast on FAIL text).
#   2. #<prefix>-pixel (centre pixel) differs from #<prefix>-corner (top-left),
#      proving geometry rendered rather than a bare clear pass.
#   3. A real CDP mouse drag on the canvas changes #<prefix>-hash (the per-frame
#      FNV-1a checksum read back from the swapchain), proving the orbit camera
#      moved the rendered image.
#   4. 02-lit-sphere additionally requires the centre pixel to be chromatic
#      (the generated red/blue checker texture sampled by the lit sphere),
#      proving the diffuse texture reached the shader.
#   5. 03-pbr-sphere additionally requires the smooth vs rough metal samples to
#      differ materially and the composite sample to be chromatic and bright
#      enough (baseColor/normal/emissive textures reached the PBR shader).
#
# Environment:
#   CHROME           browser binary (defaults to google-chrome/chromium on PATH)
#   SMOKE_SITE       site directory (defaults to _site; built first unless SKIP_BUILD=1)
#   SKIP_BUILD=1     reuse an existing _site
#   DEMO_SCREENSHOT  optional path to save a full-page PNG of the last demo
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
  demos=(01-clear 02-lit-sphere 03-pbr-sphere)
fi

export CHECK_DEMO_SITE_DIR="$site" CHECK_DEMO_CHROME_BIN="$chrome" CHECK_DEMO_SCREENSHOT="${DEMO_SCREENSHOT:-}"
export CHECK_DEMO_LIST="${demos[*]}"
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
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const MIME = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.map': 'application/json',
};

const DEMOS = {
  '01-clear': { prefix: 'demo01', ok: 'MOONBABY_DEMO01_OK', texture: false },
  '02-lit-sphere': { prefix: 'demo02', ok: 'MOONBABY_DEMO02_OK', texture: true },
  '03-pbr-sphere': { prefix: 'demo03', ok: 'MOONBABY_DEMO03_OK', pbr: true },
};

let chrome = null;
let ws = null;
let server = null;
let profile = null;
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
    console.error('browser console errors:\n' + consoleErrors.slice(-12).join('\n'));
  }
  cleanup();
  process.exit(1);
}

async function main() {
  for (const name of demoList) {
    if (!DEMOS[name]) await fail(`unknown demo '${name}'`);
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
  await send('Emulation.setDeviceMetricsOverride', { width: 960, height: 720, deviceScaleFactor: 1, mobile: false });

  const evalText = async (expr) => {
    const r = await send('Runtime.evaluate', { expression: expr, returnByValue: true });
    return r.result && r.result.result ? String(r.result.result.value ?? '') : '';
  };

  for (const name of demoList) {
    const cfg = DEMOS[name];
    const readDom = () => evalText(`(() => {
      const t = (id) => { const el = document.getElementById(id); return el ? el.textContent : ''; };
      return JSON.stringify({ status: t(${JSON.stringify(cfg.prefix + '-status')}), pixel: t(${JSON.stringify(cfg.prefix + '-pixel')}), corner: t(${JSON.stringify(cfg.prefix + '-corner')}), hash: t(${JSON.stringify(cfg.prefix + '-hash')}), smooth: t(${JSON.stringify(cfg.prefix + '-smooth')}), rough: t(${JSON.stringify(cfg.prefix + '-rough')}), composite: t(${JSON.stringify(cfg.prefix + '-composite')}) });
    })()`).then((s) => { try { return JSON.parse(s); } catch (_) { return { status: 'NO_DOM', pixel: '', corner: '', hash: '', smooth: '', rough: '', composite: '' }; } });

    await send('Page.navigate', { url: `${baseUrl}/${name}/` });

    // 1. Wait for the OK status.
    let state = { status: '', pixel: '', corner: '', hash: '', smooth: '', rough: '', composite: '' };
    let ready = false;
    for (let i = 0; i < 90; i++) {
      state = await readDom();
      if (state.status.includes('_FAIL')) await fail(`${name}: ${state.status}`);
      if (state.status.trim() === cfg.ok) { ready = true; break; }
      await sleep(400);
    }
    if (!ready) await fail(`${name}: timeout waiting for ${cfg.ok} (last status: ${state.status})`);

    // 2. Centre pixel differs from corner pixel.
    if (!state.pixel || !state.corner || state.pixel === state.corner) {
      await fail(`${name}: centre pixel (${state.pixel}) equals corner pixel (${state.corner})`);
    }
    // 2b. Textured scene: the centre pixel must be chromatic (texture sampled).
    if (cfg.texture) {
      const parts = state.pixel.split(',').map((v) => Number(v));
      const spread = Math.max(parts[0], parts[1], parts[2]) - Math.min(parts[0], parts[1], parts[2]);
      if (!(spread >= 20)) await fail(`${name}: centre pixel (${state.pixel}) is not chromatic; diffuse texture not sampled`);
    }
    if (cfg.pbr) {
      const parsePixel = (text) => {
        const parts = text.split(',').map((v) => Number(v));
        if (parts.length !== 4 || parts.some((v) => !Number.isFinite(v))) return null;
        return parts;
      };
      const smooth = parsePixel(state.smooth);
      const rough = parsePixel(state.rough);
      const composite = parsePixel(state.composite);
      if (!smooth || !rough || !composite) await fail(`${name}: invalid PBR samples (smooth=${state.smooth}, rough=${state.rough}, composite=${state.composite})`);
      const metalDiff = Math.max(...[0, 1, 2].map((i) => Math.abs(smooth[i] - rough[i])));
      if (!(metalDiff >= 20)) await fail(`${name}: smooth (${state.smooth}) and rough (${state.rough}) metal samples are too close (max diff ${metalDiff})`);
      const compSpread = Math.max(composite[0], composite[1], composite[2]) - Math.min(composite[0], composite[1], composite[2]);
      const compSum = composite[0] + composite[1] + composite[2];
      if (!(compSpread >= 20 && compSum >= 90)) await fail(`${name}: composite sample (${state.composite}) is not chromatic/bright enough (spread ${compSpread}, sum ${compSum})`);
    }
    console.log(`check_demo: ${name} geometry rendered (center=${state.pixel}, corner=${state.corner})`);

    // 3. Real CDP mouse drag on the canvas changes the frame hash.
    const boxStr = await evalText(`(() => { const c = document.getElementById('gpu'); const r = c.getBoundingClientRect(); return JSON.stringify({ x: r.left + r.width * 0.5, y: r.top + r.height * 0.5 }); })()`);
    const { x, y } = JSON.parse(boxStr);
    const hashBefore = state.hash;
    await send('Input.dispatchMouseEvent', { type: 'mousePressed', x, y, button: 'left', clickCount: 1, buttons: 1 });
    for (let step = 1; step <= 12; step++) {
      await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x: x + step * 18, y: y - step * 6, button: 'left', buttons: 1 });
      await sleep(40);
    }
    await send('Input.dispatchMouseEvent', { type: 'mouseReleased', x: x + 216, y: y - 72, button: 'left', clickCount: 1, buttons: 0 });

    let hashAfter = hashBefore;
    let changed = false;
    for (let i = 0; i < 60; i++) {
      state = await readDom();
      if (state.status.includes('_FAIL')) await fail(`${name}: ${state.status}`);
      hashAfter = state.hash;
      if (hashAfter && hashAfter !== hashBefore) { changed = true; break; }
      await sleep(300);
    }
    if (!changed) await fail(`${name}: frame hash did not change after orbit drag (still ${hashAfter})`);
    console.log(`check_demo: ${name} orbit drag changed frame hash (${hashBefore} -> ${hashAfter})`);

    // Optional full-page screenshot for visual verification (last demo wins).
    if (screenshotPath) {
      const shot = await send('Page.captureScreenshot', { format: 'png' });
      if (shot.result && shot.result.data) {
        fs.writeFileSync(screenshotPath, Buffer.from(shot.result.data, 'base64'));
        console.log(`check_demo: screenshot saved to ${screenshotPath}`);
      }
    }
  }

  console.log('check_demo: OK');
  cleanup();
  process.exit(0);
}

main().catch(async (err) => { await fail(String(err && err.stack || err)); });
JS
