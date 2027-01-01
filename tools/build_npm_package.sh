#!/usr/bin/env bash
# Builds the `moonbaby` npm package directory (release ESM + hand-written
# types/element + package.json + docs). Local packaging only: this script
# never publishes anything.
#
#   tools/build_npm_package.sh [out]   # default: _build/npm/moonbaby
#
# MOONBABY_NPM_NAME overrides the package name (default: moonbaby); the
# version always comes from moonbaby/moon.mod.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
out="${1:-$root/_build/npm/moonbaby}"
case "${out%/}" in
  "" | "/" | "$root" | "$HOME")
    echo "build_npm_package: refusing unsafe output directory: $out" >&2
    exit 1
    ;;
esac

cd "$root"
moon build --target js --release >/dev/null

bundle="$root/_build/js/release/build/andares/moonbaby/facade/facade.js"
if [ ! -f "$bundle" ]; then
  echo "build_npm_package: missing release bundle: $bundle" >&2
  exit 1
fi
if grep -Eq '^[[:space:]]*import[[:space:]]' "$bundle"; then
  echo "build_npm_package: bundle must be self-contained (found import)" >&2
  exit 1
fi
if ! grep -Eq '^export \{ .* as mount \}$' "$bundle"; then
  echo "build_npm_package: bundle does not export mount" >&2
  exit 1
fi
if [ "$(grep -Ec '^export ' "$bundle")" -ne 1 ]; then
  echo "build_npm_package: bundle must export only mount" >&2
  exit 1
fi

rm -rf "$out"
mkdir -p "$out/dist"
cp "$bundle" "$out/dist/moonbaby.js"
if [ -f "$bundle.map" ]; then
  cp "$bundle.map" "$out/dist/moonbaby.js.map"
fi
for f in moonbaby.d.ts element.js element.d.ts; do
  cp "moonbaby/facade/npm/$f" "$out/dist/$f"
done
cp moonbaby/facade/npm/README.md "$out/README.md"
cp moonbaby/LICENSE moonbaby/NOTICE "$out/"

name="${MOONBABY_NPM_NAME:-moonbaby}"
version="$(awk -F'"' '/^version = / { print $2; exit }' moonbaby/moon.mod)"
description="$(awk -F'"' '/^description = / { print $2; exit }' moonbaby/moon.mod)"
node - "$out/package.json" "$name" "$version" "$description" <<'JS'
const fs = require("node:fs");
const [target, name, version, description] = process.argv.slice(2);
const pkg = {
  name,
  version,
  description,
  type: "module",
  // The main facade is side-effect free; element.js intentionally registers
  // the custom element on import and must survive bundler tree-shaking.
  sideEffects: ["./dist/element.js"],
  types: "./dist/moonbaby.d.ts",
  exports: {
    ".": { types: "./dist/moonbaby.d.ts", import: "./dist/moonbaby.js" },
    "./element": {
      types: "./dist/element.d.ts",
      import: "./dist/element.js",
    },
  },
  files: ["dist", "README.md", "LICENSE", "NOTICE"],
  license: "Apache-2.0",
  repository: { type: "git", url: "https://github.com/andares/moonbaby" },
  keywords: ["webgpu", "3d", "graphics", "rendering", "moonbit"],
};
fs.writeFileSync(target, JSON.stringify(pkg, null, 2) + "\n");
JS

echo "npm package: $out ($(du -sh "$out" | cut -f1))"
(cd "$out" && find . -type f | sort | while IFS= read -r f; do
  printf '  %-28s %8s\n' "${f#./}" "$(wc -c < "$f")"
done)
