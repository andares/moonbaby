// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): src/scene/scene-node.ts,
// src/scene/world-matrix-state.ts.

///|
/// Process-wide entity id counter. MoonBit trait objects do not expose
/// reference identity, so entities and tasks carry an explicit id for
/// identity comparisons.
let entity_id_counter : Ref[Int32] = { val: 0, }

///|
fn next_entity_id() -> Int32 {
  let id = entity_id_counter.val
  entity_id_counter.val = id + 1
  id
}

///|
/// Internal dirty flag shared by a node's observable transform values.
pub struct DirtyFlag {
  mut dirty : Bool
}

///|
/// Raw local-matrix override for glTF matrix nodes.
pub struct LocalOverride {
  mut matrix : @math.Mat4?
  mut locked : Bool
}

///|
/// Transform and hierarchy state shared by every scene node: TRS observables,
/// parent/children links and the lazily recomputed world matrix.
pub struct NodeState {
  entity_id : Int32
  mut name : String
  children : Array[&SceneNode]
  mut parent : &IWorldMatrixProvider?
  position : @math.ObservableVec3
  rotation_quaternion : @math.ObservableQuat
  scaling : @math.ObservableVec3
  dirty : DirtyFlag
  world_matrix : @math.Mat4
  mut world_matrix_version : Int32
  mut cached : Bool
  mut parent_version : Int32
  mut visible : Bool
  mut visibility_version : Int32
  scratch : @math.Mat4
  local_override : LocalOverride
}

///|
/// Creates node state with the identity transform.
pub fn NodeState::new(name : String) -> NodeState {
  let dirty = DirtyFlag::{ dirty: true, }
  let local_override = LocalOverride::{ matrix: None, locked: false, }
  let mark_dirty = fn() {
    if local_override.locked {
      return
    }
    local_override.matrix = None
    dirty.dirty = true
  }
  {
    entity_id: next_entity_id(),
    name,
    children: [],
    parent: None,
    position: @math.ObservableVec3::new(0.0, 0.0, 0.0, mark_dirty),
    rotation_quaternion: @math.ObservableQuat::new(
      0.0, 0.0, 0.0, 1.0, mark_dirty,
    ),
    scaling: @math.ObservableVec3::new(1.0, 1.0, 1.0, mark_dirty),
    dirty,
    world_matrix: @math.create_identity_mat4(),
    world_matrix_version: 0,
    cached: false,
    parent_version: 0,
    visible: true,
    visibility_version: 0,
    scratch: @math.create_identity_mat4(),
    local_override,
  }
}

///|
pub fn NodeState::entity_id(self : NodeState) -> Int32 {
  self.entity_id
}

///|
pub fn NodeState::name(self : NodeState) -> String {
  self.name
}

///|
pub fn NodeState::set_name(self : NodeState, name : String) -> Unit {
  self.name = name
}

///|
pub fn NodeState::children(self : NodeState) -> Array[&SceneNode] {
  self.children
}

///|
pub fn NodeState::parent(self : NodeState) -> &IWorldMatrixProvider? {
  self.parent
}

///|
/// Re-parents the node; the cached world matrix is invalidated. Upstream keeps
/// `children` and `parent` as independent links, and so does moonbaby.
pub fn NodeState::set_parent(
  self : NodeState,
  parent : &IWorldMatrixProvider?,
) -> Unit {
  self.parent = parent
  self.cached = false
}

///|
pub fn NodeState::position(self : NodeState) -> @math.ObservableVec3 {
  self.position
}

///|
pub fn NodeState::rotation_quaternion(self : NodeState) -> @math.ObservableQuat {
  self.rotation_quaternion
}

///|
pub fn NodeState::scaling(self : NodeState) -> @math.ObservableVec3 {
  self.scaling
}

///|
pub fn NodeState::visible(self : NodeState) -> Bool {
  self.visible
}

///|
pub fn NodeState::set_visible(self : NodeState, visible : Bool) -> Unit {
  if self.visible != visible {
    self.visible = visible
    self.visibility_version = self.visibility_version + 1
  }
}

///|
/// Monotonic visibility version used by static shadow-map dirty tracking.
pub fn NodeState::visibility_version(self : NodeState) -> Int32 {
  self.visibility_version
}

///|
/// The world matrix, recomputed lazily when the local transform or an
/// ancestor changed.
pub fn NodeState::world_matrix(self : NodeState) -> @math.Mat4 {
  let parent_version = match self.parent {
    Some(parent) => parent.world_matrix_version()
    None => 0
  }
  if self.dirty.dirty || !self.cached || parent_version != self.parent_version {
    self.recompute(parent_version)
  }
  self.world_matrix
}

