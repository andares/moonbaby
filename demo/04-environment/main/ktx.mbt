// `ktx` mode: KTX1 fallback + real self-hosted KTX2 decoder paths.

///|
fn local_ktx2_urls() -> Map[String, Map[String, String]] {
  let dir = "/assets/ktx2-decoder"
  let wm : Map[String, Map[String, String]] = Map([])
  wm.set("Transcoder", Map([("WasmBaseUrl", dir)]))
  wm.set(
    "MSCTranscoder",
    Map([
      ("JSModuleURL", dir + "/msc_basis_transcoder.js"),
      ("WasmModuleURL", dir + "/msc_basis_transcoder.wasm"),
    ]),
  )
  wm.set("ZSTDDecoder", Map([("WasmModuleURL", dir + "/zstddec.wasm")]))
  let simple : Array[(String, String)] = [
    ("LiteTranscoder_UASTC_ASTC", "uastc_astc.wasm"),
    ("LiteTranscoder_UASTC_BC7", "uastc_bc7.wasm"),
    ("LiteTranscoder_UASTC_R8_UNORM", "uastc_r8_unorm.wasm"),
    ("LiteTranscoder_UASTC_RG8_UNORM", "uastc_rg8_unorm.wasm"),
    ("LiteTranscoder_UASTC_RGBA_SRGB", "uastc_rgba8_srgb_v2.wasm"),
    ("LiteTranscoder_UASTC_RGBA_UNORM", "uastc_rgba8_unorm_v2.wasm"),
  ]
  for pair in simple {
    wm.set(pair.0, Map([("WasmModuleURL", dir + "/" + pair.1)]))
  }
  wm
}

///|
fn run_ktx_finish(
  engine : @core.EngineContext,
  canvas : @js.JsValue,
  scene : @core.SceneContext,
  camera : @core.ArcRotateCamera,
  hud : @demo.Hud,
  tex_ktx1 : @texture.Texture2D,
  tex_fb : @texture.Texture2D,
  tex_k2 : @texture.Texture2D,
  tex_rgba : @texture.Texture2D,
  slot_tex : @texture.Texture2D,
  tr_default : String,
  tr_rgba : String,
  bc_info : String,
) -> Unit {
  let fmt_k2 = tex_k2.texture.format().to_string()
  let mips_k2 = tex_k2.texture.mip_level_count()
  let mips_rgba = tex_rgba.texture.mip_level_count()
  let fmt_rgba = tex_rgba.texture.format().to_string()
  // Real decoder negative + retry: PNG bytes fail KTX2 signature validation.
  @web.load_ktx2_texture_2d(
    engine,
    "/assets/environment/ktx1/color.png",
    on_done=fn(_) { hud.fail("PNG bytes decoded as valid KTX2") },
    on_error=fn(_) {
      @web.load_ktx2_texture_2d(
        engine,
        "/assets/environment/ktx2/color-uastc.ktx2",
        on_done=fn(_tex_retry) {
          let mats = [tex_ktx1, tex_k2, tex_rgba, tex_fb, slot_tex]
          let zs = [-4.4, -2.2, 0.0, 2.2, 4.4]
          for i in 0..<5 {
            let props = @material.create_standard_material()
            props.disable_lighting = true
            props.emissive_color = { r: 1.0, g: 1.0, b: 1.0, }
            props.diffuse_texture = Some(mats[i])
            let mesh = std_sphere(
              engine,
              "ktx-" + i.to_string(),
              (0.0, 2.4, zs[i]),
              props,
              diameter=1.7,
            )
            try! @core.add_to_scene(scene, mesh.as_entity())
          }
          hud.set(
            "info",
            "ktx1=" +
            tex_ktx1.texture.format().to_string() +
            ":" +
            tex_ktx1.texture.mip_level_count().to_string() +
            ",fb=" +
            tex_fb.texture.format().to_string() +
            ",ktx2=" +
            fmt_k2 +
            ":" +
            mips_k2.to_string() +
            ",tr=" +
            tr_default +
            ",rgba=" +
            fmt_rgba +
            ":" +
            mips_rgba.to_string() +
            ",trRgba=" +
            tr_rgba +
            ",bc7=" +
            bc_info +
            ",retry=ok",
          )
          hud.set("gpu", "decode_and_upload=ok")
          start_scene(
            engine,
            canvas,
            scene,
            camera,
            hud,
            "MOONBABY_DEMO04_KTX_OK",
            on_shot=fn(shot) {
              sample_fields(
                hud,
                shot,
                camera,
                (0.0, 2.4, 0.0),
                (0.0, 2.4, -2.2),
                (0.0, 2.4, 0.0),
                (0.0, 2.4, 2.2),
              )
              hud.set("gpu", "bright_px=" + shot.bright_pixels(90).to_string())
            },
          )
        },
        on_error=fn(e) { hud.fail("ktx2 retry: " + @core.decode_error(e)) },
      )
    },
  )
}

