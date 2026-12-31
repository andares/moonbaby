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
  mut mesh_features : Int32
  mut uv2_mask : Int32
  mut transparent : Bool
  mut order : Int32
  mut generation : Int32
  mut light_indices : Array[Int32]
  mut shadow_slots : Array[@material.ShadowSlot]
  mut light_mode : Int32
  mut single_light_type : String
}

///|
fn mesh_features_of(mesh : Mesh) -> Int32 {
  let mut f = 0
  match mesh.gpu.tangents {
    Some(_) => f = f | @material.MSH_HAS_TANGENTS
    None => ()
  }
  match mesh.skeleton {
    Some(skeleton) =>
      if mesh.thin_instances is None {
        f = f | @material.MSH_HAS_SKELETON
        if skeleton.has_eight_influences() {
          f = f | @material.MSH_HAS_SKELETON_8
        }
      }
    None => ()
  }
  match mesh.morph_targets {
    Some(_) => f = f | @material.MSH_HAS_MORPH_TARGETS
    None => ()
  }
  match mesh.thin_instances {
    Some(ti) => {
      f = f | @material.MSH_HAS_THIN_INSTANCES
      match ti.colors {
        Some(_) => f = f | @material.MSH_HAS_INSTANCE_COLOR
        None => ()
      }
    }
    None => ()
  }
  match mesh.gpu.colors {
    Some(_) => f = f | @material.MSH_HAS_VERTEX_COLOR
    None => ()
  }
  match mesh.gpu.uvs2 {
    Some(_) => f = f | @material.MSH_HAS_UV2
    None => ()
  }
  if mesh.receive_shadows() {
    f = f | @material.MSH_RECEIVE_SHADOWS
  }
  if mesh.flat_normal {
    f = f | @material.MSH_FLAT_NORMAL
  }
  if mesh.mirrored {
    f = f | @material.MSH_REVERSE_WINDING
  }
  if mesh.topology != 0 {
    f = f | (mesh.topology << @material.MSH_TOPOLOGY_SHIFT)
    if mesh.topology > 2 && mesh.gpu.index_format == @gpu.IndexFormat::Uint32 {
      f = f | @material.MSH_INDEX_U32
    }
  }
  f
}

///|
fn renderable_kind_and_transparent(
  renderable : Renderable,
  material : @material.Material,
  features : Int32,
) -> (Int32, Bool) {
  let mesh = renderable.mesh
  match material {
    @material.Material::Standard(_) => {
      let color_alpha = mesh.has_vertex_alpha() &&
        (renderable.mesh_features & @material.MSH_HAS_INSTANCE_COLOR) != 0
      (
        RENDERABLE_STANDARD,
        (features & @material.STD_MATERIAL_ALPHA_BLEND) != 0 || color_alpha,
      )
    }
    @material.Material::Pbr(_) =>
      (RENDERABLE_PBR, (features & @material.PBR_HAS_ALPHA_BLEND) != 0)
  }
}

///|
fn apply_material_to_renderable(
  renderable : Renderable,
  material : @material.Material,
  scene? : SceneContext,
  recompute_selection? : Bool,
) -> Unit {
  let feats = @material.material_features(material)
  renderable.mesh_features = mesh_features_of(renderable.mesh)
  let refresh = recompute_selection.unwrap_or(true)
  if refresh {
    let selection = match scene {
      Some(s) => mesh_light_indices(s, renderable.mesh)
      None => []
    }
    renderable.light_indices = selection
    let slots : Array[@material.ShadowSlot] = []
    if renderable.mesh.receive_shadows() {
      match scene {
        Some(s) =>
          for index in selection {
            match s.lights[index].shadow_generator() {
              Some(sg) => {
                let kind = match sg.kind {
                  Omni => @material.SHADOW_OMNI
                  Pcf => @material.SHADOW_PCF
                  Esm => @material.SHADOW_ESM
                }
                slots.push(@material.ShadowSlot::new(index, kind))
              }
              None => ()
            }
          }
        None => ()
      }
    }
    renderable.shadow_slots = slots
    renderable.light_mode = if selection.length() == 0 {
      0
    } else if selection.length() == 1 && slots.length() == 0 {
      1
    } else {
      2
    }
    renderable.single_light_type = match scene {
      Some(s) =>
        if selection.length() == 1 {
          s.lights[selection[0]].light_type()
        } else {
          ""
        }
      None => ""
    }
  }
  let (kind, transparent) = renderable_kind_and_transparent(
    renderable,
    material,
    feats.features,
  )
  renderable.material = material
  renderable.kind = kind
  renderable.features = feats.features
  renderable.features2 = feats.features2
  renderable.uv2_mask = match material {
    @material.Material::Pbr(props) => @material.pbr_uv2_mask(props)
    @material.Material::Standard(_) => 0
  }
  renderable.transparent = transparent
  renderable.order = if transparent { 150 } else { 100 }
  renderable.generation = renderable.generation + 1
}

