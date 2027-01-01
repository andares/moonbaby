<!-- markdownlint-disable MD033 MD013 -->

# moonbaby

**Bringing Babylon Lite's elegant WebGPU experience to MoonBit.**

moonbaby is a MoonBit port of [Babylon Lite](https://doc.babylonjs.com/lite/) — the WebGPU-first, tree-shakable rendering library derived from Babylon.js. It rewrites Lite's plain-data factory API in MoonBit, targeting MoonBit's JavaScript backend and the browser's native WebGPU: no npm runtime dependency, no WebGL fallback, no classes.

> **Unofficial community port.** Not affiliated with or endorsed by the Babylon.js project. Babylon.js and Babylon Lite are trademarks of their respective owners. See [NOTICE](./NOTICE) and [LICENSE](./LICENSE).

## Status

**Stage S9 — release shape: JS/TS `mount` facade + npm package config + `<moonbaby-scene>` Web Component (`demo/08-embed`).** S0–S8 are closed and accepted; S9 passes all automated gates (pending human acceptance). Release preparation only — **no package, skill or npm artifact has been published yet** (see [docs/release.md](../docs/release.md)). Packages in `andares/moonbaby`:

- `andares/moonbaby/math` — pure MoonBit math (Vec2/Vec3/Vec4/Mat4/Quat/Color3/Color4/Aabb/Ray/Spherical/Polar/Observable*), js + wasm-gc, 100% branch coverage.
- `andares/moonbaby/gpu` — pure MoonBit WebGPU-shaped contract (handles, descriptors, enums/flags, error scopes, limits/features, `GpuBackend` trait, `Surface`); no JS or DOM types in its public API.
- `andares/moonbaby/gpu/js` — browser WebGPU backend (js-only): generated signature schema, descriptor converters (unsigned 32-bit fields emitted unsigned) and per-overload call shells from pinned `@webgpu/types` via TypeScript AST, plus handwritten resource/owner/error-scope/Promise bridges.
- `andares/moonbaby/gpu/mock` — pure MoonBit recording mock backend (ordered call log, injectable outcomes, released-handle tracking), testable on wasm-gc.
- `andares/moonbaby/mesh` — pure geometry data factories `create_box_data` / `create_sphere_data` / `create_ground_data` / `create_plane_data` / `create_torus_data` matching upstream values (js + wasm-gc).
- `andares/moonbaby/texture` — pure textures: `Texture2D`, `CubeTexture` (contract handles + metadata struct), `EnvironmentTextures` (specular cube, BRDF LUT, 27-float polynomial + 36-float pre-scaled SH), `prefilter_cube_texture` / `dispose_prefiltered_cube_texture` (GGX prefilter with exact mip0 copy), per-face `generate_mipmaps(..., face?)`, `parse_ktx1` / `upload_ktx1`, `upload_ktx2_decoded` / `device_ktx2_caps` / `srgb_format`, pooled bilinear/trilinear samplers and reference counting (contract GPU handles only, js + wasm-gc, 100% branch coverage).
- `andares/moonbaby/environment` — pure environment parsing and GPU pipelines (no DOM/Promise/JS): RGBE `.hdr` flat + RLE parser (`parse_rgbe`), irradiance SH integration + `polynomial_to_pre_scaled_harmonics`, `.env` manifest/binary parser (`parse_env_file`), equirect→cubemap compute, GGX prefilter, 256×256 BRDF split-sum LUT generation, RGBD cubemap/BRDF compute decode and `load_hdr_environment_from_bytes` (js + wasm-gc, 100% branch coverage).
- `andares/moonbaby/shader` — pure WGSL shader composer: fragment / template types, UBO layout (`compute_ubo_layout`), `compose_shader` (topological fragment order, slot injection, section replacement, dedup, binding/BGL/vertex layout generation), upstream 368-byte `SceneUniforms` WGSL/bytes and generic golden corpus; depends only on `gpu`, js + wasm-gc, 100% branch coverage.
- `andares/moonbaby/material` — pure material properties and shader assembly: closed `Material` enum (`Standard` / `Pbr`), `StandardMaterialProps`, `PbrMaterialProps` + `create_pbr_material` + `set_pbr_emissive` / `set_pbr_alpha_cutoff`, guards / family / explicit dirty/rebuild helpers, feature bits, upstream Standard and PBR WGSL templates (direct-light GGX, cotangent normal, alpha test/blend, UV transform), S7 shadow receiver fragments (PCF/ESM/omni with shadow slots and variant key), no-color/ESM caster views, `set_shadow_caster_material` chain/cycle helpers and `set_pbr_soft_transparent_shadow` / `set_standard_soft_transparent_shadow` Bayer-dithered caster fragments, and 24/UBO-layout material writers.
- `andares/moonbaby/picking` — pure GPU picker (js + wasm-gc): `create_gpu_picker`, `enable_detailed_picking` (gated on `primitive-index`), `pick_async_pixels`, `dispose_picker`, `PickingInfo` / `PickOptions` / `PickIgnore` / `ThinInstanceRange`, `get_picked_normal` / `get_picked_uv`; 1×1 rgba8unorm+r32float+depth24plus (+rgba32uint detail) targets, 24-bit ID shader, exact primitive barycentric/normal/UV decoding, thin-instance index/range GPU discard, serialized per-picker queue, lazy interleaved CPU de-stride, dispose/late-callback guards.
- `andares/moonbaby/core` — pure engine, surface, scene, `IParentable` / `IWorldMatrixProvider` hierarchy (nodes, lights and cameras as parents), `ArcRotateCamera` (+ `create_default_camera`, `set_camera_limits`), hemispheric/directional/point/spot lights (`set_max_lights`), mesh factories (`create_box` / `create_sphere` / `create_ground` / `create_plane` / `create_torus` / `create_mesh_from_data` with UV upload and zero-filled UV fallback), `AssetContainer` / `SceneEntity::Container` / `get_container_meshes`, shared-geometry reference counting and submit-fence GPU retirement, full non-culling thin instances (`set_thin_instances`, matrix/color/count/draw-count/world-bounds APIs), raw-matrix nodes, minimal `FrameGraph` / `Task` / `RenderTask` / `RenderTarget` / `FrameGraphContext` family, callback-based `register_scene` / `register_frame_graph_context_async` with task preload + first-frame variant precompile, `render_frame`, `capture_screenshot`, `dispose_scene` / `dispose_engine`, `MoonbabyError` + `decode_error` with the full 1532-entry upstream error table. Standard/PBR pipelines use the upstream composer output, 368-byte SceneUniforms, 64-byte-per-light UBO, explicit material UBO dirty/rebuild semantics, opaque/transparent stable ordering, texture ref-counting, 4x MSAA and reverse-Z depth. S5 adds IBL (`PBR_HAS_ENV`) and default Standard exponential tone mapping (`PBR_HAS_TONEMAP`) scene features, environment/image-processing 368-byte SceneUniforms slices, `install_scene_environment`, `set_scene_image_processing`, `set_environment_rotation` / `set_environment_lighting_rotation` / `set_environment_skybox_rotation` / `set_environment_blur`, `set_environment_primary_color`, order-0 solid/HDR/Standard skybox background renderables and opportunistic upstream `OPTIONAL_DEVICE_FEATURES` requests. S6 adds tangent-space/flat-normal/UV2/vertex-color/unlit/specular-AA/thin-instance PBR shader features and UBO writers. S7 adds non-CSM shadow generators/tasks (direction ESM with Gaussian blur, directional/spot PCF, point-light six-face omni PCF, `register_scene_with_shadow_support`, caster sets, readiness/enabled), per-mesh light filtering/selection (four LightBase include/exclude filters with object/string-ID semantics), Mesh string `id` + `receive_shadows`/`pickable` + lazy CPU geometry + `dispose_mesh_gpu`, and lifecycle (`on_scene_dispose`, `unregister_scene`, `rebuild_scene_renderables`, `remove_mesh(es)_from_task`, `wait_for_gpu_idle`, `wait_for_gpu_resource_retirements`). S8 adds the pure animation core (evaluation/easing staleness, groups/manager/tasks, typed property targets and blended mixers, masks, fading, curve editing, frame interpolation, glTF TRS/skin/morph controllers), skeleton/morph GPU runtimes and Standard/PBR deformation shaders, deformation-aware shadow bounds/casters and picking, and `demo/07-animated-gltf`.
- `andares/moonbaby/web` — js-only DOM boundary (`create_engine(canvas, …)`, `start_engine` / `stop_engine`, `resize_engine` / `set_engine_size`, `attach_control` orbit/pan/wheel/touch-pinch + inertia + `AttachControlOptions`, `create_texture_2d_from_external_image`), plus URL loaders and decoder boundary: `load_texture_2d` (URL+options cache), `load_ktx_texture_2d` (KTX1 + PNG fallback), `load_ktx2_texture_2d` and `set_ktx2_decoder_url` (self-hosted main-thread KTX2 decoder, cached instance with retry on failure), `load_cube_texture` (shared six-face cache), `load_hdr_environment` and `load_environment` (join-owned face/BRDF decode and upstream image-processing side effects), `load_skybox`, and `load_gltf` (`GltfSource::Url`/`Bytes`/`Blob` callbacks, external buffers/images, KTX2 textures, Canvas2D ORM compositing, unsupported-extension warnings), and S7 `pick_async` (CSS-space coordinates converted to backing pixels then delegated to pure `picking.pick_async_pixels`), plus S8 `start_animation_manager` / `stop_animation_manager` rAF loop.
- `andares/moonbaby/facade` — js-only JS/TS boundary: `FacadePlatform` trait (`WebPlatform` delegates to `@web`, tests inject a stub + `@gpu/mock`), JS option parsing with `FacadeError` validation, `mount(canvas, options) -> Promise<App>` (only `#export_name`; `mount_with_platform` is the same entry with an injected platform) covering model / environment (`.hdr` / `.env`) / camera / shadows (PCF directional) / background / primitives (sphere, box, ground, plane, torus with PBR or Standard materials) / animation (play/pause/stop/seek by clip name) / toneMapping / onPick; rejects with `{ code, message }` after releasing partial resources; app methods `setCamera`, `resize`, `playAnimation`, `pauseAnimation`, `stopAnimation`, `seekAnimation`, `capture` and idempotent `dispose`; `npm/` ships the hand-written `moonbaby.d.ts`, `element.js` (`<moonbaby-scene>`), `element.d.ts`, `README.md` and the tsc type tests.
- `andares/moonbaby/gltf` — pure glTF 2.0/GLB loader (js + wasm-gc): container/JSON parser, multi-buffer/data-URI resolution, accessor extraction (sparse/interleaved/stride/normalized), primitive geometry, hierarchy world matrices (RH→LH root), PBR material/sampler/channel assembly with common extensions (KHR_texture_transform, EXT_texture_webp, KHR_texture_basisu, KHR_materials_emissive_strength/unlit, KHR_lights_punctual, KHR_node_visibility, EXT_mesh_gpu_instancing) and `build_gltf_asset`.
- `andares/moonkit/js` — utility package (`JsValue` and `JsPromise` bridge).

Demos: `demo/00-smoke` (clear + pixel readback), `demo/01-clear` (lit sphere and box, 4× MSAA, orbit camera), `demo/02-lit-sphere` (textured Standard sphere + ground + torus, four light kinds, orbit/pan/pinch with limits), `demo/03-pbr-sphere` (PBR metallic/roughness matrix + composite sphere), `demo/04-environment` (CC0 `studio_small_09` HDR IBL + HDR skybox, `.env` + solid skybox, Standard six-face skybox + cube reflection, and KTX1/KTX2 self-test modes — all offline with self-hosted decoder assets), **`demo/05-gltf-viewer`** (BoomBox GLB PBR viewer + `?mode=instancing` EXT/manual thin-instance controls), **`demo/06-shadows`** (default directional ESM + `?mode=pcf|spot|point|pick`: soft-transparent caster, caster override, GPU picking and lifecycle), **`demo/07-animated-gltf`** (default animation + skeleton/morph shadows + fixed seek; `?mode=blend|property|pick|std-skel` for weight/additive/mask blending, property/curve/frame interpolation, deformed GPU picking, and Standard skeleton late opt-in), and **`demo/08-embed`** (static page loading the built npm package: direct `mount()` scene with model/HDR/shadows/primitives/animation/picking plus a `<moonbaby-scene>` element). API coverage: **205 `ported` + 153 `partial`** symbols in [docs/parity.md](../docs/parity.md) (registered differences in [docs/divergences.md](../docs/divergences.md), 184 rows; the remaining 1904 upstream symbols are classified for 0.1.0 in `tools/parity-scope.txt`: 750 `core-subset-gap` + 294 `adjacent-not-started` + 860 `out-of-scope`). Other lists: utilities [docs/toolkit.md](../docs/toolkit.md), demos [docs/demos.md](../docs/demos.md). Port conventions: [PORTING.md](./PORTING.md).

The port follows the ten-stage plan in [docs/plan-v2.md](../docs/plan-v2.md) (S0–S9). S9 release prep is implemented; the real publish round follows `docs/release.md` (see `specs/PLAN.md`).

A quick executable check of the utility package:

```mbt check
///|
test {
  let o = @js.JsValue::object()
  @js.JsValue::set(o, "answer", @js.JsValue::from_int(42))
  inspect(@js.JsValue::as_int(@js.JsValue::get(o, "answer")), content="42")
}
```

## Develop

Requirements: the MoonBit toolchain (`moon`), Node.js 22+ (the headless smoke driver uses the built-in WebSocket client), and Chrome/Chromium. Python 3 is only needed for the optional `python3 -m http.server` demo preview below.

```bash
moon check --target js
moon test --target js
moon test --target wasm-gc moonbaby/math moonbaby/gpu moonbaby/gpu/mock moonbaby/mesh moonbaby/shader moonbaby/material moonbaby/texture moonbaby/core moonbaby/environment moonbaby/gltf moonbaby/picking   # pure layers
tools/check_pure_layers.sh     # no JS/DOM leakage in pure layers
tools/check_coverage.sh        # 100% branch coverage gate (all library packages)
node tools/check_webgpu_surface.mjs   # signature-level WebGPU contract completeness gate (.mbti)
tools/check_npm_types.sh       # type-check the hand-written npm declarations (pinned tsc)
tools/build_npm_package.sh     # build the npm package dir into _build/npm/moonbaby (no publish)
tools/check_skill_package.sh   # validate skills/moonbaby against mooncakes skill constraints
# tools/check_npm_package.sh   # release round only: npm pack + tarball install + Vite build + Chrome
node --test tools/webgpu_generator_test.mjs   # binding generator / signature gate tests
node --test tools/error_messages_generator_test.mjs && node tools/gen_error_messages.mjs   # upstream error-message table generator
node --test tools/shader_golden_generator_test.mjs && node tools/gen_shader_goldens.mjs   # upstream WGSL/UBO golden generator
node tools/gen_environment_fixtures.mjs && node --test tools/environment_golden_generator_test.mjs && node tools/gen_environment_goldens.mjs   # S5 environment/KTX fixtures and upstream goldens
node tools/gen_gltf_fixtures.mjs && node --test tools/gltf_golden_generator_test.mjs && node tools/gen_gltf_goldens.mjs   # S6 glTF fixtures and upstream goldens
node --test tools/shadow_golden_generator_test.mjs && node tools/gen_shadow_goldens.mjs   # S7 shadow goldens (configs/UBOs/matrices/WGSL)
node --test tools/picking_golden_generator_test.mjs && node tools/gen_picking_goldens.mjs   # S7 picking goldens (VP/shader/detail/helpers)
node --test tools/animation_golden_generator_test.mjs && node tools/gen_animation_goldens.mjs   # S8 animation goldens (easing/evaluation)
tools/check_demo_assets.sh   # offline sha256 verification of committed CC0 HDR and self-hosted KTX2 decoder
tools/smoke_chrome.sh          # headless Chrome: demo/00-smoke clear + pixel readback
tools/check_demo.sh            # headless Chrome: every demo (01–07 and all 04/05/06/07 modes); pass a demo name to run just one
tools/ci.sh                    # every gate: fmt, check, test, pure layers, wasm-gc, coverage, parity, generated files, smoke, check_demo
```

Demo usage:

```bash
tools/build_demo_site.sh            # builds every demo/ into _site/<name>/main.js + index.html
python3 -m http.server -d _site 8080
# then open (a WebGPU-capable Chrome/Chromium):
#   http://localhost:8080/01-clear/        S2: lit sphere + box, drag to orbit / wheel to zoom
#   http://localhost:8080/02-lit-sphere/   S3: textured sphere + ground + torus, drag orbit / right-drag pan / wheel or pinch zoom
#   http://localhost:8080/03-pbr-sphere/   S4: PBR metallic/roughness matrix + composite sphere + Standard ground, drag to orbit
#   http://localhost:8080/04-environment/  S5: CC0 HDR IBL spheres + HDR skybox, rotation & blur sliders (also ?mode=env, ?mode=standard, ?mode=ktx, ?mode=lighting)
#   http://localhost:8080/05-gltf-viewer/  S6: BoomBox GLB PBR viewer; ?mode=instancing for EXT + manual thin instances
#   http://localhost:8080/06-shadows/      S7: ESM/PCF/spot/point shadows, soft casters, GPU picking; ?mode=pcf|spot|point|pick
#   http://localhost:8080/07-animated-gltf/ S8: animated glTF, skeleton/morph, deformed shadows/picking; ?mode=blend|property|pick|std-skel
#   http://localhost:8080/08-embed/       S9: npm ESM mount() + <moonbaby-scene> Web Component from the built package
tools/check_demo.sh                 # headless Chrome check for all demos and 04 modes (pixels, GPU/decoder checks, local-only network, CDP drag)
tools/check_demo.sh 04-environment  # run only demo 04 (all five modes)
tools/check_demo.sh 05-gltf-viewer  # run only demo 05 (default + instancing modes)
tools/check_demo.sh 06-shadows       # run only demo 06 (ESM/PCF/spot/point/pick modes)
tools/check_demo.sh 07-animated-gltf # run only demo 07 (default/blend/property/pick/std-skel modes)
```

Each demo is pure MoonBit + a static `index.html`; `tools/check_demo.sh` verifies the same pages headlessly (DOM status, centre pixel vs corner pixel, real CDP drag changing the frame hash; `02-lit-sphere` checks chromatic centre pixel; `03-pbr-sphere` checks smooth vs rough metal difference and composite chroma/brightness; `04-environment` runs five URL modes, checks GPU prefilter copy/dispatch execution, reversible rotation/blur sliders, `.env` defaults, Standard reflection clear/rebuild and real KTX2 decoder ASTC/BC7/RGBA8 uploads with a local-origin-only, zero-HTTP-error network log).

Environment & KTX usage notes:

- Call `load_hdr_environment` / `load_environment` **before** `register_scene` (with meshes already added) so deferred skybox builders see mesh bounds and your pre-registration image-processing changes. Call `set_environment_rotation` / `set_environment_skybox_rotation` / `set_environment_blur` once before skybox build to install their skybox shader patch path; later lighting-rotation and blur updates flow through the scene UBO.
- KTX2 decoding uses the real upstream decoder lazily on first use. By default it loads from the pinned upstream CDN URL; to self-host, call `set_ktx2_decoder_url(script_url, wasm_urls=...)` before the first KTX2 load and point `MSCTranscoder.JSModuleURL` / `WasmModuleURL`, every `LiteTranscoder_UASTC_*` `WasmModuleURL` and `ZSTDDecoder.WasmModuleURL` at local files (see `demo/04-environment/main/main.mbt` `local_ktx2_urls()` and `demo/assets/ktx2-decoder/`).

Publishing notes (tooling ready, nothing published yet — see `docs/release.md`):

- one command: `pnpm release <patch|minor>` (dry-run / prepare-only / manual / resume variants in `docs/release.md`). It bumps the versions, rewrites the workspace pins, archives `CHANGELOG.dev.md`, runs the full gates, commits + tags locally, asks for confirmation, then publishes.
- mooncakes: the main library is `andares/moonbaby`, the utilities `andares/moonkit`. moonkit is bumped (same patch/minor step) and published **only when `moonkit/` changed** since the last `moonkit-v<x.y.z>` tag; it is always published before moonbaby (the registry validates the exact pin).
- npm: the JS/TS entry ships as `moonbaby` (built by `tools/build_npm_package.sh`; `@andares/moonkit` is **not** published to npm because the facade bundle already contains `moonkit/js`). A `v<x.y.z>` tag triggers `.github/workflows/publish.yml`, which runs `npm stage publish` through OIDC trusted publishing; a maintainer approves the staged version with 2FA before it becomes public. The first release is published locally with `--manual` (`npm publish` with interactive 2FA) to create the package.
- skill: `skills/moonbaby` (validated by `tools/check_skill_package.sh`); published separately with `pnpm release-skill`; `scripts/install-skills.sh` installs it together with the companion `babylite` skill.
- `demo/08-embed` usage: after `tools/build_demo_site.sh`, open `/08-embed/` — `mount()` and `<moonbaby-scene>` share the page.

## License

[Apache-2.0](./LICENSE), following upstream. See [NOTICE](./NOTICE) for attribution and modification statements.

---

<p align="center">
  <sub>Built with <a href="https://github.com/earendil-works/pi-coding-agent"><b>pi</b></a> + <a href="https://github.com/andares/pi-toolkits"><b>@andares/pi-toolkits</b></a> — an agent-driven toolkit for pi.</sub><br/>
  <a href="https://www.npmjs.com/package/@andares/pi-toolkits"><img alt="npm" src="https://img.shields.io/npm/v/@andares/pi-toolkits?label=pi-toolkits&logo=npm"></a>
  <a href="https://github.com/andares/pi-toolkits"><img alt="GitHub" src="https://img.shields.io/badge/github-andares%2Fpi--toolkits-181717?logo=github"></a>
</p>
