// Ported from @babylonjs/lite@1.48.0 (Apache-2.0): src/camera/arc-rotate.ts,
// src/camera/camera.ts, src/math/write-look-at-world-mat4-lh-into-buffer.ts.

///|
/// Orbit camera: pure data with no scene knowledge. Every mutable field has a
/// setter; the pose fields (`alpha` / `beta` / `radius` / `target`) and its
/// `parent` (`IWorldMatrixProvider?`) invalidate the cached world matrix.
pub struct ArcRotateCamera {
  id : Int32
  children : Array[&SceneNode]
  mut parent : &IWorldMatrixProvider?
  mut parent_version : Int32
  local_matrix : @math.Mat4
  mut name : String?
  mut alpha : Double
  mut beta : Double
  mut radius : Double
  target : @math.ObservableVec3
  mut fov : Double
  mut near_plane : Double
  mut far_plane : Double
  mut inertia : Double
  mut panning_inertia : Double
  mut angular_sensibility : Double
  mut panning_sensibility : Double
  mut wheel_precision : Double
  mut inertial_alpha_offset : Double
  mut inertial_beta_offset : Double
  mut inertial_radius_offset : Double
  mut inertial_panning_x : Double
  mut inertial_panning_y : Double
  mut lower_alpha_limit : Double?
  mut upper_alpha_limit : Double?
  mut lower_beta_limit : Double?
  mut upper_beta_limit : Double?
  mut lower_radius_limit : Double?
  mut upper_radius_limit : Double?
  mut limits_hook_installed : Bool
  dirty : DirtyFlag
  world_matrix : @math.Mat4
  mut world_matrix_version : Int32
  mut cached : Bool
}

///|
/// Upstream `Camera` is an interface; S2 has a single camera kind, so
/// `Camera` is an alias of `ArcRotateCamera` (see docs/divergences.md).
pub type Camera = ArcRotateCamera

///|
/// Create a bare ArcRotateCamera with given params. Pure data, no scene knowledge.
pub fn create_arc_rotate_camera(
  alpha : Double,
  beta : Double,
  radius : Double,
  target : @math.Vec3,
) -> ArcRotateCamera {
  let dirty = DirtyFlag::{ dirty: true, }
  {
    id: next_entity_id(),
    children: [],
    parent: None,
    parent_version: 0,
    local_matrix: @math.create_identity_mat4(),
    name: None,
    alpha,
    beta,
    radius,
    target: @math.ObservableVec3::new(target.x, target.y, target.z, fn() {
      dirty.dirty = true
    }),
    fov: 0.8,
    near_plane: 0.1,
    far_plane: 1000.0,
    inertia: 0.9,
    panning_inertia: 0.9,
    angular_sensibility: 1000.0,
    panning_sensibility: 50.0,
    wheel_precision: 3.0,
    inertial_alpha_offset: 0.0,
    inertial_beta_offset: 0.0,
    inertial_radius_offset: 0.0,
    inertial_panning_x: 0.0,
    inertial_panning_y: 0.0,
    lower_alpha_limit: None,
    upper_alpha_limit: None,
    lower_beta_limit: None,
    upper_beta_limit: None,
    lower_radius_limit: None,
    upper_radius_limit: None,
    limits_hook_installed: false,
    dirty,
    world_matrix: @math.create_identity_mat4(),
    world_matrix_version: 0,
    cached: false,
  }
}

///|
pub fn ArcRotateCamera::set_name(
  self : ArcRotateCamera,
  name : String?,
) -> Unit {
  self.name = name
}

///|

