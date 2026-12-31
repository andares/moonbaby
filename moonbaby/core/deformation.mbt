// Shared CPU deformation helper (S8): morph position deltas followed by skinning.
// Mirrors upstream picking/deformation-math.ts + deformed-vertex.ts Float32Array
// scratch write points: morph sum in Double -> one f32 round into scratch, then
// per-bone transform in Double -> weighted sum in Double -> one f32 round.

///|
/// Shared morph-then-skin computation from explicit base positions and optional
/// snapshot overrides (bridge used by core helper and GPU picker snapshots).
pub fn compute_deformed_parts_to_ref(
  base_positions : FixedArray[Double],
  vertex_index : Int32,
  morph : MorphTargetData?,
  morph_weights_override : FixedArray[Double]?,
  skeleton : SkeletonData?,
  bone_override : FixedArray[Double]?,
  out : FixedArray[Double],
) -> Bool {
  if vertex_index < 0 || out.length() < 3 {
    return false
  }
  let off = vertex_index * 3
  if off < 0 || off + 2 >= base_positions.length() {
    return false
  }
  let mut x = base_positions[off]
  let mut y = base_positions[off + 1]
  let mut z = base_positions[off + 2]
  match morph {
    Some(m) => {
      let active = match morph_weights_override {
        Some(w) => w
        None => m.weights
      }
      let target_count = m.count.min(m.targets.length())
      for t in 0..<target_count {
        let w = if t < active.length() { active[t] } else { 0.0 }
        if w == 0.0 {
          continue
        }
        let positions = m.targets[t].positions
        if off + 2 < positions.length() {
          x = x + positions[off] * w
          y = y + positions[off + 1] * w
          z = z + positions[off + 2] * w
        }
      }
      // Float32Array scratch write after addMorphDelta.
      x = animation_f32(x)
      y = animation_f32(y)
      z = animation_f32(z)
    }
    None => ()
  }
  match skeleton {
    Some(sk) => {
      let bones = match bone_override {
        Some(b) => b
        None => sk.bone_matrices
      }
      let mut rx = 0.0
      let mut ry = 0.0
      let mut rz = 0.0
      for set in 0..<2 {
        let (joints, weights) = if set == 0 {
          (Some(sk.joints), Some(sk.weights))
        } else {
          (sk.joints1, sk.weights1)
        }
        match (joints, weights) {
          (Some(js), Some(ws)) =>
            for i in 0..<4 {
              let idx = vertex_index * 4 + i
              let w = if idx < ws.length() { ws[idx] } else { 0.0 }
              if w != 0.0 {
                let joint = if idx < js.length() { js[idx] } else { 0 }
                let o = joint * 16
                if joint >= 0 && o + 15 < bones.length() {
                  let tx = bones[o] * x +
                    bones[o + 4] * y +
                    bones[o + 8] * z +
                    bones[o + 12]
                  let ty = bones[o + 1] * x +
                    bones[o + 5] * y +
                    bones[o + 9] * z +
                    bones[o + 13]
                  let tz = bones[o + 2] * x +
                    bones[o + 6] * y +
                    bones[o + 10] * z +
                    bones[o + 14]
                  rx = rx + tx * w
                  ry = ry + ty * w
                  rz = rz + tz * w
                }
              }
            }
          _ => ()
        }
      }
      // Float32Array scratch write after skinVertexToRef.
      x = animation_f32(rx)
      y = animation_f32(ry)
      z = animation_f32(rz)
    }
    None => ()
  }
  out[0] = x
  out[1] = y
  out[2] = z
  true
}

///|
/// Computes one vertex's mesh-local deformed position (morph then 4/8-bone
/// skinning) into `out[0..2]` without scanning other vertices.
pub fn compute_deformed_position_to_ref(
  mesh : Mesh,
  vertex_index : Int32,
  out : FixedArray[Double],
) -> Bool {
  if vertex_index < 0 || out.length() < 3 {
    return false
  }
  let base_positions = match mesh.cpu_positions() {
    Some(p) => p
    None => return false
  }
  compute_deformed_parts_to_ref(
    base_positions,
    vertex_index,
    mesh.morph_targets,
    None,
    mesh.skeleton,
    None,
    out,
  )
}
