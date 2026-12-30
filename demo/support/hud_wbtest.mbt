// Unit tests for the pure helpers in the shared demo support package.

///|
test "fnv1a hashes, pads to eight hex digits and respects prefix length" {
  assert_eq(fnv1a_hex(b""), "811c9dc5")
  assert_eq(fnv1a_hex(b"a"), "e40c292c")
  assert_eq(fnv1a_hex_prefix(b"abcd", 2), fnv1a_hex(b"ab"))
  assert_eq(fnv1a_hex_prefix(b"ab", 99), fnv1a_hex(b"ab"))
}

///|
test "pixel_at formats r,g,b,a and clamps out-of-range coordinates" {
  let data : Bytes = b"\x01\x02\x03\xff\x0a\x14\x1e\xc8"
  assert_eq(pixel_at(data, 2, 1, 0, 0), "1,2,3,255")
  assert_eq(pixel_at(data, 2, 1, 1, 0), "10,20,30,200")
  assert_eq(pixel_at(data, 2, 1, -5, 7), "1,2,3,255")
  assert_eq(pixel_at(data, 2, 1, 99, -1), "10,20,30,200")
}

///|
test "project_point maps the camera target to the frame centre" {
  let camera = @core.create_arc_rotate_camera(0.7, 1.2, 8.0, {
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  let (x, y) = project_point(camera, 800, 600, 0.0, 0.0, 0.0)
  assert_true(x >= 398 && x <= 402)
  assert_true(y >= 298 && y <= 302)
}

///|
test "shot helpers read pixels, hashes and bright pixel count" {
  let data : Bytes = b"\x01\x02\x03\xff\x0a\x14\x1e\xc8"
  let shot = Shot::{ data, width: 2, height: 1, }
  assert_eq(shot.pixel(1, 0), "10,20,30,200")
  assert_eq(shot.hash(), fnv1a_hex(data))
  assert_eq(shot.prefix_hash(4), fnv1a_hex_prefix(data, 4))
  assert_eq(shot.bright_pixels(50), 1)
  assert_eq(shot.bright_pixels(0), 2)
  let camera = @core.create_arc_rotate_camera(0.7, 1.2, 8.0, {
    x: 0.0,
    y: 0.0,
    z: 0.0,
  })
  assert_true(shot.projected(camera, 0.0, 0.0, 0.0) != "")
}
