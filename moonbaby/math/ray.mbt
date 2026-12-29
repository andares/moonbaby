// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): src/picking/ray.ts.

///|
fn unproject_point(
  inv_vp : Mat4,
  ndc_x : Double,
  ndc_y : Double,
  depth : Double,
) -> Vec3Tuple {
  let x = inv_vp[0] * ndc_x + inv_vp[4] * ndc_y + inv_vp[8] * depth + inv_vp[12]
  let y = inv_vp[1] * ndc_x + inv_vp[5] * ndc_y + inv_vp[9] * depth + inv_vp[13]
  let z = inv_vp[2] * ndc_x +
    inv_vp[6] * ndc_y +
    inv_vp[10] * depth +
    inv_vp[14]
  let inv_w = 1.0 /
    (inv_vp[3] * ndc_x + inv_vp[7] * ndc_y + inv_vp[11] * depth + inv_vp[15])
  (x * inv_w, y * inv_w, z * inv_w)
}

///|
/// Create a picking ray from screen coordinates (left-handed, reverse-Z
/// 0-to-1 depth). Returns `None` when the view-projection matrix is singular
/// or the unprojected ray is degenerate.
pub fn create_picking_ray(
  x : Double,
  y : Double,
  vp_matrix : Mat4,
  width : Double,
  height : Double,
) -> Ray? {
  match invert_mat4(vp_matrix) {
    None => None
    Some(inv_vp) => {
      let ndc_x = 2.0 * x / width - 1.0
      let ndc_y = 1.0 - 2.0 * y / height
      let near = unproject_point(inv_vp, ndc_x, ndc_y, 1.0)
      let far = unproject_point(inv_vp, ndc_x, ndc_y, 0.0)
      let dx = far.0 - near.0
      let dy = far.1 - near.1
      let dz = far.2 - near.2
      let len = (dx * dx + dy * dy + dz * dz).sqrt()
      if len < 1.0e-10 {
        None
      } else {
        let inv_len = 1.0 / len
        Some({
          origin: near,
          direction: (dx * inv_len, dy * inv_len, dz * inv_len),
          length: len,
        })
      }
    }
  }
}
