// Shadow receiver fragments and caster material overrides.
// Ported from @babylonjs/lite@1.48.0 (Apache-2.0):
// src/shader/fragments/{shadow-fragment-builder,shadow-fragment-pcf,
// shadow-fragment-esm,shadow-fragment-omni,shadow-algorithms}.ts

///|
pub const SHADOW_ESM : Int32 = 0

///|
pub const SHADOW_PCF : Int32 = 1

///|
pub const SHADOW_OMNI : Int32 = 2

///|
/// One scene-light shadow slot attached to a receiving material.
pub(all) struct ShadowSlot {
  light_index : Int32
  shadow_type : Int32
}

///|
pub fn ShadowSlot::new(light_index : Int32, shadow_type : Int32) -> ShadowSlot {
  { light_index, shadow_type, }
}

///|
/// Upstream `shadowVariantKey`: ordered light indices with algorithm initial.
pub fn shadow_variant_key(slots : Array[ShadowSlot]) -> String {
  let mut out = ""
  for i, slot in slots {
    if i > 0 {
      out += ","
    }
    out += slot.light_index.to_string()
    out += if slot.shadow_type == SHADOW_PCF {
      "p"
    } else if slot.shadow_type == SHADOW_OMNI {
      "o"
    } else {
      "e"
    }
  }
  out
}

///|
fn shadow_projection_code() -> String {
  "let clipSpace=posFromLight.xyz/posFromLight.w;let uv=vec2<f32>(0.5*clipSpace.x+0.5,0.5-0.5*clipSpace.y);if(depthMetric<0.0||depthMetric>1.0||uv.x<0.0||uv.x>1.0||uv.y<0.0||uv.y>1.0){return 1.0;}"
}

///|
fn shadow_pcf_helper(suffix : String, projection : String) -> String {
  let mut taps = ""
  for row in 0..<3 {
    for column in 0..<3 {
      if !(row == 0 && column == 0) {
        taps += "\n"
      }
      taps += "sh+=uvw" +
        column.to_string() +
        ".x*uvw" +
        row.to_string() +
        ".y*textureSampleCompareLevel(shadowTex" +
        suffix +
        ",shadowComp" +
        suffix +
        ",base+vec2<f32>(u[" +
        column.to_string() +
        "],v[" +
        row.to_string() +
        "]),depthRef);"
    }
  }
  "fn computeShadowPCF" +
  suffix +
  "(posFromLight:vec4<f32>,depthMetric:f32,darkness:f32,mapSz:f32,invMapSz:f32)->f32{" +
  projection +
  " let depthRef=clamp(clipSpace.z,0.0,1.0);var tc=uv*mapSz+0.5;let st=fract(tc);let base=(floor(tc)-0.5)*invMapSz;let uvw0=4.0-3.0*st;let uvw1=vec2<f32>(7.0);let uvw2=1.0+3.0*st;" +
  "let u =vec3<f32>((3.0-2.0*st.x)/uvw0.x -2.0,(3.0+st.x)/uvw1.x,st.x /uvw2.x +2.0)*invMapSz;" +
  " let v =vec3<f32>((3.0-2.0*st.y)/uvw0.y -2.0,(3.0+st.y)/uvw1.y,st.y /uvw2.y +2.0)*invMapSz;" +
  " var sh=0.0;" +
  taps +
  " sh/=144.0;return mix(darkness,1.0,sh);}"
}

///|
fn shadow_esm_helper(suffix : String, projection : String) -> String {
  "fn computeFallOff" +
  suffix +
  "(value:f32,clipSpace:vec2<f32>,frustumEdgeFalloff:f32)->f32{let mask=smoothstep(1.0-frustumEdgeFalloff,1.00000012,clamp(dot(clipSpace,clipSpace),0.0,1.0));return mix(value,1.0,mask);}fn computeShadowESM" +
  suffix +
  "(posFromLight:vec4<f32>,depthMetric:f32,darkness:f32,depthScale:f32,frustumEdgeFalloff:f32)->f32{" +
  projection +
  " let shadowPixelDepth=clamp(depthMetric,0.0,1.0);let shadowMapSample=textureSampleLevel(shadowTex" +
  suffix +
  ",shadowSamp" +
  suffix +
  ",uv,0.0).x;let esm=1.0-clamp(exp(min(87.0,depthScale*shadowPixelDepth))*shadowMapSample,0.0,1.0-darkness);return computeFallOff" +
  suffix +
  "(esm,clipSpace.xy,frustumEdgeFalloff);}"
}

