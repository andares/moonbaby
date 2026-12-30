// Core lifecycle entry points (S7).

///|
/// Removes a mesh from a render task and releases its task-owned resources.
pub fn remove_mesh_from_task(
  task : RenderTask,
  mesh : Mesh,
) -> Unit raise MoonbabyError {
  if task.disposed {
    raise MoonbabyError::gpu(
      @gpu.GpuError::new(
        @gpu.GpuErrorKind::Validation,
        "RenderTask has been disposed.",
      ),
    )
  }
  task.exclude_mesh(mesh)
}

///|
/// Removes meshes and their task-owned resources in one pass.
pub fn remove_meshes_from_task(
  task : RenderTask,
  meshes : Array[Mesh],
) -> Unit raise MoonbabyError {
  if task.disposed {
    raise MoonbabyError::gpu(
      @gpu.GpuError::new(
        @gpu.GpuErrorKind::Validation,
        "RenderTask has been disposed.",
      ),
    )
  }
  for mesh in meshes {
    task.exclude_mesh(mesh)
  }
}

///|
/// Resolves once every GPU command submitted before this call has completed.
/// This does not wait for deferred resource releases.
pub fn wait_for_gpu_idle(
  engine : EngineContext,
  on_done~ : () -> Unit,
  on_error~ : (MoonbabyError) -> Unit,
) -> Unit {
  engine.device
  .queue()
  .on_submitted_work_done(on_done=fn() { on_done() }, on_error=fn(err) {
    on_error(MoonbabyError::gpu(err))
  })
}

///|
/// Waits for submitted GPU work and all outstanding resource-retirement
/// callbacks, including releases queued by another callback.
fn wait_retirements_loop(
  engine : EngineContext,
  on_done : () -> Unit,
  on_error : (MoonbabyError) -> Unit,
) -> Unit {
  flush_gpu_retirements(engine)
  if engine.retirements.length() == 0 && engine.retiring.length() == 0 {
    on_done()
    return
  }
  // These batches were submitted before this fence. A later successful fence
  // can therefore claim them even if their original fence previously failed.
  let ids : Array[Int32] = []
  for entry in engine.retiring {
    ids.push(entry.0)
  }
  engine.device
  .queue()
  .on_submitted_work_done(
    on_done=fn() {
      for id in ids {
        claim_retirement_batch(engine, id)
      }
      wait_retirements_loop(engine, on_done, on_error)
    },
    on_error=fn(err) { on_error(MoonbabyError::gpu(err)) },
  )
}

///|
/// Wait for submitted GPU work and all outstanding resource-retirement
/// callbacks. Stop producers and dispose scene/task consumers before awaiting.
pub fn wait_for_gpu_resource_retirements(
  engine : EngineContext,
  on_done~ : () -> Unit,
  on_error~ : (MoonbabyError) -> Unit,
) -> Unit {
  schedule_engine_microtask(engine, fn() {
    wait_retirements_loop(engine, on_done, on_error)
  })
}
