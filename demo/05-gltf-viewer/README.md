# demo/05-gltf-viewer — S6 glTF/GLB static viewer + thin instances

Real-GPU showcase of moonbaby S6: static glTF/GLB loading (`web.load_gltf`) and complete non-culling thin instances, using only local, offline-served assets (zero runtime network requests).

![demo/05-gltf-viewer default](./screenshot.png)
![demo/05-gltf-viewer instancing](./screenshot-instancing.png)

## Modes

The page reads `?mode=` from `location.search` (default `default`).

| Mode | URL | What it proves | OK status (`#demo05-status`) |
| --- | --- | --- | --- |
| default | `/05-gltf-viewer/` | Loads Khronos CC0 `BoomBox.glb` from `demo/assets/gltf/` via `load_gltf(Url)`, adds the `AssetContainer` to the scene, reuses the local CC0 `studio_small_09_1k.hdr` environment, creates the default camera, adds a hemispheric light, registers and starts the engine. Displays baseColor, normal, metallic-roughness (ORM) and emissive material channels; orbit drag changes the frame hash. | `MOONBABY_DEMO05_OK` |
| `instancing` | `/05-gltf-viewer/?mode=instancing` | Loads synthetic `EXT_mesh_gpu_instancing` GLB (9 instances) and adds a manual PBR cube (indirect fixed-pool draw count via `enable_thin_instance_dynamic_draw_count`) plus a manual Standard cube (direct draw path), each with 4 thin instances and RGBA colors. Buttons edit instance 0 matrix/color, remove and restore the exact edited matrix/color slabs, toggle count 0/restore, and run an alpha A/B sequence proving Standard blending versus PBR opaque output. | `MOONBABY_DEMO05_INSTANCING_OK` |

### Fixture evidence modes (`?mode=fixture&name=...`)

These modes back the S6 per-extension browser acceptance matrix; every model, texture, HDR and KTX2 decoder/WASM request stays on the local origin (`netStrict` in `tools/check_demo.sh`).

