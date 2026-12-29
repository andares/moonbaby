#!/usr/bin/env bash
# Every gate CI runs, runnable locally. Takes ~seconds on a warm toolchain.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

echo "== moon fmt --check"
moon fmt --check

echo "== moon check --deny-warn --target js"
moon check --deny-warn --target js

echo "== moon test --target js --deny-warn"
moon test --target js --deny-warn

echo "== coverage (100% branch, library packages)"
tools/check_coverage.sh

echo "== lists (docs/toolkit.md, docs/demos.md in sync)"
for mbti in moonkit/*/pkg.generated.mbti; do
  [ -f "$mbti" ] || continue
  pkg_dir="$(dirname "$mbti")"
  if ! grep -q "$pkg_dir" docs/toolkit.md; then
    echo "docs/toolkit.md is missing $pkg_dir" >&2
    exit 1
  fi
done
for d in demo/*/; do
  [ -f "$d/moon.mod" ] || continue
  name="$(basename "$d")"
  if ! grep -q "$name" docs/demos.md; then
    echo "docs/demos.md is missing demo $name" >&2
    exit 1
  fi
done

echo "== parity (docs/parity.md must be current)"
tools/fetch_upstream.sh
moon run --target native tools/parity.mbtx
if [ "${PARITY_NO_DIFF:-}" != "1" ]; then
  git diff --exit-code -- docs/parity.md
fi

echo "== headless Chrome WebGPU smoke"
tools/smoke_chrome.sh

echo "== CI OK"
