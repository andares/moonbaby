# Demo list

> Every `demo/<name>/moon.mod` must have a row in the table below (checked by `tools/ci.sh`). Demos are pure MoonBit: each builds to an ESM bundle plus `index.html`, served with `tools/build_demo_site.sh` → `python3 -m http.server -d _site`.

| Demo | Stage | Capabilities | Screenshot | Run |
| --- | --- | --- | --- | --- |
| `demo/00-smoke` | S0 (migrated in S1) | `moonbaby/gpu` contract + `moonbaby/gpu/js` backend: request adapter/device, configure a canvas surface, clear pass on the canvas and on a 1×1 `rgba8unorm` texture, copy to buffer, read the pixel back; DOM contract `#smoke-status` = `MOONBABY_SMOKE_OK 51,102,153,255` | — | `tools/smoke_chrome.sh` |
