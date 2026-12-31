# PORTING.md — how moonbaby follows Babylon Lite

moonbaby is a MoonBit rewrite of [`@babylonjs/lite`](https://github.com/BabylonJS/Babylon-Lite) v1.48.0 (Apache-2.0). This file records the rules that keep the port faithful.

## API rule

The public MoonBit API mirrors upstream mechanically: the same function names in `snake_case`, the same parameter order, the same optional parameters, and the same return semantics. `createEngine(canvas, options)` becomes `create_engine(canvas, options?)`, `attachControl(camera, canvas, scene)` becomes `attach_control(camera, canvas, scene)`, and so on.

Until the API surface has fully caught up with upstream, the public API must follow upstream strictly. After parity is reached, deviation may be considered case by case (operator decision, 2026-12-29).

Internal file and package organisation may be adjusted freely (for example merging mutually recursive types into one package, because MoonBit packages cannot import each other cyclically) as long as the public names and shapes stay mapped 1:1.

Design references for upstream semantics: the `babylite` skill (offline snapshot of the official docs, including the 61-page architecture specification), the upstream npm package's `index.d.ts` (fetched by `tools/fetch_upstream.sh` into `.repos/`), and the upstream `lib/*.js` sources in the same checkout.

## Naming

- Functions and values: `camelCase` → `snake_case` (digits stay attached: `maxTextureDimension2D` → `max_texture_dimension2d`). MoonBit keywords take a trailing underscore (`type_`, `module_`).
- Types: upstream interfaces keep their names (`PbrMaterialProps` → `PbrMaterialProps`); primitives use MoonBit names (`Double`, `Int`, `Bool`, `String`, `Bytes`).
- Plain tuples (`[x, y, z]`) and objects (`{x, y, z}`) become the renderer's own `Vec3`-style value types once the math package lands (S1); until then the thin WebGPU layer passes plain JS objects/values.
- Constant enums replace string unions when the value set is closed; at the WebGPU JS boundary they are converted back to the upstream strings.

## Files and headers

One upstream `src/**/<name>.ts` maps to one MoonBit file of the same stem in `snake_case` (`create-sphere.ts` → `create_sphere.mbt`), except where a package's internal layout is deliberately reorganised.

Every ported MoonBit file starts with a one-line provenance header (pure reproduction of upstream code or closely-followed structure):

```moonbit
// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): src/mesh/create-sphere.ts
```

Non-ported files (MoonBit-only utilities, harnesses, demos) carry no header.

## Licence and attribution

- `LICENSE` is the upstream Apache-2.0 text, unchanged.
- `NOTICE` states the derivation, the modifications, and that upstream's bundled third-party vendor libraries are not included.
- `README.mbt.md` carries the "unofficial port" disclaimer.

## Type and contract mappings (since S2)

| Upstream (`@babylonjs/lite@1.48.0`) | moonbaby (S2+) | Notes |
| --- | --- | --- |
| `Promise<T>` return (`createEngine`, `registerScene`, `registerFrameGraphContextAsync`, `startEngine`, `captureScreenshot`, …) | `on_done~` / `on_error~` callbacks, or synchronous return when there is no async work in that stage | S4: `register_scene` / `register_frame_graph_context_async` use `on_done~` / `on_error~` callbacks (all-sync preload completes synchronously); `start_engine` stays synchronous; `create_engine` / `create_engine_with` / `capture_screenshot` use callbacks |
| `Float32Array` / `Uint32Array` / `Uint8ClampedArray` | `FixedArray[Double]` / `FixedArray[Int]` / `Bytes` (screenshots) | GPU upload packs little-endian f32 / u32 bytes via `moonbitlang/core/buffer` |
| `[r, g, b]` colour tuple vs `Vec3` position/direction | `Color3` for colours, `math.Vec3` for positions / directions | both `pub(all) struct` with `mut` fields |
| Optional position argument `options?: …` | Labelled optional parameter `options? : …` (callers write `options=…`) | Omitting an optional leaves it `None` |
| Union types (`Material`, `SceneEntity`, `LightBase`) | Closed `pub(all) enum` (`Material` has `Standard(StandardMaterialProps)` and `Pbr(PbrMaterialProps)` in S4) | Extended as new material / entity kinds land; MaterialView is deferred |
| Interfaces with fields and methods (`SceneNode`, `Task`, …) | `pub(open) trait` (methods only) + `struct` holding fields; writable properties get `set_*` methods (`pub` fields are readable externally) | Upstream `Task` interface methods map to trait methods extended onto `RenderTask` |
| `IParentable` / `IWorldMatrixProvider` (`parent` / `worldMatrix`) | `IParentable` / `IWorldMatrixProvider` `pub(open) trait` (`parent()` / `set_parent(&IWorldMatrixProvider?)`, `world_matrix()` / `world_matrix_version()`) | Parent type matches upstream `IWorldMatrixProvider` (`nodes`, `lights` and `ArcRotateCamera` all work). `set_parent` mirrors `node.parent = …` (pointer + cache invalidation only); it is **not** the upstream `setParent(child, parent)` world-preserving function (still deferred) |
| `addTask(target: FrameGraph \| SceneContext, …)` | `add_task(target : &TaskTarget, task : &Task)` | `FrameGraph` and `SceneContext` both implement `TaskTarget` |
| `[number, number, number]` / `[number, number, number, number]` colors (`baseColorFactor`, `setPbrEmissive`) | `Color3` / `Color4` value structs (`base_color_factor : Color4?`, `set_pbr_emissive(..., Color3)`) | `Option`/`Double?` maps `number \| undefined`; PBR extensions are feature-bit driven instead of a global extension registry |
| PBR materials (`PbrMaterialProps`, `createPbrMaterial(props?: Partial<…>)`, `setPbrEmissive`, `setPbrAlphaCutoff`, `markMaterialUboDirty`, `rebuildMaterial`) | `PbrMaterialProps::new(labeled overrides?)`, `create_pbr_material(props?)`, `set_pbr_emissive`, `set_pbr_alpha_cutoff`, `mark_material_ubo_dirty`, `rebuild_material` (see DIV-086–DIV-098) | Partial objects become full props built via `new`; direct-light metallic-roughness fields and core extensions (emissive color/texture, normal, ORM, alpha test/blend, per-texture UV transform) plus S5 IBL/SH/environment intensity and default Standard tone mapping; later PBR extensions remain deferred |
| `Task._preload?(): Promise<void>` | `Task` trait default `preload(on_done~, on_error~)` callback | All-sync tasks complete synchronously via `on_done`; first error wins |
| `throw new Error("#<code>")` / `decodeError(err)` | `raise MoonbabyError::LiteError(code, args)` (or `MoonbabyError::Gpu(err)` for WebGPU errors) and `decode_error(err : MoonbabyError) -> String` | All 1532 upstream `error-messages` templates are ported verbatim in `moonbaby/core/generated_error_messages.mbt` (generated by `tools/gen_error_messages.mjs`; unknown codes return `Error #<code>`) |
| DOM-touching functions (`createEngine(canvas)`, `startEngine`, `stopEngine`, `resizeEngine`, `setEngineSize`, `attachControl`) | Live in js-only `andares/moonbaby/web` (`web.create_engine`, `web.start_engine`, …) | `core` stays pure and backend-agnostic (AGENTS hard rule 10); pure engine entry is `core.create_engine_with(gpu, surface, …)` |
| `Texture2D` (`GPUTexture` / `GPUTextureView` / `GPUSampler` fields) | `texture.Texture2D` holding `@gpu.Texture` / `@gpu.TextureView` / `@gpu.Sampler` contract handles, `width` / `height : Int32` and immutable optional UV transform fields | Pure default; clones carry different UV transforms (`clone_texture_2d`) |
| Texture factories taking `engine: EngineContext` | `texture.create_texture_2d_from_pixels(device : @gpu.Device, …)` / `texture.create_texture_2d_from_external_source(device, @gpu.ExternalImageSource, w, h, …)` | Pure package `texture` sits below `material` and `core` (no dependency cycle); browser sources are bridged by `web.create_texture_2d_from_external_image(engine, JsValue, …)` |
| Texture validation errors (JS `Error`) | `raise TextureError::InvalidSize(msg)` / `DataTooShort(msg)` in `texture`; `web` boundary maps them to `MoonbabyError::Gpu(Validation, msg)` | Explicit MoonBit `raise` / `suberror` |
| `setMaxLights(n)` invalid argument | `raise MoonbabyError::Gpu(@gpu.GpuError::new(Unsupported, msg))` | Same error-shape convention as other moonbaby entry points |

| `CubeTexture`（opaque brand interface，内部藏 `_texture`） | `texture.CubeTexture` `pub(all) struct`：契约 `texture`/`view`/`sampler` + `width`/`height`/`mip_level_count`/`format`/`usage` 元数据 | 纯层 GGX prefilter 不查原生描述符（DIV-100）；普通 URL cube 缓存共享、prefilter 结果独占（`dispose_prefiltered_cube_texture`） |
| `EnvironmentTextures`（`GPUTexture`/`Float32Array`） | `texture.EnvironmentTextures`（契约 `@gpu.Texture`/`TextureView`/`Sampler` 句柄；`irradiance_sh` 27 floats、`spherical_harmonics` 36 floats 用 `FixedArray[Double]` 拷贝；`lod_generation_offset : Double?`） | DIV-101；`spherical_harmonics` 是 stride-4 预缩放 36 floats，不能把 27-float 多项式直接上传 |
| 环境/纹理 loader 的 `options`（`HdrLoadOptions`、`.env` 匿名 options） | `web.HdrLoadOptions` / `web.EnvironmentLoadOptions` struct（snake_case `Option` 字段 + `::new` 可选参数构造器） | `HdrLoadOptions` 上游未导出（DIV-103）；`.env` `groundTextureUrl` 与 `.dds` `skyboxUrl` 在 S5 显式报 `Unsupported`（DIV-106/107） |
| `Record<string, Record<string, string>>`（`setKtx2DecoderUrl`） | `Map[String, Map[String, String]]` | 在 `web` JS 边界组装成 plain object 赋给 transcoder 静态属性（DIV-113） |
| `Promise<EnvironmentTextures>` / `Promise<Texture2D>` / `Promise<CubeTexture>` / `Promise<void>` loaders（`loadHdrEnvironment`/`loadEnvironment`/`loadTexture2D`/`loadKtxTexture2D`/`loadKtx2Texture2D`/`loadCubeTexture`/`loadSkybox`） | `web` 同步返回 `Unit` 的 `on_done~` / `on_error~` 回调入口；同步无异步工作的 `set_scene_image_processing` 也走回调 | D7 回调映射（DIV-102/105/109–111/114/117/121）；`on_error` 交付 `MoonbabyError`（上游码用 `MoonbabyError::lite(code, args=…)` 或 `Gpu` 包装保留上游文案） |
| 环境并发解码 `joinOwned` / `decodeEnvFaces` | `web` 内纯 MoonBit `join_two_owned` / `decode_blobs_owned` owned 状态机 | 任一分支先失败立即 `on_error`，已成功分支资源释放一次，晚到成功资源到达即关闭；无未处理 rejection；完成后 ImageBitmap 均 `close()`（DIV-105/108） |
| `scene.imageProcessing` / `setSceneImageProcessing`（`toneMapping` 对象算法） | `core.ImageProcessingConfig` / `ImageProcessingUpdate`（`exposure`/`contrast`/`tone_mapping_enabled`） | 算法只支持默认 Standard 指数曲线 `1 - exp2(-1.590579*color)`（DIV-122/123）；`.env` 设 `true, 0.8, 1.2`，HDR 设 `false, 0.8, 1.2` |
| `scene.environmentPrimaryColor` / `scene.clearColor` 属性写 | `scene.set_environment_primary_color(color?)` / `scene.set_clear_color(color)` | `pub struct` 字段跨包只读，写走 setter（DIV-030） |
| `prefilterCubeTexture(engine, …)` | `texture.prefilter_cube_texture(device : @gpu.Device, cube, options?)` | 纯 `texture` 在 `core` 下不能反向依赖（DIV-115） |
| `setStandardReflectionCubeTexture(mat, texture: CubeTexture \| null)` | `material.set_standard_reflection_cube_texture(mat, cube?)`（`None` 清除） | feature 变化需首次 build 前设置或显式 `rebuild_material`（DIV-118/119）；getter 返回 `CubeTexture?`（DIV-120） |

### S5 environment, KTX2 decoder and load-timing rules

- **Package boundary and dependency order**: `gpu → texture → material → core → environment → web`. `environment` owns pure parsing/GPU pipelines against `texture`/`gpu`; scene installation stays in `core`, and `web` composes them, so `core` never imports `environment`. Pure packages must stay DOM/Promise/`extern "js"` free (`tools/check_pure_layers.sh` now includes `environment`).
- **Load timing**: call `load_hdr_environment` / `load_environment` after adding meshes/cameras and **before** `register_scene`. Backgrounds are queued with environment-generation-guarded deferred builders and built during `register_scene`, snapshotting mesh world AABB sizing and the exposure/contrast then on the scene; after repeated pre-registration loads only the latest environment's builder runs. Call `set_environment_rotation` / `set_environment_skybox_rotation` / `set_environment_blur` once before skybox build to register their skybox shader patch (`compose_skybox_fragment`); later updates to blur and lighting rotation are UBO writes. Replacing an environment after registration updates the scene UBO/SH and releases the previous environment's refs, but does not re-run background builders or re-compile already-built PBR variants (DIV-104).
- **Rotation vs skybox orientation (upstream semantics)**: `set_environment_lighting_rotation` only sets `environment_rotation` (`scene.envRotationY` in UBO) and never registers slot-0 skybox patch; a skybox keeps its orientation when slot 0 is unregistered (or fixed via `set_environment_skybox_rotation`). If `set_environment_rotation` installed the dynamic slot-0 patch (`scene.envRotationY`), the skybox shader also reads `scene.envRotationY` — exactly like upstream.
- **KTX2 decoder external assets**: library code never bundles the decoder into the mooncake module. The real `@babylonjs/ktx2decoder@9.32.1` script/WASM files used by tests and demos live under `demo/assets/ktx2-decoder/` (outside the `moonbaby` module root, so library packages stay pure; LICENSE/NOTICE preserved and SHA-256 pinned in `tools/check_demo_assets.sh`). Default `setKtx2DecoderUrl` value stays the upstream pinned CDN URL; offline tests/demos override both the script URL and every secondary `JSModuleURL`/`WasmModuleURL` (`MSCTranscoder`, all six `LiteTranscoder_UASTC_*` and `ZSTDDecoder`) before the first KTX2 load. `LoadWASM` is wrapped once with 3 attempts (100ms/200ms backoff); `MSCTranscoder` runs on the main thread with `WASMMemoryManager.LoadBinariesFromCurrentThread = true` (passing `wasmBinary` to the MSC module so Emscripten never locates its own `.wasm` URL). KTX2 decoding is **2D main-thread only** in S5 (worker pool, `enableKtx2WorkerDecoding`, `_setKtx2DecoderSource`, 2D arrays and multi-file arrays are Out / deferred — DIV-112).

### Divergence registry (hard rule 11)

Any deliberate difference from upstream in public API shape or calling logic (call order, preconditions, side effects, resource lifetime, error behaviour) **must be registered in `docs/divergences.md` before implementation** (one row per upstream symbol, stable `DIV-xxx` id, fixed columns). Update `tools/parity-evidence.txt` and regenerate `docs/parity.md` in the same change: a symbol with an evidence row and a divergence row is reported `partial` with a link to its `DIV-xxx` id(s). Internal file/package layout and internal implementation details are not divergences.

## Working rules

- Follow the stage discipline in `AGENTS.md`: a stage is finished only when its demo, tests, coverage and lists are all done; later-stage work may be pulled forward, never left behind.
- Keep the three lists current in the same change: `docs/parity.md` (upstream API coverage), `docs/toolkit.md` (moonkit packages), `docs/demos.md` (demos).
- Utilities that are not renderer-specific go to `andares/moonkit` (directory `moonkit/`), never duplicated inside engine packages. Search `moonbitlang/core`, `moonbitlang/x`, `moonbitlang/async`, and `moonbitstack/*` first.
- MoonBit development conventions (tests, 100% branch coverage, `mbt check` doc tests, CI gates, FFI pitfalls, publishing) live in `.agents/memory/MBTDEV.md`.

## S6 glTF / thin instances mappings

| Upstream (`@babylonjs/lite@1.48.0`) | moonbaby (S6) | Notes |
| --- | --- | --- |
| `loadGltf(engine, source: string \| ArrayBuffer \| Blob): Promise<AssetContainer>` | `web.load_gltf(engine, @web.GltfSource::Url(String)/Bytes(Bytes)/Blob(JsValue), on_done~, on_error~) -> Unit` | DOM/网络/ImageBitmap/KTX2/Canvas2D ORM 边界都在 js-only `web`；纯解析/装配在 `andares/moonbaby/gltf` |
| `AssetContainer { entities, … }` | `core.AssetContainer { entities : Array[SceneEntity] }` + `SceneEntity::Container` | S6 只保留静态实体；`core.get_container_meshes(container)` 展平层级并去重；mesh 共享 geometry 引用计数，scene 移除/替换走 submit-fence `gpu_retirement` |
| `createSceneNodeFromMatrix(...)` / `createMeshFromData(...)` | `core.create_scene_node_from_matrix` / `core.create_mesh_from_data` | raw matrix node 支持 matrix 锁定；mesh 扩展 `uvs2/tangents/colors` 与 u16/u32/共享/交错几何 |
| glTF PBR / extensions | `gltf.build_gltf_asset` + `material` PBR feature bits / WGSL fragments | 支持核心 metallic-roughness、KHR_texture_transform、EXT_texture_webp、KHR_texture_basisu、KHR_materials_emissive_strength、KHR_materials_unlit、KHR_lights_punctual、KHR_node_visibility、EXT_mesh_gpu_instancing；静态加载不实现动画/skin/morph/相机/变体 |
| Thin instancing functions (`setThinInstances`, `addThinInstance`, `removeThinInstance`, `setThinInstanceMatrix`, `setThinInstanceColors`, `setThinInstanceColor`, `setThinInstanceCount`, `setThinInstanceDrawCount`, `flushThinInstances`, `enableThinInstanceDynamicDrawCount`, `enableThinInstanceWorldBounds`) | `core.set_thin_instances` 等 `snake_case` 函数，`ThinInstanceData` 纯 CPU/GPU 状态 | `FixedArray[Double]` matrices/colors；draw args 20-byte indirect/direct fixed-pool；world bounds 扩到 `create_default_camera`；无 GPU culling/LOD |
| glTF/GLB fixtures & BoomBox | `demo/assets/gltf/` + `tools/gen_gltf_fixtures.mjs` / `gen_gltf_goldens.mjs` / `fetch_demo_assets.sh` | BoomBox Khronos CC0 commit `6927e3f720516e33929f0361d564a2c075f4b3d2`（sha256 固定）；goldens 来自 pinned upstream；运行时/CI 资产全部离线 |
## S7 shadows / picking / lifecycle mappings

| Upstream (`@babylonjs/lite@1.48.0`) | moonbaby (S7) | Notes |
| --- | --- | --- |
| `createEsmDirectionalShadowGenerator` / `createPcfDirectionalShadowGenerator` / `createPcfSpotlightShadowGenerator` / `createPcfPointLightShadowGenerator` + four `*Config` interfaces | `core.create_*_shadow_generator(engine, light, cfg? = *Config::new(...)) -> ShadowGenerator` | Config interfaces become `pub(all) struct` with `Option` fields (`snake_case`); `PcfPointLightShadowGeneratorConfig.filteringQuality` string union becomes `PcfFilteringQuality::Low/Medium/High`; factory defaults match pinned 1.48.0 (ESM blurKernel 1, PCF directional mapSize 1024, spot/point 512); `normalBias` is accepted but a no-op like upstream (DIV-143–147) |
| `ShadowGenerator` / `ShadowTask` (`name: "shadow"`) | `core.ShadowGenerator` opaque struct / `core.ShadowTask : Task` | `register_scene_with_shadow_support(scene, on_done~, on_error~)` installs the single scene shadow task at frame-graph start; generator state/resources/caster readiness exposed via the four factories, `set_shadow_task_caster_meshes`, `set_shadow_generator_enabled`, `is_shadow_generator_ready`, `when_shadow_generator_ready` (DIV-148–151/155/156) |
| `setShadowCasterMaterial(material, caster or null)` / `setPbrSoftTransparentShadow` / `setStandardSoftTransparentShadow` | `core.set_shadow_caster_material(material, caster?)` (cycle raises `MoonbabyError`), `material.set_pbr_soft_transparent_shadow(props)`, `material.set_standard_soft_transparent_shadow(props)` | Internal caster chain over the closed `Material` enum; soft-transparent only changes the caster shader (Bayer dither slot), not visible material variants (DIV-152–154) |
| `LightBase` include/exclude sets (`ReadonlySet<Mesh>` / `ReadonlySet<string>`) and `shadowGenerator` | Four concrete light types + `Light` enum setter/getter pairs using `Array[Mesh]?` / `Array[String]?` and `ShadowGenerator?`; `mesh.set_id(Some(...))` supplies source string ID | Object filters take precedence over ID filters; empty inclusion means unconstrained; missing mesh id never matches ID filters; all filter/shadow setters bump light version and per-mesh light selection feeds mesh UBO `li` (DIV-041/042/043/083/084) |
| `GpuPicker` / `createGpuPicker` / `pickAsync` / `disposePicker` / `enableDetailedPicking` / `getPickedNormal` / `getPickedUV` / `PickingInfo` / `PickOptions` / `PickIgnore` | `picking` pure package + `web.pick_async(picker, x, y, options?, on_done~, on_error~)`; CSS→backing conversion lives in `web`, `pick_async_pixels` is the pure backing-pixel core | `Promise → callbacks`; `PickOptions` subset (`filter`, `ignore` array, `debug_label`), `PickIgnore` + `ThinInstanceRange` structs; `picked_mesh : Mesh?`; detailed picking only when `primitive-index` feature exists (no CPU fallback); non-triangle-list candidates fail explicitly with Unsupported; lazy CPU geometry for interleaved meshes; dispose-during-pick guards (DIV-157–167) |
| `disposeMeshGpu` / `onSceneDispose` / `unregisterScene` / `rebuildSceneRenderables` / `removeMesh(es)FromTask` / `waitForGpuIdle` / `waitForGpuResourceRetirements` | `core.dispose_mesh_gpu(mesh)`, `on_scene_dispose(scene, cb) -> unsubscribe`, `unregister_scene`, `rebuild_scene_renderables(scene, on_done~, on_error~)`, `remove_mesh_from_task` / `remove_meshes_from_task` (raise on disposed task), `wait_for_gpu_idle`, `wait_for_gpu_resource_retirements` | GPU resource release goes through the submit-fence retirement queue; `on_scene_dispose` snapshot-once + idempotent unsubscribe; retirement wait uses an injectable microtask seam (web binds `js_microtask`) rather than Promise types (DIV-168–175) |
| Shadow/picking goldens | `tools/gen_shadow_goldens.mjs` → `material.generated_shadow_goldens.mbt`; `tools/gen_picking_goldens.mjs` → `picking.generated_picking_goldens.mbt` | Pinned-version checked generators with negative tests; MoonBit tests in `core`/`material`/`picking` consume every golden id; regenerate with `node tools/gen_*_goldens.mjs` |

### S7 semantic notes

- **Shadow pipeline order**: with shadow support, the scene frame graph runs the shadow task before the scene render task (`caster` depth/ESM pass + ESM blur passes then receivers sample maps through shadow slots). `receive_shadows` is build-time input: change it before registration or call `rebuild_scene_renderables`.
- **Caster override / soft transparency**: `set_shadow_caster_material` resolves the terminal caster material (with cycle rejection); `set_*_soft_transparent_shadow` opts into the 8×8 Bayer dither in the shadow map only. Changing caster materials/features should be followed by `rebuild_material` (or `rebuild_scene_renderables`) so caster draws rebuild.
- **Directional light position matters**: like upstream, the directional shadow camera view is built from the light node position and direction; place the directional light up/back from the casters (default position at origin with ortho near 1 can clip casters near origin).
- **Picking coordinates and feature gate**: `web.pick_async` accepts CSS-space canvas coordinates and scales by canvas backing/client sizes; pure `pick_async_pixels` takes backing pixels. `enable_detailed_picking` enables detailed decoding only on devices exposing `primitive-index`; otherwise picking stays basic (`normal=None`, `uv=None`). Non-triangle-list topology candidates raise an explicit Unsupported error.
- **Lifecycle**: `dispose_mesh_gpu` / scene removals / task draw replacement queue resource destruction behind the submit fence; `wait_for_gpu_resource_retirements` loops flush/fence through the engine's microtask seam and must be called after stopping producers (scene/task disposal). `remove_mesh(es)_from_task` raises once the task is disposed.


## S8 animation mapping (pinned 1.48.0)

- Public animation types live in pure `andares/moonbaby/core` (`animation_*`, `skeleton_*`, `morph_*`) because `core` owns `Mesh`/`SceneContext`/`AssetContainer`; no standalone `moonbaby/animation` package (avoids import cycle).
- `target: object` property reflection maps to strongly typed `PropertyAnimationTarget` + `PropertyAnimationBinding`; built-in targets cover SceneNode/Camera/Light/Material, custom MoonBit structs provide their own resolver (`DIV-176`). No `@js.JsValue` reflection is allowed in the pure layer.
- `Promise`/`AbortSignal` APIs (`runFrameInterpolation`, shadow/pick/lifecycle async entries) map to `on_done~`/`on_error~` callbacks plus an idempotent cancel function (`DIV-179`). `startAnimationManager`/`stopAnimationManager` live in `web` with DOM rAF; core owns manager state/update (`DIV-180`).
- glTF animation channels write node TRS, skeleton bone matrices (`invMeshWorld * jointWorld * IBM` into rgba32float bone texture), and morph weights (6-float position+normal deltas storage buffer, 16-byte-header weights storage buffer). Only the first clip auto-plays; `goToFrame` seeks and pauses.
- `computeDeformedPositionToRef` applies morph position deltas then 4/8-bone skinning to a single vertex (`DIV-182`). Skeleton+thin-instance live rendering/picking is guarded as Unsupported; VAT and `KHR_animation_pointer` are out of S8.
- Typed arrays map to `FixedArray[Double]` / `FixedArray[Int32]` per `DIV-005`; Float32 rounding is applied explicitly at sampler outputs, TRS/matrix/bone/morph mirrors and property sample-time boundaries.
- Curve editing replaces sampler buffers atomically; property tracks share a sampler cell across groups from one clip unless `detach_property_track=true`. Material writers mark the material UBO dirty and leave build-time feature changes to `rebuild_material` / `rebuild_scene_renderables` (`DIV-183`).
