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

echo "== pure layers (no JS/DOM leakage)"
tools/check_pure_layers.sh

echo "== moon check --deny-warn --target wasm-gc (pure packages)"
moon check --deny-warn --target wasm-gc moonbaby/math moonbaby/gpu moonbaby/gpu/mock moonbaby/mesh moonbaby/shader moonbaby/material moonbaby/texture moonbaby/core moonbaby/environment moonbaby/gltf moonbaby/picking

echo "== moon test --target wasm-gc --deny-warn (pure packages)"
moon test --target wasm-gc --deny-warn moonbaby/math moonbaby/gpu moonbaby/gpu/mock moonbaby/mesh moonbaby/shader moonbaby/material moonbaby/texture moonbaby/core moonbaby/environment moonbaby/gltf moonbaby/picking

echo "== coverage (100% branch, library packages)"
tools/check_coverage.sh

echo "== S8 animation goldens up to date"
node --test tools/animation_golden_generator_test.mjs
node tools/gen_animation_goldens.mjs
git diff --exit-code -- moonbaby/core/generated_animation_goldens.mbt

echo "== S6 glTF fixtures/goldens up to date"
node --test tools/gltf_golden_generator_test.mjs
node tools/gen_gltf_fixtures.mjs
node tools/gen_gltf_goldens.mjs
git diff --exit-code -- moonbaby/gltf/generated_gltf_fixtures.mbt moonbaby/gltf/generated_gltf_goldens.mbt demo/assets/gltf

echo "== lists (docs/toolkit.md, docs/demos.md in sync)"
for mbti in moonkit/*/pkg.generated.mbti; do
  [ -f "$mbti" ] || continue
  pkg="$(sed -n 's/^package "\(.*\)"$/\1/p' "$mbti" | head -1)"
  if ! grep -Fq "| \`$pkg\` |" docs/toolkit.md; then
    echo "docs/toolkit.md has no registry row for $pkg" >&2
    exit 1
  fi
done
for d in demo/*/; do
  # Shared support modules (demo/support) are not demo pages; demo pages are
  # directories holding an index.html (MoonBit modules or static S9 pages).
  [ -f "$d/index.html" ] || continue
  name="$(basename "$d")"
  if ! grep -Fq "| \`demo/$name\` |" docs/demos.md; then
    echo "docs/demos.md has no registry row for demo $name" >&2
    exit 1
  fi
done

echo "== parity (generator tests + docs/parity.md must be current)"
moon test --target native --deny-warn tools/parity.mbtx
tools/fetch_upstream.sh
moon run --target native tools/parity.mbtx
git diff --exit-code -- docs/parity.md

echo "== generated upstream error messages up to date"
node --test tools/error_messages_generator_test.mjs
node tools/gen_error_messages.mjs
git diff --exit-code -- moonbaby/core/generated_error_messages.mbt

echo "== generated upstream shader goldens up to date"
node --test tools/shader_golden_generator_test.mjs
node tools/gen_shader_goldens.mjs
git diff --exit-code -- moonbaby/shader/generated_shader_goldens.mbt moonbaby/material/generated_material_shader_goldens.mbt

echo "== generated S7 shadow/picking goldens up to date"
node --test tools/shadow_golden_generator_test.mjs
node --test tools/picking_golden_generator_test.mjs
node tools/gen_shadow_goldens.mjs
node tools/gen_picking_goldens.mjs
git diff --exit-code -- moonbaby/material/generated_shadow_goldens.mbt moonbaby/picking/generated_picking_goldens.mbt

echo "== generated WebGPU bindings up to date (TypeScript AST + pinned @webgpu/types)"
tools/fetch_webgpu_types.sh
tools/fetch_typescript.sh
node --test tools/webgpu_generator_test.mjs
node tools/gen_gpu_binding.mjs
git diff --exit-code -- \
  moonbaby/gpu/generated_webgpu_enums.mbt \
  moonbaby/gpu/js/generated_webgpu_schema.mbt \
  moonbaby/gpu/js/generated_webgpu_descriptors.mbt \
  moonbaby/gpu/js/generated_webgpu_calls.mbt

echo "== npm declarations type-check (hand-written facade .d.ts)"
tools/check_npm_types.sh

echo "== skill package constraints (skills/moonbaby)"
tools/check_skill_package.sh

echo "== module archives package cleanly (moon package --list)"
(cd moonbaby && moon package --list >/dev/null 2>&1) || { echo "moon package --list failed for moonbaby" >&2; exit 1; }
(cd moonkit && moon package --list >/dev/null 2>&1) || { echo "moon package --list failed for moonkit" >&2; exit 1; }

echo "== version pins (workspace moon.mod imports match module versions)"
tools/check_version_pins.sh

echo "== release scripts unit tests (scripts/lib)"
node --test scripts/lib/release-core.test.mjs

echo "== WebGPU signature-level contract completeness"
moon check --deny-warn --target js
node tools/check_webgpu_surface.mjs

echo "== S5 environment assets and goldens up to date"
tools/check_demo_assets.sh
node --test tools/environment_golden_generator_test.mjs
node tools/gen_environment_fixtures.mjs
node tools/gen_environment_goldens.mjs
git diff --exit-code -- moonbaby/environment/generated_environment_fixtures.mbt moonbaby/environment/generated_default_brdf.mbt moonbaby/environment/generated_environment_goldens.mbt moonbaby/core/generated_background_goldens.mbt moonbaby/core/generated_background_wgsl.mbt moonbaby/texture/generated_ktx_goldens.mbt moonbaby/material/generated_ibl_wgsl.mbt demo/assets/environment
test -z "$(git ls-files --others --exclude-standard -- demo/assets)"

echo "== headless Chrome WebGPU smoke"
tools/smoke_chrome.sh

echo "== headless Chrome demos (01..08 all modes)"
tools/check_demo.sh

echo "== CI OK"
