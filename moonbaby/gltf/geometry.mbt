// glTF primitive extraction: attributes, indices, normals and bounds.

///|
pub(all) struct GltfPrimitiveData {
  node_index : Int32
  mesh_index : Int32
  primitive_index : Int32
  positions : FixedArray[Double]
  normals : FixedArray[Double]
  tangents : FixedArray[Double]?
  uvs : FixedArray[Double]
  uvs2 : FixedArray[Double]?
  colors : FixedArray[Double]?
  indices : FixedArray[Int32]
  index_format : Int32 // 0 = uint16, 1 = uint32
  vertex_count : Int32
  index_count : Int32
  flat_normal : Bool
  topology : Int32 // 0 triangle-list, 1 point-list, 2 line-list, 3 line-strip, 4 triangle-strip
  material_index : Int32? // None => default material
  world_matrix : @math.Mat4
  interleave_position : GltfInterleaveSource?
  interleave_normal : GltfInterleaveSource?
  interleave_uv : GltfInterleaveSource?
  interleave_tangent : GltfInterleaveSource?
  interleave_uv2 : GltfInterleaveSource?
  interleave_color : GltfInterleaveSource?
}

///|
fn accessor_type_name(meta : Map[String, Json]) -> String raise GltfError {
  match field_str_opt(meta, "type") {
    Some(t) => t
    None => raise gltf_fail("glTF: accessor missing type")
  }
}

///|
fn expect_components(
  meta : Map[String, Json],
  expected : Int32,
  what : String,
) -> Unit raise GltfError {
  let actual = gltf_accessor_components(accessor_type_name(meta))
  if actual != expected {
    raise gltf_fail(
      "glTF: " +
      what +
      " expected " +
      expected.to_string() +
      " components, got " +
      actual.to_string(),
    )
  }
}

///|
fn accessor_values_checked(
  doc : GltfDocument,
  index : Int32,
  expected_components : Int32,
  expected_float : Bool,
) -> AccessorValues raise GltfError {
  let meta = accessor_meta(doc, index)
  expect_components(meta, expected_components, "accessor")
  let vals = resolve_accessor(doc, index)
  if expected_float && vals.component_type != 5126 {
    raise GltfError::Unsupported(
      "glTF: KHR_mesh_quantization-style non-float attributes are not supported",
    )
  }
  vals
}

///|
fn normalize_uv_values(vals : AccessorValues) -> FixedArray[Double] {
  let out = FixedArray::make(vals.count * 2, 0.0)
  let inv = if vals.component_type == 5123 {
    1.0 / 65535.0
  } else if vals.component_type == 5121 {
    1.0 / 255.0
  } else {
    1.0
  }
  for v in 0..<vals.count {
    out[v * 2] = vals.values[v * 2] * inv
    out[v * 2 + 1] = vals.values[v * 2 + 1] * inv
  }
  out
}

///|
fn normalize_color_values(
  vals : AccessorValues,
) -> FixedArray[Double] raise GltfError {
  if vals.components != 3 && vals.components != 4 {
    raise gltf_fail("glTF: COLOR_0 must be VEC3 or VEC4")
  }
  let out = FixedArray::make(vals.count * 4, 0.0)
  let unsigned_scale = if vals.component_type == 5121 {
    1.0 / 255.0
  } else if vals.component_type == 5123 {
    1.0 / 65535.0
  } else {
    1.0
  }
  let signed_scale = if vals.component_type == 5120 {
    1.0 / 127.0
  } else if vals.component_type == 5122 {
    1.0 / 32767.0
  } else {
    unsigned_scale
  }
  for v in 0..<vals.count {
    for c in 0..<3 {
      let raw = vals.values[v * vals.components + c]
      let scaled = if vals.component_type == 5120 || vals.component_type == 5122 {
        let x = raw * signed_scale
        if x < -1.0 {
          -1.0
        } else if x > 1.0 {
          1.0
        } else {
          x
        }
      } else {
        raw * unsigned_scale
      }
      out[v * 4 + c] = scaled
    }
    if vals.components == 4 {
      let raw = vals.values[v * 4 + 3]
      out[v * 4 + 3] = if vals.component_type == 5120 ||
        vals.component_type == 5122 {
        let x = raw * signed_scale
        if x < -1.0 {
          -1.0
        } else if x > 1.0 {
          1.0
        } else {
          x
        }
      } else {
        raw * unsigned_scale
      }
    } else {
      out[v * 4 + 3] = 1.0
    }
  }
  out
}

