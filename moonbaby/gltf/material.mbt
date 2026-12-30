// glTF material parsing, texture requests and PBR material assembly.

///|
pub(all) struct GltfImageRequest {
  key : String
  image_index : Int32
  srgb : Bool
  ktx2 : Bool
  uri : String?
  bytes : Bytes?
  mime_type : String
}

///|
pub(all) struct GltfOrmCompositeRequest {
  material_index : Int32
  metallic_roughness_image : Int32
  occlusion_image : Int32
  metallic_roughness_ktx2 : Bool
  occlusion_ktx2 : Bool
}

///|
fn image_texture_key(image_index : Int32, srgb : Bool, ktx2 : Bool) -> String {
  image_index.to_string() +
  ":" +
  (if srgb { "1" } else { "0" }) +
  ":" +
  (if ktx2 { "1" } else { "0" })
}

///|
/// Returns the effective image index and whether it comes from KHR_texture_basisu.
fn texture_source_info(
  doc : GltfDocument,
  tex_index : Int32,
) -> (Int32, Bool) raise GltfError {
  let tex = json_entry_obj(doc, "textures", tex_index)
  let ext = match field_obj_opt(tex, "extensions") {
    Some(e) => e
    None => Map([])
  }
  match field_obj_opt(ext, "KHR_texture_basisu") {
    Some(b) => {
      let source = required_index(b, "source")
      (source, true)
    }
    None => {
      let webp = match field_obj_opt(ext, "EXT_texture_webp") {
        Some(w) => field_int_opt(w, "source")
        None => None
      }
      match webp {
        Some(s) => (s, false)
        None =>
          match field_index_opt(tex, "source") {
            Some(s) => (s, false)
            None => raise gltf_fail("glTF: texture has no source image")
          }
      }
    }
  }
}

///|
pub fn image_request_for(
  doc : GltfDocument,
  image_index : Int32,
  srgb : Bool,
  ktx2 : Bool,
) -> GltfImageRequest raise GltfError {
  let image = json_entry_obj(doc, "images", image_index)
  let mime_type = match field_str_opt(image, "mimeType") {
    Some(m) => m
    None => if ktx2 { "image/ktx2" } else { "image/png" }
  }
  let key = image_texture_key(image_index, srgb, ktx2)
  match field_index_opt(image, "bufferView") {
    Some(bv) => {
      let (slice, _, _, _) = buffer_view_bytes(doc, bv)
      {
        key,
        image_index,
        srgb,
        ktx2,
        uri: None,
        bytes: Some(slice),
        mime_type,
      }
    }
    None =>
      match field_str_opt(image, "uri") {
        Some(uri) if uri.has_prefix("data:") => {
          let bytes = decode_data_uri(uri)
          {
            key,
            image_index,
            srgb,
            ktx2,
            uri: None,
            bytes: Some(bytes),
            mime_type,
          }
        }
        Some(uri) =>
          {
            key,
            image_index,
            srgb,
            ktx2,
            uri: Some(uri),
            bytes: None,
            mime_type,
          }
        None => raise gltf_fail("Image has neither bufferView nor uri")
      }
  }
}

///|
fn material_texture_slots(
  raw : Map[String, Json],
) -> Array[(String, Json?, Bool)] raise GltfError {
  let pbr = match field_obj_opt(raw, "pbrMetallicRoughness") {
    Some(p) => p
    None => Map([])
  }
  [
    ("baseColor", pbr.get("baseColorTexture"), true),
    ("metallicRoughness", pbr.get("metallicRoughnessTexture"), false),
    ("normal", raw.get("normalTexture"), false),
    ("occlusion", raw.get("occlusionTexture"), false),
    ("emissive", raw.get("emissiveTexture"), true),
  ]
}

///|
fn active_material_indices(doc : GltfDocument) -> Array[Int32] raise GltfError {
  let prims = extract_scene_primitives(doc)
  let out : Array[Int32] = []
  for p in prims {
    match p.material_index {
      Some(idx) => if !out.contains(idx) { out.push(idx) }
      None => ()
    }
  }
  out
}

