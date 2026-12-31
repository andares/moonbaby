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
fn shadow_expand_morph_bounds(
  mesh : Mesh,
  bmin : @math.Vec3Tuple,
  bmax : @math.Vec3Tuple,
) -> (@math.Vec3Tuple, @math.Vec3Tuple) {
  let morph = match mesh.morph_targets {
    Some(m) => m
    None => return (bmin, bmax)
  }
  let mut min = bmin
  let mut max = bmax
  for t, target in morph.targets {
    let mut dmin = (@double.infinity, @double.infinity, @double.infinity)
    let mut dmax = (
      @double.neg_infinity, @double.neg_infinity, @double.neg_infinity,
    )
    let count = target.positions.length() / 3
    for v = 0; v < count; v = v + 1 {
      let base = v * 3
      for c = 0; c < 3; c = c + 1 {
        let value = target.positions[base + c]
        if c == 0 {
          dmin = (dmin.0.min(value), dmin.1, dmin.2)
          dmax = (dmax.0.max(value), dmax.1, dmax.2)
        } else if c == 1 {
          dmin = (dmin.0, dmin.1.min(value), dmin.2)
          dmax = (dmax.0, dmax.1.max(value), dmax.2)
        } else {
          dmin = (dmin.0, dmin.1, dmin.2.min(value))
          dmax = (dmax.0, dmax.1, dmax.2.max(value))
        }
      }
    }
    if !dmin.0.is_finite() || !dmax.0.is_finite() {
      continue
    }
    let weight = if t < morph.weights.length() { morph.weights[t] } else { 0.0 }
    let lo = (
      if weight >= 0.0 {
        dmin.0 * weight
      } else {
        dmax.0 * weight
      },
      if weight >= 0.0 {
        dmin.1 * weight
      } else {
        dmax.1 * weight
      },
      if weight >= 0.0 {
        dmin.2 * weight
      } else {
        dmax.2 * weight
      },
    )
    let hi = (
      if weight >= 0.0 {
        dmax.0 * weight
      } else {
        dmin.0 * weight
      },
      if weight >= 0.0 {
        dmax.1 * weight
      } else {
        dmin.1 * weight
      },
      if weight >= 0.0 {
        dmax.2 * weight
      } else {
        dmin.2 * weight
      },
    )
    min = (min.0 + lo.0, min.1 + lo.1, min.2 + lo.2)
    max = (max.0 + hi.0, max.1 + hi.1, max.2 + hi.2)
  }
  (min, max)
}

///|
fn shadow_transform_box(
  matrix : @math.Mat4,
  min : @math.Vec3Tuple,
  max : @math.Vec3Tuple,
) -> (@math.Vec3Tuple, @math.Vec3Tuple) {
  let mins = [min.0, min.1, min.2]
  let maxs = [max.0, max.1, max.2]
  let mut out_min = (@double.infinity, @double.infinity, @double.infinity)
  let mut out_max = (
    @double.neg_infinity, @double.neg_infinity, @double.neg_infinity,
  )
  for i = 0; i < 8; i = i + 1 {
    let x = if (i & 1) == 0 { mins[0] } else { maxs[0] }
    let y = if (i & 2) == 0 { mins[1] } else { maxs[1] }
    let z = if (i & 4) == 0 { mins[2] } else { maxs[2] }
    let tx = matrix[0] * x + matrix[4] * y + matrix[8] * z + matrix[12]
    let ty = matrix[1] * x + matrix[5] * y + matrix[9] * z + matrix[13]
    let tz = matrix[2] * x + matrix[6] * y + matrix[10] * z + matrix[14]
    out_min = (out_min.0.min(tx), out_min.1.min(ty), out_min.2.min(tz))
    out_max = (out_max.0.max(tx), out_max.1.max(ty), out_max.2.max(tz))
  }
  (out_min, out_max)
}

///|
fn shadow_expand_skeleton_bounds(
  mesh : Mesh,
  bmin : @math.Vec3Tuple,
  bmax : @math.Vec3Tuple,
) -> (@math.Vec3Tuple, @math.Vec3Tuple) {
  let skeleton = match mesh.skeleton {
    Some(s) => s
    None => return (bmin, bmax)
  }
  let mut overall_min = (@double.infinity, @double.infinity, @double.infinity)
  let mut overall_max = (
    @double.neg_infinity, @double.neg_infinity, @double.neg_infinity,
  )
  for bone = 0; bone < skeleton.bone_count; bone = bone + 1 {
    let base = bone * 16
    if base + 16 > skeleton.bone_matrices.length() {
      continue
    }
    let mat = FixedArray::make(16, 0.0)
    for c = 0; c < 16; c = c + 1 {
      mat[c] = skeleton.bone_matrices[base + c]
    }
    let (m, x) = shadow_transform_box(mat, bmin, bmax)
    overall_min = (
      overall_min.0.min(m.0),
      overall_min.1.min(m.1),
      overall_min.2.min(m.2),
    )
    overall_max = (
      overall_max.0.max(x.0),
      overall_max.1.max(x.1),
      overall_max.2.max(x.2),
    )
  }
  if !overall_min.0.is_finite() {
    (bmin, bmax)
  } else {
    (overall_min, overall_max)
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
  let mut bmin = mesh.bound_min.unwrap_or((-0.5, -0.5, -0.5))
  let mut bmax = mesh.bound_max.unwrap_or((0.5, 0.5, 0.5))
  if morph_shadows {
    let (m, x) = shadow_expand_morph_bounds(mesh, bmin, bmax)
    bmin = m
    bmax = x
  }
  if skeleton_shadows {
    let (m, x) = shadow_expand_skeleton_bounds(mesh, bmin, bmax)
    bmin = m
    bmax = x
  }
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
