// Shared CPU deformation helper (S8): morph position deltas followed by skinning.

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
  if vertex_index * 3 + 2 >= base_positions.length() {
    return false
  }
  let mut x = base_positions[vertex_index * 3]
  let mut y = base_positions[vertex_index * 3 + 1]
  let mut z = base_positions[vertex_index * 3 + 2]
  match mesh.morph_targets {
    Some(morph) => {
      let count = morph.targets.length().min(morph.weights.length())
      for t = 0; t < count; t = t + 1 {
        let target = morph.targets[t]
        let offset = vertex_index * 3
        if offset + 2 < target.positions.length() {
          let w = morph.weights[t]
          x = x + w * target.positions[offset]
          y = y + w * target.positions[offset + 1]
          z = z + w * target.positions[offset + 2]
        }
      }
    }
    None => ()
  }
  match mesh.skeleton {
    Some(skeleton) => {
      let mut ox = 0.0
      let mut oy = 0.0
      let mut oz = 0.0
      for i = 0; i < 4; i = i + 1 {
        let idx = vertex_index * 4 + i
        if idx < skeleton.joints.length() && idx < skeleton.weights.length() {
          let joint = skeleton.joints[idx]
          if joint >= 0 && joint < skeleton.bone_count {
            let base = joint * 16
            if base + 16 <= skeleton.bone_matrices.length() {
              let m = skeleton.bone_matrices
              let w = skeleton.weights[idx]
              ox = ox +
                w *
                (m[base] * x + m[base + 4] * y + m[base + 8] * z + m[base + 12])
              oy = oy +
                w *
                (
                  m[base + 1] * x +
                  m[base + 5] * y +
                  m[base + 9] * z +
                  m[base + 13]
                )
              oz = oz +
                w *
                (
                  m[base + 2] * x +
                  m[base + 6] * y +
                  m[base + 10] * z +
                  m[base + 14]
                )
            }
          }
        }
      }
      match (skeleton.joints1, skeleton.weights1) {
        (Some(joints1), Some(weights1)) =>
          for i = 0; i < 4; i = i + 1 {
            let idx = vertex_index * 4 + i
            if idx < joints1.length() && idx < weights1.length() {
              let joint = joints1[idx]
              if joint >= 0 && joint < skeleton.bone_count {
                let base = joint * 16
                if base + 16 <= skeleton.bone_matrices.length() {
                  let m = skeleton.bone_matrices
                  let w = weights1[idx]
                  ox = ox +
                    w *
                    (
                      m[base] * x +
                      m[base + 4] * y +
                      m[base + 8] * z +
                      m[base + 12]
                    )
                  oy = oy +
                    w *
                    (
                      m[base + 1] * x +
                      m[base + 5] * y +
                      m[base + 9] * z +
                      m[base + 13]
                    )
                  oz = oz +
                    w *
                    (
                      m[base + 2] * x +
                      m[base + 6] * y +
                      m[base + 10] * z +
                      m[base + 14]
                    )
                }
              }
            }
          }
        _ => ()
      }
      x = ox
      y = oy
      z = oz
    }
    None => ()
  }
  out[0] = x
  out[1] = y
  out[2] = z
  true
}
