// GPU picking WGSL generator: non-deformed basic/detailed shaders plus the
// upstream group(3) deformed projection shaders.

///|
fn picking_shader_source(thin : Bool, detailed : Bool) -> String {
  let enable = if detailed { "enable primitive_index;\n" } else { "" }
  let local_decl = if detailed { ",localPos:vec3f" } else { "" }
  let local_set = if detailed { "out.localPos=position;" } else { "" }
  let prim_param = if detailed {
    ",@builtin(primitive_index) primitiveIndex:u32"
  } else {
    ""
  }
  let detail_decl = if detailed { ",@location(2) detail:vec4u" } else { "" }
  let detail_out = if detailed {
    ",vec4u(primitiveIndex,bitcast<u32>(input.localPos.x),bitcast<u32>(input.localPos.y),bitcast<u32>(input.localPos.z))"
  } else {
    ""
  }
  let fragment = "struct VsOut{@builtin(position) p:vec4f,@location(0) @interpolate(flat) pickId:u32,@location(1) worldPos:vec3f,@location(2) @interpolate(flat) thinInstanceIndex:u32,@location(3) @interpolate(flat) hasThinInstance:u32,@location(4) @interpolate(flat) instanceExtras:vec4f,@location(5) @interpolate(flat) excluded:u32" +
    local_decl +
    "};struct FsOut{@location(0) color:vec4f,@location(1) depth:f32" +
    detail_decl +
    "};@fragment fn fs(input:VsOut" +
    prim_param +
    ")->FsOut{if(input.excluded!=0u){discard;}let id=input.pickId;let r=f32((id>>16u)&0xFFu)/255.0;let g=f32((id>>8u)&0xFFu)/255.0;let b=f32(id&0xFFu)/255.0;return FsOut(vec4f(r,g,b,1.0),input.p.z" +
    detail_out +
    ");}"
  let scene = "struct SceneUniforms{viewProjection:mat4x4f,fragmentCoord:vec2f,};@group(0) @binding(0) var<uniform> scene:SceneUniforms;"
  let params = "@location(0) position:vec3f"
  let transform = "var vertexPos=position;"
  if thin {
    enable +
    scene +
    "struct TIMeshUniforms{world:mat4x4f,baseMeshPickId:u32,excludedThinInstanceStart:u32,excludedThinInstanceCount:u32,};@group(1) @binding(0) var<uniform> tiMesh:TIMeshUniforms;@group(1) @binding(1) var<storage, read> instances:array<mat4x4f>;" +
    fragment +
    "@vertex fn vs(" +
    params +
    ",@builtin(instance_index) instanceIndex:u32)->VsOut{let packed=instances[instanceIndex];let instanceWorld=mat4x4f(vec4f(packed[0].xyz,0.0),vec4f(packed[1].xyz,0.0),vec4f(packed[2].xyz,0.0),vec4f(packed[3].xyz,1.0));let world=tiMesh.world*instanceWorld;" +
    transform +
    "let extras=vec4f(packed[0].w,packed[1].w,packed[2].w,packed[3].w);let baseWorld=(world*vec4f(vertexPos,1.0)).xyz;var out:VsOut;out.p=scene.viewProjection*vec4f(baseWorld,1.0);out.pickId=tiMesh.baseMeshPickId+instanceIndex;out.worldPos=baseWorld;out.thinInstanceIndex=instanceIndex;out.hasThinInstance=1u;out.instanceExtras=extras;let excludedOffset=instanceIndex-tiMesh.excludedThinInstanceStart;out.excluded=select(0u,1u,tiMesh.excludedThinInstanceCount>0u&&instanceIndex>=tiMesh.excludedThinInstanceStart&&excludedOffset<tiMesh.excludedThinInstanceCount);" +
    local_set +
    "return out;}"
  } else {
    enable +
    scene +
    "struct MeshUniforms{world:mat4x4f,pickId:u32,};@group(1) @binding(0) var<uniform> mesh:MeshUniforms;" +
    fragment +
    "@vertex fn vs(" +
    params +
    ")->VsOut{" +
    transform +
    "let wp=(mesh.world*vec4f(vertexPos,1.0)).xyz;var out:VsOut;out.p=scene.viewProjection*vec4f(wp,1.0);out.pickId=mesh.pickId;out.worldPos=wp;out.thinInstanceIndex=0xffffffffu;out.hasThinInstance=0u;out.instanceExtras=vec4f(0.0);out.excluded=0u;" +
    local_set +
    "return out;}"
  }
}

