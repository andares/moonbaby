#!/usr/bin/env bash
# Type-checks the hand-written npm declarations under moonbaby/facade/npm
# against their usage tests. Uses the pinned dev-only TypeScript compiler in
# .repos/typescript (tools/fetch_typescript.sh; sha256 verified, no npm
# install involved).
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

tools/fetch_typescript.sh

node .repos/typescript/lib/tsc.js \
  --noEmit --strict --target es2022 --module esnext --moduleResolution bundler \
  moonbaby/facade/npm/types_test.ts

echo "check_npm_types: OK"
