<!-- markdownlint-disable MD033 MD013 -->

# moonbaby

**Bringing Babylon Lite's elegant WebGPU experience to MoonBit.**

moonbaby is a MoonBit port of [Babylon Lite](https://doc.babylonjs.com/lite/) — the WebGPU-first, tree-shakable rendering library derived from Babylon.js. It rewrites Lite's plain-data factory API in MoonBit, targeting MoonBit's JavaScript backend and the browser's native WebGPU: no npm runtime dependency, no WebGL fallback, no classes.

> **Unofficial community port.** Not affiliated with or endorsed by the Babylon.js project. Babylon.js and Babylon Lite are trademarks of their respective owners. See [NOTICE](./NOTICE) and [LICENSE](./LICENSE).

## Status

**Stage S2 — core rendering loop and the first real demo (`demo/01-clear`).** S0 (skeleton), S1 (math + GPU contract and backends) and S2 are complete. Packages in `andares/moonbaby`:

- `andares/moonbaby/math` — pure MoonBit math (Vec2/Vec3/Vec4/Mat4/Quat/Color3/Color4/Aabb/Ray/Spherical/Polar/Observable*), js + wasm-gc, 100% branch coverage.
- `andares/moonbaby/gpu` — pure MoonBit WebGPU-shaped contract (handles, descriptors, enums/flags, error scopes, limits/features, `GpuBackend` trait, `Surface`); no JS or DOM types in its public API.
- `andares/moonbaby/gpu/js` — browser WebGPU backend (js-only): generated signature schema, descriptor converters (unsigned 32-bit fields emitted unsigned) and per-overload call shells from pinned `@webgpu/types` via TypeScript AST, plus handwritten resource/owner/error-scope/Promise bridges.
- `andares/moonbaby/gpu/mock` — pure MoonBit recording mock backend (ordered call log, injectable outcomes, released-handle tracking), testable on wasm-gc.
- `andares/moonbaby/mesh` — pure geometry data factories `create_box_data` / `create_sphere_data` matching upstream values (js + wasm-gc).
- `andares/moonbaby/material` — pure material properties (`Material` enum, `StandardMaterialProps`, `create_standard_material()`).
- `andares/moonbaby/core` — pure engine, surface, scene, `IParentable` / `IWorldMatrixProvider` hierarchy (nodes, lights and cameras as parents), `ArcRotateCamera` (+ `create_default_camera`), hemispheric/directional lights, `Mesh` factories, minimal `FrameGraph` / `Task` / `RenderTask` / `RenderTarget` / `FrameGraphContext` family, `render_frame`, `capture_screenshot`, `dispose_scene` / `dispose_engine`, `MoonbabyError` + `decode_error` with the full 1532-entry upstream error table. Lit with hemisphere + directional diffuse, 4x MSAA and reverse-Z depth.
- `andares/moonbaby/web` — js-only DOM boundary (`create_engine(canvas, …)`, `start_engine` / `stop_engine`, `resize_engine` / `set_engine_size`, `attach_control` orbit + wheel + inertia).
- `andares/moonkit/js` — utility package (`JsValue` and `JsPromise` bridge).

Demos: `demo/00-smoke` (clear + pixel readback) and **`demo/01-clear`** (lit sphere and box, 4× MSAA, orbit camera; verified by `tools/check_demo.sh`). API coverage: **110 `ported` + 58 `partial`** symbols in [docs/parity.md](../docs/parity.md) (58 with registered upstream differences; all divergences are listed in [docs/divergences.md](../docs/divergences.md)). Other lists: utilities [docs/toolkit.md](../docs/toolkit.md), demos [docs/demos.md](../docs/demos.md). Port conventions: [PORTING.md](./PORTING.md).

The port follows the ten-stage plan in [docs/plan-v2.md](../docs/plan-v2.md) (S0–S9). Next: S3 (more geometry factories, Standard material with textures/specular, texture basics; see `specs/PLAN.md`).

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
moon test --target wasm-gc moonbaby/math moonbaby/gpu moonbaby/gpu/mock moonbaby/mesh moonbaby/material moonbaby/core   # pure layers
tools/check_pure_layers.sh     # no JS/DOM leakage in pure layers
tools/check_coverage.sh        # 100% branch coverage gate (all library packages)
node tools/check_webgpu_surface.mjs   # signature-level WebGPU contract completeness gate (.mbti)
node --test tools/webgpu_generator_test.mjs   # binding generator / signature gate tests
node --test tools/error_messages_generator_test.mjs && node tools/gen_error_messages.mjs   # upstream error-message table generator
tools/smoke_chrome.sh          # headless Chrome: demo/00-smoke clear + pixel readback
tools/check_demo.sh            # headless Chrome: demo/01-clear pixels + CDP orbit drag
tools/ci.sh                    # every gate: fmt, check, test, pure layers, wasm-gc, coverage, parity, generated files, smoke, check_demo
```

Build and preview the demo site:

```bash
tools/build_demo_site.sh
python3 -m http.server -d _site 8080
```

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
