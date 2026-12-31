// Shadow matrices, caster bounds and dirty versions.
// Ported from @babylonjs/lite@1.48.0 (Apache-2.0):
// src/shadow/{shadow-base,pcf-directional-shadow-generator,
// pcf-spotlight-shadow-generator,pcf-point-light-shadow-generator}.ts

///|
fn shadow_light_direction_world(light : Light) -> @math.Vec3 {
  let world = light.as_node().world_matrix()
  let dir = match light {
    Light::Directional(v) => v.direction.to_vec3()
    Light::Spot(v) => v.direction.to_vec3()
    Light::Hemispheric(v) => v.direction.to_vec3()
    Light::Point(_) => @math.Vec3::{ x: 0.0, y: 0.0, z: 0.0, }
  }
  let x = world[0] * dir.x + world[4] * dir.y + world[8] * dir.z
  let y = world[1] * dir.x + world[5] * dir.y + world[9] * dir.z
  let z = world[2] * dir.x + world[6] * dir.y + world[10] * dir.z
  let len = (x * x + y * y + z * z).sqrt()
  let inv = if len == 0.0 { 1.0 } else { 1.0 / len }
  @math.Vec3::{ x: x * inv, y: y * inv, z: z * inv, }
}

///|
fn shadow_build_light_view(
  dir : @math.Vec3,
  px : Double,
  py : Double,
  pz : Double,
) -> @math.Mat4 {
  let fx = dir.x
  let fy = dir.y
  let fz = dir.z
  let vertical = if fy < 0.0 { -fy > 0.99 } else { fy > 0.99 }
  let up_y = if vertical { 0.0 } else { 1.0 }
  let up_z = if vertical { 1.0 } else { 0.0 }
  let mut rx = up_y * fz - up_z * fy
  let mut ry = up_z * fx
  let mut rz = -up_y * fx
  let r_len = (rx * rx + ry * ry + rz * rz).sqrt()
  let r_inv = if r_len == 0.0 { 1.0 } else { 1.0 / r_len }
  rx = rx * r_inv
  ry = ry * r_inv
  rz = rz * r_inv
  let ux = fy * rz - fz * ry
  let uy = fz * rx - fx * rz
  let uz = fx * ry - fy * rx
  let out = @math.create_identity_mat4()
  out[0] = rx
  out[1] = ux
  out[2] = fx
  out[3] = 0.0
  out[4] = ry
  out[5] = uy
  out[6] = fy
  out[7] = 0.0
  out[8] = rz
  out[9] = uz
  out[10] = fz
  out[11] = 0.0
  out[12] = -(rx * px + ry * py + rz * pz)
  out[13] = -(ux * px + uy * py + uz * pz)
  out[14] = -(fx * px + fy * py + fz * pz)
  out[15] = 1.0
  out
}

///|
fn shadow_light_view(light : Light) -> @math.Mat4 {
  let dir = shadow_light_direction_world(light)
  let world = light.as_node().world_matrix()
  shadow_build_light_view(dir, world[12], world[13], world[14])
}

///|
priv struct ShadowCasterBox {
  world : @math.Mat4
  min : @math.Vec3Tuple
  max : @math.Vec3Tuple
}

///|

///|
/// Upstream `computeAabb` (local, non-world) — returns +/-Inf bounds for empty input.
fn shadow_aabb_of(
  positions : FixedArray[Double],
) -> (@math.Vec3Tuple, @math.Vec3Tuple) {
  let mut min_x = @double.infinity
  let mut min_y = @double.infinity
  let mut min_z = @double.infinity
  let mut max_x = @double.neg_infinity
  let mut max_y = @double.neg_infinity
  let mut max_z = @double.neg_infinity
  for i = 0; i + 2 < positions.length(); i = i + 3 {
    let x = positions[i]
    let y = positions[i + 1]
    let z = positions[i + 2]
    if x < min_x {
      min_x = x
    }
    if y < min_y {
      min_y = y
    }
    if z < min_z {
      min_z = z
    }
    if x > max_x {
      max_x = x
    }
    if y > max_y {
      max_y = y
    }
    if z > max_z {
      max_z = z
    }
  }
  ((min_x, min_y, min_z), (max_x, max_y, max_z))
}

