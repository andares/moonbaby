// moonbaby's minimal standard-material WGSL (S2). Upstream composes its
// standard shader from `standard-template.ts` plus a composer; S2 ships a
// hand-written minimal variant with the same lighting formulas (see
// docs/divergences.md). Bind groups follow upstream: group 0 = scene + lights,
// group 1 = per-mesh mesh + material UBOs.

///|
let standard_wgsl_common : String =
  #|struct SceneUniforms { viewProjection: mat4x4<f32>, vEyePosition: vec4<f32>, }
  #|struct LightEntry { vLightData: vec4<f32>, vLightDiffuse: vec4<f32>, vLightSpecular: vec4<f32>, vLightDirection: vec4<f32>, }
  #|struct LightsUniforms { count: u32, _p0: u32, _p1: u32, _p2: u32, lights: array<LightEntry, 16>, }
  #|struct MeshUniforms { world: mat4x4<f32>, lc: u32, li: array<vec4<u32>, 4>, }
  #|struct MatUniforms { dc: vec4<f32>, ec: vec4<f32>, }
  #|
  #|@group(0) @binding(0) var<uniform> scene: SceneUniforms;
  #|@group(0) @binding(1) var<uniform> lights: LightsUniforms;
  #|@group(1) @binding(0) var<uniform> mesh: MeshUniforms;
  #|@group(1) @binding(1) var<uniform> mat: MatUniforms;
  #|
  #|struct VertexOutput {
  #|  @builtin(position) clipPos: vec4<f32>,
  #|  @location(0) vp: vec3<f32>,
  #|  @location(1) vn: vec3<f32>,
  #|}
  #|
  #|fn mli(i: u32) -> u32 { return mesh.li[i / 4u][i % 4u]; }
  #|
  #|@vertex fn vs_main(@location(0) position: vec3<f32>, @location(1) normal: vec3<f32>) -> VertexOutput {
  #|  var out: VertexOutput;
  #|  let worldPos4 = mesh.world * vec4<f32>(position, 1.0);
  #|  out.vp = worldPos4.xyz;
  #|  let normalWorld = mat3x3<f32>(mesh.world[0].xyz, mesh.world[1].xyz, mesh.world[2].xyz);
  #|  out.vn = normalize(normalWorld * normal);
  #|  out.clipPos = scene.viewProjection * worldPos4;
  #|  return out;
  #|}
  #|

///|
let standard_wgsl_lit_fragment : String =
  #|@fragment fn fs_main(input: VertexOutput) -> @location(0) vec4<f32> {
  #|  let normalW = normalize(input.vn);
  #|  var diffuseBase = vec3<f32>(0.0, 0.0, 0.0);
  #|  let lc = min(mesh.lc & 255u, 16u);
  #|  for (var li = 0u; li < lc; li = li + 1u) {
  #|    let L = lights.lights[mli(li)];
  #|    let t = u32(L.vLightData.w);
  #|    if (t == 3u) {
  #|      let nl = 0.5 + 0.5 * dot(normalW, normalize(L.vLightData.xyz));
  #|      diffuseBase = diffuseBase + mix(L.vLightDirection.xyz, L.vLightDiffuse.rgb, nl);
  #|    } else if (t == 1u) {
  #|      let lv = normalize(-L.vLightData.xyz);
  #|      diffuseBase = diffuseBase + max(0.0, dot(normalW, lv)) * L.vLightDiffuse.rgb;
  #|    }
  #|  }
  #|  let finalDiffuse = clamp(diffuseBase * mat.dc.rgb + mat.ec.rgb, vec3<f32>(0.0), vec3<f32>(1.0));
  #|  return vec4<f32>(finalDiffuse, mat.dc.a);
  #|}

///|
let standard_wgsl_unlit_fragment : String =
  #|@fragment fn fs_main(input: VertexOutput) -> @location(0) vec4<f32> {
  #|  let _unused = input.vn;
  #|  let finalDiffuse = clamp(mat.ec.rgb * mat.dc.rgb, vec3<f32>(0.0), vec3<f32>(1.0));
  #|  return vec4<f32>(finalDiffuse, mat.dc.a);
  #|}

///|
/// The S2 standard-material WGSL for one lighting variant (package-private).
fn standard_wgsl(disable_lighting : Bool) -> String {
  if disable_lighting {
    standard_wgsl_common + standard_wgsl_unlit_fragment
  } else {
    standard_wgsl_common + standard_wgsl_lit_fragment
  }
}
