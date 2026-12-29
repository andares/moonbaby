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

## Working rules

- Follow the stage discipline in `AGENTS.md`: a stage is finished only when its demo, tests, coverage and lists are all done; later-stage work may be pulled forward, never left behind.
- Keep the three lists current in the same change: `docs/parity.md` (upstream API coverage), `docs/toolkit.md` (moonkit packages), `docs/demos.md` (demos).
- Utilities that are not renderer-specific go to `andares/moonkit` (directory `moonkit/`), never duplicated inside engine packages. Search `moonbitlang/core`, `moonbitlang/x`, `moonbitlang/async`, and `moonbitstack/*` first.
- MoonBit development conventions (tests, 100% branch coverage, `mbt check` doc tests, CI gates, FFI pitfalls, publishing) live in `.agents/memory/MBTDEV.md`.
