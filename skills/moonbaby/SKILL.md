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

## Current status: stage S3 (geometry factories + Standard texture/specular + camera/light follow-ups)

S0 (skeleton), S1 (math + GPU contract/backends), S2 (core rendering loop) and S3 are complete. Packages:

- `andares/moonbaby/math` — pure MoonBit math mirroring upstream (`Vec2`/`Vec3`/`Vec4`/`Mat4`/`Quat`/`Color3`/`Color4`/`Aabb`/`Ray`/`SphericalCoordinates`/`PolarCoordinates`/`DecomposedTransform`/`ObservableVec3`/`ObservableQuat` and upstream `*InPlace`/`*ToRef`/`*IntoBuffer` functions). js + wasm-gc.
- `andares/moonbaby/gpu` — pure MoonBit WebGPU-shaped contract (handles, descriptors, enums/flags, `GpuError`, `GpuFeatures`/`GpuLimits`, async `on_done~`/`on_error?` callbacks, error scopes/lost/uncaptured, `Gpu::from_backend` / `Surface::from_backend`, `pub(open) trait GpuBackend`).
- `andares/moonbaby/gpu/js` — browser backend (js-only): `navigator_gpu() -> Gpu?`, `canvas_context(canvas) -> Surface?`, `external_image(source) -> ExternalImageSource`, owner-tracked resource table, Promise/sync-exception → `GpuError` bridge, error scopes; generated enums/features, full signature schema, 53 descriptor converters (unsigned u32 fields emitted via `set_u32`) and 111 per-overload call shells from pinned `@webgpu/types` via TypeScript AST (`tools/gen_gpu_binding.mjs`).
- `andares/moonbaby/gpu/mock` — pure MoonBit recording mock (`MockBackend::new`, `gpu()`, `surface()`, `log()`, `released_count()`, `set_surface_size(w, h)` for swapchain texture descriptors, outcome/feature/limit/message injection, `trigger_uncaptured_error`).
- `andares/moonbaby/texture` — pure 2D textures: `Texture2D` (contract GPU handles, width/height, optional uv transform), `create_texture_2d_from_pixels(device, data, w, h, options?)`, `create_texture_2d_from_external_source(device, source, w, h, options?)`, `get_or_create_sampler`, `acquire_texture` / `release_texture`, `clone_texture_2d`, `generate_mipmaps`, `mip_level_count`.
- `andares/moonbaby/mesh` — pure geometry data: `create_box_data(options?)`, `create_sphere_data(options?)` + `BoxOptions` / `SphereOptions` / `BoxData` / `SphereMeshData` (values match upstream).
- `andares/moonbaby/material` — pure material data: `Material` closed enum (`Standard(StandardMaterialProps)`), `StandardMaterialProps` (`diffuse_color` / `emissive_color` / `ambient_color` / `specular_color` `Color3`, `diffuse_texture : Texture2D?`, `specular_power`, `alpha`, `alpha_cut_off`, `uv_scale`, `uv_offset`, `disable_lighting`, `back_face_culling`), `create_standard_material()`.
- `andares/moonbaby/core` — pure engine/scene/render layer:
  - engine & surface: `create_engine_with(gpu, surface, options?, on_done~, on_error~)` (pure layer), `EngineContext` (`device`, `surfaces`, `draw_call_count`), `SurfaceContext` (`format`, `msaa_samples`, `max_device_pixel_ratio` `Double?`, `sc_rt`), `SurfaceOptions::new(msaa_samples?=4, alpha_mode?=Opaque, format?, max_device_pixel_ratio?)`, `render_frame(engine, delta, surfaces?)` (raises `MoonbabyError` code 73 on foreign surface; skips when no contexts registered), `dispose_engine`, `on_engine_gpu_error` (returns cleanup), `capture_screenshot(surface, on_done~, on_error~)` → `Screenshot { width, height, data: Bytes }`.
  - scene & nodes: `create_scene_context(surface, options?)`, `add_to_scene(scene, SceneEntity::Mesh(m) / Light(l) / Camera(c) / Transform(t))` (raises on disposed mesh with code 916), `remove_from_scene` (releases mesh GPU buffers and retires it), `register_scene` (sync), `on_before_render(scene, cb)` (`cb: (Double) -> Unit` receives deltaMs), `dispose_scene`, `set_mesh_visible(node, visible)`; `IParentable` trait (`parent() -> &IWorldMatrixProvider?`, `set_parent(&IWorldMatrixProvider?)`) and `IWorldMatrixProvider` trait (`world_matrix()` / `world_matrix_version()`); `SceneNode : IWorldMatrixProvider + IParentable` (inherited methods promoted onto `&SceneNode`) implemented by `TransformNode` / `create_transform_node(...)`, `Mesh` and both light structs (lazy world matrix + monotonic `world_matrix_version`).
  - cameras: `Camera` (= `ArcRotateCamera`), `create_arc_rotate_camera(alpha, beta, radius, target : Vec3)` (defaults: fov 0.8, near 0.1, far 1000, inertia 0.9, angular_sensibility 1000, wheel_precision 3; pose setters `set_alpha` / `set_beta` / `set_radius` invalidate world matrix), `set_camera_limits(camera, ArcRotateCameraLimits, scene?) -> () -> Unit` (clamps the pose, zeroes inertia at the bound, setters self-clamp; disposer clears limits), `create_default_camera(scene)`, `get_view_matrix` / `get_projection_matrix` / `get_view_projection_matrix` / `get_camera_position`. Cameras also implement `IParentable` and `IWorldMatrixProvider`: a camera can be parented to any node/camera (`cam.set_parent(Some(node))`), and `add_to_scene` sets every child's parent to its entity including a `Camera` parent (children inherit `camera.world_matrix()` and follow camera motion).
  - lights: `create_hemispheric_light(direction?, intensity?)` (`diffuse_color` / `specular_color` / `ground_color`), `create_directional_light(direction, intensity?)` (`diffuse` / `specular`), `create_point_light(position, intensity?)` (`diffuse` / `specular` / `intensity` / `range`), `create_spot_light(position, direction, angle, exponent, intensity?)` (+ `angle` / `exponent`), wrapped as `Light::Hemispheric` / `Directional` / `Point` / `Spot`; `set_max_lights(n)` (raises on n < 1).
  - meshes: `create_box(engine, options?)`, `create_sphere(engine, options?)`, `create_ground(engine, options?)`, `create_plane(engine, options?)`, `create_torus(engine, options?)`, `create_mesh_from_data(engine, name, positions, normals, indices, uvs?)` (non-empty `uvs` uploads a `float32x2` UV buffer at `@location(2)`) — `mesh.set_material(@material.Material::Standard(props))` required (material-less meshes are skipped by the renderer).
  - frame graph: `FrameGraph::new()` / `build()` / `execute()` / `dispose()`, `Task` trait (`task_id`/`name`/`engine`/`scene`/`record`/`execute`/`dispose`), `add_task` / `add_task_before` / `add_task_after` / `add_task_at_start` (first arg `&TaskTarget`: `FrameGraph` or `SceneContext`), `RenderTarget` + `create_render_target` / `dispose_render_target`, `RenderTask` + `create_render_task` / `add_mesh_to_task` / `add_meshes_to_task`, `create_frame_graph_context` / `register_frame_graph_context` / `unregister_frame_graph_context` / `dispose_frame_graph_context`.
  - errors: `MoonbabyError::LiteError(code, args)` / `MoonbabyError::Gpu(err)`; `decode_error(err)` returns upstream text (all 1532 upstream error codes ported, generated into `moonbaby/core/generated_error_messages.mbt` — never edit by hand).
