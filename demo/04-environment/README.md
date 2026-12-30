# demo/04-environment — S5 environment / IBL / texture variants

Real-GPU showcase of moonbaby S5 using only local, offline-served assets (zero runtime network requests to Poly Haven, Babylon CDN or any other external origin).

![demo/04-environment](./screenshot.png)

## Modes

The page reads `?mode=` from `location.search` (default `hdr`) and exposes its own status string and DOM contract. `tools/check_demo.sh 04-environment` runs all five modes headlessly on SwiftShader and checks DOM status, non-trivial samples, GPU prefilter execution, controls and network hygiene (local origin only, zero HTTP >= 400 responses). The headless run opens every mode with `?probe=1` (per-frame screenshot probe, the test-only CI contract); normal visits sample the HUD once at startup and once after input settles.

| Mode | URL | What it proves | OK status (`#demo04-status`) |
| --- | --- | --- | --- |
| `hdr` (default) | `/04-environment/` | CC0 `studio_small_09_1k.hdr` loaded by `web.load_hdr_environment` with explicit `face_size = 64` (keeps SwiftShader GGX prefilter cost bounded) and `use_cubemap_skybox = true`. Smooth metal (`roughness=0.06`, metallic 1), rough metal (`roughness=0.86`, metallic 1) and dielectric blue sphere lit **only** by environment IBL (no punctual lights). HDR skybox reuses the specular cube. `lighting rotation`, `rotation` and `blur` sliders update UBO/shader path live. | `MOONBABY_DEMO04_OK` |
| `env` | `/04-environment/?mode=env` | Synthetic RGBD `.env` via `load_environment` (24 PNG face blobs + bundled upstream default BRDF PNG decoded via real `createImageBitmap`, GPU RGBD compute decode, SH). PBR spheres have `direct_intensity=0`, so the image proves IBL rather than punctual lighting. Solid skybox and upstream `.env` side effects (`toneMappingEnabled=true`, `exposure=0.8`, `contrast=1.2`); `exposure` slider calls `set_scene_image_processing` and headless checks verify reversible rendered-frame changes. | `MOONBABY_DEMO04_ENV_OK` |
| `standard` | `/04-environment/?mode=standard` | `load_skybox` six-face LDR cube (`_px`..`_nz` PNGs) plus Standard material cube reflection via `set_standard_reflection_cube_texture` on a separate Standard sphere; `load_cube_texture` cache shared (`#demo04-info` reports `shared_cache=1`). Button toggles reflection (`None` vs cube) and calls `rebuild_material`. | `MOONBABY_DEMO04_STD_OK` |
| `ktx` | `/04-environment/?mode=ktx` | KTX1 BC1 (`-bc.ktx`) or fallback, KTX1 unknown-suffix fallback to PNG, real self-hosted KTX2 decoder: default device caps (ASTC compressed on this adapter), explicit BC7 caps override, `forceRGBA` (`rgba8unorm`), and real decode-failure + retry (`retry=ok`). Reports actual GPU formats, mip counts and transcoder names in `#demo04-info`. | `MOONBABY_DEMO04_KTX_OK` |
| `lighting` | `/04-environment/?mode=lighting` | Same HDR scene with `set_environment_skybox_rotation` fixed before skybox build and `lighting rotation` slider driving `set_environment_lighting_rotation`: IBL reflections move while the skybox sample hash stays fixed. | `MOONBABY_DEMO04_LIGHTING_OK` |

Common HUD fields (all present in `index.html`):

- `#demo04-status` — pending / mode OK / `MOONBABY_DEMO04_FAIL <reason>` (fails fast).
- `#demo04-mode` — resolved mode string.
- `#demo04-pixel`, `#demo04-corner` — sampled screen points (`#demo04-pixel` differs from corner).
- `#demo04-smooth`, `#demo04-rough`, `#demo04-composite` — projected sphere-center samples (guarded to project ≥ 60 px apart on screen).
- `#demo04-sky` — FNV-1a hash of the top 15% skybox-only strip of the readback frame.
- `#demo04-hash` — whole-frame FNV-1a checksum (CDP orbit drag must change it).
- `#demo04-seq` — monotonic completed-capture sequence, written after all other fields from that capture; headless checks use it to wait deterministically for post-input frames.
- `#demo04-info` — mode metadata / decoder format, mip and transcoder report.
- `#demo04-gpu` — HDR sky/IBL summary or KTX non-black pixel count (`bright_px=…`).

