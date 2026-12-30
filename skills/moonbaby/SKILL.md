---
name: moonbaby
description: "Build 3D WebGPU scenes in MoonBit with moonbaby, the MoonBit port of Babylon Lite (@babylonjs/lite). Use when writing or porting MoonBit code that renders with WebGPU (engines, scenes, cameras, lights, meshes, PBR/IBL materials, HDR/.env environments, skyboxes, KTX/KTX2 textures, glTF loading), when running moonbaby's JS-backend build/test/smoke toolchain, or when checking which upstream APIs are ported. Companion skill: babylite (upstream semantics and offline docs snapshot)."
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

## Current status: stage S6 (glTF/GLB + thin instances)

S0–S3 are closed and accepted; S4 (PBR direct lighting + WGSL composer), S5 (environment/IBL, HDR/.env skyboxes, Standard cube reflection, KTX/KTX2 2D main-thread loaders) and S6 (glTF/GLB static loading, common extensions, AssetContainer/shared geometry, full non-culling thin instances) pass all automated gates and are pending human acceptance. Packages:

- `andares/moonbaby/math` — pure MoonBit math mirroring upstream (`Vec2`/`Vec3`/`Vec4`/`Mat4`/`Quat`/`Color3`/`Color4`/`Aabb`/`Ray`/`SphericalCoordinates`/`PolarCoordinates`/`DecomposedTransform`/`ObservableVec3`/`ObservableQuat` and upstream `*InPlace`/`*ToRef`/`*IntoBuffer` functions). js + wasm-gc.
- `andares/moonbaby/gpu` — pure MoonBit WebGPU-shaped contract (handles, descriptors, enums/flags, `GpuError`, `GpuFeatures`/`GpuLimits`, async `on_done~`/`on_error?` callbacks, error scopes/lost/uncaptured, `Gpu::from_backend` / `Surface::from_backend`, `pub(open) trait GpuBackend`).
- `andares/moonbaby/gpu/js` — browser backend (js-only): `navigator_gpu() -> Gpu?`, `canvas_context(canvas) -> Surface?`, `external_image(source) -> ExternalImageSource`, owner-tracked resource table, Promise/sync-exception → `GpuError` bridge, error scopes; generated enums/features, full signature schema, 53 descriptor converters (unsigned u32 fields emitted via `set_u32`) and 111 per-overload call shells from pinned `@webgpu/types` via TypeScript AST (`tools/gen_gpu_binding.mjs`).
- `andares/moonbaby/gpu/mock` — pure MoonBit recording mock (`MockBackend::new`, `gpu()`, `surface()`, `log()`, `released_count()`, `set_surface_size(w, h)` for swapchain texture descriptors, outcome/feature/limit/message injection, `trigger_uncaptured_error`).
- `andares/moonbaby/texture` — pure textures: `Texture2D`, `CubeTexture` (contract struct with `texture`/`view`/`sampler`/`width`/`height`/`mip_level_count`/`format`/`usage`), `EnvironmentTextures`, `create_texture_2d_from_pixels`, `create_texture_2d_from_external_source`, `create_cube_texture_from_external_sources(device, sources, w, h)` (sources ordered `_px,_nx,_py,_ny,_pz,_nz`), `generate_mipmaps(device, tex, format, face?)` (optional `face` for per-layer mipmap), `prefilter_cube_texture(device, cube, options?)` / `dispose_prefiltered_cube_texture` (`PrefilterCubeTextureOptions::new(gamma_space?)`), KTX helpers `parse_ktx1` / `upload_ktx1` / `upload_ktx2_decoded` / `device_ktx2_caps` / `get_compressed_format` / `srgb_format`, `get_or_create_sampler` + bilinear/trilinear helpers, `acquire_texture` / `release_texture` / `acquire_gpu_texture` / `release_gpu_texture`, `clone_texture_2d`, `mip_level_count`. js + wasm-gc.
- `andares/moonbaby/environment` — pure environment parser and GPU pipelines (no DOM/JS/Promise, js + wasm-gc): `parse_rgbe(bytes)` (`HdrImage`), `compute_sh_from_equirect` (27-float polynomial), `polynomial_to_pre_scaled_harmonics` (36-float stride-4 SH), `parse_env_file(bytes)` (`ParsedEnv` with `face_bytes` encoded image slices in manifest order, `irradiance_sh`, `width`, `mip_count`, `image_type`), `equirect_to_cubemap_gpu(device, hdr, face_size)`, `prefilter_hdr_cubemap(device, src_tex)`, `generate_brdf_lut(device)`, `upload_cubemap_rgbd(device, images, width, mip_count)`, `decode_brdf_png(device, source, w, h)`, `load_hdr_environment_from_bytes(device, bytes, face_size?)`, `build_hdr_environment_textures` / `build_env_environment_textures` returning `@texture.EnvironmentTextures`. Errors raise `EnvironmentError` (`message()` holds upstream text).
- `andares/moonbaby/shader` — pure WGSL composer: `compose_shader` (topological fragment order, slot injection, section replacement, dedup, binding/BGL/vertex-layout emission), `compute_ubo_layout`, upstream 368-byte `SceneUniforms` WGSL/bytes (`scene_ubo_wgsl`, `scene_ubo_bytes`), `parse_wgsl_scalar_type` helpers and generic golden corpus. Depends only on `gpu`; js + wasm-gc.
- `andares/moonbaby/mesh` — pure geometry data: `create_box_data` / `create_sphere_data` / `create_ground_data` / `create_plane_data` / `create_torus_data` + option/data types (values match upstream).
- `andares/moonbaby/material` — pure material data + shader composition: `Material` closed enum (`Standard(StandardMaterialProps)` / `Pbr(PbrMaterialProps)`), `StandardMaterialProps`, `PbrMaterialProps` + `PbrMaterialProps::new(...)` + `create_pbr_material(props?)`, `set_pbr_emissive` / `get_pbr_emissive_color`, `set_pbr_alpha_cutoff` / `get_pbr_alpha_cutoff`, `set_standard_reflection_cube_texture` / `get_standard_reflection_cube_texture` (`StandardMaterialProps.reflection_level`), guards (`is_pbr_material` / `is_standard_material` / `get_material_family` / `as_*`), feature cache helpers (`material_features`, `mark_material_ubo_dirty`, `material_ubo_version`, `invalidate_material_features`), UV transform opt-ins (`enable_material_uv_transform`, `has_material_uv_transform`, `enable_standard_uv_offset`), upstream Standard/PBR WGSL templates + `compose_standard_shader` / `compose_pbr_shader` (direct-light GGX, IBL via `scene_features` `PBR_HAS_ENV`/`PBR_HAS_TONEMAP`, Standard `STD_HAS_CUBE_REFLECTION`, cotangent normal, emissive, alpha test/blend, per-texture UV transform) and UBO writers (`write_std_material_data`, `write_standard_uv_transform_*`, `write_pbr_material_data`). Depends on `math`, `texture`, `shader`.
- `andares/moonbaby/core` — pure engine/scene/render layer:
  - S5 rendering: Standard/PBR pipelines from the upstream composer, PBR IBL (`PBR_HAS_ENV` scene feature: BRDF LUT + prefiltered specular cube + SH + horizon/specular occlusion + energy conservation) and default Standard exponential tone mapping (`PBR_HAS_TONEMAP` → `1 - exp2(-1.590579*color)`), 368-byte `SceneUniforms` env/SH/blur/image-processing slices (`envRotationY` f36, canvas height f37, blur f38, lod offset f39, SH f40–75, exposure/contrast/lodScale/toneMap f76–79), IBL 4 extra group-1 bindings (`brdfLut`+sampler, specular cube+sampler) and Standard `cRT`/`cRS` cube reflection bindings, environment `rebuild` on tone-mapping toggle, internal order-0 solid/HDR/Standard cubemap skybox backgrounds (`add_deferred_builder` run in `register_scene`, unified `(order, seq)` sort with opaque order-100 / transparent order-150 meshes), `install_scene_environment(scene, env, tone_mapping_enabled)`, `set_scene_image_processing(scene, ImageProcessingUpdate::new(...), on_done~, on_error~)`, `set_environment_rotation` / `set_environment_lighting_rotation` / `set_environment_skybox_rotation` / `set_environment_blur` (`scene`, `Double`), `set_environment_primary_color` / `set_clear_color`, `compute_scene_environment_size`, `add_engine_disposable`, opportunistic `OPTIONAL_DEVICE_FEATURES` in `create_engine_with`.
  - engine & surface: `create_engine_with(gpu, surface, options?, on_done~, on_error~)` (pure layer), `EngineContext` (`device`, `surfaces`, `draw_call_count`), `SurfaceContext` (`format`, `msaa_samples`, `max_device_pixel_ratio` `Double?`, `sc_rt`), `SurfaceOptions::new(msaa_samples?=4, alpha_mode?=Opaque, format?, max_device_pixel_ratio?)`, `render_frame(engine, delta, surfaces?)` (raises `MoonbabyError` code 73 on foreign surface; skips when no contexts registered), `dispose_engine`, `on_engine_gpu_error` (returns cleanup), `capture_screenshot(surface, on_done~, on_error~)` → `Screenshot { width, height, data: Bytes }`.
  - scene & nodes: `create_scene_context(surface, options?)`, `add_to_scene(scene, SceneEntity::Mesh(m) / Light(l) / Camera(c) / Transform(t))` (raises on disposed mesh with code 916), `remove_from_scene` (releases mesh GPU buffers and retires it), `register_scene(scene, on_done~, on_error~)` (runs `sync_renderables` + task `preload`, then `frame_graph.build()` and surface registration; all-sync preload calls `on_done` synchronously; disposed/failed paths handled), `on_before_render(scene, cb)` (`cb: (Double) -> Unit` receives deltaMs), `dispose_scene`, `set_mesh_visible(node, visible)`; `IParentable` trait (`parent() -> &IWorldMatrixProvider?`, `set_parent(&IWorldMatrixProvider?)`) and `IWorldMatrixProvider` trait (`world_matrix()` / `world_matrix_version()`); `SceneNode : IWorldMatrixProvider + IParentable` (inherited methods promoted onto `&SceneNode`) implemented by `TransformNode` / `create_transform_node(...)`, `Mesh` and both light structs (lazy world matrix + monotonic `world_matrix_version`).
  - cameras: `Camera` (= `ArcRotateCamera`), `create_arc_rotate_camera(alpha, beta, radius, target : Vec3)` (defaults: fov 0.8, near 0.1, far 1000, inertia 0.9, angular_sensibility 1000, wheel_precision 3; pose setters `set_alpha` / `set_beta` / `set_radius` invalidate world matrix), `set_camera_limits(camera, ArcRotateCameraLimits, scene?) -> () -> Unit` (clamps the pose, zeroes inertia at the bound, setters self-clamp; disposer clears limits), `create_default_camera(scene)`, `get_view_matrix` / `get_projection_matrix` / `get_view_projection_matrix` / `get_camera_position`. Cameras also implement `IParentable` and `IWorldMatrixProvider`: a camera can be parented to any node/camera (`cam.set_parent(Some(node))`), and `add_to_scene` sets every child's parent to its entity including a `Camera` parent (children inherit `camera.world_matrix()` and follow camera motion).
  - lights: `create_hemispheric_light(direction?, intensity?)` (`diffuse_color` / `specular_color` / `ground_color`), `create_directional_light(direction, intensity?)` (`diffuse` / `specular`), `create_point_light(position, intensity?)` (`diffuse` / `specular` / `intensity` / `range`), `create_spot_light(position, direction, angle, exponent, intensity?)` (+ `angle` / `exponent`), wrapped as `Light::Hemispheric` / `Directional` / `Point` / `Spot`; `set_max_lights(n)` (raises on n < 1).
  - meshes: `create_box(engine, options?)`, `create_sphere(engine, options?)`, `create_ground(engine, options?)`, `create_plane(engine, options?)`, `create_torus(engine, options?)`, `create_mesh_from_data(engine, name, positions, normals, indices, uvs?)` (non-empty `uvs` uploads a `float32x2` UV buffer at `@location(2)`) — `mesh.set_material(@material.Material::Standard(props))` required (material-less meshes are skipped by the renderer).
  - frame graph: `FrameGraph::new()` / `build()` / `execute()` / `preload` / `dispose()`, `Task` trait (`task_id`/`name`/`engine`/`scene`/`record`/`execute?`/`preload` default sync callback/`dispose`), `add_task` / `add_task_before` / `add_task_after` / `add_task_at_start` (first arg `&TaskTarget`: `FrameGraph` or `SceneContext`), `RenderTarget` + `create_render_target` / `dispose_render_target`, `RenderTask` + `create_render_task` / `add_mesh_to_task` / `add_meshes_to_task`, `create_frame_graph_context` / `register_frame_graph_context` / `register_frame_graph_context_async(ctx, on_done~, on_error~)` / `unregister_frame_graph_context` / `dispose_frame_graph_context`.
  - errors: `MoonbabyError::LiteError(code, args)` / `MoonbabyError::Gpu(err)`; `decode_error(err)` returns upstream text (all 1532 upstream error codes ported, generated into `moonbaby/core/generated_error_messages.mbt` — never edit by hand).
