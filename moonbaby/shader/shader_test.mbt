// Black-box tests for the generic WGSL composer and its upstream goldens.

///|
fn make_ubo_fields() -> Array[@shader.UboField] {
  [
    @shader.UboField::new("a", @shader.F32),
    @shader.UboField::new("b", @shader.U32),
    @shader.UboField::new("c", @shader.I32),
    @shader.UboField::new("d", @shader.Vec2F32),
    @shader.UboField::new("e", @shader.Vec3F32),
    @shader.UboField::new("f", @shader.Vec4F32),
    @shader.UboField::new("g", @shader.Vec4U32),
    @shader.UboField::new("h", @shader.Mat4x4F32),
    @shader.UboField::new("i", @shader.ArrayVec4U32(3)),
  ]
}

///|
fn find_golden(id : String) -> @shader.ShaderGolden {
  for entry in @shader.shader_goldens {
    if entry.id == id {
      return entry
    }
  }
  abort("missing golden: " + id)
}

///|
fn check_golden_fields(
  actual : @shader.ShaderGolden,
  expected : @shader.ShaderGolden,
) -> Unit raise {
  assert_eq(actual.id, expected.id)
  assert_eq(actual.vertex_wgsl, expected.vertex_wgsl)
  assert_eq(actual.fragment_wgsl, expected.fragment_wgsl)
  assert_eq(actual.fragment_key, expected.fragment_key)
  assert_eq(actual.mesh_bgl, expected.mesh_bgl)
  assert_eq(actual.shadow_bgl, expected.shadow_bgl)
  assert_eq(actual.vertex_layouts, expected.vertex_layouts)
  assert_eq(actual.mesh_ubo_total, expected.mesh_ubo_total)
  assert_eq(actual.mesh_ubo_body, expected.mesh_ubo_body)
  assert_eq(actual.mesh_ubo_offsets, expected.mesh_ubo_offsets)
  assert_eq(actual.material_ubo_present, expected.material_ubo_present)
  assert_eq(actual.material_ubo_total, expected.material_ubo_total)
  assert_eq(actual.material_ubo_body, expected.material_ubo_body)
  assert_eq(actual.material_ubo_offsets, expected.material_ubo_offsets)
}

///|
fn minimal_template() -> @shader.ShaderTemplate {
  @shader.ShaderTemplate::new(
    "/*SU*//*MU*/@vertex fn main(/*VP*/)->VertexOutput{/*VI*/return out;/*VD*/}",
    "/*SU*//*MU*/@fragment fn main()->vec4f{/*FB*/return vec4f(1.0);/*FI*/}",
    [@shader.UboField::new("world", @shader.Mat4x4F32)],
    [
      @shader.VertexAttribute::new(
        "position",
        "vec3<f32>",
        @gpu.VertexFormat::Float32X3,
        12L,
      ),
    ],
    [@shader.Varying::new("vp", "vec3<f32>")],
  )
}

///|
fn full_template() -> @shader.ShaderTemplate {
  let vertex_template = "/*SU*//*MU*//*VH*//*VD*//*VO*/@vertex fn main(/*VP*/)->VertexOutput{var out:VertexOutput;/*VR*/let x=0;/*VW*/x=x+1;/*VB*/return out;}"
  let fragment_template = "/*SU*//*MU*//*FI*//*HF*//*FB*/@fragment fn main(input:FragmentInput)->@location(0) vec4f{/*SV*/var color=vec4f(0.0);/*AT*/color.a=1.0;/*AD*/color.rgb+=1.0;/*MF*/color.rgb+=2.0;/*BC*/color.b=3.0;/*IP_BEGIN*/color.g=4.0;/*IP_END*/return color;/*FA*/}"
  @shader.ShaderTemplate::new(
    vertex_template,
    fragment_template,
    [
      @shader.UboField::new("world", @shader.Mat4x4F32),
      @shader.UboField::new("lc", @shader.U32),
      @shader.UboField::new("li", @shader.ArrayVec4U32(4)),
    ],
    [
      @shader.VertexAttribute::new(
        "position",
        "vec3<f32>",
        @gpu.VertexFormat::Float32X3,
        12L,
      ),
      @shader.VertexAttribute::new(
        "normal",
        "vec3<f32>",
        @gpu.VertexFormat::Float32X3,
        12L,
      ),
    ],
    [
      @shader.Varying::new("vp", "vec3<f32>"),
      @shader.Varying::new("vn", "vec3<f32>"),
    ],
    base_material_ubo_fields=[
      @shader.UboField::new("env", @shader.F32),
      @shader.UboField::new("direct", @shader.F32),
      @shader.UboField::new("tint", @shader.Vec4F32),
    ],
    base_bindings=[
      @shader.BindingDecl::uniform_buffer("mat", 2),
      @shader.BindingDecl::texture_2d("dT", 2),
      @shader.BindingDecl::sampler("dS", 2),
    ],
    base_vertex_bindings=[@shader.BindingDecl::uniform_buffer("up", 1)],
  )
}

