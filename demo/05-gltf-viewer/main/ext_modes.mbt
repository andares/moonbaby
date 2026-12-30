// `?mode=fixture&name=...` — real-Chrome browser evidence for each S6 extension,
// source form (URL / Bytes / Blob), external multi-buffer `.gltf`, and error
// rollback paths. Also invoked directly by `tools/check_demo.sh`.

///|
extern "js" fn demo05_make_glb_blob(bytes : Bytes) -> @js.JsValue = "(b) => new Blob([b], { type: 'model/gltf-binary' })"

///|
fn local_ktx2_urls_for_fixture() -> Map[String, Map[String, String]] {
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
fn find_node_visible(nodes : Array[&@core.SceneNode], target : String) -> Bool? {
  for n in nodes {
    if n.name() == target {
      return Some(n.visible())
    }
    match find_node_visible(n.children(), target) {
      Some(v) => return Some(v)
      None => ()
    }
  }
  None
}

///|
fn first_pbr_props(meshes : Array[@core.Mesh]) -> @material.PbrMaterialProps? {
  for m in meshes {
    match m.material {
      Some(@material.Material::Pbr(p)) => return Some(p)
      _ => ()
    }
  }
  None
}

///|
fn fixture_facts(
  name : String,
  container : @core.AssetContainer,
) -> (String, Bool) {
  let meshes = @core.get_container_meshes(container)
  let mut vertices = 0
  for m in meshes {
    vertices += m.gpu.vertex_count
  }
  match name {
    "tex-transform" =>
      match first_pbr_props(meshes) {
        Some(p) => {
          let feats = @material.pbr_material_features(p)
          let mask = @material.pbr_uv2_mask(p)
          let ok = (mask & 1) != 0 &&
            (mask & 32) != 0 &&
            (feats.features2 & @material.PBR2_HAS_UV_TRANSFORM) != 0 &&
            p.occlusion_texture is Some(_) &&
            (p.occlusion_strength - 0.75).abs() < 1.0e-6
          (
            "baseUv2=" +
            ((mask & 1) != 0).to_string() +
            ",occUv2=" +
            ((mask & 32) != 0).to_string() +
            ",occStrength=" +
            p.occlusion_strength.to_string() +
            ",occTex=" +
            (p.occlusion_texture is Some(_)).to_string(),
            ok,
          )
        }
        None => ("noPbr", false)
      }
    "webp" =>
      match first_pbr_props(meshes) {
        Some(p) =>
          match p.base_color_texture {
            Some(t) =>
              (
                "texW=" + t.width.to_string() + ",texH=" + t.height.to_string(),
                t.width == 4 && t.height == 4,
              )
            None => ("noBaseTex", false)
          }
        None => ("noPbr", false)
      }
    "basisu" =>
      match first_pbr_props(meshes) {
        Some(p) => {
          let (tr, fmt) = @web.last_ktx2_transcoder_info()
          let w = match p.base_color_texture {
            Some(t) => t.width
            None => 0
          }
          (
            "tr=" + tr + ",fmt=" + fmt.to_string() + ",texW=" + w.to_string(),
            tr.contains("Transcoder") && w > 0,
          )
        }
        None => ("noPbr", false)
      }
    "basisu-orm" =>
      match first_pbr_props(meshes) {
        Some(p) => {
          let (tr, _) = @web.last_ktx2_transcoder_info()
          let w = match p.orm_texture {
            Some(t) => t.width
            None => 0
          }
          (
            "tr=" +
            tr +
            ",ormW=" +
            w.to_string() +
            ",occStrength=" +
            p.occlusion_strength.to_string(),
            tr == "UncompressedRGBA32Transcoder" &&
            w == 2 &&
            p.orm_texture is Some(_) &&
            p.occlusion_strength > 0.0,
          )
        }
        None => ("noPbr", false)
      }
    "emissive" =>
      match first_pbr_props(meshes) {
        Some(p) => {
          let ec = @material.get_pbr_emissive_color(p).unwrap_or({
            r: 0.0,
            g: 0.0,
            b: 0.0,
          })
          (
            "emissiveR=" +
            ec.r.to_string() +
            ",emissiveTex=" +
            (p.emissive_texture is Some(_)).to_string(),
            (ec.r - 3.5).abs() < 1.0e-4 && p.emissive_texture is Some(_),
          )
        }
        None => ("noPbr", false)
      }
    "normal-scale" =>
      match first_pbr_props(meshes) {
        Some(p) => {
          let feats = @material.pbr_material_features(p)
          let bit = (feats.features2 & @material.PBR2_HAS_NORMAL_SCALE) != 0
          (
            "normalScale=" +
            p.normal_texture_scale.to_string() +
            ",scaleBit=" +
            bit.to_string() +
            ",uvTx=" +
            p._has_uv_tx.to_string(),
            (p.normal_texture_scale - 0.35).abs() < 1.0e-6 &&
            bit &&
            !p._has_uv_tx,
          )
        }
        None => ("noPbr", false)
      }
    "unlit" =>
      match first_pbr_props(meshes) {
        Some(p) => {
          let feats = @material.pbr_material_features(p)
          let flag = (feats.features2 & @material.PBR2_HAS_UNLIT) != 0
          ("unlit=" + flag.to_string(), flag && p._unlit)
        }
        None => ("noPbr", false)
      }
    "lights" => {
      let mut light_count = 0
      let mut parented = 0
      for e in container.entities {
        match e {
          @core.SceneEntity::Light(l) => {
            light_count += 1
            if l.as_node().parent() is Some(_) {
              parented += 1
            }
          }
          _ => ()
        }
      }
      (
        "lights=" +
        light_count.to_string() +
        ",parented=" +
        parented.to_string() +
        ",maxLights=" +
        @core.max_lights().to_string(),
        light_count == 3 && parented == 3,
      )
    }
    "visibility" => {
      // Search Transform root's descendants by glTF node name.
      let root_children : Array[&@core.SceneNode] = []
      for e in container.entities {
        match e {
          @core.SceneEntity::Transform(t) =>
            for c in t.children() {
              root_children.push(c)
            }
          _ => ()
        }
      }
      let hidden = find_node_visible(root_children, "InheritedChildMesh") ==
        Some(false)
      let hidden_parent = find_node_visible(root_children, "HiddenParent") ==
        Some(false)
      let sibling = find_node_visible(root_children, "VisibleSiblingMesh") ==
        Some(true)
      (
        "hidden=" +
        hidden.to_string() +
        ",parentHidden=" +
        hidden_parent.to_string() +
        ",sibling=" +
        sibling.to_string(),
        hidden && hidden_parent && sibling,
      )
    }
    "interleave" => {
      let mut ok = meshes.length() == 2
      for m in meshes {
        let gpu = m.gpu
        if !physical_equal(gpu.positions, gpu.normals) ||
          !physical_equal(gpu.positions, gpu.tangents.unwrap()) ||
          !physical_equal(gpu.positions, gpu.uvs) ||
          !physical_equal(gpu.positions, gpu.uvs2.unwrap()) ||
          !physical_equal(gpu.positions, gpu.colors.unwrap()) {
          ok = false
        }
        if gpu.tangent_packing.unwrap().offset != 24L ||
          gpu.uvs2_packing.unwrap().offset != 48L ||
          gpu.colors_packing.unwrap().offset != 56L ||
          gpu.position_packing.unwrap().stride != 72L {
          ok = false
        }
      }
      let shared = meshes.length() == 2 &&
        physical_equal(meshes[0].gpu.positions, meshes[1].gpu.positions)
      (
        "meshes=" +
        meshes.length().to_string() +
        ",shared=" +
        shared.to_string(),
        ok && shared,
      )
    }
    "external" =>
      match first_pbr_props(meshes) {
        Some(p) => {
          let bw = match p.base_color_texture {
            Some(t) => t.width
            None => 0
          }
          (
            "v=" + vertices.to_string() + ",texW=" + bw.to_string(),
            vertices == 4 && bw == 2 && meshes.length() == 1,
          )
        }
        None => ("noPbr", false)
      }
    "bytes" => ("v=" + vertices.to_string() + ",src=bytes", vertices == 3)
    "blob" =>
      match first_pbr_props(meshes) {
        Some(p) => ("src=blob,unlit=" + p._unlit.to_string(), p._unlit)
        None => ("noPbr", false)
      }
    _ => ("unknown", false)
  }
}

///|
fn start_valid_fixture(
  engine : @core.EngineContext,
  canvas : @js.JsValue,
  hud : @demo.Hud,
  name : String,
  source : @web.GltfSource,
  ok_text : String,
) -> Unit {
  @web.load_gltf(
    engine,
    source,
    on_done=fn(container) {
      let (facts, checks_ok) = fixture_facts(name, container)
      if !checks_ok {
        hud.fail("fixture structural checks failed for " + name + ": " + facts)
        return
      }
      let scene = @core.create_scene_context(engine.surfaces[0])
      scene.set_clear_color(@gpu.Color::new(0.12, 0.13, 0.18, a=1.0))
      try! @core.add_to_scene(scene, @core.SceneEntity::Container(container))
      let camera = @core.create_default_camera(scene)
      let light = @core.create_hemispheric_light(
        direction={ x: 0.2, y: 1.0, z: 0.4, },
        intensity=0.6,
      )
      try! @core.add_to_scene(scene, light.as_entity())
      hud.set("info", facts)
      hud.set("instances", name)
      start_with_env(engine, canvas, scene, camera, hud, ok_text, on_shot=fn(
        shot,
      ) {
        let target = camera.target
        hud.set(
          "pixel",
          shot.projected(camera, target.x(), target.y(), target.z()),
        )
        hud.set("corner", shot.pixel(0, 0))
        hud.set("hash", shot.hash())
        hud.set(
          "instances",
          facts + ",bright=" + shot.bright_pixels(600).to_string(),
        )
      })
    },
    on_error=fn(err) {
      hud.fail("fixture load failed: " + @core.decode_error(err))
    },
  )
}

///|
fn start_error_fixture(
  engine : @core.EngineContext,
  hud : @demo.Hud,
  source : @web.GltfSource,
  needle : String,
) -> Unit {
  let done_count = Ref::{ val: 0, }
  let err_count = Ref::{ val: 0, }
  let gpu_err_count = Ref::{ val: 0, }
  let _ = @core.on_engine_gpu_error(engine, fn(err) {
    gpu_err_count.val = gpu_err_count.val + 1
    hud.fail(
      "uncaptured GPU error during error-case quiescence: " + err.to_string(),
    )
  })
  @web.load_gltf(
    engine,
    source,
    on_done=fn(_c) {
      done_count.val = done_count.val + 1
      hud.fail("expected on_error, but on_done ran")
    },
    on_error=fn(err) {
      err_count.val = err_count.val + 1
      let msg = @core.decode_error(err)
      if !msg.contains(needle) {
        hud.fail(
          "unexpected error message: " + msg + " (expected " + needle + ")",
        )
        return
      }
      if done_count.val != 0 || err_count.val != 1 || gpu_err_count.val != 0 {
        hud.fail(
          "callback ownership violation: done=" +
          done_count.val.to_string() +
          ",err=" +
          err_count.val.to_string() +
          ",gpuErr=" +
          gpu_err_count.val.to_string(),
        )
        return
      }
      hud.set(
        "info",
        "onError=" +
        msg +
        ",onDone=" +
        done_count.val.to_string() +
        ",gpuErr=" +
        gpu_err_count.val.to_string(),
      )
      hud.set("instances", "callbacks=1,done=0,gpuErr=0")
      hud.set("hash", "00000000")
      hud.ok("MOONBABY_DEMO05_ERROR_OK")
    },
  )
}

///|
fn start_fixture_mode(
  engine : @core.EngineContext,
  canvas : @js.JsValue,
  hud : @demo.Hud,
  name : String,
) -> Unit {
  @demo.show_controls_for("fixture")
  @web.set_ktx2_decoder_url(
    "/assets/ktx2-decoder/babylon.ktx2Decoder.js",
    wasm_urls=local_ktx2_urls_for_fixture(),
  )
  match name {
    "tex-transform" =>
      start_valid_fixture(
        engine,
        canvas,
        hud,
        name,
        @web.GltfSource::Url("/assets/gltf/texture-transform-uv2.glb"),
        "MOONBABY_DEMO05_EXT_TEX_TRANSFORM_OK",
      )
    "webp" =>
      start_valid_fixture(
        engine,
        canvas,
        hud,
        name,
        @web.GltfSource::Url("/assets/gltf/webp.glb"),
        "MOONBABY_DEMO05_EXT_WEBP_OK",
      )
    "basisu" =>
      start_valid_fixture(
        engine,
        canvas,
        hud,
        name,
        @web.GltfSource::Url("/assets/gltf/basisu.glb"),
        "MOONBABY_DEMO05_EXT_BASISU_OK",
      )
    "basisu-orm" =>
      start_valid_fixture(
        engine,
        canvas,
        hud,
        name,
        @web.GltfSource::Url("/assets/gltf/orm-composite-ktx2.glb"),
        "MOONBABY_DEMO05_EXT_BASISU_ORM_OK",
      )
    "emissive" =>
      start_valid_fixture(
        engine,
        canvas,
        hud,
        name,
        @web.GltfSource::Url("/assets/gltf/emissive-strength.glb"),
        "MOONBABY_DEMO05_EXT_EMISSIVE_OK",
      )
    "normal-scale" =>
      start_valid_fixture(
        engine,
        canvas,
        hud,
        name,
        @web.GltfSource::Url("/assets/gltf/normal-scale.glb"),
        "MOONBABY_DEMO05_EXT_NORMAL_SCALE_OK",
      )
    "unlit" =>
      start_valid_fixture(
        engine,
        canvas,
        hud,
        name,
        @web.GltfSource::Url("/assets/gltf/unlit.glb"),
        "MOONBABY_DEMO05_EXT_UNLIT_OK",
      )
    "lights" =>
      start_valid_fixture(
        engine,
        canvas,
        hud,
        name,
        @web.GltfSource::Url("/assets/gltf/punctual-lights.glb"),
        "MOONBABY_DEMO05_EXT_LIGHTS_OK",
      )
    "visibility" =>
      start_valid_fixture(
        engine,
        canvas,
        hud,
        name,
        @web.GltfSource::Url("/assets/gltf/node-visibility.glb"),
        "MOONBABY_DEMO05_EXT_VISIBILITY_OK",
      )
    "interleave" =>
      start_valid_fixture(
        engine,
        canvas,
        hud,
        name,
        @web.GltfSource::Url("/assets/gltf/interleaved-attributes.glb"),
        "MOONBABY_DEMO05_EXT_INTERLEAVE_OK",
      )
    "external" =>
      start_valid_fixture(
        engine,
        canvas,
        hud,
        name,
        @web.GltfSource::Url("/assets/gltf/external.gltf"),
        "MOONBABY_DEMO05_EXT_EXTERNAL_OK",
      )
    "bytes" =>
      start_valid_fixture(
        engine,
        canvas,
        hud,
        name,
        @web.GltfSource::Bytes(@gltf.fixture_core_triangle),
        "MOONBABY_DEMO05_EXT_BYTES_OK",
      )
    "blob" =>
      start_valid_fixture(
        engine,
        canvas,
        hud,
        name,
        @web.GltfSource::Blob(demo05_make_glb_blob(@gltf.fixture_unlit)),
        "MOONBABY_DEMO05_EXT_BLOB_OK",
      )
    "error-light" =>
      start_error_fixture(
        engine,
        hud,
        @web.GltfSource::Url("/assets/gltf/bad-light.glb"),
        "invalid light type area",
      )
    "baseless-error" =>
      start_error_fixture(
        engine,
        hud,
        @web.GltfSource::Bytes(@gltf.fixture_external_gltf),
        "baseless",
      )
    "line-loop-error" => {
      let json = "{\"asset\":{\"version\":\"2.0\"},\"scenes\":[{\"nodes\":[0]}],\"nodes\":[{\"mesh\":0}],\"meshes\":[{\"primitives\":[{\"mode\":2,\"attributes\":{\"POSITION\":0}}]}],\"accessors\":[{\"bufferView\":0,\"componentType\":5126,\"count\":3,\"type\":\"VEC3\"}],\"bufferViews\":[{\"byteLength\":36}],\"buffers\":[{\"byteLength\":36,\"uri\":\"data:application/octet-stream;base64,AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA\"}]}"
      start_error_fixture(
        engine,
        hud,
        @web.GltfSource::Bytes(@utf8.encode(json)),
        "LINE_LOOP",
      )
    }
    _ => hud.fail("unknown fixture name " + name)
  }
}
