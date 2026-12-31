// `?mode=instancing` — EXT_mesh_gpu_instancing grid + manual thin instances.

///|
fn make_instances(count : Int32, rotate : Bool) -> FixedArray[Double] {
  let out = FixedArray::make(count * 16, 0.0)
  for i in 0..<count {
    let angle = if rotate { (i.to_double() + 0.5) * 0.9 } else { 0.0 }
    let c = @cmath.cos(angle)
    let s = @cmath.sin(angle)
    let tx = (i.to_double() - 1.5) * 0.55
    let ty = if i % 2 == 0 { 0.25 } else { -0.15 }
    let base = i * 16
    out[base + 0] = 0.42 * c
    out[base + 2] = 0.42 * s
    out[base + 5] = 0.42
    out[base + 8] = -0.42 * s
    out[base + 10] = 0.42 * c
    out[base + 12] = tx
    out[base + 13] = ty
    out[base + 14] = 0.0
    out[base + 15] = 1.0
  }
  out
}

///|
fn colorize(
  count : Int32,
  shift : Double,
  alpha : Double,
) -> FixedArray[Double] {
  let out = FixedArray::make(count * 4, 1.0)
  for i in 0..<count {
    let f = i.to_double() /
      (if count > 1 { (count - 1).to_double() } else { 1.0 })
    out[i * 4 + 0] = 0.25 + 0.7 * f
    out[i * 4 + 1] = 0.3 +
      0.5 * @cmath.cos(f * 3.14159 + shift) * @cmath.cos(f * 3.14159 + shift)
    out[i * 4 + 2] = 0.85 - 0.6 * f
    out[i * 4 + 3] = alpha
  }
  out
}