///|
/// Clamps the camera pose into its configured alpha/beta/radius limits in
/// place, zeroing the matching inertial offset when a bound is hit so momentum
/// cannot keep driving into the wall (upstream `clampCameraToLimits`).
fn ArcRotateCamera::clamp_to_limits(self : ArcRotateCamera) -> Unit {
  if !self.limits_hook_installed {
    return
  }
  let radius_clamped = match self.lower_radius_limit {
    Some(limit) =>
      if self.radius < limit {
        self.radius = limit
        true
      } else {
        false
      }
    None => false
  }
  if radius_clamped {
    self.inertial_radius_offset = 0.0
  } else {
    match self.upper_radius_limit {
      Some(limit) =>
        if self.radius > limit {
          self.radius = limit
          self.inertial_radius_offset = 0.0
        }
      None => ()
    }
  }
  let beta_clamped = match self.lower_beta_limit {
    Some(limit) =>
      if self.beta < limit {
        self.beta = limit
        true
      } else {
        false
      }
    None => false
  }
  if beta_clamped {
    self.inertial_beta_offset = 0.0
  } else {
    match self.upper_beta_limit {
      Some(limit) =>
        if self.beta > limit {
          self.beta = limit
          self.inertial_beta_offset = 0.0
        }
      None => ()
    }
  }
  let alpha_clamped = match self.lower_alpha_limit {
    Some(limit) =>
      if self.alpha < limit {
        self.alpha = limit
        true
      } else {
        false
      }
    None => false
  }
  if alpha_clamped {
    self.inertial_alpha_offset = 0.0
  } else {
    match self.upper_alpha_limit {
      Some(limit) =>
        if self.alpha > limit {
          self.alpha = limit
          self.inertial_alpha_offset = 0.0
        }
      None => ()
    }
  }
}

///|
pub fn ArcRotateCamera::set_alpha(
  self : ArcRotateCamera,
  alpha : Double,
) -> Unit {
  self.alpha = alpha
  self.clamp_to_limits()
  self.dirty.dirty = true
}

///|
pub fn ArcRotateCamera::set_beta(self : ArcRotateCamera, beta : Double) -> Unit {
  self.beta = beta
  self.clamp_to_limits()
  self.dirty.dirty = true
}

///|
pub fn ArcRotateCamera::set_radius(
  self : ArcRotateCamera,
  radius : Double,
) -> Unit {
  self.radius = radius
  self.clamp_to_limits()
  self.dirty.dirty = true
}

///|
pub fn ArcRotateCamera::set_fov(self : ArcRotateCamera, fov : Double) -> Unit {
  self.fov = fov
}

///|
pub fn ArcRotateCamera::set_near_plane(
  self : ArcRotateCamera,
  near_plane : Double,
) -> Unit {
  self.near_plane = near_plane
}

///|
pub fn ArcRotateCamera::set_far_plane(
  self : ArcRotateCamera,
  far_plane : Double,
) -> Unit {
  self.far_plane = far_plane
}

///|
pub fn ArcRotateCamera::set_inertia(
  self : ArcRotateCamera,
  inertia : Double,
) -> Unit {
  self.inertia = inertia
}

///|
pub fn ArcRotateCamera::set_panning_inertia(
  self : ArcRotateCamera,
  panning_inertia : Double,
) -> Unit {
  self.panning_inertia = panning_inertia
}

///|
pub fn ArcRotateCamera::set_angular_sensibility(
  self : ArcRotateCamera,
  angular_sensibility : Double,
) -> Unit {
  self.angular_sensibility = angular_sensibility
}

///|
pub fn ArcRotateCamera::set_panning_sensibility(
  self : ArcRotateCamera,
  panning_sensibility : Double,
) -> Unit {
  self.panning_sensibility = panning_sensibility
}

///|
pub fn ArcRotateCamera::set_wheel_precision(
  self : ArcRotateCamera,
  wheel_precision : Double,
) -> Unit {
  self.wheel_precision = wheel_precision
}

///|
pub fn ArcRotateCamera::set_inertial_alpha_offset(
  self : ArcRotateCamera,
  offset : Double,
) -> Unit {
  self.inertial_alpha_offset = offset
}

///|
pub fn ArcRotateCamera::set_inertial_beta_offset(
  self : ArcRotateCamera,
  offset : Double,
) -> Unit {
  self.inertial_beta_offset = offset
}

///|
pub fn ArcRotateCamera::set_inertial_radius_offset(
  self : ArcRotateCamera,
  offset : Double,
) -> Unit {
  self.inertial_radius_offset = offset
}

///|
pub fn ArcRotateCamera::set_inertial_panning_x(
  self : ArcRotateCamera,
  offset : Double,
) -> Unit {
  self.inertial_panning_x = offset
}

///|
pub fn ArcRotateCamera::set_inertial_panning_y(
  self : ArcRotateCamera,
  offset : Double,
) -> Unit {
  self.inertial_panning_y = offset
}

