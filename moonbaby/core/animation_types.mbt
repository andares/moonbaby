// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): src/animation/types.ts.
// Public pure-MoonBit animation data shapes. Only fields observable at the
// upstream public boundary are exposed; controllers and mixers are internal.

///|
/// Interpolation modes, matching upstream numeric constants.
pub(all) enum AnimationInterpolation {
  Linear
  Step
  CubicSpline
}

///|
/// Numeric low-level interpolation mode used by generated golden checks.
pub fn animation_interp_code(value : AnimationInterpolation) -> Int32 {
  match value {
    Linear => 0
    Step => 1
    CubicSpline => 2
  }
}

///|
/// glTF target paths, matching upstream numeric constants.
#derive(Eq)
pub(all) enum AnimationPath {
  Translation
  Rotation
  Scale
  Weights
}

///|
/// Numeric low-level target path code.
pub fn animation_path_code(value : AnimationPath) -> Int32 {
  match value {
    Translation => 0
    Rotation => 1
    Scale => 2
    Weights => 3
  }
}

///|
/// Parsed keyframe sampler. `input` and `output` are stored in the same Float32
/// domain as upstream typed arrays.
pub(all) struct AnimationSampler {
  input : FixedArray[Double]
  output : FixedArray[Double]
  interpolation : AnimationInterpolation
}

///|
/// A single animation channel referencing one sampler.
pub(all) struct AnimationChannel {
  sampler_idx : Int32
  node_idx : Int32
  path : AnimationPath
}

///|
/// One parsed glTF animation clip.
pub(all) struct AnimationClip {
  name : String
  channels : Array[AnimationChannel]
  samplers : Array[AnimationSampler]
  duration : Double
  start_time : Double?
  frame_rate : Double?
  metadata : Json?
}

///|
/// Per-node rest pose used by CPU animation mirror.
pub(all) struct NodeRest {
  parent_idx : Int32
  matrix : @math.Mat4?
  mut tx : Double
  mut ty : Double
  mut tz : Double
  mut rx : Double
  mut ry : Double
  mut rz : Double
  mut rw : Double
  mut sx : Double
  mut sy : Double
  mut sz : Double
}

///|
/// Creates a rest pose with identity TRS.
pub fn NodeRest::identity() -> NodeRest {
  {
    parent_idx: -1,
    matrix: None,
    tx: 0.0,
    ty: 0.0,
    tz: 0.0,
    rx: 0.0,
    ry: 0.0,
    rz: 0.0,
    rw: 1.0,
    sx: 1.0,
    sy: 1.0,
    sz: 1.0,
  }
}

///|
/// Closed, strongly typed runtime target exposed by a targeted animation.
pub(all) enum AnimationTarget {
  Node(&SceneNode)
  Property(PropertyAnimationTarget)
}

///|
/// Lightweight public description of one target affected by a group.
pub(all) struct TargetedAnimation {
  target : AnimationTarget?
  target_name : String?
  node_index : Int32?
  path : String
}

///|
/// Round a Double to the IEEE-754 binary32 value upstream stores in Float32Array.
pub fn animation_f32(value : Double) -> Double {
  @float.Float::from_double(value).to_double()
}

///|
/// Copy a sampler's Float32-rounded input/output arrays.
pub fn AnimationSampler::new(
  input : FixedArray[Double],
  output : FixedArray[Double],
  interpolation : AnimationInterpolation,
) -> AnimationSampler {
  let inp = FixedArray::make(input.length(), 0.0)
  for i, value in input {
    inp[i] = animation_f32(value)
  }
  let out = FixedArray::make(output.length(), 0.0)
  for i, value in output {
    out[i] = animation_f32(value)
  }
  { input: inp, output: out, interpolation, }
}

///|
/// Returns a new sampler whose output uses the given interpolation mode.
pub fn AnimationSampler::with_interpolation(
  self : AnimationSampler,
  interpolation : AnimationInterpolation,
) -> AnimationSampler {
  { ..self, interpolation, }
}

///|
/// A single keyframe value: scalar or fixed-length tuple.
pub(all) enum AnimationKeyframeValue {
  Scalar(Double)
  Tuple(FixedArray[Double])
}

///|
/// One caller-authored keyframe. Exactly one of `time` (seconds) or `frame`
/// must be supplied.
pub(all) struct AnimationKeyframe {
  time : Double?
  frame : Double?
  value : AnimationKeyframeValue
}

///|
pub(all) enum PropertyAnimationInterpolation {
  Linear
  Step
}

///|
pub(all) struct PropertyAnimationTrackOptions {
  path : String
  keys : Array[AnimationKeyframe]
  frame_rate : Double?
  interpolation : PropertyAnimationInterpolation?
  quaternion : Bool?
  easing : ((Double) -> Double)?
}

///|
pub(all) struct PropertyAnimationClipOptions {
  frame_rate : Double?
}

///|
pub(all) struct PropertyAnimationTrack {
  path : String
  sampler : AnimationSampler
  stride : Int32
  quaternion : Bool
  easing : ((Double) -> Double)?
  priv sampler_cell : Ref[AnimationSampler]
}

///|
pub(all) struct PropertyAnimationClip {
  name : String
  tracks : Array[PropertyAnimationTrack]
  duration : Double
  frame_rate : Double
}

///|
pub(all) struct CreatePropertyAnimationGroupOptions {
  loop_ : Bool?
  speed_ratio : Double?
  from_frame : Double?
  to_frame : Double?
  from_time : Double?
  to_time : Double?
}

///|
/// Caller-authored animation group driver state (internal).

