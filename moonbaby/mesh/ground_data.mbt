// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): src/mesh/create-ground.ts
// (`createFlatGroundData`).

///|
/// Create flat ground geometry matching Babylon's ground builder: a
/// `subdivisions` × `subdivisions` grid in the XZ plane with +Y normals,
/// Babylon UV convention (top-left `(0,1)`), optional `uvScale` tiling and
/// upstream's triangle winding.
pub fn create_ground_data(options? : GroundOptions) -> GroundData {
  let opts = match options {
    Some(o) => o
    None => GroundOptions::new()
  }
  let width = opts.width.unwrap_or(1.0)
  let height = opts.height.unwrap_or(1.0)
  let subdivisions = Int32::max(1, opts.subdivisions.unwrap_or(1))
  let cols = subdivisions + 1
  let vertex_count = cols * cols
  let index_count = subdivisions * subdivisions * 6
  let positions = FixedArray::make(vertex_count * 3, 0.0)
  let normals = FixedArray::make(vertex_count * 3, 0.0)
  let uvs = FixedArray::make(vertex_count * 2, 0.0)
  let indices = FixedArray::make(index_count, 0)
  let sub_d = subdivisions.to_double()
  let mut vi = 0
  for row in 0..<cols {
    for col in 0..<cols {
      let x = -width / 2.0 + col.to_double() / sub_d * width
      let z = -height / 2.0 + (1.0 - row.to_double() / sub_d) * height
      positions[vi * 3] = x
      positions[vi * 3 + 1] = 0.0
      positions[vi * 3 + 2] = z
      normals[vi * 3] = 0.0
      normals[vi * 3 + 1] = 1.0
      normals[vi * 3 + 2] = 0.0
      uvs[vi * 2] = col.to_double() / sub_d
      uvs[vi * 2 + 1] = 1.0 - row.to_double() / sub_d
      vi += 1
    }
  }
  let (u_scale, v_scale) = match opts.uv_scale {
    Some(scale) => scale
    None => (1.0, 1.0)
  }
  if u_scale != 1.0 || v_scale != 1.0 {
    for i in 0..<vertex_count {
      uvs[i * 2] = uvs[i * 2] * u_scale
      uvs[i * 2 + 1] = uvs[i * 2 + 1] * v_scale
    }
  }
  let mut ii = 0
  for row in 0..<subdivisions {
    for col in 0..<subdivisions {
      let top_left = row * cols + col
      let top_right = top_left + 1
      let bottom_left = (row + 1) * cols + col
      let bottom_right = bottom_left + 1
      indices[ii] = bottom_right
      indices[ii + 1] = top_right
      indices[ii + 2] = top_left
      indices[ii + 3] = bottom_left
      indices[ii + 4] = bottom_right
      indices[ii + 5] = top_left
      ii += 6
    }
  }
  { positions, normals, uvs, indices, vertex_count, index_count, }
}