- `andares/moonbaby/gltf` — pure glTF/GLB support (js + wasm-gc): GLB/JSON container parser, multi-buffer/data-URI resolution, accessors with sparse + interleaved extraction, primitive geometry conversion (names/colors/UV2/tangents/topology), hierarchy world matrices with RH→LH root, PBR material/channel/sampler assembly (KHR_texture_transform/emissive_strength/unlit, KHR_texture_basisu/webp source selection), image/ORM requests, lights/visibility/EXT instancing, `build_gltf_asset(engine, doc, textures, orm_composites)`.
- `andares/moonbaby/web` — js-only DOM and URL-loading boundary:
  - Engine/DOM: `create_engine(canvas : JsValue, options?, on_done~, on_error~)` (CSS px × DPR clamped by `max_device_pixel_ratio`, optional device features intersected with adapter), `start_engine` / `stop_engine` (rAF loop), `resize_engine`, `set_engine_size`, `attach_control(camera, canvas, scene?, options?) -> () -> Unit` (orbit, right-drag pan, wheel, touch pinch, inertia, `AttachControlOptions`), `create_texture_2d_from_external_image(engine, source : JsValue, options?, on_done~, on_error~)`, `get_canvas_by_id`, `bind_surface_canvas`.
  - URL texture/KTX loaders (all Promise→`on_done~`/`on_error~` callbacks returning `Unit`; errors delivered as `@core.MoonbabyError`, `decode_error` renders upstream text): `load_texture_2d(engine, url, options?, on_done~, on_error~)` (cache key = URL + effective `Texture2DOptions`, shares pending, evicts on failure, cache refs released on `dispose_engine`), `load_ktx_texture_2d(engine, base_url, suffixes, options?, on_done~, on_error~)` (feature-filtered suffixes in priority order, warn-and-continue on failure, fallback to `load_texture_2d(base_url)`; authored KTX1 mips used), `load_cube_texture(engine, base_url, ext?=".jpg", on_done~, on_error~)` (`${baseUrl}_px${ext}`…`${baseUrl}_nz${ext}` six faces, shared per-engine cache, failure evicts), `load_ktx2_texture_2d(engine, url, srgb?=false, on_done~, on_error~)` (real main-thread decoder with `device_ktx2_caps`).
  - Decoder boundary & cross-package helpers (not upstream barrel exports): `set_ktx2_decoder_url(url, wasm_urls? : Map[String, Map[String, String]])` (nested `transcoderName -> { property -> url }`, call before first KTX2 load), `load_ktx2_texture_2d_force_rgba(engine, url, on_done~, on_error~)` (`RGBA_CAPS` + `{forceRGBA:true}`), `load_ktx2_texture_2d_with_caps(engine, url, caps, on_done~, on_error~)`, `last_ktx2_transcoder_info() -> (String, Int32)`, `reset_ktx2_decoder_cache()`.
  -   - glTF loader (S6): `load_gltf(engine, GltfSource::Url/Bytes/Blob, on_done~, on_error~)` (fetch, external buffers, image bitmap/PNG decode, KTX2 decoder for extension textures, join-owned cleanup, ORM Canvas2D composite, `MoonbabyError` delivery); pair with `core.add_to_scene(scene, SceneEntity::Container(container))`, `core.get_container_meshes`, `core.Node` raw matrix creation and `thin_instance` APIs (`set_thin_instances`, `add_thin_instance`, `set_thin_instance_matrix/color(s)`, `set_thin_instance_count/draw_count`, `enable_thin_instance_*`, `flush_thin_instances`, `enable_thin_instance_world_bounds`).
  - Environment loaders (call before `register_scene`; return `EnvironmentTextures` via `on_done~`): `load_hdr_environment(scene, url, options? : HdrLoadOptions, on_done~, on_error~)` (`HdrLoadOptions::new(face_size?=256, use_cubemap_skybox?=false, skip_skybox?=false, skip_ground?=true, skybox_size?=…, skybox_position?=…)`; default builds solid skybox, `use_cubemap_skybox=true` builds HDR skybox; never builds ground; sets `toneMappingEnabled=false, exposure=0.8, contrast=1.2`) and `load_environment(scene, url, options? : EnvironmentLoadOptions, on_done~, on_error~)` (`EnvironmentLoadOptions::new(ground_texture_url?=…, skip_skybox?=…, skip_ground?=true, skybox_url?=…, skybox_size?=…, brdf_url?=…)`; default BRDF PNG bundled, default builds solid skybox unless `skybox_url` is `.env`/same URL which builds HDR skybox; `.dds` `skybox_url` or `ground_texture_url` immediately fail `Unsupported` before fetch; sets `toneMappingEnabled=true, exposure=0.8, contrast=1.2`). `load_skybox(scene, base_url, ext, size?=100, on_done~, on_error~)` loads six-face cube via cache and registers Standard cubemap skybox. Join-owned decode ensures every failed/succeeded branch's bitmaps are closed exactly once and late arrivals are released without unhandled rejections.
