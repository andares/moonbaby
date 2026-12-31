// Ported from @babylonjs/lite@1.48.0 (Apache-2.0):
// src/material/pbr/pbr-template.ts, pbr-compose.ts, pbr-template-ext.ts,
// pbr-brdf-wgsl.ts, pbr-image-processing-output-wgsl.ts and the S4 fragments
// (multilight-wgsl, singlelight-*-wgsl, pbr-normal-cotangent-wgsl,
// emissive-fragment, alpha-test-fragment, uv-transform-fragment).

///|
pub let pbr_brdf_wgsl : String = "const PI:f32=3.14159265358979323846;fn distributionGGX(NdotH:f32,alphaG:f32)->f32{let a2=alphaG*alphaG;let d=NdotH*NdotH*(a2-1.0)+1.0;return a2/(PI*d*d);}fn geometrySmithGGX(NdotL:f32,NdotV:f32,alphaG:f32)->f32{let a2=alphaG*alphaG;let gl=NdotL*sqrt(NdotV*(NdotV-a2*NdotV)+a2);let gv=NdotV*sqrt(NdotL*(NdotL-a2*NdotL)+a2);return 0.5/(gl+gv);}fn fresnelSchlick(cosTheta:f32,F0:vec3<f32>,F90:vec3<f32>)->vec3<f32>{let t=1.0-cosTheta;let t2=t*t;return F0+(F90-F0)*(t2*t2*t);}"

///|
pub let pbr_roughness_wgsl : String = "var alphaG=roughness*roughness+0.0005;var AA_factor_x=0.0;var AA_factor_y=0.0;"

///|
pub let pbr_exposure_wgsl : String = "color*=scene.vImageInfos.x;"

///|
pub let pbr_specular_aa_wgsl : String = "{let nDfdx_AA=dpdx(N);let nDfdy_AA=dpdy(N);let slopeSquare_AA=max(dot(nDfdx_AA,nDfdx_AA),dot(nDfdy_AA,nDfdy_AA));AA_factor_x=pow(saturate(slopeSquare_AA),0.333);AA_factor_y=sqrt(slopeSquare_AA)*0.75;alphaG+=AA_factor_y;}"

///|
pub let pbr_flat_normal_wgsl : String = "var N_geom=normalize(cross(dpdx(input.worldPos),dpdy(input.worldPos)));if(dot(N_geom,normalize(scene.vEyePosition.xyz-input.worldPos))<0.0){N_geom=-N_geom;}var N=N_geom;"

///|
fn pbr_tangent_frame_vertex(norm_var : String) -> String {
  "let N_local=normalize(" +
  norm_var +
  ");let T_local=normalize(tangent.xyz);let B_local=cross(N_local,T_local)*tangent.w;out.worldTangent=(finalWorld*vec4<f32>(T_local,0.0)).xyz;out.worldBitangent=(finalWorld*vec4<f32>(B_local,0.0)).xyz;"
}

///|
fn pbr_tangent_normal_fragment(
  normal_uv : String,
  normal_scale_mod : String,
  normal_ref : String,
) -> String {
  "let normalMapRaw=textureSample(normalTexture,normalSampler_," +
  normal_uv +
  ").rgb*2.0-1.0;" +
  normal_scale_mod +
  "let normalMapNorm=normalize(" +
  normal_ref +
  ");var N_geom=normalize(input.worldNormal);let TBN=mat3x3<f32>(input.worldTangent,input.worldBitangent,input.worldNormal);var N=normalize(TBN*normalMapNorm);"
}

///|
pub let pbr_display_output_wgsl : String = "color=pow(color,vec3<f32>(1.0/2.2));color=clamp(color,vec3<f32>(0.0),vec3<f32>(1.0));let highContrast=color*color*(3.0-2.0*color);if(scene.vImageInfos.y<1.0){color=mix(vec3<f32>(0.5),color,scene.vImageInfos.y);}else{color=mix(color,highContrast,scene.vImageInfos.y-1.0);}color=max(color,vec3<f32>(0.0));"

///|
fn pbr_light_structs(max_lights : Int32) -> String {
  "struct LightEntry{vLightData:vec4<f32>,vLightDiffuse:vec4<f32>,vLightSpecular:vec4<f32>,vLightDirection:vec4<f32>,};struct lightsUniforms{count:u32,_p0:u32,_p1:u32,_p2:u32,lights:array<LightEntry," +
  max_lights.to_string() +
  ">,};"
}

///|
fn pbr_specular_block() -> String {
  "let H=normalize(V+L);let NdotH=clamp(dot(N,H),0.0000001,1.0);let VdotH=saturate(dot(V,H));let directRoughness=max(roughness,AA_factor_x);let directAlphaG=directRoughness*directRoughness+0.0005;let D=distributionGGX(NdotH,directAlphaG);let G=geometrySmithGGX(NdotL,NdotV,directAlphaG);let coloredFresnel=fresnelSchlick(VdotH,colorF0,colorF90);var directSpecular=coloredFresnel*D*G*NdotL*lightColor*lightAtten*material.directIntensity;"
}