///|
fn start_ktx_mode(
  engine : @core.EngineContext,
  canvas : @js.JsValue,
  hud : @demo.Hud,
) -> Unit {
  // Self-hosted decoder + secondary WASM URLs MUST be set before first KTX2 load.
  @web.set_ktx2_decoder_url(
    "/assets/ktx2-decoder/babylon.ktx2Decoder.js",
    wasm_urls=local_ktx2_urls(),
  )
  let (scene, camera) = scene_base(engine, hud, 1.2, 14.5)
  scene.set_clear_color(@gpu.Color::new(0.06, 0.07, 0.1, a=1.0))
  let ktx1_base = "/assets/environment/ktx1/color.png"
  let ktx2_url = "/assets/environment/ktx2/color-uastc.ktx2"
  @web.load_ktx_texture_2d(
    engine,
    ktx1_base,
    ["-bc.ktx", "-etc2.ktx", "-astc.ktx"],
    on_done=fn(tex_ktx1) {
      @web.load_ktx_texture_2d(
        engine,
        ktx1_base,
        ["-nosuchfmt.ktx"],
        on_done=fn(tex_fb) {
          @web.load_ktx2_texture_2d(
            engine,
            ktx2_url,
            srgb=false,
            on_done=fn(tex_k2) {
              let tr_default = @web.last_ktx2_transcoder_info().0
              @web.load_ktx2_texture_2d_force_rgba(
                engine,
                ktx2_url,
                on_done=fn(tex_rgba) {
                  let info_rgba = @web.last_ktx2_transcoder_info()
                  if tex_rgba.texture.format() != @gpu.TextureFormat::Rgba8Unorm {
                    hud.fail("forceRGBA produced non-RGBA8 GPU format")
                    return
                  }
                  let tr_rgba = info_rgba.0
                  if engine.device
                    .features()
                    .has(@gpu.FEATURE_TEXTURE_COMPRESSION_BC) {
                    @web.load_ktx2_texture_2d_with_caps(
                      engine,
                      ktx2_url,
                      {
                        astc: false,
                        bptc: true,
                        s3tc: true,
                        pvrtc: false,
                        etc2: false,
                        etc1: false,
                      },
                      on_done=fn(tex_bc7) {
                        let bc_info = tex_bc7.texture.format().to_string() +
                          ":" +
                          tex_bc7.texture.mip_level_count().to_string()
                        run_ktx_finish(
                          engine, canvas, scene, camera, hud, tex_ktx1, tex_fb, tex_k2,
                          tex_rgba, tex_bc7, tr_default, tr_rgba, bc_info,
                        )
                      },
                      on_error=fn(e) {
                        hud.fail("ktx2 bc7: " + @core.decode_error(e))
                      },
                    )
                  } else {
                    run_ktx_finish(
                      engine, canvas, scene, camera, hud, tex_ktx1, tex_fb, tex_k2,
                      tex_rgba, tex_rgba, tr_default, tr_rgba, "skipped",
                    )
                  }
                },
                on_error=fn(e) {
                  hud.fail("forceRGBA: " + @core.decode_error(e))
                },
              )
            },
            on_error=fn(e) {
              hud.fail("ktx2 default: " + @core.decode_error(e))
            },
          )
        },
        on_error=fn(e) { hud.fail("ktx1 fallback: " + @core.decode_error(e)) },
      )
    },
    on_error=fn(e) { hud.fail("ktx1: " + @core.decode_error(e)) },
  )
}
