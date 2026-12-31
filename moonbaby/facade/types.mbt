// Public option/result types of the facade `mount` API.

///|
/// Facade-level option validation error (a plain JS rejection carries
/// `{ code: -1, message }`; it has no upstream LiteError code).
pub suberror FacadeError {
  InvalidOption(String)
}

///|
/// Which loader handles the `environment` option.
pub(all) enum EnvironmentKind {
  /// Radiance `.hdr` panorama (`load_hdr_environment`).
  Hdr
  /// Babylon `.env` environment (`load_environment`).
  EnvFile
}

///|
pub(all) struct EnvironmentSpec {
  url : String
  kind : EnvironmentKind
}

///|
pub(all) struct CameraSpec {
  alpha : Double?
  beta : Double?
  radius : Double?
  target : @math.Vec3?
}

///|
pub(all) struct AnimationSpec {
  autoplay : Bool
  clip : String?
  looping : Bool?
}

///|
pub(all) enum MaterialType {
  Pbr
  Standard
}

///|
pub(all) struct MaterialSpec {
  kind : MaterialType
  base_color : @math.Color4?
  metallic : Double?
  roughness : Double?
  emissive : @math.Color3?
  alpha : Double?
}

///|
pub(all) enum PrimitiveShape {
  Sphere(@mesh.SphereOptions)
  Box(@mesh.BoxOptions)
  Ground(@mesh.GroundOptions)
  Plane(@mesh.PlaneOptions)
  Torus(@mesh.TorusOptions)
}

///|
pub(all) struct PrimitiveSpec {
  shape : PrimitiveShape
  position : (Double, Double, Double)?
  rotation : (Double, Double, Double, Double)?
  scale : (Double, Double, Double)?
  material : MaterialSpec?
}

///|
pub(all) struct ToneMappingSpec {
  exposure : Double?
  contrast : Double?
}

///|
pub(all) struct MountOptions {
  model : String?
  environment : EnvironmentSpec?
  camera : CameraSpec?
  shadows : Bool
  background : @gpu.Color?
  primitives : Array[PrimitiveSpec]
  animation : AnimationSpec
  tone_mapping : ToneMappingSpec?
  on_pick : @js.JsValue?
}
