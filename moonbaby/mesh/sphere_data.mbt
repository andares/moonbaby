// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): src/mesh/create-sphere.ts

///|
/// Generate UV sphere geometry matching Babylon's CreateSphere exactly:
/// `totalZ = 2 + segments` rows and `totalY = 2 * totalZ` columns, so the
/// default 32 segments produce 35 × 69 = 2415 vertices.
pub fn create_sphere_data(options? : SphereOptions) -> SphereMeshData {
  let opts = match options {
    Some(o) => o
    None => SphereOptions::new()
  }
  let segments = Int32::max(3, opts.segments.unwrap_or(32))
  let base_diameter = opts.diameter.unwrap_or(1.0)
  let rx = opts.diameter_x.unwrap_or(base_diameter) / 2.0
  let ry = opts.diameter_y.unwrap_or(base_diameter) / 2.0
  let rz = opts.diameter_z.unwrap_or(base_diameter) / 2.0
  let total_z = 2 + segments
  let total_y = 2 * total_z
  let total_vertices = (total_z + 1) * (total_y + 1)
  let total_indices = total_z * total_y * 6
  let positions = FixedArray::make(total_vertices * 3, 0.0)
  let normals = FixedArray::make(total_vertices * 3, 0.0)
  let uvs = FixedArray::make(total_vertices * 2, 0.0)
  let indices = FixedArray::make(total_indices, 0)
  let mut v_idx = 0
  for z_step in 0..<(total_z + 1) {
    let normalized_z = z_step.to_double() / total_z.to_double()
    let angle_z = normalized_z * @cmath.PI
    for y_step in 0..<(total_y + 1) {
      let normalized_y = y_step.to_double() / total_y.to_double()
      let angle_y = normalized_y * @cmath.PI * 2.0
      let nx = @cmath.sin(angle_z) * @cmath.cos(angle_y)
      let ny = @cmath.cos(angle_z)
      let nz = -(@cmath.sin(angle_z) * @cmath.sin(angle_y))
      positions[v_idx * 3] = rx * nx
      positions[v_idx * 3 + 1] = ry * ny
      positions[v_idx * 3 + 2] = rz * nz
      normals[v_idx * 3] = nx
      normals[v_idx * 3 + 1] = ny
      normals[v_idx * 3 + 2] = nz
      uvs[v_idx * 2] = normalized_y
      uvs[v_idx * 2 + 1] = normalized_z
      v_idx += 1
    }
  }
  let mut i_idx = 0
  for z_step in 0..<total_z {
    for y_step in 0..<total_y {
      let a = z_step * (total_y + 1) + y_step
      let b = a + total_y + 1
      indices[i_idx] = a
      indices[i_idx + 1] = a + 1
      indices[i_idx + 2] = b
      indices[i_idx + 3] = b
      indices[i_idx + 4] = a + 1
      indices[i_idx + 5] = b + 1
      i_idx += 6
    }
  }
  {
    positions,
    normals,
    uvs,
    indices,
    vertex_count: total_vertices,
    index_count: total_indices,
  }
}