- `andares/moonkit/js` — JS bridge: `JsValue`, `bytes_of_array_buffer`, `JsPromise::{then, on_error}`.

Coverage snapshot (2026-12-30, S6): parity totals in `docs/parity.md` after S6 (includes `load_gltf`, `AssetContainer`, thin instances and glTF extension subset). Every registered upstream difference lives in `docs/divergences.md` (stable `DIV-xxx` ids).

### Minimal S2 scene (pure MoonBit app)

```moonbit
// In moon.pkg: import "andares/moonbaby/core", "andares/moonbaby/web", "andares/moonbaby/material", "andares/moonbaby/mesh"
fn main { () }  // call start() from an exported entry or `#export_name` foreign_library

fn start(canvas : @js.JsValue) -> Unit {
  @web.create_engine(canvas, on_done=fn(engine) {
    let scene = @core.create_scene_context(engine.surfaces[0])
    let camera = @core.create_arc_rotate_camera(0.0, 1.05, 6.5, { x: 0.0, y: 0.0, z: 0.0 })
    let sphere = @core.create_sphere(engine)
    sphere.set_material(@material.Material::Standard(@material.create_standard_material()))
    try! @core.add_to_scene(scene, @core.SceneEntity::Camera(camera))
    try! @core.add_to_scene(scene, @core.SceneEntity::Mesh(sphere))
    @core.register_scene(scene, on_done=fn() { () }, on_error=fn(err) { let _ = @core.decode_error(err) })
    let _detach = @web.attach_control(camera, canvas, scene=scene)
    @web.start_engine(engine)
  }, on_error=fn(err) { let _ = @core.decode_error(err) })
}
```
(For `#export_name` foreign libraries use synchronous `fn run() -> Unit` calling the callback-style `create_engine`; never declare `#export_name` on an `async fn`.)

