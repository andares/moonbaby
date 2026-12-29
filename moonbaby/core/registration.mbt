// Internal completion fan-out for asynchronous scene / frame-graph
// registration. Callers that arrive while preload is pending join the same
// build instead of starting a second registration.

///|
priv struct RegistrationWaiter {
  on_done : () -> Unit
  on_error : (MoonbabyError) -> Unit
}

///|
fn complete_registration_waiters(
  waiters : Array[RegistrationWaiter],
  error : MoonbabyError?,
) -> Unit {
  for waiter in waiters {
    match error {
      Some(err) => (waiter.on_error)(err)
      None => (waiter.on_done)()
    }
  }
}