///|
/// Collects unique image upload requests referenced by active materials.
pub fn collect_image_requests(
  doc : GltfDocument,
) -> Array[GltfImageRequest] raise GltfError {
  let out : Array[GltfImageRequest] = []
  let seen : Array[String] = []
  let seen_materials = FixedArray::make(
    json_entry(doc, "materials").length(),
    false,
  )
  let active = active_material_indices(doc)
  for mat_idx in active {
    if mat_idx >= 0 && mat_idx < seen_materials.length() {
      seen_materials[mat_idx] = true
    }
  }
  let composite_materials : Map[Int32, Bool] = Map([])
  for comp in collect_orm_composite_requests(doc) {
    composite_materials.set(comp.material_index, true)
  }
  for i in 0..<seen_materials.length() {
    if !seen_materials[i] {
      continue
    }
    let raw = json_entry_obj(doc, "materials", i)
    for slot in material_texture_slots(raw) {
      // Materials with a separate ORM composite only need the composited GPU
      // texture; their original MR/occlusion images are never bound directly
      // (wrappers for both use the composite texture, whose R is occlusion).
      if composite_materials.get(i) is Some(_) &&
        (slot.0 == "metallicRoughness" || slot.0 == "occlusion") {
        continue
      }
      match slot.1 {
        None => ()
        Some(Json::Object(info)) => {
          let tex_index = required_index(info, "index")
          let (img_idx, ktx2) = texture_source_info(doc, tex_index)
          let key = image_texture_key(img_idx, slot.2, ktx2)
          if !seen.contains(key) {
            seen.push(key)
            out.push(image_request_for(doc, img_idx, slot.2, ktx2))
          }
        }
        Some(_) => raise gltf_fail("glTF: textureInfo must be an object")
      }
    }
  }
  out
}

///|
/// Materials whose metallic-roughness and occlusion textures are distinct
/// images require an ORM composite upload.
pub fn collect_orm_composite_requests(
  doc : GltfDocument,
) -> Array[GltfOrmCompositeRequest] raise GltfError {
  let out : Array[GltfOrmCompositeRequest] = []
  let seen_materials = FixedArray::make(
    json_entry(doc, "materials").length(),
    false,
  )
  for mat_idx in active_material_indices(doc) {
    if mat_idx >= 0 && mat_idx < seen_materials.length() {
      seen_materials[mat_idx] = true
    }
  }
  for i in 0..<seen_materials.length() {
    if !seen_materials[i] {
      continue
    }
    let raw = json_entry_obj(doc, "materials", i)
    let pbr = match field_obj_opt(raw, "pbrMetallicRoughness") {
      Some(p) => p
      None => Map([])
    }
    let mr_idx = match pbr.get("metallicRoughnessTexture") {
      Some(Json::Object(info)) => Some(required_index(info, "index"))
      Some(_) => raise gltf_fail("glTF: textureInfo must be an object")
      None => None
    }
    let occ_idx = match raw.get("occlusionTexture") {
      Some(Json::Object(info)) => Some(required_index(info, "index"))
      Some(_) => raise gltf_fail("glTF: textureInfo must be an object")
      None => None
    }
    match (mr_idx, occ_idx) {
      (Some(mr), Some(occ)) => {
        let (mr_img, mr_ktx2) = texture_source_info(doc, mr)
        let (occ_img, occ_ktx2) = texture_source_info(doc, occ)
        if mr_img != occ_img {
          out.push({
            material_index: i,
            metallic_roughness_image: mr_img,
            occlusion_image: occ_img,
            metallic_roughness_ktx2: mr_ktx2,
            occlusion_ktx2: occ_ktx2,
          })
        }
      }
      _ => ()
    }
  }
  out
}

///|
fn gltf_address_mode(v : Int32?) -> @gpu.AddressMode {
  match v {
    Some(m) if m == 33071 => @gpu.AddressMode::ClampToEdge
    Some(m) if m == 33648 => @gpu.AddressMode::MirrorRepeat
    _ => @gpu.AddressMode::Repeat
  }
}