///|
/// The camera's local eye position, derived from the orbit parameters.
fn ArcRotateCamera::eye_position(self : ArcRotateCamera) -> @math.Vec3 {
  let cos_a = @cmath.cos(self.alpha)
  let sin_a = @cmath.sin(self.alpha)
  let cos_b = @cmath.cos(self.beta)
  let mut sin_b = @cmath.sin(self.beta)
  if sin_b == 0.0 {
    sin_b = 1.0e-4
  }
  let t = self.target.to_vec3()
  {
    x: t.x + self.radius * cos_a * sin_b,
    y: t.y + self.radius * cos_b,
    z: t.z + self.radius * sin_a * sin_b,
  }
}

///|
/// Recompute the camera-to-world matrix when the local pose or an ancestor
/// (`parent` world matrix version) changed. Local look-at is built into
/// `local_matrix` first, then composed with `parent.world_matrix` (upstream
/// `createWorldMatrixState`: `parent.worldMatrix * local`).
fn ArcRotateCamera::recompute_world_if_needed(self : ArcRotateCamera) -> Unit {
  let parent_version = match self.parent {
    Some(p) => p.world_matrix_version()
    None => 0
  }
  if self.dirty.dirty || !self.cached || parent_version != self.parent_version {
    write_look_at_world_mat4_lh_into_buffer(
      self.local_matrix,
      self.eye_position(),
      self.target.to_vec3(),
      { x: 0.0, y: 1.0, z: 0.0, },
    )
    match self.parent {
      Some(p) =>
        @math.multiply_mat4_into_buffer(
          self.world_matrix,
          0,
          p.world_matrix(),
          0,
          self.local_matrix,
          0,
        )
      None =>
        for i in 0..<16 {
          self.world_matrix[i] = self.local_matrix[i]
        }
    }
    self.parent_version = parent_version
    self.dirty.dirty = false
    self.cached = true
    self.world_matrix_version = self.world_matrix_version + 1
  }
}

///|
pub impl IWorldMatrixProvider for ArcRotateCamera with fn world_matrix(self) -> @math.Mat4 {
  self.recompute_world_if_needed()
  self.world_matrix
}

///|
pub impl IWorldMatrixProvider for ArcRotateCamera with fn world_matrix_version(
  self,
) -> Int32 {
  self.recompute_world_if_needed()
  self.world_matrix_version
}

///|
pub impl IParentable for ArcRotateCamera with fn parent(self) -> &IWorldMatrixProvider? {
  self.parent
}

///|
pub impl IParentable for ArcRotateCamera with fn set_parent(
  self,
  parent : &IWorldMatrixProvider?,
) -> Unit {
  self.parent = parent
  self.cached = false
}

///|
pub extend ArcRotateCamera with IWorldMatrixProvider::{
  world_matrix,
  world_matrix_version,
}

///|
pub extend ArcRotateCamera with IParentable::{parent, set_parent}

///|
/// Write the camera-to-world matrix for an eye looking at `target` — the
/// inverse of the `create_look_at_mat4_lh` view matrix, built directly.
/// Columns are `[xAxis, yAxis, zAxis, eye]`. Degenerate input (eye on target,
/// or the view direction parallel to `up`) leaves an identity rotation with
/// the eye translation.
fn write_look_at_world_mat4_lh_into_buffer(
  out : @math.Mat4,
  eye : @math.Vec3,
  target : @math.Vec3,
  up : @math.Vec3,
) -> Unit {
  out[3] = 0.0
  out[7] = 0.0
  out[11] = 0.0
  out[12] = eye.x
  out[13] = eye.y
  out[14] = eye.z
  out[15] = 1.0
  let mut zx = target.x - eye.x
  let mut zy = target.y - eye.y
  let mut zz = target.z - eye.z
  let z_len = (zx * zx + zy * zy + zz * zz).sqrt()
  let mut xx = 0.0
  let mut xy = 0.0
  let mut xz = 0.0
  let mut x_len = 0.0
  if z_len >= 1.0e-10 {
    let inv_z = 1.0 / z_len
    zx = zx * inv_z
    zy = zy * inv_z
    zz = zz * inv_z
    xx = up.y * zz - up.z * zy
    xy = up.z * zx - up.x * zz
    xz = up.x * zy - up.y * zx
    x_len = (xx * xx + xy * xy + xz * xz).sqrt()
  }
  if x_len < 1.0e-10 {
    out[0] = 1.0
    out[1] = 0.0
    out[2] = 0.0
    out[4] = 0.0
    out[5] = 1.0
    out[6] = 0.0
    out[8] = 0.0
    out[9] = 0.0
    out[10] = 1.0
    return
  }
  let inv_x = 1.0 / x_len
  xx = xx * inv_x
  xy = xy * inv_x
  xz = xz * inv_x
  out[0] = xx
  out[1] = xy
  out[2] = xz
  out[4] = zy * xz - zz * xy
  out[5] = zz * xx - zx * xz
  out[6] = zx * xy - zy * xx
  out[8] = zx
  out[9] = zy
  out[10] = zz
}

