// Loaded asset container (glTF / future loaders).

///|
pub(all) struct AssetContainer {
  entities : Array[SceneEntity]
  animation_groups : Array[AnimationGroup]
}

///|
fn collect_container_meshes(entity : SceneEntity, out : Array[Mesh]) -> Unit {
  match entity {
    SceneEntity::Container(container) =>
      for child in container.entities {
        collect_container_meshes(child, out)
      }
    SceneEntity::Mesh(mesh) => {
      let mut seen = false
      for existing in out {
        if existing.entity_id == mesh.entity_id {
          seen = true
        }
      }
      if !seen {
        out.push(mesh)
      }
    }
    SceneEntity::Transform(node) =>
      for child in node.children() {
        collect_container_meshes(child.as_entity(), out)
      }
    SceneEntity::Light(light) =>
      for child in light.as_node().children() {
        collect_container_meshes(child.as_entity(), out)
      }
    SceneEntity::Camera(camera) =>
      for child in camera.children {
        collect_container_meshes(child.as_entity(), out)
      }
    SceneEntity::Shadow(_) => ()
  }
}

///|
/// Flattens an `AssetContainer` entity tree to its renderable meshes.
pub fn get_container_meshes(container : AssetContainer) -> Array[Mesh] {
  let out : Array[Mesh] = []
  for entity in container.entities {
    collect_container_meshes(entity, out)
  }
  out
}
