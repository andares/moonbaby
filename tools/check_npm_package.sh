#!/usr/bin/env bash
# Release-round verification of the npm package (NOT run in the S9 preparation
# round — it runs `npm pack`, installs the tarball in a temp project together
# with Vite, builds the Vite example and checks it in headless Chrome).
#
#   tools/check_npm_package.sh
#
# Needs network access (npm install of vite for the example project) and a
# Chrome/Chromium binary for the final page check.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

"$root/tools/build_npm_package.sh" >/dev/null
pkg_dir="$root/_build/npm/moonbaby"

work="$(mktemp -d "${TMPDIR:-/tmp}/moonbaby-npm-check.XXXXXX")"
trap 'rm -rf "$work"' EXIT

echo "== npm pack"
(cd "$pkg_dir" && npm pack --pack-destination "$work" >/dev/null)
tarball="$(find "$work" -maxdepth 1 -name 'moonbaby-*.tgz' | head -1)"
[ -n "$tarball" ] || { echo "check_npm_package: npm pack produced no tarball" >&2; exit 1; }

echo "== tarball contents"
tar -tzf "$tarball" | sort > "$work/contents.txt"
for want in \
  package/package.json \
  package/README.md \
  package/LICENSE \
  package/NOTICE \
  package/dist/moonbaby.js \
  package/dist/moonbaby.d.ts \
  package/dist/element.js \
  package/dist/element.d.ts; do
  if ! grep -Fxq "$want" "$work/contents.txt"; then
    echo "check_npm_package: tarball is missing $want" >&2
    exit 1
  fi
done

echo "== temp Vite project"
cp -R "$root/demo/08-embed/vite-example" "$work/vite-example"
node - "$work/vite-example/package.json" "$tarball" <<'JS'
const fs = require("node:fs");
const [target, tarball] = process.argv.slice(2);
const pkg = JSON.parse(fs.readFileSync(target, "utf8"));
pkg.dependencies = { ...(pkg.dependencies || {}), moonbaby: `file:${tarball}` };
fs.writeFileSync(target, JSON.stringify(pkg, null, 2) + "\n");
JS
(cd "$work/vite-example" && npm install --no-audit --no-fund >/dev/null && npm run build >/dev/null)
[ -f "$work/vite-example/dist/index.html" ] || { echo "check_npm_package: vite build produced no dist" >&2; exit 1; }

echo "== headless Chrome page check"
chrome="${CHROME:-}"
if [ -z "$chrome" ]; then
  for candidate in google-chrome google-chrome-stable chromium chromium-browser; do
    if command -v "$candidate" >/dev/null 2>&1; then chrome="$(command -v "$candidate")"; break; fi
  done
fi
[ -n "$chrome" ] || { echo "check_npm_package: no Chrome/Chromium found (set CHROME=...)" >&2; exit 1; }

port=$((18000 + RANDOM % 2000))
python3 -m http.server "$port" -d "$work/vite-example/dist" >/dev/null 2>&1 &
server_pid=$!
trap 'kill "$server_pid" 2>/dev/null || true; rm -rf "$work"' EXIT
sleep 1

dom="$("$chrome" --headless=new --disable-gpu-sandbox --enable-unsafe-webgpu \
  --enable-unsafe-swiftshader --enable-features=Vulkan --use-vulkan=swiftshader \
  --use-angle=swiftshader --virtual-time-budget=15000 --dump-dom \
  "http://127.0.0.1:${port}/" 2>/dev/null || true)"
if ! printf '%s' "$dom" | grep -q "MOONBABY_VITE_OK"; then
  echo "check_npm_package: Vite example page did not reach MOONBABY_VITE_OK" >&2
  exit 1
fi

echo "check_npm_package: OK (tarball contents, Vite build and headless page verified)"