// ── Deformed picking projection (pinned upstream
// picking/deform-picking-projection.ts + picking/picking-advanced-shader.ts) ──
// Deformed variants share upstream's group(3) projection slot, exact WGSL and
// vertex layouts; group(2) is an empty filler bind group.

///|
let pick_morph_structs : String = "struct morphUniforms{count:u32,vertexCount:u32,_p0:u32,_p1:u32,weights:array<f32>,}struct morphDeltasUniforms{d:array<f32>,}"

///|
let pick_morph_position_code : String = "var morphedPos=position;for(var i=0u;i<morph.count;i=i+1u){let b=(i*morph.vertexCount+vertexIndex)*6u;morphedPos=morphedPos+morph.weights[i]*vec3<f32>(morphDeltas.d[b],morphDeltas.d[b+1u],morphDeltas.d[b+2u]);}"

///|
let pick_bone_influence_wgsl : String = "var influence:mat4x4<f32> =readMatrixFromRawSampler(boneSampler,f32(joints[0]))*weights[0];influence = influence +readMatrixFromRawSampler(boneSampler,f32(joints[1]))*weights[1];influence = influence +readMatrixFromRawSampler(boneSampler,f32(joints[2]))*weights[2];influence = influence +readMatrixFromRawSampler(boneSampler,f32(joints[3]))*weights[3];"

///|
let pick_bone_influence8_wgsl : String = " influence = influence +readMatrixFromRawSampler(boneSampler,f32(joints1[0]))*weights1[0];influence = influence +readMatrixFromRawSampler(boneSampler,f32(joints1[1]))*weights1[1];influence = influence +readMatrixFromRawSampler(boneSampler,f32(joints1[2]))*weights1[2];influence = influence +readMatrixFromRawSampler(boneSampler,f32(joints1[3]))*weights1[3];"

///|
let pick_bone_helpers_wgsl : String = "fn readMatrixFromRawSampler(smp:texture_2d<f32>,index:f32)->mat4x4<f32>{let offset=i32(index)*4;let m0=textureLoad(smp,vec2<i32>(offset+0,0),0);let m1=textureLoad(smp,vec2<i32>(offset+1,0),0);let m2=textureLoad(smp,vec2<i32>(offset+2,0),0);let m3=textureLoad(smp,vec2<i32>(offset+3,0),0);return mat4x4f(m0,m1,m2,m3);}"

///|
fn pick_deform_skinning_code(has8 : Bool, world_expr : String) -> String {
  let mut code = pick_bone_influence_wgsl
  if has8 {
    code = code + pick_bone_influence8_wgsl
  }
  code + " finalWorld= " + world_expr + " *influence;"
}

///|
fn pick_deform_declarations(skeleton : Bool, morph : Bool) -> String {
  let parts : Array[String] = []
  if skeleton {
    parts.push(pick_bone_helpers_wgsl)
    parts.push("@group(3)@binding(0)var boneSampler:texture_2d<f32>;")
  }
  if morph {
    let base = if skeleton { 1 } else { 0 }
    parts.push(pick_morph_structs)
    parts.push(
      "@group(3)@binding(" +
      base.to_string() +
      ")var<storage,read>morphDeltas:morphDeltasUniforms;",
    )
    parts.push(
      "@group(3)@binding(" +
      (base + 1).to_string() +
      ")var<storage,read>morph:morphUniforms;",
    )
  }
  join_pick_parts(parts, "\n")
}

