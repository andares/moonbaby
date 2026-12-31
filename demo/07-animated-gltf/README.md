# demo/07-animated-gltf

S8 animated glTF showcase, with a synthetic two-joint / eight-influence skinned cube, six morph targets and three clips.

- **default**: only `MoveRight` starts automatically; use the clip buttons for the other clips and **Seek 30 & pause** for a deterministic pose.
- **`?mode=blend`**: weight slider, timed crossfade, `Bone1` mask and additive `BoneMove` at reference frame 0. Morph-weight blending is intentionally not advertised or used.
- **`?mode=property`**: node, camera, light, Standard material and custom MoonBit targets; property fade, curve editing, natural frame-interpolation completion and cancellation.
- **`?mode=pick`**: deformed GPU picking, morph × thin instances, real ignore filtering, `compute_deformed_position_to_ref`, and disposed-picker late-callback checks. `detailed=` in the HUD reflects the actual `primitive-index` capability (SwiftShader commonly reports `false`).

`?seek=0|15|30|60` seeks and pauses every group at that frame; `?freeze=1` pauses at the current time. These entries are intended for reproducible captures, not wall-clock assertions.

All assets are local (`/assets/gltf/animation/animation-rig.glb`, local HDR). VAT, `KHR_animation_pointer`, manual bone-control handles and glTF morph-weight weighted/additive mixing are outside S8. Live skeleton × thin instances is rejected; the thin example uses morph only.

Use `tools/check_demo.sh 07-animated-gltf` for headless verification.