///|
fn sequential_indices(count : Int32) -> (FixedArray[Int32], Int32) {
  let out = FixedArray::makei(count, fn(i) { i })
  let format = if count > 65535 { 1 } else { 0 }
  (out, format)
}

///|
fn read_indices(
  doc : GltfDocument,
  primitive : Map[String, Json],
  vertex_count : Int32,
) -> (FixedArray[Int32], Int32) raise GltfError {
  match field_index_opt(primitive, "indices") {
    None => sequential_indices(vertex_count)
    Some(index) => {
      let vals = accessor_values_checked(doc, index, 1, false)
      if vals.component_type != 5121 &&
        vals.component_type != 5123 &&
        vals.component_type != 5125 {
        raise gltf_fail(
          "glTF: indices must use an unsigned integer component type",
        )
      }
      let out = FixedArray::make(vals.count, 0)
      for i in 0..<vals.count {
        let idx = vals.values[i]
        if idx < 0.0 || idx >= vertex_count.to_double() {
          raise gltf_fail("glTF: index out of range")
        }
        out[i] = idx.to_int()
      }
      let format = if vals.component_type == 5125 { 1 } else { 0 }
      (out, format)
    }
  }
}

///|
/// Area-weighted smooth normals matching upstream `computeSmoothNormals`.
pub fn compute_smooth_normals(
  positions : FixedArray[Double],
  indices : FixedArray[Int32],
  vertex_count : Int32,
) -> FixedArray[Double] {
  let normals = FixedArray::make(vertex_count * 3, 0.0)
  let indexed = indices.length() > 0
  let tri_count = if indexed { indices.length() / 3 } else { vertex_count / 3 }
  for f in 0..<tri_count {
    let ia = if indexed { indices[f * 3] } else { f * 3 }
    let ib = if indexed { indices[f * 3 + 1] } else { f * 3 + 1 }
    let ic = if indexed { indices[f * 3 + 2] } else { f * 3 + 2 }
    let ax = positions[ia * 3]
    let ay = positions[ia * 3 + 1]
    let az = positions[ia * 3 + 2]
    let bx = positions[ib * 3]
    let by = positions[ib * 3 + 1]
    let bz = positions[ib * 3 + 2]
    let cx = positions[ic * 3]
    let cy = positions[ic * 3 + 1]
    let cz = positions[ic * 3 + 2]
    let e1x = bx - ax
    let e1y = by - ay
    let e1z = bz - az
    let e2x = cx - ax
    let e2y = cy - ay
    let e2z = cz - az
    let nx = e1y * e2z - e1z * e2y
    let ny = e1z * e2x - e1x * e2z
    let nz = e1x * e2y - e1y * e2x
    normals[ia * 3] += nx
    normals[ia * 3 + 1] += ny
    normals[ia * 3 + 2] += nz
    normals[ib * 3] += nx
    normals[ib * 3 + 1] += ny
    normals[ib * 3 + 2] += nz
    normals[ic * 3] += nx
    normals[ic * 3 + 1] += ny
    normals[ic * 3 + 2] += nz
  }
  for i in 0..<vertex_count {
    let x = normals[i * 3]
    let y = normals[i * 3 + 1]
    let z = normals[i * 3 + 2]
    let len = (x * x + y * y + z * z).sqrt()
    let inv = if len == 0.0 { 1.0 } else { 1.0 / len }
    normals[i * 3] = x * inv
    normals[i * 3 + 1] = y * inv
    normals[i * 3 + 2] = z * inv
  }
  normals
}

///|
fn primitive_topology(primitive : Map[String, Json]) -> Int32 raise GltfError {
  let mode = field_int_opt(primitive, "mode").unwrap_or(4)
  match mode {
    0 => 1
    1 => 2
    2 =>
      raise GltfError::Unsupported("glTF: LINE_LOOP primitive is not supported")
    3 => 3
    4 => 0
    5 => 4
    6 =>
      raise GltfError::Unsupported(
        "glTF: TRIANGLE_FAN primitive is not supported",
      )
    _ => raise gltf_fail("glTF: invalid primitive mode " + mode.to_string())
  }
}