///|
fn full_fragments() -> Array[@shader.ShaderFragment] {
  let beta = @shader.ShaderFragment::new("beta")
  beta.dependencies = Some(["alpha"])
  beta.ubo_fields = Some([@shader.UboField::new("betaParams", @shader.Vec4F32)])
  beta.bindings = Some([
    @shader.BindingDecl::texture_2d("bTex", 2),
    @shader.BindingDecl::sampler("bSmp", 2),
  ])
  beta.varyings = Some([@shader.Varying::new("bV", "vec2<f32>")])
  beta.vertex_attributes = Some([
    @shader.VertexAttribute::new(
      "uv",
      "vec2<f32>",
      @gpu.VertexFormat::Float32X2,
      8L,
    ),
  ])
  beta.helper_functions = Some("fn betaHelper(){}")
  beta.fragment_slots = Some(
    @shader.slot_map([("AD", "beta_ad();"), ("BC", "beta_bc();")]),
  )
  let gamma = @shader.ShaderFragment::new("gamma")
  gamma.ubo_fields = Some([
    @shader.UboField::new("gammaFlag", @shader.I32),
    @shader.UboField::new("gammaArr", @shader.ArrayVec4U32(3)),
  ])
  gamma.vertex_attributes = Some([
    @shader.VertexAttribute::new(
      "extra",
      "vec2<f32>",
      @gpu.VertexFormat::Float32X2,
      8L,
      buffer_group="grp",
      offset=0L,
    ),
    @shader.VertexAttribute::new(
      "extra2",
      "vec2<f32>",
      @gpu.VertexFormat::Float32X2,
      8L,
      buffer_group="grp",
      offset=8L,
    ),
  ])
  gamma.pipeline_vertex_buffers = Some(fn(next_loc : Int32) {
    let layout = @gpu.VertexBufferLayout::{
      array_stride: 16L,
      step_mode: @gpu.VertexStepMode::Instance,
      attributes: [
        @gpu.VertexAttribute::{
          format: @gpu.VertexFormat::Float32X4,
          offset: 0L,
          shader_location: next_loc,
        },
      ],
    }
    ([layout], next_loc + 1)
  })
  gamma.bindings = Some([
    @shader.BindingDecl::new(
      "shadowData",
      @shader.UniformBuffer,
      2,
      group=@shader.Shadow,
    ),
    @shader.BindingDecl::new(
      "sTex",
      @shader.StorageTexture(
        "write",
        @gpu.StorageTextureAccess::WriteOnly,
        @gpu.TextureFormat::Rgba8Unorm,
        "rgba8unorm",
      ),
      2,
    ),
    @shader.BindingDecl::new("roData", @shader.ReadOnlyStorageBuffer, 2),
  ])
  gamma.helper_functions = Some("fn gammaHelper(){}")
  gamma.fragment_slots = Some(
    @shader.slot_map([("MF", "gamma_mf();"), ("IP_BEGIN", "gamma_ip();")]),
  )
  let alpha = @shader.ShaderFragment::new("alpha")
  alpha.vertex_attributes = Some([
    @shader.VertexAttribute::new(
      "uv",
      "vec2<f32>",
      @gpu.VertexFormat::Float32X2,
      8L,
      step_mode=@gpu.VertexStepMode::Vertex,
    ),
  ])
  alpha.varyings = Some([@shader.Varying::new("aV", "f32")])
  alpha.vertex_slots = Some(@shader.single_slot("VB", "alpha_vb();"))
  alpha.vertex_helper_functions = Some("fn alphaVertexHelper(){}")
  alpha.vertex_bindings = Some([@shader.BindingDecl::uniform_buffer("up2", 1)])
  alpha.vertex_builtins = Some([
    @shader.VertexBuiltin::new("vid", "vertex_index", "u32"),
  ])
  alpha.helper_functions = Some("fn alphaHelper(){}")
  alpha.fragment_slots = Some(@shader.single_slot("SV", "alpha_sv();"))
  let delta = @shader.ShaderFragment::new("delta")
  delta.bindings = Some([
    @shader.BindingDecl::new(
      "depthTex",
      @shader.Texture("texture_depth_2d", None),
      2,
    ),
    @shader.BindingDecl::new(
      "countTex",
      @shader.Texture("texture_2d<u32>", None),
      2,
    ),
    @shader.BindingDecl::new(
      "cubeTex",
      @shader.Texture("texture_cube<f32>", None),
      2,
    ),
    @shader.BindingDecl::new(
      "arrayTex",
      @shader.Texture("texture_2d_array<f32>", None),
      2,
    ),
    @shader.BindingDecl::new(
      "depthArrayTex",
      @shader.Texture("texture_depth_2d_array", None),
      2,
    ),
    @shader.BindingDecl::new(
      "volumeTex",
      @shader.Texture("texture_3d<f32>", None),
      2,
    ),
    @shader.BindingDecl::new(
      "unfilterableTex",
      @shader.Texture("texture_2d<f32>", Some("unfilterable-float")),
      2,
    ),
    @shader.BindingDecl::new(
      "nonFilterSmp",
      @shader.Sampler(@shader.SamplerNonFiltering),
      2,
    ),
    @shader.BindingDecl::new(
      "compSmp",
      @shader.Sampler(@shader.SamplerComparison),
      2,
    ),
  ])
  delta.fragment_slots = Some(
    @shader.slot_map([("SV", "delta_sv();"), ("BC", "delta_bc();")]),
  )
  [beta, gamma, alpha, delta]
}

