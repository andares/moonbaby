# demo/07-animated-gltf

S8 animated glTF showcase.

- default: synthetic 8-bone skinned cube, 6 morph targets and TRS-animated node with three clips.
- `?mode=blend`: weight/crossfade controls through the animation manager.
- `?mode=property`: built-in node/material and custom MoonBit property targets, curve editing and frame interpolation cancel.
- `?mode=pick`: deformed GPU picker and `compute_deformed_position_to_ref`.

All assets are local (`/assets/gltf/animation/animation-rig.glb`, local HDR). Use `tools/check_demo.sh 07-animated-gltf` for headless verification.
