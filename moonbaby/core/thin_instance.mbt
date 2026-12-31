// Thin instances: CPU data, GPU buffer sync and indirect draw arguments.

///|
pub(all) struct ThinInstanceData {
  mut matrices : FixedArray[Double]
  mut count : Int32
  mut capacity : Int32
  mut version : Int32
  mut gpu_buffer : @gpu.Buffer?
  mut gpu_version : Int32
  mut dirty_min : Int32
  mut dirty_max : Int32
  mut colors : FixedArray[Double]?
  mut color_version : Int32
  mut dirty_color_min : Int32
  mut dirty_color_max : Int32
  mut color_gpu_buffer : @gpu.Buffer?
  mut color_gpu_version : Int32
  mut draw_args_buffer : @gpu.Buffer?
  mut draw_args_data : FixedArray[Int32]?
  mut draw_args_instance_count : Int32?
}

///|
fn new_thin_instance_data(
  matrices : FixedArray[Double],
  count : Int32,
  capacity : Int32,
) -> ThinInstanceData {
  {
    matrices,
    count,
    capacity,
    version: 1,
    gpu_buffer: None,
    gpu_version: 0,
    dirty_min: 0,
    dirty_max: count,
    colors: None,
    color_version: 0,
    dirty_color_min: 0,
    dirty_color_max: 0,
    color_gpu_buffer: None,
    color_gpu_version: 0,
    draw_args_buffer: None,
    draw_args_data: None,
    draw_args_instance_count: None,
  }
}

///|
fn thin_range_error(msg : String) -> MoonbabyError {
  MoonbabyError::gpu(@gpu.GpuError::new(@gpu.GpuErrorKind::Validation, msg))
}

///|
fn copy_mat4_into(
  dst : FixedArray[Double],
  index : Int32,
  matrix : @math.Mat4,
) -> Unit {
  let base = index * 16
  for i in 0..<16 {
    dst[base + i] = matrix[i]
  }
}

///|
pub fn set_thin_instances(
  mesh : Mesh,
  matrices : FixedArray[Double],
  count : Int32,
) -> Unit raise MoonbabyError {
  ensure_skeleton_thin_supported(mesh)
  match mesh.thin_instances {
    Some(ti) => {
      ti.matrices = matrices
      ti.count = count
      ti.capacity = count
      ti.version = ti.version + 1
      ti.dirty_min = 0
      ti.dirty_max = count
    }
    None =>
      mesh.thin_instances = Some(new_thin_instance_data(matrices, count, count))
  }
}

///|
pub fn set_thin_instance_count(mesh : Mesh, count : Int32) -> Unit {
  match mesh.thin_instances {
    None => ()
    Some(ti) => {
      ti.count = count
      ti.version = ti.version + 1
      ti.dirty_min = 0
      ti.dirty_max = count
    }
  }
}

///|
pub fn set_thin_instance_draw_count(
  mesh : Mesh,
  count : Int32,
) -> Unit raise MoonbabyError {
  let ti = match mesh.thin_instances {
    Some(t) => t
    None => return
  }
  if count < 0 || count > ti.capacity {
    raise thin_range_error(
      "Thin instance draw count " +
      count.to_string() +
      " must be an integer between 0 and capacity " +
      ti.capacity.to_string(),
    )
  }
  if ti.count == count {
    return
  }
  let synced = match ti.gpu_buffer {
    Some(_) => ti.gpu_version == ti.version
    None => false
  }
  let color_synced = match ti.colors {
    Some(_) =>
      match ti.color_gpu_buffer {
        Some(_) => ti.color_gpu_version == ti.color_version
        None => false
      }
    None => true
  }
  if !synced || !color_synced {
    raise thin_range_error(
      "setThinInstanceDrawCount requires a fully synchronized fixed-capacity pool",
    )
  }
  ti.count = count
  ti.version = ti.version + 1
  ti.gpu_version = ti.version
}

///|
pub fn enable_thin_instance_dynamic_draw_count(
  mesh : Mesh,
) -> Unit raise MoonbabyError {
  match mesh.thin_instances {
    None =>
      raise thin_range_error(
        "enableThinInstanceDynamicDrawCount requires mesh.thinInstances",
      )
    Some(ti) =>
      if ti.draw_args_buffer is None {
        ti.draw_args_instance_count = Some(-1)
      }
  }
}