///|
/// Exact `morphBoundsProvider.getLocalBounds` semantics from upstream
/// `enable-morph-target-shadows.ts`.
fn shadow_morph_provider_bounds(
  mesh : Mesh,
  fallback : (@math.Vec3Tuple, @math.Vec3Tuple)?,
) -> (@math.Vec3Tuple, @math.Vec3Tuple)? {
  let morph = match mesh.morph_targets {
    Some(m) => m
    None => return None
  }
  let base = match mesh.cpu_positions() {
    Some(p) =>
      if p.length() > 0 {
        Some(shadow_aabb_of(p))
      } else {
        match fallback {
          Some(f) => Some(f)
          None =>
            match (mesh.bound_min, mesh.bound_max) {
              (Some(lo), Some(hi)) => Some((lo, hi))
              _ => None
            }
        }
      }
    None =>
      match fallback {
        Some(f) => Some(f)
        None =>
          match (mesh.bound_min, mesh.bound_max) {
            (Some(lo), Some(hi)) => Some((lo, hi))
            _ => None
          }
      }
  }
  let (bmin, bmax) = match base {
    Some(b) => b
    None => return None
  }
  let mut min = bmin
  let mut max = bmax
  for t in 0..<morph.count {
    if t >= morph.targets.length() {
      continue
    }
    let range = shadow_aabb_of(morph.targets[t].positions)
    let weight = if t < morph.weights.length() { morph.weights[t] } else { 0.0 }
    if weight == 0.0 {
      continue
    }
    let target_min = if weight < 0.0 { range.1 } else { range.0 }
    let target_max = if weight < 0.0 { range.0 } else { range.1 }
    min = (
      min.0 + target_min.0 * weight,
      min.1 + target_min.1 * weight,
      min.2 + target_min.2 * weight,
    )
    max = (
      max.0 + target_max.0 * weight,
      max.1 + target_max.1 * weight,
      max.2 + target_max.2 * weight,
    )
  }
  Some((min, max))
}

///|
fn shadow_grow_corners(
  corners : FixedArray[Double],
  matrix : @math.Mat4,
  offset : Int32,
  min : @math.Vec3Tuple,
  max : @math.Vec3Tuple,
) -> (@math.Vec3Tuple, @math.Vec3Tuple) {
  let m0 = matrix[offset]
  let m1 = matrix[offset + 1]
  let m2 = matrix[offset + 2]
  let m4 = matrix[offset + 4]
  let m5 = matrix[offset + 5]
  let m6 = matrix[offset + 6]
  let m8 = matrix[offset + 8]
  let m9 = matrix[offset + 9]
  let m10 = matrix[offset + 10]
  let m12 = matrix[offset + 12]
  let m13 = matrix[offset + 13]
  let m14 = matrix[offset + 14]
  let mut nmin = min
  let mut nmax = max
  for i in 0..<8 {
    let lx = corners[i * 3]
    let ly = corners[i * 3 + 1]
    let lz = corners[i * 3 + 2]
    let x = m0 * lx + m4 * ly + m8 * lz + m12
    let y = m1 * lx + m5 * ly + m9 * lz + m13
    let z = m2 * lx + m6 * ly + m10 * lz + m14
    if x < nmin.0 {
      nmin = (x, nmin.1, nmin.2)
    }
    if y < nmin.1 {
      nmin = (nmin.0, y, nmin.2)
    }
    if z < nmin.2 {
      nmin = (nmin.0, nmin.1, z)
    }
    if x > nmax.0 {
      nmax = (x, nmax.1, nmax.2)
    }
    if y > nmax.1 {
      nmax = (nmax.0, y, nmax.2)
    }
    if z > nmax.2 {
      nmax = (nmax.0, nmax.1, z)
    }
  }
  (nmin, nmax)
}

