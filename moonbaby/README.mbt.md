<!-- markdownlint-disable MD033 MD013 -->

# moonbaby

**Bringing Babylon Lite's elegant WebGPU experience to MoonBit.**

moonbaby is a MoonBit port of [Babylon Lite](https://doc.babylonjs.com/lite/) — the WebGPU-first, tree-shakable rendering library derived from Babylon.js. It rewrites Lite's plain-data factory API in MoonBit, targeting MoonBit's JavaScript backend and the browser's native WebGPU: no npm runtime dependency, no WebGL fallback, no classes.

> **Unofficial community port.** Not affiliated with or endorsed by the Babylon.js project. Babylon.js and Babylon Lite are trademarks of their respective owners. See [NOTICE](./NOTICE) and [LICENSE](./LICENSE).

## Status

**Stage S3 — geometry factories, Standard material with diffuse texture + specular, and texture basics (`demo/02-lit-sphere`).** S0 (skeleton), S1 (math + GPU contract and backends), S2 (core rendering loop) and S3 are complete. Packages in `andares/moonbaby`:

- `andares/moonbaby/math` — pure MoonBit math (Vec2/Vec3/Vec4/Mat4/Quat/Color3/Color4/Aabb/Ray/Spherical/Polar/Observable*), js + wasm-gc, 100% branch coverage.
- `andares/moonbaby/gpu` — pure MoonBit WebGPU-shaped contract (handles, descriptors, enums/flags, error scopes, limits/features, `GpuBackend` trait, `Surface`); no JS or DOM types in its public API.
- `andares/moonbaby/gpu/js` — browser WebGPU backend (js-only): generated signature schema, descriptor converters (unsigned 32-bit fields emitted unsigned) and per-overload call shells from pinned `@webgpu/types` via TypeScript AST, plus handwritten resource/owner/error-scope/Promise bridges.
- `andares/moonbaby/gpu/mock` — pure MoonBit recording mock backend (ordered call log, injectable outcomes, released-handle tracking), testable on wasm-gc.
- `andares/moonbaby/mesh` — pure geometry data factories `create_box_data` / `create_sphere_data` / `create_ground_data` / `create_plane_data` / `create_torus_data` matching upstream values (js + wasm-gc).
- `andares/moonbaby/texture` — pure 2D textures (`Texture2D`, `create_texture_2d_from_pixels`, `create_texture_2d_from_external_source`, `acquire_texture` / `release_texture`, `clone_texture_2d`, pooled samplers, GPU mipmap generation; contract GPU handles only, js + wasm-gc).
- `andares/moonbaby/material` — pure material properties (`Material` enum, `StandardMaterialProps` with diffuse/emissive/ambient/specular colours, diffuse texture, UV transform, alpha cutoff, `create_standard_material()`).
- `andares/moonbaby/core` — pure engine, surface, scene, `IParentable` / `IWorldMatrixProvider` hierarchy (nodes, lights and cameras as parents), `ArcRotateCamera` (+ `create_default_camera`, `set_camera_limits`), hemispheric/directional/point/spot lights (`set_max_lights`), mesh factories (`create_box` / `create_sphere` / `create_ground` / `create_plane` / `create_torus` / `create_mesh_from_data` with UV upload), minimal `FrameGraph` / `Task` / `RenderTask` / `RenderTarget` / `FrameGraphContext` family, `render_frame`, `capture_screenshot`, `dispose_scene` / `dispose_engine`, `MoonbabyError` + `decode_error` with the full 1532-entry upstream error table. Standard shader with diffuse texture sampling, Blinn-Phong specular, ambient, alpha cutoff, point/spot falloff, 4x MSAA and reverse-Z depth.
- `andares/moonbaby/web` — js-only DOM boundary (`create_engine(canvas, …)`, `start_engine` / `stop_engine`, `resize_engine` / `set_engine_size`, `attach_control` orbit/pan/wheel/touch-pinch + inertia + `AttachControlOptions`, `create_texture_2d_from_external_image`).
- `andares/moonkit/js` — utility package (`JsValue` and `JsPromise` bridge).

Demos: `demo/00-smoke` (clear + pixel readback), `demo/01-clear` (lit sphere and box, 4× MSAA, orbit camera) and **`demo/02-lit-sphere`** (textured Standard sphere + ground + torus, specular highlights, four light kinds, orbit/pan/pinch camera with limits; verified by `tools/check_demo.sh`). API coverage: **125 `ported` + 68 `partial`** symbols in [docs/parity.md](../docs/parity.md) (68 with registered upstream differences; all divergences are listed in [docs/divergences.md](../docs/divergences.md)). Other lists: utilities [docs/toolkit.md](../docs/toolkit.md), demos [docs/demos.md](../docs/demos.md). Port conventions: [PORTING.md](./PORTING.md).

The port follows the ten-stage plan in [docs/plan-v2.md](../docs/plan-v2.md) (S0–S9). Next: S4 (PBR core + WGSL composer; see `specs/PLAN.md`).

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
moon test --target wasm-gc moonbaby/math moonbaby/gpu moonbaby/gpu/mock moonbaby/mesh moonbaby/material moonbaby/texture moonbaby/core   # pure layers
tools/check_pure_layers.sh     # no JS/DOM leakage in pure layers
tools/check_coverage.sh        # 100% branch coverage gate (all library packages)
node tools/check_webgpu_surface.mjs   # signature-level WebGPU contract completeness gate (.mbti)
node --test tools/webgpu_generator_test.mjs   # binding generator / signature gate tests
node --test tools/error_messages_generator_test.mjs && node tools/gen_error_messages.mjs   # upstream error-message table generator
tools/smoke_chrome.sh          # headless Chrome: demo/00-smoke clear + pixel readback
tools/check_demo.sh            # headless Chrome: every demo (01-clear, 02-lit-sphere); pass a demo name to run just one
tools/ci.sh                    # every gate: fmt, check, test, pure layers, wasm-gc, coverage, parity, generated files, smoke, check_demo
```

Demo usage:

```bash
tools/build_demo_site.sh            # builds every demo/ into _site/<name>/main.js + index.html
python3 -m http.server -d _site 8080
# then open (a WebGPU-capable Chrome/Chromium):
#   http://localhost:8080/01-clear/        S2: lit sphere + box, drag to orbit / wheel to zoom
#   http://localhost:8080/02-lit-sphere/   S3: textured sphere + ground + torus, drag orbit / right-drag pan / wheel or pinch zoom
tools/check_demo.sh                 # headless Chrome check for all demos (pixels + CDP orbit drag)
tools/check_demo.sh 02-lit-sphere   # run one demo only (also: 01-clear)
```

Each demo is pure MoonBit + a static `index.html`; `tools/check_demo.sh` verifies the same pages headlessly (DOM status, centre pixel vs corner pixel, real CDP drag changing the frame hash; `02-lit-sphere` additionally checks the centre pixel is chromatic, proving the diffuse texture was sampled).

Publishing notes:

- mooncakes: the main library is `andares/moonbaby`, the utilities `andares/moonkit`.
- npm (planned, not yet published): the main library as `moonbaby`, the toolkit as `@andares/moonkit`.

## License

[Apache-2.0](./LICENSE), following upstream. See [NOTICE](./NOTICE) for attribution and modification statements.

---

<p align="center">
  <sub>Built with <a href="https://github.com/earendil-works/pi-coding-agent"><b>pi</b></a> + <a href="https://github.com/andares/pi-toolkits"><b>@andares/pi-toolkits</b></a> — an agent-driven toolkit for pi.</sub><br/>
  <a href="https://www.npmjs.com/package/@andares/pi-toolkits"><img alt="npm" src="https://img.shields.io/npm/v/@andares/pi-toolkits?label=pi-toolkits&logo=npm"></a>
  <a href="https://github.com/andares/pi-toolkits"><img alt="GitHub" src="https://img.shields.io/badge/github-andares%2Fpi--toolkits-181717?logo=github"></a>
</p>
