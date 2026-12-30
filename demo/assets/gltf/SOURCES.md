# glTF test & demo asset sources

## Generated synthetic fixtures
`core-triangle.glb`, `interleaved-quad.glb`, `sparse-triangle.glb`, `instancing.glb`,
`texture-transform.glb`, `basisu.glb`, `external.gltf`, `external0.bin`,
`external1.bin` and `external.png` are generated deterministically offline by
`tools/gen_gltf_fixtures.mjs`. `basisu.glb` embeds the S5 UASTC fixture bytes.

## BoomBox.glb
- Source: https://github.com/KhronosGroup/glTF-Sample-Assets/tree/6927e3f720516e33929f0361d564a2c075f4b3d2/Models/BoomBox
- License: CC0 1.0 Universal (https://github.com/KhronosGroup/glTF-Sample-Assets/blob/6927e3f720516e33929f0361d564a2c075f4b3d2/Models/BoomBox/LICENSE.md)
- Size: 10614184 bytes
- SHA-256: `f8b918445ebdd006768232205a62f5182d2208ca57f84c6ccc084943c0bc8f15`
- Fetched by `tools/fetch_demo_assets.sh`; runtime/CI never accesses the network.