///|
fn pbr_single_light_block(light_type : String) -> String {
  let block = match light_type {
    "directional" =>
      "let entry=lights.lights[mli(0u)];let L=normalize(-entry.vLightData.xyz);let NdotL=max(dot(N,L),0.0);let lightAtten=1.0;let lightColor=entry.vLightDiffuse.rgb;var directDiffuse=surfaceAlbedo*(1.0/PI)*NdotL*lightColor*material.directIntensity;"
    "hemispheric" =>
      "let entry=lights.lights[mli(0u)];let L=normalize(entry.vLightData.xyz);let NdotL=dot(N,L)*0.5+0.5;let lightAtten=1.0;let lightColor=entry.vLightDiffuse.rgb;let hemiDiffuse=mix(entry.vLightDirection.xyz,lightColor,NdotL);var directDiffuse=hemiDiffuse*surfaceAlbedo*material.directIntensity;"
    "spot" =>
      "let entry=lights.lights[mli(0u)];let lightToFrag=entry.vLightData.xyz-input.worldPos;let lightDist=length(lightToFrag);let L=lightToFrag/max(lightDist,0.0001);let NdotL=max(dot(N,L),0.0);let spotC=dot(entry.vLightDirection.xyz,-L);let physicalFalloff=material.lightFalloffMode>=0.5;let rangeAtt=select(max(0.0,1.0-lightDist/entry.vLightDiffuse.a),1.0/max(dot(lightToFrag,lightToFrag),0.0000001),physicalFalloff);let standardDirFalloff=select(0.0,max(0.0,pow(max(spotC,0.0),entry.vLightSpecular.a)),spotC>=entry.vLightDirection.w);let kappa=6.64385618977/max(1.0-entry.vLightDirection.w,0.0001);let physicalDirFalloff=exp2(kappa*(spotC-1.0));let lightAtten=rangeAtt*select(standardDirFalloff,physicalDirFalloff,physicalFalloff);let lightColor=entry.vLightDiffuse.rgb;var directDiffuse=surfaceAlbedo*(1.0/PI)*NdotL*lightColor*lightAtten*material.directIntensity;"
    _ =>
      "let entry=lights.lights[mli(0u)];let lightToFrag=entry.vLightData.xyz-input.worldPos;let lightDist2=dot(lightToFrag,lightToFrag);let L=normalize(lightToFrag);let NdotL=max(dot(N,L),0.0);let range=entry.vLightDiffuse.a;let physicalFalloff=material.lightFalloffMode>=0.5;let physicalAtten=1.0/max(lightDist2,0.0001);let standardAtten=max(0.0,1.0-sqrt(lightDist2)/range);let lightAtten=select(standardAtten,physicalAtten,physicalFalloff);let lightColor=entry.vLightDiffuse.rgb;var directDiffuse=surfaceAlbedo*(1.0/PI)*NdotL*lightColor*lightAtten*material.directIntensity;"
  }
  block + pbr_specular_block() + " /*AD*/"
}

///|
pub let pbr_compute_light_wgsl : String = "struct PbrLightResult{L:vec3<f32>,NdotL:f32,atten:f32,color:vec3<f32>,specColor:vec3<f32>,isHemi:bool};fn computePbrLight(entry:LightEntry,N:vec3<f32>,worldPos:vec3<f32>,lightFalloffMode:f32)->PbrLightResult{var r:PbrLightResult;let t=u32(entry.vLightData.w);r.isHemi=t==3u;r.specColor=entry.vLightDiffuse.rgb;if(t==3u){r.L=normalize(entry.vLightData.xyz);r.NdotL=dot(N,r.L)*0.5+0.5;r.atten=1.0;r.color=mix(entry.vLightDirection.xyz,entry.vLightDiffuse.rgb,r.NdotL);return r;}if(t==1u){r.L=normalize(-entry.vLightData.xyz);r.atten=1.0;}else{let toLight=entry.vLightData.xyz-worldPos;let d2=dot(toLight,toLight);let dist=sqrt(d2);r.L=toLight/max(dist,0.0001);let physicalFalloff=lightFalloffMode>=0.5;let rangeAtt=select(max(0.0,1.0-dist/entry.vLightDiffuse.a),1.0/max(d2,0.0000001),physicalFalloff);if(t==2u){let cosHalfAngle=entry.vLightDirection.w;let c=dot(-entry.vLightDirection.xyz,r.L);let standardDirFalloff=select(0.0,max(0.0,pow(max(c,0.0),entry.vLightSpecular.a)),c>=cosHalfAngle);let kappa=6.64385618977/max(1.0-cosHalfAngle,0.0001);let physicalDirFalloff=exp2(kappa*(c-1.0));r.atten=rangeAtt*select(standardDirFalloff,physicalDirFalloff,physicalFalloff);}else{r.atten=rangeAtt;}}r.NdotL=max(dot(N,r.L),0.0);r.color=entry.vLightDiffuse.rgb;return r;}"

///|
fn pbr_multi_light_loop(max_lights : Int32) -> String {
  let max_str = max_lights.to_string()
  "var directDiffuse=vec3<f32>(0.0);var directSpecular=vec3<f32>(0.0);let directRoughness=max(roughness,AA_factor_x);let directAlphaG=directRoughness*directRoughness+0.0005;var shadowFactors=array<f32," +
  max_str +
  ">(" +
  ones_array(max_lights) +
  ");let lightCount=min(mesh.lc&255u," +
  max_str +
  "u); /*AS*/let lightIndex0=mli(0u);let entry0=lights.lights[lightIndex0];let pl0= computePbrLight(entry0,N,input.worldPos,material.lightFalloffMode);let L=pl0.L;let NdotL=pl0.NdotL;let lightColor=pl0.specColor;let lightAtten=pl0.atten*shadowFactors[lightIndex0];let H=normalize(V+L);let NdotH=clamp(dot(N,H),0.0000001,1.0);let VdotH=saturate(dot(V,H));for(var li=0u;li<lightCount;li++){var pl:PbrLightResult;let lightIndex=mli(li); if(li==0u){pl=pl0;}else{pl= computePbrLight(lights.lights[lightIndex],N,input.worldPos,material.lightFalloffMode);}let sf=shadowFactors[lightIndex];if(pl.isHemi){directDiffuse+=pl.color*surfaceAlbedo*material.directIntensity*sf;}else{directDiffuse+=surfaceAlbedo*(1.0/PI)*pl.NdotL*pl.color*pl.atten*material.directIntensity*sf;}if(pl.NdotL>0.0&&pl.atten>0.0){let specH=normalize(V+pl.L);let specNdotH=clamp(dot(N,specH),0.0000001,1.0);let specVdotH=saturate(dot(V,specH));let D=distributionGGX(specNdotH,directAlphaG);let G=geometrySmithGGX(pl.NdotL,NdotV,directAlphaG);let coloredFresnel=fresnelSchlick(specVdotH,colorF0,colorF90);directSpecular+=coloredFresnel*D*G*pl.NdotL*pl.specColor*pl.atten*material.directIntensity*sf;}} /*AD*/"
}

