# 2026-12-31T03:06+08:00 — S7 third-party review correctness and lifecycle fixes

Third-party review follow-up for S7 commit 1ab5e29.

Confirmed and fixed within the S7 scope:
- Shadow correctness: empty caster sets now clear dirty maps; duplicate casters are deduplicated; clearing a material drops the old caster; Standard UV-transform casters include their required fragment; light world-matrix and terminal material UBO versions invalidate static maps; fractional ESM blur texel deltas match upstream; PCF/omni samplers are released and ESM blur_v is destroyed exactly once; caster replacement queues old resources after replacements are built.
- Lifecycle/topology: explicit task removal persists across automatic scene mirroring until explicitly re-added; generator-only topology changes apply on re-register; task/scene dispose routes owned GPU resources through retirement; retirement waits can reclaim batches whose original fence failed, batch identity prevents double execution, and synchronous drain reaches a fixed point.
- Picking: each execution snapshots detailed mode and camera origin; late scene/engine disposal rejects completion; zero-size bound canvases return empty; pipeline layouts are released; degenerate/invalid triangles cannot produce fabricated normal/UV interpolation.
- Demo/verification: canvas clicks use CSS coordinates (including off-centre thin hit and empty miss), picking HUD handles missing data and includes bu/bv, Standard soft transparency and UV-transform caster paths are exercised, point mode reports six passes, and check_demo now reads/asserts lit and soft samples instead of comparing against undefined. Stale divergence rows for S7 mesh/light/scene/task models were corrected.

Evidence: full tools/ci.sh passes; 411 JS tests (including added regressions), 341 wasm-gc pure tests, 100% branch coverage for every library package, generator/parity/signature gates, smoke and all demo 01-06 Chrome cases. The enhanced demo06 check verifies actual shadow/lit/soft pixel changes and actual canvas thin/miss clicks.

Remaining review findings are intentionally not hidden by this record: readiness still reports before real caster preparation and lacks a production failure transition; detailed CPU view/source snapshot validation and hit-time-only interleaved de-stride are incomplete; scene-dispose callback failure isolation and camera viewport picking need separate closure; this host cannot exercise real primitive-index detailed picking because SwiftShader lacks the feature.
