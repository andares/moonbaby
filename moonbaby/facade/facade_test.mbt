// Black-box tests for the facade option parser and the public helpers.

///|
fn jnum(x : Double) -> @js.JsValue {
  @js.JsValue::from_double(x)
}

///|
fn jstr(s : String) -> @js.JsValue {
  @js.JsValue::from_string(s)
}

///|
fn jbool(b : Bool) -> @js.JsValue {
  @js.JsValue::from_bool(b)
}

///|
fn jarr(items : Array[@js.JsValue]) -> @js.JsValue {
  @js.JsValue::from_fixed_array(FixedArray::from_array(items))
}

///|
fn jobj(entries : Array[(String, @js.JsValue)]) -> @js.JsValue {
  let obj = @js.JsValue::object()
  for entry in entries {
    obj.set(entry.0, entry.1)
  }
  obj
}

///|
extern "js" fn test_fn_value() -> @js.JsValue = "() => (() => {})"

///|
fn option_error(f : () -> Unit raise @facade.FacadeError) -> String? {
  try {
    f()
    None
  } catch {
    @facade.FacadeError::InvalidOption(message) => Some(message)
  }
}

///|
test "parse_mount_options fills defaults for missing or nullish options" {
  let none = @facade.parse_mount_options(@js.JsValue::undefined())
  assert_true(none.model is None)
  assert_true(none.environment is None)
  assert_true(none.camera is None)
  assert_false(none.shadows)
  assert_true(none.background is None)
  assert_eq(none.primitives.length(), 0)
  assert_true(none.animation.autoplay)
  assert_true(none.animation.clip is None)
  assert_true(none.animation.looping is None)
  assert_true(none.tone_mapping is None)
  assert_true(none.on_pick is None)
  let null = @facade.parse_mount_options(@js.JsValue::null())
  assert_true(null.model is None)
}