///|
test "ubo layout goldens match upstream" {
  assert_eq(@shader.ubo_goldens.length(), 3)
  for entry in @shader.ubo_goldens {
    match entry.id {
      "ubo_empty" => {
        let spec = @shader.compute_ubo_layout([])
        let actual = @shader.golden_of_ubo(entry.id, spec)
        assert_eq(actual.total, entry.total)
        assert_eq(actual.body, entry.body)
        assert_eq(actual.offsets, entry.offsets)
      }
      "ubo_all_types" => {
        let spec = @shader.compute_ubo_layout(make_ubo_fields())
        let actual = @shader.golden_of_ubo(entry.id, spec)
        assert_eq(actual.total, entry.total)
        assert_eq(actual.body, entry.body)
        assert_eq(actual.offsets, entry.offsets)
      }
      "ubo_alignment" => {
        let spec = @shader.compute_ubo_layout([
          @shader.UboField::new("v3", @shader.Vec3F32),
          @shader.UboField::new("scalar", @shader.F32),
          @shader.UboField::new("m4", @shader.Mat4x4F32),
          @shader.UboField::new("v2", @shader.Vec2F32),
        ])
        let actual = @shader.golden_of_ubo(entry.id, spec)
        assert_eq(actual.total, entry.total)
        assert_eq(actual.body, entry.body)
        assert_eq(actual.offsets, entry.offsets)
      }
      _ => assert_true(false)
    }
  }
}

///|
test "generic minimal golden matches upstream byte-for-byte" {
  let composed = @shader.compose_shader(minimal_template(), [])
  let actual = @shader.golden_of_composed("generic_minimal", composed)
  let expected = find_golden("generic_minimal")
  check_golden_fields(actual, expected)
  assert_true(actual.vertex_wgsl.find("struct a{") != None)
}

///|
test "generic full golden matches upstream byte-for-byte" {
  let composed = @shader.compose_shader(full_template(), full_fragments())
  let actual = @shader.golden_of_composed("generic_full", composed)
  let expected = find_golden("generic_full")
  check_golden_fields(actual, expected)
  assert_eq(actual.fragment_key, "alpha|beta|delta|gamma")
  assert_true(actual.fragment_wgsl.find("<storage, read> roData") != None)
  assert_true(
    actual.fragment_wgsl.find("texture_storage_2d<rgba8unorm,write>") != None,
  )
}

