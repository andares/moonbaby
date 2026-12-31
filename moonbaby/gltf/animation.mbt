// GlTF animation parsing (M1/M2/M5 node TRS path).

///|
fn gltf_sampler_accessor(
  doc : GltfDocument,
  accessor_idx : Int32,
) -> FixedArray[Double] raise GltfError {
  let vals = resolve_accessor(doc, accessor_idx)
  let out = FixedArray::make(vals.values.length(), 0.0)
  let scale = if !vals.normalized {
    1.0
  } else if vals.component_type == 5121 {
    1.0 / 255.0
  } else if vals.component_type == 5123 {
    1.0 / 65535.0
  } else if vals.component_type == 5120 {
    1.0 / 127.0
  } else if vals.component_type == 5122 {
    1.0 / 32767.0
  } else {
    1.0
  }
  for i, value in vals.values {
    out[i] = if vals.normalized &&
      vals.component_type != 5126 &&
      vals.component_type != 5125 {
      if (vals.component_type == 5120 || vals.component_type == 5122) &&
        value * scale < -1.0 {
        -1.0
      } else {
        value * scale
      }
    } else {
      value
    }
  }
  out
}

///|
fn gltf_interpolation_from_name(
  name : String,
) -> @core.AnimationInterpolation raise GltfError {
  match name {
    "LINEAR" => @core.AnimationInterpolation::Linear
    "STEP" => @core.AnimationInterpolation::Step
    "CUBICSPLINE" => @core.AnimationInterpolation::CubicSpline
    _ =>
      raise GltfError::Unsupported(
        "glTF: unsupported animation interpolation '" + name + "'",
      )
  }
}

///|
fn gltf_path_from_name(name : String) -> @core.AnimationPath? {
  match name {
    "translation" => Some(@core.AnimationPath::Translation)
    "rotation" => Some(@core.AnimationPath::Rotation)
    "scale" => Some(@core.AnimationPath::Scale)
    "weights" => Some(@core.AnimationPath::Weights)
    _ => None
  }
}

///|
fn gltf_node_names(doc : GltfDocument) -> Array[String?] raise GltfError {
  let out : Array[String?] = []
  let nodes = match doc.json.get("nodes") {
    Some(Json::Array(items)) => items
    Some(_) => raise gltf_fail("glTF: expected array for nodes")
    None => []
  }
  for item in nodes {
    let obj = as_object(item, "node")
    out.push(field_str_opt(obj, "name"))
  }
  out
}

///|
fn gltf_rest_nodes(doc : GltfDocument) -> Array[@core.NodeRest] raise GltfError {
  let parents = build_parent_map(doc)
  let out : Array[@core.NodeRest] = []
  let nodes = json_entry(doc, "nodes")
  for i, item in nodes {
    let node = as_object(item, "node")
    let has_matrix = node.get("matrix") is Some(_)
    let local_matrix = if has_matrix {
      Some(node_local_matrix(node))
    } else {
      None
    }
    let decomposed = match local_matrix {
      Some(matrix) => Some(@math.decompose_mat4(matrix))
      None => None
    }
    let (tx, ty, tz) = match decomposed {
      Some(d) => (d.translation.x, d.translation.y, d.translation.z)
      None => vec3_field(node, "translation", (0.0, 0.0, 0.0))
    }
    let (qx, qy, qz, qw) = match decomposed {
      Some(d) => (d.rotation.x, d.rotation.y, d.rotation.z, d.rotation.w)
      None => vec4_field(node, "rotation", (0.0, 0.0, 0.0, 1.0))
    }
    let (sx, sy, sz) = match decomposed {
      Some(d) => (d.scale.x, d.scale.y, d.scale.z)
      None => vec3_field(node, "scale", (1.0, 1.0, 1.0))
    }
    out.push(@core.NodeRest::{
      parent_idx: parents[i],
      matrix: local_matrix,
      tx,
      ty,
      tz,
      rx: qx,
      ry: qy,
      rz: qz,
      rw: qw,
      sx,
      sy,
      sz,
    })
  }
  out
}

///|
fn gltf_excluded_node_indices(
  doc : GltfDocument,
) -> Array[Int32] raise GltfError {
  let parents = build_parent_map(doc)
  let excluded : Array[Int32] = []
  let nodes = json_entry(doc, "nodes")
  // Skin joints are excluded from node-TRS writeback.
  match doc.json.get("skins") {
    Some(Json::Array(skins)) =>
      for skin_json in skins {
        let skin = as_object(skin_json, "skin")
        if skin.get("joints") is Some(Json::Array(joints)) {
          for joint in joints {
            let idx = as_int(joint, "skin.joint")
            if !excluded.contains(idx) {
              excluded.push(idx)
            }
          }
        }
      }
    Some(_) => raise gltf_fail("glTF: expected array for skins")
    None => ()
  }
  // Skinned-mesh nodes and all their ancestors are excluded.
  for i, node_json in nodes {
    let node = as_object(node_json, "node")
    if node.get("skin") is Some(_) {
      let mut current = i
      while current >= 0 {
        if !excluded.contains(current) {
          excluded.push(current)
        }
        current = parents[current]
      }
    }
  }
  excluded
}

