// KTX2 / Basis Universal decoder boundary for `moonbaby/web`:
// - `set_ktx2_decoder_url` (`setKtx2DecoderUrl`): script URL + per-transcoder
//   JS/WASM URL overrides, set before first KTX2 load.
// - Lazy main-thread decoder loading with cached success, cleared cache on
//   failure (so retries work), main-thread MSC flags, 3-attempt 100ms/200ms
//   `LoadWASM` retry wrapper and nested URL overrides.
// - Decoded data extraction (`validateDecoded` equivalent) into pure
//   `texture.Ktx2DecodedData`, followed by `texture.upload_ktx2_decoded`.
// Ported from @babylonjs/lite@1.48.0 `src/texture/ktx2-loader.ts`.

///|
let ktx2_decoder_url_cfg : Ref[String] = {
  val: "https://cdn.babylonjs.com/v9.32.1/babylon.ktx2Decoder.js",
}

///|
let ktx2_wasm_urls_cfg : Ref[@js.JsValue?] = { val: None, }

///|
let ktx2_decoder_instance : Ref[@js.JsValue?] = { val: None, }

///|
let ktx2_decoder_loading : Ref[Bool] = { val: false, }

///|
let ktx2_decoder_waiters : Array[((@js.JsValue) -> Unit, (String) -> Unit)] = []

///|
let last_ktx2_transcoder_name : Ref[String] = { val: "", }

///|
let last_ktx2_transcoded_format : Ref[Int32] = { val: 0, }

///|
/// Sets the KTX2 decoder script URL and optional per-transcoder JS/WASM URL
/// overrides (`transcoderName -> { propertyName -> url }`, e.g.
/// `{"MSCTranscoder": {"JSModuleURL": "...", "WasmModuleURL": "..."}}`).
/// Mirrors upstream `setKtx2DecoderUrl` (synchronous; call before the first
/// KTX2 texture loads; does not discard an already-resolved decoder).
pub fn set_ktx2_decoder_url(
  url : String,
  wasm_urls? : Map[String, Map[String, String]],
) -> Unit {
  ktx2_decoder_url_cfg.val = url
  match wasm_urls {
    Some(m) => {
      let root = @js.JsValue::object()
      for t_name, props in m {
        let obj = @js.JsValue::object()
        for p_name, p_url in props {
          obj.set(p_name, @js.JsValue::from_string(p_url))
        }
        root.set(t_name, obj)
      }
      ktx2_wasm_urls_cfg.val = Some(root)
    }
    None => ktx2_wasm_urls_cfg.val = None
  }
}

///|
/// Resets the cached decoder instance and in-flight waiter state. Internal
/// test/recovery seam — not an upstream barrel export (upstream keeps one
/// module-level decoder Promise per page lifetime).
pub fn reset_ktx2_decoder_cache() -> Unit {
  ktx2_decoder_instance.val = None
  ktx2_decoder_loading.val = false
  ktx2_decoder_waiters.clear()
}

///|
/// Loads (once) and caches the shared main-thread `KTX2DECODER.KTX2Decoder`
/// instance via callbacks. Success stays cached; failure clears the cache and
/// notifies every queued waiter so subsequent calls can retry.
fn load_ktx2_decoder_cached(
  on_ok : (@js.JsValue) -> Unit,
  on_err : (String) -> Unit,
) -> Unit {
  match ktx2_decoder_instance.val {
    Some(d) => {
      on_ok(d)
      return
    }
    None => ()
  }
  ktx2_decoder_waiters.push((on_ok, on_err))
  if ktx2_decoder_loading.val {
    return
  }
  ktx2_decoder_loading.val = true
  let (w_obj, w_has) = match ktx2_wasm_urls_cfg.val {
    Some(w) => (w, true)
    None => (@js.JsValue::undefined(), false)
  }
  let script_url = ktx2_decoder_url_cfg.val
  js_load_ktx2_decoder_cb(
    script_url,
    w_obj,
    w_has,
    on_ok=fn(d) {
      ktx2_decoder_instance.val = Some(d)
      ktx2_decoder_loading.val = false
      let ws = ktx2_decoder_waiters.copy()
      ktx2_decoder_waiters.clear()
      for pair in ws {
        (pair.0)(d)
      }
    },
    on_err=fn(msg) {
      ktx2_decoder_loading.val = false
      ktx2_decoder_instance.val = None
      let ws = ktx2_decoder_waiters.copy()
      ktx2_decoder_waiters.clear()
      for pair in ws {
        (pair.1)(msg)
      }
    },
  )
}

