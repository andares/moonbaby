// Black-box tests for the error type and the ported upstream message table.

///|
test "decode_error renders constant upstream messages" {
  assert_eq(
    @core.decode_error(@core.MoonbabyError::lite(0)),
    "Animation group has an invalid channel",
  )
  assert_eq(
    @core.decode_error(@core.MoonbabyError::lite(1)),
    "USD animation groups do not expose editable keyframe samplers",
  )
  assert_eq(
    @core.decode_error(@core.MoonbabyError::lite(13)),
    "Animation key components must be finite Float32 values",
  )
}

///|
test "decode_error interpolates upstream arguments" {
  assert_eq(
    @core.decode_error(@core.MoonbabyError::lite(12, args=["4"])),
    "Animation key requires 4 components",
  )
  assert_eq(
    @core.decode_error(@core.MoonbabyError::lite(16, args=["walk"])),
    "AnimationGroup \"walk\" is already attached to another AnimationManager",
  )
  assert_eq(
    @core.decode_error(@core.MoonbabyError::lite(31, args=["position", "3"])),
    "Animation key for \"position\" expected 3 values",
  )
  assert_eq(
    @core.decode_error(
      @core.MoonbabyError::lite(45, args=["404", "/a.glb", "not found"]),
    ),
    "HTTP 404 loading '/a.glb': not found",
  )
}

///|
test "decode_error renders a missing argument like upstream JavaScript" {
  assert_eq(
    @core.decode_error(@core.MoonbabyError::lite(12)),
    "Animation key requires undefined components",
  )
  assert_eq(
    @core.decode_error(@core.MoonbabyError::lite(45, args=["404"])),
    "HTTP 404 loading 'undefined': undefined",
  )
}

///|
test "decode_error falls back to the upstream code form" {
  assert_eq(@core.decode_error(@core.MoonbabyError::lite(1532)), "Error #1532")
  assert_eq(@core.decode_error(@core.MoonbabyError::lite(-1)), "Error #-1")
  assert_eq(
    @core.decode_error(@core.MoonbabyError::lite(999999)),
    "Error #999999",
  )
}

///|
test "decode_error covers the last table entry" {
  assert_eq(
    @core.decode_error(@core.MoonbabyError::lite(1531)),
    "captureEngineGpuErrors: the callback must be synchronous; GPU work issued after it returns cannot be captured.",
  )
}

///|
test "MoonbabyError::lite defaults to no arguments" {
  match @core.MoonbabyError::lite(7) {
    @core.MoonbabyError::LiteError(code, args) => {
      assert_eq(code, 7)
      assert_eq(args.length(), 0)
    }
    @core.MoonbabyError::Gpu(_) => assert_true(false)
  }
  match @core.MoonbabyError::lite(7, args=["a", "b"]) {
    @core.MoonbabyError::LiteError(code, args) => {
      assert_eq(code, 7)
      assert_eq(args.length(), 2)
      assert_eq(args[1], "b")
    }
    @core.MoonbabyError::Gpu(_) => assert_true(false)
  }
  let gpu_error = @gpu.GpuError::new(@gpu.GpuErrorKind::Validation, "boom")
  assert_eq(
    @core.decode_error(@core.MoonbabyError::gpu(gpu_error)),
    gpu_error.to_string(),
  )
}