///|
fn gltf_validate_sampler_input(input : AccessorValues) -> Unit raise GltfError {
  if input.components != 1 || input.count <= 0 {
    raise gltf_fail("glTF: animation input must be a non-empty SCALAR accessor")
  }
  let mut previous = 0.0
  for i, value in input.values {
    if !value.is_finite() || (i > 0 && value < previous) {
      raise gltf_fail(
        "glTF: animation input times must be finite and monotonically increasing",
      )
    }
    previous = value
  }
}

///|
fn gltf_morph_count_for_animation_node(
  state : AssetBuildState,
  node_idx : Int32,
) -> Int32? {
  match state.node_meshes.get(node_idx) {
    Some(meshes) =>
      for mesh in meshes {
        match @core.Mesh::morph_targets(mesh) {
          Some(morph) => return Some(morph.count)
          None => ()
        }
      }
    None => ()
  }
  None
}

///|
fn gltf_validate_animation_channel(
  state : AssetBuildState,
  channel : @core.AnimationChannel,
  input : AccessorValues,
  output : AccessorValues,
  interpolation : @core.AnimationInterpolation,
) -> Unit raise GltfError {
  let arity = match channel.path {
    Translation | Scale => 3
    Rotation => 4
    Weights =>
      match gltf_morph_count_for_animation_node(state, channel.node_idx) {
        Some(count) => count
        None => return
      }
  }
  if channel.path == Weights {
    if output.components != 1 {
      raise gltf_fail("glTF: morph weight animation output must be SCALAR")
    }
  } else if output.components != arity {
    raise gltf_fail(
      "glTF: animation output has the wrong component count for its target path",
    )
  }
  let multiplier = match interpolation {
    CubicSpline => 3
    _ => 1
  }
  let expected = input.count * arity * multiplier
  if output.values.length() != expected ||
    output.count * output.components != expected {
    raise gltf_fail(
      "glTF: animation output length does not match its sampler input and interpolation",
    )
  }
  for value in output.values {
    if !value.is_finite() {
      raise gltf_fail("glTF: animation output values must be finite")
    }
  }
}

