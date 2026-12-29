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
| PBR materials (`PbrMaterialProps`, `createPbrMaterial(props?: Partial<…>)`, `setPbrEmissive`, `setPbrAlphaCutoff`, `markMaterialUboDirty`, `rebuildMaterial`) | `PbrMaterialProps::new(labeled overrides?)`, `create_pbr_material(props?)`, `set_pbr_emissive`, `set_pbr_alpha_cutoff`, `mark_material_ubo_dirty`, `rebuild_material` (see DIV-086–DIV-098) | Partial objects become full props built via `new`; S4 supports direct-light metallic-roughness fields and the core extensions (emissive color/texture, normal, ORM, alpha test/blend, per-texture UV transform); IBL and S5+ extensions deferred |
| `Task._preload?(): Promise<void>` | `Task` trait default `preload(on_done~, on_error~)` callback | All-sync tasks complete synchronously via `on_done`; first error wins |
| `throw new Error("#<code>")` / `decodeError(err)` | `raise MoonbabyError::LiteError(code, args)` (or `MoonbabyError::Gpu(err)` for WebGPU errors) and `decode_error(err : MoonbabyError) -> String` | All 1532 upstream `error-messages` templates are ported verbatim in `moonbaby/core/generated_error_messages.mbt` (generated by `tools/gen_error_messages.mjs`; unknown codes return `Error #<code>`) |
| DOM-touching functions (`createEngine(canvas)`, `startEngine`, `stopEngine`, `resizeEngine`, `setEngineSize`, `attachControl`) | Live in js-only `andares/moonbaby/web` (`web.create_engine`, `web.start_engine`, …) | `core` stays pure and backend-agnostic (AGENTS hard rule 10); pure engine entry is `core.create_engine_with(gpu, surface, …)` |
| `Texture2D` (`GPUTexture` / `GPUTextureView` / `GPUSampler` fields) | `texture.Texture2D` holding `@gpu.Texture` / `@gpu.TextureView` / `@gpu.Sampler` contract handles, `width` / `height : Int32` and immutable optional UV transform fields | Pure default; clones carry different UV transforms (`clone_texture_2d`) |
| Texture factories taking `engine: EngineContext` | `texture.create_texture_2d_from_pixels(device : @gpu.Device, …)` / `texture.create_texture_2d_from_external_source(device, @gpu.ExternalImageSource, w, h, …)` | Pure package `texture` sits below `material` and `core` (no dependency cycle); browser sources are bridged by `web.create_texture_2d_from_external_image(engine, JsValue, …)` |
| Texture validation errors (JS `Error`) | `raise TextureError::InvalidSize(msg)` / `DataTooShort(msg)` in `texture`; `web` boundary maps them to `MoonbabyError::Gpu(Validation, msg)` | Explicit MoonBit `raise` / `suberror` |
| `setMaxLights(n)` invalid argument | `raise MoonbabyError::Gpu(@gpu.GpuError::new(Unsupported, msg))` | Same error-shape convention as other moonbaby entry points |

### Divergence registry (hard rule 11)

Any deliberate difference from upstream in public API shape or calling logic (call order, preconditions, side effects, resource lifetime, error behaviour) **must be registered in `docs/divergences.md` before implementation** (one row per upstream symbol, stable `DIV-xxx` id, fixed columns). Update `tools/parity-evidence.txt` and regenerate `docs/parity.md` in the same change: a symbol with an evidence row and a divergence row is reported `partial` with a link to its `DIV-xxx` id(s). Internal file/package layout and internal implementation details are not divergences.

## Working rules

- Follow the stage discipline in `AGENTS.md`: a stage is finished only when its demo, tests, coverage and lists are all done; later-stage work may be pulled forward, never left behind.
- Keep the three lists current in the same change: `docs/parity.md` (upstream API coverage), `docs/toolkit.md` (moonkit packages), `docs/demos.md` (demos).
- Utilities that are not renderer-specific go to `andares/moonkit` (directory `moonkit/`), never duplicated inside engine packages. Search `moonbitlang/core`, `moonbitlang/x`, `moonbitlang/async`, and `moonbitstack/*` first.
- MoonBit development conventions (tests, 100% branch coverage, `mbt check` doc tests, CI gates, FFI pitfalls, publishing) live in `.agents/memory/MBTDEV.md`.