///|
fn shadow_fill_extent_corners(
  corners : FixedArray[Double],
  lo : @math.Vec3Tuple,
  hi : @math.Vec3Tuple,
) -> Unit {
  for i in 0..<8 {
    let x = if (i & 1) != 0 { hi.0 } else { lo.0 }
    let y = if (i & 2) != 0 { hi.1 } else { lo.1 }
    let z = if (i & 4) != 0 { hi.2 } else { lo.2 }
    corners[i * 3] = animation_f32(x)
    corners[i * 3 + 1] = animation_f32(y)
    corners[i * 3 + 2] = animation_f32(z)
  }
}

///|
/// Exact `createSkeletonBoundsProvider` getLocalBounds math from upstream
/// `enable-skeleton-shadows.ts`: per-bone influenced-vertex bind boxes, or the
/// previous stage's composed corners when morph bounds preceded this stage.
fn shadow_skeleton_provider_bounds(
  mesh : Mesh,
  prev : (@math.Vec3Tuple, @math.Vec3Tuple)?,
) -> (@math.Vec3Tuple, @math.Vec3Tuple)? {
  let skeleton = match mesh.skeleton {
    Some(s) => s
    None => return prev
  }
  let positions = match mesh.cpu_positions() {
    Some(p) => if p.length() == 0 { return prev } else { p }
    None => return prev
  }
  let bone_count = skeleton.bone_count
  let bone_min = FixedArray::make(bone_count * 3, @double.infinity)
  let bone_max = FixedArray::make(bone_count * 3, @double.neg_infinity)
  let bone_used = Array::make(bone_count, false)
  let vertex_count = positions.length() / 3
  for v in 0..<vertex_count {
    for set in 0..<2 {
      let (joints, weights) = if set == 0 {
        (Some(skeleton.joints), Some(skeleton.weights))
      } else {
        (skeleton.joints1, skeleton.weights1)
      }
      match (joints, weights) {
        (Some(js), Some(ws)) =>
          for k in 0..<4 {
            let idx = v * 4 + k
            let w = if idx < ws.length() { ws[idx] } else { 0.0 }
            if w > 0.0 {
              let bone = if idx < js.length() { js[idx] } else { 0 }
              if bone >= 0 && bone < bone_count {
                let bo = bone * 3
                let vo = v * 3
                let px = positions[vo]
                let py = positions[vo + 1]
                let pz = positions[vo + 2]
                if px < bone_min[bo] {
                  bone_min[bo] = px
                }
                if py < bone_min[bo + 1] {
                  bone_min[bo + 1] = py
                }
                if pz < bone_min[bo + 2] {
                  bone_min[bo + 2] = pz
                }
                if px > bone_max[bo] {
                  bone_max[bo] = px
                }
                if py > bone_max[bo + 1] {
                  bone_max[bo + 1] = py
                }
                if pz > bone_max[bo + 2] {
                  bone_max[bo + 2] = pz
                }
                bone_used[bone] = true
              }
            }
          }
        _ => ()
      }
    }
  }
  // Union of all per-bone boxes (`cache.base` in upstream; +/-Inf when no bone used).
  let mut base_min = (@double.infinity, @double.infinity, @double.infinity)
  let mut base_max = (
    @double.neg_infinity, @double.neg_infinity, @double.neg_infinity,
  )
  for b in 0..<bone_count {
    if bone_used[b] {
      let o = b * 3
      base_min = (
        base_min.0.min(bone_min[o]),
        base_min.1.min(bone_min[o + 1]),
        base_min.2.min(bone_min[o + 2]),
      )
      base_max = (
        base_max.0.max(bone_max[o]),
        base_max.1.max(bone_max[o + 1]),
        base_max.2.max(bone_max[o + 2]),
      )
    }
  }
  let bones = skeleton.bone_matrices
  let composed = FixedArray::make(24, 0.0)
  if prev is Some(b) {
    shadow_fill_extent_corners(
      composed,
      (b.0.0.min(base_min.0), b.0.1.min(base_min.1), b.0.2.min(base_min.2)),
      (b.1.0.max(base_max.0), b.1.1.max(base_max.1), b.1.2.max(base_max.2)),
    )
  }
  let mut out_min = (@double.infinity, @double.infinity, @double.infinity)
  let mut out_max = (
    @double.neg_infinity, @double.neg_infinity, @double.neg_infinity,
  )
  let box_corners = FixedArray::make(24, 0.0)
  for b in 0..<bone_count {
    if bone_used[b] {
      let o = b * 3
      if (b + 1) * 16 <= bones.length() {
        if prev is Some(_) {
          let grown = shadow_grow_corners(
            composed,
            bones,
            b * 16,
            out_min,
            out_max,
          )
          out_min = grown.0
          out_max = grown.1
        } else {
          shadow_fill_extent_corners(
            box_corners,
            (bone_min[o], bone_min[o + 1], bone_min[o + 2]),
            (bone_max[o], bone_max[o + 1], bone_max[o + 2]),
          )
          let grown = shadow_grow_corners(
            box_corners,
            bones,
            b * 16,
            out_min,
            out_max,
          )
          out_min = grown.0
          out_max = grown.1
        }
      }
    }
  }
  if out_min.0.is_finite() {
    Some((out_min, out_max))
  } else {
    prev
  }
}

