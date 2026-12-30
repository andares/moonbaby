// glTF/GLB URL/Bytes/Blob loading boundary.

///|
pub(all) enum GltfSource {
  Url(String)
  Bytes(Bytes)
  Blob(@js.JsValue)
}

///|
fn gltf_validation_error(msg : String) -> @core.MoonbabyError {
  @core.MoonbabyError::gpu(
    @gpu.GpuError::new(@gpu.GpuErrorKind::Validation, msg),
  )
}

///|
fn release_uploaded_textures(
  textures : Map[String, @texture.Texture2D],
) -> Unit {
  for _, tex in textures {
    let _ = @texture.release_texture(tex)
  }
  textures.clear()
}

///|
fn disown_uploaded_textures(textures : Map[String, @texture.Texture2D]) -> Unit {
  for _, tex in textures {
    let _ = @texture.disown_texture(tex)
  }
}

///|
fn load_gltf_bitmap_source(
  req : @gltf.GltfImageRequest,
  base_url : String,
  on_ok : (@js.JsValue) -> Unit,
  on_error : (@core.MoonbabyError) -> Unit,
) -> Unit {
  match req.bytes {
    Some(bytes) =>
      js_bytes_bitmap_cb(bytes, req.mime_type, on_ok=fn(bmp) { on_ok(bmp) }, on_err=fn(
        msg,
      ) {
        on_error(gltf_validation_error(msg))
      })
    None =>
      match req.uri {
        Some(uri) => {
          let url = js_gltf_resolve_url(uri, base_url)
          if url == "" {
            on_error(
              gltf_validation_error(
                "loadGltf: baseless input can't resolve relative URI; use self-contained GLB or URL with base.",
              ),
            )
          } else {
            js_fetch_bitmap_cb(
              url,
              "none",
              true,
              on_ok=fn(_status, bmp) { on_ok(bmp) },
              on_http=fn(status, _ct) {
                on_error(
                  gltf_validation_error(
                    "Failed to load image: " +
                    status.to_string() +
                    " for " +
                    url,
                  ),
                )
              },
              on_err=fn(msg, _status, _ct) {
                on_error(gltf_validation_error(msg))
              },
            )
          }
        }
        None =>
          on_error(
            gltf_validation_error("glTF image has neither bufferView nor uri"),
          )
      }
  }
}

///|
fn upload_bitmap_texture(
  engine : @core.EngineContext,
  bmp : @js.JsValue,
  srgb : Bool,
  on_done : (@texture.Texture2D) -> Unit,
  on_error : (@core.MoonbabyError) -> Unit,
) -> Unit {
  let w = js_prop_int(bmp, "width")
  let h = js_prop_int(bmp, "height")
  let source = @gpu_js.external_image(bmp)
  let upload_res : Result[@texture.Texture2D, @texture.TextureError] = Ok(
    @texture.create_texture_2d_from_external_source(
      engine.device,
      source,
      w,
      h,
      options=@texture.ExternalImageTexture2DOptions::new(srgb~, invert_y=false),
    ),
  ) catch {
    e => Err(e)
  }
  source.release()
  js_close_bitmap(bmp)
  match upload_res {
    Ok(tex) => on_done(tex)
    Err(te) => on_error(gltf_validation_error(te.message()))
  }
}

///|
fn load_gltf_ktx2_bytes(
  req : @gltf.GltfImageRequest,
  base_url : String,
  on_ok : (Bytes) -> Unit,
  on_error : (@core.MoonbabyError) -> Unit,
) -> Unit {
  match req.bytes {
    Some(bytes) => on_ok(bytes)
    None =>
      match req.uri {
        Some(uri) => {
          let url = js_gltf_resolve_url(uri, base_url)
          if url == "" {
            on_error(
              gltf_validation_error(
                "loadGltf: baseless input can't resolve relative URI; use self-contained GLB or URL with base.",
              ),
            )
          } else {
            js_fetch_bytes_cb(
              url,
              true,
              on_resp=fn(ok, status, bytes, _ct) {
                if !ok {
                  on_error(
                    gltf_validation_error(
                      "glTF KTX2 fetch failed: " +
                      status.to_string() +
                      " for " +
                      url,
                    ),
                  )
                } else {
                  on_ok(bytes)
                }
              },
              on_err=fn(msg) { on_error(gltf_validation_error(msg)) },
            )
          }
        }
        None =>
          on_error(
            gltf_validation_error(
              "glTF KTX2 image has neither bufferView nor uri",
            ),
          )
      }
  }
}