///|
pub fn add_thin_instance(
  mesh : Mesh,
  matrix : @math.Mat4,
) -> Int32 raise MoonbabyError {
  ensure_skeleton_thin_supported(mesh)
  match mesh.thin_instances {
    None => {
      let capacity = 16
      let matrices = FixedArray::make(capacity * 16, 0.0)
      copy_mat4_into(matrices, 0, matrix)
      let ti = new_thin_instance_data(matrices, 1, capacity)
      mesh.thin_instances = Some(ti)
      0
    }
    Some(ti) => {
      let index = ti.count
      if index >= ti.capacity {
        let new_cap = ti.capacity * 2
        let new_data = FixedArray::make(new_cap * 16, 0.0)
        for i in 0..<(ti.capacity * 16) {
          new_data[i] = ti.matrices[i]
        }
        ti.matrices = new_data
        ti.capacity = new_cap
      }
      copy_mat4_into(ti.matrices, index, matrix)
      ti.count = ti.count + 1
      ti.version = ti.version + 1
      ti.dirty_min = 0
      ti.dirty_max = ti.count
      index
    }
  }
}

///|
pub fn set_thin_instance_matrix(
  mesh : Mesh,
  index : Int32,
  matrix : @math.Mat4,
) -> Unit {
  match mesh.thin_instances {
    None => ()
    Some(ti) => {
      copy_mat4_into(ti.matrices, index, matrix)
      ti.version = ti.version + 1
      ti.dirty_min = if ti.dirty_min < index { ti.dirty_min } else { index }
      ti.dirty_max = if ti.dirty_max > index + 1 {
        ti.dirty_max
      } else {
        index + 1
      }
    }
  }
}

///|
pub fn remove_thin_instance(mesh : Mesh, index : Int32) -> Unit {
  match mesh.thin_instances {
    None => ()
    Some(ti) => {
      let last = ti.count - 1
      if index != last {
        let from = last * 16
        let to = index * 16
        for i in 0..<16 {
          ti.matrices[to + i] = ti.matrices[from + i]
        }
      }
      ti.count = ti.count - 1
      ti.version = ti.version + 1
      ti.dirty_min = 0
      ti.dirty_max = ti.count
    }
  }
}

///|
pub fn flush_thin_instances(mesh : Mesh) -> Unit {
  match mesh.thin_instances {
    None => ()
    Some(ti) => {
      ti.version = ti.version + 1
      ti.dirty_min = 0
      ti.dirty_max = ti.count
    }
  }
}

///|
pub fn set_thin_instance_colors(
  mesh : Mesh,
  colors : FixedArray[Double],
) -> Unit {
  match mesh.thin_instances {
    None => ()
    Some(ti) => {
      ti.colors = Some(colors)
      ti.version = ti.version + 1
      ti.color_version = ti.color_version + 1
      ti.dirty_color_min = 0
      ti.dirty_color_max = ti.count
    }
  }
}

///|
pub fn set_thin_instance_color(
  mesh : Mesh,
  index : Int32,
  r : Double,
  g : Double,
  b : Double,
  a : Double,
) -> Unit {
  match mesh.thin_instances {
    None => ()
    Some(ti) =>
      match ti.colors {
        None => ()
        Some(colors) => {
          let o = index * 4
          colors[o] = r
          colors[o + 1] = g
          colors[o + 2] = b
          colors[o + 3] = a
          ti.version = ti.version + 1
          ti.color_version = ti.color_version + 1
          ti.dirty_color_min = if ti.dirty_color_min < index {
            ti.dirty_color_min
          } else {
            index
          }
          ti.dirty_color_max = if ti.dirty_color_max > index + 1 {
            ti.dirty_color_max
          } else {
            index + 1
          }
        }
      }
  }
}

///|
pub fn enable_thin_instance_world_bounds(
  mesh : Mesh,
) -> Unit raise MoonbabyError {
  match mesh.thin_instances {
    None =>
      raise thin_range_error(
        "enableThinInstanceWorldBounds requires mesh.thinInstances",
      )
    Some(_) => mesh.expand_thin_world_bounds = true
  }
}

///|
fn retire_or_destroy(engine : EngineContext, buffer : @gpu.Buffer) -> Unit {
  retire_gpu_resource(engine, fn() { buffer.destroy() })
}