///|
fn gltf_sampler_descriptor(
  doc : GltfDocument,
  tex_index : Int32,
) -> @gpu.SamplerDescriptor raise GltfError {
  let tex = json_entry_obj(doc, "textures", tex_index)
  let sampler : Map[String, Json]? = match field_index_opt(tex, "sampler") {
    Some(idx) =>
      match doc.json.get("samplers") {
        Some(Json::Array(a)) =>
          if idx >= 0 && idx < a.length() {
            match as_object(a[idx], "sampler") {
              m => Some(m)
            }
          } else {
            raise gltf_fail("glTF: sampler index out of range")
          }
        _ => raise gltf_fail("glTF: missing samplers")
      }
    None => None
  }
  let wrap_u = match sampler {
    Some(s) => field_int_opt(s, "wrapS")
    None => None
  }
  let wrap_v = match sampler {
    Some(s) => field_int_opt(s, "wrapT")
    None => None
  }
  let mag_filter = match sampler {
    Some(s) => field_int_opt(s, "magFilter")
    None => None
  }
  let min_f = match sampler {
    Some(s) => field_int_opt(s, "minFilter")
    None => None
  }
  let min_nearest = match min_f {
    Some(v) => v % 2 == 0
    None => false
  }
  let mip_nearest = match min_f {
    Some(v) if v == 9984 || v == 9985 => true
    _ => false
  }
  let no_mip = match min_f {
    Some(v) if v == 9728 || v == 9729 => true
    _ => false
  }
  let mag_linear = match mag_filter {
    Some(v) if v == 9728 => false
    _ => true
  }
  let anisotropy = if mag_linear && !min_nearest && !mip_nearest && !no_mip {
    4
  } else {
    1
  }
  @gpu.SamplerDescriptor::{
    label: "",
    address_mode_u: gltf_address_mode(wrap_u),
    address_mode_v: gltf_address_mode(wrap_v),
    address_mode_w: @gpu.AddressMode::ClampToEdge,
    mag_filter: if mag_linear {
      @gpu.FilterMode::Linear
    } else {
      @gpu.FilterMode::Nearest
    },
    min_filter: if min_nearest {
      @gpu.FilterMode::Nearest
    } else {
      @gpu.FilterMode::Linear
    },
    mipmap_filter: if mip_nearest {
      @gpu.MipmapFilterMode::Nearest
    } else {
      @gpu.MipmapFilterMode::Linear
    },
    lod_min_clamp: 0.0,
    lod_max_clamp: if no_mip {
      0.0
    } else {
      32.0
    },
    max_anisotropy: anisotropy,
    compare: None,
  }
}

///|
fn gltf_sampler_for_texture(
  engine : @core.EngineContext,
  doc : GltfDocument,
  tex_index : Int32,
) -> @gpu.Sampler raise GltfError {
  @texture.get_or_create_sampler(
    engine.device,
    descriptor=gltf_sampler_descriptor(doc, tex_index),
  )
}

///|
priv struct GltfChannel {
  texture : @texture.Texture2D
  tex_index : Int32
  tex_coord : Int32
  has_tx : Bool
}

