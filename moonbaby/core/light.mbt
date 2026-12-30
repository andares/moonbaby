// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): src/light/light-base.ts,
// src/light/hemispheric.ts, src/light/directional-light.ts.

///|
/// Shared LightBase state used by all concrete light types.
pub struct LightBaseState {
  version : Ref[Int32]
  mut shadow_generator : ShadowGenerator?
  mut included_only_meshes : Array[Mesh]?
  mut excluded_meshes : Array[Mesh]?
  mut included_only_mesh_ids : Array[String]?
  mut excluded_mesh_ids : Array[String]?
}

///|
fn LightBaseState::new() -> LightBaseState {
  {
    version: Ref::{ val: 0, },
    shadow_generator: None,
    included_only_meshes: None,
    excluded_meshes: None,
    included_only_mesh_ids: None,
    excluded_mesh_ids: None,
  }
}

///|
fn LightBaseState::bump(self : LightBaseState) -> Unit {
  self.version.val = self.version.val + 1
}

///|
fn LightBaseState::light_version(self : LightBaseState) -> Int32 {
  self.version.val
}

///|
/// A hemispheric light — plain data; the caller adds it to a scene.
/// Matches Babylon.js HemisphericLight behaviour.
pub struct HemisphericLight {
  state : NodeState
  id : Int32
  base : LightBaseState
  direction : @math.ObservableVec3
  mut intensity : Double
  mut diffuse_color : @math.Color3
  mut specular_color : @math.Color3
  mut ground_color : @math.Color3
}

///|
/// Create a hemispheric light. Returns plain data — caller adds to a scene.
pub fn create_hemispheric_light(
  direction? : @math.Vec3,
  intensity? : Double,
) -> HemisphericLight {
  let d = direction.unwrap_or({ x: 0.0, y: 1.0, z: 0.0, })
  let base = LightBaseState::new()
  let version = base.version
  {
    state: NodeState::new(""),
    id: next_entity_id(),
    base,
    direction: @math.ObservableVec3::new(d.x, d.y, d.z, fn() {
      version.val = version.val + 1
    }),
    intensity: intensity.unwrap_or(1.0),
    diffuse_color: { r: 1.0, g: 1.0, b: 1.0, },
    specular_color: { r: 1.0, g: 1.0, b: 1.0, },
    ground_color: { r: 0.0, g: 0.0, b: 0.0, },
  }
}

///|
pub fn HemisphericLight::light_type(_self : HemisphericLight) -> String {
  "hemispheric"
}

///|
pub fn HemisphericLight::set_intensity(
  self : HemisphericLight,
  intensity : Double,
) -> Unit {
  self.intensity = intensity
  self.base.bump()
}

///|
pub fn HemisphericLight::set_diffuse_color(
  self : HemisphericLight,
  color : @math.Color3,
) -> Unit {
  self.diffuse_color = color
  self.base.bump()
}

///|
pub fn HemisphericLight::set_specular_color(
  self : HemisphericLight,
  color : @math.Color3,
) -> Unit {
  self.specular_color = color
  self.base.bump()
}

///|
pub fn HemisphericLight::set_ground_color(
  self : HemisphericLight,
  color : @math.Color3,
) -> Unit {
  self.ground_color = color
  self.base.bump()
}

///|
pub impl IWorldMatrixProvider for HemisphericLight with fn world_matrix(self) -> @math.Mat4 {
  self.state.world_matrix()
}

///|
pub impl IWorldMatrixProvider for HemisphericLight with fn world_matrix_version(
  self,
) -> Int32 {
  self.state.world_matrix_version()
}

///|
pub impl IParentable for HemisphericLight with fn parent(self) -> &IWorldMatrixProvider? {
  self.state.parent()
}

///|
pub impl IParentable for HemisphericLight with fn set_parent(
  self,
  parent : &IWorldMatrixProvider?,
) -> Unit {
  self.state.set_parent(parent)
}

///|
pub extend HemisphericLight with IWorldMatrixProvider::{
  world_matrix,
  world_matrix_version,
}

///|
pub extend HemisphericLight with IParentable::{parent, set_parent}

///|
pub impl SceneNode for HemisphericLight with fn node_state(self) -> NodeState {
  self.state
}

///|
pub impl SceneNode for HemisphericLight with fn as_entity(self) -> SceneEntity {
  SceneEntity::Light(Light::Hemispheric(self))
}