///|
fn shadow_local_bounds_expanded(
  mesh : Mesh,
  morph_shadows : Bool,
  skeleton_shadows : Bool,
) -> (@math.Vec3Tuple, @math.Vec3Tuple) {
  let default_min = mesh.bound_min.unwrap_or((-0.5, -0.5, -0.5))
  let default_max = mesh.bound_max.unwrap_or((0.5, 0.5, 0.5))
  let has_skel = skeleton_shadows && mesh.skeleton is Some(_)
  let has_morph = morph_shadows && mesh.morph_targets is Some(_)
  let bounds = if has_skel {
    let prev = if has_morph {
      shadow_morph_provider_bounds(mesh, None)
    } else {
      None
    }
    shadow_skeleton_provider_bounds(mesh, prev)
  } else if has_morph {
    shadow_morph_provider_bounds(mesh, None)
  } else {
    None
  }
  match bounds {
    Some(b) => b
    None => (default_min, default_max)
  }
}

///|
fn shadow_mesh_caster_boxes_with_bounds(
  mesh : Mesh,
  bmin : @math.Vec3Tuple,
  bmax : @math.Vec3Tuple,
) -> Array[ShadowCasterBox] {
  let out : Array[ShadowCasterBox] = []
  let world = mesh.world_matrix()
  match mesh.thin_instances {
    Some(ti) => {
      let count = if ti.count < ti.matrices.length() / 16 {
        ti.count
      } else {
        ti.matrices.length() / 16
      }
      for index in 0..<count {
        let base = index * 16
        let mut linear = 0.0
        for row in 0..<3 {
          for column in 0..<3 {
            linear = linear + ti.matrices[base + column * 4 + row].abs()
          }
        }
        if linear >= 1.0e-9 {
          let inst = @math.create_identity_mat4()
          for i in 0..<16 {
            inst[i] = ti.matrices[base + i]
          }
          inst[3] = 0.0
          inst[7] = 0.0
          inst[11] = 0.0
          inst[15] = 1.0
          out.push(ShadowCasterBox::{
            world: @math.multiply_mat4(world, inst),
            min: bmin,
            max: bmax,
          })
        }
      }
    }
    None => out.push(ShadowCasterBox::{ world, min: bmin, max: bmax, })
  }
  out
}

///|
fn shadow_mesh_caster_boxes_expanded(
  mesh : Mesh,
  morph_shadows : Bool,
  skeleton_shadows : Bool,
) -> Array[ShadowCasterBox] {
  if !morph_shadows && !skeleton_shadows {
    return shadow_mesh_caster_boxes(mesh)
  }
  let (bmin, bmax) = shadow_local_bounds_expanded(
    mesh, morph_shadows, skeleton_shadows,
  )
  shadow_mesh_caster_boxes_with_bounds(mesh, bmin, bmax)
}

