// Ported from @babylonjs/lite@1.48.0 (Apache-2.0):
// src/material/standard/standard-template.ts, src/material/standard/standard-pipeline.ts
// (`composeStandardShader`), src/material/standard/fragments/std-uv-transform-fragment.ts.

///|
fn ones_array(count : Int32) -> String {
  let mut out = ""
  for i in 0..<count {
    if i > 0 {
      out += ", "
    }
    out += "1.0"
  }
  out
}

///|
/// Upstream `meshLightIndexWGSL("mesh")`.
fn mesh_light_index_wgsl() -> String {
  "fn mli(i:u32)->u32{return mesh.li[i/4u][i%4u];}"
}

///|
/// Default Standard lighting helper (upstream `standardLightingFunction()`).
pub fn standard_lighting_function() -> String {
  "fn computeLighting(viewDir:vec3<f32>,N:vec3<f32>,L:LightEntry,g:f32,P:vec3<f32>)->array<vec3<f32>,2>{ var lv:vec3<f32>;var a:f32=1.0;let t=u32(L.vLightData.w);if(t==3u){let nl=0.5+0.5*dot(N,normalize(L.vLightData.xyz));let diff=mix(L.vLightDirection.xyz,L.vLightDiffuse.rgb,nl);let h=normalize(viewDir+normalize(L.vLightData.xyz));var s=pow(max(0.0,dot(N,h)),max(1.0,g));return array<vec3<f32>,2>(diff,s*L.vLightSpecular.rgb);}if(t==1u){lv=normalize(-L.vLightData.xyz);}else{let d=L.vLightData.xyz-P;a=max(0.0,1.0-length(d)/L.vLightDiffuse.a);lv=normalize(d);if(t==2u){let c=max(0.0,dot(L.vLightDirection.xyz,-lv));if(c>=L.vLightDirection.w){a*=max(0.0,pow(c,L.vLightSpecular.a));}else{a=0.0;}}}let nl=max(0.0,dot(N,lv));let diff=nl*L.vLightDiffuse.rgb*a;let h=normalize(viewDir+lv);var s=max(0.0,dot(N,h));s=pow(s,max(1.0,g));return array<vec3<f32>,2>(diff,s*L.vLightSpecular.rgb*a);}"
}

///|
/// Per-texture UV transform fragment for Standard materials (S4 diffuse/UV1
/// path; the UBO keeps upstream's seven-channel layout).
pub fn standard_uv_transform_fragment(
  features : Int32,
) -> @shader.ShaderFragment {
  let fragment = @shader.ShaderFragment::new("0-std-uv-transform")
  fragment.bindings = Some([
    @shader.BindingDecl::new(
      "stdUvTx",
      @shader.UniformBuffer,
      @gpu.SHADER_STAGE_VERTEX,
    ),
  ])
  fragment.vertex_helper_functions = Some(
    "struct stdUvTxUniforms{dm:vec4<f32>,dt:vec4<f32>,em:vec4<f32>,et:vec4<f32>,bm:vec4<f32>,bt:vec4<f32>,sm:vec4<f32>,st:vec4<f32>,am:vec4<f32>,at:vec4<f32>,lm:vec4<f32>,lt:vec4<f32>,om:vec4<f32>,ot:vec4<f32>,}fn stdTxfUV(uv:vec2<f32>,m:vec4<f32>,t:vec2<f32>)->vec2<f32>{return vec2<f32>(dot(m.xy,uv),dot(m.zw,uv))+t;}",
  )
  if (features & STD_HAS_DIFFUSE_TEXTURE) != 0 {
    fragment.vertex_slots = Some(
      @shader.slot_map([("VB", "out.vu=stdTxfUV(uv,stdUvTx.dm,stdUvTx.dt.xy);")]),
    )
  }
  fragment
}

