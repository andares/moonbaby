# 2026-12-30T02:54+08:00 — S2 第三方审查：修复截图、生命周期与错误表 CI，登记剩余相机父级缺口

Third-party review of the completed S2 round (base 713bd1e^ through 9dee1b7), checked against the approved S2 spec and pinned upstream 1.48.0 source. Confirmed findings inside the round were fixed directly; no out-of-scope code was changed.

Fixed:
- `moonbaby/core/screenshot.mbt`: BGRA swapchains now swizzle to RGBA and alpha is forced to 255, matching upstream `Screenshot`; added `capture_busy` so a reused staging buffer cannot be copied into or mapped again while its previous `mapAsync` is pending. The flag clears on both success and failure. Added BGRA/RGBA pixel tests and `screenshot_wbtest.mbt` for deferred-map queueing.
- `moonbaby/core/scene.mbt`: `on_before_render` now uses upstream's latest-first (`unshift`) order; disposed scenes cannot be registered again. Tests cover both.
- `moonbaby/core/engine.mbt`: `SurfaceOptions::new` now matches upstream runtime MSAA normalization (only exactly 1 stays 1; all other values fall back to 4).
- `moonbaby/web`: replaced the process-lifetime strong surface/canvas array with a `WeakMap`; active rAF loops retire on the next tick after `dispose_engine`, and disposed engines cannot be restarted. Existing binding/rebinding tests and a new disposal regression pass.
- `tools/ci.sh`: added the missing error-message generator tests and byte-for-byte reproducibility gate required by D18.
- `tools/gen_error_messages.mjs`: regeneration now runs the repository's MoonBit formatter and propagates formatter failures. This fixed a real reproducibility failure exposed by the new gate (raw generator output differed from the committed formatted table by 1799 diff lines); the checked-in table itself remained semantically unchanged and regeneration is now diff-clean.
- `docs/divergences.md`: documented the raw `@gpu.Device` vs upstream `DeviceContext` mapping and the staging guard; removed a duplicated helper paragraph. Added DIV-073 for the remaining camera-child parent behavior; regenerated `docs/parity.md` (73 registered divergences). Deferred design work is recorded in `.agents/memory/FUTURE.md`.

Evidence:
- Full `tools/ci.sh` on commit 3f75895 exited 0 (`== CI OK`).
- JS tests 156/156; pure-package wasm-gc tests 125/125.
- 100% branch coverage remains true for every library package: core 1002/1002, web 167/167, gpu/js 1994/1994, gpu/mock 711/711, gpu 1171/1171, material 1/1, math 345/345, mesh 43/43, moonkit/js 2/2.
- Error-message generator tests 11/11; 1532 templates regenerate with no diff. Parity tests 7/7 and generated parity is diff-clean. WebGPU generator tests 9/9, generated bindings diff-clean, signature gate OK.
- Headless Chrome: `MOONBABY_SMOKE_OK 51,102,153,255`; `check_demo: OK` (centre 246,93,70,255 vs corner 51,51,77,255; real CDP drag changed frame hash). The post-fix browser screenshot was also inspected.

Remaining confirmed issue (not silently patched):
- DIV-073 / `moonbaby/core/scene.mbt` camera branch of `add_to_scene`: upstream assigns `child.parent = camera`; S2 only recursively adds camera children, so they do not inherit camera transforms. `SceneNode.parent` currently accepts only `&SceneNode`, while `Camera` is an `ArcRotateCamera` alias and does not implement that trait. A correct fix needs a world-matrix parent abstraction (or an explicitly reviewed adapter design), public-contract tests and a migration decision; it is registered in `docs/divergences.md` and `.agents/memory/FUTURE.md` rather than hidden by an unsafe review-time API change.
