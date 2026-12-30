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
}

///|
fn pbr_template_ext(
  has_uv_transform : Bool,
  has_any_normal : Bool,
  has_emissive_texture : Bool,
) -> PbrTemplateExt {
  let extra_material_ubo_fields : Array[@shader.UboField] = []
  let mut helper = ""
  let mut prelude = ""
  let mut uv_for_base_color = "input.uv"
  let mut uv_for_normal = "input.uv"
  let mut uv_for_orm = "input.uv"
  let mut uv_for_emissive = "input.uv"
  if has_uv_transform {
    helper = "fn txfUV(uv:vec2<f32>,m:vec4<f32>,t:vec2<f32>)->vec2<f32>{return vec2<f32>(dot(m.xy,uv),dot(m.zw,uv))+t;}"
    extra_material_ubo_fields.push(
      @shader.UboField::new("baseColorUVm", @shader.Vec4F32),
    )
    extra_material_ubo_fields.push(
      @shader.UboField::new("baseColorUVt", @shader.Vec4F32),
    )
    if has_any_normal {
      extra_material_ubo_fields.push(
        @shader.UboField::new("normalUVm", @shader.Vec4F32),
      )
      extra_material_ubo_fields.push(
        @shader.UboField::new("normalUVt", @shader.Vec4F32),
      )
    }
    extra_material_ubo_fields.push(
      @shader.UboField::new("ormUVm", @shader.Vec4F32),
    )
    extra_material_ubo_fields.push(
      @shader.UboField::new("ormUVt", @shader.Vec4F32),
    )
    if has_emissive_texture {
      extra_material_ubo_fields.push(
        @shader.UboField::new("emissiveUVm", @shader.Vec4F32),
      )
      extra_material_ubo_fields.push(
        @shader.UboField::new("emissiveUVt", @shader.Vec4F32),
      )
    }
    prelude = "let baseColorUV=txfUV(input.uv,material.baseColorUVm,material.baseColorUVt.xy);"
    if has_any_normal {
      prelude += "let normalUV=txfUV(input.uv,material.normalUVm,material.normalUVt.xy);"
    }
    prelude += "let ormUV=txfUV(input.uv,material.ormUVm,material.ormUVt.xy);"
    if has_emissive_texture {
      prelude += "let emissiveUV=txfUV(input.uv,material.emissiveUVm,material.emissiveUVt.xy);"
    }
    uv_for_base_color = "baseColorUV"
    uv_for_normal = "normalUV"
    uv_for_orm = "ormUV"
    uv_for_emissive = "emissiveUV"
  }
  {
    extra_material_ubo_fields,
    fragment_helpers: helper,
    fragment_prelude: prelude,
    uv_for_base_color,
    uv_for_normal,
    uv_for_orm,
    uv_for_emissive,
    base_color_mod: "",
    normal_scale_mod: "let scaledNormal = vec3<f32>(normalMapRaw.xy * material.normalScale, normalMapRaw.z);\n",
  }
}

