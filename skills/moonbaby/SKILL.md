---
name: moonbaby
description: "Build 3D WebGPU scenes in MoonBit with moonbaby, the MoonBit port of Babylon Lite (@babylonjs/lite). Use when writing or porting MoonBit code that renders with WebGPU (engines, scenes, cameras, lights, meshes, PBR materials, glTF loading), when running moonbaby's JS-backend build/test/smoke toolchain, or when checking which upstream APIs are ported. Companion skill: babylite (upstream semantics and offline docs snapshot)."
---

# moonbaby — Babylon Lite for MoonBit

moonbaby brings Babylon Lite's elegant WebGPU experience to MoonBit: a native MoonBit rewrite (not bindings) of `@babylonjs/lite@1.48.0` (Apache-2.0), targeting MoonBit's JavaScript backend and browser WebGPU, with zero npm runtime dependencies.

**This skill is the concise companion to `babylite`.** It holds only what is specific to moonbaby: package names, commands, porting state and pitfalls.

## Companion skill: babylite

Upstream semantics (what `createEngine`, `addToScene`, `registerScene`, `loadGltf` etc. mean, feature gaps, official architecture docs) live in the `babylite` skill. Install it alongside this one when possible:

```bash
moonx moonbit-community/skills download <owner>/babylite@<version> --extract <dir>
```

If you already have a local `babylite` skill (offline docs snapshot), just read that; no download needed. Skill publication on mooncakes.io is deferred to stage S9 (see `docs/plan-v2.md` §5).

Division of labour:

- **babylite** → upstream semantics, API behaviour, docs snapshot.
- **moonbaby (this skill)** → MoonBit API names, build/test/debug commands, pitfalls.
- `docs/parity.md` → which upstream symbols are already ported / deferred.

## Current status: stage S0 (skeleton + WebGPU smoke)

There is no public 3D API yet. Packages that exist:

- `andares/moonbaby/gpu` — minimal WebGPU binding used by the smoke page: `navigator_gpu`, `Gpu::request_adapter`, `GpuAdapter::request_device`, `canvas_context`, `GpuCanvasContext::{configure, current_texture_view}`, `GpuDevice::{queue, create_command_encoder, create_texture, create_buffer}`, `GpuCommandEncoder::{begin_clear_pass, copy_texture_to_buffer, finish}`, `GpuRenderPassEncoder::end`, `GpuQueue::submit`, `GpuTexture::create_view`, `GpuBuffer::{map_async_read, mapped_bytes, unmap}`, plus usage constants.
- `andares/moonkit/js` — JS bridge: `JsValue` (object/array/null/undefined/get/set/from_*/as_*/from_bytes), `bytes_of_array_buffer`, `JsPromise::{then, on_error}`.

Stages S1–S9 (math, gpu full bindings, core scene, materials, loaders, animation, publish) are planned in `docs/plan-v2.md` §3.

## Develop (pure `moon` toolchain, JS backend only)

```bash
moon check --target js
moon test --target js
tools/check_coverage.sh      # 100% branch coverage gate
tools/smoke_chrome.sh        # headless Chrome (WebGPU/SwiftShader) DOM check
tools/ci.sh                  # fmt, check, test, coverage, parity, smoke
tools/build_demo_site.sh && python3 -m http.server -d _site 8080
```

Consumer setup (when the library lands): `moon add andares/moonbaby`, `preferred_target = "js"`, and in `moon.pkg` `import { "andares/moonbaby/gpu" }` etc.

## Pitfalls (MoonBit JS backend)

- `extern "js"` is unsupported on `wasm-gc` (E4156): browser WebGPU targets the JS backend only; packages using it declare `supported_targets = "js"`.
- MoonBit cannot `import` npm ESM; `extern "js"` binds globals or inline lambdas only.
- `#export_name` on an `async fn` exports a CPS signature, not a Promise; use `Promise::from_async` or callback-style `on_done~` / `on_error?` parameters (as `gpu` does).
- `#external type` is `any` at runtime and in `.d.ts`; all WebGPU handles are opaque external types.
- Introduced `core/async` adds ~57 KB to the bundle (debug); the S0 gpu layer avoids it with callback-style promise bridges.
- Coverage: `moon coverage report` has no threshold flag; run `tools/check_coverage.sh`. Run `moon coverage clean` before switching backends.

## References

- `docs/parity.md` — upstream API coverage table (generated).
- `docs/demos.md` — demos; `docs/toolkit.md` — moonkit packages.
- `PORTING.md` — API mapping rules (mechanical `snake_case`, provenance headers).
- `.agents/memory/MBTDEV.md` — MoonBit project conventions.