///|
pub fn pbr_replace_all(s : String, old : String, new : String) -> String {
  if old.length() == 0 {
    return s
  }
  let mut out = ""
  let mut rest = s
  while true {
    match rest.find(old) {
      Some(i) => {
        out += rest.exact_view(start=0, end=i).to_owned() + new
        rest = rest.exact_view(start=i + old.length()).to_owned()
      }
      None => break
    }
  }
  out + rest
}

///|
fn cotangent_normal_fragment(
  normal_uv : String,
  normal_scale_mod : String,
  normal_ref : String,
) -> String {
  "let normalMapSample=textureSample(normalTexture,normalSampler_," +
  normal_uv +
  ").rgb*2.0-1.0;" +
  pbr_replace_all(
    pbr_replace_all(normal_scale_mod, "normalMapRaw", "normalMapSample"),
    "scaledNormal",
    "scaledNormalCT",
  ) +
  "var N_geom=normalize(input.worldNormal);let dp1=dpdx(input.worldPos);let dp2=dpdy(input.worldPos);let duv1=dpdx(" +
  normal_uv +
  ");let duv2=dpdy(" +
  normal_uv +
  ");let dp2perp=cross(dp2,N_geom);let dp1perp=cross(N_geom,dp1);let tangent_ct=dp2perp*duv1.x+dp1perp*duv2.x;let bitangent_ct=-(dp2perp*duv1.y+dp1perp*duv2.y);let det=max(dot(tangent_ct,tangent_ct),dot(bitangent_ct,bitangent_ct));let invmax=select(inverseSqrt(det),0.0,det==0.0);let cotangentFrame=mat3x3<f32>(tangent_ct*invmax,bitangent_ct*invmax,N_geom);var N=normalize(cotangentFrame*normalize(" +
  normal_ref +
  "));"
}

///|
priv struct PbrTemplateExt {
  extra_material_ubo_fields : Array[@shader.UboField]
  fragment_helpers : String
  fragment_prelude : String
  uv_for_base_color : String
  uv_for_normal : String
  uv_for_orm : String
  uv_for_emissive : String
  base_color_mod : String
  normal_scale_mod : String
  occlusion_override : String?
  extra_vertex_attributes : Array[@shader.VertexAttribute]
  extra_varyings : Array[@shader.Varying]
  extra_bindings : Array[@shader.BindingDecl]
  vertex_body_extra : String
}

///|
fn uv_transform_ubo_fields(name : String) -> Array[@shader.UboField] {
  [
    @shader.UboField::new(name + "UVm", @shader.Vec4F32),
    @shader.UboField::new(name + "UVt", @shader.Vec4F32),
  ]
}