///|
fn ktx2_validation_error(msg : String) -> @core.MoonbabyError {
  @core.MoonbabyError::gpu(
    @gpu.GpuError::new(@gpu.GpuErrorKind::Validation, msg),
  )
}

///|
fn with_ktx2_decoder(
  on_decoder : (@js.JsValue) -> Unit,
  on_error : (@core.MoonbabyError) -> Unit,
) -> Unit {
  load_ktx2_decoder_cached(on_decoder, fn(msg) {
    on_error(ktx2_validation_error(msg))
  })
}

///|
fn ktx2_decode_raw(
  decoder : @js.JsValue,
  bytes : Bytes,
  caps_obj : @js.JsValue,
  has_opts : Bool,
  on_decoded : (@js.JsValue) -> Unit,
  on_error : (@core.MoonbabyError) -> Unit,
) -> Unit {
  js_ktx2_decode_cb(decoder, bytes, caps_obj, has_opts, on_decoded~, on_err=fn(
    msg,
  ) {
    on_error(ktx2_validation_error(msg))
  })
}

///|
extern "js" fn js_load_ktx2_decoder_cb(
  script_url : String,
  wasm_urls : @js.JsValue,
  has_wasm_urls : Bool,
  on_ok~ : (@js.JsValue) -> Unit,
  on_err~ : (String) -> Unit,
) -> Unit =
  #|(surl, wurls, hasW, onOk, onErr) => {
  #|  const w = globalThis;
  #|  const finishInit = () => {
  #|    const mod = w.KTX2DECODER;
  #|    if (!mod) {
  #|      onErr('KTX2: decoder global KTX2DECODER not found after script load');
  #|      return;
  #|    }
  #|    try {
  #|      mod.MSCTranscoder.UseFromWorkerThread = false;
  #|      mod.WASMMemoryManager.LoadBinariesFromCurrentThread = true;
  #|      const mgr = mod.WASMMemoryManager;
  #|      const load = mgr.LoadWASM;
  #|      if (typeof load === 'function' && !load._ktx2Retry) {
  #|        const retrying = async (path) => {
  #|          for (let attempt = 1; ; attempt++) {
  #|            try {
  #|              return await load.call(mgr, path);
  #|            } catch (error) {
  #|              if (attempt >= 3) throw error;
  #|              await new Promise((resolve) => setTimeout(resolve, 100 * attempt));
  #|            }
  #|          }
  #|        };
  #|        retrying._ktx2Retry = true;
  #|        mgr.LoadWASM = retrying;
  #|      }
  #|      if (hasW && wurls) {
  #|        for (const tName of Object.keys(wurls)) {
  #|          const t = mod[tName];
  #|          if (t) {
  #|            for (const prop of Object.keys(wurls[tName])) {
  #|              t[prop] = wurls[tName][prop];
  #|            }
  #|          }
  #|        }
  #|      }
  #|      onOk(new mod.KTX2Decoder());
  #|    } catch (e) {
  #|      onErr(String(e && e.message !== undefined ? e.message : e));
  #|    }
  #|  };
  #|  if (w.KTX2DECODER) {
  #|    finishInit();
  #|    return;
  #|  }
  #|  const script = document.createElement('script');
  #|  script.src = surl;
  #|  script.async = true;
  #|  script.onload = finishInit;
  #|  script.onerror = () => onErr('KTX2: failed to load ' + script.src);
  #|  document.head.appendChild(script);
  #|}

///|
extern "js" fn js_ktx2_decode_cb(
  decoder : @js.JsValue,
  bytes : Bytes,
  caps : @js.JsValue,
  has_dec_options : Bool,
  on_decoded~ : (@js.JsValue) -> Unit,
  on_err~ : (String) -> Unit,
) -> Unit =
  #|(decoder, bytes, caps, hasOpts, onDecoded, onErr) => {
  #|  try {
  #|    const opts = hasOpts ? { forceRGBA: true } : undefined;
  #|    decoder.decode(bytes, caps, opts).then(
  #|      (d) => onDecoded(d),
  #|      (e) => onErr(String(e && e.message !== undefined ? e.message : e)),
  #|    );
  #|  } catch (e) {
  #|    onErr(String(e && e.message !== undefined ? e.message : e));
  #|  }
  #|}