///|
fn shadow_mesh_caster_boxes(mesh : Mesh) -> Array[ShadowCasterBox] {
  shadow_mesh_caster_boxes_with_bounds(
    mesh,
    mesh.bound_min.unwrap_or((-0.5, -0.5, -0.5)),
    mesh.bound_max.unwrap_or((0.5, 0.5, 0.5)),
  )
}

///|
fn shadow_compute_directional_matrix_expanded(
  light : Light,
  casters : Array[Mesh],
  ortho_min_z : Double,
  ortho_max_z : Double,
  morph_shadows : Bool,
  skeleton_shadows : Bool,
) -> (@math.Mat4, @math.Mat4) {
  let view = shadow_light_view(light)
  let view_proj = @math.create_identity_mat4()
  for i in 0..<16 {
    view_proj[i] = view[i]
  }
  for axis in 0..<3 {
    let depth_row = axis == 2
    let mut min = ortho_min_z
    let mut max = ortho_max_z
    if !depth_row {
      min = @double.infinity
      max = @double.neg_infinity
      for mesh in casters {
        for
          box in shadow_mesh_caster_boxes_expanded(
            mesh, morph_shadows, skeleton_shadows,
          ) {
          let w = box.world
          let mut lower = view[axis] * w[12] +
            view[4 + axis] * w[13] +
            view[8 + axis] * w[14] +
            view[12 + axis]
          let mut upper = lower
          let mins = [box.min.0, box.min.1, box.min.2]
          let maxs = [box.max.0, box.max.1, box.max.2]
          for column in 0..<3 {
            let mut coefficient = 0.0
            for inner in 0..<3 {
              coefficient = coefficient +
                view[inner * 4 + axis] * w[column * 4 + inner]
            }
            let a = coefficient * mins[column]
            let b = coefficient * maxs[column]
            if a < b {
              lower += a
              upper += b
            } else {
              lower += b
              upper += a
            }
          }
          if lower < min {
            min = lower
          }
          if upper > max {
            max = upper
          }
        }
      }
      if !min.is_finite() {
        min = -1.0
        max = 1.0
      }
    }
    let span = (max - min) * (if depth_row { 1.0 } else { 1.2 })
    let scale = (if depth_row { 1.0 } else { 2.0 }) / span
    let offset = -(if depth_row { min } else { max + min }) / span
    let mut column = 0
    while column < 16 {
      view_proj[column + axis] = view[column + axis] * scale +
        view[column + 3] * offset
      column += 4
    }
  }
  (view, view_proj)
}

///|
fn shadow_compute_directional_matrix(
  light : Light,
  casters : Array[Mesh],
  ortho_min_z : Double,
  ortho_max_z : Double,
) -> (@math.Mat4, @math.Mat4) {
  shadow_compute_directional_matrix_expanded(
    light, casters, ortho_min_z, ortho_max_z, false, false,
  )
}

///|
fn shadow_compute_spot_matrix(
  light : Light,
  near : Double,
  far : Double,
) -> (@math.Mat4, @math.Mat4) {
  let view = shadow_light_view(light)
  let angle = match light {
    Light::Spot(spot) => spot.angle
    _ => 1.0
  }
  let f = 1.0 / @cmath.tan(angle * 0.5)
  let proj = @math.create_identity_mat4()
  for i in 0..<16 {
    proj[i] = 0.0
  }
  proj[0] = f
  proj[5] = f
  proj[10] = far / (far - near)
  proj[11] = 1.0
  proj[14] = -(far * near) / (far - near)
  let vp = @math.create_identity_mat4()
  @math.multiply_mat4_into_buffer(vp, 0, proj, 0, view, 0)
  (view, vp)
}

///|
let omni_face_bases : Array[
  (Double, Double, Double, Double, Double, Double, Double, Double, Double),
] = [
  (0.0, 0.0, -1.0, 0.0, 1.0, 0.0, 1.0, 0.0, 0.0),
  (0.0, 0.0, 1.0, 0.0, 1.0, 0.0, -1.0, 0.0, 0.0),
  (1.0, 0.0, 0.0, 0.0, 0.0, -1.0, 0.0, 1.0, 0.0),
  (1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, -1.0, 0.0),
  (1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0),
  (-1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, -1.0),
]

