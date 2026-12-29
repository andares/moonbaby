// White-box tests for the private placeholder interpolation.

///|
test "interpolate leaves plain text untouched" {
  assert_eq(interpolate("plain text", []), "plain text")
  assert_eq(interpolate("", ["x"]), "")
}

///|
test "interpolate substitutes present and missing arguments" {
  assert_eq(interpolate("a={a0}", ["1"]), "a=1")
  assert_eq(interpolate("a={a0} b={a1}", ["1", "2"]), "a=1 b=2")
  assert_eq(interpolate("a={a0} b={a1}", ["1"]), "a=1 b=undefined")
  assert_eq(interpolate("{a0}{a0}", ["x"]), "xx")
  assert_eq(interpolate("{a7}", ["0", "1", "2", "3", "4", "5", "6", "7"]), "7")
  assert_eq(interpolate("{a0}", []), "undefined")
}

///|
test "interpolate keeps text that only looks like a placeholder" {
  assert_eq(interpolate("{", []), "{")
  assert_eq(interpolate("{a", []), "{a")
  assert_eq(interpolate("{a}", []), "{a}")
  assert_eq(interpolate("{b0}", []), "{b0}")
  assert_eq(interpolate("{a0", ["v"]), "{a0")
  assert_eq(interpolate("{a12}", ["v"]), "{a12}")
  assert_eq(interpolate("{a8}", ["v"]), "{a8}")
  assert_eq(interpolate("cost: $5 {x}", []), "cost: $5 {x}")
  assert_eq(interpolate("tail {a0", ["v"]), "tail {a0")
  assert_eq(interpolate("{a", ["v"]), "{a")
}
