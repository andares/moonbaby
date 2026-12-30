// glTF accessor resolution and sparse materialization (pure).

///|
pub(all) struct AccessorValues {
  values : FixedArray[Double]
  count : Int32
  components : Int32
  component_type : Int32
  normalized : Bool
}

///|
pub(all) struct GltfInterleaveSource {
  buffer_view : Int32
  stride : Int32
  offset : Int32
  component_type : Int32
  components : Int32
  count : Int32
  slice : Bytes
}

///|
fn gltf_accessor_components(type_name : String) -> Int32 raise GltfError {
  match type_name {
    "SCALAR" => 1
    "VEC2" => 2
    "VEC3" => 3
    "VEC4" | "MAT2" => 4
    "MAT3" => 9
    "MAT4" => 16
    _ => raise gltf_fail("glTF: unknown accessor type " + type_name)
  }
}

///|
fn component_size(component_type : Int32) -> Int32 raise GltfError {
  match component_type {
    5120 | 5121 => 1
    5122 | 5123 => 2
    5125 | 5126 => 4
    _ =>
      raise gltf_fail(
        "Unsupported component type: " + component_type.to_string(),
      )
  }
}

///|
fn read_component_checked(
  bytes : Bytes,
  off : Int32,
  component_type : Int32,
  what : String,
) -> Double raise GltfError {
  let size = component_size(component_type)
  if off < 0 || off + size > bytes.length() {
    raise gltf_fail(
      "glTF: " +
      what +
      " out of bounds (offset " +
      off.to_string() +
      ", size " +
      size.to_string() +
      ", length " +
      bytes.length().to_string() +
      ")",
    )
  }
  match component_type {
    5120 => {
      let raw = bytes[off].to_int()
      if raw >= 128 {
        (raw - 256).to_double()
      } else {
        raw.to_double()
      }
    }
    5121 => bytes[off].to_int().to_double()
    5122 => read_le_i16(bytes, off).to_double()
    5123 => read_le_u16(bytes, off).to_double()
    5125 => read_le_u32(bytes, off).to_double()
    _ => read_le_f32(bytes, off)
  }
}

///|
fn accessor_meta(
  doc : GltfDocument,
  accessor_idx : Int32,
) -> Map[String, Json] raise GltfError {
  json_entry_obj(doc, "accessors", accessor_idx)
}

///|
fn accessor_components_of(meta : Map[String, Json]) -> Int32 raise GltfError {
  let type_name = match field_str_opt(meta, "type") {
    Some(t) => t
    None => raise gltf_fail("glTF: accessor missing type")
  }
  gltf_accessor_components(type_name)
}

///|
fn accessor_component_type_of(
  meta : Map[String, Json],
) -> Int32 raise GltfError {
  match meta.get("componentType") {
    Some(v) => as_int(v, "accessor.componentType")
    None => raise gltf_fail("glTF: accessor missing componentType")
  }
}

///|
fn align4_size(n : Int32) -> Int32 {
  (n + 3) & -4
}

///|
/// Returns `(columns, rows_per_column, column_stride_bytes, element_bytes)`.
/// Matrix columns in glTF are aligned to 4-byte boundaries (e.g. UBYTE MAT3
/// occupies 12 bytes, SHORT MAT3 occupies 24 bytes).
fn accessor_element_layout(
  meta : Map[String, Json],
) -> (Int32, Int32, Int32, Int32) raise GltfError {
  let comp_type = accessor_component_type_of(meta)
  let comp_size = component_size(comp_type)
  match accessor_type_name_for(meta) {
    "MAT2" => {
      let cs = align4_size(2 * comp_size)
      (2, 2, cs, 2 * cs)
    }
    "MAT3" => {
      let cs = align4_size(3 * comp_size)
      (3, 3, cs, 3 * cs)
    }
    "MAT4" => {
      let cs = align4_size(4 * comp_size)
      (4, 4, cs, 4 * cs)
    }
    _ => {
      let comps = accessor_components_of(meta)
      (1, comps, comps * comp_size, comps * comp_size)
    }
  }
}

///|
fn accessor_type_name_for(meta : Map[String, Json]) -> String raise GltfError {
  match field_str_opt(meta, "type") {
    Some(t) => t
    None => raise gltf_fail("glTF: accessor missing type")
  }
}

///|
fn accessor_count_of(meta : Map[String, Json]) -> Int32 raise GltfError {
  match meta.get("count") {
    Some(v) => as_int(v, "accessor.count")
    None => raise gltf_fail("glTF: accessor missing count")
  }
}