///|
fn create_standard_template(
  diffuse : Bool,
  needs_uv : Bool,
  disable_lighting : Bool,
  max_lights : Int32,
  no_color_output : Bool,
  esm_shadow_output : Bool,
  has_morph : Bool,
) -> @shader.ShaderTemplate {
  let max_str = max_lights.to_string()
  let attrs = [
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
  ]
  if needs_uv {
    attrs.push(
      @shader.VertexAttribute::new(
        "uv",
        "vec2<f32>",
        @gpu.VertexFormat::Float32X2,
        8L,
      ),
    )
  }
  let varyings = [
    @shader.Varying::new("vp", "vec3<f32>"),
    @shader.Varying::new("vn", "vec3<f32>"),
  ]
  if needs_uv {
    varyings.push(@shader.Varying::new("vu", "vec2<f32>"))
  }
  let bindings = [@shader.BindingDecl::uniform_buffer("mat", 2)]
  if diffuse {
    bindings.push(@shader.BindingDecl::texture_2d("dT", 2))
    bindings.push(@shader.BindingDecl::sampler("dS", 2))
  }
  if needs_uv {
    bindings.push(@shader.BindingDecl::uniform_buffer("up", 1))
  }
  if esm_shadow_output {
    bindings.push(
      @shader.BindingDecl::uniform_buffer(
        "shadowParams",
        @gpu.SHADER_STAGE_FRAGMENT,
      ),
    )
  }
  let pos_var = if has_morph { "morphedPos" } else { "position" }
  let norm_var = if has_morph { "morphedNorm" } else { "normal" }
  let vertex_template = "/*SU*/ /*MU*/@group(1)@binding(0)var<uniform>mesh:MeshUniforms;" +
    (if needs_uv { "struct upUniforms{u:vec4<f32>,}" } else { "" }) +
    " /*VH*/ /*VD*/ /*VO*/@vertex fn main( /*VP*/)->VertexOutput{var out:VertexOutput; /*VR*/var finalWorld=mesh.world; /*VW*/let worldPos4=finalWorld*vec4<f32>(" +
    pos_var +
    ",1.0);out.vp=worldPos4.xyz;let normalWorld=mat3x3<f32>(finalWorld[0].xyz,finalWorld[1].xyz,finalWorld[2].xyz);out.vn=normalize(normalWorld* " +
    norm_var +
    ");out.clipPos=scene.viewProjection*worldPos4;" +
    (if needs_uv { "out.vu=uv*up.u.xy+up.u.zw;" } else { "" }) +
    "  /*VB*/return out;}"
  let lights_structs = "struct LightEntry{vLightData:vec4<f32>,vLightDiffuse:vec4<f32>,vLightSpecular:vec4<f32>,vLightDirection:vec4<f32>};struct lightsUniforms{count:u32,_p0:u32,_p1:u32,_p2:u32,lights:array<LightEntry," +
    max_str +
    ">};@group(0)@binding(1)var<uniform>lights:lightsUniforms;"
  let material_struct = "struct matUniforms{dc:vec4<f32>,sc:vec4<f32>,ec:vec3<f32>,bs:f32,ac:vec3<f32>,tl:f32,ambTexLvl:f32,lmLvl:f32,opLvl:f32,aCut:f32,rLvl:f32,rCm:f32,_0:f32,_1:f32,};"
  let helpers = if disable_lighting { "" } else { standard_lighting_function() }
  let fragment_entry = if no_color_output {
    "@fragment fn main(input:FragmentInput){"
  } else {
    "@fragment fn main(input:FragmentInput) -> @location(0) vec4<f32>{"
  }
  let view_dir_code = if disable_lighting {
    ""
  } else {
    "let viewDirectionW=normalize(scene.vEyePosition.xyz-input.vp);"
  }
  let normal_code = "var normalW=normalize(input.vn);"
  let opacity_code = "var alpha=mat.dc.a;"
  let base_color_code = if diffuse {
    "let _ds=textureSample(dT,dS,input.vu);if(_ds.a<mat.aCut){discard;}var baseColor=_ds.rgb*mat.tl;"
  } else {
    "var baseColor=vec3<f32>(1.0,1.0,1.0);"
  }
  let diffuse_color_code = "let diffuseColor=mat.dc.rgb;"
  let emissive_code = "var emissiveContrib=mat.ec;"
  let specular_color_code = "var specularColor=mat.sc.rgb;"
  let lighting_block = if disable_lighting {
    "var color=vec4<f32>(clamp(emissiveContrib*diffuseColor,vec3<f32>(0.0),vec3<f32>(1.0))*baseColor,alpha);"
  } else {
    "var glossiness=mat.sc.a;var diffuseBase=vec3<f32>(0.0);var specularBase=vec3<f32>(0.0);var shadowFactors=array<f32," +
    max_str +
    ">(" +
    ones_array(max_lights) +
    ");var baseAmbientColor=vec3<f32>(1.0,1.0,1.0);var reflectionColor=vec3<f32>(0.0);let lc=min(mesh.lc&255u," +
    max_str +
    "u); /*AD*/for(var li=0u;li<lc;li++){let lightIndex=mli(li);let r=computeLighting(viewDirectionW,normalW,lights.lights[lightIndex],glossiness,input.vp);let sf=shadowFactors[lightIndex];diffuseBase+=r[0]*sf;specularBase+=r[1]*sf;}let finalDiffuse=clamp(diffuseBase*diffuseColor+emissiveContrib+mat.ac,vec3<f32>(0.0),vec3<f32>(1.0))*baseColor;let finalSpecular=specularBase*specularColor;var color=vec4<f32>(finalDiffuse*baseAmbientColor+finalSpecular+reflectionColor,alpha);"
  }
  let fragment_template = "/*SU*/ " +
    lights_structs +
    " " +
    material_struct +
    " " +
    (if esm_shadow_output {
      "struct shadowParamsUniforms { biasAndScale: vec4<f32>, depthValues: vec4<f32>, }"
    } else {
      ""
    }) +
    " /*MU*/@group(1)@binding(0)var<uniform>mesh:MeshUniforms;" +
    (if disable_lighting { "" } else { mesh_light_index_wgsl() }) +
    " " +
    helpers +
    " /*HF*/ /*FB*/ /*FI*/ " +
    fragment_entry +
    " /*SV*/ " +
    view_dir_code +
    " " +
    normal_code +
    " /*AC*/ " +
    opacity_code +
    " " +
    base_color_code +
    " " +
    diffuse_color_code +
    " " +
    emissive_code +
    " " +
    specular_color_code +
    " /*AT*/" +
    (if no_color_output {
      " return;"
    } else if esm_shadow_output {
      " " +
      "let depthMetricSM=(input.clipPos.z+shadowParams.depthValues.x)/shadowParams.depthValues.y+shadowParams.biasAndScale.x;let depthSM=clamp(exp(-min(87.0,shadowParams.biasAndScale.z*depthMetricSM)),0.0,1.0);return vec4<f32>(depthSM,1.0,1.0,1.0);" +
      " " +
      lighting_block +
      " /*BC*/color=vec4<f32>(max(color.rgb,vec3<f32>(0.0)),color.a); /*BA*/return color;"
    } else {
      " " +
      " " +
      lighting_block +
      " /*BC*/color=vec4<f32>(max(color.rgb,vec3<f32>(0.0)),color.a); /*BA*/return color;"
    }) +
    "}"
  @shader.ShaderTemplate::new(
    vertex_template,
    fragment_template,
    [
      @shader.UboField::new("world", @shader.Mat4x4F32),
      @shader.UboField::new("lc", @shader.U32),
      @shader.UboField::new("li", @shader.ArrayVec4U32((max_lights + 3) / 4)),
    ],
    attrs,
    varyings,
    base_bindings=bindings,
  )
}

