// GPU picking WGSL generator (core scope: no custom discard/world-adjust).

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
  if thin {
    enable +
    scene +
    "struct TIMeshUniforms{world:mat4x4f,baseMeshPickId:u32,excludedThinInstanceStart:u32,excludedThinInstanceCount:u32,};@group(1) @binding(0) var<uniform> tiMesh:TIMeshUniforms;@group(1) @binding(1) var<storage, read> instances:array<mat4x4f>;" +
    fragment +
    "@vertex fn vs(@location(0) position:vec3f,@builtin(instance_index) instanceIndex:u32)->VsOut{let packed=instances[instanceIndex];let instanceWorld=mat4x4f(vec4f(packed[0].xyz,0.0),vec4f(packed[1].xyz,0.0),vec4f(packed[2].xyz,0.0),vec4f(packed[3].xyz,1.0));let world=tiMesh.world*instanceWorld;let extras=vec4f(packed[0].w,packed[1].w,packed[2].w,packed[3].w);let baseWorld=(world*vec4f(position,1.0)).xyz;var out:VsOut;out.p=scene.viewProjection*vec4f(baseWorld,1.0);out.pickId=tiMesh.baseMeshPickId+instanceIndex;out.worldPos=baseWorld;out.thinInstanceIndex=instanceIndex;out.hasThinInstance=1u;out.instanceExtras=extras;let excludedOffset=instanceIndex-tiMesh.excludedThinInstanceStart;out.excluded=select(0u,1u,tiMesh.excludedThinInstanceCount>0u&&instanceIndex>=tiMesh.excludedThinInstanceStart&&excludedOffset<tiMesh.excludedThinInstanceCount);" +
    local_set +
    "return out;}"
  } else {
    enable +
    scene +
    "struct MeshUniforms{world:mat4x4f,pickId:u32,};@group(1) @binding(0) var<uniform> mesh:MeshUniforms;" +
    fragment +
    "@vertex fn vs(@location(0) position:vec3f)->VsOut{let wp=(mesh.world*vec4f(position,1.0)).xyz;var out:VsOut;out.p=scene.viewProjection*vec4f(wp,1.0);out.pickId=mesh.pickId;out.worldPos=wp;out.thinInstanceIndex=0xffffffffu;out.hasThinInstance=0u;out.instanceExtras=vec4f(0.0);out.excluded=0u;" +
    local_set +
    "return out;}"
  }
}