///|
fn load_gltf_one_image(
  engine : @core.EngineContext,
  req : @gltf.GltfImageRequest,
  base_url : String,
  on_ok : (@texture.Texture2D) -> Unit,
  on_error : (@core.MoonbabyError) -> Unit,
) -> Unit {
  if req.ktx2 {
    load_gltf_ktx2_bytes(
      req,
      base_url,
      fn(bytes) {
        decode_ktx2_bytes_upload(
          engine.device,
          bytes,
          req.srgb,
          false,
          None,
          on_ok,
          on_error,
        )
      },
      on_error,
    )
  } else {
    load_gltf_bitmap_source(
      req,
      base_url,
      fn(bmp) { upload_bitmap_texture(engine, bmp, req.srgb, on_ok, on_error) },
      on_error,
    )
  }
}

///|
fn load_gltf_texture_list(
  engine : @core.EngineContext,
  requests : Array[@gltf.GltfImageRequest],
  base_url : String,
  index : Int32,
  textures : Map[String, @texture.Texture2D],
  on_done : () -> Unit,
  on_error : (@core.MoonbabyError) -> Unit,
) -> Unit {
  if index >= requests.length() {
    on_done()
    return
  }
  let req = requests[index]
  load_gltf_one_image(
    engine,
    req,
    base_url,
    fn(tex) {
      if engine.disposed {
        let _ = @texture.release_texture(tex)
        release_uploaded_textures(textures)
        on_error(
          gltf_validation_error("loadGltf: engine disposed during texture load"),
        )
      } else {
        textures.set(req.key, tex)
        load_gltf_texture_list(
          engine,
          requests,
          base_url,
          index + 1,
          textures,
          on_done,
          on_error,
        )
      }
    },
    fn(err) {
      release_uploaded_textures(textures)
      on_error(err)
    },
  )
}

///|
fn release_composite_textures(
  composites : Map[Int32, @texture.Texture2D],
) -> Unit {
  for _, tex in composites {
    let _ = @texture.release_texture(tex)
  }
  composites.clear()
}

///|
fn load_gltf_req_bitmap(
  req : @gltf.GltfImageRequest,
  base_url : String,
  on_ok : (@js.JsValue) -> Unit,
  on_error : (@core.MoonbabyError) -> Unit,
) -> Unit {
  if req.ktx2 {
    load_gltf_ktx2_bytes(
      req,
      base_url,
      fn(bytes) { decode_ktx2_rgba_bitmap(bytes, on_ok, on_error) },
      on_error,
    )
  } else {
    load_gltf_bitmap_source(req, base_url, on_ok, on_error)
  }
}

///|
fn load_gltf_one_composite(
  engine : @core.EngineContext,
  mr_req : @gltf.GltfImageRequest,
  occ_req : @gltf.GltfImageRequest,
  base_url : String,
  on_ok : (@texture.Texture2D) -> Unit,
  on_error : (@core.MoonbabyError) -> Unit,
) -> Unit {
  load_gltf_req_bitmap(
    mr_req,
    base_url,
    fn(mr_bmp) {
      load_gltf_req_bitmap(
        occ_req,
        base_url,
        fn(occ_bmp) {
          js_gltf_composite_orm(
            mr_bmp,
            occ_bmp,
            on_ok=fn(comp_bmp) {
              js_close_bitmap(mr_bmp)
              js_close_bitmap(occ_bmp)
              upload_bitmap_texture(engine, comp_bmp, false, on_ok, on_error)
            },
            on_err=fn(msg) {
              js_close_bitmap(mr_bmp)
              js_close_bitmap(occ_bmp)
              on_error(gltf_validation_error(msg))
            },
          )
        },
        fn(err) {
          js_close_bitmap(mr_bmp)
          on_error(err)
        },
      )
    },
    on_error,
  )
}