///|
fn build_renderable(
  mesh : Mesh,
  material : @material.Material,
  seq : Int32,
  scene? : SceneContext,
) -> Renderable {
  let renderable = Renderable::{
    id: next_entity_id(),
    mesh,
    seq,
    material,
    kind: RENDERABLE_STANDARD,
    features: 0,
    features2: 0,
    mesh_features: 0,
    uv2_mask: 0,
    transparent: false,
    order: 100,
    generation: 0,
    light_indices: [],
    shadow_slots: [],
    light_mode: 0,
    single_light_type: "",
  }
  apply_material_to_renderable(renderable, material, scene?)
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
  scene? : SceneContext,
  force_selection? : Bool,
) -> Array[Renderable] {
  let refresh = force_selection.unwrap_or(false)
  let result : Array[Renderable] = []
  let seen_meshes : Array[Int32] = []
  for mesh in meshes {
    if mesh.disposed || seen_meshes.contains(mesh.entity_id) {
      continue
    }
    seen_meshes.push(mesh.entity_id)
    match mesh.material {
      None => ()
      Some(material) => {
        let mut found : Renderable? = None
        for entry in existing {
          if entry.mesh.entity_id == mesh.entity_id {
            found = Some(entry)
          }
        }
        match found {
          Some(entry) => {
            let next_mesh_features = mesh_features_of(mesh)
            let (_, next_transparent) = renderable_kind_and_transparent(
              entry,
              material,
              entry.features,
            )
            let mut selection_changed = false
            if refresh {
              let next = match scene {
                Some(s) => mesh_light_indices(s, mesh)
                None => []
              }
              selection_changed = next.length() != entry.light_indices.length()
              if !selection_changed {
                for i, v in next {
                  if entry.light_indices[i] != v {
                    selection_changed = true
                  }
                }
              }
            }
            if refresh ||
              !@material.materials_equal(entry.material, material) ||
              entry.mesh_features != next_mesh_features ||
              entry.transparent != next_transparent ||
              selection_changed {
              apply_material_to_renderable(
                entry,
                material,
                scene?,
                recompute_selection=refresh || selection_changed,
              )
            }
            result.push(entry)
          }
          None => {
            let seq = seq_counter.val
            seq_counter.val = seq + 1
            result.push(build_renderable(mesh, material, seq, scene?))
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
fn SceneContext::sync_renderables(
  self : SceneContext,
  force_selection? : Bool,
) -> Unit {
  let counter = Ref::{ val: self.next_renderable_seq, }
  let result = sync_renderable_list(
    self.renderables,
    self.meshes,
    counter,
    scene=self,
    force_selection=force_selection.unwrap_or(false),
  )
  self.next_renderable_seq = counter.val
  self.renderables.clear()
  for r in result {
    self.renderables.push(r)
  }
}

///|
/// Current light path for a scene: (mode 0 = none / 1 = single / 2 = multi,
/// single light type string when mode is 1).

///|
fn packing_key(mesh : Mesh) -> String {
  fn pack(p : AttributePacking?) -> String {
    match p {
      Some(v) => v.stride.to_string() + "," + v.offset.to_string()
      None => "-"
    }
  }
  let base = pack(mesh.gpu.position_packing) +
    "/" +
    pack(mesh.gpu.normal_packing) +
    "/" +
    pack(mesh.gpu.uv_packing)
  if mesh.gpu.tangent_packing is None &&
    mesh.gpu.uvs2_packing is None &&
    mesh.gpu.colors_packing is None {
    base
  } else {
    base +
    "/" +
    pack(mesh.gpu.tangent_packing) +
    "/" +
    pack(mesh.gpu.uvs2_packing) +
    "/" +
    pack(mesh.gpu.colors_packing)
  }
}

///|
fn variant_key(
  kind : Int32,
  features : Int32,
  features2 : Int32,
  mesh_features : Int32,
  uv2_mask : Int32,
  packing : String,
  light_mode : Int32,
  single_light_type : String,
  max_lights : Int32,
  scene_features : Int32,
  shadow_key : String,
) -> String {
  (if kind == RENDERABLE_PBR { "pbr" } else { "standard" }) +
  ":" +
  features.to_string() +
  ":" +
  features2.to_string() +
  (if mesh_features != 0 || uv2_mask != 0 || packing != "-/-/-" {
    ":mf" +
    mesh_features.to_string() +
    ":" +
    uv2_mask.to_string() +
    ":" +
    packing
  } else {
    ""
  }) +
  ":" +
  light_mode.to_string() +
  ":" +
  single_light_type +
  ":" +
  max_lights.to_string() +
  // Only PBR shaders bake scene environment/tone-mapping features.
  (if kind == RENDERABLE_PBR && scene_features != 0 {
    ":sf" + scene_features.to_string()
  } else {
    ""
  }) +
  (if kind != RENDERABLE_PBR &&
    (mesh_features & @material.MSH_HAS_SKELETON) != 0 &&
    @material.standard_skeleton_is_enabled() {
    ":stdsk"
  } else {
    ""
  }) +
  (if shadow_key.length() > 0 { ":sh" + shadow_key } else { "" })
}
