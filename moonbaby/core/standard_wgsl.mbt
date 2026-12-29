// moonbaby's self-written Standard material WGSL (S3). Upstream composes its
// standard shader from `standard-template.ts` plus a composer; moonbaby ships
// a hand-written variant with the same lighting formulas (see
// docs/divergences.md). Bind groups follow upstream: group 0 = scene + lights,
// group 1 = per-mesh mesh + material UBOs (+ diffuse texture/sampler when the
// material is textured).

///|
let standard_wgsl_common_prelude : String =
  #|struct SceneUniforms { viewProjection: mat4x4<f32>, vEyePosition: vec4<f32>, }
  #|struct LightEntry { vLightData: vec4<f32>, vLightDiffuse: vec4<f32>, vLightSpecular: vec4<f32>, vLightDirection: vec4<f32>, }
  #|struct MatUniforms { dc: vec4<f32>, sc: vec4<f32>, ec: vec4<f32>, ac: vec4<f32>, uv_m: vec4<f32>, uv_t: vec4<f32>, }
  #|@group(0) @binding(0) var<uniform> scene: SceneUniforms;
  #|@group(1) @binding(0) var<uniform> mesh: MeshUniforms;
  #|@group(1) @binding(1) var<uniform> mat: MatUniforms;
  #|fn mli(i: u32) -> u32 { return mesh.li[i / 4u][i % 4u]; }

///|
let standard_wgsl_texture_bindings : String =
  #|@group(1) @binding(2) var diffuseTex: texture_2d<f32>;
  #|@group(1) @binding(3) var diffuseSampler: sampler;

///|
let standard_wgsl_vertex_plain : String =
  #|@vertex fn vs_main(@location(0) position: vec3<f32>, @location(1) normal: vec3<f32>) -> VertexOutput {
  #|  var out: VertexOutput;
  #|  let worldPos4 = mesh.world * vec4<f32>(position, 1.0);
  #|  out.vp = worldPos4.xyz;
  #|  let normalWorld = mat3x3<f32>(mesh.world[0].xyz, mesh.world[1].xyz, mesh.world[2].xyz);
  #|  out.vn = normalize(normalWorld * normal);
  #|  out.clipPos = scene.viewProjection * worldPos4;
  #|  return out;
  #|}

///|
let standard_wgsl_vertex_textured : String =
  #|@vertex fn vs_main(@location(0) position: vec3<f32>, @location(1) normal: vec3<f32>, @location(2) uv: vec2<f32>) -> VertexOutput {
  #|  var out: VertexOutput;
  #|  let worldPos4 = mesh.world * vec4<f32>(position, 1.0);
  #|  out.vp = worldPos4.xyz;
  #|  let normalWorld = mat3x3<f32>(mesh.world[0].xyz, mesh.world[1].xyz, mesh.world[2].xyz);
  #|  out.vn = normalize(normalWorld * normal);
  #|  out.vu = vec2<f32>(dot(mat.uv_m.xy, uv), dot(mat.uv_m.zw, uv)) + mat.uv_t.xy;
  #|  out.clipPos = scene.viewProjection * worldPos4;
  #|  return out;
  #|}

///|
let standard_wgsl_output_plain : String =
  #|struct VertexOutput {
  #|  @builtin(position) clipPos: vec4<f32>,
  #|  @location(0) vp: vec3<f32>,
  #|  @location(1) vn: vec3<f32>,
  #|}

///|
let standard_wgsl_output_textured : String =
  #|struct VertexOutput {
  #|  @builtin(position) clipPos: vec4<f32>,
  #|  @location(0) vp: vec3<f32>,
  #|  @location(1) vn: vec3<f32>,
  #|  @location(2) vu: vec2<f32>,
  #|}

///|
let standard_wgsl_base_color_plain : String =
  #|  if (mat.dc.a < mat.ac.w) { discard; }
  #|  let baseColor = vec3<f32>(1.0, 1.0, 1.0);

///|
let standard_wgsl_base_color_textured : String =
  #|  let _ds = textureSample(diffuseTex, diffuseSampler, input.vu);
  #|  if (_ds.a < mat.ac.w) { discard; }
  #|  let baseColor = _ds.rgb;