Stages S5–S9 are planned in `docs/plan-v2.md` §3.

## Develop (pure `moon` toolchain, JS backend only)

```bash
moon check --target js
moon test --target js
moon test --target wasm-gc moonbaby/math moonbaby/gpu moonbaby/gpu/mock moonbaby/mesh moonbaby/shader moonbaby/material moonbaby/texture moonbaby/core moonbaby/environment   # pure layers
tools/check_pure_layers.sh   # no JS/DOM leakage in pure layers
tools/check_coverage.sh      # 100% branch coverage gate (all library packages)
node tools/check_webgpu_surface.mjs   # signature-level gpu contract gate (reads .mbti)
node --test tools/webgpu_generator_test.mjs   # generator / signature gate tests
node --test tools/error_messages_generator_test.mjs && node tools/gen_error_messages.mjs   # error table generator
node --test tools/shader_golden_generator_test.mjs && node tools/gen_shader_goldens.mjs   # shader/UBO golden generator
tools/smoke_chrome.sh        # headless Chrome (WebGPU/SwiftShader) demo/00-smoke DOM check
tools/check_demo.sh          # headless Chrome: 01–03 and all 5 modes of 04-environment; pass a demo name for one
tools/ci.sh                  # all gates including smoke and check_demo
tools/build_demo_site.sh && python3 -m http.server -d _site 8080
```

