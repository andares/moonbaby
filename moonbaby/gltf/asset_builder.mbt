// Builds moonbaby scene entities from a resolved glTF document and uploaded textures.

///|
let gltf_supported_extensions : Array[String] = [
  "KHR_texture_transform", "EXT_texture_webp", "KHR_texture_basisu", "KHR_materials_emissive_strength",
  "KHR_materials_unlit", "KHR_lights_punctual", "KHR_node_visibility", "EXT_mesh_gpu_instancing",
]

///|
let gltf_binary_extensions : Array[String] = [
  "KHR_draco_mesh_compression", "EXT_meshopt_compression", "KHR_mesh_quantization",
]

///|
fn extension_list(
  doc : GltfDocument,
  key : String,
) -> Array[String] raise GltfError {
  match doc.json.get(key) {
    None => []
    Some(Json::Array(items)) => {
      let out : Array[String] = []
      for i, item in items {
        match item {
          Json::String(s) => out.push(s)
          _ =>
            raise gltf_fail(
              "glTF: " + key + "[" + i.to_string() + "] must be a string",
            )
        }
      }
      out
    }
    Some(_) => raise gltf_fail("glTF: expected array for " + key)
  }
}

///|
/// Validates extension usage against the S6 supported subset.
pub fn validate_gltf_extensions(doc : GltfDocument) -> Unit raise GltfError {
  let used = extension_list(doc, "extensionsUsed")
  let required = extension_list(doc, "extensionsRequired")
  for name in gltf_binary_extensions {
    if used.contains(name) {
      raise GltfError::Unsupported(
        "glTF extension '" + name + "' is not supported in this stage",
      )
    }
  }
  for name in required {
    if !gltf_supported_extensions.contains(name) {
      raise GltfError::Unsupported(
        "glTF required extension '" + name + "' is not supported",
      )
    }
  }
}

///|
/// Optional unsupported extensions worth warning about; rendering falls back
/// to the core metallic-roughness material definition.
pub fn unsupported_optional_extensions(
  doc : GltfDocument,
) -> Array[String] raise GltfError {
  let out : Array[String] = []
  for name in extension_list(doc, "extensionsUsed") {
    if !gltf_supported_extensions.contains(name) &&
      !gltf_binary_extensions.contains(name) {
      out.push(name)
    }
  }
  out
}

///|
fn determinant3(m : @math.Mat4) -> Double {
  let a = m[0]
  let b = m[4]
  let c = m[8]
  let d = m[1]
  let e = m[5]
  let f = m[9]
  let g = m[2]
  let h = m[6]
  let i = m[10]
  a * (e * i - f * h) - b * (d * i - f * g) + c * (d * h - e * g)
}

///|
priv struct AssetBuildState {
  doc : GltfDocument
  engine : @core.EngineContext
  textures : Map[String, @texture.Texture2D]
  orm_composites : Map[Int32, @texture.Texture2D]
  worlds : Array[@math.Mat4]
  materials : Map[Int32, @material.Material]
  geometries : Map[String, @core.MeshGeometry]
  node_map : Map[Int32, @core.TransformNode]
  node_meshes : Map[Int32, Array[@core.Mesh]]
  created_meshes : Array[@core.Mesh]
  interleave_pool : Map[Int32, @core.InterleavedAllocation]
}

///|
fn AssetBuildState::material_for(
  self : AssetBuildState,
  material_index : Int32?,
) -> @material.Material raise GltfError {
  let key = match material_index {
    Some(i) => i
    None => -1
  }
  match self.materials.get(key) {
    Some(m) => m
    None => {
      let mat = match material_index {
        Some(i) =>
          build_gltf_material(
            self.engine,
            self.doc,
            i,
            self.textures,
            self.orm_composites,
          )
        None => default_material(self.engine, self.textures)
      }
      self.materials.set(key, mat)
      mat
    }
  }
}

///|
fn geometry_spec_from_primitive(
  p : GltfPrimitiveData,
) -> @core.MeshGeometrySpec {
  let interleave = fn(source : GltfInterleaveSource?) {
    match source {
      Some(src) =>
        Some(@core.InterleavedAttributeSource::{
          buffer_view_id: src.buffer_view,
          data: src.slice,
          stride: src.stride.to_int64(),
          offset: src.offset.to_int64(),
          vertex_count: src.count,
        })
      None => None
    }
  }
  {
    positions: p.positions,
    normals: p.normals,
    tangents: p.tangents,
    uvs: p.uvs,
    uvs2: p.uvs2,
    colors: p.colors,
    indices: p.indices,
    index_format: if p.index_format == 1 {
      @gpu.IndexFormat::Uint32
    } else {
      @gpu.IndexFormat::Uint16
    },
    interleave_position: interleave(p.interleave_position),
    interleave_normal: interleave(p.interleave_normal),
    interleave_uv: interleave(p.interleave_uv),
  }
}