///|
fn pbr_template_ext(
  has_uv_transform : Bool,
  has_vertex_color : Bool,
  has_uv2 : Bool,
  uv2_mask_value : Int32,
  features2 : Int32,
  has_any_normal : Bool,
  has_emissive_texture : Bool,
) -> PbrTemplateExt {
  let uv2_mask = if has_uv2 { uv2_mask_value } else { 0 }
  let base_uv = fn(bit : Int32) {
    if (uv2_mask & bit) != 0 {
      "input.uv2"
    } else {
      "input.uv"
    }
  }
  let has_occlusion_uv2 = (uv2_mask & 32) != 0
  let has_occlusion_split = (features2 & PBR2_OCCL_UV_SPLIT) != 0
  let has_occlusion_uv_transform = has_uv_transform &&
    (has_occlusion_split || has_occlusion_uv2)
  let uv_var_name = fn(name : String, bit : Int32) {
    if has_uv_transform {
      name + "UV"
    } else {
      base_uv(bit)
    }
  }
  let uv_decl = fn(name : String, bit : Int32) {
    "let " +
    name +
    "UV=txfUV(" +
    base_uv(bit) +
    ",material." +
    name +
    "UVm,material." +
    name +
    "UVt.xy);"
  }
  let extra_material_ubo_fields : Array[@shader.UboField] = []
  if has_uv_transform {
    for f in uv_transform_ubo_fields("baseColor") {
      extra_material_ubo_fields.push(f)
    }
    if has_any_normal {
      for f in uv_transform_ubo_fields("normal") {
        extra_material_ubo_fields.push(f)
      }
    }
    for f in uv_transform_ubo_fields("orm") {
      extra_material_ubo_fields.push(f)
    }
    if has_occlusion_uv_transform {
      for f in uv_transform_ubo_fields("occl") {
        extra_material_ubo_fields.push(f)
      }
    }
    if has_emissive_texture {
      for f in uv_transform_ubo_fields("emissive") {
        extra_material_ubo_fields.push(f)
      }
    }
  }
  let extra_vertex_attributes : Array[@shader.VertexAttribute] = []
  let extra_varyings : Array[@shader.Varying] = []
  let mut vertex_body_extra = ""
  if has_uv2 {
    extra_vertex_attributes.push(
      @shader.VertexAttribute::new(
        "uv2",
        "vec2<f32>",
        @gpu.VertexFormat::Float32X2,
        8L,
      ),
    )
    extra_varyings.push(@shader.Varying::new("uv2", "vec2<f32>"))
    vertex_body_extra += "out.uv2 = uv2;\n"
  }
  if has_vertex_color {
    extra_vertex_attributes.push(
      @shader.VertexAttribute::new(
        "color",
        "vec4<f32>",
        @gpu.VertexFormat::Float32X4,
        16L,
      ),
    )
    extra_varyings.push(@shader.Varying::new("vColor", "vec4<f32>"))
    vertex_body_extra += "out.vColor = color;\n"
  }
  let extra_bindings : Array[@shader.BindingDecl] = []
  if has_occlusion_uv2 || has_occlusion_split {
    extra_bindings.push(@shader.BindingDecl::texture_2d("occlusionTexture", 2))
    extra_bindings.push(@shader.BindingDecl::sampler("occlusionSampler_", 2))
  }
  let fragment_helpers = if has_uv_transform {
    "fn txfUV(uv:vec2<f32>,m:vec4<f32>,t:vec2<f32>)->vec2<f32>{return vec2<f32>(dot(m.xy,uv),dot(m.zw,uv))+t;}"
  } else {
    ""
  }
  let fragment_prelude = if has_uv_transform {
    uv_decl("baseColor", 1) +
    (if has_any_normal { uv_decl("normal", 4) } else { "" }) +
    uv_decl("orm", 2) +
    (if has_occlusion_uv_transform { uv_decl("occl", 32) } else { "" }) +
    (if has_emissive_texture { uv_decl("emissive", 8) } else { "" })
  } else {
    ""
  }
  let base_color_mod = if has_vertex_color {
    "baseColor*=input.vColor.rgb;alpha*=input.vColor.a;"
  } else {
    ""
  }
  let occlusion_override = if has_occlusion_uv2 {
    let occl_uv = if has_uv_transform { "occlUV" } else { "input.uv2" }
    Some(
      "let occlusion = textureSample(occlusionTexture, occlusionSampler_, " +
      occl_uv +
      ").r;",
    )
  } else if has_occlusion_split {
    let occl_uv = if has_occlusion_uv_transform { "occlUV" } else { "input.uv" }
    Some(
      "let occlusion = textureSample(occlusionTexture, occlusionSampler_, " +
      occl_uv +
      ").r;",
    )
  } else {
    None
  }
  {
    extra_material_ubo_fields,
    fragment_helpers,
    fragment_prelude,
    uv_for_base_color: uv_var_name("baseColor", 1),
    uv_for_normal: uv_var_name("normal", 4),
    uv_for_orm: uv_var_name("orm", 2),
    uv_for_emissive: uv_var_name("emissive", 8),
    base_color_mod,
    normal_scale_mod: "let scaledNormal = vec3<f32>(normalMapRaw.xy * material.normalScale, normalMapRaw.z);\n",
    occlusion_override,
    extra_vertex_attributes,
    extra_varyings,
    extra_bindings,
    vertex_body_extra,
  }
}

