# demo/06-shadows — S7 non-CSM shadows, GPU picking and lifecycle

Pure MoonBit showcase for the S7 additions on top of the pinned
`@babylonjs/lite@1.48.0` baseline. All assets are local (shared BoomBox GLB,
interleaved-attributes GLB and studio HDR from `demo/assets/`); no runtime
network request is made.

## Modes

| URL | Shadow algorithm / feature | Status string |
| --- | --- | --- |
| `/06-shadows/` (default) | Directional **ESM** (three-pass encode + separable Gaussian blur), Standard ground receiver + BoomBox PBR caster, soft-transparent PBR box and a soft-transparent Standard caster-material override box | `MOONBABY_DEMO06_ESM_OK` |
| `?mode=pcf` | Directional **PCF** (single depth map, comparison sampler) with the same casters/soft/override | `MOONBABY_DEMO06_PCF_OK` |
| `?mode=spot` | Spot-light **PCF** with perspective cone projection | `MOONBABY_DEMO06_SPOT_OK` |
| `?mode=point` | Point-light **omni PCF** (six cube faces, medium 3×3 kernel) | `MOONBABY_DEMO06_POINT_OK` |
| `?mode=pick` | GPU picking: overlapping `front`/`back` boxes, interleaved GLB, thin-instanced cube; detailed picking enabled when the device exposes the `primitive-index` feature | `MOONBABY_DEMO06_PICK_OK` |

The shadow modes expose `#demo06-toggle` (enable/disable shadows),
`#demo06-override` (clear/restore the caster material override) and
`#demo06-lifecycle-shadow` (unregister → re-register with shadow support →
drain GPU retirements). The picking mode exposes `#demo06-pick-btn` (CSS
canvas-centre pick), `#demo06-ignore` (ignore the front box and pick the next
layer), `#demo06-stress` (two queued picks) and `#demo06-lifecycle-pick`
(dispose picker then verify late picks are rejected). Actual canvas clicks use
their CSS coordinates; clicking empty space reports a miss. The HUD also prints the
full picking summary (`hit`, string mesh ID, thin instance index, point,
distance, face/bu/bv, normal/UV) in `#demo06-pick`.

`?probe=1` enables the CI-only per-frame screenshot probe used by
`tools/check_demo.sh`; normal visits only capture the first frame and one
frame after user interaction.

## Screenshots

- `screenshot.png` — default ESM mode (BoomBox + casters, soft-transparent
  caster, override checker shadow and lifecycle controls).
- `screenshot-picking.png` — picking mode showing the overlapping layers and
  pick HUD.

## Run

```bash
tools/build_demo_site.sh
python3 -m http.server -d _site 8080
# open http://localhost:8080/06-shadows/ (or ?mode=pcf|spot|point|pick)
tools/check_demo.sh 06-shadows   # headless Chrome: all five modes
```