///|
fn extra_interleave_from_primitive(
  p : GltfPrimitiveData,
) -> Array[(String, @core.InterleavedAttributeSource)] {
  let out : Array[(String, @core.InterleavedAttributeSource)] = []
  let candidates = [
    ("tangent", p.interleave_tangent),
    ("uv2", p.interleave_uv2),
    ("color", p.interleave_color),
  ]
  for candidate in candidates {
    match candidate.1 {
      Some(src) =>
        out.push(
          (
            candidate.0,
            @core.InterleavedAttributeSource::{
              buffer_view_id: src.buffer_view,
              data: src.slice,
              stride: src.stride.to_int64(),
              offset: src.offset.to_int64(),
              vertex_count: src.count,
            },
          ),
        )
      None => ()
    }
  }
  out
}

///|
fn gltf_geometry_for(
  self : AssetBuildState,
  p : GltfPrimitiveData,
) -> @core.MeshGeometry raise GltfError {
  let key = p.mesh_index.to_string() + ":" + p.primitive_index.to_string()
  match self.geometries.get(key) {
    Some(g) => g
    None => {
      let name = mesh_name(self.doc, p.mesh_index)
      let g = @core.create_mesh_geometry(
        self.engine,
        name,
        geometry_spec_from_primitive(p),
        extra_interleave=extra_interleave_from_primitive(p),
        interleave_pool=self.interleave_pool,
      )
      self.geometries.set(key, g)
      g
    }
  }
}

///|
fn gltf_adopt_mesh_skeleton(
  mesh : @core.Mesh,
  skeleton : @core.SkeletonData,
) -> Unit raise GltfError {
  @core.adopt_mesh_skeleton(mesh, skeleton) catch {
    err => raise GltfError::Resource(@core.decode_error(err))
  }
}

///|
fn AssetBuildState::build_node(
  self : AssetBuildState,
  node_idx : Int32,
) -> @core.TransformNode raise GltfError {
  let node = json_entry_obj(self.doc, "nodes", node_idx)
  let name = node_name(self.doc, node_idx)
  let has_matrix = node.get("matrix") is Some(_)
  let tn = if has_matrix {
    let local_matrix = node_local_matrix(node)
    let decomposed = @math.decompose_mat4(local_matrix)
    // Matrix nodes keep the authored local override until a TRS channel writes,
    // but their observables must start unlocked and synchronized so an animated
    // channel can replace the override instead of being hidden by it (S8).
    @core.create_scene_node_from_matrix(
      name,
      local_matrix,
      translation=decomposed.translation,
      rotation=decomposed.rotation,
      scale=decomposed.scale,
    )
  } else {
    let (tx, ty, tz) = vec3_field(node, "translation", (0.0, 0.0, 0.0))
    let (qx, qy, qz, qw) = vec4_field(node, "rotation", (0.0, 0.0, 0.0, 1.0))
    let (sx, sy, sz) = vec3_field(node, "scale", (1.0, 1.0, 1.0))
    @core.create_transform_node(
      name,
      px=tx,
      py=ty,
      pz=tz,
      qx~,
      qy~,
      qz~,
      qw~,
      sx~,
      sy~,
      sz~,
    )
  }
  self.node_map.set(node_idx, tn)
  for child_idx in node_children(node) {
    let child = self.build_node(child_idx)
    let child_node : &@core.SceneNode = child
    tn.children().push(child_node)
  }
  match field_index_opt(node, "mesh") {
    None => ()
    Some(mesh_idx) => {
      let mesh = json_entry_obj(self.doc, "meshes", mesh_idx)
      let primitives = required_arr(mesh, "primitives")
      let meshes : Array[@core.Mesh] = []
      for p_idx, primitive_json in primitives {
        let primitive = as_object(primitive_json, "mesh primitive")
        let p = extract_primitive(
          self.doc,
          node_idx,
          mesh_idx,
          p_idx,
          primitive,
          self.worlds[node_idx],
        )
        let geometry = gltf_geometry_for(self, p)
        let mesh_obj = @core.create_mesh_with_geometry(
          mesh_name(self.doc, mesh_idx),
          geometry,
          flat_normal=p.flat_normal,
          topology=p.topology,
          mirrored=determinant3(self.worlds[node_idx]) > 0.0,
        )
        self.created_meshes.push(mesh_obj)
        match field_index_opt(node, "skin") {
          Some(skin_index) =>
            match @core.Mesh::skeleton(mesh_obj) {
              _ => {
                let (skeleton, _joints, _ibm, _inv) = gltf_create_skeleton_for_primitive(
                  self.engine,
                  self.doc,
                  primitive,
                  skin_index,
                  self.worlds[node_idx],
                  self.worlds,
                )
                gltf_adopt_mesh_skeleton(mesh_obj, skeleton)
              }
            }
          None => ()
        }
        match
          gltf_create_morph_for_primitive(
            self.engine,
            self.doc,
            mesh_idx,
            primitive,
            p.vertex_count,
          ) {
          Some(morph) => @core.adopt_mesh_morph_targets(mesh_obj, morph)
          None => ()
        }
        let mat = self.material_for(p.material_index)
        mesh_obj.set_material(mat)
        let mesh_node : &@core.SceneNode = mesh_obj
        tn.children().push(mesh_node)
        meshes.push(mesh_obj)
      }
      self.node_meshes.set(node_idx, meshes)
    }
  }
  tn
}

