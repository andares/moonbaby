#!/usr/bin/env bash
# Fetch the pinned upstream @babylonjs/lite package into .repos/ so that
# tools/parity.mbtx can read its index.d.ts. Dev-only, cached, gitignored.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
version="1.48.0"
archive_sha256="df9a9e3ed4a1dcccc58f8bf3c1fcbe8e476249e08f7e177aca12edc76e552034"
parent="$root/.repos/@babylonjs"
dest="$parent/lite"

cached_version() {
  awk -F'"' '/"version"[[:space:]]*:/ { print $4; exit }' "$dest/package.json"
}

if [ -f "$dest/package.json" ] || [ -e "$dest/index.d.ts" ]; then
  if [ -f "$dest/package.json" ] && [ -s "$dest/index.d.ts" ] && [ "$(cached_version)" = "$version" ]; then
    echo "upstream: cached at .repos/@babylonjs/lite ($version)"
    exit 0
  fi
  echo "upstream: invalid or mismatched cache at .repos/@babylonjs/lite; remove it and retry" >&2
  exit 1
fi
if [ -e "$dest" ]; then
  echo "upstream: incomplete cache directory at .repos/@babylonjs/lite; remove it and retry" >&2
  exit 1
fi

mkdir -p "$parent"
tmp="$(mktemp -d "$parent/.lite-$version.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
archive="$tmp/lite.tgz"
url="https://registry.npmjs.org/@babylonjs/lite/-/lite-$version.tgz"
echo "upstream: fetching $url"
curl -fsSL "$url" -o "$archive"
printf '%s  %s\n' "$archive_sha256" "$archive" | sha256sum -c -
mkdir "$tmp/extract"
tar -xzf "$archive" -C "$tmp/extract" --strip-components=1
if [ ! -s "$tmp/extract/index.d.ts" ]; then
  echo "upstream: archive is missing index.d.ts" >&2
  exit 1
fi
mv "$tmp/extract" "$dest"
echo "upstream: $version -> .repos/@babylonjs/lite (sha256 verified)"