///|
pub extend HemisphericLight with SceneNode::{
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
/// A directional light shining along `direction` (a parallel light source,
/// like the sun).
pub struct DirectionalLight {
  state : NodeState
  id : Int32
  base : LightBaseState
  direction : @math.ObservableVec3
  mut intensity : Double
  mut diffuse : @math.Color3
  mut specular : @math.Color3
}

///|
/// Creates a directional light shining along `direction`.
pub fn create_directional_light(
  direction : @math.Vec3,
  intensity? : Double,
) -> DirectionalLight {
  let base = LightBaseState::new()
  let version = base.version
  {
    state: NodeState::new(""),
    id: next_entity_id(),
    base,
    direction: @math.ObservableVec3::new(
      direction.x,
      direction.y,
      direction.z,
      fn() { version.val = version.val + 1 },
    ),
    intensity: intensity.unwrap_or(1.0),
    diffuse: { r: 1.0, g: 1.0, b: 1.0, },
    specular: { r: 1.0, g: 1.0, b: 1.0, },
  }
}

///|
pub fn DirectionalLight::light_type(_self : DirectionalLight) -> String {
  "directional"
}

///|
pub fn DirectionalLight::set_intensity(
  self : DirectionalLight,
  intensity : Double,
) -> Unit {
  self.intensity = intensity
  self.base.bump()
}

///|
pub fn DirectionalLight::set_diffuse(
  self : DirectionalLight,
  color : @math.Color3,
) -> Unit {
  self.diffuse = color
  self.base.bump()
}

///|
pub fn DirectionalLight::set_specular(
  self : DirectionalLight,
  color : @math.Color3,
) -> Unit {
  self.specular = color
  self.base.bump()
}

///|
pub impl IWorldMatrixProvider for DirectionalLight with fn world_matrix(self) -> @math.Mat4 {
  self.state.world_matrix()
}

///|
pub impl IWorldMatrixProvider for DirectionalLight with fn world_matrix_version(
  self,
) -> Int32 {
  self.state.world_matrix_version()
}

///|
pub impl IParentable for DirectionalLight with fn parent(self) -> &IWorldMatrixProvider? {
  self.state.parent()
}

///|
pub impl IParentable for DirectionalLight with fn set_parent(
  self,
  parent : &IWorldMatrixProvider?,
) -> Unit {
  self.state.set_parent(parent)
}

///|
pub extend DirectionalLight with IWorldMatrixProvider::{
  world_matrix,
  world_matrix_version,
}

///|
pub extend DirectionalLight with IParentable::{parent, set_parent}

///|
pub impl SceneNode for DirectionalLight with fn node_state(self) -> NodeState {
  self.state
}

///|
pub impl SceneNode for DirectionalLight with fn as_entity(self) -> SceneEntity {
  SceneEntity::Light(Light::Directional(self))
}

///|
pub extend DirectionalLight with SceneNode::{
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
/// A point light emitting in all directions from its node position with
/// distance falloff (upstream `PointLight`).
pub struct PointLight {
  state : NodeState
  id : Int32
  base : LightBaseState
  mut diffuse : @math.Color3
  mut specular : @math.Color3
  mut intensity : Double
  mut range : Double
}

///|
/// Creates a point light at `position` with Babylon defaults: white diffuse
/// and specular, `intensity` (default 1) and an unbounded `range`.
pub fn create_point_light(
  position : @math.Vec3,
  intensity? : Double,
) -> PointLight {
  let state = NodeState::new("")
  state.position.set(position.x, position.y, position.z)
  let base = LightBaseState::new()
  {
    state,
    id: next_entity_id(),
    base,
    diffuse: { r: 1.0, g: 1.0, b: 1.0, },
    specular: { r: 1.0, g: 1.0, b: 1.0, },
    intensity: intensity.unwrap_or(1.0),
    range: 1.7976931348623157e308,
  }
}

///|
pub fn PointLight::light_type(_self : PointLight) -> String {
  "point"
}

///|
pub fn PointLight::set_intensity(self : PointLight, intensity : Double) -> Unit {
  self.intensity = intensity
  self.base.bump()
}

///|
pub fn PointLight::set_diffuse(self : PointLight, color : @math.Color3) -> Unit {
  self.diffuse = color
  self.base.bump()
}

///|
pub fn PointLight::set_specular(
  self : PointLight,
  color : @math.Color3,
) -> Unit {
  self.specular = color
  self.base.bump()
}

///|
pub fn PointLight::set_range(self : PointLight, range : Double) -> Unit {
  self.range = range
  self.base.bump()
}

///|
pub impl IWorldMatrixProvider for PointLight with fn world_matrix(self) -> @math.Mat4 {
  self.state.world_matrix()
}

///|
pub impl IWorldMatrixProvider for PointLight with fn world_matrix_version(self) -> Int32 {
  self.state.world_matrix_version()
}

///|
pub impl IParentable for PointLight with fn parent(self) -> &IWorldMatrixProvider? {
  self.state.parent()
}

///|
pub impl IParentable for PointLight with fn set_parent(
  self,
  parent : &IWorldMatrixProvider?,
) -> Unit {
  self.state.set_parent(parent)
}

///|
pub extend PointLight with IWorldMatrixProvider::{
  world_matrix,
  world_matrix_version,
}

///|
pub extend PointLight with IParentable::{parent, set_parent}

///|
pub impl SceneNode for PointLight with fn node_state(self) -> NodeState {
  self.state
}

///|
pub impl SceneNode for PointLight with fn as_entity(self) -> SceneEntity {
  SceneEntity::Light(Light::Point(self))
}

///|
pub extend PointLight with SceneNode::{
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
/// A spot light: a cone aimed along `direction` from its node position with
/// distance falloff and cone angle/exponent shaping (upstream `SpotLight`).
pub struct SpotLight {
  state : NodeState
  id : Int32
  base : LightBaseState
  direction : @math.ObservableVec3
  mut angle : Double
  mut exponent : Double
  mut diffuse : @math.Color3
  mut specular : @math.Color3
  mut intensity : Double
  mut range : Double
}

///|
/// Creates a spot light at `position` aimed along `direction` with the given
/// full cone `angle` (radians) and `exponent`, plus optional `intensity`
/// (default 1) and an unbounded `range`.
pub fn create_spot_light(
  position : @math.Vec3,
  direction : @math.Vec3,
  angle : Double,
  exponent : Double,
  intensity? : Double,
) -> SpotLight {
  let state = NodeState::new("")
  state.position.set(position.x, position.y, position.z)
  let base = LightBaseState::new()
  let version = base.version
  {
    state,
    id: next_entity_id(),
    base,
    direction: @math.ObservableVec3::new(
      direction.x,
      direction.y,
      direction.z,
      fn() { version.val = version.val + 1 },
    ),
    angle,
    exponent,
    diffuse: { r: 1.0, g: 1.0, b: 1.0, },
    specular: { r: 1.0, g: 1.0, b: 1.0, },
    intensity: intensity.unwrap_or(1.0),
    range: 1.7976931348623157e308,
  }
}

///|
pub fn SpotLight::light_type(_self : SpotLight) -> String {
  "spot"
}

///|
pub fn SpotLight::set_intensity(self : SpotLight, intensity : Double) -> Unit {
  self.intensity = intensity
  self.base.bump()
}

///|
pub fn SpotLight::set_diffuse(self : SpotLight, color : @math.Color3) -> Unit {
  self.diffuse = color
  self.base.bump()
}

///|
pub fn SpotLight::set_specular(self : SpotLight, color : @math.Color3) -> Unit {
  self.specular = color
  self.base.bump()
}

///|
pub fn SpotLight::set_range(self : SpotLight, range : Double) -> Unit {
  self.range = range
  self.base.bump()
}

///|
pub fn SpotLight::set_angle(self : SpotLight, angle : Double) -> Unit {
  self.angle = angle
  self.base.bump()
}

///|
pub fn SpotLight::set_exponent(self : SpotLight, exponent : Double) -> Unit {
  self.exponent = exponent
  self.base.bump()
}

///|
pub impl IWorldMatrixProvider for SpotLight with fn world_matrix(self) -> @math.Mat4 {
  self.state.world_matrix()
}

///|
pub impl IWorldMatrixProvider for SpotLight with fn world_matrix_version(self) -> Int32 {
  self.state.world_matrix_version()
}

///|
pub impl IParentable for SpotLight with fn parent(self) -> &IWorldMatrixProvider? {
  self.state.parent()
}

///|
pub impl IParentable for SpotLight with fn set_parent(
  self,
  parent : &IWorldMatrixProvider?,
) -> Unit {
  self.state.set_parent(parent)
}

///|
pub extend SpotLight with IWorldMatrixProvider::{
  world_matrix,
  world_matrix_version,
}

///|
pub extend SpotLight with IParentable::{parent, set_parent}

///|
pub impl SceneNode for SpotLight with fn node_state(self) -> NodeState {
  self.state
}

///|
pub impl SceneNode for SpotLight with fn as_entity(self) -> SceneEntity {
  SceneEntity::Light(Light::Spot(self))
}

///|
pub extend SpotLight with SceneNode::{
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
pub fn HemisphericLight::set_shadow_generator(
  self : HemisphericLight,
  value : ShadowGenerator?,
) -> Unit {
  self.base.shadow_generator = value
  self.base.bump()
}

///|
pub fn HemisphericLight::shadow_generator(
  self : HemisphericLight,
) -> ShadowGenerator? {
  self.base.shadow_generator
}

///|
pub fn HemisphericLight::set_included_only_meshes(
  self : HemisphericLight,
  value : Array[Mesh]?,
) -> Unit {
  self.base.included_only_meshes = value
  self.base.bump()
}

///|
pub fn HemisphericLight::included_only_meshes(
  self : HemisphericLight,
) -> Array[Mesh]? {
  self.base.included_only_meshes
}

///|
pub fn HemisphericLight::set_excluded_meshes(
  self : HemisphericLight,
  value : Array[Mesh]?,
) -> Unit {
  self.base.excluded_meshes = value
  self.base.bump()
}

///|
pub fn HemisphericLight::excluded_meshes(
  self : HemisphericLight,
) -> Array[Mesh]? {
  self.base.excluded_meshes
}

///|
pub fn HemisphericLight::set_included_only_mesh_ids(
  self : HemisphericLight,
  value : Array[String]?,
) -> Unit {
  self.base.included_only_mesh_ids = value
  self.base.bump()
}

///|
pub fn HemisphericLight::included_only_mesh_ids(
  self : HemisphericLight,
) -> Array[String]? {
  self.base.included_only_mesh_ids
}

///|
pub fn HemisphericLight::set_excluded_mesh_ids(
  self : HemisphericLight,
  value : Array[String]?,
) -> Unit {
  self.base.excluded_mesh_ids = value
  self.base.bump()
}

///|
pub fn HemisphericLight::excluded_mesh_ids(
  self : HemisphericLight,
) -> Array[String]? {
  self.base.excluded_mesh_ids
}

///|
pub fn HemisphericLight::light_version(self : HemisphericLight) -> Int32 {
  self.base.light_version() + self.state.world_matrix_version()
}

///|
pub fn DirectionalLight::set_shadow_generator(
  self : DirectionalLight,
  value : ShadowGenerator?,
) -> Unit {
  self.base.shadow_generator = value
  self.base.bump()
}

///|
pub fn DirectionalLight::shadow_generator(
  self : DirectionalLight,
) -> ShadowGenerator? {
  self.base.shadow_generator
}

///|
pub fn DirectionalLight::set_included_only_meshes(
  self : DirectionalLight,
  value : Array[Mesh]?,
) -> Unit {
  self.base.included_only_meshes = value
  self.base.bump()
}

///|
pub fn DirectionalLight::included_only_meshes(
  self : DirectionalLight,
) -> Array[Mesh]? {
  self.base.included_only_meshes
}

///|
pub fn DirectionalLight::set_excluded_meshes(
  self : DirectionalLight,
  value : Array[Mesh]?,
) -> Unit {
  self.base.excluded_meshes = value
  self.base.bump()
}

///|
pub fn DirectionalLight::excluded_meshes(
  self : DirectionalLight,
) -> Array[Mesh]? {
  self.base.excluded_meshes
}

///|
pub fn DirectionalLight::set_included_only_mesh_ids(
  self : DirectionalLight,
  value : Array[String]?,
) -> Unit {
  self.base.included_only_mesh_ids = value
  self.base.bump()
}

///|
pub fn DirectionalLight::included_only_mesh_ids(
  self : DirectionalLight,
) -> Array[String]? {
  self.base.included_only_mesh_ids
}

///|
pub fn DirectionalLight::set_excluded_mesh_ids(
  self : DirectionalLight,
  value : Array[String]?,
) -> Unit {
  self.base.excluded_mesh_ids = value
  self.base.bump()
}

///|
pub fn DirectionalLight::excluded_mesh_ids(
  self : DirectionalLight,
) -> Array[String]? {
  self.base.excluded_mesh_ids
}

///|
pub fn DirectionalLight::light_version(self : DirectionalLight) -> Int32 {
  self.base.light_version() + self.state.world_matrix_version()
}

///|
pub fn PointLight::set_shadow_generator(
  self : PointLight,
  value : ShadowGenerator?,
) -> Unit {
  self.base.shadow_generator = value
  self.base.bump()
}

///|
pub fn PointLight::shadow_generator(self : PointLight) -> ShadowGenerator? {
  self.base.shadow_generator
}

///|
pub fn PointLight::set_included_only_meshes(
  self : PointLight,
  value : Array[Mesh]?,
) -> Unit {
  self.base.included_only_meshes = value
  self.base.bump()
}

///|
pub fn PointLight::included_only_meshes(self : PointLight) -> Array[Mesh]? {
  self.base.included_only_meshes
}

///|
pub fn PointLight::set_excluded_meshes(
  self : PointLight,
  value : Array[Mesh]?,
) -> Unit {
  self.base.excluded_meshes = value
  self.base.bump()
}

///|
pub fn PointLight::excluded_meshes(self : PointLight) -> Array[Mesh]? {
  self.base.excluded_meshes
}

///|
pub fn PointLight::set_included_only_mesh_ids(
  self : PointLight,
  value : Array[String]?,
) -> Unit {
  self.base.included_only_mesh_ids = value
  self.base.bump()
}

///|
pub fn PointLight::included_only_mesh_ids(self : PointLight) -> Array[String]? {
  self.base.included_only_mesh_ids
}

///|
pub fn PointLight::set_excluded_mesh_ids(
  self : PointLight,
  value : Array[String]?,
) -> Unit {
  self.base.excluded_mesh_ids = value
  self.base.bump()
}

///|
pub fn PointLight::excluded_mesh_ids(self : PointLight) -> Array[String]? {
  self.base.excluded_mesh_ids
}

///|
pub fn PointLight::light_version(self : PointLight) -> Int32 {
  self.base.light_version() + self.state.world_matrix_version()
}

///|
pub fn SpotLight::set_shadow_generator(
  self : SpotLight,
  value : ShadowGenerator?,
) -> Unit {
  self.base.shadow_generator = value
  self.base.bump()
}

///|
pub fn SpotLight::shadow_generator(self : SpotLight) -> ShadowGenerator? {
  self.base.shadow_generator
}

///|
pub fn SpotLight::set_included_only_meshes(
  self : SpotLight,
  value : Array[Mesh]?,
) -> Unit {
  self.base.included_only_meshes = value
  self.base.bump()
}

///|
pub fn SpotLight::included_only_meshes(self : SpotLight) -> Array[Mesh]? {
  self.base.included_only_meshes
}

///|
pub fn SpotLight::set_excluded_meshes(
  self : SpotLight,
  value : Array[Mesh]?,
) -> Unit {
  self.base.excluded_meshes = value
  self.base.bump()
}

///|
pub fn SpotLight::excluded_meshes(self : SpotLight) -> Array[Mesh]? {
  self.base.excluded_meshes
}

///|
pub fn SpotLight::set_included_only_mesh_ids(
  self : SpotLight,
  value : Array[String]?,
) -> Unit {
  self.base.included_only_mesh_ids = value
  self.base.bump()
}

///|
pub fn SpotLight::included_only_mesh_ids(self : SpotLight) -> Array[String]? {
  self.base.included_only_mesh_ids
}

///|
pub fn SpotLight::set_excluded_mesh_ids(
  self : SpotLight,
  value : Array[String]?,
) -> Unit {
  self.base.excluded_mesh_ids = value
  self.base.bump()
}

///|
pub fn SpotLight::excluded_mesh_ids(self : SpotLight) -> Array[String]? {
  self.base.excluded_mesh_ids
}

///|
pub fn SpotLight::light_version(self : SpotLight) -> Int32 {
  self.base.light_version() + self.state.world_matrix_version()
}

///|
/// A scene light. Upstream models lights as an open `LightBase` interface with
/// one implementation per light type; moonbaby uses a closed union so the
/// render path can read concrete data (see docs/divergences.md).
pub(all) enum Light {
  Hemispheric(HemisphericLight)
  Directional(DirectionalLight)
  Point(PointLight)
  Spot(SpotLight)
}

///|
pub fn Light::light_type(self : Light) -> String {
  match self {
    Hemispheric(light) => light.light_type()
    Directional(light) => light.light_type()
    Point(light) => light.light_type()
    Spot(light) => light.light_type()
  }
}

///|
pub fn Light::id(self : Light) -> Int32 {
  match self {
    Hemispheric(light) => light.id
    Directional(light) => light.id
    Point(light) => light.id
    Spot(light) => light.id
  }
}

///|
pub fn Light::state(self : Light) -> NodeState {
  match self {
    Hemispheric(light) => light.state
    Directional(light) => light.state
    Point(light) => light.state
    Spot(light) => light.state
  }
}

///|
pub fn Light::as_node(self : Light) -> &SceneNode {
  match self {
    Hemispheric(light) => {
      let node : &SceneNode = light
      node
    }
    Directional(light) => {
      let node : &SceneNode = light
      node
    }
    Point(light) => {
      let node : &SceneNode = light
      node
    }
    Spot(light) => {
      let node : &SceneNode = light
      node
    }
  }
}

///|
/// The current scene-light cap (`MAX_LIGHTS` upstream), owned by the shared
/// shader package so material templates read the same value.
pub fn max_lights() -> Int32 {
  @shader.max_lights()
}

///|
/// Raise or lower the maximum number of scene lights in the shared lights UBO.
/// Must be called before scene pipelines are compiled (existing pipelines and
/// UBOs bake the cap into their WGSL/layout), matching upstream. Raises when
/// `n` is not a positive integer.
pub fn set_max_lights(n : Int32) -> Unit raise MoonbabyError {
  if n < 1 {
    raise MoonbabyError::gpu(
      @gpu.GpuError::new(
        @gpu.GpuErrorKind::Unsupported,
        "setMaxLights: expected positive integer, got " + n.to_string(),
      ),
    )
  }
  @shader.set_max_lights_unchecked(n)
}

///|
/// Writes the normalized world-space direction of a light (transformed by the
/// light's world matrix) into `data` at `offset`.
pub fn write_world_light_direction(
  data : FixedArray[Double],
  offset : Int32,
  world : @math.Mat4,
  direction : @math.Vec3,
) -> Unit {
  let x = world[0] * direction.x +
    world[4] * direction.y +
    world[8] * direction.z
  let y = world[1] * direction.x +
    world[5] * direction.y +
    world[9] * direction.z
  let z = world[2] * direction.x +
    world[6] * direction.y +
    world[10] * direction.z
  let length = (x * x + y * y + z * z).sqrt()
  let inv_length = if length == 0.0 { 1.0 } else { 1.0 / length }
  data[offset] = x * inv_length
  data[offset + 1] = y * inv_length
  data[offset + 2] = z * inv_length
}

///|
pub fn Light::base(self : Light) -> LightBaseState {
  match self {
    Hemispheric(light) => light.base
    Directional(light) => light.base
    Point(light) => light.base
    Spot(light) => light.base
  }
}

///|
pub fn Light::light_version(self : Light) -> Int32 {
  self.base().light_version() + self.state().world_matrix_version()
}

///|
pub fn Light::shadow_generator(self : Light) -> ShadowGenerator? {
  self.base().shadow_generator
}

///|
pub fn Light::set_shadow_generator(
  self : Light,
  value : ShadowGenerator?,
) -> Unit {
  self.base().shadow_generator = value
  self.base().bump()
}

///|
pub fn Light::set_included_only_meshes(
  self : Light,
  value : Array[Mesh]?,
) -> Unit {
  self.base().included_only_meshes = value
  self.base().bump()
}

///|
pub fn Light::included_only_meshes(self : Light) -> Array[Mesh]? {
  self.base().included_only_meshes
}

///|
pub fn Light::set_excluded_meshes(self : Light, value : Array[Mesh]?) -> Unit {
  self.base().excluded_meshes = value
  self.base().bump()
}

///|
pub fn Light::excluded_meshes(self : Light) -> Array[Mesh]? {
  self.base().excluded_meshes
}

///|
pub fn Light::set_included_only_mesh_ids(
  self : Light,
  value : Array[String]?,
) -> Unit {
  self.base().included_only_mesh_ids = value
  self.base().bump()
}

///|
pub fn Light::included_only_mesh_ids(self : Light) -> Array[String]? {
  self.base().included_only_mesh_ids
}

///|
pub fn Light::set_excluded_mesh_ids(
  self : Light,
  value : Array[String]?,
) -> Unit {
  self.base().excluded_mesh_ids = value
  self.base().bump()
}

///|
pub fn Light::excluded_mesh_ids(self : Light) -> Array[String]? {
  self.base().excluded_mesh_ids
}
