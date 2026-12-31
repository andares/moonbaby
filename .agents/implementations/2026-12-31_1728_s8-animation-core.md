# 2026-12-31T17:28+08:00 — S8 animation core, skeletal/morph deformation, and demo07

Implemented S8 animation core, skeleton/morph runtime, glTF assembly, deformation-aware shadows/picking, and demo/07-animated-gltf.

Key changes:
- pure core animation model/evaluators/easing, AnimationGroup/Manager/Task, property clip/group with strongly typed PropertyAnimationTarget/Binding (SceneNode, ArcRotateCamera, Light, Standard/PBR material, custom adapter), weight/fade/crossfade, mask, property and glTF weighted/additive TRS+skeleton mixing, curve inspection/editing, frame interpolation, glTF node/skin/morph controller.
- skeleton/morph GPU runtime: rgba32float bone texture, joints/weights vertex buffers (4/8 bones), storage-buffer morph deltas/weights with shared ownership and fence retirement; morph→skin→world in Standard/PBR shaders and shadow casters; dynamic shadow bounds/version enablers.
- glTF animation/skin/morph parsing and AssetContainer.animation_groups, synthetic animation rig fixture (8-bone, 6 morph targets, 3 clips), sample/golden generator executing pinned upstream easing/evaluate runtime.
- deformed GPU picker projection (basic/detailed, pose snapshots, rest-space barycentric + deformed face normal), compute_deformed_position_to_ref, skeleton+thin Unsupported guard.
- demo/07 four modes + screenshots, docs/divergences DIV-176–DIV-185, parity evidence/regeneration, PORTING/README/skill/PLAN/ARCHITECTURE updates.

Validation run: full `tools/ci.sh` passes on the staged S8 tree — moon fmt/check, JS tests (440), wasm-gc pure checks/tests (279), `tools/check_pure_layers.sh`, `tools/check_coverage.sh` 100% across every library package, animation/glTF/shader/shadow/picking/environment generated artifacts reproducible, parity/WebGPU surface gates, headless Chrome smoke, and demos 01–07 all modes (including deformed basic pick hit=true). README/AGENTS/PORTING/skill/spec/plan/architecture updated for S8; commit is local-only (no push).
