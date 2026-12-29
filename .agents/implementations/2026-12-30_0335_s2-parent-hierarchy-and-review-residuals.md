# 2026-12-30T03:35+08:00 — S2 补漏收口：IWorldMatrixProvider/IParentable 完整父级体系、相机层级与审查残留全部补齐

Implemented the approved v2 spec `specs/根据上面的测评提供完整解决的方案-还有哪些漏的全部要补上.md` ("S2 补漏收口：完整父级体系、相机层级与审查残留修复"), which also corrected the earlier review's wrong/incomplete judgments.

### Parent hierarchy contracts (matches upstream 1.48.0 `IWorldMatrixProvider | null`)

- Added `pub(open) trait IWorldMatrixProvider` (`world_matrix()` / `world_matrix_version()`) and `pub(open) trait IParentable` (`parent() -> &IWorldMatrixProvider?` / `set_parent(&IWorldMatrixProvider?)`) in `moonbaby/core` (upstream interface names kept verbatim so parity matches by name; `类型映射` differences registered as `DIV-074` and `DIV-075`).
- `SceneNode` now declares `: IWorldMatrixProvider + IParentable` and `pub extend &SceneNode` promotes all four inherited methods onto `&SceneNode` objects, so `.parent()` / `.set_parent(...)` / `.world_matrix()` / `.world_matrix_version()` dot syntax works unchanged on both concrete nodes and `&SceneNode` trait objects.
- `NodeState`, `TransformNode`, `Mesh`, `HemisphericLight` and `DirectionalLight` now store/expose `parent` as `&IWorldMatrixProvider?`. Existing concrete-struct `set_parent(Some(node))` callers needed no changes (`pub impl` + `pub extend` on each concrete type).
- `ArcRotateCamera` implements `IParentable` and `IWorldMatrixProvider` (not `SceneNode`, matching upstream interface inheritance). Added `parent`, `parent_version` and separate `local_matrix` storage: `world_matrix()` builds the local orbit look-at into `local_matrix` and composes `parent.world_matrix() * local_matrix` when parented, invalidating on local pose dirty, reparent, or `parent.world_matrix_version()` change, with a strictly monotonic `world_matrix_version`. `get_view_matrix` / `get_view_projection_matrix` / `get_camera_position` automatically reflect the composed world matrix.

### Scene parenting and MSAA residuals

- `add_to_scene` now assigns `child.set_parent(Some(entity_parent_provider))` for **every** entity kind including `Camera` (mirroring upstream `child.parent = entity`). `remove_from_scene` also clears a Camera's own `parent` (matching upstream `detachParent`).
- `DIV-073` closed and removed from `docs/divergences.md` (its ID retired, never reused). `FUTURE.md` deferred bullet removed.
- Fixed the prior review's incomplete MSAA fix: `create_engine_with` now normalizes `msaa_samples` (`== 1` -> `1`, all other values -> `4`, upstream `_buildSurface` rule) when constructing `SurfaceContext`, so `pub(all)` literal `SurfaceOptions::{ msaa_samples: 8, … }` construction can no longer bypass normalization and reach pipelines.
- Registered the prior review's unregistered `register_scene` disposed-scene guard in `docs/divergences.md` as `DIV-076`.

### Parity tool false candidate fix

- `tools/parity.mbtx`: extracted `record_public_fn` so `pub fn Type::method` symbols never enter top-level function `fns` candidates (they remain in `by_pkg_symbol` for explicit evidence/DIV validation). Upstream `setParent` (a world-preserving reparent *function*, intentionally out of scope and still deferred) no longer falsely matches `DirectionalLight::set_parent` (`unverified name match`). Note the distinction: `node.set_parent(...)` is the `parent` property setter, not `setParent()`; when `setParent` is implemented later it can be a top-level free function `set_parent` alongside the method (verified coexisting cleanly in MoonBit).

### Documentation & governance synced

`docs/divergences.md` (75 rows), `tools/parity-evidence.txt`, regenerated `docs/parity.md` (110 `ported`, 58 `partial`, 2094 `deferred`; `IWorldMatrixProvider` and `IParentable` now `partial` linking `DIV-074`/`DIV-075`; no `DIV-073` anywhere), `moonbaby/PORTING.md`, `skills/moonbaby/SKILL.md`, `moonbaby/README.mbt.md` and `README.zh-CN.md`, `specs/PLAN.md`, `AGENTS.md`, `.agents/memory/ARCHITECTURE.md` (D12–D15 properly placed under Decisions + measured MoonBit supertrait compile rules `E4015`/`E4018`/`E4056` and `.mbti` regeneration notes), `.agents/memory/FUTURE.md`, and spec status marked implemented and verified. Local commits made (no push).

## Evidence (commands run)

- Full `tools/ci.sh` on a clean committed tree: exit code 0 (`== CI OK`).
- `moon fmt --check` and `moon check --deny-warn --target js` — clean; `tools/check_pure_layers.sh` — OK; `.mbti` files of `core` free of JS types.
- `moon test --target js --deny-warn` — **161/161**; pure-layer wasm-gc tests — **130/130**.
- `tools/check_coverage.sh` — **100% branch coverage in all library packages** (`core` 1039/1039, `web` 167/167, `gpu/js` 1994/1994, `gpu/mock` 711/711, `gpu` 1171/1171, `math` 345/345, `mesh` 43/43, `material` 1/1, `moonkit/js` 2/2).
- Parity tool tests — **8/8** (new `record_public_fn` test); regenerated `docs/parity.md` reproducible (`git diff --exit-code` clean).
- `moon info --target js` refreshed and committed `pkg.generated.mbti` (clean afterwards): confirms `SceneNode : IWorldMatrixProvider + IParentable` and `parent()` typed `&IWorldMatrixProvider?` on every type.
- Headless Chrome in `tools/ci.sh`: `demo/00-smoke` `MOONBABY_SMOKE_OK 51,102,153,255`; `demo/01-clear` `check_demo: OK` (center `246,93,70,255` ≠ corner `51,51,77,255`; real CDP orbit drag changed frame hash).
- Spec manual checks executed via black-box tests: `nested carrier -> camera -> mesh chain propagates ancestor motion` verifies moving only the `TransformNode` carrier changes `camera`'s position and child mesh's `world_matrix()` to `carrier.world * camera_local * child_local` without touching camera/mesh fields; parented camera `get_view_matrix * world_matrix == identity`; camera-parented child mesh follows camera `alpha` changes and both detach `parent` on `remove_from_scene`.