///|
priv struct PropertyRuntimeTrack {
  mut sampler_cell : Ref[AnimationSampler]
  stride : Int32
  quaternion : Bool
  easing : ((Double) -> Double)?
  binding : PropertyAnimationBinding
}

///|
/// User-facing animation group.
pub(all) struct AnimationGroup {
  name : String
  duration : Double
  frame_rate : Double
  mut is_playing : Bool
  mut current_time : Double
  targeted_animations : Array[TargetedAnimation]
  mut metadata : Json?
  mut speed_ratio : Double
  mut loop_animation : Bool
  mut weight : Double
  mut mask : AnimationGroupMask?
  priv mut stopped : Bool
  priv start_time : Double
  priv driver : AnimationGroupDriver
  priv mut manager_id : Int32?
  priv mut owner_manager : AnimationManager?
  priv mut owner_task : AnimationTask?
  priv mut order : Int32
  priv mut has_order : Bool
  priv mut additive_reference_time : Double?
}

///|
/// Minimal skeleton binding record used by the public controller entry point.
pub struct SkeletonBinding {
  joint_nodes : Array[Int32]
  inverse_bind_matrices : FixedArray[Double]
  inv_mesh_world : @math.Mat4
  bone_count : Int32
  runtime_skeleton : SkeletonData?
  mesh : Mesh?
}

///|
/// Minimal morph binding record used by the public controller entry point.
pub struct MorphBinding {
  node_idx : Int32
  target_count : Int32
  runtime_morph : MorphTargetData?
  mesh : Mesh?
}

///|
pub fn SkeletonBinding::new(
  joint_nodes : Array[Int32],
  inverse_bind_matrices : FixedArray[Double],
  inv_mesh_world : @math.Mat4,
  bone_count : Int32,
) -> SkeletonBinding {
  {
    joint_nodes,
    inverse_bind_matrices,
    inv_mesh_world,
    bone_count,
    runtime_skeleton: None,
    mesh: None,
  }
}

///|
pub fn SkeletonBinding::with_runtime(
  joint_nodes : Array[Int32],
  inverse_bind_matrices : FixedArray[Double],
  inv_mesh_world : @math.Mat4,
  bone_count : Int32,
  runtime_skeleton : SkeletonData,
  mesh? : Mesh,
) -> SkeletonBinding {
  {
    joint_nodes,
    inverse_bind_matrices,
    inv_mesh_world,
    bone_count,
    runtime_skeleton: Some(runtime_skeleton),
    mesh,
  }
}

///|
pub fn MorphBinding::new(
  node_idx : Int32,
  target_count : Int32,
) -> MorphBinding {
  { node_idx, target_count, runtime_morph: None, mesh: None, }
}

///|
pub fn MorphBinding::with_runtime(
  node_idx : Int32,
  target_count : Int32,
  runtime_morph : MorphTargetData,
  mesh? : Mesh,
) -> MorphBinding {
  { node_idx, target_count, runtime_morph: Some(runtime_morph), mesh, }
}

///|
/// Live scene-node target for a glTF node index.
pub struct AnimationNodeTarget {
  node : &SceneNode
}

///|
pub fn AnimationNodeTarget::new(node : &SceneNode) -> AnimationNodeTarget {
  { node, }
}

///|
/// Parsed animation data consumed by createAnimationGroups.
pub(all) struct GltfAnimationData {
  clips : Array[AnimationClip]
  nodes : Array[NodeRest]
  node_targets : Array[AnimationNodeTarget?]
  excluded_node_indices : Array[Int32]
  node_names : Array[String?]
  skeletons : Array[SkeletonBinding]
  morph_bindings : Array[MorphBinding]
}

///|
/// Low-level animation controller.
pub struct AnimationController {
  clip : AnimationClip
  nodes : Array[NodeRest]
  node_targets : Array[AnimationNodeTarget?]
  excluded_node_indices : Array[Int32]
  node_names : Array[String?]
  skeleton_bindings : Array[SkeletonBinding]
  all_skeletons : Array[SkeletonBinding]
  skeleton_ibms : Array[FixedArray[Double]]
  morph_bindings : Array[MorphBinding]
  node_trs_nodes : Array[Int32]
  node_trs_mask : Array[Int32]
  morph_node_indices : Array[Int32]
  morph_node_tc : Array[Int32]
  morph_node_bindings : Array[Array[Int32]]
  morph_steps : Array[(Int32, Int32)]
  trs : FixedArray[Double]
  local_matrices : FixedArray[Double]
  world_matrices : FixedArray[Double]
  topo_order : Array[Int32]
  has_trs_channel : Array[Bool]
  start_time : Double
  mut time : Double
  mut playing : Bool
  mut speed_ratio : Double
  mut looping : Bool
  priv mut scratch_morph : FixedArray[Double]
  priv scratch_sample : FixedArray[Double]
  priv bone_tmp_a : FixedArray[Double]
  priv bone_tmp_b : FixedArray[Double]
  priv root_transform : FixedArray[Double]
  priv uploaded_scratch : Array[SkeletonData]
  priv mut cached_mask : AnimationGroupMask?
  priv mut mask_active : Bool
  priv mask_node_skip : Array[Bool]
}

///|
priv enum AnimationGroupDriver {
  EmptyDriver
  PropertyDriver(Array[PropertyRuntimeTrack], Double, Double, Double)
  GltfDriver(AnimationController)
}

///|
/// Process-wide StandardMaterial skeleton opt-in (core forwarding wrapper).
pub fn enable_standard_skeleton() -> Unit {
  @material.enable_standard_skeleton()
}