///|
fn pick_deform_inputs(skeleton : Bool, has8 : Bool, morph : Bool) -> String {
  let mut source = ""
  if skeleton {
    source += ", @location(1) joints: vec4<u32>, @location(2) weights: vec4<f32>"
    if has8 {
      source += ", @location(3) joints1: vec4<u32>, @location(4) weights1: vec4<f32>"
    }
  }
  if morph {
    source += ", @builtin(vertex_index) vertexIndex: u32"
  }
  source
}

///|
fn pick_deform_body(
  skeleton : Bool,
  has8 : Bool,
  morph : Bool,
  world_expr : String,
) -> String {
  let parts : Array[String] = []
  if morph {
    parts.push(pick_morph_position_code)
  }
  if skeleton {
    parts.push("var finalWorld= " + world_expr + ";")
    parts.push(pick_deform_skinning_code(has8, world_expr))
  }
  let transform = if skeleton { "finalWorld" } else { world_expr }
  parts.push("let projectedTransform= " + transform + ";")
  let pos_expr = if morph { "morphedPos" } else { "position" }
  parts.push(
    "let projectedWorld=(" + transform + " *vec4f(" + pos_expr + ",1.0)).xyz;",
  )
  join_pick_parts(parts, "\n")
}

///|
fn join_pick_parts(parts : Array[String], sep : String) -> String {
  let mut out = ""
  for i, p in parts {
    if i > 0 {
      out += sep
    }
    out += p
  }
  out
}

