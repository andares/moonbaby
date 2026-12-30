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
/// Claims and runs one in-flight batch by identity. Both its original fence
/// and an explicit retirement wait may attempt this; exactly one wins.
fn claim_retirement_batch(engine : EngineContext, id : Int32) -> Unit {
  let mut index = 0
  while index < engine.retiring.length() {
    if engine.retiring[index].0 == id {
      let batch = engine.retiring[index].1
      let _ = engine.retiring.remove(index)
      run_retirement_batch(batch)
      return
    } else {
      index += 1
    }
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
  .on_submitted_work_done(on_done=fn() { claim_retirement_batch(engine, id) }, on_error=fn(
    _err,
  ) {
    ()
  })
}

///|
/// Synchronously drains every pending and still-in-flight retirement batch.
/// Used by `dispose_engine` before the device is destroyed.
pub fn drain_gpu_retirements(engine : EngineContext) -> Unit {
  // Cleanup may enqueue another cleanup. Drain to a fixed point before the
  // caller destroys the device; late fence completions claim nothing by id.
  while engine.retirements.length() > 0 || engine.retiring.length() > 0 {
    let pending = engine.retirements.copy()
    engine.retirements.clear()
    run_retirement_batch(pending)
    let in_flight = engine.retiring.copy()
    engine.retiring.clear()
    for entry in in_flight {
      run_retirement_batch(entry.1)
    }
  }
}