///|
fn instancing_matrices(
  doc : GltfDocument,
  node_idx : Int32,
  attrs : Map[String, Json],
) -> FixedArray[Double]? raise GltfError {
  let t_acc = match field_index_opt(attrs, "TRANSLATION") {
    Some(i) => Some(accessor_values_checked(doc, i, 3, true))
    None => None
  }
  let r_acc = match field_index_opt(attrs, "ROTATION") {
    Some(i) => Some(accessor_values_checked(doc, i, 4, true))
    None => None
  }
  let s_acc = match field_index_opt(attrs, "SCALE") {
    Some(i) => Some(accessor_values_checked(doc, i, 3, true))
    None => None
  }
  let mut count = 0
  let counts : Array[Int32] = []
  match t_acc {
    Some(v) => counts.push(v.count)
    None => ()
  }
  match r_acc {
    Some(v) => counts.push(v.count)
    None => ()
  }
  match s_acc {
    Some(v) => counts.push(v.count)
    None => ()
  }
  if counts.length() == 0 {
    return None
  }
  count = counts[0]
  for c in counts {
    if c != count {
      raise gltf_fail(
        "EXT_mesh_gpu_instancing: accessor count mismatch on node " +
        node_idx.to_string(),
      )
    }
  }
  if count == 0 {
    return None
  }
  let matrices = FixedArray::make(count * 16, 0.0)
  for i in 0..<count {
    let tx = match t_acc {
      Some(v) => v.values[i * 3]
      None => 0.0
    }
    let ty = match t_acc {
      Some(v) => v.values[i * 3 + 1]
      None => 0.0
    }
    let tz = match t_acc {
      Some(v) => v.values[i * 3 + 2]
      None => 0.0
    }
    let qx = match r_acc {
      Some(v) => v.values[i * 4]
      None => 0.0
    }
    let qy = match r_acc {
      Some(v) => v.values[i * 4 + 1]
      None => 0.0
    }
    let qz = match r_acc {
      Some(v) => v.values[i * 4 + 2]
      None => 0.0
    }
    let qw = match r_acc {
      Some(v) => v.values[i * 4 + 3]
      None => 1.0
    }
    let sx = match s_acc {
      Some(v) => v.values[i * 3]
      None => 1.0
    }
    let sy = match s_acc {
      Some(v) => v.values[i * 3 + 1]
      None => 1.0
    }
    let sz = match s_acc {
      Some(v) => v.values[i * 3 + 2]
      None => 1.0
    }
    @math.compose_mat4_into_buffer(
      matrices,
      i * 16,
      tx,
      ty,
      tz,
      qx,
      qy,
      qz,
      qw,
      sx,
      sy,
      sz,
    )
  }
  Some(matrices)
}

///|
fn apply_gpu_instancing(self : AssetBuildState) -> Unit raise GltfError {
  for node_idx in active_node_indices(self.doc) {
    let node = json_entry_obj(self.doc, "nodes", node_idx)
    match field_obj_opt(node, "extensions") {
      None => ()
      Some(ext) =>
        match field_obj_opt(ext, "EXT_mesh_gpu_instancing") {
          None => ()
          Some(inst) =>
            match self.node_meshes.get(node_idx) {
              None => ()
              Some(meshes) =>
                if meshes.length() > 0 {
                  match field_obj_opt(inst, "attributes") {
                    None => ()
                    Some(attrs) =>
                      match instancing_matrices(self.doc, node_idx, attrs) {
                        None => ()
                        Some(matrices) => {
                          let count = matrices.length() / 16
                          for mesh in meshes {
                            @core.set_thin_instances(mesh, matrices, count) catch {
                              err =>
                                raise GltfError::Resource(
                                  @core.decode_error(err),
                                )
                            }
                            try! @core.enable_thin_instance_world_bounds(mesh)
                          }
                        }
                      }
                  }
                }
            }
        }
    }
  }
}

