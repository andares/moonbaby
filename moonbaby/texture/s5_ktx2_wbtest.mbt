// White-box branch tests for KTX2/texture helpers.

///|
test "uncompressed_info and slice helpers cover all arms" {
  assert_true(uncompressed_info(0x8058) is Some(_))
  assert_true(uncompressed_info(0x8229) is Some(_))
  assert_true(uncompressed_info(0x822b) is Some(_))
  assert_true(uncompressed_info(1) is None)
  let src = b"\x01\x02\x03\x04"
  assert_eq(slice_bytes(src, 1, 2), b"\x02\x03")
}