///|
test "composer error goldens" {
  let expected_ids = @shader.shader_error_case_ids
  assert_eq(expected_ids.length(), 3)
  let dup : String = try {
    let f1 = @shader.ShaderFragment::new("dup")
    let f2 = @shader.ShaderFragment::new("dup")
    let _ = @shader.compose_shader(minimal_template(), [f1, f2])
    "none"
  } catch {
    @shader.ShaderError::DuplicateFragment(_) => "duplicate"
    _ => "other"
  }
  assert_eq(dup, "duplicate")
  let missing : String = try {
    let solo = @shader.ShaderFragment::new("solo")
    solo.dependencies = Some(["nope"])
    let _ = @shader.compose_shader(minimal_template(), [solo])
    "none"
  } catch {
    @shader.ShaderError::MissingDependency(_) => "missing"
    _ => "other"
  }
  assert_eq(missing, "missing")
  let cyclic : String = try {
    let x = @shader.ShaderFragment::new("x")
    x.dependencies = Some(["y"])
    let y = @shader.ShaderFragment::new("y")
    y.dependencies = Some(["x"])
    let _ = @shader.compose_shader(minimal_template(), [x, y])
    "none"
  } catch {
    @shader.ShaderError::CyclicDependency => "cyclic"
    _ => "other"
  }
  assert_eq(cyclic, "cyclic")
  for id in expected_ids {
    assert_true(
      id == "error_duplicate_id" ||
      id == "error_missing_dependency" ||
      id == "error_cycle",
    )
  }
}

///|
test "slot injection handles malformed markers and missing sections" {
  // No sections present: replace_sections leaves the template unchanged.
  let plain_template = @shader.ShaderTemplate::new(
    "@vertex fn main() -> VertexOutput { return out; }",
    "@fragment fn main() -> vec4f { return vec4f(0.0); }",
    [@shader.UboField::new("world", @shader.Mat4x4F32)],
    [
      @shader.VertexAttribute::new(
        "position",
        "vec3<f32>",
        @gpu.VertexFormat::Float32X3,
        12L,
      ),
    ],
    [],
  )
  let fragment = @shader.ShaderFragment::new("frag")
  fragment.helper_functions = Some("fn helper(){}")
  let composed = @shader.compose_shader(plain_template, [fragment])
  assert_eq(composed.fragment_key, "frag")
  assert_true(composed.vertex_wgsl.find("/*HU*/") == None)
  // Malformed slot markers are left to the injector scan without corruption.
  let weird = @shader.ShaderTemplate::new(
    "/*SU*//*MU*/a/*123*/b/*abc*/c/*AA**/d/*AA",
    "/*SU*//*MU*/x/*SV*/y/*lower*/z",
    [@shader.UboField::new("world", @shader.Mat4x4F32)],
    [
      @shader.VertexAttribute::new(
        "position",
        "vec3<f32>",
        @gpu.VertexFormat::Float32X3,
        12L,
      ),
    ],
    [],
  )
  let composed2 = @shader.compose_shader(weird, [])
  assert_true(composed2.vertex_wgsl.find("ab/*abc*/c/*AA**/d/*AA") != None)
  assert_true(composed2.fragment_wgsl.find("xy/*lower*/z") != None)
}

