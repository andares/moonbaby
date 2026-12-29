<!-- markdownlint-disable MD033 MD013 -->

# moonbaby

**Bringing Babylon Lite's elegant WebGPU experience to MoonBit.**

moonbaby is a MoonBit port of [Babylon Lite](https://doc.babylonjs.com/lite/) — the WebGPU-first, tree-shakable rendering library derived from Babylon.js. It rewrites Lite's plain-data factory API in MoonBit, targeting MoonBit's JavaScript backend and the browser's native WebGPU: no npm runtime dependency, no WebGL fallback, no classes.

> **Unofficial community port.** Not affiliated with or endorsed by the Babylon.js project. Babylon.js and Babylon Lite are trademarks of their respective owners. See [NOTICE](./NOTICE) and [LICENSE](./LICENSE).

## Status

**Stage S0 — repository skeleton and WebGPU smoke.** There is no public 3D API yet. The packages that exist are the two that prove the toolchain end to end:

- `andares/moonbaby/gpu` — the minimal WebGPU binding used by the smoke page (adapter, device, clear pass, pixel readback).
- `andares/moonkit/js` — the first MoonBit utility package (JS value and Promise bridge).

The port follows the ten-stage plan in [docs/plan-v2.md](../docs/plan-v2.md) (S0–S9). Generated and maintained lists: API coverage in [docs/parity.md](../docs/parity.md), utilities in [docs/toolkit.md](../docs/toolkit.md), demos in [docs/demos.md](../docs/demos.md).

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
tools/check_coverage.sh        # 100% branch coverage gate
tools/smoke_chrome.sh          # headless Chrome + WebGPU clear + pixel readback
tools/ci.sh                    # every gate: fmt, check, test, coverage, parity, smoke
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
