// glTF skin extension extraction (S8).

///|
fn gltf_accessor_values_f32(
  doc : GltfDocument,
  index : Int32,
) -> FixedArray[Double] raise GltfError {
  let vals = resolve_accessor(doc, index)
  if !vals.normalized || vals.component_type == 5126 {
    return vals.values
  }
  let scale = if vals.component_type == 5121 {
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
  let out = FixedArray::make(vals.values.length(), 0.0)
  let signed = vals.component_type == 5120 || vals.component_type == 5122
  for i, v in vals.values {
    let scaled = v * scale
    out[i] = if signed && scaled < -1.0 { -1.0 } else { scaled }
  }
  out
}

///|
fn gltf_joint_attribute(
  doc : GltfDocument,
  attrs : Map[String, Json],
  name : String,
) -> FixedArray[Int32]? raise GltfError {
  match field_index_opt(attrs, name) {
    None => None
    Some(index) => {
      let vals = resolve_accessor(doc, index)
      if vals.components != 4 {
        raise gltf_fail("glTF: " + name + " must be VEC4")
      }
      let out = FixedArray::make(vals.count * 4, 0)
      for i, v in vals.values {
        out[i] = v.to_int()
      }
      Some(out)
    }
  }
}

///|
fn gltf_weight_attribute(
  doc : GltfDocument,
  attrs : Map[String, Json],
  name : String,
) -> FixedArray[Double]? raise GltfError {
  match field_index_opt(attrs, name) {
    None => None
    Some(index) => {
      let vals = resolve_accessor(doc, index)
      if vals.components != 4 {
        raise gltf_fail("glTF: " + name + " must be VEC4")
      }
      let out = gltf_accessor_values_f32(doc, index)
      Some(out)
    }
  }
}

///|
fn gltf_skin_joints_and_ibm(
  doc : GltfDocument,
  skin_index : Int32,
  world : @math.Mat4,
  worlds : Array[@math.Mat4],
) -> (Array[Int32], FixedArray[Double], FixedArray[Double]) raise GltfError {
  let skin = json_entry_obj(doc, "skins", skin_index)
  let joints_list = required_arr(skin, "joints")
  let joints : Array[Int32] = []
  for item in joints_list {
    joints.push(as_int(item, "skin.joints"))
  }
  let joint_count = joints.length()
  let ibm = FixedArray::make(joint_count * 16, 0.0)
  match field_index_opt(skin, "inverseBindMatrices") {
    Some(index) => {
      let vals = resolve_accessor(doc, index)
      if vals.components != 16 {
        raise gltf_fail("glTF: inverseBindMatrices must be MAT4")
      }
      for i = 0; i < joint_count * 16 && i < vals.values.length(); i = i + 1 {
        ibm[i] = vals.values[i]
      }
    }
    None =>
      for j = 0; j < joint_count; j = j + 1 {
        ibm[j * 16] = 1.0
        ibm[j * 16 + 5] = 1.0
        ibm[j * 16 + 10] = 1.0
        ibm[j * 16 + 15] = 1.0
      }
  }
  let inv_mesh = @math.invert_mat4(world).unwrap_or(
    @math.create_identity_mat4(),
  )
  let bone_data = FixedArray::make(joint_count * 16, 0.0)
  for j = 0; j < joint_count; j = j + 1 {
    let joint_idx = joints[j]
    let joint_world = if joint_idx >= 0 && joint_idx < worlds.length() {
      worlds[joint_idx]
    } else {
      @math.create_identity_mat4()
    }
    let ibm_mat = FixedArray::make(16, 0.0)
    for c = 0; c < 16; c = c + 1 {
      ibm_mat[c] = ibm[j * 16 + c]
    }
    let mesh_joint = @math.multiply_mat4(inv_mesh, joint_world)
    let bone = @math.multiply_mat4(mesh_joint, ibm_mat)
    for c = 0; c < 16; c = c + 1 {
      bone_data[j * 16 + c] = @core.animation_f32(bone[c])
    }
  }
  (joints, ibm, bone_data)
}

///|
fn gltf_create_skeleton_for_primitive(
  engine : @core.EngineContext,
  doc : GltfDocument,
  primitive_json : Map[String, Json],
  skin_index : Int32,
  world : @math.Mat4,
  worlds : Array[@math.Mat4],
) -> (@core.SkeletonData, Array[Int32], FixedArray[Double], @math.Mat4) raise GltfError {
  let attrs = required_obj(primitive_json, "attributes")
  let joints = match gltf_joint_attribute(doc, attrs, "JOINTS_0") {
    Some(j) => j
    None => raise gltf_fail("glTF: skinned primitive missing JOINTS_0")
  }
  let weights = match gltf_weight_attribute(doc, attrs, "WEIGHTS_0") {
    Some(w) => w
    None => raise gltf_fail("glTF: skinned primitive missing WEIGHTS_0")
  }
  let joints1 = gltf_joint_attribute(doc, attrs, "JOINTS_1")
  let weights1 = gltf_weight_attribute(doc, attrs, "WEIGHTS_1")
  let (joint_nodes, ibm, bone_data) = gltf_skin_joints_and_ibm(
    doc, skin_index, world, worlds,
  )
  let skin = json_entry_obj(doc, "skins", skin_index)
  let joint_count = required_arr(skin, "joints").length()
  let skeleton = @core.create_skeleton_data(
    engine, joints, weights, joint_count, bone_data, joints1, weights1,
  )
  let inv_mesh = @math.invert_mat4(world).unwrap_or(
    @math.create_identity_mat4(),
  )
  (skeleton, joint_nodes, ibm, inv_mesh)
}

///|
fn gltf_morph_initial_weights(
  doc : GltfDocument,
  mesh_index : Int32,
  target_count : Int32,
) -> FixedArray[Double]? raise GltfError {
  let mesh = json_entry_obj(doc, "meshes", mesh_index)
  match field_arr_opt(mesh, "weights") {
    None => None
    Some(items) => {
      let out = FixedArray::make(target_count, 0.0)
      for i = 0; i < target_count && i < items.length(); i = i + 1 {
        out[i] = as_number(items[i], "mesh.weights")
      }
      Some(out)
    }
  }
}

///|
fn gltf_morph_target_names(
  doc : GltfDocument,
  mesh_index : Int32,
  target_count : Int32,
) -> Array[String]? raise GltfError {
  let mesh = json_entry_obj(doc, "meshes", mesh_index)
  let extras = match field_obj_opt(mesh, "extras") {
    Some(e) => e
    None => return None
  }
  let names_json = match field_arr_opt(extras, "targetNames") {
    Some(a) => a
    None => return None
  }
  if names_json.length() != target_count {
    return None
  }
  let out : Array[String] = []
  for item in names_json {
    match item {
      Json::String(s) => out.push(s)
      _ => return None
    }
  }
  Some(out)
}

///|
fn gltf_create_morph_for_primitive(
  engine : @core.EngineContext,
  doc : GltfDocument,
  mesh_index : Int32,
  primitive_json : Map[String, Json],
  vertex_count : Int32,
) -> @core.MorphTargetData? raise GltfError {
  let targets = match field_arr_opt(primitive_json, "targets") {
    Some(a) => a
    None => return None
  }
  if targets.length() == 0 {
    return None
  }
  let geometries : Array[@core.MorphTargetGeometry] = []
  for target_json in targets {
    let target = as_object(target_json, "morph target")
    let positions = FixedArray::make(vertex_count * 3, 0.0)
    match field_index_opt(target, "POSITION") {
      Some(index) => {
        let vals = gltf_accessor_values_f32(doc, index)
        for i = 0; i < vertex_count * 3 && i < vals.length(); i = i + 1 {
          positions[i] = @core.animation_f32(vals[i])
        }
      }
      None => ()
    }
    let normals = match field_index_opt(target, "NORMAL") {
      None => None
      Some(index) => {
        let vals = gltf_accessor_values_f32(doc, index)
        let out = FixedArray::make(vertex_count * 3, 0.0)
        for i = 0; i < vertex_count * 3 && i < vals.length(); i = i + 1 {
          out[i] = @core.animation_f32(vals[i])
        }
        Some(out)
      }
    }
    geometries.push({ positions, normals, })
  }
  let weights = gltf_morph_initial_weights(doc, mesh_index, targets.length())
  let names = gltf_morph_target_names(doc, mesh_index, targets.length())
  Some(
    match names {
      Some(list) =>
        @core.create_morph_targets(
          engine,
          geometries,
          vertex_count,
          weights,
          names=list,
        )
      None =>
        @core.create_morph_targets(engine, geometries, vertex_count, weights)
    },
  )
}
