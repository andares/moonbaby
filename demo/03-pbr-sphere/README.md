# `demo/03-pbr-sphere` — PBR material matrix + composite sphere (S4)

![demo/03-pbr-sphere screenshot](./screenshot.png)

Six spheres rendered by the S4 direct-light PBR path plus a Standard checker
ground, viewed through an orbit camera with screenshot readback at startup
and after input settles (`?probe=1` enables per-frame CI probing):

- **Top row (metals, gold):** smooth metal (`roughness 0.1`) with sharp
  specular highlights, an intermediate `metallic 0.5 / roughness 0.45` sphere,
  and rough metal (`roughness 0.78`) with a broad sheen.
- **Bottom row (dielectrics, blue):** smooth and rough dielectric spheres
  showing the same roughness contrast without metallic tint, and the centre
  **composite sphere** using procedural sRGB baseColor, linear ORM, perturbed
  normal and emissive textures.
- **Lighting:** hemispheric, directional, point and spot lights.
- **Ground:** `StandardMaterial` with a generated checker diffuse texture,
  proving both material families render in the same scene.

## What it demonstrates (moonbaby capabilities)

- `andares/moonbaby/material`: `create_pbr_material` / `PbrMaterialProps`
  (baseColor / normal / ORM / emissive textures, metallic & roughness factors,
  base color factor, emissive color, UV transforms), `set_pbr_emissive`, the
  upstream Standard/PBR WGSL composer, feature cache + `mark_material_ubo_dirty`
  / `rebuild_material`, `Material::Standard` and `Material::Pbr` coexisting.
- `andares/moonbaby/texture`: procedural pixel textures (`Rgba8UnormSrgb` base
  color + linear data textures) with `acquire_texture` / `release_texture`
  ownership on draw disposal.
- `andares/moonbaby/core`: 368-byte SceneUniforms + 64-byte-per-light UBO,
  explicit material UBO dirty versions, opaque/transparent stable ordering,
  async `register_scene` preload callback, `on_before_render`,
  `on_engine_gpu_error`, `capture_screenshot`.
- `andares/moonbaby/web`: `create_engine`, `attach_control`, `start_engine`.
- `andares/moonbaby/mesh`: `create_sphere` (`SphereOptions`), `create_ground`
  (`GroundOptions`).

## Run locally

```bash
tools/build_demo_site.sh
python3 -m http.server -d _site 8080
# open http://localhost:8080/03-pbr-sphere/
```

Drag with the left mouse button to orbit; wheel zooms. The HUD (bottom-left)
shows readback values from the swapchain, sampled once at startup and once
after input settles (add `?probe=1` for the CI probe, which captures every
frame).

## DOM contract (used by automated checks)

| Element | Content |
| --- | --- |
| `#demo03-status` | `MOONBABY_DEMO03_OK` on successful capture, `MOONBABY_DEMO03_FAIL <reason>` on error (`MOONBABY_DEMO03_PENDING` before first frame) |
| `#demo03-pixel` | Centre pixel of the composite PBR sphere as `r,g,b,a` |
| `#demo03-corner` | Top-left background pixel as `r,g,b,a` |
| `#demo03-smooth` | Fixed centre sample of the smooth-metal sphere |
| `#demo03-rough` | Fixed centre sample of the rough-metal sphere |
| `#demo03-composite` | Fixed centre sample of the composite sphere |
| `#demo03-hash` | 32-bit FNV-1a checksum (hex) of the latest captured frame's RGBA8 bytes |

## Automated verification

```bash
tools/check_demo.sh 03-pbr-sphere
# Optional: save a full-page PNG after the automated orbit drag
DEMO_SCREENSHOT=/tmp/demo03-after.png tools/check_demo.sh 03-pbr-sphere
```

`tools/check_demo.sh` runs headless Chrome (SwiftShader Vulkan WebGPU) and
verifies through the DevTools protocol that: (1) status reaches
`MOONBABY_DEMO03_OK`; (2) the composite centre sample differs from the corner
background; (3) the smooth and rough metal samples differ materially (max
channel difference ≥ 20); (4) the composite sample is chromatic and bright
enough (channel spread ≥ 20 and RGB sum ≥ 90); (5) a real CDP mouse drag changes
the frame hash.