///|
fn create_pbr_template(
  features : Int32,
  features2 : Int32,
  light_mode : Int32,
  single_light_type : String,
  max_lights : Int32,
  scene_features : Int32,
) -> @shader.ShaderTemplate {
  let has = fn(bit : Int32) { (features & bit) != 0 }
  let has_ibl = (scene_features & PBR_HAS_ENV) != 0
  let has_tonemap = (scene_features & PBR_HAS_TONEMAP) != 0
  let tonemap_block = if has_tonemap {
    standard_tone_mapping_call_wgsl
  } else {
    pbr_exposure_wgsl
  }
  let has_single_light = light_mode == 1
  let has_multi_light = light_mode == 2
  let has_normal = has(PBR_HAS_NORMAL_MAP)
  let has_emissive_texture = has(PBR_HAS_EMISSIVE)
  let has_emissive_color = has(PBR_HAS_EMISSIVE_COLOR)
  let has_double_sided = has(PBR_HAS_DOUBLE_SIDED)
  let has_alpha_blend = has(PBR_HAS_ALPHA_BLEND)
  let has_base_color_factor = (features2 & PBR2_HAS_BASE_COLOR_FACTOR) != 0
  let has_occlusion = has(PBR_HAS_OCCLUSION)
  let has_uv_transform = (features2 & PBR2_HAS_UV_TRANSFORM) != 0
  let ext = if has_uv_transform {
    Some(pbr_template_ext(has_uv_transform, has_normal, has_emissive_texture))
  } else {
    None
  }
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
  attrs.push(
    @shader.VertexAttribute::new(
      "uv",
      "vec2<f32>",
      @gpu.VertexFormat::Float32X2,
      8L,
    ),
  )
  let varyings = [
    @shader.Varying::new("worldPos", "vec3<f32>"),
    @shader.Varying::new("worldNormal", "vec3<f32>"),
  ]
  varyings.push(@shader.Varying::new("uv", "vec2<f32>"))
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
  if has_emissive_texture {
    bindings.push(@shader.BindingDecl::texture_2d("emissiveTexture", 2))
    bindings.push(@shader.BindingDecl::sampler("emissiveSampler", 2))
  }
  let vertex_template = "/*SU*/ /*MU*/@group(1)@binding(0)var<uniform>mesh:MeshUniforms; /*VH*/ /*VD*/ /*VO*/@vertex fn main( /*VP*/)->VertexOutput{var out:VertexOutput; /*VR*/var finalWorld=mesh.world; /*VW*/let worldPos4=finalWorld*vec4<f32>(position,1.0);out.worldPos=worldPos4.xyz;out.clipPos=scene.viewProjection*worldPos4;out.worldNormal=(finalWorld*vec4<f32>(normalize(normal),0.0)).xyz; out.uv=uv;/*VB*/return out;}"
  let normal_uv = match ext {
    Some(e) => e.uv_for_normal
    None => "input.uv"
  }
  let normal_scale_mod = match ext {
    Some(e) => e.normal_scale_mod
    None => ""
  }
  let normal_ref_ct = if normal_scale_mod.length() > 0 {
    "scaledNormalCT"
  } else {
    "normalMapSample"
  }
  let normal_block = if has_normal {
    cotangent_normal_fragment(normal_uv, normal_scale_mod, normal_ref_ct)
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
  let occlusion_default = if has_occlusion {
    "var occlusion=orm.r;"
  } else {
    "var occlusion=1.0;"
  }
  let f0_default = "let dielectricF0=material.reflectance;var colorF0=mix(vec3<f32>(dielectricF0),baseColor,metallic);let colorF90=vec3<f32>(1.0);var surfaceAlbedo=baseColor*(1.0-dielectricF0)*(1.0-metallic);"
  let light_structs = pbr_light_structs(max_lights)
  let light_block = if has_multi_light || has_single_light {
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
    "@fragment fn main(input:FragmentInput,@builtin(front_facing)frontFacing:bool) -> @location(0) vec4<f32>{"
  } else {
    "@fragment fn main(input:FragmentInput) -> @location(0) vec4<f32>{"
  }
  let double_sided_flip = if has_double_sided {
    "if(!frontFacing){N=-N; N_geom = -N_geom;}"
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
  let fragment_template = "/*SU*/  /*MU*/@group(1)@binding(0)var<uniform>mesh:MeshUniforms; /*HF*/ /*FB*/ /*FI*/ " +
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
    " /*AT*/ " +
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
    "" +
    " " +
    direct_light_block +
    " var color=directDiffuse+directSpecular+emissive; /*AI*/ /*NI*/ /*IP_BEGIN*/" +
    "" +
    " " +
    tonemap_block +
    " " +
    pbr_display_output_wgsl +
    "/*IP_END*/ /*BC*/ " +
    alpha_block +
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
/// Composes the direct-lighting PBR vertex/fragment shader for the given
/// feature bits and light path. `light_mode`: 0 = no light, 1 = single light
/// of `single_light_type`, 2 = multi-light loop.
pub fn compose_pbr_shader(
  features : Int32,
  features2 : Int32,
  light_mode : Int32,
  single_light_type : String,
  max_lights? : Int32,
  scene_features? : Int32,
) -> @shader.ComposedShader {
  let light_cap = max_lights.unwrap_or(@shader.max_lights())
  let sf = scene_features.unwrap_or(0)
  let template = create_pbr_template(
    features, features2, light_mode, single_light_type, light_cap, sf,
  )
  let fragments : Array[@shader.ShaderFragment] = []
  if (features & PBR_HAS_EMISSIVE_COLOR) != 0 {
    let emissive_uv = if (features2 & PBR2_HAS_UV_TRANSFORM) != 0 {
      "emissiveUV"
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
  if (sf & PBR_HAS_ENV) != 0 {
    fragments.push(pbr_ibl_fragment((features & PBR_HAS_NORMAL_MAP) != 0))
  }
  let composed = try! @shader.compose_shader(template, fragments)
  @shader.apply_post_compose(composed, fragments)
}