///|
/// Byte-identical port of upstream `pickingShaderVariantSource(thin, {
///   detailed, _vertexProjection: projection.shader })` for deform projections.
fn picking_deform_shader_source(
  thin : Bool,
  detailed : Bool,
  morph : Bool,
  skeleton : Bool,
  has8 : Bool,
) -> String {
  let scene = "struct SceneUniforms{viewProjection:mat4x4f,fragmentCoord:vec2f,};@group(0)@binding(0)var<uniform>scene:SceneUniforms;"
  let input_structs = "struct PickDiscardInput{worldPos:vec3f,fragmentCoord:vec2f,pickId:u32,thinInstanceIndex:u32,hasThinInstance:u32,instanceExtras:vec4f,};struct PickWorldInput{worldPos:vec3f,localPos:vec3f,basis0:vec3f,basis1:vec3f,basis2:vec3f,origin:vec3f,instanceExtras:vec4f,thinInstanceIndex:u32,hasThinInstance:u32,vertexData:vec4f,};"
  let discard_wgsl = "fn shouldDiscardPick(input:PickDiscardInput)->bool{return false;}"
  let adjust_wgsl = "fn adjustPickWorld(input:PickWorldInput)->vec3f{return input.worldPos;}"
  let local_varying = if detailed {
    "@location(7) localPos: vec3f,"
  } else {
    ""
  }
  let detail_target = if detailed { "@location(2) detail: vec4u," } else { "" }
  let prim_param = if detailed {
    ", @builtin(primitive_index) primitiveIndex: u32"
  } else {
    ""
  }
  let detail_out = if detailed {
    ", vec4u(primitiveIndex, bitcast<u32>(input.localPos.x), bitcast<u32>(input.localPos.y), bitcast<u32>(input.localPos.z))"
  } else {
    ""
  }
  let fragment = "struct VsOut{@builtin(position)p:vec4f,@location(0)@interpolate(flat)pickId:u32,@location(1)worldPos:vec3f,@location(2)@interpolate(flat)thinInstanceIndex:u32,@location(3)@interpolate(flat)hasThinInstance:u32,@location(4)@interpolate(flat)instanceExtras:vec4f, @location(6)@interpolate(flat)excluded:u32," +
    local_varying +
    "};struct FsOut{@location(0)color:vec4f,@location(1)depth:f32," +
    detail_target +
    "};@fragment fn fs(input:VsOut" +
    prim_param +
    ")->FsOut{if(input.excluded!=0u){discard;}if(shouldDiscardPick(PickDiscardInput(input.worldPos,scene.fragmentCoord,input.pickId,input.thinInstanceIndex,input.hasThinInstance,input.instanceExtras))){discard;}let id=input.pickId;let r=f32((id>>16u)&0xFFu)/255.0;let g=f32((id>>8u)&0xFFu)/255.0;let b=f32(id&0xFFu)/255.0;return FsOut(vec4f(r,g,b,1.0),input.p.z" +
    detail_out +
    ");}"
  let decls = pick_deform_declarations(skeleton, morph)
  let enable_str = if detailed { "enable primitive_index;" } else { "" }
  let shared = " " +
    enable_str +
    " " +
    scene +
    " " +
    input_structs +
    "  " +
    discard_wgsl +
    " " +
    adjust_wgsl +
    " " +
    decls +
    " " +
    fragment
  let local_set = if detailed { "out.localPos = position;" } else { "" }
  if !thin {
    let inputs = pick_deform_inputs(skeleton, has8, morph)
    let body = pick_deform_body(skeleton, has8, morph, "mesh.world")
    return " " +
      shared +
      " struct MeshUniforms{world:mat4x4f,pickId:u32,};@group(1)@binding(0)var<uniform>mesh:MeshUniforms;@vertex fn vs(@location(0)position:vec3f" +
      inputs +
      ")->VsOut{var out:VsOut;let vertexPayload= vec4f(0.0);let baseWorld=(mesh.world*vec4f(position,1.0)).xyz;" +
      body +
      " let wp=adjustPickWorld(PickWorldInput(projectedWorld,position,projectedTransform[0].xyz,projectedTransform[1].xyz,projectedTransform[2].xyz,projectedTransform[3].xyz,vec4f(0.0),0xffffffffu,0u,vertexPayload));out.p=scene.viewProjection*vec4f(wp,1.0);out.pickId=mesh.pickId;out.worldPos=wp;out.thinInstanceIndex=0xffffffffu;out.hasThinInstance=0u;out.instanceExtras=vec4f(0.0);out.excluded=0u;" +
      local_set +
      "  return out;}"
  }
  let inputs = pick_deform_inputs(skeleton, has8, morph)
  let body = pick_deform_body(skeleton, has8, morph, "world")
  " " +
  shared +
  " struct TIMeshUniforms{world:mat4x4f,baseMeshPickId:u32,excludedThinInstanceStart:u32,excludedThinInstanceCount:u32,};@group(1)@binding(0)var<uniform>tiMesh:TIMeshUniforms;@group(1)@binding(1)var<storage,read>instances:array<mat4x4f>;@vertex fn vs(@location(0)position:vec3f" +
  inputs +
  ",@builtin(instance_index)instanceIndex:u32)->VsOut{let packed=instances[instanceIndex];let instanceWorld=mat4x4f(vec4f(packed[0].xyz,0.0),vec4f(packed[1].xyz,0.0),vec4f(packed[2].xyz,0.0),vec4f(packed[3].xyz,1.0),);let world=tiMesh.world*instanceWorld;let extras=vec4f(packed[0].w,packed[1].w,packed[2].w,packed[3].w);let baseWorld=(world*vec4f(position,1.0)).xyz;" +
  body +
  " let wp=adjustPickWorld(PickWorldInput(projectedWorld,position,projectedTransform[0].xyz,projectedTransform[1].xyz,projectedTransform[2].xyz,projectedTransform[3].xyz,extras,instanceIndex,1u,vec4f(0.0)));var out:VsOut;out.p=scene.viewProjection*vec4f(wp,1.0);out.pickId=tiMesh.baseMeshPickId+instanceIndex;out.worldPos=wp;out.thinInstanceIndex=instanceIndex;out.hasThinInstance=1u;out.instanceExtras=extras;let excludedOffset=instanceIndex-tiMesh.excludedThinInstanceStart;out.excluded=select(0u,1u,tiMesh.excludedThinInstanceCount>0u&&instanceIndex>=tiMesh.excludedThinInstanceStart&&excludedOffset<tiMesh.excludedThinInstanceCount);" +
  local_set +
  "  return out;}"
}
