# glTF test & demo asset sources

## Generated synthetic fixtures

Every file listed below (and this `SOURCES.md`) is generated deterministically and offline by
`tools/gen_gltf_fixtures.mjs`; the generator never modifies `boombox.glb` or `LICENSE.boombox.md`.
The same fixtures are embedded as MoonBit `Bytes` constants in
`moonbaby/gltf/generated_gltf_fixtures.mbt`. `texture.webp` is a lossless VP8L WebP encoded once
offline (Pillow/libwebp) and embedded as constant bytes; `orm-composite-ktx2.glb` embeds two
uncompressed RGBA8 KTX2 containers verified with the pinned `demo/assets/ktx2-decoder/babylon.ktx2Decoder.js`.

- `core-triangle.glb` — minimal indexed triangle with PBR factors.
- `interleaved-quad.glb` — interleaved vertex buffer quad.
- `sparse-triangle.glb` — sparse accessor position overrides.
- `instancing.glb` — `EXT_mesh_gpu_instancing` 3x3 cube translations.
- `texture-transform.glb` — `KHR_texture_transform` on baseColor + UV2 occlusion.
- `basisu.glb` — embeds S5 UASTC KTX2 bytes (`demo/assets/environment/ktx2/color-uastc.ktx2`).
- `orm-composite.glb` — PNG metallic-roughness + occlusion ORM composite pair.
- `orm-composite-ktx2.glb` — KTX2 (`KHR_texture_basisu`) ORM composite pair; two distinct uncompressed RGBA8 KTX2 containers verified against pinned `babylon.ktx2Decoder.js`.
- `external.gltf` — external `.gltf` JSON referencing `external0.bin`, `external1.bin` and `external.png`.
- `external0.bin` — first external vertex buffer.
- `external1.bin` — second external index buffer.
- `external.png` — external baseColor PNG texture.
- `texture.webp` — 4x4 lossless WebP (VP8L) quadrant pattern.
- `webp.glb` — `EXT_texture_webp` baseColor texture (WebP image 0 + PNG fallback image 1).
- `emissive-strength.glb` — `emissiveTexture` + `emissiveFactor` + `KHR_materials_emissive_strength` (strength 3.5).
- `unlit.glb` — `KHR_materials_unlit` with `baseColorFactor`.
- `punctual-lights.glb` — `KHR_lights_punctual` point/directional/spot lights under a parent node with `KHR_lights_punctual` light references.
- `node-visibility.glb` — parent `KHR_node_visibility` `visible:false` with inheriting child mesh plus visible sibling mesh.
- `texture-transform-uv2.glb` — `KHR_texture_transform` `texCoord` override to UV1 on baseColor plus UV1 occlusion transform.
- `normal-scale.glb` — `normalTexture.scale` 0.35 without UV transform/UV2/vertex color (S6 spec normal scale path).
- `interleaved-attributes.glb` — all six float32 vertex attributes (position/normal/tangent/UV0/UV1/VEC4 color) in one 72-byte-stride bufferView shared by two glTF nodes.
- `bad-light.glb` — intentional error fixture: valid mesh/material before an invalid punctual light `type:"area"` (rollback test).
- `animation/animation-rig.glb` — S8 synthetic rig: 2-joint 8-influence skinned cube, 6-target morph cube and TRS-animated node with three clips.
- `animation/skin4-normalized.glb` — S8 independent 4-joint skin (u16 JOINTS_0, normalized u8 WEIGHTS_0, no JOINTS_1, default identity IBM) + 3 morph targets + CUBICSPLINE/non-zero-time-domain clips.
- `animation/skin8-interleaved.glb` — S8 independent 8-joint skin with POSITION/NORMAL/JOINTS_0/JOINTS_1 and normalized u16 WEIGHTS_0/1 interleaved in one 48-byte-stride bufferView + non-identity IBM.
- `animation/anim-error-rotation-arity.glb` — S8 intentional animation error fixture: rotation channel output is VEC3 instead of VEC4 (loader rollback).
- `animation/anim-error-cubic-layout.glb` — S8 intentional animation error fixture: CUBICSPLINE output length misses tangent triplets (loader rollback).
- `animation/anim-error-nonmonotonic-input.glb` — S8 intentional animation error fixture: sampler input times [0, 1, 0.5] not monotonic (loader rollback).
- `animation/anim-error-weights-arity.glb` — S8 intentional animation error fixture: morph weights channel output is VEC3 instead of SCALAR (loader rollback).
- `SOURCES.md` — this provenance manifest.

## BoomBox model (fetched, not generated)
- Files: `boombox.glb` and `LICENSE.boombox.md` (local license file copied from upstream `Models/BoomBox/LICENSE.md`).
- Source: https://github.com/KhronosGroup/glTF-Sample-Assets/tree/6927e3f720516e33929f0361d564a2c075f4b3d2/Models/BoomBox
- License: CC0 1.0 Universal (`LICENSE.boombox.md`; https://github.com/KhronosGroup/glTF-Sample-Assets/blob/6927e3f720516e33929f0361d564a2c075f4b3d2/Models/BoomBox/LICENSE.md)
- Size: 10614184 bytes
- SHA-256: `f8b918445ebdd006768232205a62f5182d2208ca57f84c6ccc084943c0bc8f15`
- Fetched by `tools/fetch_demo_assets.sh`; runtime/CI never accesses the network.
