# Demo list

> Every `demo/<name>/moon.mod` must have a row in the table below (checked by `tools/ci.sh`). Demos are pure MoonBit: each builds to an ESM bundle plus `index.html`, served with `tools/build_demo_site.sh` → `python3 -m http.server -d _site`.

| Demo | Stage | Capabilities | Screenshot | Run |
| --- | --- | --- | --- | --- |
| `demo/00-smoke` | S0 (migrated in S1) | `moonbaby/gpu` contract + `moonbaby/gpu/js` backend: request adapter/device, configure a canvas surface, clear pass on the canvas and on a 1×1 `rgba8unorm` texture, copy to buffer, read the pixel back; DOM contract `#smoke-status` = `MOONBABY_SMOKE_OK 51,102,153,255` | — | `tools/smoke_chrome.sh` |
| `demo/01-clear` | S2 | `moonbaby/core` + `moonbaby/web` + `moonbaby/material` + `moonbaby/mesh`: `create_engine` / `create_scene_context` / `create_arc_rotate_camera` / `create_hemispheric_light` / `create_directional_light` / `create_sphere` / `create_box` (StandardMaterial) / `add_to_scene` / `register_scene` / `attach_control` / `start_engine` / `capture_screenshot`; 4x MSAA + reverse-Z depth; DOM contract `#demo01-status` = `MOONBABY_DEMO01_OK`, `#demo01-pixel` ≠ `#demo01-corner`, drag changes `#demo01-hash` | `demo/01-clear/screenshot.png` | `tools/check_demo.sh` (site preview: `tools/build_demo_site.sh` → `python3 -m http.server -d _site 8080` → `/01-clear/`) |
