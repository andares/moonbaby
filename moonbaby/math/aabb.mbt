// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): src/math/compute-aabb.ts.

///|
/// Compute an AABB by folding XYZ min/max over a flat `(x, y, z)` buffer.
/// When `world` is provided each position is transformed by it (column-major:
/// `m[col * 4 + row]`) before being folded. Empty input returns
/// `((+Inf, +Inf, +Inf), (-Inf, -Inf, -Inf))`.
pub fn compute_aabb(positions : FixedArray[Double], world? : Mat4) -> Aabb {
  let mut min_x = @double.infinity
  let mut min_y = @double.infinity
  let mut min_z = @double.infinity
  let mut max_x = @double.neg_infinity
  let mut max_y = @double.neg_infinity
  let mut max_z = @double.neg_infinity
  let length = positions.length()
  match world {
    Some(world) => {
      let m0 = world[0]
      let m1 = world[1]
      let m2 = world[2]
      let m4 = world[4]
      let m5 = world[5]
      let m6 = world[6]
      let m8 = world[8]
      let m9 = world[9]
      let m10 = world[10]
      let m12 = world[12]
      let m13 = world[13]
      let m14 = world[14]
      let mut i = 0
      while i + 2 < length {
        let lx = positions[i]
        let ly = positions[i + 1]
        let lz = positions[i + 2]
        let x = m0 * lx + m4 * ly + m8 * lz + m12
        let y = m1 * lx + m5 * ly + m9 * lz + m13
        let z = m2 * lx + m6 * ly + m10 * lz + m14
        if x < min_x {
          min_x = x
        }
        if x > max_x {
          max_x = x
        }
        if y < min_y {
          min_y = y
        }
        if y > max_y {
          max_y = y
        }
        if z < min_z {
          min_z = z
        }
        if z > max_z {
          max_z = z
        }
        i += 3
      }
    }
    None => {
      let mut i = 0
      while i + 2 < length {
        let x = positions[i]
        let y = positions[i + 1]
        let z = positions[i + 2]
        if x < min_x {
          min_x = x
        }
        if x > max_x {
          max_x = x
        }
        if y < min_y {
          min_y = y
        }
        if y > max_y {
          max_y = y
        }
        if z < min_z {
          min_z = z
        }
        if z > max_z {
          max_z = z
        }
        i += 3
      }
    }
  }
  ((min_x, min_y, min_z), (max_x, max_y, max_z))
}
