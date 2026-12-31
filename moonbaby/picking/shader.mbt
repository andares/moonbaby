// GPU picking WGSL generator (basic + detailed), extended with morph/skin.

///|
fn picking_vertex_inputs(morph : Bool, skeleton : Bool, has8 : Bool) -> String {
  let mut out = "@location(0) position:vec3f"
  if morph {
    out += ",@builtin(vertex_index) vertexIndex:u32"
  }
  if skeleton {
    out += ",@location(1) joints:vec4<u32>,@location(2) weights:vec4<f32>"
    if has8 {
      out += ",@location(3) joints1:vec4<u32>,@location(4) weights1:vec4<f32>"
    }
  }
  out
}

///|
fn picking_morph_helpers(base_binding : Int32) -> String {
  let bind = base_binding.to_string()
  let bind2 = (base_binding + 1).to_string()
  "struct morphUniforms{count:u32,vertexCount:u32,_p0:u32,_p1:u32,weights:array<f32>,};struct morphDeltasUniforms{d:array<f32>,};@group(1) @binding(" +
  bind +
  ") var<storage, read> morphDeltas:morphDeltasUniforms;@group(1) @binding(" +
  bind2 +
  ") var<storage, read> morph:morphUniforms;"
}

///|
fn picking_morph_code() -> String {
  "var vertexPos=position;for(var pi=0u;pi<morph.count;pi=pi+1u){let pw=morph.weights[pi];let pb=(pi*morph.vertexCount+vertexIndex)*6u;vertexPos=vertexPos+pw*vec3<f32>(morphDeltas.d[pb],morphDeltas.d[pb+1u],morphDeltas.d[pb+2u]);}"
}

///|
fn picking_skeleton_helpers(base_binding : Int32) -> String {
  let bind = base_binding.to_string()
  "@group(1) @binding(" +
  bind +
  ") var boneSampler:texture_2d<f32>;fn readMatrixFromRawSampler(smp:texture_2d<f32>,index:f32)->mat4x4<f32>{let offset=i32(index)*4;let m0=textureLoad(smp,vec2<i32>(offset+0,0),0);let m1=textureLoad(smp,vec2<i32>(offset+1,0),0);let m2=textureLoad(smp,vec2<i32>(offset+2,0),0);let m3=textureLoad(smp,vec2<i32>(offset+3,0),0);return mat4x4f(m0,m1,m2,m3);}"
}

///|
fn picking_skeleton_code(has8 : Bool) -> String {
  let base = "var skinMat=readMatrixFromRawSampler(boneSampler,f32(joints[0]))*weights[0];skinMat=skinMat+readMatrixFromRawSampler(boneSampler,f32(joints[1]))*weights[1];skinMat=skinMat+readMatrixFromRawSampler(boneSampler,f32(joints[2]))*weights[2];skinMat=skinMat+readMatrixFromRawSampler(boneSampler,f32(joints[3]))*weights[3];"
  let extra = if has8 {
    "skinMat=skinMat+readMatrixFromRawSampler(boneSampler,f32(joints1[0]))*weights1[0];skinMat=skinMat+readMatrixFromRawSampler(boneSampler,f32(joints1[1]))*weights1[1];skinMat=skinMat+readMatrixFromRawSampler(boneSampler,f32(joints1[2]))*weights1[2];skinMat=skinMat+readMatrixFromRawSampler(boneSampler,f32(joints1[3]))*weights1[3];"
  } else {
    ""
  }
  base + extra + "vertexPos=(skinMat*vec4<f32>(vertexPos,1.0)).xyz;"
}

///|
fn picking_shader_source_features(
  thin : Bool,
  detailed : Bool,
  morph : Bool,
  skeleton : Bool,
  has8 : Bool,
) -> String {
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
  let params = picking_vertex_inputs(morph, skeleton, has8)
  let first_base = if thin { 2 } else { 1 }
  let morph_binding = if morph { picking_morph_helpers(first_base) } else { "" }
  let skeleton_base = first_base + (if morph { 2 } else { 0 })
  let skeleton_binding = if skeleton {
    picking_skeleton_helpers(skeleton_base)
  } else {
    ""
  }
  let transform = (if morph {
      picking_morph_code()
    } else {
      "var vertexPos=position;"
    }) +
    (if skeleton { picking_skeleton_code(has8) } else { "" })
  if thin {
    enable +
    scene +
    "struct TIMeshUniforms{world:mat4x4f,baseMeshPickId:u32,excludedThinInstanceStart:u32,excludedThinInstanceCount:u32,};@group(1) @binding(0) var<uniform> tiMesh:TIMeshUniforms;@group(1) @binding(1) var<storage, read> instances:array<mat4x4f>;" +
    morph_binding +
    skeleton_binding +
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
    morph_binding +
    skeleton_binding +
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

///|
fn picking_shader_source(thin : Bool, detailed : Bool) -> String {
  picking_shader_source_features(thin, detailed, false, false, false)
}
