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

## Current status: stage S1 (math + gpu contract and backends)

There is no 3D scene API yet (the first real render demo lands in S2). Packages that exist:

- `andares/moonbaby/math` — pure MoonBit math mirroring upstream: `Vec2`/`Vec3`/`Vec4`/`Mat4`/`Quat`/`Color3`/`Color4`/`Aabb`/`Ray`/`SphericalCoordinates`/`PolarCoordinates`/`DecomposedTransform`/`ObservableVec3`/`ObservableQuat` and the upstream `*InPlace`/`*ToRef`/`*IntoBuffer` functions. js + wasm-gc.
- `andares/moonbaby/gpu` — pure MoonBit WebGPU-shaped contract covering the public WebGPU surface: handles (`Gpu`, `Adapter`, `Device`, `Queue`, `Buffer`, `Texture`, `TextureView`, `Sampler`, `ShaderModule`, `BindGroupLayout`, `BindGroup`, `PipelineLayout`, `RenderPipeline`, `ComputePipeline`, `CommandEncoder`, `RenderPassEncoder`, `ComputePassEncoder`, `CommandBuffer`, `RenderBundleEncoder`, `RenderBundle`, `QuerySet`, `ExternalTexture`, `Surface`), descriptors, enums/flags, `GpuError`, `GpuFeatures`/`GpuLimits`, async `on_done~`/`on_error?` callbacks, error scopes/lost/uncaptured errors, `Gpu::from_backend` / `Surface::from_backend`, and `pub(open) trait GpuBackend`.
- `andares/moonbaby/gpu/js` — browser backend (js-only): `navigator_gpu() -> Gpu?`, `canvas_context(canvas) -> Surface?`, `external_image(source) -> ExternalImageSource`, owner-tracked resource table, Promise/sync-exception → `GpuError` bridge, error scopes/lost/uncaptured errors; generated enums/features, full signature schema, 53 descriptor converters and 111 per-overload method/property call shells from pinned `@webgpu/types` via TypeScript AST (`tools/gen_gpu_binding.mjs`; public pure contract stays handwritten — `entry_point : String?` omits key, optional copy `size`, `CommandBufferDescriptor`, `None` slots map to JS `null`, `Buffer?` vertex buffer unbinds).
- `andares/moonbaby/gpu/mock` — pure MoonBit recording mock (`MockBackend::new`, `gpu()`, `surface()`, `external_image_source()`, `log()`, `call_count()`, `released_count()`, outcome/feature/limit/message/error-scope/lost/wgsl injection, `trigger_uncaptured_error`) for backend tests.
- `andares/moonkit/js` — JS bridge: `JsValue` (object/array/null/undefined/get/set/from_*/as_*/from_bytes), `bytes_of_array_buffer`, `JsPromise::{then, on_error}`.

Stages S2–S9 (core scene, materials, loaders, animation, publish) are planned in `docs/plan-v2.md` §3.

## Develop (pure `moon` toolchain, JS backend only)

```bash
moon check --target js
moon test --target js
moon test --target wasm-gc moonbaby/math moonbaby/gpu moonbaby/gpu/mock   # pure layers
tools/check_pure_layers.sh   # no JS/DOM leakage in pure layers
tools/check_coverage.sh      # 100% branch coverage gate (all library packages)
node tools/check_webgpu_surface.mjs   # signature-level gpu contract gate (reads .mbti)
node --test tools/webgpu_generator_test.mjs   # generator / signature gate tests
tools/smoke_chrome.sh        # headless Chrome (WebGPU/SwiftShader) DOM check
tools/ci.sh                  # fmt, check, test, pure layers, wasm-gc, coverage, parity, generated files, smoke
tools/build_demo_site.sh && python3 -m http.server -d _site 8080
```

Consumer setup (when the library lands): `moon add andares/moonbaby`, `preferred_target = "js"`, and in `moon.pkg` `import { "andares/moonbaby/gpu" }` / `"andares/moonbaby/math"` etc. The JS backend lives in the separate js-only package `andares/moonbaby/gpu/js`.

## Pitfalls (MoonBit JS backend)

- `extern "js"` is unsupported on `wasm-gc` (E4156): browser WebGPU targets the JS backend only; packages using it declare `supported_targets = "js"`.
- MoonBit cannot `import` npm ESM; `extern "js"` binds globals or inline lambdas only.
- `#export_name` on an `async fn` exports a CPS signature, not a Promise; use `Promise::from_async` or callback-style `on_done~` / `on_error?` parameters (as `gpu` does).
- `#external type` is `any` at runtime and in `.d.ts`; such types are confined to `gpu/js` — the `gpu` contract exposes pure MoonBit handles only (backend-agnostic by default, AGENTS hard rule 10).
- Introduced `core/async` adds ~57 KB to the bundle (debug); the gpu contract avoids it with callback-style promise bridges.
- `Int64` crossing `extern "js"` is numeric; negative values arrive as huge unsigned numbers (e.g. `-1L` → `18446744073709551615`), so never use negative `Int64` sentinels — pass explicit booleans or `Double` values.
- Coverage: `moon coverage report` has no threshold flag; run `tools/check_coverage.sh`. Run `moon coverage clean` before switching backends.

## References

- `docs/parity.md` — upstream API coverage table (generated; covers upstream-facing packages such as `math`, excludes the internal `gpu` contract/backends).
- `docs/demos.md` — demos; `docs/toolkit.md` — moonkit packages.
- `PORTING.md` — API mapping rules (mechanical `snake_case`, provenance headers).
- `.agents/memory/MBTDEV.md` — MoonBit project conventions.
