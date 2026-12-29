# 2026-12-30T04:27+08:00 — S3: geometry factories, texture basics, Standard texture/specular, camera/light follow-ups (demo/02-lit-sphere)

S3 delivered per `specs/准备第三阶段的规划spec.md` (approved with two operator notes applied: `tools/check_demo.sh` handles multiple demos and README documents demo usage; keyboard controls stay deferred).

What changed:
- `moonbaby/mesh`: `create_ground_data` / `create_plane_data` / `create_torus_data` (+ `GroundOptions` / `PlaneOptions` / `TorusOptions`, data structs) matching upstream values (verified against pinned `@babylonjs/lite@1.48.0`).
- `moonbaby/texture` (new pure package): `Texture2D` over contract GPU handles, `create_texture_2d_from_pixels`, `create_texture_2d_from_external_source`, `get_or_create_sampler` pool, GPU mipmap generation, `acquire_texture` / `release_texture` ref counting, `clone_texture_2d`, option types; validation via `TextureError`.
- `moonbaby/material`: `StandardMaterialProps` adds specular color/power, ambient color, diffuse texture, diffuse coord index, uv scale/offset, alpha cutoff.
- `moonbaby/core`: `create_ground` / `create_plane` / `create_torus`; `create_mesh_from_data` uploads non-empty `uvs` as `float32x2` @location(2); self-written standard WGSL gains diffuse texture sampling, per-light Blinn-Phong specular, ambient, alpha cutoff, point/spot falloff; `MatUniforms` gains `sc`/`ec`/`ac`/`uv`; textured bind group and pipeline variants + build-time rebuild on material/texture changes; `PointLight` / `SpotLight` + `create_point_light` / `create_spot_light` + `set_max_lights`; `ArcRotateCamera` limits + `set_camera_limits` (clamps pose, zeroes inertia, setters self-clamp).
- `moonbaby/web`: `attach_control` adds right-drag panning, touch rotate/pinch, `AttachControlOptions` + `ArcRotatePointerMappings` / `ArcRotatePointerAction`; `create_texture_2d_from_external_image(engine, source : JsValue, options?, on_done~, on_error~)` bridges browser external image sources through `gpu/js.external_image` + `copyExternalImageToTexture`.
- Demo: `demo/02-lit-sphere` (textured Standard sphere + tiled ground + torus, four light kinds, orbit/pan/pinch camera with limits, DOM contract `demo02-*`), screenshot `demo/02-lit-sphere/screenshot.png`, `tools/check_demo.sh` generalized to a registry with optional demo args (defaults to `01-clear 02-lit-sphere`; `02-lit-sphere` adds a chromatic centre-pixel texture assertion).
- Docs/governance: `docs/divergences.md` updated rows (DIV-013/014/019/020/040/041/045/072), retired DIV-012, added DIV-077–DIV-085; `tools/parity-evidence.txt` + regenerated `docs/parity.md` (125 ported + 68 partial); `docs/demos.md`, README en/zh (status, packages, demo usage), `PORTING.md`, `skills/moonbaby/SKILL.md`, `specs/PLAN.md`, `.agents/memory/{ARCHITECTURE,FUTURE}.md`; `tools/check_pure_layers.sh` + `tools/ci.sh` include `moonbaby/texture` in the pure/wasm-gc gates; `moon.work` adds `demo/02-lit-sphere`.

Verification:
- `moon test --target js` and `moon test --target wasm-gc` for pure packages pass (wasm-gc 155 tests).
- `tools/check_coverage.sh`: every library package 100% branch coverage (texture 177/177, core 1259/1259, web 327/327, mesh 102/102, material 1/1, plus unchanged math/gpu/gpu-js/gpu-mock/moonkit-js).
- `tools/check_pure_layers.sh`: OK including `moonbaby/texture`.
- `moon run --target native tools/parity.mbtx`: docs/parity.md current (125 ported / 68 partial / 2069 deferred); divergence table fail-closed validation passes.
- `tools/smoke_chrome.sh`: OK (`MOONBABY_SMOKE_OK 51,102,153,255`).
- `tools/check_demo.sh`: both demos pass in headless Chrome (02-lit-sphere: center=230,70,48,255 chromatic texture pixel, corner=51,51,77,255, orbit drag changes frame hash; 01-clear still passes).
