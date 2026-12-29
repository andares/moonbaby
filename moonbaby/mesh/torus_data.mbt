// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): src/mesh/create-torus.ts.

///|
/// Create torus geometry matching upstream `createTorusData` exactly:
/// `(tessellation + 1)²` vertices and `(tessellation + 1)² × 6` indices
/// (including the wrapping seam quads).
pub fn create_torus_data(options? : TorusOptions) -> TorusData {
  let opts = match options {
    Some(o) => o
    None => TorusOptions::new()
  }
  let diameter = opts.diameter.unwrap_or(1.0)
  let thickness = opts.thickness.unwrap_or(0.5)
  let tessellation = Int32::max(1, opts.tessellation.unwrap_or(16))
  let r_major = diameter / 2.0
  let r_tube = thickness / 2.0
  let stride = tessellation + 1
  let vertex_count = stride * stride
  let index_count = stride * stride * 6
  let positions = FixedArray::make(vertex_count * 3, 0.0)
  let normals = FixedArray::make(vertex_count * 3, 0.0)
  let uvs = FixedArray::make(vertex_count * 2, 0.0)
  let indices = FixedArray::make(index_count, 0)
  let tess_d = tessellation.to_double()
  let two_pi = @cmath.PI * 2.0
  let mut vi = 0
  let mut ii = 0
  for i in 0..<=tessellation {
    let outer_angle = i.to_double() * two_pi / tess_d - @cmath.PI / 2.0
    let cos_outer = @cmath.cos(outer_angle)
    let sin_outer = @cmath.sin(outer_angle)
    for j in 0..<=tessellation {
      let inner_angle = j.to_double() * two_pi / tess_d + @cmath.PI
      let dx = @cmath.cos(inner_angle)
      let dy = @cmath.sin(inner_angle)
      let px = dx * r_tube
      positions[vi * 3] = (px + r_major) * cos_outer
      positions[vi * 3 + 1] = dy * r_tube
      positions[vi * 3 + 2] = -(px + r_major) * sin_outer
      normals[vi * 3] = dx * cos_outer
      normals[vi * 3 + 1] = dy
      normals[vi * 3 + 2] = -dx * sin_outer
      uvs[vi * 2] = i.to_double() / tess_d
      uvs[vi * 2 + 1] = 1.0 - j.to_double() / tess_d
      vi += 1
      let next_i = (i + 1) % stride
      let next_j = (j + 1) % stride
      indices[ii] = i * stride + j
      indices[ii + 1] = i * stride + next_j
      indices[ii + 2] = next_i * stride + j
      indices[ii + 3] = i * stride + next_j
      indices[ii + 4] = next_i * stride + next_j
      indices[ii + 5] = next_i * stride + j
      ii += 6
    }
  }
  { positions, normals, uvs, indices, vertex_count, index_count, }
}