///|
fn standard_wgsl_lit_fragment(textured : Bool, max_lights : Int32) -> String {
  let header =
    #|@fragment fn fs_main(input: VertexOutput) -> @location(0) vec4<f32> {
    #|  let normalW = normalize(input.vn);
    #|  let viewDirectionW = normalize(scene.vEyePosition.xyz - input.vp);
  let base_color = if textured {
    standard_wgsl_base_color_textured
  } else {
    standard_wgsl_base_color_plain
  }
  let body =
    #|  var diffuseBase = vec3<f32>(0.0, 0.0, 0.0);
    #|  var specularBase = vec3<f32>(0.0, 0.0, 0.0);
    #|  let lc = min(mesh.lc & 255u, MAXLIGHTSU);
    #|  for (var li = 0u; li < lc; li = li + 1u) {
    #|    let L = lights.lights[mli(li)];
    #|    let t = u32(L.vLightData.w);
    #|    if (t == 3u) {
    #|      let nl = 0.5 + 0.5 * dot(normalW, normalize(L.vLightData.xyz));
    #|      let diff = mix(L.vLightDirection.xyz, L.vLightDiffuse.rgb, nl);
    #|      let h = normalize(viewDirectionW + normalize(L.vLightData.xyz));
    #|      let s = pow(max(0.0, dot(normalW, h)), max(1.0, mat.sc.a));
    #|      diffuseBase = diffuseBase + diff;
    #|      specularBase = specularBase + s * L.vLightSpecular.rgb;
    #|    } else {
    #|      var lv = vec3<f32>(0.0, 0.0, 0.0);
    #|      var a = 1.0;
    #|      if (t == 1u) {
    #|        lv = normalize(-L.vLightData.xyz);
    #|      } else {
    #|        let d = L.vLightData.xyz - input.vp;
    #|        a = max(0.0, 1.0 - length(d) / L.vLightDiffuse.a);
    #|        lv = normalize(d);
    #|        if (t == 2u) {
    #|          let c = max(0.0, dot(L.vLightDirection.xyz, -lv));
    #|          if (c >= L.vLightDirection.w) {
    #|            a = a * max(0.0, pow(c, L.vLightSpecular.a));
    #|          } else {
    #|            a = 0.0;
    #|          }
    #|        }
    #|      }
    #|      let nl = max(0.0, dot(normalW, lv));
    #|      let diff = nl * L.vLightDiffuse.rgb * a;
    #|      let h = normalize(viewDirectionW + lv);
    #|      var s = max(0.0, dot(normalW, h));
    #|      s = pow(s, max(1.0, mat.sc.a));
    #|      diffuseBase = diffuseBase + diff;
    #|      specularBase = specularBase + s * L.vLightSpecular.rgb * a;
    #|    }
    #|  }
    #|  let finalDiffuse = clamp(diffuseBase * mat.dc.rgb + mat.ec.rgb + mat.ac.rgb, vec3<f32>(0.0), vec3<f32>(1.0)) * baseColor;
    #|  let finalSpecular = specularBase * mat.sc.rgb;
    #|  return vec4<f32>(max(finalDiffuse + finalSpecular, vec3<f32>(0.0)), mat.dc.a);
    #|}
  header +
  "\n" +
  base_color +
  "\n" +
  body.replace(old="MAXLIGHTSU", new=max_lights.to_string() + "u")
}

///|
fn standard_wgsl_unlit_fragment(textured : Bool) -> String {
  let header =
    #|@fragment fn fs_main(input: VertexOutput) -> @location(0) vec4<f32> {
    #|  let _unused = input.vn;
  let textured_body =
    #|  let _ds = textureSample(diffuseTex, diffuseSampler, input.vu);
    #|  if (_ds.a < mat.ac.w) { discard; }
    #|  return vec4<f32>(clamp(mat.ec.rgb * mat.dc.rgb, vec3<f32>(0.0), vec3<f32>(1.0)) * _ds.rgb, mat.dc.a);
    #|}
  let plain_body =
    #|  if (mat.dc.a < mat.ac.w) { discard; }
    #|  return vec4<f32>(clamp(mat.ec.rgb * mat.dc.rgb, vec3<f32>(0.0), vec3<f32>(1.0)), mat.dc.a);
    #|}
  let body = if textured { textured_body } else { plain_body }
  header + "\n" + body
}

///|
/// The standard-material WGSL for one pipeline variant. `textured` selects the
/// uv-sampling variant (diffuse texture + uv vertex input), `disable_lighting`
/// the unlit variant, and `max_lights` the lights array length.
fn standard_wgsl(
  disable_lighting : Bool,
  textured : Bool,
  max_lights : Int32,
) -> String {
  let lights_struct = "struct LightsUniforms { count: u32, _p0: u32, _p1: u32, _p2: u32, lights: array<LightEntry, " +
    max_lights.to_string() +
    ">, }\n"
  let mesh_struct = "struct MeshUniforms { world: mat4x4<f32>, lc: u32, li: array<vec4<u32>, " +
    ((max_lights + 3) / 4).to_string() +
    ">, }\n"
  let prelude = standard_wgsl_common_prelude +
    mesh_struct +
    lights_struct +
    "@group(0) @binding(1) var<uniform> lights: LightsUniforms;\n"
  let output = if textured {
    standard_wgsl_output_textured
  } else {
    standard_wgsl_output_plain
  }
  let texture_bindings = if textured {
    standard_wgsl_texture_bindings
  } else {
    ""
  }
  let vertex = if textured {
    standard_wgsl_vertex_textured
  } else {
    standard_wgsl_vertex_plain
  }
  let fragment = if disable_lighting {
    standard_wgsl_unlit_fragment(textured)
  } else {
    standard_wgsl_lit_fragment(textured, max_lights)
  }
  prelude + texture_bindings + "\n" + output + "\n" + vertex + "\n" + fragment
}
