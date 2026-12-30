// Per-mesh LightBase include/exclude selection.

///|
fn array_contains_mesh(items : Array[Mesh]?, mesh : Mesh) -> Bool {
  match items {
    Some(list) => {
      for item in list {
        if item.entity_id == mesh.entity_id {
          return true
        }
      }
      false
    }
    None => false
  }
}

///|
fn light_affects_mesh(light : Light, mesh : Mesh) -> Bool {
  let base = light.base()
  let excluded = array_contains_mesh(base.excluded_meshes, mesh)
  match base.included_only_meshes {
    Some(list) =>
      if list.length() > 0 {
        return array_contains_mesh(Some(list), mesh) && !excluded
      }
    None => ()
  }
  if excluded {
    return false
  }
  match base.included_only_mesh_ids {
    Some(ids) =>
      if ids.length() > 0 {
        return match mesh.id {
          Some(id) => ids.contains(id)
          None => false
        }
      }
    None => ()
  }
  match mesh.id {
    Some(id) =>
      match base.excluded_mesh_ids {
        Some(ids) => !ids.contains(id)
        None => true
      }
    None => true
  }
}

///|
fn mesh_light_indices(scene : SceneContext, mesh : Mesh) -> Array[Int32] {
  let out : Array[Int32] = []
  let max = max_lights()
  for index, light in scene.lights {
    if out.length() >= max {
      break
    }
    if light_affects_mesh(light, mesh) {
      out.push(index)
    }
  }
  out
}