///|
fn bool_js(v : Bool) -> @js.JsValue {
  @js.JsValue::from_bool(v)
}

///|
fn caps_js_object(c : @texture.Ktx2DecoderCaps) -> @js.JsValue {
  let o = @js.JsValue::object()
  o.set("astc", bool_js(c.astc))
  o.set("bptc", bool_js(c.bptc))
  o.set("s3tc", bool_js(c.s3tc))
  o.set("pvrtc", bool_js(c.pvrtc))
  o.set("etc2", bool_js(c.etc2))
  o.set("etc1", bool_js(c.etc1))
  o
}

///|
/// Extracts a validated `Ktx2DecodedData` from the decoder's JS result.
/// Mirrors upstream `validateDecoded` (errors string, non-empty mipmaps,
/// non-null mip data) with upstream error codes 1035 / 1036 / 1037.
fn build_ktx2_decoded_data(
  d : @js.JsValue,
) -> @texture.Ktx2DecodedData raise @core.MoonbabyError {
  let errs = js_get(d, "errors")
  if !errs.is_nullish() && errs.as_string() != "" {
    raise @core.MoonbabyError::lite(1035, args=[errs.as_string()])
  }
  let mips_v = js_get(d, "mipmaps")
  let count = if mips_v.is_nullish() { 0 } else { js_array_len(mips_v) }
  if count == 0 {
    raise @core.MoonbabyError::lite(1036)
  }
  let mipmaps : Array[@texture.Ktx2DecodedMip] = []
  for i in 0..<count {
    let m = js_array_at(mips_v, i)
    let data_v = js_get(m, "data")
    if data_v.is_nullish() {
      raise @core.MoonbabyError::lite(1037, args=[i.to_string()])
    }
    mipmaps.push({
      width: js_prop_int(m, "width"),
      height: js_prop_int(m, "height"),
      data: js_bytes_view(data_v),
    })
  }
  {
    width: js_prop_int(d, "width"),
    height: js_prop_int(d, "height"),
    transcoded_format: js_prop_int(d, "transcodedFormat"),
    is_in_gamma_space: js_get(d, "isInGammaSpace").as_bool(),
    has_alpha: js_get(d, "hasAlpha").as_bool(),
    transcoder_name: js_prop_string(d, "transcoderName"),
    errors: None,
    mipmaps,
  }
}

///|
fn ktx2_upload_moonbaby_error(
  data : @texture.Ktx2DecodedData,
  err : @texture.TextureError,
) -> @core.MoonbabyError {
  let msg = err.message()
  if msg.has_prefix("KTX2: device does not support ") {
    // This prefix is emitted only after get_compressed_format returned Some.
    let info = @texture.get_compressed_format(data.transcoded_format).unwrap()
    @core.MoonbabyError::lite(1038, args=[info.feature])
  } else if msg.has_prefix("KTX2: unsupported transcoded format ") {
    @core.MoonbabyError::lite(1040, args=[
      data.transcoded_format.reinterpret_as_uint().to_string(radix=16),
    ])
  } else if msg.has_prefix("KTX2: uncompressed mip ") {
    let bpp = if data.transcoded_format == 0x8058 {
      4
    } else if data.transcoded_format == 0x8229 {
      1
    } else {
      2
    }
    let mut out = validation_error(msg)
    for level in 0..<data.mipmaps.length() {
      let mip = data.mipmaps[level]
      let expected = mip.width.to_int64() *
        mip.height.to_int64() *
        bpp.to_int64()
      if mip.data.length().to_int64() != expected {
        out = @core.MoonbabyError::lite(1039, args=[
          level.to_string(),
          mip.data.length().to_string(),
          expected.to_string(),
        ])
      }
    }
    out
  } else {
    validation_error(msg)
  }
}