///|
fn load_gltf_orm_list(
  engine : @core.EngineContext,
  doc : @gltf.GltfDocument,
  comps : Array[@gltf.GltfOrmCompositeRequest],
  base_url : String,
  index : Int32,
  composites : Map[Int32, @texture.Texture2D],
  textures : Map[String, @texture.Texture2D],
  on_done : () -> Unit,
  on_error : (@core.MoonbabyError) -> Unit,
) -> Unit {
  if index >= comps.length() {
    on_done()
    return
  }
  let comp = comps[index]
  let mr_req = @gltf.image_request_for(
    doc,
    comp.metallic_roughness_image,
    false,
    comp.metallic_roughness_ktx2,
  ) catch {
    e => {
      release_composite_textures(composites)
      release_uploaded_textures(textures)
      on_error(gltf_validation_error(e.message()))
      return
    }
  }
  let occ_req = @gltf.image_request_for(
    doc,
    comp.occlusion_image,
    false,
    comp.occlusion_ktx2,
  ) catch {
    e => {
      release_composite_textures(composites)
      release_uploaded_textures(textures)
      on_error(gltf_validation_error(e.message()))
      return
    }
  }
  load_gltf_one_composite(
    engine,
    mr_req,
    occ_req,
    base_url,
    fn(tex) {
      if engine.disposed {
        let _ = @texture.release_texture(tex)
        release_composite_textures(composites)
        release_uploaded_textures(textures)
        on_error(
          gltf_validation_error("loadGltf: engine disposed during texture load"),
        )
      } else {
        composites.set(comp.material_index, tex)
        load_gltf_orm_list(
          engine,
          doc,
          comps,
          base_url,
          index + 1,
          composites,
          textures,
          on_done,
          on_error,
        )
      }
    },
    fn(err) {
      release_composite_textures(composites)
      release_uploaded_textures(textures)
      on_error(err)
    },
  )
}

///|
fn gltf_build_after_resources(
  engine : @core.EngineContext,
  doc : @gltf.GltfDocument,
  textures : Map[String, @texture.Texture2D],
  orm_composites : Map[Int32, @texture.Texture2D],
  on_done : (@core.AssetContainer) -> Unit,
  on_error : (@core.MoonbabyError) -> Unit,
) -> Unit {
  if engine.disposed {
    release_composite_textures(orm_composites)
    release_uploaded_textures(textures)
    on_error(gltf_validation_error("loadGltf: engine disposed during load"))
    return
  }
  let built : Result[@core.AssetContainer, @gltf.GltfError] = Ok(
    @gltf.build_gltf_asset(engine, doc, textures, orm_composites),
  ) catch {
    e => Err(e)
  }
  match built {
    Err(ge) => {
      release_composite_textures(orm_composites)
      release_uploaded_textures(textures)
      on_error(gltf_validation_error(ge.message()))
    }
    Ok(container) => {
      disown_uploaded_textures(textures)
      textures.clear()
      for _, tex in orm_composites {
        let _ = @texture.disown_texture(tex)
      }
      orm_composites.clear()
      on_done(container)
    }
  }
}

///|
fn gltf_after_textures(
  engine : @core.EngineContext,
  doc : @gltf.GltfDocument,
  base_url : String,
  comps : Array[@gltf.GltfOrmCompositeRequest],
  textures : Map[String, @texture.Texture2D],
  on_done : (@core.AssetContainer) -> Unit,
  on_error : (@core.MoonbabyError) -> Unit,
) -> Unit {
  let orm_composites : Map[Int32, @texture.Texture2D] = Map([])
  if comps.length() == 0 {
    gltf_build_after_resources(
      engine, doc, textures, orm_composites, on_done, on_error,
    )
    return
  }
  load_gltf_orm_list(
    engine,
    doc,
    comps,
    base_url,
    0,
    orm_composites,
    textures,
    fn() {
      gltf_build_after_resources(
        engine, doc, textures, orm_composites, on_done, on_error,
      )
    },
    on_error,
  )
}

///|
fn load_gltf_with_doc(
  engine : @core.EngineContext,
  doc : @gltf.GltfDocument,
  base_url : String,
  on_done : (@core.AssetContainer) -> Unit,
  on_error : (@core.MoonbabyError) -> Unit,
) -> Unit {
  let collected = (
    @gltf.collect_image_requests(doc),
    @gltf.collect_orm_composite_requests(doc),
  ) catch {
    e => {
      on_error(gltf_validation_error(e.message()))
      return
    }
  }
  let requests = collected.0
  let comps = collected.1
  let textures : Map[String, @texture.Texture2D] = Map([])
  load_gltf_texture_list(
    engine,
    requests,
    base_url,
    0,
    textures,
    fn() {
      gltf_after_textures(
        engine, doc, base_url, comps, textures, on_done, on_error,
      )
    },
    on_error,
  )
}