///|
test "parse_mount_options reads every field of a full options object" {
  let options = jobj([
    ("model", jstr("/assets/boombox.glb")),
    ("environment", jstr("/assets/sky.hdr")),
    (
      "camera",
      jobj([
        ("alpha", jnum(1.2)),
        ("beta", jnum(1.1)),
        ("radius", jnum(3.0)),
        ("target", jarr([jnum(0.0), jnum(1.0), jnum(0.0)])),
      ]),
    ),
    ("shadows", jbool(true)),
    ("background", jstr("#336699")),
    (
      "primitives",
      jarr([
        jobj([
          ("kind", jstr("sphere")),
          ("segments", jnum(16.0)),
          ("diameter", jnum(2.0)),
          ("diameterX", jnum(1.0)),
          ("diameterY", jnum(2.0)),
          ("diameterZ", jnum(3.0)),
          ("position", jarr([jnum(1.0), jnum(2.0), jnum(3.0)])),
          ("rotation", jarr([jnum(0.0), jnum(0.0), jnum(0.0), jnum(1.0)])),
          ("scale", jarr([jnum(2.0), jnum(2.0), jnum(2.0)])),
          (
            "material",
            jobj([
              ("type", jstr("pbr")),
              ("baseColor", jstr("#ff8800")),
              ("metallic", jnum(0.25)),
              ("roughness", jnum(0.5)),
              ("emissive", jstr("#112233")),
              ("alpha", jnum(0.9)),
            ]),
          ),
        ]),
        jobj([
          ("kind", jstr("box")),
          ("size", jnum(1.0)),
          ("width", jnum(1.0)),
          ("height", jnum(2.0)),
          ("depth", jnum(3.0)),
        ]),
        jobj([
          ("kind", jstr("ground")),
          ("width", jnum(10.0)),
          ("height", jnum(12.0)),
          ("subdivisions", jnum(4.0)),
          ("minHeight", jnum(-1.0)),
          ("maxHeight", jnum(1.0)),
          ("uvScale", jarr([jnum(2.0), jnum(3.0)])),
        ]),
        jobj([
          ("kind", jstr("plane")),
          ("size", jnum(2.0)),
          ("width", jnum(3.0)),
          ("height", jnum(4.0)),
        ]),
        jobj([
          ("kind", jstr("torus")),
          ("diameter", jnum(2.0)),
          ("thickness", jnum(0.5)),
          ("tessellation", jnum(24.0)),
        ]),
        jobj([("kind", jstr("box"))]),
      ]),
    ),
    (
      "animation",
      jobj([
        ("autoplay", jbool(false)),
        ("clip", jstr("Walk")),
        ("loop", jbool(true)),
      ]),
    ),
    ("toneMapping", jobj([("exposure", jnum(0.8)), ("contrast", jnum(1.2))])),
    ("onPick", test_fn_value()),
  ])
  let parsed = @facade.parse_mount_options(options)
  assert_eq(parsed.model, Some("/assets/boombox.glb"))
  assert_eq(parsed.environment.unwrap().url, "/assets/sky.hdr")
  assert_true(parsed.environment.unwrap().kind is @facade.EnvironmentKind::Hdr)
  let camera = parsed.camera.unwrap()
  assert_eq(camera.alpha, Some(1.2))
  assert_eq(camera.beta, Some(1.1))
  assert_eq(camera.radius, Some(3.0))
  assert_eq(camera.target.unwrap().x, 0.0)
  assert_eq(camera.target.unwrap().y, 1.0)
  assert_eq(camera.target.unwrap().z, 0.0)
  assert_true(parsed.shadows)
  assert_eq(parsed.background.unwrap().r, 0.2)
  assert_eq(parsed.background.unwrap().g, 0.4)
  assert_eq(parsed.background.unwrap().b, 0.6)
  assert_eq(parsed.primitives.length(), 6)
  let sphere = parsed.primitives[0]
  match sphere.shape {
    @facade.PrimitiveShape::Sphere(opts) => {
      assert_eq(opts.segments, Some(16))
      assert_eq(opts.diameter, Some(2.0))
      assert_eq(opts.diameter_x, Some(1.0))
      assert_eq(opts.diameter_y, Some(2.0))
      assert_eq(opts.diameter_z, Some(3.0))
    }
    _ => assert_true(false)
  }
  assert_eq(sphere.position, Some((1.0, 2.0, 3.0)))
  assert_eq(sphere.rotation, Some((0.0, 0.0, 0.0, 1.0)))
  assert_eq(sphere.scale, Some((2.0, 2.0, 2.0)))
  let material = sphere.material.unwrap()
  assert_true(material.kind is @facade.MaterialType::Pbr)
  assert_eq(material.metallic, Some(0.25))
  assert_eq(material.roughness, Some(0.5))
  assert_eq(material.alpha, Some(0.9))
  assert_eq(material.base_color.unwrap().r, 1.0)
  assert_eq(material.emissive.unwrap().b, 0.2)
  match parsed.primitives[1].shape {
    @facade.PrimitiveShape::Box(opts) => {
      assert_eq(opts.size, Some(1.0))
      assert_eq(opts.width, Some(1.0))
      assert_eq(opts.height, Some(2.0))
      assert_eq(opts.depth, Some(3.0))
    }
    _ => assert_true(false)
  }
  match parsed.primitives[2].shape {
    @facade.PrimitiveShape::Ground(opts) => {
      assert_eq(opts.width, Some(10.0))
      assert_eq(opts.height, Some(12.0))
      assert_eq(opts.subdivisions, Some(4))
      assert_eq(opts.min_height, Some(-1.0))
      assert_eq(opts.max_height, Some(1.0))
      assert_eq(opts.uv_scale, Some((2.0, 3.0)))
    }
    _ => assert_true(false)
  }
  match parsed.primitives[3].shape {
    @facade.PrimitiveShape::Plane(opts) => {
      assert_eq(opts.size, Some(2.0))
      assert_eq(opts.width, Some(3.0))
      assert_eq(opts.height, Some(4.0))
    }
    _ => assert_true(false)
  }
  match parsed.primitives[4].shape {
    @facade.PrimitiveShape::Torus(opts) => {
      assert_eq(opts.diameter, Some(2.0))
      assert_eq(opts.thickness, Some(0.5))
      assert_eq(opts.tessellation, Some(24))
    }
    _ => assert_true(false)
  }
  // Minimal primitive: all optional fields absent.
  let minimal = parsed.primitives[5]
  match minimal.shape {
    @facade.PrimitiveShape::Box(opts) => {
      assert_true(opts.size is None)
      assert_true(opts.width is None)
    }
    _ => assert_true(false)
  }
  assert_true(minimal.position is None)
  assert_true(minimal.rotation is None)
  assert_true(minimal.scale is None)
  assert_true(minimal.material is None)
  assert_false(parsed.animation.autoplay)
  assert_eq(parsed.animation.clip, Some("Walk"))
  assert_eq(parsed.animation.looping, Some(true))
  assert_eq(parsed.tone_mapping.unwrap().exposure, Some(0.8))
  assert_eq(parsed.tone_mapping.unwrap().contrast, Some(1.2))
  assert_true(parsed.on_pick is Some(_))
}

