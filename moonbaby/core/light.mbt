// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): src/light/light-base.ts,
// src/light/hemispheric.ts, src/light/directional-light.ts.

///|
/// A hemispheric light — plain data; the caller adds it to a scene.
/// Matches Babylon.js HemisphericLight behaviour.
pub struct HemisphericLight {
  state : NodeState
  id : Int32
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
  {
    state: NodeState::new(""),
    id: next_entity_id(),
    direction: @math.ObservableVec3::new(d.x, d.y, d.z, fn() { () }),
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
}

///|
pub fn HemisphericLight::set_diffuse_color(
  self : HemisphericLight,
  color : @math.Color3,
) -> Unit {
  self.diffuse_color = color
}

///|
pub fn HemisphericLight::set_specular_color(
  self : HemisphericLight,
  color : @math.Color3,
) -> Unit {
  self.specular_color = color
}

///|
pub fn HemisphericLight::set_ground_color(
  self : HemisphericLight,
  color : @math.Color3,
) -> Unit {
  self.ground_color = color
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
  {
    state: NodeState::new(""),
    id: next_entity_id(),
    direction: @math.ObservableVec3::new(
      direction.x,
      direction.y,
      direction.z,
      fn() { () },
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
}

///|
pub fn DirectionalLight::set_diffuse(
  self : DirectionalLight,
  color : @math.Color3,
) -> Unit {
  self.diffuse = color
}

///|
pub fn DirectionalLight::set_specular(
  self : DirectionalLight,
  color : @math.Color3,
) -> Unit {
  self.specular = color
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
/// A scene light. Upstream models lights as an open `LightBase` interface with
/// one implementation per light type; moonbaby uses a closed union so the
/// render path can read concrete data (see docs/divergences.md).
pub(all) enum Light {
  Hemispheric(HemisphericLight)
  Directional(DirectionalLight)
}

///|
pub fn Light::light_type(self : Light) -> String {
  match self {
    Hemispheric(light) => light.light_type()
    Directional(light) => light.light_type()
  }
}

///|
pub fn Light::id(self : Light) -> Int32 {
  match self {
    Hemispheric(light) => light.id
    Directional(light) => light.id
  }
}

///|
pub fn Light::state(self : Light) -> NodeState {
  match self {
    Hemispheric(light) => light.state
    Directional(light) => light.state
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
  }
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