///|
/// Compute the view matrix for a camera (the inverse of its world matrix,
/// built directly like upstream).
pub fn get_view_matrix(camera : Camera) -> @math.Mat4 {
  let w = camera.world_matrix()
  let v = @math.create_identity_mat4()
  let cx = w[12]
  let cy = w[13]
  let cz = w[14]
  v[0] = w[0]
  v[1] = w[4]
  v[2] = w[8]
  v[3] = 0.0
  v[4] = w[1]
  v[5] = w[5]
  v[6] = w[9]
  v[7] = 0.0
  v[8] = w[2]
  v[9] = w[6]
  v[10] = w[10]
  v[11] = 0.0
  v[12] = -(w[0] * cx + w[1] * cy + w[2] * cz)
  v[13] = -(w[4] * cx + w[5] * cy + w[6] * cz)
  v[14] = -(w[8] * cx + w[9] * cy + w[10] * cz)
  v[15] = 1.0
  v
}

///|
/// Compute the perspective projection matrix (reverse-Z, zero-to-one depth).
pub fn get_projection_matrix(
  camera : Camera,
  aspect_ratio : Double,
) -> @math.Mat4 {
  @math.create_perspective_mat4_lh(
    camera.fov,
    aspect_ratio,
    camera.near_plane,
    camera.far_plane,
  )
}

///|
/// Compute the view-projection matrix.
pub fn get_view_projection_matrix(
  camera : Camera,
  aspect_ratio : Double,
) -> @math.Mat4 {
  @math.multiply_mat4(
    get_projection_matrix(camera, aspect_ratio),
    get_view_matrix(camera),
  )
}

///|
/// Get the world-space position of a camera.
pub fn get_camera_position(camera : Camera) -> @math.Vec3 {
  let w = camera.world_matrix()
  { x: w[12], y: w[13], z: w[14], }
}

///|
/// Orbit limits for `set_camera_limits`; `None` leaves that side unbounded
/// (and clears a previously-set bound on that side).
pub(all) struct ArcRotateCameraLimits {
  lower_alpha_limit : Double?
  upper_alpha_limit : Double?
  lower_beta_limit : Double?
  upper_beta_limit : Double?
  lower_radius_limit : Double?
  upper_radius_limit : Double?
}

///|
/// Creates camera limits; every field is optional and `None` means unbounded.
pub fn ArcRotateCameraLimits::new(
  lower_alpha_limit? : Double,
  upper_alpha_limit? : Double,
  lower_beta_limit? : Double,
  upper_beta_limit? : Double,
  lower_radius_limit? : Double,
  upper_radius_limit? : Double,
) -> ArcRotateCameraLimits {
  {
    lower_alpha_limit,
    upper_alpha_limit,
    lower_beta_limit,
    upper_beta_limit,
    lower_radius_limit,
    upper_radius_limit,
  }
}

///|
/// Configure orbit/zoom limits on an `ArcRotateCamera`: stores the provided
/// bounds, clamps the current pose into range immediately (zeroing inertia at
/// the hit bound) and makes the alpha/beta/radius setters self-clamp, matching
/// upstream `setCameraLimits`. Returns a disposer that removes the self-clamp
/// hook while retaining the stored bounds, like upstream.
pub fn set_camera_limits(
  camera : ArcRotateCamera,
  limits : ArcRotateCameraLimits,
  scene? : SceneContext,
) -> () -> Unit {
  let _ = scene
  camera.lower_alpha_limit = limits.lower_alpha_limit
  camera.upper_alpha_limit = limits.upper_alpha_limit
  camera.lower_beta_limit = limits.lower_beta_limit
  camera.upper_beta_limit = limits.upper_beta_limit
  camera.lower_radius_limit = limits.lower_radius_limit
  camera.upper_radius_limit = limits.upper_radius_limit
  camera.limits_hook_installed = true
  camera.clamp_to_limits()
  fn() -> Unit { camera.limits_hook_installed = false }
}