- `andares/moonbaby/web` — js-only DOM boundary: `create_engine(canvas : JsValue, options?, on_done~, on_error~)` (sizes canvas from CSS px × DPR clamped by `max_device_pixel_ratio`), `start_engine` / `stop_engine` (rAF loop; delta in ms: first frame 0, else `now - lastTime` or 16.667), `resize_engine`, `set_engine_size`, `attach_control(camera, canvas, scene?, options?) -> () -> Unit` (left-drag orbit, right-drag panning, wheel zoom, touch pinch, inertia via `on_before_render` when `scene` given, `AttachControlOptions` predicates/mappings; returned cleanup is idempotent), `create_texture_2d_from_external_image(engine, source : JsValue, options?, on_done~, on_error~)`, `get_canvas_by_id`, `bind_surface_canvas`.
- `andares/moonkit/js` — JS bridge: `JsValue`, `bytes_of_array_buffer`, `JsPromise::{then, on_error}`.

Coverage snapshot (2026-12-30): 126 upstream symbols `ported` and 68 `partial` in `docs/parity.md`. Every registered upstream difference lives in `docs/divergences.md` (stable `DIV-xxx` ids).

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
    @core.register_scene(scene)
    let _detach = @web.attach_control(camera, canvas, scene=scene)
    @web.start_engine(engine)
  }, on_error=fn(err) { let _ = @core.decode_error(err) })
}
```
(For `#export_name` foreign libraries use synchronous `fn run() -> Unit` calling the callback-style `create_engine`; never declare `#export_name` on an `async fn`.)

Stages S4–S9 are planned in `docs/plan-v2.md` §3.

## Develop (pure `moon` toolchain, JS backend only)

```bash
moon check --target js
moon test --target js
moon test --target wasm-gc moonbaby/math moonbaby/gpu moonbaby/gpu/mock moonbaby/mesh moonbaby/material moonbaby/core   # pure layers
tools/check_pure_layers.sh   # no JS/DOM leakage in pure layers
tools/check_coverage.sh      # 100% branch coverage gate (all library packages)
node tools/check_webgpu_surface.mjs   # signature-level gpu contract gate (reads .mbti)
node --test tools/webgpu_generator_test.mjs   # generator / signature gate tests
node --test tools/error_messages_generator_test.mjs && node tools/gen_error_messages.mjs   # error table generator
tools/smoke_chrome.sh        # headless Chrome (WebGPU/SwiftShader) demo/00-smoke DOM check
tools/check_demo.sh          # headless Chrome: every demo (01-clear, 02-lit-sphere); pass a demo name for one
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
- `Int64` crossing `extern "js"` is numeric; negative values arrive as huge unsigned numbers (e.g. `-1L` → `18446744073709551615`), so never use negative `Int64` sentinels — pass explicit booleans or `Double` values.
- Coverage: `moon coverage report` has no threshold flag; run `tools/check_coverage.sh`. Run `moon coverage clean` before switching backends.
- Pure layers (`math`, `gpu`, `gpu/mock`, `mesh`, `material`, `core`) must not reference `window`/`document`/`navigator`/`Promise`/`JsValue`/`extern "js"` — put DOM or rAF code in `moonbaby/web`. `check_pure_layers.sh` enforces this.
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