///|
fn parse_gltf_animation_data(
  state : AssetBuildState,
) -> @core.GltfAnimationData? raise GltfError {
  let animations = match state.doc.json.get("animations") {
    Some(Json::Array(items)) => items
    Some(_) => raise gltf_fail("glTF: expected array for animations")
    None => return None
  }
  if animations.length() == 0 {
    return None
  }
  let clips : Array[@core.AnimationClip] = []
  for anim_json in animations {
    let anim = as_object(anim_json, "animation")
    let samplers : Array[@core.AnimationSampler] = []
    let sampler_inputs : Array[AccessorValues] = []
    let sampler_outputs : Array[AccessorValues] = []
    let sampler_list = match anim.get("samplers") {
      Some(Json::Array(items)) => items
      Some(_) => raise gltf_fail("glTF: expected array for animation.samplers")
      None => raise gltf_fail("glTF: animation missing samplers")
    }
    for s_json in sampler_list {
      let s = as_object(s_json, "sampler")
      let input_idx = match field_index_opt(s, "input") {
        Some(i) => i
        None => raise gltf_fail("glTF: sampler missing input")
      }
      let output_idx = match field_index_opt(s, "output") {
        Some(i) => i
        None => raise gltf_fail("glTF: sampler missing output")
      }
      let input_values = resolve_accessor(state.doc, input_idx)
      let output_values = resolve_accessor(state.doc, output_idx)
      gltf_validate_sampler_input(input_values)
      sampler_inputs.push(input_values)
      sampler_outputs.push(output_values)
      let input = gltf_sampler_accessor(state.doc, input_idx)
      let output = gltf_sampler_accessor(state.doc, output_idx)
      let interpolation = match field_str_opt(s, "interpolation") {
        Some(name) => gltf_interpolation_from_name(name)
        None => @core.AnimationInterpolation::Linear
      }
      samplers.push(@core.AnimationSampler::new(input, output, interpolation))
    }
    let channels : Array[@core.AnimationChannel] = []
    let channel_list = match anim.get("channels") {
      Some(Json::Array(items)) => items
      Some(_) => raise gltf_fail("glTF: expected array for animation.channels")
      None => []
    }
    for c_json in channel_list {
      let c = as_object(c_json, "channel")
      let sampler_idx = match field_index_opt(c, "sampler") {
        Some(i) => i
        None => raise gltf_fail("glTF: channel missing sampler")
      }
      if sampler_idx >= samplers.length() {
        raise gltf_fail("glTF: animation channel sampler index out of range")
      }
      let target = match c.get("target") {
        Some(Json::Object(m)) => m
        Some(_) => raise gltf_fail("glTF: expected object for channel.target")
        None => raise gltf_fail("glTF: channel missing target")
      }
      // KHR_animation_pointer channels are skipped in S8; required extension
      // validation already rejects required use, and optional use warns.
      let is_pointer = match target.get("extensions") {
        Some(Json::Object(ext)) => ext.get("KHR_animation_pointer") is Some(_)
        _ => false
      }
      if is_pointer {
        continue
      }
      let node_idx = match field_index_opt(target, "node") {
        Some(i) => i
        None => continue
      }
      let path_name = match field_str_opt(target, "path") {
        Some(p) => p
        None => continue
      }
      let path = match gltf_path_from_name(path_name) {
        Some(p) => p
        None => continue
      }
      channels.push({ sampler_idx, node_idx, path, })
    }
    for channel in channels {
      gltf_validate_animation_channel(
        state,
        channel,
        sampler_inputs[channel.sampler_idx],
        sampler_outputs[channel.sampler_idx],
        samplers[channel.sampler_idx].interpolation,
      )
    }
    let mut duration = 0.0
    for sampler in samplers {
      if sampler.input.length() > 0 {
        let last = sampler.input[sampler.input.length() - 1]
        if last > duration {
          duration = last
        }
      }
    }
    let metadata = match anim.get("extras") {
      Some(extras) => Some(extras)
      None => None
    }
    clips.push({
      name: field_str_opt(anim, "name").unwrap_or(""),
      channels,
      samplers,
      duration,
      start_time: None,
      frame_rate: None,
      metadata,
    })
  }
  let nodes = gltf_rest_nodes(state.doc)
  let node_targets : Array[@core.AnimationNodeTarget?] = []
  for i = 0; i < nodes.length(); i = i + 1 {
    match state.node_map.get(i) {
      Some(tn) => {
        let node_ref : &@core.SceneNode = tn
        node_targets.push(Some(@core.AnimationNodeTarget::new(node_ref)))
      }
      None => node_targets.push(None)
    }
  }
  let skeleton_bindings : Array[@core.SkeletonBinding] = []
  match state.doc.json.get("skins") {
    Some(Json::Array(_)) => {
      let nodes_json = match state.doc.json.get("nodes") {
        Some(Json::Array(items)) => items
        _ => []
      }
      for node_idx, node_json in nodes_json {
        let node = as_object(node_json, "node")
        match field_index_opt(node, "skin") {
          Some(skin_idx) =>
            match state.node_meshes.get(node_idx) {
              Some(meshes) => {
                let (joint_nodes, ibm, _bones) = gltf_skin_joints_and_ibm(
                  state.doc,
                  skin_idx,
                  if node_idx < state.worlds.length() {
                    state.worlds[node_idx]
                  } else {
                    @math.create_identity_mat4()
                  },
                  state.worlds,
                )
                let inv_mesh = @math.invert_mat4(
                  if node_idx < state.worlds.length() {
                    state.worlds[node_idx]
                  } else {
                    @math.create_identity_mat4()
                  },
                ).unwrap_or(@math.create_identity_mat4())
                for mesh in meshes {
                  match @core.Mesh::skeleton(mesh) {
                    Some(skeleton) =>
                      skeleton_bindings.push(
                        @core.SkeletonBinding::with_runtime(
                          joint_nodes,
                          ibm,
                          inv_mesh,
                          joint_nodes.length(),
                          skeleton,
                          mesh~,
                        ),
                      )
                    None => ()
                  }
                }
              }
              None => ()
            }
          None => ()
        }
      }
    }
    _ => ()
  }
  let morph_bindings : Array[@core.MorphBinding] = []
  for node_idx, meshes in state.node_meshes {
    for mesh in meshes {
      match @core.Mesh::morph_targets(mesh) {
        Some(morph) =>
          morph_bindings.push(
            @core.MorphBinding::with_runtime(
              node_idx,
              morph.count,
              morph,
              mesh~,
            ),
          )
        None => ()
      }
    }
  }
  Some(@core.GltfAnimationData::{
    clips,
    nodes,
    node_targets,
    excluded_node_indices: gltf_excluded_node_indices(state.doc),
    node_names: gltf_node_names(state.doc),
    skeletons: skeleton_bindings,
    morph_bindings,
  })
}

///|
fn build_gltf_animation_groups(
  state : AssetBuildState,
) -> Array[@core.AnimationGroup] raise GltfError {
  match parse_gltf_animation_data(state) {
    Some(data) => @core.create_animation_groups(data)
    None => []
  }
}