///|
/// Resolves one accessor to raw (unnormalized) numeric components. A sparse
/// accessor is materialized into a fresh tightly packed value array.
pub fn resolve_accessor(
  doc : GltfDocument,
  accessor_idx : Int32,
) -> AccessorValues raise GltfError {
  let meta = accessor_meta(doc, accessor_idx)
  let components = accessor_components_of(meta)
  let component_type = accessor_component_type_of(meta)
  let count = accessor_count_of(meta)
  let comp_size = component_size(component_type)
  let (columns, rows_per_col, col_stride, elem_bytes) = accessor_element_layout(
    meta,
  )
  let normalized = field_bool_opt(meta, "normalized").unwrap_or(false)
  let values = FixedArray::make(count * components, 0.0)
  match field_index_opt(meta, "bufferView") {
    Some(bv_idx) => {
      let (slice, _, _, stride_raw) = buffer_view_bytes(doc, bv_idx)
      let stride = if stride_raw == 0 { elem_bytes } else { stride_raw }
      if stride < elem_bytes {
        raise gltf_fail("glTF: accessor byteStride smaller than element size")
      }
      let acc_offset = field_int_opt(meta, "byteOffset").unwrap_or(0)
      for i in 0..<count {
        let row = acc_offset + i * stride
        let base_idx = i * components
        for col in 0..<columns {
          for r in 0..<rows_per_col {
            values[base_idx + col * rows_per_col + r] = read_component_checked(
              slice,
              row + col * col_stride + r * comp_size,
              component_type,
              "accessor value",
            )
          }
        }
      }
    }
    None => ()
  }
  match field_obj_opt(meta, "sparse") {
    Some(sparse) => {
      let sparse_count = required_index(sparse, "count")
      let indices_obj = required_obj(sparse, "indices")
      let values_obj = required_obj(sparse, "values")
      let idx_bv_idx = required_index(indices_obj, "bufferView")
      let (idx_slice, _, _, _) = buffer_view_bytes(doc, idx_bv_idx)
      let idx_offset = field_int_opt(indices_obj, "byteOffset").unwrap_or(0)
      let idx_type = match indices_obj.get("componentType") {
        Some(v) => as_int(v, "sparse.indices.componentType")
        None =>
          raise gltf_fail("glTF sparse: indices.componentType is required")
      }
      let val_bv_idx = required_index(values_obj, "bufferView")
      let (val_slice, _, _, _) = buffer_view_bytes(doc, val_bv_idx)
      let val_offset = field_int_opt(values_obj, "byteOffset").unwrap_or(0)
      if idx_type != 5121 && idx_type != 5123 && idx_type != 5125 {
        raise gltf_fail(
          "glTF sparse: indices.componentType must be unsigned integer",
        )
      }
      let idx_bytes = component_size(idx_type)
      for e in 0..<sparse_count {
        let target_d = read_component_checked(
          idx_slice,
          idx_offset + e * idx_bytes,
          idx_type,
          "sparse index",
        )
        if target_d < 0.0 || target_d >= count.to_double() {
          raise gltf_fail(
            "glTF sparse: index " +
            target_d.to_int().to_string() +
            " out of range for accessor of count " +
            count.to_string(),
          )
        }
        let target = target_d.to_int()
        let base_idx = target * components
        let value_base = val_offset + e * elem_bytes
        for col in 0..<columns {
          for r in 0..<rows_per_col {
            values[base_idx + col * rows_per_col + r] = read_component_checked(
              val_slice,
              value_base + col * col_stride + r * comp_size,
              component_type,
              "sparse value",
            )
          }
        }
      }
    }
    None => ()
  }
  { values, count, components, component_type, normalized, }
}

///|
/// Returns true when the accessor is a genuine GPU-interleave candidate: it
/// has no sparse override, its bufferView stride exceeds the tight element
/// size, and the attribute fits inside one stride.
pub fn interleave_source(
  doc : GltfDocument,
  accessor_idx : Int32,
  require_float : Bool,
) -> GltfInterleaveSource? raise GltfError {
  let meta = accessor_meta(doc, accessor_idx)
  if meta.contains("sparse") {
    return None
  }
  let bv_idx = match field_index_opt(meta, "bufferView") {
    Some(v) => v
    None => return None
  }
  let bv = json_entry_obj(doc, "bufferViews", bv_idx)
  let stride = field_int_opt(bv, "byteStride").unwrap_or(0)
  let components = accessor_components_of(meta)
  let component_type = accessor_component_type_of(meta)
  let (_, _, _, elem_bytes) = accessor_element_layout(meta)
  if stride < elem_bytes || stride % 4 != 0 {
    return None
  }
  if require_float && component_type != 5126 {
    return None
  }
  let offset = field_int_opt(meta, "byteOffset").unwrap_or(0)
  if offset < 0 || offset + elem_bytes > stride {
    return None
  }
  if stride == elem_bytes && offset == 0 {
    return None
  }
  let (slice, _, _, _) = buffer_view_bytes(doc, bv_idx)
  let count = accessor_count_of(meta)
  Some({
    buffer_view: bv_idx,
    stride,
    offset,
    component_type,
    components,
    count,
    slice,
  })
}
