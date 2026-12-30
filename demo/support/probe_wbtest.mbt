// Whitebox coverage for the pure screenshot-probe scheduling predicate.

///|
test "in-flight readback blocks every mode without changing state" {
  assert_eq(should_capture(true, true, 0, false, 10), (false, true, 0))
  assert_eq(should_capture(true, false, 5, true, 10), (false, false, 5))
}

///|
test "probe mode captures whenever idle and leaves settle state unchanged" {
  assert_eq(should_capture(false, true, 0, true, 10), (true, false, 0))
  assert_eq(should_capture(false, false, 7, true, 10), (true, false, 7))
}

///|
test "normal mode captures first frame and after the full settle window" {
  let first = should_capture(false, true, 10, false, 10)
  assert_eq(first, (true, false, 10))
  assert_eq(should_capture(false, false, 10, false, 10), (false, false, 10))
  assert_eq(should_capture(false, true, 0, false, 10), (false, true, 1))
  // Frame 9 is the last waiting frame; the following frame captures.
  assert_eq(should_capture(false, true, 9, false, 10), (false, true, 10))
  assert_eq(should_capture(false, true, 11, false, 10), (true, false, 11))
}

///|
test "zero settle frames and clean idle are total" {
  assert_eq(should_capture(false, true, 0, false, 0), (true, false, 0))
  assert_eq(should_capture(false, false, 0, false, 0), (false, false, 0))
}
