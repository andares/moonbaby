#!/usr/bin/env bash
# Runs demo/00-smoke in headless Chrome (WebGPU on SwiftShader) through the
# DevTools protocol and checks the DOM contract: #smoke-status must read
# "MOONBABY_SMOKE_OK 51,102,153,255".
#
# Two measured requirements:
#  - `--enable-features=Vulkan --use-angle=swiftshader` keeps the WebGPU canvas
#    swap chain alive in headless Chrome; without it the device is destroyed
#    as soon as the canvas context is configured.
#  - no `--virtual-time-budget`: GPUBuffer.mapAsync needs real time to resolve.
#
# Environment: CHROME (browser binary), SKIP_BUILD=1 (reuse an existing _site).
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
  echo "smoke_chrome: no Chrome/Chromium found (set CHROME=...)" >&2
  exit 1
fi

if [ -z "${SKIP_BUILD:-}" ]; then
  "$root/tools/build_demo_site.sh" "$site" >/dev/null
fi

export SMOKE_SITE_DIR="$site" CHROME_BIN="$chrome"
exec node - <<'JS'
const http = require('node:http');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { spawn } = require('node:child_process');

const site = process.env.SMOKE_SITE_DIR;
const chromeBin = process.env.CHROME_BIN;
const marker = 'MOONBABY_SMOKE_OK 51,102,153,255';
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const MIME = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.map': 'application/json',
};

let chrome = null;
let ws = null;
let server = null;
let profile = null;

function cleanup() {
  try { if (ws) ws.close(); } catch (_) {}
  try { if (chrome) chrome.kill(); } catch (_) {}
  try { if (server) server.close(); } catch (_) {}
  try { if (profile) fs.rmSync(profile, { recursive: true, force: true }); } catch (_) {}
}

async function main() {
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
    const root = path.resolve(site);
    const file = path.resolve(root, `.${urlPath}`);
    const relative = path.relative(root, file);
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
  const pageUrl = `http://127.0.0.1:${server.address().port}/00-smoke/`;

  profile = fs.mkdtempSync(path.join(os.tmpdir(), 'moonbaby-smoke-'));
  const dbgPort = 9300 + Math.floor(Math.random() * 500);
  chrome = spawn(chromeBin, [
    '--headless=new',
    '--disable-gpu-sandbox',
    '--enable-unsafe-webgpu',
    '--enable-unsafe-swiftshader',
    '--enable-features=Vulkan',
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
  if (!target) {
    console.error('smoke_chrome: chrome did not expose a DevTools target');
    cleanup();
    process.exit(1);
  }

  ws = new WebSocket(target.webSocketDebuggerUrl);
  let id = 0;
  const pending = new Map();
  ws.addEventListener('message', (ev) => {
    const msg = JSON.parse(ev.data);
    if (msg.id && pending.has(msg.id)) {
      pending.get(msg.id)(msg);
      pending.delete(msg.id);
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
  await send('Page.navigate', { url: pageUrl });
  await sleep(500);

  const expr = "document.getElementById('smoke-status') ? document.getElementById('smoke-status').textContent : 'NO_DOM'";
  let last = '';
  for (let i = 0; i < 60; i++) {
    const r = await send('Runtime.evaluate', { expression: expr, returnByValue: true });
    let val = '';
    try {
      val = String(r.result.result.value ?? '');
    } catch (_) {}
    last = val;
    if (val.startsWith('MOONBABY_SMOKE_FAIL')) {
      console.error(`smoke_chrome: FAIL (${val})`);
      cleanup();
      process.exit(1);
    }
    if (val.trim() === marker) {
      console.log(`smoke_chrome: OK (${marker})`);
      cleanup();
      process.exit(0);
    }
    await sleep(500);
  }
  console.error(`smoke_chrome: timeout, last status: ${last || '(empty)'}`);
  cleanup();
  process.exit(1);
}

main().catch((err) => {
  console.error('smoke_chrome: error', err);
  cleanup();
  process.exit(1);
});
JS
