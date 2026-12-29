# 2026-12-30T05:16+08:00 — S3 third-party review: light-cap layouts, texture correctness and camera-limit lifecycle

Reviewed the completed S3 change against `specs/准备第三阶段的规划spec.md` and upstream `@babylonjs/lite@1.48.0`, then fixed confirmed in-scope issues only.

Fixes:
- `moonbaby/mesh`: removed non-upstream ground/torus tessellation clamps; zero-subdivision/tessellation behavior now matches upstream degenerate geometry, with regression tests.
- `moonbaby/core`: `set_max_lights` above 16 now sizes `MeshUniforms.li`, mesh UBOs and lights UBOs dynamically from `ceil(max_lights / 4)`; shader cache keys include the cap. Added a 17-light/20-cap render test and WGSL layout assertions.
- `moonbaby/core`: material UBO now carries a full UV 2×2 matrix + translation (96 bytes), composing material scale/offset with texture scale/offset/rotation/invertY while preserving legacy identity behavior. Per-texture transform changes trigger bind-group rebuilds. Added white-box numeric UV tests.
- `moonbaby/core`: camera-limit disposer now only removes the self-clamp hook and retains stored bounds, matching upstream; clamp order follows upstream lower-bound-first else-if behavior.
- `moonbaby/texture`: external-image textures always include `RENDER_ATTACHMENT`; external upload options no longer leave `invert_y` set on the returned texture (avoiding a second shader flip). Released texture ref entries are removed at zero.
- `moonbaby/texture` / `moonbaby/core`: added `clear_sampler_cache(device)` and call it from `dispose_engine`, releasing pooled samplers and avoiding device retention. Parity evidence updated (126 ported / 68 partial).
- `moonbaby/web`: external-image uploads now use validation + out-of-memory error scopes, deliver GPU failures through `on_error`, release failed textures, and release the backend external-image registration. Added fake-DOM success, captured-error and rejected-scope tests.

Verification:
- `moon test --target js --deny-warn`: 197/197.
- Pure-layer `moon test --target wasm-gc --deny-warn ...`: 160/160.
- `tools/check_coverage.sh`: 100% branch coverage for every library package (core 1290/1290, web 345/345, texture 184/184).
- `tools/ci.sh`: full gate green, including parity/generator/signature gates and headless Chrome smoke plus both demos. Demo 02 center pixel remains 230,70,48,255 and CDP drag changes the frame hash.

Remaining review risks are limited to real-browser coverage gaps: >16-light rendering and external-image mip generation are asserted through mocks/WGSL, not a dedicated real-Chrome case; the demos exercise the default 16-light cap and pixel textures.
