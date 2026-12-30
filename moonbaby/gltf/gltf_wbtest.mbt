// White-box tests for private parser helpers.

///|
fn wb_assert_close(
  actual : FixedArray[Double],
  expected : FixedArray[Double],
) -> Unit raise {
  assert_eq(actual.length(), expected.length())
  for i in 0..<actual.length() {
    assert_true((actual[i] - expected[i]).abs() < 1.0e-5)
  }
}

///|
fn wb_golden(id : String) -> FixedArray[Double] {
  for entry in gltf_number_goldens {
    if entry.id == id {
      return entry.values
    }
  }
  abort("missing golden " + id)
}

///|
test "normalization helpers match upstream goldens" {
  let color_u8 = normalize_color_values({
    values: [255.0, 128.0, 0.0, 0.0, 64.0, 255.0],
    count: 2,
    components: 3,
    component_type: 5121,
    normalized: true,
  })
  wb_assert_close(color_u8, wb_golden("color_vec3_u8"))
  let color_u16 = normalize_color_values({
    values: [65535.0, 32768.0, 0.0, 16384.0],
    count: 1,
    components: 4,
    component_type: 5123,
    normalized: true,
  })
  wb_assert_close(color_u16, wb_golden("color_vec4_u16"))
  let uv = normalize_uv_values({
    values: [255.0, 128.0, 0.0, 64.0],
    count: 2,
    components: 2,
    component_type: 5121,
    normalized: true,
  })
  wb_assert_close(uv, wb_golden("uv_u8"))
}