///|
fn channel_from_info(
  engine : @core.EngineContext,
  doc : GltfDocument,
  tex_info_json : Json?,
  srgb : Bool,
  textures : Map[String, @texture.Texture2D],
  base_override? : @texture.Texture2D,
) -> GltfChannel? raise GltfError {
  let info = match tex_info_json {
    None => return None
    Some(Json::Object(m)) => m
    Some(_) => raise gltf_fail("glTF: textureInfo must be an object")
  }
  let tex_index = required_index(info, "index")
  let (img_idx, ktx2) = texture_source_info(doc, tex_index)
  let base = match base_override {
    Some(b) => b
    None =>
      match textures.get(image_texture_key(img_idx, srgb, ktx2)) {
        Some(t) => t
        None =>
          raise GltfError::Resource(
            "glTF: missing uploaded texture for image " + img_idx.to_string(),
          )
      }
  }
  let kt : Map[String, Json]? = match field_obj_opt(info, "extensions") {
    Some(ext) =>
      match field_obj_opt(ext, "KHR_texture_transform") {
        Some(kt) => Some(kt)
        None => None
      }
    None => None
  }
  let scale = match kt {
    Some(k) =>
      match field_arr_opt(k, "scale") {
        Some(a) if a.length() == 2 =>
          Some((as_number(a[0], "scale"), as_number(a[1], "scale")))
        Some(_) =>
          raise gltf_fail(
            "glTF: texture transform scale must have 2 components",
          )
        None => None
      }
    None => None
  }
  let offset = match kt {
    Some(k) =>
      match field_arr_opt(k, "offset") {
        Some(a) if a.length() == 2 =>
          Some((as_number(a[0], "offset"), as_number(a[1], "offset")))
        Some(_) =>
          raise gltf_fail(
            "glTF: texture transform offset must have 2 components",
          )
        None => None
      }
    None => None
  }
  let rotation = match kt {
    Some(k) => field_num_opt_local(k, "rotation")
    None => None
  }
  let kt_coord = match kt {
    Some(k) => field_int_opt(k, "texCoord")
    None => None
  }
  let info_coord = field_int_opt(info, "texCoord").unwrap_or(0)
  let tex_coord = match kt_coord {
    Some(v) => v
    None => info_coord
  }
  let has_tx = scale is Some(_) ||
    offset is Some(_) ||
    (match rotation {
      Some(v) => v != 0.0
      None => false
    })
  let u_scale = match scale {
    Some(s) => s.0
    None => base.u_scale.unwrap_or(1.0)
  }
  let v_scale = match scale {
    Some(s) => s.1
    None => base.v_scale.unwrap_or(1.0)
  }
  let u_offset = match offset {
    Some(o) => o.0
    None => base.u_offset.unwrap_or(0.0)
  }
  let v_offset = match offset {
    Some(o) => o.1
    None => base.v_offset.unwrap_or(0.0)
  }
  let u_ang = rotation.unwrap_or(base.u_ang.unwrap_or(0.0))
  let sampler = gltf_sampler_for_texture(engine, doc, tex_index)
  let wrapped = @texture.clone_texture_2d(
    base,
    u_scale~,
    v_scale~,
    u_offset~,
    v_offset~,
    u_ang~,
    sampler~,
    has_tx~,
    tex_coord~,
  )
  Some({ texture: wrapped, tex_index, tex_coord, has_tx, })
}

///|
fn field_num_opt_local(
  obj : Map[String, Json],
  key : String,
) -> Double? raise GltfError {
  match obj.get(key) {
    Some(Json::Number(n, ..)) => Some(n)
    Some(_) => raise gltf_fail("glTF: expected number for " + key)
    None => None
  }
}

///|
fn color3_of_value(v : Json, what : String) -> @math.Color3 raise GltfError {
  let arr = as_array(v, what)
  if arr.length() != 3 {
    raise gltf_fail("glTF: " + what + " must have 3 components")
  }
  {
    r: as_number(arr[0], what),
    g: as_number(arr[1], what),
    b: as_number(arr[2], what),
  }
}

///|
fn color4_of_value(v : Json, what : String) -> @math.Color4 raise GltfError {
  let arr = as_array(v, what)
  if arr.length() != 4 {
    raise gltf_fail("glTF: " + what + " must have 4 components")
  }
  {
    r: as_number(arr[0], what),
    g: as_number(arr[1], what),
    b: as_number(arr[2], what),
    a: as_number(arr[3], what),
  }
}

///|
fn linear_to_srgb_byte(v : Double) -> Int32 {
  let c = if v < 0.0 { 0.0 } else if v > 1.0 { 1.0 } else { v }
  let encoded = if c <= 0.0031308 {
    c * 12.92
  } else {
    1.055 * @cmath.pow(c, 1.0 / 2.4) - 0.055
  }
  (encoded * 255.0).round().to_int()
}

///|
fn clamp_byte(v : Double) -> Int32 {
  let c = if v < 0.0 { 0.0 } else if v > 1.0 { 1.0 } else { v }
  (c * 255.0).round().to_int()
}

