// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): src/shader/ubo-layout.ts.

///|
fn align_up(offset : Int32, alignment : Int32) -> Int32 {
  (offset + alignment - 1) / alignment * alignment
}

///|
fn scalar_type_info(type_ : WgslScalarType) -> (Int32, Int32) {
  match type_ {
    F32 | U32 | I32 => (4, 4)
    Vec2F32 => (8, 8)
    Vec3F32 => (16, 12)
    Vec4F32 | Vec4U32 => (16, 16)
    Mat4x4F32 => (16, 64)
    ArrayVec4U32(n) => (16, n * 16)
  }
}

///|
/// Computes the UBO byte layout from an ordered field list: WGSL uniform
/// alignment rules (std140-like), total size rounded up to 16 bytes, and the
/// WGSL struct body (fields only, no `struct Name {}` wrapper).
pub fn compute_ubo_layout(fields : Array[UboField]) -> UboSpec {
  let offsets : Map[String, Int32] = Map([])
  let lines : Array[String] = []
  let mut cursor = 0
  for field in fields {
    let (alignment, size) = scalar_type_info(field.type_)
    cursor = align_up(cursor, alignment)
    offsets.set(field.name, cursor)
    lines.push(field.name + ": " + field.type_.wgsl_name() + ",")
    cursor += size
  }
  {
    total_bytes: align_up(cursor, 16),
    offsets,
    struct_body: join_lines(lines),
  }
}

///|
fn join_lines(lines : Array[String]) -> String {
  let mut out = ""
  for i, line in lines {
    if i > 0 {
      out += "\n"
    }
    out += line
  }
  out
}