///|
/// Extracts one primitive's CPU geometry and interleave metadata.
pub fn extract_primitive(
  doc : GltfDocument,
  node_index : Int32,
  mesh_index : Int32,
  primitive_index : Int32,
  primitive : Map[String, Json],
  world_matrix : @math.Mat4,
) -> GltfPrimitiveData raise GltfError {
  let attrs = required_obj(primitive, "attributes")
  let pos_index = required_index(attrs, "POSITION")
  let pos_vals = accessor_values_checked(doc, pos_index, 3, true)
  let vertex_count = pos_vals.count
  let positions = pos_vals.values
  let topology = primitive_topology(primitive)
  let (indices, index_format) = read_indices(doc, primitive, vertex_count)
  let normal_opt = field_index_opt(attrs, "NORMAL")
  let (normals, flat_normal, interleave_normal) = match normal_opt {
    Some(n_idx) => {
      let n_vals = accessor_values_checked(doc, n_idx, 3, true)
      if n_vals.count != vertex_count {
        raise gltf_fail("glTF: NORMAL count does not match POSITION")
      }
      (n_vals.values, false, interleave_source(doc, n_idx, true))
    }
    None =>
      (compute_smooth_normals(positions, indices, vertex_count), true, None)
  }
  let (uvs, interleave_uv) = match field_index_opt(attrs, "TEXCOORD_0") {
    Some(u_idx) => {
      let u_vals = accessor_values_checked(doc, u_idx, 2, false)
      if u_vals.count != vertex_count {
        raise gltf_fail("glTF: TEXCOORD_0 count does not match POSITION")
      }
      (
        normalize_uv_values(u_vals),
        if u_vals.component_type == 5126 {
          interleave_source(doc, u_idx, true)
        } else {
          None
        },
      )
    }
    None => (FixedArray::make(vertex_count * 2, 0.0), None)
  }
  let (uvs2, interleave_uv2) = match field_index_opt(attrs, "TEXCOORD_1") {
    Some(u_idx) => {
      let u_vals = accessor_values_checked(doc, u_idx, 2, false)
      if u_vals.count != vertex_count {
        raise gltf_fail("glTF: TEXCOORD_1 count does not match POSITION")
      }
      (
        Some(normalize_uv_values(u_vals)),
        if u_vals.component_type == 5126 {
          interleave_source(doc, u_idx, true)
        } else {
          None
        },
      )
    }
    None => (None, None)
  }
  let (tangents, interleave_tangent) = match field_index_opt(attrs, "TANGENT") {
    Some(t_idx) => {
      let t_vals = accessor_values_checked(doc, t_idx, 4, true)
      if t_vals.count != vertex_count {
        raise gltf_fail("glTF: TANGENT count does not match POSITION")
      }
      (Some(t_vals.values), interleave_source(doc, t_idx, true))
    }
    None => (None, None)
  }
  let (colors, interleave_color) = match field_index_opt(attrs, "COLOR_0") {
    Some(c_idx) => {
      let c_vals = resolve_accessor(doc, c_idx)
      if c_vals.count != vertex_count {
        raise gltf_fail("glTF: COLOR_0 count does not match POSITION")
      }
      // Only VEC4 float32 color can be read directly as float32x4 from the
      // interleaved stride; VEC3 or normalized integer colors are converted.
      let inter = if c_vals.component_type == 5126 && c_vals.components == 4 {
        interleave_source(doc, c_idx, true)
      } else {
        None
      }
      (Some(normalize_color_values(c_vals)), inter)
    }
    None => (None, None)
  }
  let interleave_position = interleave_source(doc, pos_index, true)
  {
    node_index,
    mesh_index,
    primitive_index,
    positions,
    normals,
    tangents,
    uvs,
    uvs2,
    colors,
    indices,
    index_format,
    vertex_count,
    index_count: indices.length(),
    flat_normal,
    topology,
    material_index: field_index_opt(primitive, "material"),
    world_matrix,
    interleave_position,
    interleave_normal,
    interleave_uv,
    interleave_tangent,
    interleave_uv2,
    interleave_color,
  }
}