///|
fn shadow_omni_taps(size : Int32, divisor : String, suffix : String) -> String {
  let mut lines = ""
  for row in 0..<size {
    for column in 0..<size {
      if !(row == 0 && column == 0) {
        lines += "\n"
      }
      lines += "sh+=uvw" +
        column.to_string() +
        ".x*uvw" +
        row.to_string() +
        ".y*textureSampleCompareLevel(shadowTex" +
        suffix +
        ",shadowComp" +
        suffix +
        ",base+vec2<f32>(u[" +
        column.to_string() +
        "],v[" +
        row.to_string() +
        "]),layer,depthRef);"
    }
  }
  lines + " sh/= " + divisor + ";"
}

///|
fn shadow_omni_helper(suffix : String) -> String {
  let tex = "shadowTex" + suffix
  let comp = "shadowComp" + suffix
  "fn computeShadowOmni" +
  suffix +
  "(d:vec3<f32>,depthValues:vec2<f32>,info:vec4<f32>)->f32{" +
  "let a=abs(d);var layer=0;var l:vec3<f32>;" +
  "if(a.x>=a.y&&a.x>=a.z){layer=select(1,0,d.x>0.0);l=vec3<f32>(select(d.z,-d.z,d.x>0.0),d.y,a.x);}" +
  "else if(a.y>=a.z){layer=select(3,2,d.y>0.0);l=vec3<f32>(d.x,select(d.z,-d.z,d.y>0.0),a.y);}" +
  "else{layer=select(5,4,d.z>0.0);l=vec3<f32>(select(-d.x,d.x,d.z>0.0),d.y,a.z);}" +
  "let uv=vec2<f32>(0.5+info.w*l.x/l.z,0.5-info.w*l.y/l.z);" +
  "let depthRef=clamp(depthValues.x+depthValues.y/l.z,0.0,0.99999994);var sh=0.0;" +
  "if(info.z<2.0){sh=textureSampleCompareLevel(" +
  tex +
  "," +
  comp +
  ",uv,layer,depthRef);}" +
  "else{let mapSz=info.y;let invMapSz=1.0/mapSz;let tc=uv*mapSz+0.5;let st=fract(tc);let base=(floor(tc)-0.5)*invMapSz;" +
  "if(info.z<4.0){let uvw0=3.0-2.0*st;let uvw1=1.0+2.0*st;" +
  "let u=vec2<f32>((2.0-st.x)/uvw0.x-1.0,st.x/uvw1.x+1.0)*invMapSz;" +
  "let v=vec2<f32>((2.0-st.y)/uvw0.y-1.0,st.y/uvw1.y+1.0)*invMapSz;" +
  shadow_omni_taps(2, "16.0", suffix) +
  "}else{let uvw0=4.0-3.0*st;let uvw1=vec2<f32>(7.0);let uvw2=1.0+3.0*st;" +
  "let u=vec3<f32>((3.0-2.0*st.x)/uvw0.x-2.0,(3.0+st.x)/uvw1.x,st.x/uvw2.x+2.0)*invMapSz;" +
  "let v=vec3<f32>((3.0-2.0*st.y)/uvw0.y-2.0,(3.0+st.y)/uvw1.y,st.y/uvw2.y+2.0)*invMapSz;" +
  shadow_omni_taps(3, "144.0", suffix) +
  "}}return mix(info.x,1.0,sh);}"
}