| `name` | Asset / source | Verified behavior | OK status |
| --- | --- | --- | --- |
| `tex-transform` | `texture-transform-uv2.glb` (Url) | `KHR_texture_transform` `texCoord` override to UV1 on baseColor + UV1 occlusion transform + `occlusionTexture.strength=0.75` (`occlUV` + `mix(1,s,strength)`); mesh also has UV2 | `MOONBABY_DEMO05_EXT_TEX_TRANSFORM_OK` |
| `webp` | `webp.glb` (Url) | `EXT_texture_webp` source override decoded natively by Chrome (`4×4` texture) | `MOONBABY_DEMO05_EXT_WEBP_OK` |
| `basisu` | `basisu.glb` (Url) | `KHR_texture_basisu` with real self-hosted KTX2 decoder and device compression caps (`UniversalTranscoder_UASTC_*`) | `MOONBABY_DEMO05_EXT_BASISU_OK` |
| `basisu-orm` | `orm-composite-ktx2.glb` (Url) | Two distinct real KTX2 containers (linear RGBA8) decoded with the real decoder (`UncompressedRGBA32Transcoder`) and composited into packed ORM without uploading unreachable source textures | `MOONBABY_DEMO05_EXT_BASISU_ORM_OK` |
| `emissive` | `emissive-strength.glb` (Url) | `KHR_materials_emissive_strength` (`emissiveFactor × 3.5` precedence over texture-only path) | `MOONBABY_DEMO05_EXT_EMISSIVE_OK` |
| `normal-scale` | `normal-scale.glb` (Url) | `normalTexture.scale=0.35` without UV transform / UV2 / vertex color (`PBR2_HAS_NORMAL_SCALE`) | `MOONBABY_DEMO05_EXT_NORMAL_SCALE_OK` |
| `unlit` | `unlit.glb` (Url) | `KHR_materials_unlit` (`baseColorFactor` blue tint on center pixel) | `MOONBABY_DEMO05_EXT_UNLIT_OK` |
| `lights` | `punctual-lights.glb` (Url) | `KHR_lights_punctual` point/directional/spot (`3` lights, all parented to glTF light nodes) | `MOONBABY_DEMO05_EXT_LIGHTS_OK` |
| `visibility` | `node-visibility.glb` (Url) | `KHR_node_visibility` cascade to hidden subtree while sibling stays visible | `MOONBABY_DEMO05_EXT_VISIBILITY_OK` |
| `interleave` | `interleaved-attributes.glb` (Url) | All six float32 attributes share one 72-byte-stride bufferView across two nodes (tangent/UV2/vec4 color packing, bind offset 0, one shared GPU allocation) | `MOONBABY_DEMO05_EXT_INTERLEAVE_OK` |
| `external` | `external.gltf` (Url) | JSON glTF with two external `.bin` buffers and external `external.png` texture | `MOONBABY_DEMO05_EXT_EXTERNAL_OK` |
| `bytes` | `core-triangle.glb` bytes (`Bytes`) | Raw self-contained GLB `Bytes` source recognized by magic | `MOONBABY_DEMO05_EXT_BYTES_OK` |
| `blob` | `unlit.glb` as JS `Blob` (`Blob`) | Blob source `arrayBuffer` bridge + unlit load | `MOONBABY_DEMO05_EXT_BLOB_OK` |
| `error-light` | `bad-light.glb` (Url, includes a real baseColor texture) | Valid mesh/texture/material built before invalid `type:"area"` light → destruction verified in loader tests; browser holds a 750 ms quiescence window to reject late callbacks/GPU errors, then `on_error` once, `on_done` 0 | `MOONBABY_DEMO05_ERROR_OK` |
| `baseless-error` | `external.gltf` bytes (`Bytes`) | Baseless relative buffer/image URI rejected on `on_error` once | `MOONBABY_DEMO05_ERROR_OK` |
| `line-loop-error` | In-memory `.gltf` (`LINE_LOOP` mode 2) | Unsupported primitive topology rejected explicitly on `on_error` | `MOONBABY_DEMO05_ERROR_OK` |

DOM contract / HUD fields (`?probe=1` is the test-only headless CI probe; normal visits capture once at startup and once after input settles):

- `#demo05-status` — pending / mode OK / `MOONBABY_DEMO05_FAIL <reason>`.
- `#demo05-info` — default mode mesh share stats (`meshes=1,vertices=3575,indices=18108,textures=4,source=boombox.glb`).
- `#demo05-pixel`, `#demo05-corner` — sampled centre model pixel and clear/background corner.
- `#demo05-instances` — default `1`; instancing mode shows `gltf=9,pbr=4,std=4,pbr_mode=indirect,std_mode=direct,stdVa=true` (`stdVa` is Standard `has_vertex_alpha`; PBR instance alpha is 0.8 without alphaBlend and Standard instance alpha is 0.55 with `has_vertex_alpha=true`) plus edit/remove/zero state; fixture modes show computed checks + `bright=` pixel count.
- `#demo05-hash` — FNV-1a whole-frame hash; orbit drag or instancing controls change it.
- `#demo05-seq` — monotonic capture sequence used by headless checks for deterministic post-input waits.

## Run locally

```bash
tools/check_demo_assets.sh     # offline SHA-256 verification of committed BoomBox/HDR/decoder assets (never networks)
tools/build_demo_site.sh
python3 -m http.server -d _site 8080
# Open http://localhost:8080/05-gltf-viewer/
# Instancing: http://localhost:8080/05-gltf-viewer/?mode=instancing
```

Headless check: `tools/check_demo.sh 05-gltf-viewer` (runs all 18 cases on SwiftShader Chrome: default + instancing with strict hash transitions on edit/remove/re-add/count-zero/count-restore and alpha A/B, all 13 valid fixture/source cases, and 3 expected-error cases with a late-callback quiescence window with local-only network and zero HTTP >=400). A single fixture can be selected with `CHECK_DEMO04_MODE=<name> tools/check_demo.sh 05-gltf-viewer`.