///|
test "parse_mount_options detects the .env environment kind case-insensitively" {
  let env = @facade.parse_mount_options(
    jobj([("environment", jstr("/assets/studio.ENV"))]),
  )
  assert_true(env.environment.unwrap().kind is @facade.EnvironmentKind::EnvFile)
  let hdr = @facade.parse_mount_options(
    jobj([("environment", jstr("/assets/studio.hdr"))]),
  )
  assert_true(hdr.environment.unwrap().kind is @facade.EnvironmentKind::Hdr)
  let empty = option_error(fn() raise @facade.FacadeError {
    let _ = @facade.parse_mount_options(jobj([("environment", jstr(""))]))
  })
  assert_true(empty.unwrap().contains("must not be empty"))
}

///|
test "parse_mount_options reads minimal secondary objects with defaults" {
  let parsed = @facade.parse_mount_options(
    jobj([
      ("camera", jobj([])),
      ("animation", jobj([])),
      ("toneMapping", jobj([])),
    ]),
  )
  let camera = parsed.camera.unwrap()
  assert_true(camera.alpha is None)
  assert_true(camera.beta is None)
  assert_true(camera.radius is None)
  assert_true(camera.target is None)
  assert_true(parsed.animation.autoplay)
  assert_true(parsed.animation.clip is None)
  assert_true(parsed.animation.looping is None)
  assert_true(parsed.tone_mapping.unwrap().exposure is None)
  assert_true(parsed.tone_mapping.unwrap().contrast is None)
}