Headless `04` checks also wrap `GPUCommandEncoder.prototype.copyTextureToTexture` and `GPUComputePassEncoder.prototype.dispatchWorkgroups` on a fresh document to verify on real Chrome that both the exact mip0 copy path and high-mip GGX blur compute path of the prefilter pipeline execute.

## Run locally

```bash
tools/check_demo_assets.sh        # offline SHA-256 verification of committed CC0 HDR and decoder files (never networks)
tools/build_demo_site.sh
python3 -m http.server -d _site 8080
# Open http://localhost:8080/04-environment/ (WebGPU-capable Chrome/Chromium)
# Modes: ?mode=env | ?mode=standard | ?mode=ktx | ?mode=lighting

# Headless verification:
tools/check_demo.sh 04-environment                    # all five modes
CHECK_DEMO04_MODE=ktx SKIP_BUILD=1 tools/check_demo.sh 04-environment   # single mode (needs _site built)
DEMO_SCREENSHOT=demo/04-environment/screenshot.png tools/check_demo.sh 04-environment  # refresh hero screenshot
```

`tools/build_demo_site.sh` copies `demo/assets/` into `_site/assets/`, so URLs such as `/assets/environment/...` and `/assets/ktx2-decoder/...` resolve on any static file server rooted at `_site`.

## Self-hosted KTX2 decoder

`ktx` mode calls `set_ktx2_decoder_url` **before** the first KTX2 load with:

- `url = "/assets/ktx2-decoder/babylon.ktx2Decoder.js"`
- `wasm_urls` overriding `MSCTranscoder` (`JSModuleURL` + `WasmModuleURL`), `ZSTDDecoder` (`WasmModuleURL`), `Transcoder` (`WasmBaseUrl`) and all six `LiteTranscoder_UASTC_*` `WasmModuleURL`s to flat local files under `/assets/ktx2-decoder/`.

With `set_ktx2_decoder_url` defaults left untouched, upstream loads from its pinned CDN URL (`https://cdn.babylonjs.com/v9.32.1/babylon.ktx2Decoder.js`) — override it for offline/self-hosted apps.

## Assets and licences

See [`demo/assets/environment/SOURCES.md`](../assets/environment/SOURCES.md) for exact provenance, byte sizes and hashes:

- `studio_small_09_1k.hdr` — Poly Haven **Studio Small 09** (author Sergej Majboroda), CC0 1.0 Universal (`https://polyhaven.com/a/studio_small_09`, `https://polyhaven.com/license`), 1,615,248 bytes, MD5 `d5d7eb9d26d341d6aa4d11c1a54fd97c`.
- Synthetic HDR / `.env` / cube PNG / KTX1 / KTX2 fixtures — generated deterministically offline by `tools/gen_environment_fixtures.mjs`; UASTC container layout comes from pinned upstream `@babylonjs/lite@1.48.0` (Apache-2.0). PNG compression uses stored deflate blocks (`level: 0`) so bytes are identical across Node/zlib versions.
- `brdf-lut.png` and bundled base64 BRDF LUT — from pinned upstream `default-brdf.js` (Apache-2.0).
- `demo/assets/ktx2-decoder/` — pinned `@babylonjs/ktx2decoder@9.32.1` tarball files (npm `sha512` integrity verified by `tools/fetch_demo_assets.sh`) plus `babylon.ktx2Decoder.js` v9.32.1 UMD, with `LICENSE.ktx2decoder.md`, `NOTICE.ktx2decoder.md` and `license.md` (Apache-2.0 / MIT per package files) preserved. These files live outside the `moonbaby` library module package and are never modified.
