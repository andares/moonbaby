# 2026-12-30T03:47+08:00 — S2 父级补漏第三方审查：矩阵与 trait 核验通过，补齐关闭记录与索引

Third-party review of the approved parent-hierarchy round (commits c00aed4 through 9349a0d), checked against the spec and upstream @babylonjs/lite@1.48.0 source. Reviewed only this round's changes.

Findings fixed:
- Governance gap: the completed closure spec was absent from `specs/PLAN.md` and the spec index in `AGENTS.md`, and `.agents/memory/FINISHED.md` had no closed-work summary/evidence pointer for it. Added the closure spec to both indexes and added a dated FINISHED summary linking the spec and `2026-12-30_0335_s2-parent-hierarchy-and-review-residuals.md`. No production-code changes were needed for this finding.

Verified (no fix required):
- `IWorldMatrixProvider` / `IParentable` traits and `SceneNode : IWorldMatrixProvider + IParentable` are present in `.mbti`; all four node/light implementations plus ArcRotateCamera implement the required supertraits and dot-call methods. Cross-package black-box tests exercise concrete and trait-object calls.
- Camera parent matrix uses local look-at composed with parent world matrix and a parent-version snapshot; moving an ancestor propagates through nested camera → mesh chains without touching camera or mesh fields. `remove_from_scene` clears camera and child parent pointers.
- `create_engine_with` normalizes literal `SurfaceOptions` MSAA values to 1 or 4. Parity free-function filtering no longer matches `setParent` to `T::set_parent`; `DIV-073` is retired, `DIV-074`/`DIV-075`/`DIV-076` are registered and `docs/parity.md` reflects them.
- Full `tools/ci.sh` on commit b18e1b0: exit 0 (`== CI OK`). JS 161/161, pure-layer wasm-gc 130/130, all library packages 100% branch coverage, parity tool tests 8/8, WebGPU generator tests 9/9, real-Chrome smoke and demo pixel/CDP checks pass.
- Independent numerical cross-check against upstream `createSceneNode` and `createArcRotateCamera` (parent TRS + camera orbit) produced matching parent/camera/view matrices within f32 storage tolerance (~1e-7); no sign/order errors.

Remaining risks (not defects introduced by this round):
- `world_matrix_version` is computed lazily (as specified), so versions advance on read/recompute rather than immediately on every mutation; callers must not use it as an eager invalidation timestamp.
- Upstream `setParent(child, parent)` world-preserving reparent helper remains intentionally deferred; `node.set_parent` here is only the property setter. Cycles are not proactively rejected, matching the current design and upstream's non-guarded behavior.
- Actual browser demo checks cover rendering and drag, but not a nested parented-camera scene rendered on screen; the nested behavior is covered by unit tests and the independent matrix comparison, not by a new visual demo.
