# `demo/01-clear` — first lit scene (S2)

![demo/01-clear screenshot](./screenshot.png)

A sphere and a box with `StandardMaterial` under a hemispheric and a directional light, 4× MSAA and reverse-Z depth (`depth24plus`), viewed through an `ArcRotateCamera` with mouse-drag orbit and wheel zoom. Built entirely in MoonBit with no npm dependency.

## What it demonstrates (moonbaby capabilities)

- `andares/moonbaby/web`: `create_engine` (DPR-aware canvas sizing), `start_engine` / `stop_engine` (rAF loop), `resize_engine`, `attach_control` (left-drag orbit + wheel zoom + inertia, idempotent cleanup), `get_canvas_by_id`.
- `andares/moonbaby/core`: `create_scene_context`, `create_arc_rotate_camera`, `create_hemispheric_light`, `create_directional_light`, `create_sphere`, `create_box`, `add_to_scene`, `register_scene`, `on_before_render`, `on_engine_gpu_error`, `capture_screenshot`.
- `andares/moonbaby/material`: `create_standard_material` (`StandardMaterialProps.diffuse_color` etc.).
- `andares/moonbaby/mesh`: `SphereOptions` / `BoxOptions` (`create_box_data` / `create_sphere_data` power the mesh factories).
- `andares/moonbaby/gpu` contract (pure) rendered through `andares/moonbaby/gpu/js` (browser backend).

## Run locally

```bash
tools/build_demo_site.sh
python3 -m http.server -d _site 8080
# open http://localhost:8080/01-clear/
```

Drag with the left mouse button to orbit, use the mouse wheel to zoom. The HUD in the top-left corner shows readback values from the swapchain, sampled once at startup and once after input settles (add `?probe=1` for the CI probe, which captures every frame).

## DOM contract (used by automated checks)

| Element | Content |
| --- | --- |
| `#demo01-status` | `MOONBABY_DEMO01_OK` on successful capture, `MOONBABY_DEMO01_FAIL <reason>` on error (`MOONBABY_DEMO01_PENDING` before first frame) |
| `#demo01-pixel` | Centre pixel of the latest captured frame as `r,g,b,a` |
| `#demo01-corner` | Top-left pixel of the latest captured frame as `r,g,b,a` |
| `#demo01-hash` | 32-bit FNV-1a checksum (hex) of the latest captured frame's RGBA8 bytes |

## Automated verification

```bash
tools/check_demo.sh
# Optional: save a full-page PNG after the automated orbit drag
DEMO_SCREENSHOT=/tmp/demo01-after.png tools/check_demo.sh
```

`tools/check_demo.sh` runs headless Chrome (SwiftShader Vulkan WebGPU) and verifies via the DevTools protocol that (1) `#demo01-status` reaches `MOONBABY_DEMO01_OK`, (2) the centre pixel differs from the corner pixel (geometry rendered, not only background), and (3) a real CDP mouse drag on the canvas changes the frame hash (orbit camera moved the image).

> Headless Chrome note: presenting the WebGPU swapchain to the screen (and capturing it with `Page.captureScreenshot`) requires `--use-vulkan=swiftshader` alongside `--enable-features=Vulkan --use-angle=swiftshader --enable-unsafe-webgpu --enable-unsafe-swiftshader`. Offscreen readback works without `--use-vulkan=swiftshader`, but the compositor screenshot of the canvas comes out white. `tools/check_demo.sh` already passes it.
