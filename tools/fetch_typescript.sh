#!/usr/bin/env bash
# Fetch the pinned TypeScript compiler (dev-only declaration parser for the
# WebGPU binding generator) into .repos/typescript. Cached, sha256 verified,
# no package.json / node_modules / npm install involved.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
version="5.9.3"
archive_sha256="10e108c9cf7d5f2879053dff18515fb405abf2ccef63eaaf017d9c571687a1d3"
parent="$root/.repos"
dest="$parent/typescript"

if [ -f "$dest/package.json" ] && [ -s "$dest/lib/typescript.js" ]; then
  cached_version="$(awk -F'"' '/"version"[[:space:]]*:/ { print $4; exit }' "$dest/package.json" 2>/dev/null || true)"
  if [ "$cached_version" = "$version" ]; then
    echo "typescript: cached at .repos/typescript ($version)"
    exit 0
  fi
  echo "typescript: mismatched cache version '$cached_version' at $dest (expected $version); remove it and retry" >&2
  exit 1
fi

mkdir -p "$parent"
tmp="$(mktemp -d "$parent/.typescript-$version.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
archive="$tmp/typescript.tgz"
url="https://registry.npmjs.org/typescript/-/typescript-$version.tgz"
echo "typescript: fetching $url"
curl -fsSL "$url" -o "$archive"
printf '%s  %s\n' "$archive_sha256" "$archive" | sha256sum -c -
mkdir "$tmp/extract"
tar -xzf "$archive" -C "$tmp/extract" --strip-components=1
if [ ! -s "$tmp/extract/lib/typescript.js" ]; then
  echo "typescript: archive is missing lib/typescript.js" >&2
  exit 1
fi
mv "$tmp/extract" "$dest"
echo "typescript: $version -> .repos/typescript (sha256 verified)"