///|
test "parse_mount_options rejects malformed option values" {
  let not_object = option_error(fn() raise @facade.FacadeError {
    let _ = @facade.parse_mount_options(jnum(1.0))
  })
  assert_true(not_object.unwrap().contains("options must be an object"))
  let list = option_error(fn() raise @facade.FacadeError {
    let _ = @facade.parse_mount_options(jarr([]))
  })
  assert_true(list.unwrap().contains("options must be an object"))
  let bad_model = option_error(fn() raise @facade.FacadeError {
    let _ = @facade.parse_mount_options(jobj([("model", jnum(1.0))]))
  })
  assert_true(bad_model.unwrap().contains("model must be a string"))
  let bad_camera = option_error(fn() raise @facade.FacadeError {
    let _ = @facade.parse_mount_options(jobj([("camera", jstr("x"))]))
  })
  assert_true(bad_camera.unwrap().contains("camera must be an object"))
  let bad_camera_alpha = option_error(fn() raise @facade.FacadeError {
    let _ = @facade.parse_mount_options(
      jobj([("camera", jobj([("alpha", jstr("x"))]))]),
    )
  })
  assert_true(
    bad_camera_alpha.unwrap().contains("camera.alpha must be a finite number"),
  )
  let bad_shadows = option_error(fn() raise @facade.FacadeError {
    let _ = @facade.parse_mount_options(jobj([("shadows", jstr("yes"))]))
  })
  assert_true(bad_shadows.unwrap().contains("shadows must be a boolean"))
  let bad_background = option_error(fn() raise @facade.FacadeError {
    let _ = @facade.parse_mount_options(jobj([("background", jstr("red"))]))
  })
  assert_true(
    bad_background.unwrap().contains("background must be a hex color"),
  )
  let bad_primitives = option_error(fn() raise @facade.FacadeError {
    let _ = @facade.parse_mount_options(jobj([("primitives", jobj([]))]))
  })
  assert_true(bad_primitives.unwrap().contains("primitives must be an array"))
  let bad_primitive_item = option_error(fn() raise @facade.FacadeError {
    let _ = @facade.parse_mount_options(
      jobj([("primitives", jarr([jnum(1.0)]))]),
    )
  })
  assert_true(
    bad_primitive_item.unwrap().contains("primitives[0] must be an object"),
  )
  let missing_kind = option_error(fn() raise @facade.FacadeError {
    let _ = @facade.parse_mount_options(
      jobj([("primitives", jarr([jobj([])]))]),
    )
  })
  assert_true(missing_kind.unwrap().contains("primitives[0].kind is required"))
  let bad_kind = option_error(fn() raise @facade.FacadeError {
    let _ = @facade.parse_mount_options(
      jobj([("primitives", jarr([jobj([("kind", jstr("cone"))])]))]),
    )
  })
  assert_true(bad_kind.unwrap().contains("primitives[0].kind must be one of"))
  let bad_position = option_error(fn() raise @facade.FacadeError {
    let _ = @facade.parse_mount_options(
      jobj([
        (
          "primitives",
          jarr([jobj([("kind", jstr("box")), ("position", jarr([jnum(1.0)]))])]),
        ),
      ]),
    )
  })
  assert_true(
    bad_position
    .unwrap()
    .contains("primitives[0].position must be an array of 3 numbers"),
  )
  let bad_material = option_error(fn() raise @facade.FacadeError {
    let _ = @facade.parse_mount_options(
      jobj([
        (
          "primitives",
          jarr([jobj([("kind", jstr("box")), ("material", jstr("pbr"))])]),
        ),
      ]),
    )
  })
  assert_true(
    bad_material.unwrap().contains("primitives[0].material must be an object"),
  )
  let bad_animation = option_error(fn() raise @facade.FacadeError {
    let _ = @facade.parse_mount_options(jobj([("animation", jnum(1.0))]))
  })
  assert_true(bad_animation.unwrap().contains("animation must be an object"))
  let bad_tone = option_error(fn() raise @facade.FacadeError {
    let _ = @facade.parse_mount_options(jobj([("toneMapping", jnum(1.0))]))
  })
  assert_true(bad_tone.unwrap().contains("toneMapping must be an object"))
  let bad_on_pick = option_error(fn() raise @facade.FacadeError {
    let _ = @facade.parse_mount_options(jobj([("onPick", jnum(1.0))]))
  })
  assert_true(bad_on_pick.unwrap().contains("onPick must be a function"))
}

///|
test "parse_material_spec validates types and optional channels" {
  let standard = @facade.parse_material_spec(
    jobj([
      ("type", jstr("standard")),
      ("baseColor", jstr("#00ff00")),
      ("emissive", jstr("#102030")),
      ("alpha", jnum(0.5)),
    ]),
    "m",
  )
  assert_true(standard.kind is @facade.MaterialType::Standard)
  assert_eq(standard.base_color.unwrap().g, 1.0)
  assert_eq(standard.emissive.unwrap().r, 16.0 / 255.0)
  assert_eq(standard.alpha, Some(0.5))
  assert_true(standard.metallic is None)
  let minimal = @facade.parse_material_spec(jobj([("type", jstr("pbr"))]), "m")
  assert_true(minimal.kind is @facade.MaterialType::Pbr)
  assert_true(minimal.base_color is None)
  assert_true(minimal.emissive is None)
  let missing_type = option_error(fn() raise @facade.FacadeError {
    let _ = @facade.parse_material_spec(jobj([]), "m")
  })
  assert_true(missing_type.unwrap().contains("m.type is required"))
  let bad_type = option_error(fn() raise @facade.FacadeError {
    let _ = @facade.parse_material_spec(jobj([("type", jstr("lambert"))]), "m")
  })
  assert_true(bad_type.unwrap().contains("m.type must be \"pbr\""))
}

