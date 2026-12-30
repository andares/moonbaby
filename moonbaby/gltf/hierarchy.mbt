// glTF node hierarchy, transforms and primitive collection (pure).

///|
fn vec3_field(
  obj : Map[String, Json],
  key : String,
  defaults : (Double, Double, Double),
) -> (Double, Double, Double) raise GltfError {
  match field_arr_opt(obj, key) {
    Some(a) => {
      if a.length() != 3 {
        raise gltf_fail("glTF: " + key + " must have 3 components")
      }
      (as_number(a[0], key), as_number(a[1], key), as_number(a[2], key))
    }
    None => defaults
  }
}

///|
fn vec4_field(
  obj : Map[String, Json],
  key : String,
  defaults : (Double, Double, Double, Double),
) -> (Double, Double, Double, Double) raise GltfError {
  match field_arr_opt(obj, key) {
    Some(a) => {
      if a.length() != 4 {
        raise gltf_fail("glTF: " + key + " must have 4 components")
      }
      (
        as_number(a[0], key),
        as_number(a[1], key),
        as_number(a[2], key),
        as_number(a[3], key),
      )
    }
    None => defaults
  }
}

///|
fn node_local_matrix(node : Map[String, Json]) -> @math.Mat4 raise GltfError {
  match field_arr_opt(node, "matrix") {
    Some(a) => {
      if a.length() != 16 {
        raise gltf_fail("glTF: node.matrix must have 16 components")
      }
      let out = @math.create_identity_mat4()
      for i in 0..<16 {
        out[i] = as_number(a[i], "node.matrix")
      }
      out
    }
    None => {
      let (tx, ty, tz) = vec3_field(node, "translation", (0.0, 0.0, 0.0))
      let (qx, qy, qz, qw) = vec4_field(node, "rotation", (0.0, 0.0, 0.0, 1.0))
      let (sx, sy, sz) = vec3_field(node, "scale", (1.0, 1.0, 1.0))
      @math.compose_mat4(tx, ty, tz, qx, qy, qz, qw, sx, sy, sz)
    }
  }
}

///|
fn node_children(node : Map[String, Json]) -> Array[Int32] raise GltfError {
  match field_arr_opt(node, "children") {
    Some(a) => {
      let out : Array[Int32] = []
      for i, item in a {
        out.push(as_int(item, "children[" + i.to_string() + "]"))
      }
      out
    }
    None => []
  }
}

///|
/// Parent index map (`-1` root). Repeated children overwrite as upstream.
fn build_parent_map(doc : GltfDocument) -> Array[Int32] raise GltfError {
  let nodes_json = json_entry(doc, "nodes")
  let parents = Array::makei(nodes_json.length(), fn(_) { -1 })
  for i in 0..<nodes_json.length() {
    let node = as_object(nodes_json[i], "nodes[" + i.to_string() + "]")
    for child in node_children(node) {
      if child >= 0 && child < nodes_json.length() {
        parents[child] = i
      } else {
        raise gltf_fail("glTF: node child index out of range")
      }
    }
  }
  parents
}

///|
let mat4_identity_rh_root : @math.Mat4 = [
  -1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0,
]

///|
fn compute_node_world(
  doc : GltfDocument,
  node_idx : Int32,
  parent_map : Array[Int32],
  cache : Array[@math.Mat4?],
  visiting : Array[Bool],
) -> @math.Mat4 raise GltfError {
  if node_idx < 0 || node_idx >= parent_map.length() {
    raise gltf_fail("glTF: node index out of range")
  }
  match cache[node_idx] {
    Some(m) => return m
    None => ()
  }
  if visiting[node_idx] {
    raise gltf_fail("glTF: node hierarchy cycle")
  }
  visiting[node_idx] = true
  let node = json_entry_obj(doc, "nodes", node_idx)
  let local_m = node_local_matrix(node)
  let parent_idx = parent_map[node_idx]
  let world = if parent_idx < 0 {
    @math.multiply_mat4(mat4_identity_rh_root, local_m)
  } else {
    let parent = compute_node_world(
      doc, parent_idx, parent_map, cache, visiting,
    )
    @math.multiply_mat4(parent, local_m)
  }
  visiting[node_idx] = false
  cache[node_idx] = Some(world)
  world
}