///|
fn sync_thin_instance_gpu_data(
  engine : EngineContext,
  ti : ThinInstanceData,
  has_color : Bool,
) -> Unit {
  let device = engine.device
  let queue = device.queue()
  let mut recreated = false
  if ti.version != ti.gpu_version {
    let byte_size = ti.count * 64
    let mut buffer_recreated = false
    let old_buffer = match ti.gpu_buffer {
      Some(buf) =>
        if buf.size() < byte_size.to_int64() {
          retire_or_destroy(engine, buf)
          true
        } else {
          false
        }
      None => true
    }
    if old_buffer {
      ti.gpu_buffer = Some(
        device.create_buffer(
          @gpu.BufferDescriptor::new(
            max_int64(ti.capacity.to_int64() * 64L, 4L),
            @gpu.BUFFER_USAGE_VERTEX |
            @gpu.BUFFER_USAGE_COPY_DST |
            @gpu.BUFFER_USAGE_STORAGE,
            label="thin-instance-matrices",
          ),
        ),
      )
      buffer_recreated = true
      recreated = true
    }
    let dirty_min = if buffer_recreated { 0 } else { ti.dirty_min }
    let dirty_max = if buffer_recreated {
      ti.count
    } else {
      min_i32(ti.dirty_max, ti.count)
    }
    if dirty_max > dirty_min {
      let start = dirty_min * 16
      let len = (dirty_max - dirty_min) * 16
      let slice = FixedArray::makei(len, fn(i) { ti.matrices[start + i] })
      queue.write_buffer(
        ti.gpu_buffer.unwrap(),
        (dirty_min * 64).to_int64(),
        f32_bytes(slice),
      )
    }
    ti.dirty_min = ti.count
    ti.dirty_max = 0
    ti.gpu_version = ti.version
  }
  if has_color {
    match ti.colors {
      Some(colors) =>
        if ti.color_version != ti.color_gpu_version ||
          ti.color_gpu_buffer is None {
          let byte_size = ti.count * 16
          let mut color_recreated = false
          let needs_new = match ti.color_gpu_buffer {
            Some(buf) => buf.size() < byte_size.to_int64()
            None => true
          }
          if needs_new {
            match ti.color_gpu_buffer {
              Some(old) => retire_or_destroy(engine, old)
              None => ()
            }
            ti.color_gpu_buffer = Some(
              device.create_buffer(
                @gpu.BufferDescriptor::new(
                  max_int64(ti.capacity.to_int64() * 16L, 4L),
                  @gpu.BUFFER_USAGE_VERTEX | @gpu.BUFFER_USAGE_COPY_DST,
                  label="thin-instance-colors",
                ),
              ),
            )
            color_recreated = true
            recreated = true
          }
          let c_min = if color_recreated { 0 } else { ti.dirty_color_min }
          let c_max = if color_recreated {
            ti.count
          } else {
            min_i32(ti.dirty_color_max, ti.count)
          }
          if c_max > c_min {
            let start = c_min * 4
            let len = (c_max - c_min) * 4
            let slice = FixedArray::makei(len, fn(i) { colors[start + i] })
            queue.write_buffer(
              ti.color_gpu_buffer.unwrap(),
              (c_min * 16).to_int64(),
              f32_bytes(slice),
            )
          }
          ti.dirty_color_min = ti.count
          ti.dirty_color_max = 0
          ti.color_gpu_version = ti.color_version
        }
      None => ()
    }
  }
  let _ = recreated
}

///|
fn sync_thin_instance_draw_args(
  engine : EngineContext,
  ti : ThinInstanceData,
  mesh : Mesh,
) -> @gpu.Buffer {
  let device = engine.device
  let queue = device.queue()
  let current = match ti.draw_args_buffer {
    Some(_) => true
    None => false
  }
  if !current {
    ti.draw_args_buffer = Some(
      device.create_buffer(
        @gpu.BufferDescriptor::new(
          20L,
          @gpu.BUFFER_USAGE_INDIRECT | @gpu.BUFFER_USAGE_COPY_DST,
          label="thin-instance-args",
        ),
      ),
    )
    ti.draw_args_data = Some(FixedArray::make(5, 0))
  }
  let args = ti.draw_args_data.unwrap()
  let index_count = mesh.gpu.index_count
  if args[0] != index_count ||
    args[1] != ti.count ||
    args[2] != 0 ||
    args[3] != 0 ||
    args[4] != 0 {
    args[0] = index_count
    args[1] = ti.count
    args[2] = 0
    args[3] = 0
    args[4] = 0
    queue.write_buffer(ti.draw_args_buffer.unwrap(), 0L, u32_bytes(args))
  }
  ti.draw_args_instance_count = Some(ti.count)
  ti.draw_args_buffer.unwrap()
}

///|
fn max_int64(a : Int64, b : Int64) -> Int64 {
  if a > b {
    a
  } else {
    b
  }
}

///|
fn min_i32(a : Int32, b : Int32) -> Int32 {
  if a < b {
    a
  } else {
    b
  }
}

