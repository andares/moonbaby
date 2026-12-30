# 2026-12-30T22:39+08:00 — S6 review: true interleave no longer eagerly de-strides CPU attributes

Follow-up to the third-party review's remaining performance requirement. `extract_primitive` now resolves accessor metadata/counts without materializing values whenever a genuine raw interleave source exists. POSITION/NORMAL/UV/TANGENT/UV2/VEC4 color all stay as raw bufferView sources with empty CPU arrays; tight fallbacks and generated smooth normals still materialize only the data they need. `create_mesh_geometry` derives vertex count from the interleaved layout and scans object-local AABB directly from raw strided float32 POSITION bytes, so camera/bounds behavior is preserved without a positions copy.

Added regression coverage for empty CPU arrays on all six interleaved attributes, AABB extraction from raw strided bytes using accessor `vertex_count` (not `bufferView.byteLength/stride`, including trailing-data cases), generated-normal fallback when NORMAL is absent, zero-ref pool replacement, zero-sized optional attributes and independent UV0/UV2 occlusion binding paths.

Verification: full `tools/ci.sh` passed (`== CI OK`) with 353 JS tests, 289 wasm-gc pure tests, 100% branch coverage (core 2529/2529, gltf 1597/1597), all generators/goldens/parity/assets, and all Chrome demos including all 18 demo05 cases. Commits `dcfed7d` and `ffaf9f8`; no push.
