#!/usr/bin/env bash
# Pure-layers gate (AGENTS.md hard rule 10): the target-agnostic packages
# (`moonbaby/math`, `moonbaby/gpu` contract, `moonbaby/gpu/mock`, and future
# pure logic packages) must not leak JS/DOM/backend-specific APIs, must not
# depend on the js-only packages (`gpu/js`, `moonkit/js`), and must not declare
# themselves js-only. Backend-specific code belongs in `gpu/js` (or a future
# `gpu/native` / `web` / `facade` boundary package).
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

pure_packages=(
  moonbaby/math
  moonbaby/gpu
  moonbaby/gpu/mock
  moonbaby/mesh
  moonbaby/material
  moonbaby/core
)

token_patterns=(
  'extern "js"'
  '#external'
  '@js\b'
  'JsValue'
  'JsPromise'
  '@moonkit/js'
  '@gpu/js'
  'moonkit/js'
  'gpu/js'
  '\bnavigator\b'
  '\bdocument\b'
  '\bwindow\b'
  'HTMLCanvasElement'
  'OffscreenCanvas'
  '\bPromise\b'
)

fail=0

for pkg in "${pure_packages[@]}"; do
  if [ ! -d "$pkg" ]; then
    echo "check_pure_layers: missing pure package $pkg" >&2
    fail=1
    continue
  fi
  while IFS= read -r file; do
    if [ "$(basename "$file")" = "moon.pkg" ] && grep -Eq 'supported_targets[[:space:]]*=[[:space:]]*"js"' "$file"; then
      echo "check_pure_layers: $file must not declare supported_targets = \"js\"" >&2
      fail=1
    fi
    # Strip line comments so documentation may mention the backend packages.
    code="$(sed 's://.*::' "$file")"
    for pat in "${token_patterns[@]}"; do
      if printf '%s\n' "$code" | grep -Eq -- "$pat"; then
        echo "check_pure_layers: $file contains forbidden backend token: $pat" >&2
        fail=1
      fi
    done
  done < <(find "$pkg" -maxdepth 1 -type f \( -name '*.mbt' -o -name 'moon.pkg' \) | sort)
done

if [ "$fail" != "0" ]; then
  echo "check_pure_layers: FAIL" >&2
  exit 1
fi
echo "check_pure_layers: OK (no JS/DOM leakage in ${pure_packages[*]})"