///|
fn create_pbr_template(
  features : Int32,
  features2 : Int32,
  mesh_features : Int32,
  uv2_mask_value : Int32,
  light_mode : Int32,
  single_light_type : String,
  max_lights : Int32,
  scene_features : Int32,
  has_morph : Bool,
) -> @shader.ShaderTemplate {
  let has = fn(bit : Int32) { (features & bit) != 0 }
  let has_mesh = fn(bit : Int32) { (mesh_features & bit) != 0 }
  let has_ibl = (scene_features & PBR_HAS_ENV) != 0
  let has_tonemap = (scene_features & PBR_HAS_TONEMAP) != 0
  let no_color_output = (features2 & PBR2_NO_COLOR_OUTPUT) != 0
  let esm_shadow_output = (features2 & PBR2_ESM_SHADOW_OUTPUT) != 0
  let tonemap_block = if has_tonemap {
    standard_tone_mapping_call_wgsl
  } else {
    pbr_exposure_wgsl
  }
  let has_single_light = light_mode == 1
  let has_multi_light = light_mode == 2
  let has_normal = has(PBR_HAS_NORMAL_MAP)
  // S6 spec: thin instances use cotangent normal even when tangents exist.
  let has_tangent_normal = has_normal &&
    has_mesh(MSH_HAS_TANGENTS) &&
    !has_mesh(MSH_HAS_THIN_INSTANCES)
  let has_cotangent_normal = has_normal && !has_tangent_normal
  let flat_geometric_normal = !has_normal && has_mesh(MSH_FLAT_NORMAL)
  let has_emissive_texture = has(PBR_HAS_EMISSIVE)
  let has_emissive_color = has(PBR_HAS_EMISSIVE_COLOR)
  let has_double_sided = has(PBR_HAS_DOUBLE_SIDED)
  let has_alpha_blend = has(PBR_HAS_ALPHA_BLEND)
  let has_base_color_factor = (features2 & PBR2_HAS_BASE_COLOR_FACTOR) != 0
  let has_reflectance_ext = (features2 & PBR2_HAS_REFLECTANCE_FACTORS) != 0
  let has_occlusion = has(PBR_HAS_OCCLUSION) && !has_reflectance_ext
  let template_uv2_mask = if has(PBR_HAS_OCCLUSION) {
    uv2_mask_value
  } else {
    uv2_mask_value - (uv2_mask_value & 32)
  }
  let has_specular_aa = has(PBR_HAS_SPECULAR_AA)
  let has_uv_transform = (features2 & PBR2_HAS_UV_TRANSFORM) != 0
  let has_vertex_color = has_mesh(MSH_HAS_VERTEX_COLOR)
  let has_uv2 = (features2 & PBR2_HAS_UV2) != 0 && has_mesh(MSH_HAS_UV2)
  let needs_ext = has_uv_transform ||
    has_vertex_color ||
    has_uv2 ||
    (features2 & PBR2_OCCL_UV_SPLIT) != 0
  let ext = if needs_ext {
    Some(
      pbr_template_ext(
        has_uv_transform, has_vertex_color, has_uv2, template_uv2_mask, features2,
        has_normal, has_emissive_texture,
      ),
    )
  } else {
    None
  }
  let attrs : Array[@shader.VertexAttribute] = [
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
  if has_tangent_normal {
    attrs.push(
      @shader.VertexAttribute::new(
        "tangent",
        "vec4<f32>",
        @gpu.VertexFormat::Float32X4,
        16L,
      ),
    )
  }
  attrs.push(
    @shader.VertexAttribute::new(
      "uv",
      "vec2<f32>",
      @gpu.VertexFormat::Float32X2,
      8L,
    ),
  )
  let varyings : Array[@shader.Varying] = [
    @shader.Varying::new("worldPos", "vec3<f32>"),
    @shader.Varying::new("worldNormal", "vec3<f32>"),
  ]
  if has_tangent_normal {
    varyings.push(@shader.Varying::new("worldTangent", "vec3<f32>"))
    varyings.push(@shader.Varying::new("worldBitangent", "vec3<f32>"))
  }
  varyings.push(@shader.Varying::new("uv", "vec2<f32>"))
  match ext {
    Some(e) => {
      for attr in e.extra_vertex_attributes {
        attrs.push(attr)
      }
      for v in e.extra_varyings {
        varyings.push(v)
      }
    }
    None => ()
  }
  let material_ubo_fields = [
    @shader.UboField::new("environmentIntensity", @shader.F32),
    @shader.UboField::new("directIntensity", @shader.F32),
    @shader.UboField::new("reflectance", @shader.F32),
    @shader.UboField::new("materialAlpha", @shader.F32),
  ]
  if has_base_color_factor {
    material_ubo_fields.push(
      @shader.UboField::new("baseColorFactor", @shader.Vec4F32),
    )
  }
  material_ubo_fields.push(@shader.UboField::new("metallicFactor", @shader.F32))
  material_ubo_fields.push(
    @shader.UboField::new("roughnessFactor", @shader.F32),
  )
  material_ubo_fields.push(@shader.UboField::new("normalScale", @shader.F32))
  material_ubo_fields.push(
    @shader.UboField::new("lightFalloffMode", @shader.F32),
  )
  match ext {
    Some(e) =>
      for field in e.extra_material_ubo_fields {
        material_ubo_fields.push(field)
      }
    None => ()
  }
  let bindings = [
    @shader.BindingDecl::texture_2d("baseColorTexture", 2),
    @shader.BindingDecl::sampler("baseColorSampler", 2),
  ]
  if has_normal {
    bindings.push(@shader.BindingDecl::texture_2d("normalTexture", 2))
    bindings.push(@shader.BindingDecl::sampler("normalSampler_", 2))
  }
  bindings.push(@shader.BindingDecl::texture_2d("ormTexture", 2))
  bindings.push(@shader.BindingDecl::sampler("ormSampler", 2))
  match ext {
    Some(e) =>
      for binding in e.extra_bindings {
        bindings.push(binding)
      }
    None => ()
  }
  if has_emissive_texture {
    bindings.push(@shader.BindingDecl::texture_2d("emissiveTexture", 2))
    bindings.push(@shader.BindingDecl::sampler("emissiveSampler", 2))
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
  let tangent_part = if has_tangent_normal {
    pbr_tangent_frame_vertex(norm_var)
  } else {
    ""
  }
  let vertex_body_extra = match ext {
    Some(e) => e.vertex_body_extra
    None => ""
  }
  let vertex_template = "/*SU*/ /*MU*/@group(1)@binding(0)var<uniform>mesh:MeshUniforms; /*VH*/ /*VD*/ /*VO*/@vertex fn main( /*VP*/)->VertexOutput{var out:VertexOutput; /*VR*/var finalWorld=mesh.world; /*VW*/let worldPos4=finalWorld*vec4<f32>(" +
    pos_var +
    ",1.0);out.worldPos=worldPos4.xyz;out.clipPos=scene.viewProjection*worldPos4;out.worldNormal=(finalWorld*vec4<f32>(normalize(" +
    norm_var +
    "),0.0)).xyz;" +
    tangent_part +
    " out.uv=uv;" +
    vertex_body_extra +
    "/*VB*/return out;}"
  let normal_uv = match ext {
    Some(e) => e.uv_for_normal
    None => "input.uv"
  }
  let normal_scale_mod = match ext {
    Some(e) => e.normal_scale_mod
    None =>
      if has_normal && (features2 & PBR2_HAS_NORMAL_SCALE) != 0 {
        "let scaledNormal = vec3<f32>(normalMapRaw.xy * material.normalScale, normalMapRaw.z);\n"
      } else {
        ""
      }
  }
  let has_scale_mod = normal_scale_mod.length() > 0
  let normal_ref_tangent = if has_scale_mod {
    "scaledNormal"
  } else {
    "normalMapRaw"
  }
  let normal_ref_ct = if has_scale_mod {
    "scaledNormalCT"
  } else {
    "normalMapSample"
  }
  let normal_block = if has_tangent_normal {
    pbr_tangent_normal_fragment(normal_uv, normal_scale_mod, normal_ref_tangent)
  } else if has_cotangent_normal {
    cotangent_normal_fragment(normal_uv, normal_scale_mod, normal_ref_ct)
  } else if flat_geometric_normal {
    pbr_flat_normal_wgsl
  } else {
    "var N_geom=normalize(input.worldNormal);var N=N_geom;"
  }
  let base_color_factor_rgb = if has_base_color_factor {
    "*material.baseColorFactor.rgb"
  } else {
    ""
  }
  let base_color_factor_alpha = if has_base_color_factor {
    "*material.baseColorFactor.a"
  } else {
    ""
  }
  let vertex_color_mod = match ext {
    Some(e) => e.base_color_mod
    None => ""
  }
  let base_color_decode = "var baseColor=baseColorSample.rgb" +
    base_color_factor_rgb +
    ";var alpha=baseColorSample.a" +
    base_color_factor_alpha +
    ";" +
    vertex_color_mod
  let orm_uv = match ext {
    Some(e) => e.uv_for_orm
    None => "input.uv"
  }
  let roughness_metallic = "var roughness=clamp(orm.g*material.roughnessFactor,0.0,1.0);var metallic=orm.b*material.metallicFactor;"
  let emissive_uv = match ext {
    Some(e) => e.uv_for_emissive
    None => "input.uv"
  }
  let emissive_default = if has_emissive_color || !has_emissive_texture {
    "var emissive:vec3f;"
  } else {
    "let emissive=textureSample(emissiveTexture,emissiveSampler," +
    emissive_uv +
    ").rgb;"
  }
  let occlusion_override = match ext {
    Some(e) => e.occlusion_override
    None => None
  }
  let occlusion_default = if has_reflectance_ext {
    ""
  } else {
    match occlusion_override {
      Some(text) => text
      None =>
        if has_occlusion {
          "var occlusion=orm.r;"
        } else {
          "var occlusion=1.0;"
        }
    }
  }
  let f0_default = if has_reflectance_ext {
    ""
  } else {
    "let dielectricF0=material.reflectance;var colorF0=mix(vec3<f32>(dielectricF0),baseColor,metallic);let colorF90=vec3<f32>(1.0);var surfaceAlbedo=baseColor*(1.0-dielectricF0)*(1.0-metallic);"
  }
  let light_structs = pbr_light_structs(max_lights)
  let light_block = if (has_multi_light || has_single_light) && !no_color_output {
    let light_wgsl = if has_multi_light {
      light_structs + pbr_compute_light_wgsl
    } else {
      light_structs
    }
    light_wgsl +
    " @group(0)@binding(1)var<uniform>lights:lightsUniforms;" +
    "fn mli(i:u32)->u32{return mesh.li[i/4u][i%4u];}"
  } else {
    ""
  }
  let direct_light_block = if has_multi_light {
    pbr_multi_light_loop(max_lights)
  } else if has_single_light {
    pbr_single_light_block(single_light_type)
  } else {
    "var directDiffuse=vec3<f32>(0.0);var directSpecular=vec3<f32>(0.0); /*BL*/"
  }
  let lum_spec = if has_ibl { "finalSpecularScaled" } else { "directSpecular" }
  let alpha_block = if has_alpha_blend {
    "var finalAlpha=alpha*material.materialAlpha;var luminanceOverAlpha=0.0; /*BA*/luminanceOverAlpha+=dot(" +
    lum_spec +
    ",vec3<f32>(0.2126,0.7152,0.0722));finalAlpha=saturate(finalAlpha+luminanceOverAlpha*luminanceOverAlpha); /*FA*/return vec4<f32>(color,finalAlpha);"
  } else {
    "return vec4<f32>(color,alpha*material.materialAlpha);"
  }
  let double_sided_entry = if has_double_sided {
    if no_color_output {
      "@fragment fn main(input:FragmentInput,@builtin(front_facing)frontFacing:bool){"
    } else {
      "@fragment fn main(input:FragmentInput,@builtin(front_facing)frontFacing:bool) -> @location(0) vec4<f32>{"
    }
  } else if no_color_output {
    "@fragment fn main(input:FragmentInput){"
  } else {
    "@fragment fn main(input:FragmentInput) -> @location(0) vec4<f32>{"
  }
  let double_sided_flip = if has_double_sided {
    if flat_geometric_normal {
      "if(!frontFacing){N=-N;}"
    } else {
      "if(!frontFacing){N=-N; N_geom = -N_geom;}"
    }
  } else {
    ""
  }
  let fragment_helpers = match ext {
    Some(e) => e.fragment_helpers
    None => ""
  }
  let fragment_prelude = match ext {
    Some(e) => e.fragment_prelude
    None => ""
  }
  let base_color_uv = match ext {
    Some(e) => e.uv_for_base_color
    None => "input.uv"
  }
  let spec_aa_block = if has_specular_aa { pbr_specular_aa_wgsl } else { "" }
  let fragment_template = "/*SU*/ " +
    (if esm_shadow_output {
      "struct shadowParamsUniforms { biasAndScale: vec4<f32>, depthValues: vec4<f32>, }"
    } else {
      ""
    }) +
    " /*MU*/@group(1)@binding(0)var<uniform>mesh:MeshUniforms; /*HF*/ /*FB*/ /*FI*/ " +
    pbr_brdf_wgsl +
    " " +
    "" +
    " " +
    "" +
    " " +
    "" +
    " " +
    light_block +
    " " +
    fragment_helpers +
    " " +
    double_sided_entry +
    " " +
    fragment_prelude +
    "/*SV*/let baseColorSample=textureSample(baseColorTexture,baseColorSampler," +
    base_color_uv +
    ");" +
    base_color_decode +
    " let orm=textureSample(ormTexture,ormSampler," +
    orm_uv +
    ").rgb;" +
    occlusion_default +
    " " +
    roughness_metallic +
    " " +
    emissive_default +
    " /*AT*/" +
    (if no_color_output {
      " return;"
    } else if esm_shadow_output {
      " let depthMetricSM=(input.clipPos.z+shadowParams.depthValues.x)/shadowParams.depthValues.y+shadowParams.biasAndScale.x;let depthSM=clamp(exp(-min(87.0,shadowParams.biasAndScale.z*depthMetricSM)),0.0,1.0);return vec4<f32>(depthSM,1.0,1.0,1.0);"
    } else {
      " " +
      normal_block +
      " " +
      double_sided_flip +
      " " +
      "" +
      " /*AC*/let V=normalize(scene.vEyePosition.xyz-input.worldPos);var NdotVUnclamped=dot(N,V);var NdotV=abs(NdotVUnclamped)+0.0000001;" +
      f0_default +
      " /*MF*/ " +
      pbr_roughness_wgsl +
      " " +
      spec_aa_block +
      " " +
      direct_light_block +
      " var color=directDiffuse+directSpecular+emissive; /*AI*/ /*NI*/ /*IP_BEGIN*/" +
      "" +
      " " +
      tonemap_block +
      " " +
      pbr_display_output_wgsl +
      "/*IP_END*/ /*BC*/ " +
      alpha_block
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
    base_material_ubo_fields=material_ubo_fields,
    base_bindings=bindings,
  )
}

///|
fn pbr_emissive_color_fragment(
  has_emissive_texture : Bool,
  emissive_uv : String,
) -> @shader.ShaderFragment {
  let fragment = @shader.ShaderFragment::new("emissive-color")
  fragment.ubo_fields = Some([
    @shader.UboField::new("emissiveColor", @shader.Vec3F32),
    @shader.UboField::new("_emissiveColorPad", @shader.F32),
  ])
  let code = if has_emissive_texture {
    "emissive=material.emissiveColor*textureSample(emissiveTexture,emissiveSampler," +
    emissive_uv +
    ").rgb;"
  } else {
    "emissive=material.emissiveColor;"
  }
  fragment.fragment_slots = Some(@shader.single_slot("AT", code))
  fragment
}

///|
fn pbr_alpha_test_fragment() -> @shader.ShaderFragment {
  let fragment = @shader.ShaderFragment::new("alpha-test")
  fragment.ubo_fields = Some([@shader.UboField::new("alphaCutOff", @shader.F32)])
  fragment.fragment_slots = Some(
    @shader.single_slot(
      "AT", "if(alpha*material.materialAlpha<material.alphaCutOff){discard;}",
    ),
  )
  fragment
}

///|

///|
/// Port of upstream `createReflectanceFragment(false, false, false, …)` for
/// fractional occlusion strength (`mix(1.0, sample, material.occlusionStrength)`).
fn pbr_reflectance_fragment(
  has_occlusion_uv2 : Bool,
  has_occlusion_uv2_transform : Bool,
  has_occlusion_split : Bool,
  has_uv_transform : Bool,
) -> @shader.ShaderFragment {
  let fragment = @shader.ShaderFragment::new("reflectance")
  fragment.ubo_fields = Some([
    @shader.UboField::new("occlusionStrength", @shader.F32),
    @shader.UboField::new("metallicF0Factor", @shader.F32),
    @shader.UboField::new("specularWeight", @shader.F32),
    @shader.UboField::new("_mrPad1", @shader.F32),
    @shader.UboField::new("metallicReflectanceColor", @shader.Vec3F32),
    @shader.UboField::new("_mrPad2", @shader.F32),
  ])
  let occlusion_sample = if has_occlusion_uv2 {
    let uv = if has_occlusion_uv2_transform { "occlUV" } else { "input.uv2" }
    "textureSample(occlusionTexture, occlusionSampler_, " + uv + ").r"
  } else if has_occlusion_split {
    let uv = if has_uv_transform { "occlUV" } else { "input.uv" }
    "textureSample(occlusionTexture, occlusionSampler_, " + uv + ").r"
  } else {
    "orm.r"
  }
  let f0_code = "var mrFactors=vec4<f32>(material.metallicReflectanceColor,material.metallicF0Factor);var specularWeight=material.specularWeight; let dielectricF0=material.reflectance*mrFactors.a;let surfaceReflectivityColor=mrFactors.rgb;let dielectricColorF0=vec3<f32>(dielectricF0)*surfaceReflectivityColor;let metallicColorF0=baseColor;var colorF0=mix(dielectricColorF0,metallicColorF0,metallic);let colorF90=vec3<f32>(mix(specularWeight,1.0,metallic));let surfaceAlbedo=baseColor*(vec3<f32>(1.0)-vec3<f32>(dielectricF0)*surfaceReflectivityColor)*(1.0-metallic);"
  fragment.fragment_slots = Some(
    Map([
      ("MF", f0_code),
      (
        "AT",
        "var occlusion=mix(1.0," +
        occlusion_sample +
        ",material.occlusionStrength);",
      ),
    ]),
  )
  fragment
}

///|
fn pbr_unlit_fragment(has_ibl : Bool) -> @shader.ShaderFragment {
  let fragment = @shader.ShaderFragment::new("unlit")
  if has_ibl {
    fragment.dependencies = Some(["ibl"])
  }
  fragment.ubo_fields = Some([
    @shader.UboField::new("unlitColor", @shader.Vec3F32),
    @shader.UboField::new("_unlitColorPad", @shader.F32),
  ])
  fragment.fragment_slots = Some(
    @shader.single_slot(
      if has_ibl {
        "AI"
      } else {
        "NI"
      },
      "color=baseColor*material.unlitColor;",
    ),
  )
  fragment
}

///|
pub fn pbr_thin_instance_fragment(has_color : Bool) -> @shader.ShaderFragment {
  let fragment = @shader.ShaderFragment::new("thin-instance")
  fragment.alpha_blend = Some(has_color)
  let attrs : Array[@shader.VertexAttribute] = [
    @shader.VertexAttribute::new(
      "world0",
      "vec4<f32>",
      @gpu.VertexFormat::Float32X4,
      64L,
      step_mode=@gpu.VertexStepMode::Instance,
      buffer_group="ti-matrix",
      offset=0L,
    ),
    @shader.VertexAttribute::new(
      "world1",
      "vec4<f32>",
      @gpu.VertexFormat::Float32X4,
      64L,
      step_mode=@gpu.VertexStepMode::Instance,
      buffer_group="ti-matrix",
      offset=16L,
    ),
    @shader.VertexAttribute::new(
      "world2",
      "vec4<f32>",
      @gpu.VertexFormat::Float32X4,
      64L,
      step_mode=@gpu.VertexStepMode::Instance,
      buffer_group="ti-matrix",
      offset=32L,
    ),
    @shader.VertexAttribute::new(
      "world3",
      "vec4<f32>",
      @gpu.VertexFormat::Float32X4,
      64L,
      step_mode=@gpu.VertexStepMode::Instance,
      buffer_group="ti-matrix",
      offset=48L,
    ),
  ]
  if has_color {
    attrs.push(
      @shader.VertexAttribute::new(
        "instanceColor",
        "vec4<f32>",
        @gpu.VertexFormat::Float32X4,
        16L,
        step_mode=@gpu.VertexStepMode::Instance,
        buffer_group="ti-color",
        offset=0L,
      ),
    )
    fragment.varyings = Some([
      @shader.Varying::new("vInstanceColor", "vec4<f32>"),
    ])
  }
  fragment.vertex_attributes = Some(attrs)
  let slots : Map[String, String] = Map([
    (
      "VW", "let instanceWorld=mat4x4<f32>(world0,world1,world2,world3);finalWorld=mesh.world*instanceWorld;",
    ),
    ("VB", if has_color { "out.vInstanceColor=instanceColor;" } else { "" }),
  ])
  fragment.vertex_slots = Some(slots)
  if has_color {
    fragment.fragment_slots = Some(
      @shader.single_slot(
        "AT", "baseColor*=input.vInstanceColor.rgb;alpha*=input.vInstanceColor.a;",
      ),
    )
  }
  fragment
}

///|
/// Composes the PBR vertex/fragment shader for the given feature bits and
/// optional mesh features (tangent/UV2/vertex color/thin instances).
pub fn compose_pbr_shader(
  features : Int32,
  features2 : Int32,
  light_mode : Int32,
  single_light_type : String,
  mesh_features? : Int32,
  uv2_mask? : Int32,
  max_lights? : Int32,
  scene_features? : Int32,
  soft_transparent? : Bool,
  shadow_slots? : Array[ShadowSlot],
) -> @shader.ComposedShader {
  let light_cap = max_lights.unwrap_or(@shader.max_lights())
  let sf = scene_features.unwrap_or(0)
  let mf = mesh_features.unwrap_or(0)
  let uv2 = uv2_mask.unwrap_or(0)
  let has_morph = (mf & MSH_HAS_MORPH_TARGETS) != 0
  let template = create_pbr_template(
    features, features2, mf, uv2, light_mode, single_light_type, light_cap, sf, has_morph,
  )
  let fragments : Array[@shader.ShaderFragment] = []
  if has_morph {
    fragments.push(create_morph_fragment())
  }
  if (mf & MSH_HAS_SKELETON) != 0 && (mf & MSH_HAS_THIN_INSTANCES) == 0 {
    fragments.push(
      create_skeleton_fragment((mf & MSH_HAS_SKELETON_8) != 0, false),
    )
  }
  if (features & PBR_HAS_EMISSIVE_COLOR) != 0 {
    let emissive_uv = if (features2 & PBR2_HAS_UV_TRANSFORM) != 0 {
      "emissiveUV"
    } else if (mf & MSH_HAS_UV2) != 0 && (uv2 & 8) != 0 {
      "input.uv2"
    } else {
      "input.uv"
    }
    fragments.push(
      pbr_emissive_color_fragment(
        (features & PBR_HAS_EMISSIVE) != 0,
        emissive_uv,
      ),
    )
  }
  if (features & PBR_HAS_ALPHA_TEST) != 0 {
    fragments.push(pbr_alpha_test_fragment())
  }
  if (features2 & PBR2_HAS_REFLECTANCE_FACTORS) != 0 {
    let has_uv_transform = (features2 & PBR2_HAS_UV_TRANSFORM) != 0
    let has_occlusion_uv2 = (features & PBR_HAS_OCCLUSION) != 0 &&
      (mf & MSH_HAS_UV2) != 0 &&
      (uv2 & 32) != 0
    fragments.push(
      pbr_reflectance_fragment(
        has_occlusion_uv2,
        has_occlusion_uv2 && has_uv_transform,
        (features2 & PBR2_OCCL_UV_SPLIT) != 0,
        has_uv_transform,
      ),
    )
  }
  if (sf & PBR_HAS_ENV) != 0 {
    fragments.push(pbr_ibl_fragment((features & PBR_HAS_NORMAL_MAP) != 0))
  }
  if (features2 & PBR2_HAS_UNLIT) != 0 {
    fragments.push(pbr_unlit_fragment((sf & PBR_HAS_ENV) != 0))
  }
  if (mf & MSH_HAS_THIN_INSTANCES) != 0 {
    let has_color = (mf & MSH_HAS_INSTANCE_COLOR) != 0
    fragments.push(pbr_thin_instance_fragment(has_color))
  }
  let caster = (features2 & (PBR2_NO_COLOR_OUTPUT | PBR2_ESM_SHADOW_OUTPUT)) !=
    0
  if soft_transparent.unwrap_or(false) && caster {
    fragments.push(pbr_soft_transparent_shadow_fragment())
  }
  let slots = match shadow_slots {
    Some(s) => s
    None => []
  }
  if slots.length() > 0 && !caster {
    fragments.push(create_shadow_fragment("pbr-shadow", slots, true))
  }
  let composed = try! @shader.compose_shader(template, fragments)
  @shader.apply_post_compose(composed, fragments)
}