///|
/// Decodes KTX2 bytes to RGBA and converts the base mip to an ImageBitmap
/// (used by glTF ORM compositing when either source is KTX2).
fn decode_ktx2_rgba_bitmap(
  bytes : Bytes,
  on_done : (@js.JsValue) -> Unit,
  on_error : (@core.MoonbabyError) -> Unit,
) -> Unit {
  with_ktx2_decoder(
    fn(decoder) {
      let caps = caps_js_object({
        astc: false,
        bptc: false,
        s3tc: false,
        pvrtc: false,
        etc2: false,
        etc1: false,
      })
      ktx2_decode_raw(
        decoder,
        bytes,
        caps,
        true,
        fn(d) {
          let errs = js_get(d, "errors")
          if !errs.is_nullish() && errs.as_string() != "" {
            on_error(@core.MoonbabyError::lite(1035, args=[errs.as_string()]))
            return
          }
          let mips = js_get(d, "mipmaps")
          if mips.is_nullish() || js_array_len(mips) == 0 {
            on_error(@core.MoonbabyError::lite(1036))
            return
          }
          let m = js_array_at(mips, 0)
          let data = js_get(m, "data")
          if data.is_nullish() {
            on_error(@core.MoonbabyError::lite(1037, args=["0"]))
            return
          }
          let w = js_prop_int(m, "width")
          let h = js_prop_int(m, "height")
          last_ktx2_transcoder_name.val = js_prop_string(d, "transcoderName")
          last_ktx2_transcoded_format.val = js_prop_int(d, "transcodedFormat")
          js_rgba_to_bitmap(w, h, data, on_ok=fn(bmp) { on_done(bmp) }, on_err=fn(
            msg,
          ) {
            on_error(ktx2_validation_error(msg))
          })
        },
        on_error,
      )
    },
    on_error,
  )
}

///|
/// Decodes KTX2 `bytes` using either device compression caps (default path) or
/// `RGBA_CAPS` + `{ forceRGBA: true }` (upstream forceRGBA internal path), then
/// uploads via `texture.upload_ktx2_decoded`.
fn decode_ktx2_bytes_upload(
  device : @gpu.Device,
  bytes : Bytes,
  srgb : Bool,
  force_rgba : Bool,
  caps_override : @texture.Ktx2DecoderCaps?,
  on_done : (@texture.Texture2D) -> Unit,
  on_error : (@core.MoonbabyError) -> Unit,
) -> Unit {
  with_ktx2_decoder(
    fn(decoder) {
      let (caps_obj, has_opts) = if force_rgba {
        (
          caps_js_object({
            astc: false,
            bptc: false,
            s3tc: false,
            pvrtc: false,
            etc2: false,
            etc1: false,
          }),
          true,
        )
      } else {
        match caps_override {
          Some(c) => (caps_js_object(c), false)
          None => (caps_js_object(@texture.device_ktx2_caps(device)), false)
        }
      }
      ktx2_decode_raw(
        decoder,
        bytes,
        caps_obj,
        has_opts,
        fn(d) {
          let data_res : Result[@texture.Ktx2DecodedData, @core.MoonbabyError] = Ok(
            build_ktx2_decoded_data(d),
          ) catch {
            e => Err(e)
          }
          match data_res {
            Err(e) => on_error(e)
            Ok(data) => {
              last_ktx2_transcoder_name.val = data.transcoder_name
              last_ktx2_transcoded_format.val = data.transcoded_format
              run_gpu_operation_scoped(
                device,
                fn() {
                  let res : Result[@texture.Texture2D, @texture.TextureError] = Ok(
                    @texture.upload_ktx2_decoded(device, data, srgb),
                  ) catch {
                    e => Err(e)
                  }
                  match res {
                    Ok(tex) => Ok(tex)
                    Err(te) => Err(ktx2_upload_moonbaby_error(data, te))
                  }
                },
                release_ktx_texture,
                on_done,
                on_error,
              )
            }
          }
        },
        on_error,
      )
    },
    on_error,
  )
}

///|
/// Returns `(transcoderName, transcodedFormat)` of the most recently decoded
/// KTX2 texture on this page. Diagnostic helper for self-test pages (not an
/// upstream barrel export); read right after each sequential decode.
pub fn last_ktx2_transcoder_info() -> (String, Int32) {
  (last_ktx2_transcoder_name.val, last_ktx2_transcoded_format.val)
}