///|
/// Builds the receiver fragment shared by Standard (`AD`) and PBR (`AS`).
pub fn create_shadow_fragment(
  id : String,
  slots : Array[ShadowSlot],
  pbr : Bool,
) -> @shader.ShaderFragment {
  let fragment = @shader.ShaderFragment::new(id)
  let varyings : Array[@shader.Varying] = []
  let bindings : Array[@shader.BindingDecl] = []
  let mut vertex_lines = ""
  let mut fragment_lines = ""
  let mut helpers = ""
  let mut vertex_helpers = ""
  let projection = shadow_projection_code()
  for i, slot in slots {
    let suffix = "_" + slot.light_index.to_string()
    let info_decl = "struct shadowInfo" +
      suffix +
      "Uniforms{lightMatrix:mat4x4<f32>,depthValues:vec4<f32>,shadowsInfo:vec4<f32>};"
    varyings.push(@shader.Varying::new("vPosFromLight" + suffix, "vec4<f32>"))
    varyings.push(@shader.Varying::new("vDepthMetric" + suffix, "f32"))
    let (sampler_name, texture_type) = if slot.shadow_type == SHADOW_PCF {
      ("shadowComp", "texture_depth_2d")
    } else if slot.shadow_type == SHADOW_OMNI {
      ("shadowComp", "texture_depth_2d_array")
    } else {
      ("shadowSamp", "texture_2d<f32>")
    }
    let tex_binding = if slot.shadow_type == SHADOW_ESM {
      @shader.BindingDecl::new(
        "shadowTex" + suffix,
        @shader.BindingKind::Texture(texture_type, None),
        @gpu.SHADER_STAGE_FRAGMENT,
        group=@shader.Shadow,
      )
    } else {
      @shader.BindingDecl::new(
        "shadowTex" + suffix,
        @shader.BindingKind::Texture(texture_type, Some("depth")),
        @gpu.SHADER_STAGE_FRAGMENT,
        group=@shader.Shadow,
      )
    }
    bindings.push(tex_binding)
    let sampler_kind = if slot.shadow_type == SHADOW_ESM {
      @shader.SamplerBindingKind::Sampler
    } else {
      @shader.SamplerBindingKind::SamplerComparison
    }
    bindings.push(
      @shader.BindingDecl::new(
        sampler_name + suffix,
        @shader.BindingKind::Sampler(sampler_kind),
        @gpu.SHADER_STAGE_FRAGMENT,
        group=@shader.Shadow,
      ),
    )
    bindings.push(
      @shader.BindingDecl::new(
        "shadowInfo" + suffix,
        @shader.BindingKind::UniformBuffer,
        @gpu.SHADER_STAGE_VERTEX | @gpu.SHADER_STAGE_FRAGMENT,
        group=@shader.Shadow,
      ),
    )
    if i > 0 {
      vertex_lines += "\n"
      fragment_lines += "\n"
      helpers += "\n"
      vertex_helpers += "\n"
    }
    helpers += info_decl + "\n"
    vertex_helpers += info_decl
    let info_name = "shadowInfo" + suffix
    vertex_lines += "out.vPosFromLight" +
      suffix +
      " =shadowInfo" +
      suffix +
      ".lightMatrix*worldPos4;\nout.vDepthMetric" +
      suffix +
      " =(out.vPosFromLight" +
      suffix +
      ".z+shadowInfo" +
      suffix +
      ".depthValues.x)/shadowInfo" +
      suffix +
      ".depthValues.y;"
    if slot.shadow_type == SHADOW_PCF {
      helpers += shadow_pcf_helper(suffix, projection)
      fragment_lines += "shadowFactors[" +
        slot.light_index.to_string() +
        "]=computeShadowPCF" +
        suffix +
        "(input.vPosFromLight" +
        suffix +
        ",input.vDepthMetric" +
        suffix +
        "," +
        info_name +
        ".shadowsInfo.x," +
        info_name +
        ".shadowsInfo.y," +
        info_name +
        ".shadowsInfo.z);"
    } else if slot.shadow_type == SHADOW_OMNI {
      helpers += shadow_omni_helper(suffix)
      fragment_lines += "shadowFactors[" +
        slot.light_index.to_string() +
        "]=computeShadowOmni" +
        suffix +
        "(input.vPosFromLight" +
        suffix +
        ".xyz," +
        info_name +
        ".depthValues.xy," +
        info_name +
        ".shadowsInfo);"
    } else {
      helpers += shadow_esm_helper(suffix, projection)
      fragment_lines += "shadowFactors[" +
        slot.light_index.to_string() +
        "]=computeShadowESM" +
        suffix +
        "(input.vPosFromLight" +
        suffix +
        ",input.vDepthMetric" +
        suffix +
        "," +
        info_name +
        ".shadowsInfo.x," +
        info_name +
        ".shadowsInfo.z," +
        info_name +
        ".shadowsInfo.w);"
    }
  }
  fragment.varyings = Some(varyings)
  fragment.bindings = Some(bindings)
  fragment.helper_functions = Some(helpers)
  fragment.vertex_helper_functions = Some(vertex_helpers)
  let v_slots : Map[String, String] = Map([])
  v_slots.set("VB", vertex_lines)
  fragment.vertex_slots = Some(v_slots)
  let f_slots : Map[String, String] = Map([])
  f_slots.set(if pbr { "AS" } else { "AD" }, fragment_lines)
  fragment.fragment_slots = Some(f_slots)
  fragment
}