///|
test "parse_css_color accepts #rgb #rrggbb #rrggbbaa and rejects bad input" {
  let short = @facade.parse_css_color("#a0F", "c")
  assert_eq(short.r, 170.0 / 255.0)
  assert_eq(short.g, 0.0)
  assert_eq(short.b, 1.0)
  assert_eq(short.a, 1.0)
  let long = @facade.parse_css_color("#112233", "c")
  assert_eq(long.r, 17.0 / 255.0)
  assert_eq(long.g, 34.0 / 255.0)
  assert_eq(long.b, 51.0 / 255.0)
  assert_eq(long.a, 1.0)
  let alpha = @facade.parse_css_color("#11223380", "c")
  assert_eq(alpha.a, 128.0 / 255.0)
  let no_hash = option_error(fn() raise @facade.FacadeError {
    let _ = @facade.parse_css_color("112233", "c")
  })
  assert_true(no_hash.unwrap().contains("must be a hex color"))
  let bad_length = option_error(fn() raise @facade.FacadeError {
    let _ = @facade.parse_css_color("#1234", "c")
  })
  assert_true(bad_length.unwrap().contains("must be #rgb"))
  let bad_digit = option_error(fn() raise @facade.FacadeError {
    let _ = @facade.parse_css_color("#gggggg", "c")
  })
  assert_true(bad_digit.unwrap().contains("invalid hex digit"))
  let upper_ok = @facade.parse_css_color("#FFFFFF", "c")
  assert_eq(upper_ok.r, 1.0)
}

///|
test "parse_camera_spec reads optional fields and rejects bad shapes" {
  let spec = @facade.parse_camera_spec(jobj([("radius", jnum(4.0))]), "camera")
  assert_true(spec.alpha is None)
  assert_eq(spec.radius, Some(4.0))
  let bad_to = option_error(fn() raise @facade.FacadeError {
    let _ = @facade.parse_camera_spec(
      jobj([("target", jarr([jnum(1.0), jnum(2.0)]))]),
      "camera",
    )
  })
  assert_true(
    bad_to.unwrap().contains("camera.target must be an array of 3 numbers"),
  )
  let bad_int = option_error(fn() raise @facade.FacadeError {
    let _ = @facade.parse_mount_options(
      jobj([
        (
          "primitives",
          jarr([jobj([("kind", jstr("sphere")), ("segments", jnum(1.5))])]),
        ),
      ]),
    )
  })
  assert_true(bad_int.unwrap().contains("segments must be an integer"))
  let too_large = option_error(fn() raise @facade.FacadeError {
    let _ = @facade.parse_mount_options(
      jobj([
        (
          "primitives",
          jarr([
            jobj([("kind", jstr("sphere")), ("segments", jnum(2147483648.0))]),
          ]),
        ),
      ]),
    )
  })
  assert_true(too_large.unwrap().contains("must be a 32-bit integer"))
  let too_small = option_error(fn() raise @facade.FacadeError {
    let _ = @facade.parse_mount_options(
      jobj([
        (
          "primitives",
          jarr([
            jobj([
              ("kind", jstr("torus")),
              ("tessellation", jnum(-2147483649.0)),
            ]),
          ]),
        ),
      ]),
    )
  })
  assert_true(too_small.unwrap().contains("must be a 32-bit integer"))
  let bad_pair = option_error(fn() raise @facade.FacadeError {
    let _ = @facade.parse_mount_options(
      jobj([
        (
          "primitives",
          jarr([
            jobj([("kind", jstr("ground")), ("uvScale", jarr([jnum(1.0)]))]),
          ]),
        ),
      ]),
    )
  })
  assert_true(
    bad_pair.unwrap().contains("uvScale must be an array of 2 numbers"),
  )
  let bad_quat = option_error(fn() raise @facade.FacadeError {
    let _ = @facade.parse_mount_options(
      jobj([
        (
          "primitives",
          jarr([
            jobj([
              ("kind", jstr("box")),
              ("rotation", jarr([jnum(1.0), jnum(0.0), jnum(0.0)])),
            ]),
          ]),
        ),
      ]),
    )
  })
  assert_true(
    bad_quat.unwrap().contains("rotation must be an array of 4 numbers"),
  )
  let bad_scale = option_error(fn() raise @facade.FacadeError {
    let _ = @facade.parse_mount_options(
      jobj([
        (
          "primitives",
          jarr([jobj([("kind", jstr("box")), ("scale", jstr("big"))])]),
        ),
      ]),
    )
  })
  assert_true(bad_scale.unwrap().contains("scale must be an array"))
}

///|
test "parse_options_result wraps option errors as Err" {
  let ok = @facade.parse_options_result(@js.JsValue::undefined())
  assert_true(ok is Ok(_))
  let err = @facade.parse_options_result(jobj([("model", jnum(1.0))]))
  match err {
    Ok(_) => assert_true(false)
    Err(message) => assert_eq(message, "model must be a string")
  }
}