///|
/// Monotonic change counter; reading it refreshes the cached world matrix
/// first, so children can detect ancestor motion.
pub fn NodeState::world_matrix_version(self : NodeState) -> Int32 {
  let _ = self.world_matrix()
  self.world_matrix_version
}

///|
fn NodeState::recompute(self : NodeState, parent_version : Int32) -> Unit {
  let local_m = match self.local_override.matrix {
    Some(m) => {
      for i in 0..<16 {
        self.scratch[i] = m[i]
      }
      self.scratch
    }
    None => {
      let p = self.position.to_vec3()
      let q = self.rotation_quaternion.to_quat()
      let s = self.scaling.to_vec3()
      @math.compose_mat4_into_buffer(
        self.scratch,
        0,
        p.x,
        p.y,
        p.z,
        q.x,
        q.y,
        q.z,
        q.w,
        s.x,
        s.y,
        s.z,
      )
      self.scratch
    }
  }
  match self.parent {
    Some(parent) =>
      @math.multiply_mat4_into_buffer(
        self.world_matrix,
        0,
        parent.world_matrix(),
        0,
        local_m,
        0,
      )
    None =>
      for i in 0..<16 {
        self.world_matrix[i] = local_m[i]
      }
  }
  self.dirty.dirty = false
  self.cached = true
  self.parent_version = parent_version
  self.world_matrix_version = self.world_matrix_version + 1
}

///|
/// Common base for all scene entities: TRS transform, parent/children
/// hierarchy, and a cached world matrix. Upstream models this as an interface;
/// moonbaby keeps the name as a trait implemented by `TransformNode`, `Mesh`
/// and both lights.
/// Upstream `IWorldMatrixProvider` interface: provides a lazily computed
/// world-space 4×4 column-major matrix and a monotonically increasing version.
pub(open) trait IWorldMatrixProvider {
  fn world_matrix(Self) -> @math.Mat4
  fn world_matrix_version(Self) -> Int32
}

///|
/// Upstream `IParentable` interface: `parent` is an `IWorldMatrixProvider`
/// (node, light or camera). `set_parent` mirrors upstream's `node.parent = …`
/// property assignment (pointer + cache invalidation only; not `setParent()`).
pub(open) trait IParentable {
  fn parent(Self) -> &IWorldMatrixProvider?
  fn set_parent(Self, &IWorldMatrixProvider?) -> Unit
}

///|
pub(open) trait SceneNode: IWorldMatrixProvider + IParentable {
  fn node_state(Self) -> NodeState
  fn as_entity(Self) -> SceneEntity
  fn name(Self) -> String = _
  fn set_name(Self, String) -> Unit = _
  fn children(Self) -> Array[&SceneNode] = _
  fn position(Self) -> @math.ObservableVec3 = _
  fn rotation_quaternion(Self) -> @math.ObservableQuat = _
  fn scaling(Self) -> @math.ObservableVec3 = _
  fn visible(Self) -> Bool = _
  fn set_visible(Self, Bool) -> Unit = _
}

///|
/// Promote inherited parent-trait methods onto `&SceneNode` trait objects so
/// `node.parent()` / `node.set_parent(…)` / `node.world_matrix()` work directly.
pub extend &SceneNode with IWorldMatrixProvider::{
  world_matrix,
  world_matrix_version,
}

///|
pub extend &SceneNode with IParentable::{parent, set_parent}

///|
impl SceneNode with fn name(self) -> String {
  self.node_state().name()
}

///|
impl SceneNode with fn set_name(self, name) -> Unit {
  self.node_state().set_name(name)
}

///|
impl SceneNode with fn children(self) -> Array[&SceneNode] {
  self.node_state().children()
}

///|
impl SceneNode with fn position(self) -> @math.ObservableVec3 {
  self.node_state().position()
}

///|
impl SceneNode with fn rotation_quaternion(self) -> @math.ObservableQuat {
  self.node_state().rotation_quaternion()
}

///|
impl SceneNode with fn scaling(self) -> @math.ObservableVec3 {
  self.node_state().scaling()
}

///|
impl SceneNode with fn visible(self) -> Bool {
  self.node_state().visible()
}

///|
impl SceneNode with fn set_visible(self, visible) -> Unit {
  self.node_state().set_visible(visible)
}

