#!/usr/bin/env node
/**
 * Checks the Vite example page (built against the npm tarball) in headless
 * Chrome via the DevTools protocol: waits for `#vite-status` to become
 * MOONBABY_VITE_OK (or MOONBABY_VITE_FAIL) and reports console errors.
 *
 *   node tools/check_npm_page.mjs <dist-dir> [timeout-seconds]
 *
 * A plain `--dump-dom` does not work here: WebGPU work on SwiftShader is
 * asynchronous and does not finish inside a virtual-time budget.
 */
import { execFileSync, spawn } from 'node:child_process';
import { createServer } from 'node:http';
import { mkdtempSync, readFileSync, rmSync, statSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { extname, isAbsolute, join, relative, resolve, sep } from 'node:path';

const [distDir, timeoutArg] = process.argv.slice(2);
if (!distDir) {
  console.error('usage: node tools/check_npm_page.mjs <dist-dir> [timeout-seconds]');
  process.exit(2);
}
const timeoutMs = Number(timeoutArg ?? 90) * 1000;

const MIME = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.map': 'application/json; charset=utf-8',
  '.png': 'image/png',
  '.svg': 'image/svg+xml',
};

const sleep = (ms) => new Promise((done) => setTimeout(done, ms));

function chromeBinary() {
  if (process.env.CHROME) return process.env.CHROME;
  for (const candidate of ['google-chrome', 'google-chrome-stable', 'chromium', 'chromium-browser']) {
    try {
      const found = execFileSync('sh', ['-c', `command -v ${candidate}`], { encoding: 'utf8' }).trim();
      if (found) return found;
    } catch {
      // not installed; try the next name
    }
  }
  return null;
}

const root = resolve(distDir);
const server = createServer((req, res) => {
  let urlPath;
  try {
    urlPath = decodeURIComponent(req.url.split('?')[0]);
  } catch {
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
  const file = resolve(root, `.${urlPath}`);
  const relativePath = relative(root, file);
  if (relativePath === '..' || relativePath.startsWith(`..${sep}`) || isAbsolute(relativePath)) {
    res.writeHead(403);
    res.end('forbidden');
    return;
  }
  try {
    statSync(file);
  } catch {
    res.writeHead(404);
    res.end('not found');
    return;
  }
  res.writeHead(200, { 'content-type': MIME[extname(file)] ?? 'application/octet-stream' });
  res.end(readFileSync(file));
});

const consoleErrors = [];
let chrome = null;
let ws = null;
let profile = null;

function cleanup() {
  try {
    if (ws) ws.close();
  } catch {}
  try {
    if (chrome) chrome.kill();
  } catch {}
  try {
    server.close();
  } catch {}
  try {
    if (profile) rmSync(profile, { recursive: true, force: true });
  } catch {}
}

function fail(message) {
  console.error(`check_npm_page: FAIL: ${message}`);
  if (consoleErrors.length) console.error('browser console errors:\n' + consoleErrors.slice(-14).join('\n'));
  cleanup();
  process.exit(1);
}

async function main() {
  const chromeBin = chromeBinary();
  if (!chromeBin) fail('no Chrome/Chromium found (set CHROME=...)');

  await new Promise((resolveReady) => server.listen(0, '127.0.0.1', resolveReady));
  const url = `http://127.0.0.1:${server.address().port}/`;

  profile = mkdtempSync(join(tmpdir(), 'moonbaby-npm-page-'));
  const dbgPort = 10400 + Math.floor(Math.random() * 400);
  chrome = spawn(
    chromeBin,
    [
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
    ],
    { stdio: 'ignore' },
  );

  let target = null;
  for (let i = 0; i < 100 && !target; i++) {
    try {
      const res = await fetch(`http://127.0.0.1:${dbgPort}/json/new?about:blank`, { method: 'PUT' });
      if (res.ok) target = await res.json();
    } catch {}
    if (!target) await sleep(150);
  }
  if (!target) fail('chrome did not expose a DevTools target');

  ws = new WebSocket(target.webSocketDebuggerUrl);
  let id = 0;
  const pending = new Map();
  ws.addEventListener('message', (ev) => {
    const msg = JSON.parse(ev.data);
    if (msg.id && pending.has(msg.id)) {
      pending.get(msg.id)(msg);
      pending.delete(msg.id);
    } else if (msg.method === 'Runtime.consoleAPICalled') {
      const text = (msg.params.args || [])
        .map((a) => (a.value !== undefined ? String(a.value) : a.description || ''))
        .join(' ');
      if (msg.params.type === 'error' || msg.params.type === 'warning') consoleErrors.push(`[${msg.params.type}] ${text}`);
    } else if (msg.method === 'Runtime.exceptionThrown') {
      const d = msg.params.exceptionDetails;
      consoleErrors.push(`[exception] ${d.exception?.description ?? d.text}`);
    }
  });
  await new Promise((resolveOpen) => ws.addEventListener('open', resolveOpen));
  const send = (method, params = {}) =>
    new Promise((resolveSend) => {
      const n = ++id;
      pending.set(n, resolveSend);
      ws.send(JSON.stringify({ id: n, method, params }));
    });

  await send('Page.enable');
  await send('Runtime.enable');
  await send('Page.navigate', { url });

  const started = Date.now();
  for (;;) {
    const r = await send('Runtime.evaluate', {
      expression: "document.getElementById('vite-status')?.textContent ?? ''",
      returnByValue: true,
    });
    const status = String(r.result?.result?.value ?? '');
    if (status === 'MOONBABY_VITE_OK') {
      console.log(`check_npm_page: OK (${url})`);
      cleanup();
      return;
    }
    if (status.startsWith('MOONBABY_VITE_FAIL')) fail(status);
    if (Date.now() - started > timeoutMs) fail(`page did not reach MOONBABY_VITE_OK within ${timeoutMs / 1000}s (status: ${status || 'empty'})`);
    await sleep(500);
  }
}

main().catch((error) => {
  fail(error?.stack ?? String(error));
});