///|
fn load_gltf_resolve_buffers(
  engine : @core.EngineContext,
  doc : @gltf.GltfDocument,
  base_url : String,
  on_done : (@core.AssetContainer) -> Unit,
  on_error : (@core.MoonbabyError) -> Unit,
) -> Unit {
  let reqs = @gltf.external_buffer_requests(doc) catch {
    e => {
      on_error(gltf_validation_error(e.message()))
      return
    }
  }
  if reqs.length() == 0 {
    let resolved = @gltf.resolve_gltf_buffers(doc, Map([])) catch {
      e => {
        on_error(gltf_validation_error(e.message()))
        return
      }
    }
    load_gltf_with_doc(engine, resolved, base_url, on_done, on_error)
    return
  }
  let fetched : Map[Int32, Bytes] = Map([])
  let remaining : Ref[Int32] = { val: reqs.length(), }
  let settled : Ref[Bool] = { val: false, }
  let fail_once = fn(err : @core.MoonbabyError) {
    if settled.val {
      return
    }
    settled.val = true
    on_error(err)
  }
  for req in reqs {
    let idx = req.0
    let uri = req.1
    let url = js_gltf_resolve_url(uri, base_url)
    if url == "" {
      fail_once(
        gltf_validation_error(
          "loadGltf: baseless input can't resolve relative URI; use self-contained GLB or URL with base.",
        ),
      )
    } else {
      js_fetch_bytes_cb(
        url,
        true,
        on_resp=fn(ok, status, bytes, _ct) {
          if settled.val {
            return
          }
          if !ok {
            fail_once(
              gltf_validation_error(
                "glTF buffer fetch failed: " +
                status.to_string() +
                " for " +
                url,
              ),
            )
          } else {
            fetched.set(idx, bytes)
            remaining.val = remaining.val - 1
            if remaining.val == 0 {
              let resolved_res : Result[@gltf.GltfDocument, @gltf.GltfError] = Ok(
                @gltf.resolve_gltf_buffers(doc, fetched),
              ) catch {
                e => Err(e)
              }
              match resolved_res {
                Ok(resolved) => {
                  settled.val = true
                  load_gltf_with_doc(
                    engine, resolved, base_url, on_done, on_error,
                  )
                }
                Err(ge) => fail_once(gltf_validation_error(ge.message()))
              }
            }
          }
        },
        on_err=fn(msg) { fail_once(gltf_validation_error(msg)) },
      )
    }
  }
}

///|
fn load_gltf_after_bytes(
  engine : @core.EngineContext,
  bytes : Bytes,
  base_url : String,
  on_done : (@core.AssetContainer) -> Unit,
  on_error : (@core.MoonbabyError) -> Unit,
) -> Unit {
  if engine.disposed {
    on_error(gltf_validation_error("loadGltf: engine is disposed"))
    return
  }
  let parsed : Result[@gltf.GltfDocument, @gltf.GltfError] = Ok(
    @gltf.parse_gltf_bytes(bytes),
  ) catch {
    e => Err(e)
  }
  match parsed {
    Err(ge) => on_error(gltf_validation_error(ge.message()))
    Ok(doc) => {
      let validation : Result[Unit, @gltf.GltfError] = Ok(
        @gltf.validate_gltf_extensions(doc),
      ) catch {
        e => Err(e)
      }
      match validation {
        Err(ge) => on_error(gltf_validation_error(ge.message()))
        Ok(_) => {
          let warnings = try! @gltf.unsupported_optional_extensions(doc)
          for name in warnings {
            js_console_warn(
              "glTF extension '" +
              name +
              "' is unsupported; using core material fallback",
            )
          }
          load_gltf_resolve_buffers(engine, doc, base_url, on_done, on_error)
        }
      }
    }
  }
}

///|
/// Loads a glTF/GLB asset and delivers a complete `AssetContainer` through
/// `on_done~` / `on_error~` (upstream `loadGltf`).
pub fn load_gltf(
  engine : @core.EngineContext,
  source : GltfSource,
  on_done~ : (@core.AssetContainer) -> Unit,
  on_error~ : (@core.MoonbabyError) -> Unit,
) -> Unit {
  if engine.disposed {
    on_error(gltf_validation_error("loadGltf: engine is disposed"))
    return
  }
  match source {
    GltfSource::Bytes(bytes) =>
      load_gltf_after_bytes(engine, bytes, "", on_done, on_error)
    GltfSource::Blob(blob) =>
      js_gltf_blob_bytes(
        blob,
        on_ok=fn(bytes) {
          load_gltf_after_bytes(engine, bytes, "", on_done, on_error)
        },
        on_err=fn(msg) { on_error(gltf_validation_error(msg)) },
      )
    GltfSource::Url(url) => {
      let base_url = js_gltf_base_url(url)
      js_fetch_bytes_cb(
        url,
        true,
        on_resp=fn(ok, status, bytes, _ct) {
          if !ok {
            on_error(
              gltf_validation_error(
                "Failed to load glTF: " + status.to_string() + " " + url,
              ),
            )
          } else {
            load_gltf_after_bytes(engine, bytes, base_url, on_done, on_error)
          }
        },
        on_err=fn(msg) { on_error(gltf_validation_error(msg)) },
      )
    }
  }
}