///|
fn apply_node_visibility(self : AssetBuildState) -> Unit raise GltfError {
  for node_idx in active_node_indices(self.doc) {
    let node = json_entry_obj(self.doc, "nodes", node_idx)
    let hidden = match field_obj_opt(node, "extensions") {
      None => false
      Some(ext) =>
        match field_obj_opt(ext, "KHR_node_visibility") {
          None => false
          Some(vis) =>
            match field_bool_opt(vis, "visible") {
              Some(v) => !v
              None => false
            }
        }
    }
    if hidden {
      @core.set_mesh_visible(self.node_map.get(node_idx).unwrap(), false)
    }
  }
}

///|
fn parse_light_color(def : Map[String, Json]) -> @math.Color3 raise GltfError {
  match def.get("color") {
    Some(v) => color3_of_value(v, "light.color")
    None => { r: 1.0, g: 1.0, b: 1.0, }
  }
}

///|
fn build_punctual_lights(
  self : AssetBuildState,
) -> Array[@core.SceneEntity] raise GltfError {
  let defs : Array[Json] = match self.doc.json.get("extensions") {
    Some(Json::Object(ext)) =>
      match ext.get("KHR_lights_punctual") {
        Some(Json::Object(k)) =>
          match k.get("lights") {
            Some(Json::Array(items)) => items
            Some(_) =>
              raise gltf_fail(
                "glTF: KHR_lights_punctual.lights must be an array",
              )
            None => []
          }
        Some(_) =>
          raise gltf_fail("glTF: KHR_lights_punctual must be an object")
        None => []
      }
    _ => []
  }
  if defs.length() == 0 {
    return []
  }
  let lights : Array[@core.SceneEntity] = []
  let mut light_node_count = 0
  let light_indices : Array[(Int32, Int32)] = []
  for node_idx in active_node_indices(self.doc) {
    let node = json_entry_obj(self.doc, "nodes", node_idx)
    let light_idx = match field_obj_opt(node, "extensions") {
      None => None
      Some(ext) =>
        match field_obj_opt(ext, "KHR_lights_punctual") {
          None => None
          Some(l) => field_index_opt(l, "light")
        }
    }
    match light_idx {
      None => ()
      Some(idx) => {
        light_node_count += 1
        light_indices.push((node_idx, idx))
      }
    }
  }
  if light_node_count > @core.max_lights() {
    try! @core.set_max_lights(light_node_count)
  }
  for pair in light_indices {
    let node_idx = pair.0
    let light_idx = pair.1
    if light_idx < 0 || light_idx >= defs.length() {
      raise gltf_fail("glTF: KHR_lights_punctual light index out of range")
    }
    let def = as_object(defs[light_idx], "light definition")
    let kind = match field_str_opt(def, "type") {
      Some(t) => t
      None => raise gltf_fail("glTF: light missing type")
    }
    let color = parse_light_color(def)
    let intensity = match def.get("intensity") {
      Some(Json::Number(n, ..)) => n
      Some(_) => raise gltf_fail("glTF: light.intensity must be numeric")
      None => 1.0
    }
    let range = match def.get("range") {
      Some(Json::Number(n, ..)) => n
      Some(_) => raise gltf_fail("glTF: light.range must be numeric")
      None => 1.7976931348623157e308
    }
    let parent = self.node_map.get(node_idx).unwrap()
    let provider : &@core.IWorldMatrixProvider = parent
    let c = color
    match kind {
      "point" => {
        let pl = @core.create_point_light(
          { x: 0.0, y: 0.0, z: 0.0, },
          intensity~,
        )
        pl.set_diffuse(c)
        pl.set_specular(c)
        pl.set_range(range)
        pl.set_parent(Some(provider))
        lights.push(@core.SceneEntity::Light(@core.Light::Point(pl)))
      }
      "directional" => {
        let dl = @core.create_directional_light(
          { x: 0.0, y: 0.0, z: -1.0, },
          intensity~,
        )
        dl.set_diffuse(c)
        dl.set_specular(c)
        dl.set_parent(Some(provider))
        lights.push(@core.SceneEntity::Light(@core.Light::Directional(dl)))
      }
      "spot" => {
        let outer = match field_obj_opt(def, "spot") {
          Some(spot) =>
            match spot.get("outerConeAngle") {
              Some(Json::Number(n, ..)) => n
              Some(_) =>
                raise gltf_fail("glTF: spot.outerConeAngle must be numeric")
              None => @cmath.PI / 4.0
            }
          None => @cmath.PI / 4.0
        }
        let sl = @core.create_spot_light(
          { x: 0.0, y: 0.0, z: 0.0, },
          { x: 0.0, y: 0.0, z: -1.0, },
          outer * 2.0,
          1.0,
          intensity~,
        )
        sl.set_diffuse(c)
        sl.set_specular(c)
        sl.set_range(range)
        sl.set_parent(Some(provider))
        lights.push(@core.SceneEntity::Light(@core.Light::Spot(sl)))
      }
      _ => raise gltf_fail("glTF: invalid light type " + kind)
    }
  }
  lights
}