///|
/// Computes world matrices for every glTF node. The synthetic root mirrors
/// upstream's RH→LH `(-1,1,1)` scaling.
pub fn compute_world_matrices(
  doc : GltfDocument,
) -> Array[@math.Mat4] raise GltfError {
  let nodes = json_entry(doc, "nodes")
  let parent_map = build_parent_map(doc)
  let cache : Array[@math.Mat4?] = Array::makei(nodes.length(), fn(_) { None })
  let visiting = Array::make(nodes.length(), false)
  let out : Array[@math.Mat4] = []
  for i in 0..<nodes.length() {
    out.push(compute_node_world(doc, i, parent_map, cache, visiting).copy())
  }
  out
}

///|
fn default_scene_roots(doc : GltfDocument) -> Array[Int32] raise GltfError {
  let scenes = json_entry(doc, "scenes")
  if scenes.length() == 0 {
    return []
  }
  let scene_idx = field_int_opt(doc.json, "scene").unwrap_or(0)
  if scene_idx < 0 || scene_idx >= scenes.length() {
    raise gltf_fail("glTF: default scene index out of range")
  }
  let scene = as_object(scenes[scene_idx], "scene")
  match field_arr_opt(scene, "nodes") {
    Some(items) => {
      let out : Array[Int32] = []
      for i, item in items {
        out.push(as_int(item, "scene.nodes[" + i.to_string() + "]"))
      }
      out
    }
    None => []
  }
}

///|
/// Returns active node indices in selected-scene traversal order.
pub fn active_node_indices(doc : GltfDocument) -> Array[Int32] raise GltfError {
  let nodes_json = json_entry(doc, "nodes")
  let roots = default_scene_roots(doc)
  let seen = FixedArray::make(nodes_json.length(), false)
  let out : Array[Int32] = []
  fn visit(idx : Int32) -> Unit raise GltfError {
    if idx < 0 || idx >= nodes_json.length() {
      raise gltf_fail("glTF: active node index out of range")
    }
    if seen[idx] {
      return
    }
    seen[idx] = true
    out.push(idx)
    let node = as_object(nodes_json[idx], "nodes[" + idx.to_string() + "]")
    for child in node_children(node) {
      visit(child)
    }
  }
  for r in roots {
    visit(r)
  }
  out
}

///|
fn primitive_data_for_node(
  doc : GltfDocument,
  node_idx : Int32,
  world_matrix : @math.Mat4,
) -> Array[GltfPrimitiveData] raise GltfError {
  let node = json_entry_obj(doc, "nodes", node_idx)
  match field_index_opt(node, "mesh") {
    None => []
    Some(mesh_idx) => {
      let mesh = json_entry_obj(doc, "meshes", mesh_idx)
      let primitives = required_arr(mesh, "primitives")
      let out : Array[GltfPrimitiveData] = []
      for p_idx, primitive_json in primitives {
        let primitive = as_object(
          primitive_json,
          "meshes[" +
          mesh_idx.to_string() +
          "].primitives[" +
          p_idx.to_string() +
          "]",
        )
        out.push(
          extract_primitive(
            doc, node_idx, mesh_idx, p_idx, primitive, world_matrix,
          ),
        )
      }
      out
    }
  }
}

///|
/// Extracts static primitives for the active scene in upstream traversal order.
pub fn extract_scene_primitives(
  doc : GltfDocument,
) -> Array[GltfPrimitiveData] raise GltfError {
  let active = active_node_indices(doc)
  let worlds = compute_world_matrices(doc)
  let out : Array[GltfPrimitiveData] = []
  for node_idx in active {
    let primitives = primitive_data_for_node(doc, node_idx, worlds[node_idx])
    for p in primitives {
      out.push(p)
    }
  }
  out
}

///|
/// Returns node names, using upstream's `node_<index>` fallback.
pub fn node_name(
  doc : GltfDocument,
  node_idx : Int32,
) -> String raise GltfError {
  let node = json_entry_obj(doc, "nodes", node_idx)
  match field_str_opt(node, "name") {
    Some(name) => name
    None => "node_" + node_idx.to_string()
  }
}

///|
/// Returns mesh names, using upstream's `gltf_mesh_<i>` fallback.
pub fn mesh_name(
  doc : GltfDocument,
  mesh_idx : Int32,
) -> String raise GltfError {
  let mesh = json_entry_obj(doc, "meshes", mesh_idx)
  match field_str_opt(mesh, "name") {
    Some(name) if name.length() > 0 => name
    _ => "gltf_mesh_" + mesh_idx.to_string()
  }
}
