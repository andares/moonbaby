#!/usr/bin/env bash
# 100% branch coverage gate for the library packages (moonbaby/*, moonkit/*).
# `moon coverage report` has no threshold flag (moon 0.1.20261218), so this
# script parses `-f summary` output: every package must report Total: N/N
# with N > 0. Demo packages are not part of the library gate.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

moon coverage clean >/dev/null 2>&1 || true
moon test --enable-coverage --target js >/dev/null

fail=0
found=0

while IFS= read -r mbti; do
  pkg="$(sed -n 's/^package "\(.*\)"$/\1/p' "$mbti" | head -1)"
  [ -n "$pkg" ] || continue
  pkg_dir="$(dirname "$mbti")"
  # Skip empty carrier packages (no .mbt sources, nothing to cover).
  if [ -z "$(find "$pkg_dir" -maxdepth 1 -name '*.mbt' -print -quit)" ]; then
    continue
  fi
  found=1
  out="$(moon coverage report -f summary -p "$pkg" 2>&1 || true)"
  echo "$pkg: $out"
  total="$(printf '%s\n' "$out" | sed -n 's/^Total: \([0-9]*\)\/\([0-9]*\)$/\1 \2/p' | tail -1)"
  if [ -z "$total" ]; then
    echo "check_coverage: no summary for $pkg" >&2
    fail=1
    continue
  fi
  covered="${total%% *}"
  all="${total##* }"
  if [ "$all" = "0" ] || [ "$covered" != "$all" ]; then
    echo "check_coverage: $pkg is $covered/$all, expected 100%" >&2
    fail=1
  fi
done < <(find moonbaby moonkit -name pkg.generated.mbti -not -path '*/_build/*' | sort)

if [ "$found" = "0" ]; then
  echo "check_coverage: no library package found" >&2
  exit 1
fi

if [ "$fail" != "0" ]; then
  echo "check_coverage: FAIL" >&2
  exit 1
fi
echo "check_coverage: OK (100% branch coverage)"