///|
fn default_gltf_sampler(engine : @core.EngineContext) -> @gpu.Sampler {
  @texture.get_or_create_sampler(engine.device, descriptor=@gpu.SamplerDescriptor::{
    label: "",
    address_mode_u: @gpu.AddressMode::Repeat,
    address_mode_v: @gpu.AddressMode::Repeat,
    address_mode_w: @gpu.AddressMode::ClampToEdge,
    mag_filter: @gpu.FilterMode::Linear,
    min_filter: @gpu.FilterMode::Linear,
    mipmap_filter: @gpu.MipmapFilterMode::Linear,
    lod_min_clamp: 0.0,
    lod_max_clamp: 32.0,
    max_anisotropy: 4,
    compare: None,
  })
}

///|
fn make_factor_texture(
  engine : @core.EngineContext,
  bytes : Bytes,
  srgb : Bool,
) -> @texture.Texture2D {
  let base = try! @texture.create_texture_2d_from_pixels(
    engine.device,
    Some(bytes),
    1,
    1,
    options=@texture.PixelsTexture2DOptions::new(
      address_mode_u=@gpu.AddressMode::Repeat,
      address_mode_v=@gpu.AddressMode::Repeat,
      min_filter=@gpu.FilterMode::Linear,
      mag_filter=@gpu.FilterMode::Linear,
      srgb~,
    ),
  )
  let _ = @texture.disown_texture(base)
  @texture.clone_texture_2d(
    base,
    sampler=default_gltf_sampler(engine),
    has_tx=false,
    tex_coord=0,
  )
}

///|
fn base_color_factor_texture(
  engine : @core.EngineContext,
  factor : @math.Color4,
) -> @texture.Texture2D {
  let bytes = Bytes::from_array([
    linear_to_srgb_byte(factor.r).to_byte(),
    linear_to_srgb_byte(factor.g).to_byte(),
    linear_to_srgb_byte(factor.b).to_byte(),
    b'\xff',
  ])
  make_factor_texture(engine, bytes, true)
}

///|
fn orm_factor_texture(
  engine : @core.EngineContext,
  roughness : Double,
  metallic : Double,
) -> @texture.Texture2D {
  let bytes = Bytes::from_array([
    b'\xff',
    clamp_byte(roughness).to_byte(),
    clamp_byte(metallic).to_byte(),
    b'\xff',
  ])
  make_factor_texture(engine, bytes, false)
}

///|
fn factor_texture_key(material_index : Int32, slot : String) -> String {
  "$factor:" + material_index.to_string() + ":" + slot
}

///|
fn register_factor_texture(
  textures : Map[String, @texture.Texture2D],
  material_index : Int32,
  slot : String,
  tex : @texture.Texture2D,
) -> @texture.Texture2D {
  textures.set(factor_texture_key(material_index, slot), tex)
  tex
}