///|
fn shadow_write_omni_matrices(
  light : Light,
  near : Double,
  far : Double,
  focal : Double,
) -> (FixedArray[Double], FixedArray[Double], FixedArray[Double]) {
  let world = light.as_node().world_matrix()
  let lx = world[12]
  let ly = world[13]
  let lz = world[14]
  let light_matrix = FixedArray::make(16, 0.0)
  let face_views = FixedArray::make(16 * 6, 0.0)
  let face_projs = FixedArray::make(16 * 6, 0.0)
  light_matrix[0] = 1.0
  light_matrix[5] = 1.0
  light_matrix[10] = 1.0
  light_matrix[12] = -lx
  light_matrix[13] = -ly
  light_matrix[14] = -lz
  light_matrix[15] = 1.0
  let depth_scale = far / (far - near)
  let depth_offset = -(far * near) / (far - near)
  for face in 0..<6 {
    let b = omni_face_bases[face]
    let v = face * 16
    for row in 0..<3 {
      let (vx, vy, vz) = if row == 0 {
        (b.0, b.1, b.2)
      } else if row == 1 {
        (b.3, b.4, b.5)
      } else {
        (b.6, b.7, b.8)
      }
      face_views[v + row] = vx
      face_views[v + 4 + row] = vy
      face_views[v + 8 + row] = vz
      face_views[v + 12 + row] = -(vx * lx + vy * ly + vz * lz)
    }
    face_views[v + 15] = 1.0
    let mut column = 0
    while column < 16 {
      let z = face_views[v + column + 2]
      face_projs[v + column] = focal * face_views[v + column]
      face_projs[v + column + 1] = focal * face_views[v + column + 1]
      face_projs[v + column + 2] = depth_scale * z +
        depth_offset * face_views[v + column + 3]
      face_projs[v + column + 3] = z
      column += 4
    }
  }
  (light_matrix, face_views, face_projs)
}

///|
fn shadow_bias_view_projection(vp : @math.Mat4, bias : Double) -> @math.Mat4 {
  let biased = @math.create_identity_mat4()
  for i in 0..<16 {
    biased[i] = vp[i]
  }
  let b = bias * 0.5
  biased[2] = biased[2] + b * biased[3]
  biased[6] = biased[6] + b * biased[7]
  biased[10] = biased[10] + b * biased[11]
  biased[14] = biased[14] + b * biased[15]
  biased
}

///|
fn shadow_caster_version(casters : Array[Mesh]) -> Int32 {
  let mut sum = 0
  for mesh in casters {
    sum += mesh.state.world_matrix_version()
    sum += mesh.state.visibility_version()
    match mesh.thin_instances {
      Some(ti) => sum += ti.version
      None => ()
    }
    match mesh.material {
      Some(visible) => {
        let terminal = @material.resolve_shadow_caster_material(visible)
        sum += @material.material_ubo_version(terminal)
      }
      None => ()
    }
  }
  sum
}

///|
fn shadow_caster_version_with_deform(
  casters : Array[Mesh],
  morph_shadows : Bool,
  skeleton_shadows : Bool,
) -> Int32 {
  let mut sum = shadow_caster_version(casters)
  if morph_shadows || skeleton_shadows {
    for mesh in casters {
      sum += mesh.deformation_version * 2
      match mesh.morph_targets {
        Some(morph) => sum += morph.deformation_version()
        None => ()
      }
      match mesh.skeleton {
        Some(skeleton) => sum += skeleton.deformation_version()
        None => ()
      }
    }
  }
  sum
}

///|
fn shadow_light_visibility_version(light : Light) -> Int32 {
  light.state().visibility_version()
}

///|
fn shadow_light_matrix_dirty(sg : ShadowGenerator, version : Int32) -> Bool {
  if sg.last_caster_version == version &&
    sg.last_light_version == sg.light.light_version() &&
    sg.last_visibility_version == shadow_light_visibility_version(sg.light) &&
    !sg.force_refresh_every_frame &&
    !sg.needs_render {
    return false
  }
  true
}
