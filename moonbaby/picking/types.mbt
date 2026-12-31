// GPU picking public data types.

///|
pub(all) struct ThinInstanceRange {
  start : Int32
  count : Int32
}

///|
pub fn ThinInstanceRange::new(
  start : Int32,
  count : Int32,
) -> ThinInstanceRange {
  { start, count, }
}

///|
pub(all) struct PickIgnore {
  mesh : @core.Mesh
  thin_instance_index : Int32?
  thin_instance_range : ThinInstanceRange?
}

///|
pub fn PickIgnore::new(
  mesh : @core.Mesh,
  thin_instance_index? : Int32,
  thin_instance_range? : ThinInstanceRange,
) -> PickIgnore {
  { mesh, thin_instance_index, thin_instance_range, }
}

///|
pub(all) struct PickOptions {
  filter : ((@core.Mesh) -> Bool)?
  ignore : Array[PickIgnore]?
  debug_label : String?
}

///|
pub fn PickOptions::new(
  filter? : (@core.Mesh) -> Bool,
  ignore? : Array[PickIgnore],
  debug_label? : String,
) -> PickOptions {
  { filter, ignore, debug_label, }
}

///|
pub(all) struct PickingInfo {
  mut hit : Bool
  mut distance : Double
  mut picked_point : @math.Vec3?
  mut picked_normal : @math.Vec3?
  mut picked_normal_world : @math.Vec3?
  mut picked_face_normal : @math.Vec3?
  mut picked_face_normal_world : @math.Vec3?
  mut picked_mesh : @core.Mesh?
  mut face_id : Int32
  mut bu : Double
  mut bv : Double
  mut sub_mesh_id : Int32
  mut thin_instance_index : Int32
  mut ray : @math.Ray?
}

///|
pub fn empty_picking_info() -> PickingInfo {
  {
    hit: false,
    distance: 0.0,
    picked_point: None,
    picked_normal: None,
    picked_normal_world: None,
    picked_face_normal: None,
    picked_face_normal_world: None,
    picked_mesh: None,
    face_id: -1,
    bu: 0.0,
    bv: 0.0,
    sub_mesh_id: 0,
    thin_instance_index: -1,
    ray: None,
  }
}

///|
pub(all) struct PickTargets {
  color_texture : @gpu.Texture
  color_view : @gpu.TextureView
  depth_color_texture : @gpu.Texture
  depth_color_view : @gpu.TextureView
  depth_texture : @gpu.Texture
  depth_view : @gpu.TextureView
  color_staging : @gpu.Buffer
  depth_staging : @gpu.Buffer
  mut detail_texture : @gpu.Texture?
  mut detail_view : @gpu.TextureView?
  mut detail_staging : @gpu.Buffer?
}

///|
struct PickRequest {
  x : Double
  y : Double
  options : PickOptions?
  width : Int32?
  height : Int32?
  on_done : (PickingInfo) -> Unit
  on_error : (@core.MoonbabyError) -> Unit
}

///|
pub struct GpuPicker {
  scene : @core.SceneContext
  mut detailed : Bool
  mut targets : PickTargets?
  mut scene_layout : @gpu.BindGroupLayout?
  mut regular_layout : @gpu.BindGroupLayout?
  mut thin_layout : @gpu.BindGroupLayout?
  deform_layouts : Map[String, @gpu.BindGroupLayout]
  mut deform_empty_layout : @gpu.BindGroupLayout?
  mut deform_empty_bg : @gpu.BindGroup?
  mut scene_ubo : @gpu.Buffer?
  mut scene_bg : @gpu.BindGroup?
  pipelines : Array[(String, @gpu.RenderPipeline)]
  mut disposed : Bool
  mut busy : Bool
  pending : Array[PickRequest]
  mut pending_dispose : Bool
}