///|
/// TransformNode is a SceneNode upstream (a pure type alias); moonbaby wraps
/// the shared node state so the factory returns a distinct type.
pub struct TransformNode {
  state : NodeState
}

///|
/// Create a TransformNode with TRS values and a lazy world matrix.
/// Parameters: name, position (px,py,pz), rotation quaternion (qx,qy,qz,qw),
/// scaling (sx,sy,sz). Omitted values default to the identity transform.
pub fn create_transform_node(
  name : String,
  px? : Double,
  py? : Double,
  pz? : Double,
  qx? : Double,
  qy? : Double,
  qz? : Double,
  qw? : Double,
  sx? : Double,
  sy? : Double,
  sz? : Double,
) -> TransformNode {
  let state = NodeState::new(name)
  state.position.set(px.unwrap_or(0.0), py.unwrap_or(0.0), pz.unwrap_or(0.0))
  state.rotation_quaternion.set(
    qx.unwrap_or(0.0),
    qy.unwrap_or(0.0),
    qz.unwrap_or(0.0),
    qw.unwrap_or(1.0),
  )
  state.scaling.set(sx.unwrap_or(1.0), sy.unwrap_or(1.0), sz.unwrap_or(1.0))
  { state, }
}

///|
/// Creates a transform node whose local basis is a raw column-major matrix
/// (glTF `node.matrix`). Optional TRS values populate the observable
/// properties; omitted translation locks the matrix until re-parented by a
/// future `setParent` conversion.
pub fn create_scene_node_from_matrix(
  name : String,
  matrix : @math.Mat4,
  translation? : @math.Vec3,
  rotation? : @math.Quat,
  scale? : @math.Vec3,
) -> TransformNode {
  let node = create_transform_node(
    name,
    px=translation.map(fn(v) { v.x }).unwrap_or(0.0),
    py=translation.map(fn(v) { v.y }).unwrap_or(0.0),
    pz=translation.map(fn(v) { v.z }).unwrap_or(0.0),
    qx=rotation.map(fn(v) { v.x }).unwrap_or(0.0),
    qy=rotation.map(fn(v) { v.y }).unwrap_or(0.0),
    qz=rotation.map(fn(v) { v.z }).unwrap_or(0.0),
    qw=rotation.map(fn(v) { v.w }).unwrap_or(1.0),
    sx=scale.map(fn(v) { v.x }).unwrap_or(1.0),
    sy=scale.map(fn(v) { v.y }).unwrap_or(1.0),
    sz=scale.map(fn(v) { v.z }).unwrap_or(1.0),
  )
  let copy = @math.create_identity_mat4()
  for i in 0..<16 {
    copy[i] = matrix[i]
  }
  node.state.local_override.matrix = Some(copy)
  node.state.local_override.locked = translation is None
  node.state.cached = false
  node
}

///|
pub impl IWorldMatrixProvider for TransformNode with fn world_matrix(self) -> @math.Mat4 {
  self.state.world_matrix()
}

///|
pub impl IWorldMatrixProvider for TransformNode with fn world_matrix_version(
  self,
) -> Int32 {
  self.state.world_matrix_version()
}

///|
pub impl IParentable for TransformNode with fn parent(self) -> &IWorldMatrixProvider? {
  self.state.parent()
}

///|
pub impl IParentable for TransformNode with fn set_parent(
  self,
  parent : &IWorldMatrixProvider?,
) -> Unit {
  self.state.set_parent(parent)
}

///|
pub extend TransformNode with IWorldMatrixProvider::{
  world_matrix,
  world_matrix_version,
}

///|
pub extend TransformNode with IParentable::{parent, set_parent}

///|
pub impl SceneNode for TransformNode with fn node_state(self) -> NodeState {
  self.state
}

///|
pub impl SceneNode for TransformNode with fn as_entity(self) -> SceneEntity {
  SceneEntity::Transform(self)
}

///|
pub extend TransformNode with SceneNode::{
  name,
  set_name,
  children,
  position,
  rotation_quaternion,
  scaling,
  visible,
  set_visible,
  as_entity,
}

///|
/// Hides or shows a node and its whole subtree. Upstream exports this as
/// `setMeshVisible` (an alias of the internal `setSubtreeVisible`).
pub fn set_mesh_visible(node : &SceneNode, visible : Bool) -> Unit {
  node.set_visible(visible)
  for child in node.children() {
    set_mesh_visible(child, visible)
  }
}