///|
fn sync_thin_instance_for_draw(
  engine : EngineContext,
  ti : ThinInstanceData,
  has_color : Bool,
  mesh : Mesh,
) -> @gpu.Buffer? {
  sync_thin_instance_gpu_data(engine, ti, has_color)
  match ti.draw_args_buffer {
    Some(_) => Some(sync_thin_instance_draw_args(engine, ti, mesh))
    None =>
      match ti.draw_args_instance_count {
        Some(v) =>
          if v == ti.count {
            None
          } else {
            Some(sync_thin_instance_draw_args(engine, ti, mesh))
          }
        None => {
          ti.draw_args_instance_count = Some(ti.count)
          None
        }
      }
  }
}

///|
/// Releases thin-instance-owned GPU buffers; called by `Mesh::release_gpu`.
fn ThinInstanceData::release_gpu(
  self : ThinInstanceData,
  engine : EngineContext,
) -> Unit {
  let buffers : Array[@gpu.Buffer] = []
  match self.gpu_buffer {
    Some(b) => buffers.push(b)
    None => ()
  }
  match self.color_gpu_buffer {
    Some(b) => buffers.push(b)
    None => ()
  }
  match self.draw_args_buffer {
    Some(b) => buffers.push(b)
    None => ()
  }
  if buffers.length() > 0 {
    retire_gpu_resource(engine, fn() {
      for b in buffers {
        b.destroy()
      }
    })
  }
}

///|
/// Expands `min`/`max` with one mesh's world bounds, honoring enabled thin
/// instance world bounds.
fn expand_mesh_world_bounds(
  mesh : Mesh,
  min : @math.Vec3Tuple,
  max : @math.Vec3Tuple,
) -> (@math.Vec3Tuple, @math.Vec3Tuple)? {
  let bound_min = match mesh.bound_min {
    Some(v) => v
    None => return None
  }
  let bound_max = match mesh.bound_max {
    Some(v) => v
    None => return None
  }
  let world = mesh.world_matrix()
  let center = [
    (bound_min.0 + bound_max.0) * 0.5,
    (bound_min.1 + bound_max.1) * 0.5,
    (bound_min.2 + bound_max.2) * 0.5,
  ]
  let extent = [
    (bound_max.0 - bound_min.0) * 0.5,
    (bound_max.1 - bound_min.1) * 0.5,
    (bound_max.2 - bound_min.2) * 0.5,
  ]
  let mut out_min = min
  let mut out_max = max
  let apply_matrix = fn(matrix : @math.Mat4) {
    for row in 0..<3 {
      let mut transformed_center = matrix[12 + row]
      let mut transformed_radius = 0.0
      for column in 0..<3 {
        let coefficient = matrix[column * 4 + row]
        transformed_center = transformed_center + coefficient * center[column]
        transformed_radius = transformed_radius +
          coefficient.abs() * extent[column]
      }
      let low = transformed_center - transformed_radius
      let high = transformed_center + transformed_radius
      if row == 0 {
        if low < out_min.0 {
          out_min = (low, out_min.1, out_min.2)
        }
        if high > out_max.0 {
          out_max = (high, out_max.1, out_max.2)
        }
      } else if row == 1 {
        if low < out_min.1 {
          out_min = (out_min.0, low, out_min.2)
        }
        if high > out_max.1 {
          out_max = (out_max.0, high, out_max.2)
        }
      } else {
        if low < out_min.2 {
          out_min = (out_min.0, out_min.1, low)
        }
        if high > out_max.2 {
          out_max = (out_max.0, out_max.1, high)
        }
      }
    }
  }
  match mesh.thin_instances {
    Some(ti) =>
      if mesh.expand_thin_world_bounds {
        let count = min_i32(ti.count, ti.matrices.length() / 16)
        for index in 0..<count {
          let base = index * 16
          let mut linear_size = 0.0
          for row in 0..<3 {
            for column in 0..<3 {
              linear_size = linear_size +
                ti.matrices[base + column * 4 + row].abs()
            }
          }
          if linear_size >= 1.0e-9 {
            let instance = @math.create_identity_mat4()
            for i in 0..<16 {
              instance[i] = ti.matrices[base + i]
            }
            let combined = @math.multiply_mat4(world, instance)
            apply_matrix(combined)
          }
        }
      } else {
        apply_matrix(world)
      }
    None => apply_matrix(world)
  }
  Some((out_min, out_max))
}

///|
/// Ensures the thin-instance matrix GPU buffer is synchronized and returns it
/// (used by the pure GPU picker). Returns None when the mesh has no thin data.
pub fn ensure_thin_instance_gpu(mesh : Mesh) -> @gpu.Buffer? {
  match mesh.thin_instances {
    Some(ti) => {
      let has_color = match ti.colors {
        Some(_) => true
        None => false
      }
      let _ = sync_thin_instance_for_draw(
        mesh.geometry_engine,
        ti,
        has_color,
        mesh,
      )
      ti.gpu_buffer
    }
    None => None
  }
}