///|
test "post compose and descriptor helpers cover remaining branches" {
  let composed = @shader.compose_shader(minimal_template(), [])
  let patched = composed.with_fragment_wgsl("patched")
  assert_eq(patched.fragment_wgsl, "patched")
  let no_patch = @shader.ShaderFragment::new("p")
  assert_eq(
    @shader.apply_post_compose(composed, [no_patch]).fragment_wgsl,
    composed.fragment_wgsl,
  )
  let patch = @shader.ShaderFragment::new("p2")
  patch.post_compose = Some(fn(c) {
    c.with_fragment_wgsl(c.fragment_wgsl + "!")
  })
  assert_eq(
    @shader.apply_post_compose(composed, [patch]).fragment_wgsl,
    composed.fragment_wgsl + "!",
  )
  let ext_bgl = @gpu.BindGroupLayoutDescriptor::new([
    @gpu.BindGroupLayoutEntry::{
      binding: 0,
      visibility: 2,
      resource: @gpu.BindGroupLayoutEntryResource::ExternalTexture,
    },
  ])
  assert_eq(
    @shader.describe_bgl(ext_bgl),
    "binding=0|visibility=2|externalTexture",
  )
  let layouts : Array[@gpu.VertexBufferLayout] = [
    @gpu.VertexBufferLayout::{
      array_stride: 0L,
      step_mode: @gpu.VertexStepMode::Vertex,
      attributes: [],
    },
  ]
  assert_eq(
    @shader.describe_vertex_layouts(layouts),
    "stride=0|step=vertex|attrs=",
  )
  assert_eq(@shader.describe_vertex_layouts([]), "")
  let single = @shader.single_slot("A", "x")
  assert_eq(single.get("A"), Some("x"))
}

///|
test "dedup keeps first attribute and varying, template without ubo" {
  let tpl = @shader.ShaderTemplate::new(
    "/*SU*//*MU*//*VP*/",
    "/*SU*//*MU*//*FI*/",
    [],
    [
      @shader.VertexAttribute::new(
        "position",
        "vec3<f32>",
        @gpu.VertexFormat::Float32X3,
        12L,
      ),
      @shader.VertexAttribute::new(
        "position",
        "vec3<f32>",
        @gpu.VertexFormat::Float32X3,
        16L,
      ),
    ],
    [@shader.Varying::new("a", "f32"), @shader.Varying::new("a", "f32")],
  )
  let f = @shader.ShaderFragment::new("f")
  f.vertex_attributes = Some([
    @shader.VertexAttribute::new(
      "position",
      "vec3<f32>",
      @gpu.VertexFormat::Float32X3,
      16L,
    ),
    @shader.VertexAttribute::new(
      "uv",
      "vec2<f32>",
      @gpu.VertexFormat::Float32X2,
      8L,
    ),
  ])
  f.varyings = Some([
    @shader.Varying::new("a", "f32"),
    @shader.Varying::new("b", "f32"),
  ])
  f.ubo_fields = Some([@shader.UboField::new("extra", @shader.F32)])
  f.vertex_bindings = Some([])
  f.bindings = Some([])
  let composed = @shader.compose_shader(tpl, [f])
  assert_true(
    composed.vertex_wgsl.find("@location(0)position:vec3<f32>,") != None,
  )
  assert_true(composed.vertex_wgsl.find("@location(1)uv:vec2<f32>,") != None)
  assert_true(composed.fragment_wgsl.find("@location(0)a:f32,") != None)
  assert_true(composed.fragment_wgsl.find("@location(1)b:f32,") != None)
  assert_true(composed.material_ubo_spec is None)
  assert_eq(composed.mesh_ubo_spec.total_bytes, 16)
  assert_eq(composed.mesh_ubo_spec.struct_body, "extra: f32,")
  assert_true(composed.shadow_bgl_descriptor is None)
}

///|
test "generic golden ids are consumed exactly once" {
  assert_eq(@shader.shader_goldens.length(), 2)
  for expected_id in ["generic_minimal", "generic_full"] {
    let mut count = 0
    for entry in @shader.shader_goldens {
      if entry.id == expected_id {
        count += 1
      }
    }
    assert_eq(count, 1)
    // Both ids have dedicated byte-for-byte tests above.
    let _ = find_golden(expected_id)
  }
}

///|
test "lex compare covers all orderings and topological insertion positions" {
  assert_eq(@shader.lex_compare("a", "b"), -1)
  assert_eq(@shader.lex_compare("b", "a"), 1)
  assert_eq(@shader.lex_compare("a", "ab"), -1)
  assert_eq(@shader.lex_compare("ab", "a"), 1)
  assert_eq(@shader.lex_compare("ab", "ab"), 0)
  let a = @shader.ShaderFragment::new("a")
  let b = @shader.ShaderFragment::new("b")
  let z = @shader.ShaderFragment::new("z")
  z.dependencies = Some(["a"])
  let composed = @shader.compose_shader(minimal_template(), [a, b, z])
  assert_eq(composed.fragment_key, "a|b|z")
}
