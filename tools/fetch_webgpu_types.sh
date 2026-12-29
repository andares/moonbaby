#!/usr/bin/env bash
# Fetch the pinned @webgpu/types package into .repos/ so that
# tools/gen_gpu_binding.mjs can generate the WebGPU enum/schema tables.
# Dev-only, cached, gitignored (same pattern as tools/fetch_upstream.sh).
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
version="0.1.74"
archive_sha256="338b7fd717168ed7fdab61c124bf426cb90e2ffa30f61539e5c7cc6ea0a28062"
parent="$root/.repos/@webgpu"
dest="$parent/types"

if [ -f "$dest/package.json" ] || [ -e "$dest/dist/index.d.ts" ]; then
  cached_version="$(awk -F'"' '/"version"[[:space:]]*:/ { print $4; exit }' "$dest/package.json" 2>/dev/null || true)"
  if [ -s "$dest/dist/index.d.ts" ] && [ "$cached_version" = "$version" ]; then
    echo "webgpu-types: cached at .repos/@webgpu/types ($version)"
    exit 0
  fi
  echo "webgpu-types: invalid or mismatched cache at .repos/@webgpu/types; remove it and retry" >&2
  exit 1
fi

mkdir -p "$parent"
tmp="$(mktemp -d "$parent/.types-$version.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
archive="$tmp/types.tgz"
url="https://registry.npmjs.org/@webgpu/types/-/types-$version.tgz"
echo "webgpu-types: fetching $url"
curl -fsSL "$url" -o "$archive"
printf '%s  %s\n' "$archive_sha256" "$archive" | sha256sum -c -
mkdir "$tmp/extract"
tar -xzf "$archive" -C "$tmp/extract" --strip-components=1
if [ ! -s "$tmp/extract/dist/index.d.ts" ]; then
  echo "webgpu-types: archive is missing dist/index.d.ts" >&2
  exit 1
fi
mv "$tmp/extract" "$dest"
echo "webgpu-types: $version -> .repos/@webgpu/types (sha256 verified)"