///|
fn used_material_texture(
  used : Array[@gpu.Texture],
  candidate : @gpu.Texture,
) -> Bool {
  for tex in used {
    if physical_equal(tex, candidate) {
      return true
    }
  }
  false
}

///|
fn collect_used_material_textures(
  materials : Map[Int32, @material.Material],
) -> Array[@gpu.Texture] {
  let used : Array[@gpu.Texture] = []
  for _, material in materials {
    let props = @material.as_pbr_material(material).unwrap()
    let slots = [
      props.base_color_texture,
      props.orm_texture,
      props.normal_texture,
      props.emissive_texture,
      props.occlusion_texture,
    ]
    for slot in slots {
      match slot {
        Some(tex) => used.push(tex.texture)
        None => ()
      }
    }
  }
  used
}

///|
fn prune_unused_image_textures(
  textures : Map[String, @texture.Texture2D],
  used : Array[@gpu.Texture],
) -> Unit {
  let unused : Array[(String, @texture.Texture2D)] = []
  for key, tex in textures {
    if !used_material_texture(used, tex.texture) {
      unused.push((key, tex))
    }
  }
  for entry in unused {
    let _ = @texture.release_texture(entry.1)
    let _ = textures.remove(entry.0)
  }
}

///|
fn prune_unused_composites(
  composites : Map[Int32, @texture.Texture2D],
  used : Array[@gpu.Texture],
) -> Unit {
  let unused : Array[(Int32, @texture.Texture2D)] = []
  for key, tex in composites {
    if !used_material_texture(used, tex.texture) {
      unused.push((key, tex))
    }
  }
  for entry in unused {
    let _ = @texture.release_texture(entry.1)
    let _ = composites.remove(entry.0)
  }
}

///|
/// Builds a moonbaby `AssetContainer` from a resolved document and uploaded
/// textures. `textures` is keyed by the keys in `GltfImageRequest.key`;
/// `orm_composites` is keyed by material index.
pub fn build_gltf_asset(
  engine : @core.EngineContext,
  doc : GltfDocument,
  textures : Map[String, @texture.Texture2D],
  orm_composites : Map[Int32, @texture.Texture2D],
) -> @core.AssetContainer raise GltfError {
  if !doc.resolved_buffers {
    raise GltfError::Resource("glTF: buffers have not been resolved")
  }
  validate_gltf_extensions(doc)
  let worlds = compute_world_matrices(doc)
  let state = AssetBuildState::{
    doc,
    engine,
    textures,
    orm_composites,
    worlds,
    materials: Map([]),
    geometries: Map([]),
    node_map: Map([]),
    node_meshes: Map([]),
    created_meshes: [],
    interleave_pool: Map([]),
  }
  errdefer (for mesh in state.created_meshes {
    @core.release_mesh_gpu_for_loader(mesh, engine)
  })
  let root = @core.create_transform_node("__root__", sx=-1.0)
  for root_idx in default_scene_roots(doc) {
    let child = AssetBuildState::build_node(state, root_idx)
    let child_node : &@core.SceneNode = child
    root.children().push(child_node)
  }
  apply_node_visibility(state)
  apply_gpu_instancing(state)
  let animation_groups = build_gltf_animation_groups(state)
  let entities : Array[@core.SceneEntity] = [@core.SceneEntity::Transform(root)]
  for light_entity in build_punctual_lights(state) {
    entities.push(light_entity)
  }
  let used = collect_used_material_textures(state.materials)
  prune_unused_image_textures(textures, used)
  prune_unused_composites(orm_composites, used)
  @core.AssetContainer::{ entities, animation_groups, }
}
