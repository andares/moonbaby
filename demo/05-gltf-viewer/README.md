# demo/05-gltf-viewer — S6 glTF/GLB static viewer + thin instances

Real-GPU showcase of moonbaby S6: static glTF/GLB loading (`web.load_gltf`) and complete non-culling thin instances, using only local, offline-served assets (zero runtime network requests).

![demo/05-gltf-viewer default](./screenshot.png)
![demo/05-gltf-viewer instancing](./screenshot-instancing.png)

## Modes

The page reads `?mode=` from `location.search` (default `default`).

| Mode | URL | What it proves | OK status (`#demo05-status`) |
| --- | --- | --- | --- |
| default | `/05-gltf-viewer/` | Loads Khronos CC0 `BoomBox.glb` from `demo/assets/gltf/` via `load_gltf(Url)`, adds the `AssetContainer` to the scene, reuses the local CC0 `studio_small_09_1k.hdr` environment, creates the default camera, adds a hemispheric light, registers and starts the engine. Displays baseColor, normal, metallic-roughness (ORM) and emissive material channels; orbit drag changes the frame hash. | `MOONBABY_DEMO05_OK` |
| `instancing` | `/05-gltf-viewer/?mode=instancing` | Loads synthetic `EXT_mesh_gpu_instancing` GLB (9 instances) and adds a manual PBR cube (indirect fixed-pool draw count via `enable_thin_instance_dynamic_draw_count`) plus a manual Standard cube (direct draw path), each with 4 thin instances and RGBA colors. Buttons edit instance 0 matrix/color, remove/re-add instance 0, and toggle count 0/restore. | `MOONBABY_DEMO05_INSTANCING_OK` |

DOM contract / HUD fields (`?probe=1` is the test-only headless CI probe; normal visits capture once at startup and once after input settles):

- `#demo05-status` — pending / mode OK / `MOONBABY_DEMO05_FAIL <reason>`.
- `#demo05-info` — default mode mesh share stats (`meshes=1,vertices=3575,indices=18108,textures=4,source=boombox.glb`).
- `#demo05-pixel`, `#demo05-corner` — sampled centre model pixel and clear/background corner.
- `#demo05-instances` — default `1`; instancing mode shows `gltf=9,pbr=4,std=4,pbr_mode=indirect,std_mode=direct` plus edit/remove/zero state.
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

Headless check: `tools/check_demo.sh 05-gltf-viewer` (runs both modes on SwiftShader Chrome and verifies status, DOM samples/hashes, instancing controls and local-only network).
