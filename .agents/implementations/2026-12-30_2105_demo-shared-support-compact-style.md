# 2026-12-30T21:05+08:00 — Demos: shared demo/support package and compact showcase style

Demo pages (01–05) duplicated ~130–250 lines each of DOM externs, HUD readback and screenshot-probe plumbing, and did not use the library's shorter call forms; the user asked to pull the shared plumbing into one package and make demo code read as a compact showcase (without touching the language/mapping gaps or adding an async facade).

What changed:
- New workspace module `andares/moonbaby-demo-support` (`demo/support/`, js-only, depends only on `andares/moonbaby/core`), imported as `@demo` by demo 01–05:
  - DOM helpers: `set_text`, `query_param`, `show_controls_for`, `bind_slider`, `bind_click`.
  - `hud("demoXX")` → `Hud` with `set(field, text)` (`<prefix>-<field>`), `ok(text)`, sticky `fail(reason)` (`MOONBABY_<PREFIX>_ERROR` console line + `<prefix>-status` = `..._FAIL <reason>`), and `attach_capture(engine, scene, ok_text, on_shot~)` implementing the probe (`?probe=1` = every frame) vs normal (first frame + after input settles) readback, one capture in flight, OK status and the `<prefix>-seq` monotonic commit barrier written last.
  - `Shot` (`pixel`, `projected`, `hash`, `prefix_hash`, `bright_pixels`) plus `fnv1a_hex`, `fnv1a_hex_prefix`, `pixel_at`, `project_point`; whitebox unit tests in `hud_wbtest.mbt`.
- Demo style: `scene.set_camera(Some(cam))` instead of `add_to_scene(SceneEntity::Camera)`, `mesh.as_entity()` / light `.as_entity()` in entity arrays, `PbrMaterialProps::new(...)` (labelled optional args) instead of `create_pbr_material()` + field writes, and `on_shot` closures returning via the shared HUD. `04-environment` split into `main`/`hdr`/`env`/`standard`/`ktx`; `05-gltf-viewer` split into `main`/`instancing`.
- `demo/support` has no `index.html`, so `tools/build_demo_site.sh` and the `tools/ci.sh` demo-registry gate now only count directories that contain `index.html`; `docs/demos.md` documents the shared package.
- Memory: `AGENTS.md` hard rule 13 + Layout, `.agents/memory/ARCHITECTURE.md` D20 and package table.
- No DOM contract, probe semantics or `?mode=` behavior changed.

Line counts (before → after): 01-clear 219→77, 02-lit-sphere 340→196, 03-pbr-sphere 556→339, 04-environment 954→709 (5 files), 05-gltf-viewer 557→~341 (excluding the concurrently added `ext_modes.mbt`); shared package 392 lines incl. tests.

Verification: `moon fmt --check` clean; `moon check --target js --deny-warn` clean (at that instant); `moon test --target js --deny-warn` 346/346; `tools/check_pure_layers.sh` OK; `tools/build_demo_site.sh` + `SKIP_BUILD=1 tools/check_demo.sh` passed all 01–05 demos and all 5 `04-environment` modes + `05?mode=instancing` in headless Chrome. Note: another agent is editing `demo/05-gltf-viewer` concurrently (fixture mode) and their in-progress `ext_modes.mbt` currently fails `moon check`; that file is not part of this change.

## Review follow-up (2026-12-30T23:31+08:00)

Third-party review found the probe-vs-normal capture gating in `Hud::attach_capture` untested (the only part of the shared package that had moved beyond a line-for-line copy). Extracted the pure scheduling predicate `should_capture(pending, dirty, idle, probe, settle_frames) -> (capture, next_dirty, next_idle)` into `demo/support/probe.mbt` and made `attach_capture` consume it; added `demo/support/probe_wbtest.mbt` covering in-flight suppression, probe mode, normal first capture, the exact settle-frame boundary, and the clean/idle path. No behavior change.

Re-verification after the fix: `moon fmt --check` clean; `moon check --target js --deny-warn` clean; `moon test --target js --deny-warn` 357/357; `tools/check_pure_layers.sh` OK; `tools/build_demo_site.sh` + `SKIP_BUILD=1 tools/check_demo.sh` passed every 01–05 page (including 04's 5 modes and 05's instancing + extension/error fixtures, which now also consume this shared HUD).