///|
pub fn resolve_shadow_caster_material(material : Material) -> Material {
  let mut current = material
  let mut running = true
  while running {
    let next = match current {
      Standard(props) => props._shadow_caster_material
      Pbr(props) => props._shadow_caster_material
    }
    match next {
      Some(m) => current = m
      None => running = false
    }
  }
  current
}

///|
/// Whether assigning `caster_material` would create a cycle back to
/// `material`.
pub fn shadow_caster_material_cycles(
  material : Material,
  caster_material : Material?,
) -> Bool {
  let mut node = caster_material
  let mut running = true
  while running {
    match node {
      None => running = false
      Some(m) =>
        if materials_equal(m, material) {
          return true
        } else {
          node = match m {
            Standard(props) => props._shadow_caster_material
            Pbr(props) => props._shadow_caster_material
          }
        }
    }
  }
  false
}

///|
/// Internal unchecked assignment used by core's throwing public wrapper.
pub fn assign_shadow_caster_material(
  material : Material,
  caster_material : Material?,
) -> Unit {
  match material {
    Standard(props) => props._shadow_caster_material = caster_material
    Pbr(props) => props._shadow_caster_material = caster_material
  }
}

///|
pub fn set_pbr_soft_transparent_shadow(props : PbrMaterialProps) -> Unit {
  props._soft_transparent_shadow = true
}

///|
pub fn set_standard_soft_transparent_shadow(
  props : StandardMaterialProps,
) -> Unit {
  props._soft_transparent_shadow = true
}

///|
fn soft_shadow_dither(frag_coord : String, coverage : String) -> String {
  "let _sp=vec2u(" +
  frag_coord +
  ".xy);let _s1=(((_sp.x&1u)|((_sp.y&1u)<<1u))+1u)&3u;let _s2=((((_sp.x>>1u)&1u)+(_sp.y&2u))+1u)&3u;let _s4=((((_sp.x>>2u)&1u)+((_sp.y>>1u)&2u))+1u)&3u;if(f32(_s1*16u+_s2*4u+_s4)>=" +
  coverage +
  "*64.0){discard;}"
}

///|
pub fn pbr_soft_transparent_shadow_fragment() -> @shader.ShaderFragment {
  let fragment = @shader.ShaderFragment::new("soft-transparent-shadow")
  fragment.fragment_slots = Some(
    @shader.single_slot(
      "AT",
      soft_shadow_dither("input.clipPos", "alpha*material.materialAlpha"),
    ),
  )
  fragment
}

///|
pub fn standard_soft_transparent_shadow_fragment(
  has_diffuse : Bool,
) -> @shader.ShaderFragment {
  let fragment = @shader.ShaderFragment::new("std-soft-transparent-shadow")
  fragment.fragment_slots = Some(
    @shader.single_slot(
      "AT",
      soft_shadow_dither(
        "input.clipPos",
        if has_diffuse {
          "alpha*_ds.a"
        } else {
          "alpha"
        },
      ),
    ),
  )
  fragment
}
