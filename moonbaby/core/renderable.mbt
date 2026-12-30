// Internal scene renderable model (upstream renderable/material-group build
// state, simplified to the S4 Standard/PBR families).

///|
const RENDERABLE_STANDARD : Int32 = 0

///|
const RENDERABLE_PBR : Int32 = 1

///|
priv struct Renderable {
  id : Int32
  mesh : Mesh
  seq : Int32
  mut material : @material.Material
  mut kind : Int32
  mut features : Int32
  mut features2 : Int32
  mut transparent : Bool
  mut order : Int32
  mut generation : Int32
}

///|
fn renderable_kind_and_transparent(
  material : @material.Material,
  features : Int32,
) -> (Int32, Bool) {
  match material {
    @material.Material::Standard(_) =>
      (
        RENDERABLE_STANDARD,
        (features & @material.STD_MATERIAL_ALPHA_BLEND) != 0,
      )
    @material.Material::Pbr(_) =>
      (RENDERABLE_PBR, (features & @material.PBR_HAS_ALPHA_BLEND) != 0)
  }
}

///|
fn apply_material_to_renderable(
  renderable : Renderable,
  material : @material.Material,
) -> Unit {
  let feats = @material.material_features(material)
  let (kind, transparent) = renderable_kind_and_transparent(
    material,
    feats.features,
  )
  renderable.material = material
  renderable.kind = kind
  renderable.features = feats.features
  renderable.features2 = feats.features2
  renderable.transparent = transparent
  renderable.order = if transparent { 150 } else { 100 }
  renderable.generation = renderable.generation + 1
}

///|
fn build_renderable(
  mesh : Mesh,
  material : @material.Material,
  seq : Int32,
) -> Renderable {
  let renderable = Renderable::{
    id: next_entity_id(),
    mesh,
    seq,
    material,
    kind: RENDERABLE_STANDARD,
    features: 0,
    features2: 0,
    transparent: false,
    order: 100,
    generation: 0,
  }
  apply_material_to_renderable(renderable, material)
  renderable
}

///|
fn renderable_order_compare(a : Renderable, b : Renderable) -> Int32 {
  if a.order != b.order {
    a.order - b.order
  } else if a.seq != b.seq {
    a.seq - b.seq
  } else {
    0
  }
}

///|
/// Rebuilds a renderable list from a mesh list: updates existing entries in
/// place when a mesh's material changes, drops removed meshes, adds new ones,
/// and returns the list stably sorted by (order, sequence).
fn sync_renderable_list(
  existing : Array[Renderable],
  meshes : Array[Mesh],
  seq_counter : Ref[Int32],
) -> Array[Renderable] {
  let result : Array[Renderable] = []
  let seen_meshes : Array[Int32] = []
  for mesh in meshes {
    if mesh.disposed || seen_meshes.contains(mesh.id) {
      continue
    }
    seen_meshes.push(mesh.id)
    match mesh.material {
      None => ()
      Some(material) => {
        let mut found : Renderable? = None
        for entry in existing {
          if entry.mesh.id == mesh.id {
            found = Some(entry)
          }
        }
        match found {
          Some(entry) => {
            if !@material.materials_equal(entry.material, material) {
              apply_material_to_renderable(entry, material)
            }
            result.push(entry)
          }
          None => {
            let seq = seq_counter.val
            seq_counter.val = seq + 1
            result.push(build_renderable(mesh, material, seq))
          }
        }
      }
    }
  }
  result.sort_by(renderable_order_compare)
  result
}

///|
/// Rebuilds `scene.renderables` from `scene.meshes` (upstream buildScene's
/// material-group pass for the S4 families).
fn SceneContext::sync_renderables(self : SceneContext) -> Unit {
  let counter = Ref::{ val: self.next_renderable_seq, }
  let result = sync_renderable_list(self.renderables, self.meshes, counter)
  self.next_renderable_seq = counter.val
  self.renderables.clear()
  for r in result {
    self.renderables.push(r)
  }
}

///|
/// Current light path for a scene: (mode 0 = none / 1 = single / 2 = multi,
/// single light type string when mode is 1).
fn light_config(scene : SceneContext) -> (Int32, String) {
  let count = scene.lights.length()
  if count == 0 {
    (0, "")
  } else if count == 1 {
    (1, scene.lights[0].light_type())
  } else {
    (2, "")
  }
}

///|
fn variant_key(
  kind : Int32,
  features : Int32,
  features2 : Int32,
  light_mode : Int32,
  single_light_type : String,
  max_lights : Int32,
  scene_features : Int32,
) -> String {
  (if kind == RENDERABLE_PBR { "pbr" } else { "standard" }) +
  ":" +
  features.to_string() +
  ":" +
  features2.to_string() +
  ":" +
  light_mode.to_string() +
  ":" +
  single_light_type +
  ":" +
  max_lights.to_string() +
  // Only PBR shaders bake scene environment/tone-mapping features. Keeping
  // Standard keys stable avoids rebuilding unaffected Standard draws.
  (if kind == RENDERABLE_PBR && scene_features != 0 {
    ":sf" + scene_features.to_string()
  } else {
    ""
  })
}
