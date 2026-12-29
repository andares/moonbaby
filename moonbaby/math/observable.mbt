// Ported from @babylonjs/lite@1.48.0 (Apache-2.0):
// src/math/observable-vec3.ts, src/math/observable-quat.ts.

///|
/// A Vec3 whose component setters fire an `on_dirty` callback when a component
/// actually changes.
pub struct ObservableVec3 {
  mut x_ : Double
  mut y_ : Double
  mut z_ : Double
  on_dirty : () -> Unit
}

///|
pub fn ObservableVec3::new(
  x : Double,
  y : Double,
  z : Double,
  on_dirty : () -> Unit,
) -> ObservableVec3 {
  { x_: x, y_: y, z_: z, on_dirty, }
}

///|
pub fn ObservableVec3::x(self : ObservableVec3) -> Double {
  self.x_
}

///|
pub fn ObservableVec3::y(self : ObservableVec3) -> Double {
  self.y_
}

///|
pub fn ObservableVec3::z(self : ObservableVec3) -> Double {
  self.z_
}

///|
pub fn ObservableVec3::set_x(self : ObservableVec3, v : Double) -> Unit {
  if self.x_ != v {
    self.x_ = v
    (self.on_dirty)()
  }
}

///|
pub fn ObservableVec3::set_y(self : ObservableVec3, v : Double) -> Unit {
  if self.y_ != v {
    self.y_ = v
    (self.on_dirty)()
  }
}

///|
pub fn ObservableVec3::set_z(self : ObservableVec3, v : Double) -> Unit {
  if self.z_ != v {
    self.z_ = v
    (self.on_dirty)()
  }
}

///|
/// Bulk set — one dirty notification instead of three.
pub fn ObservableVec3::set(
  self : ObservableVec3,
  x : Double,
  y : Double,
  z : Double,
) -> Unit {
  self.x_ = x
  self.y_ = y
  self.z_ = z
  (self.on_dirty)()
}

///|
/// Copy values from another vector.
pub fn ObservableVec3::copy_from(self : ObservableVec3, v : Vec3) -> Unit {
  self.set(v.x, v.y, v.z)
}

///|
/// Copy into a `FixedArray[Double]` at `offset`.
pub fn ObservableVec3::to_array(
  self : ObservableVec3,
  out : FixedArray[Double],
  offset~ : Int32 = 0,
) -> Unit {
  out[offset] = self.x_
  out[offset + 1] = self.y_
  out[offset + 2] = self.z_
}

///|
/// Snapshot the current value as a plain `Vec3`.
pub fn ObservableVec3::to_vec3(self : ObservableVec3) -> Vec3 {
  { x: self.x_, y: self.y_, z: self.z_, }
}

///|
/// A Quat whose setters fire an `on_dirty` callback when a component actually
/// changes, with a monotonic `version` counter.
pub struct ObservableQuat {
  mut x_ : Double
  mut y_ : Double
  mut z_ : Double
  mut w_ : Double
  mut version_ : Int32
  on_dirty : () -> Unit
}

///|
pub fn ObservableQuat::new(
  x : Double,
  y : Double,
  z : Double,
  w : Double,
  on_dirty : () -> Unit,
) -> ObservableQuat {
  { x_: x, y_: y, z_: z, w_: w, version_: 0, on_dirty, }
}

///|
/// Monotonic change counter — incremented whenever any component changes.
pub fn ObservableQuat::version(self : ObservableQuat) -> Int32 {
  self.version_
}

///|
pub fn ObservableQuat::x(self : ObservableQuat) -> Double {
  self.x_
}

///|
pub fn ObservableQuat::y(self : ObservableQuat) -> Double {
  self.y_
}

///|
pub fn ObservableQuat::z(self : ObservableQuat) -> Double {
  self.z_
}

///|
pub fn ObservableQuat::w(self : ObservableQuat) -> Double {
  self.w_
}

///|
pub fn ObservableQuat::set_x(self : ObservableQuat, v : Double) -> Unit {
  if self.x_ != v {
    self.x_ = v
    self.version_ += 1
    (self.on_dirty)()
  }
}

///|
pub fn ObservableQuat::set_y(self : ObservableQuat, v : Double) -> Unit {
  if self.y_ != v {
    self.y_ = v
    self.version_ += 1
    (self.on_dirty)()
  }
}

///|
pub fn ObservableQuat::set_z(self : ObservableQuat, v : Double) -> Unit {
  if self.z_ != v {
    self.z_ = v
    self.version_ += 1
    (self.on_dirty)()
  }
}

///|
pub fn ObservableQuat::set_w(self : ObservableQuat, v : Double) -> Unit {
  if self.w_ != v {
    self.w_ = v
    self.version_ += 1
    (self.on_dirty)()
  }
}

///|
/// Bulk set — one dirty notification instead of four.
pub fn ObservableQuat::set(
  self : ObservableQuat,
  x : Double,
  y : Double,
  z : Double,
  w : Double,
) -> Unit {
  self.x_ = x
  self.y_ = y
  self.z_ = z
  self.w_ = w
  self.version_ += 1
  (self.on_dirty)()
}

///|
/// Copy values from another quaternion.
pub fn ObservableQuat::copy_from(self : ObservableQuat, q : Quat) -> Unit {
  self.set(q.x, q.y, q.z, q.w)
}

///|
/// Copy into a `FixedArray[Double]` at `offset`.
pub fn ObservableQuat::to_array(
  self : ObservableQuat,
  out : FixedArray[Double],
  offset~ : Int32 = 0,
) -> Unit {
  out[offset] = self.x_
  out[offset + 1] = self.y_
  out[offset + 2] = self.z_
  out[offset + 3] = self.w_
}

///|
/// Snapshot the current value as a plain `Quat`.
pub fn ObservableQuat::to_quat(self : ObservableQuat) -> Quat {
  { x: self.x_, y: self.y_, z: self.z_, w: self.w_, }
}
