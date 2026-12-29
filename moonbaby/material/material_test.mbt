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
  assert_eq(material.specular_color.r, 1.0)
  assert_eq(material.specular_color.g, 1.0)
  assert_eq(material.specular_color.b, 1.0)
  assert_eq(material.specular_power, 64.0)
  assert_eq(material.ambient_color.r, 0.0)
  assert_eq(material.ambient_color.g, 0.0)
  assert_eq(material.ambient_color.b, 0.0)
  assert_true(material.diffuse_texture is None)
  assert_eq(material.diffuse_coord_index, 0)
  assert_eq(material.uv_scale, (1.0, 1.0))
  assert_eq(material.uv_offset, (0.0, 0.0))
  assert_eq(material.alpha_cut_off, 0.0)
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
  material.specular_color = { r: 0.4, g: 0.5, b: 0.6, }
  material.specular_power = 32.0
  material.ambient_color = { r: 0.1, g: 0.2, b: 0.3, }
  material.diffuse_coord_index = 1
  material.uv_scale = (2.0, 3.0)
  material.uv_offset = (0.25, 0.5)
  material.alpha_cut_off = 0.4
  assert_eq(material.specular_color.r, 0.4)
  assert_eq(material.specular_color.g, 0.5)
  assert_eq(material.specular_color.b, 0.6)
  assert_eq(material.specular_power, 32.0)
  assert_eq(material.ambient_color.r, 0.1)
  assert_eq(material.ambient_color.g, 0.2)
  assert_eq(material.ambient_color.b, 0.3)
  assert_eq(material.diffuse_coord_index, 1)
  assert_eq(material.uv_scale, (2.0, 3.0))
  assert_eq(material.uv_offset, (0.25, 0.5))
  assert_eq(material.alpha_cut_off, 0.4)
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
    @material.Material::Pbr(_) => assert_true(false)
  }
}