Consumer setup: `moon add andares/moonbaby`, `preferred_target = "js"`, and in `moon.pkg` import `"andares/moonbaby/core"` and `"andares/moonbaby/web"` (plus `"andares/moonbaby/material"`, `"andares/moonbaby/mesh"`, `"andares/moonbaby/math"`, `"andares/moonkit/js"` for `@js.JsValue` canvas handles). Pure logic tests can use `core` + `gpu/mock` on wasm-gc without `web`.

## Pitfalls (MoonBit JS backend)

- `extern "js"` is unsupported on `wasm-gc` (E4156): browser WebGPU targets the JS backend only; packages using it declare `supported_targets = "js"`.
- MoonBit cannot `import` npm ESM; `extern "js"` binds globals or inline lambdas only.
- `#export_name` on an `async fn` exports a CPS signature, not a Promise; use `Promise::from_async` or callback-style `on_done~` / `on_error?` parameters (as `gpu` does).
- `#external type` is `any` at runtime and in `.d.ts`; such types are confined to `gpu/js` — the `gpu` contract exposes pure MoonBit handles only (backend-agnostic by default, AGENTS hard rule 10).
- Introduced `core/async` adds ~57 KB to the bundle (debug); the gpu contract avoids it with callback-style promise bridges.
- Handwritten `extern "js"` parameters typed `Int64` reach JS as `BigInt` in the current toolchain: native WebGPU `double` WebIDL parameters (e.g. `GPUBuffer.getMappedRange(offset, size)`) reject `BigInt` (`Cannot convert a BigInt value to a number`) — wrap with `Number(v)` inside the JS string (already fixed in `gpu/js` `js_get_mapped_range` in S5; `getMappedRange()` with no args never hits this). Still never use negative `Int64`/`UInt64` sentinel bit patterns across JS boundaries; pass explicit booleans or `Double`.
- S5 Standard unlit convention is upstream Babylon's: when `disable_lighting = true`, the shader outputs `emissiveColor * diffuseColor * baseColor` and `emissive_color` defaults to `(0,0,0)` — set `props.emissive_color = { r: 1.0, g: 1.0, b: 1.0 }` for raw textured unlit output.
- S5 Standard reflection / env timing: `set_standard_reflection_cube_texture` writes the cube field but does not invalidate cached material features — set it before `add_to_scene`/`register_scene` or call `rebuild_material`. Never call `dispose_prefiltered_cube_texture` on a `load_cube_texture` result (those are cache-shared; the prefilter result is exclusively owned). `prefilter_cube_texture` and `load_hdr_environment`/`load_environment` pure pipelines return contract GPU handles and do not touch DOM.
- Coverage: `moon coverage report` has no threshold flag; run `tools/check_coverage.sh`. Run `moon coverage clean` before switching backends.
- Pure layers (`math`, `gpu`, `gpu/mock`, `mesh`, `shader`, `material`, `texture`, `core`, `environment`) must not reference `window`/`document`/`navigator`/`Promise`/`JsValue`/`extern "js"` — put DOM or rAF code in `moonbaby/web`. `check_pure_layers.sh` enforces this.
- S4 material semantics are explicit: setting scalar/vector fields on Standard/PBR props does NOT mark the material UBO dirty — call `@material.mark_material_ubo_dirty(Material::Pbr(props))` (or Standard) to re-upload; changing build-time fields (textures, alpha cutoff/emissive/UV transform presence, doubleSided, cull) needs `@core.rebuild_material(scene, material)` (or `rebuild_frame_graph=true`), because variants/pipelines are cached by feature bits. `create_pbr_material` copies props but `PbrMaterialProps::new` takes labeled overrides.
- `register_scene` and `register_frame_graph_context_async` are callback-based: always pass `on_done=fn() { ... }` and `on_error=fn(err) { ... }`; all-sync preload may call `on_done` synchronously before returning. Do not call `register_scene(scene)` with no callbacks.
- Composer golden tests under `moonbaby/shader` and `moonbaby/material` compare WGSL byte-for-byte with the pinned upstream `lib/*.js` output; regenerate with `node tools/gen_shader_goldens.mjs` rather than editing `generated_*_shader_goldens.mbt` by hand.
- Upstream divergences are not optional documentation: before shipping a deliberate API-shape or calling-logic difference, add a row to `docs/divergences.md` (AGENTS hard rule 11) and update `tools/parity-evidence.txt`; `tools/parity.mbtx` validates the registry fail-closed.
- `node.set_parent(p)` is the property setter for `parent` (`node.parent = p` upstream): it only replaces the parent pointer and invalidates caches (local TRS unchanged, public `children` arrays untouched). It is **not** the upstream `setParent(child, parent)` helper (which preserves world transform and updates `children` arrays; still deferred). When snapshotting `world_matrix()` across recomputes in tests, `.copy()` the returned `FixedArray` first because nodes reuse the same internal buffer.
- Trait objects (`&Trait`) do not compare equal by `physical_equal` even when wrapping the same struct — entities and tasks in `core` carry explicit `id` fields for identity.
- In WGSL never give vertex and fragment entry points the same name inside one module (`vs_main` / `fs_main`); `unmap()` detaches `getMappedRange()`'s buffer, so copy bytes out before calling `unmap()`; default stencil masks `0xffffffff` are negative in `Int32` and must be sent to WebGPU as unsigned 32-bit values (handled by `gpu/js`'s generated `set_u32`).

## References

- `docs/parity.md` — upstream API coverage table (generated; covers upstream-facing packages such as `math`, excludes the internal `gpu` contract/backends).
- `docs/demos.md` — demos; `docs/toolkit.md` — moonkit packages.
- `PORTING.md` — API mapping rules (mechanical `snake_case`, Promise→callback, union→enum, provenance headers).
- `docs/divergences.md` — single registry of deliberate upstream API/calling-logic divergences (`DIV-xxx`, surfaced as `partial` in `docs/parity.md`).
- `.agents/memory/MBTDEV.md` — MoonBit project conventions.