///|
fn build_gltf_material(
  engine : @core.EngineContext,
  doc : GltfDocument,
  material_index : Int32,
  textures : Map[String, @texture.Texture2D],
  orm_composites : Map[Int32, @texture.Texture2D],
) -> @material.Material raise GltfError {
  let raw = json_entry_obj(doc, "materials", material_index)
  let pbr = match field_obj_opt(raw, "pbrMetallicRoughness") {
    Some(p) => p
    None => Map([])
  }
  let base_ch = channel_from_info(
    engine,
    doc,
    pbr.get("baseColorTexture"),
    true,
    textures,
  )
  let composite = orm_composites.get(material_index)
  let mr_ch = channel_from_info(
    engine,
    doc,
    pbr.get("metallicRoughnessTexture"),
    false,
    textures,
    base_override?=composite,
  )
  let normal_ch = channel_from_info(
    engine,
    doc,
    raw.get("normalTexture"),
    false,
    textures,
  )
  let occ_ch = channel_from_info(
    engine,
    doc,
    raw.get("occlusionTexture"),
    false,
    textures,
    base_override?=composite,
  )
  let emissive_ch = channel_from_info(
    engine,
    doc,
    raw.get("emissiveTexture"),
    true,
    textures,
  )
  let base_factor = match pbr.get("baseColorFactor") {
    Some(v) => color4_of_value(v, "baseColorFactor")
    None => { r: 1.0, g: 1.0, b: 1.0, a: 1.0, }
  }
  let metallic_factor = field_num_opt_local(pbr, "metallicFactor").unwrap_or(
    1.0,
  )
  let roughness_factor = field_num_opt_local(pbr, "roughnessFactor").unwrap_or(
    1.0,
  )
  let emissive_factor = match raw.get("emissiveFactor") {
    Some(v) => color3_of_value(v, "emissiveFactor")
    None => { r: 0.0, g: 0.0, b: 0.0, }
  }
  let alpha_mode = field_str_opt(raw, "alphaMode").unwrap_or("OPAQUE")
  let alpha_cutoff = field_num_opt_local(raw, "alphaCutoff").unwrap_or(0.5)
  let double_sided = field_bool_opt(raw, "doubleSided").unwrap_or(false)
  let name = field_str_opt(raw, "name")

  let props = @material.create_pbr_material()
  props.name = name
  props.double_sided = double_sided
  props.metallic_factor = metallic_factor
  props.roughness_factor = roughness_factor
  props.enable_specular_aa = true
  let mut has_tx = false
  let mut uv2_mask = 0
  let mut occlusion_texture : @texture.Texture2D? = None

  match base_ch {
    Some(ch) => {
      props.base_color_texture = Some(ch.texture)
      has_tx = has_tx || ch.has_tx
      if ch.tex_coord == 1 {
        uv2_mask = uv2_mask | 1
      }
      if base_factor.r != 1.0 || base_factor.g != 1.0 || base_factor.b != 1.0 {
        props.base_color_factor = Some({
          r: base_factor.r,
          g: base_factor.g,
          b: base_factor.b,
          a: 1.0,
        })
      }
    }
    None =>
      props.base_color_texture = Some(
        register_factor_texture(
          textures,
          material_index,
          "baseColor",
          base_color_factor_texture(engine, base_factor),
        ),
      )
  }
  match normal_ch {
    Some(ch) => {
      props.normal_texture = Some(ch.texture)
      has_tx = has_tx || ch.has_tx
      if ch.tex_coord == 1 {
        uv2_mask = uv2_mask | 4
      }
    }
    None => ()
  }
  let normal_scale = match raw.get("normalTexture") {
    Some(Json::Object(info)) =>
      field_num_opt_local(info, "scale").unwrap_or(1.0)
    _ => 1.0
  }
  if normal_scale != 1.0 {
    props.normal_texture_scale = normal_scale
  }
  match emissive_ch {
    Some(ch) => {
      props.emissive_texture = Some(ch.texture)
      has_tx = has_tx || ch.has_tx
      if ch.tex_coord == 1 {
        uv2_mask = uv2_mask | 8
      }
    }
    None => ()
  }
  let occlusion_on_uv2 = match occ_ch {
    Some(ch) => ch.tex_coord == 1 && mr_ch is None
    None => false
  }
  let mr_tex_idx = match mr_ch {
    Some(ch) => ch.tex_index
    None => -1
  }
  let occ_tex_idx = match occ_ch {
    Some(ch) => ch.tex_index
    None => -1
  }
  match mr_ch {
    Some(ch) => {
      props.orm_texture = Some(ch.texture)
      props.metallic_factor = metallic_factor
      props.roughness_factor = roughness_factor
      has_tx = has_tx || ch.has_tx
      if ch.tex_coord == 1 {
        uv2_mask = uv2_mask | 2
      }
    }
    None =>
      if occlusion_on_uv2 {
        props.orm_texture = Some(
          register_factor_texture(
            textures,
            material_index,
            "orm",
            orm_factor_texture(engine, roughness_factor, metallic_factor),
          ),
        )
      } else {
        match occ_ch {
          Some(ch) => {
            props.orm_texture = Some(ch.texture)
            has_tx = has_tx || ch.has_tx
          }
          None =>
            props.orm_texture = Some(
              register_factor_texture(
                textures,
                material_index,
                "orm",
                orm_factor_texture(engine, roughness_factor, metallic_factor),
              ),
            )
        }
      }
  }
  let occlusion_needs_uv0_split = match (mr_ch, occ_ch) {
    (Some(mr), Some(occ)) =>
      occ.has_tx ||
      mr.has_tx ||
      mr.tex_coord != occ.tex_coord ||
      !physical_equal(mr.texture.sampler, occ.texture.sampler) ||
      (composite is None && mr_tex_idx != occ_tex_idx)
    _ => false
  }
  let occlusion_strength = match raw.get("occlusionTexture") {
    Some(Json::Object(info)) =>
      field_num_opt_local(info, "strength").unwrap_or(1.0)
    _ => 1.0
  }
  match occ_ch {
    Some(ch) if occlusion_strength > 0.0 => {
      props.occlusion_strength = occlusion_strength
      props.occlusion_tex_coord = ch.tex_coord
      has_tx = has_tx || ch.has_tx
      if ch.tex_coord == 1 {
        uv2_mask = uv2_mask | 32
        occlusion_texture = Some(ch.texture)
      } else if occlusion_needs_uv0_split {
        occlusion_texture = Some(ch.texture)
      }
    }
    Some(_) => {
      props.occlusion_strength = 0.0
      props.occlusion_tex_coord = 0
    }
    None => {
      props.occlusion_strength = 0.0
      props.occlusion_tex_coord = 0
    }
  }
  match occlusion_texture {
    Some(tex) => props.occlusion_texture = Some(tex)
    None => ()
  }
  if has_tx {
    let _ = @material.enable_material_uv_transform(
      @material.Material::Pbr(props),
    )
  }
  if uv2_mask != 0 {
    props._uv2_mask = Some(uv2_mask)
  }
  if alpha_mode == "BLEND" {
    props.alpha_blend = true
    props.alpha = base_factor.a
  } else if alpha_mode == "MASK" {
    props.alpha = base_factor.a
    @material.set_pbr_alpha_cutoff(props, alpha_cutoff)
  }
  if normal_ch is None {
    props.normal_texture_scale = 1.0
  }
  // Emissive: KHR_materials_emissive_strength takes precedence.
  let exts = match field_obj_opt(raw, "extensions") {
    Some(e) => e
    None => Map([])
  }
  match field_obj_opt(exts, "KHR_materials_emissive_strength") {
    Some(st) => {
      let strength = field_num_opt_local(st, "emissiveStrength").unwrap_or(1.0)
      @material.set_pbr_emissive(props, {
        r: emissive_factor.r * strength,
        g: emissive_factor.g * strength,
        b: emissive_factor.b * strength,
      })
    }
    None => {
      let all_zero = emissive_factor.r == 0.0 &&
        emissive_factor.g == 0.0 &&
        emissive_factor.b == 0.0
      let all_one = emissive_factor.r == 1.0 &&
        emissive_factor.g == 1.0 &&
        emissive_factor.b == 1.0
      if !(all_zero || (emissive_ch is Some(_) && all_one)) {
        @material.set_pbr_emissive(props, emissive_factor)
      }
    }
  }
  if field_obj_opt(exts, "KHR_materials_unlit") is Some(_) {
    @material.set_pbr_unlit(props)
  }
  @material.Material::Pbr(props)
}

///|
fn default_material(
  engine : @core.EngineContext,
  textures : Map[String, @texture.Texture2D],
) -> @material.Material {
  let props = @material.create_pbr_material()
  props.name = None
  props.enable_specular_aa = true
  props.occlusion_strength = 0.0
  props.base_color_texture = Some(
    register_factor_texture(
      textures,
      -1,
      "baseColor",
      base_color_factor_texture(engine, { r: 1.0, g: 1.0, b: 1.0, a: 1.0, }),
    ),
  )
  props.orm_texture = Some(
    register_factor_texture(
      textures,
      -1,
      "orm",
      orm_factor_texture(engine, 1.0, 1.0),
    ),
  )
  @material.Material::Pbr(props)
}
