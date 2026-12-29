#!/usr/bin/env bash
# Fetch the pinned upstream @babylonjs/lite package into .repos/ so that
# tools/parity.mbtx can read its index.d.ts. Dev-only, cached, gitignored.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
version="${UPSTREAM_VERSION:-1.48.0}"
dest="$root/.repos/@babylonjs/lite"

if [ -f "$dest/package.json" ]; then
  echo "upstream: cached at .repos/@babylonjs/lite ($version)"
  exit 0
fi

mkdir -p "$dest"
url="https://registry.npmjs.org/@babylonjs/lite/-/lite-$version.tgz"
echo "upstream: fetching $url"
curl -fsSL "$url" | tar -xz -C "$dest" --strip-components=1
echo "upstream: $version -> .repos/@babylonjs/lite"