///|
fn start_instancing(
  engine : @core.EngineContext,
  canvas : @js.JsValue,
  hud : @demo.Hud,
) -> Unit {
  @demo.show_controls_for("instancing")
  @web.load_gltf(
    engine,
    @web.GltfSource::Url("/assets/gltf/instancing.glb"),
    on_done=fn(container) {
      let scene = @core.create_scene_context(engine.surfaces[0])
      scene.set_clear_color(@gpu.Color::new(0.09, 0.11, 0.16, a=1.0))
      try! @core.add_to_scene(scene, @core.SceneEntity::Container(container))
      let gltf_count = 9

      let pbr_cube = @core.create_box(
        engine,
        options=@mesh.BoxOptions::new(size=0.55),
      )
      pbr_cube.set_name("manual-pbr-cube")
      pbr_cube.position().set(-2.4, 1.35, 0.0)
      pbr_cube.set_material(
        @material.Material::Pbr(
          @material.PbrMaterialProps::new(
            base_color_factor=@math.Color4::{ r: 1.0, g: 1.0, b: 1.0, a: 1.0, },
            metallic_factor=0.65,
            roughness_factor=0.3,
          ),
        ),
      )
      let std_cube = @core.create_box(
        engine,
        options=@mesh.BoxOptions::new(size=0.55),
      )
      std_cube.set_name("manual-std-cube")
      std_cube.position().set(2.4, 1.35, 0.0)
      let std_props = @material.create_standard_material()
      std_props.diffuse_color = @math.Color3::{ r: 1.0, g: 1.0, b: 1.0, }
      std_props.specular_color = @math.Color3::{ r: 0.8, g: 0.8, b: 0.8, }
      std_cube.set_material(@material.Material::Standard(std_props))

      let count = 4
      @core.set_thin_instances(pbr_cube, make_instances(count, false), count) catch {
        err => abort(@core.decode_error(err))
      }
      // PBR alpha 0.8 but alpha_blend false: PBR stays opaque per material.
      @core.set_thin_instance_colors(pbr_cube, colorize(count, 0.0, 0.8))
      let _ = @core.enable_thin_instance_world_bounds(pbr_cube) catch {
        _ => ()
      }
      let _ = @core.enable_thin_instance_dynamic_draw_count(pbr_cube) catch {
        _ => ()
      }
      @core.set_thin_instances(std_cube, make_instances(count, false), count) catch {
        err => abort(@core.decode_error(err))
      }
      // Standard only blends instance alpha when has_vertex_alpha is set.
      @core.set_thin_instance_colors(std_cube, colorize(count, 1.4, 0.55))
      std_cube.set_has_vertex_alpha(true)
      let _ = @core.enable_thin_instance_world_bounds(std_cube) catch {
        _ => ()
      }
      try! @core.add_to_scene(scene, pbr_cube.as_entity())
      try! @core.add_to_scene(scene, std_cube.as_entity())
      let camera = @core.create_default_camera(scene)
      let light = @core.create_hemispheric_light(
        direction={ x: 0.0, y: 1.0, z: 0.0, },
        intensity=0.6,
      )
      try! @core.add_to_scene(scene, light.as_entity())

      let pbr_zero = Ref::{ val: false, }
      let removed = Ref::{ val: false, }
      let edited = Ref::{ val: false, }
      let active_count = Ref::{ val: count, }
      let pbr_saved_matrices = Ref::{ val: make_instances(count, false), }
      let std_saved_matrices = Ref::{ val: make_instances(count, false), }
      let pbr_saved_colors = Ref::{ val: colorize(count, 0.0, 0.8), }
      let std_saved_colors = Ref::{ val: colorize(count, 1.4, 0.55), }
      let snapshot_thin = fn(
        mesh : @core.Mesh,
      ) -> (FixedArray[Double], FixedArray[Double]) {
        let ti = mesh.thin_instances.unwrap()
        let matrices = FixedArray::make(ti.count * 16, 0.0)
        for i in 0..<matrices.length() {
          matrices[i] = ti.matrices[i]
        }
        let colors = FixedArray::make(ti.count * 4, 1.0)
        match ti.colors {
          Some(values) =>
            for i in 0..<colors.length() {
              colors[i] = values[i]
            }
          None => ()
        }
        (matrices, colors)
      }
      let alpha_stage = Ref::{ val: 0, }
      let update_info = fn() {
        let n = if pbr_zero.val { 0 } else { active_count.val }
        hud.set(
          "instances",
          "gltf=" +
          gltf_count.to_string() +
          ",pbr=" +
          n.to_string() +
          ",std=" +
          n.to_string() +
          ",pbr_mode=" +
          (if pbr_zero.val { "zero" } else { "indirect" }) +
          ",std_mode=direct,stdVa=" +
          std_cube.has_vertex_alpha().to_string() +
          (if removed.val { ",removed" } else { "" }) +
          (if edited.val { ",edited" } else { "" }) +
          ",alpha=" +
          alpha_stage.val.to_string(),
        )
      }
      update_info()
      @demo.bind_click("demo05-edit", fn() {
        let mat = @math.create_identity_mat4()
        mat[0] = 0.75
        mat[5] = 0.75
        mat[10] = 0.75
        mat[12] = -0.25
        mat[13] = 0.35
        @core.set_thin_instance_matrix(pbr_cube, 0, mat)
        @core.set_thin_instance_matrix(std_cube, 0, mat)
        @core.set_thin_instance_color(std_cube, 0, 1.0, 0.25, 0.1, 0.5)
        @core.set_thin_instance_color(pbr_cube, 0, 1.0, 0.25, 0.1, 1.0)
        edited.val = true
        update_info()
      })
      @demo.bind_click("demo05-remove", fn() {
        if removed.val {
          // removeThinInstance swap-removes matrices and does not compact
          // colors. Rebuild the exact pre-remove slabs instead of appending
          // an unrelated identity matrix with stale colors.
          @core.set_thin_instances(pbr_cube, pbr_saved_matrices.val, count) catch {
            err => abort(@core.decode_error(err))
          }
          @core.set_thin_instance_colors(pbr_cube, pbr_saved_colors.val)
          @core.set_thin_instances(std_cube, std_saved_matrices.val, count) catch {
            err => abort(@core.decode_error(err))
          }
          @core.set_thin_instance_colors(std_cube, std_saved_colors.val)
          active_count.val = count
          removed.val = false
        } else {
          let ps = snapshot_thin(pbr_cube)
          let ss = snapshot_thin(std_cube)
          pbr_saved_matrices.val = ps.0
          pbr_saved_colors.val = ps.1
          std_saved_matrices.val = ss.0
          std_saved_colors.val = ss.1
          @core.remove_thin_instance(std_cube, 0)
          @core.remove_thin_instance(pbr_cube, 0)
          active_count.val = active_count.val - 1
          removed.val = true
        }
        update_info()
      })
      @demo.bind_click("demo05-alpha", fn() {
        alpha_stage.val = (alpha_stage.val + 1) % 4
        // Stage 1 lowers only Standard alpha (must blend); stage 2 restores
        // Standard and lowers only PBR alpha (must return to the exact opaque
        // baseline). Stage 3 restores PBR and equals stage 0.
        // The edit control leaves Standard instance 0 at alpha 0.5; stages
        // 2/3 must restore that exact edited baseline, not the initial 0.55.
        let std_alpha = if alpha_stage.val == 1 { 0.15 } else { 0.5 }
        let pbr_alpha = if alpha_stage.val == 2 { 0.35 } else { 0.8 }
        @core.set_thin_instance_color(std_cube, 0, 1.0, 0.25, 0.1, std_alpha)
        @core.set_thin_instance_color(pbr_cube, 0, 1.0, 0.25, 0.1, pbr_alpha)
        update_info()
      })
      @demo.bind_click("demo05-count", fn() {
        let restore = pbr_zero.val
        let draw_count = if restore { active_count.val } else { 0 }
        @core.set_thin_instance_draw_count(pbr_cube, draw_count) catch {
          e => {
            hud.fail("set_thin_instance_draw_count: " + @core.decode_error(e))
            return
          }
        }
        @core.set_thin_instance_count(std_cube, draw_count)
        pbr_zero.val = !restore
        update_info()
      })

      start_with_env(
        engine,
        canvas,
        scene,
        camera,
        hud,
        "MOONBABY_DEMO05_INSTANCING_OK",
        on_shot=fn(shot) {
          hud.set("pixel", shot.projected(camera, 0.0, 0.1, 0.0))
          hud.set("corner", shot.pixel(0, 0))
          hud.set("hash", shot.hash())
          update_info()
        },
      )
    },
    on_error=fn(err) { hud.fail(@core.decode_error(err)) },
  )
}
