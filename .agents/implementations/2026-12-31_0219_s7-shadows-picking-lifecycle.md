# 2026-12-31T02:19+08:00 — S7: non-CSM shadows, GPU picking and core lifecycle

Implemented S7 per specs/继续第7阶段.md.

Scope shipped:
- Core model: Mesh internal entity_id vs public optional string id, receive_shadows/pickable, lazy CPU geometry; four LightBase include/exclude filters (object vs string-ID priority) and per-mesh light selection/shadow slots; SceneEntity::Shadow; core lifecycle (dispose_mesh_gpu, on_scene_dispose, unregister_scene, rebuild_scene_renderables, remove_mesh(es)_from_task, wait_for_gpu_idle, wait_for_gpu_resource_retirements) and engine microtask seam.
- Shadows: directional ESM (encode + Gaussian blur WGSL matching pinned toPrecision(10) format), directional/spot PCF, point-light 6-face omni PCF with low/medium/high kernels, four factories/configs, shallow generator task at frame-graph start via register_scene_with_shadow_support, caster material override chain with cycle errors, Standard/PBR soft-transparent Bayer dither, caster variants for Standard/PBR textures/UV transform/cube reflection/thin/topology; receiver fragments PCF/ESM/omni with group-2 shadow bind layout.
- Picking: new pure moonbaby/picking package (1×1 rgba8unorm/r32float/depth24plus targets, optional rgba32uint detailed target, 24-bit ID shaders, filter/pickable/ignore incl thin index/range, serialized per-picker queue, lazy interleaved CPU de-stride, exact primitive barycentric/normal/UV decoding, dispose/late-callback guards) + web.pick_async CSS→backing boundary; non-triangle-list explicit Unsupported.
- Golden generators/tests: tools/gen_shadow_goldens.mjs → material/generated_shadow_goldens.mbt (38 cases), tools/gen_picking_goldens.mjs → picking/generated_picking_goldens.mbt (14 cases), node negative/positive tests, MoonBit consumption tests verifying every golden id.
- Demo/docs: demo/06-shadows five modes + screenshots + README, check_demo integration, docs/demos.md, docs/divergences.md (updated existing rows, added DIV-143–DIV-175; 168 rows total), parity-evidence + regenerated docs/parity.md (150 ported / 137 partial / 1975 deferred; 10 scanned packages), PORTING/SKILL/README en+zh/ARCHITECTURE/FUTURE/PLAN updates.

Verification:
- moon test --target js --deny-warn: 404 passed.
- wasm-gc pure packages (incl picking): 334 passed; pure-layers gate passes.
- tools/check_coverage.sh: 100% branch coverage for all library packages.
- node --test shadow/picking generator tests + regeneration diff clean.
- tools/smoke_chrome.sh and tools/check_demo.sh (01–06, all modes): pass, zero external network, local assets only.
- Note: this container's SwiftShader adapter lacks primitive-index; detailed picking is covered by mock tests (real basic/ignore/queue/dispose exercised in Chrome). Implementation gates detailed on the feature as specified.