///|
/// Composes the Standard vertex/fragment shader for the given feature bits.
pub fn compose_standard_shader(
  features : Int32,
  fragments? : Array[@shader.ShaderFragment],
  max_lights? : Int32,
  mesh_features? : Int32,
  soft_transparent? : Bool,
  shadow_slots? : Array[ShadowSlot],
) -> @shader.ComposedShader {
  compose_standard_internal(
    features,
    fragments,
    max_lights,
    mesh_features,
    soft_transparent,
    shadow_slots,
    standard_skeleton_is_enabled(),
  )
}

///|
/// Deterministic internal Standard composer with explicit skeleton opt-in
/// state (public wrapper passes the process-wide opt-in flag).
fn compose_standard_internal(
  features : Int32,
  fragments : Array[@shader.ShaderFragment]?,
  max_lights : Int32?,
  mesh_features : Int32?,
  soft_transparent : Bool?,
  shadow_slots : Array[ShadowSlot]?,
  skel_enabled : Bool,
) -> @shader.ComposedShader {
  let diffuse = (features & STD_HAS_DIFFUSE_TEXTURE) != 0
  let needs_uv = (features & STD_NEEDS_UV) != 0
  let disable_lighting = (features & STD_DISABLE_LIGHTING) != 0
  let no_color_output = (features & STD_NO_COLOR_OUTPUT) != 0
  let esm_shadow_output = (features & STD_ESM_SHADOW_OUTPUT) != 0
  let light_cap = max_lights.unwrap_or(@shader.max_lights())
  let mf = mesh_features.unwrap_or(0)
  let has_morph = (mf & MSH_HAS_MORPH_TARGETS) != 0
  let template = create_standard_template(
    diffuse, needs_uv, disable_lighting, light_cap, no_color_output, esm_shadow_output,
    has_morph,
  )
  let frags = match fragments {
    Some(f) => f.copy()
    None => []
  }
  if has_morph {
    frags.push(create_morph_fragment())
  }
  if (mf & MSH_HAS_SKELETON) != 0 &&
    (mf & MSH_HAS_THIN_INSTANCES) == 0 &&
    skel_enabled {
    frags.push(create_skeleton_fragment((mf & MSH_HAS_SKELETON_8) != 0, true))
  }
  if (mf & MSH_HAS_THIN_INSTANCES) != 0 {
    frags.push(pbr_thin_instance_fragment((mf & MSH_HAS_INSTANCE_COLOR) != 0))
  }
  if (features & STD_HAS_CUBE_REFLECTION) != 0 {
    frags.push(standard_cube_reflection_fragment())
  }
  if soft_transparent.unwrap_or(false) && (no_color_output || esm_shadow_output) {
    frags.push(standard_soft_transparent_shadow_fragment(diffuse))
  }
  let slots = match shadow_slots {
    Some(s) => s
    None => []
  }
  if slots.length() > 0 && !disable_lighting {
    frags.push(create_shadow_fragment("std-shadow", slots, false))
  }
  let composed = try! @shader.compose_shader(template, frags)
  @shader.apply_post_compose(composed, frags)
}
