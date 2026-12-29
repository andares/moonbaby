// Black-box tests for the pure material package.

///|
test "create_standard_material uses the upstream Babylon defaults" {
  let material = @material.create_standard_material()
  assert_eq(material.diffuse_color.r, 1.0)
  assert_eq(material.diffuse_color.g, 1.0)
  assert_eq(material.diffuse_color.b, 1.0)
  assert_eq(material.emissive_color.r, 0.0)
  assert_eq(material.emissive_color.g, 0.0)
  assert_eq(material.emissive_color.b, 0.0)
  assert_eq(material.alpha, 1.0)
  assert_eq(material.disable_lighting, false)
  assert_eq(material.back_face_culling, true)
}

///|
test "standard material fields are mutable plain data" {
  let material = @material.create_standard_material()
  material.diffuse_color.r = 0.9
  material.diffuse_color.g = 0.1
  material.diffuse_color.b = 0.1
  material.emissive_color = { r: 0.2, g: 0.0, b: 0.0, }
  material.alpha = 0.5
  material.disable_lighting = true
  material.back_face_culling = false
  assert_eq(material.diffuse_color.r, 0.9)
  assert_eq(material.diffuse_color.g, 0.1)
  assert_eq(material.diffuse_color.b, 0.1)
  assert_eq(material.emissive_color.r, 0.2)
  assert_eq(material.alpha, 0.5)
  assert_eq(material.disable_lighting, true)
  assert_eq(material.back_face_culling, false)
}

///|
test "Material::Standard keeps the props identity (reference semantics)" {
  let props = @material.create_standard_material()
  let material = @material.Material::Standard(props)
  props.alpha = 0.25
  props.diffuse_color.g = 0.75
  match material {
    @material.Material::Standard(seen) => {
      assert_eq(seen.alpha, 0.25)
      assert_eq(seen.diffuse_color.g, 0.75)
    }
  }
}
