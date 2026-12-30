// Submit-fence GPU resource retirement queue.
// Resources removed mid-frame stay alive until the next submission completes.

///|
pub fn retire_gpu_resource(
  engine : EngineContext,
  callback : () -> Unit,
) -> Unit {
  engine.retirements.push(callback)
}

///|
fn run_retirement_batch(batch : Array[() -> Unit]) -> Unit {
  for callback in batch {
    callback()
  }
}

///|
/// Schedules all pending retirements behind the next queue submission fence.
/// The queue stays alive on failure so `dispose_engine` can drain it
/// synchronously before destroying the device.
pub fn flush_gpu_retirements(engine : EngineContext) -> Unit {
  if engine.retirements.length() == 0 {
    return
  }
  let batch = engine.retirements.copy()
  engine.retirements.clear()
  let id = engine.next_retirement_id
  engine.next_retirement_id = id + 1
  engine.retiring.push((id, batch))
  engine.device
  .queue()
  .on_submitted_work_done(
    on_done=fn() {
      let mut batch_callbacks : Array[() -> Unit] = []
      let mut found = false
      let mut index = 0
      while index < engine.retiring.length() {
        if engine.retiring[index].0 == id {
          batch_callbacks = engine.retiring[index].1
          found = true
          let _ = engine.retiring.remove(index)
        } else {
          index += 1
        }
      }
      if found {
        run_retirement_batch(batch_callbacks)
      }
    },
    on_error=fn(_err) { () },
  )
}

///|
/// Synchronously drains every pending and still-in-flight retirement batch.
/// Used by `dispose_engine` before the device is destroyed.
pub fn drain_gpu_retirements(engine : EngineContext) -> Unit {
  let pending = engine.retirements.copy()
  engine.retirements.clear()
  run_retirement_batch(pending)
  let in_flight = engine.retiring.copy()
  engine.retiring.clear()
  for entry in in_flight {
    run_retirement_batch(entry.1)
  }
}
