// Pure UBO writers shared by the Standard / PBR render paths.
// Ported from @babylonjs/lite@1.48.0 (Apache-2.0):
// src/material/standard/standard-pipeline.ts (`writeStdMaterialData`,
// `writeStandardUvTransformData`, `isStandardUvInverted`),
// src/material/standard/fragments/std-uv-transform-fragment.ts,
// src/material/pbr/pbr-renderable.ts (`_writeMaterialData`),
// src/material/pbr/fragments/{emissive-fragment,alpha-test-fragment,uv-transform-fragment}.ts.

///|
/// Writes the Standard material UBO (24 floats). Unknown / out-of-scope
/// upstream fields keep their defaults so the layout matches upstream.
pub fn write_std_material_data(
  props : StandardMaterialProps,
) -> FixedArray[Double] {
  let data = FixedArray::make(24, 0.0)
  data[0] = props.diffuse_color.r
  data[1] = props.diffuse_color.g
  data[2] = props.diffuse_color.b
  data[3] = props.alpha
  data[4] = props.specular_color.r
  data[5] = props.specular_color.g
  data[6] = props.specular_color.b
  data[7] = props.specular_power
  data[8] = props.emissive_color.r
  data[9] = props.emissive_color.g
  data[10] = props.emissive_color.b
  data[11] = 1.0
  data[12] = props.ambient_color.r
  data[13] = props.ambient_color.g
  data[14] = props.ambient_color.b
  data[15] = match props.diffuse_texture {
    Some(_) => 1.0
    None => 0.0
  }
  data[16] = 1.0
  data[17] = 1.0
  data[18] = 1.0
  data[19] = props.alpha_cut_off
  data[20] = props.reflection_level
  data[21] = 1.0
  data
}

///|
/// Writes the Standard shared UV transform UBO `(scaleX, scaleY, offsetX, offsetY)`.
/// `uv_offset` is only read after `enable_standard_uv_offset()`.
pub fn write_standard_uv_transform_data(
  props : StandardMaterialProps,
) -> FixedArray[Double] {
  let data = FixedArray::make(4, 0.0)
  let (offset_x, offset_y_raw) = if standard_uv_offset_is_enabled() {
    props.uv_offset
  } else {
    (0.0, 0.0)
  }
  let scale_x = props.uv_scale.0
  let mut scale_y = props.uv_scale.1
  let mut offset_y = offset_y_raw
  let invert_y = match props.diffuse_texture {
    Some(texture) => texture.invert_y == Some(true)
    None => false
  }
  if invert_y {
    offset_y += scale_y
    scale_y = -scale_y
  }
  data[0] = scale_x
  data[1] = scale_y
  data[2] = offset_x
  data[3] = offset_y
  data
}

///|
fn write_uv_channel(
  data : FixedArray[Double],
  channel : Int32,
  texture : @texture.Texture2D?,
  props : StandardMaterialProps,
  legacy_flip_v : Bool,
) -> Unit {
  let offset = channel * 8
  let (sx, sy, angle, ox, oy) = match texture {
    Some(tex) =>
      (
        tex.u_scale.unwrap_or(1.0),
        tex.v_scale.unwrap_or(1.0),
        if legacy_flip_v {
          0.0
        } else {
          tex.u_ang.unwrap_or(0.0)
        },
        tex.u_offset.unwrap_or(0.0),
        tex.v_offset.unwrap_or(0.0),
      )
    None => (1.0, 1.0, 0.0, 0.0, 0.0)
  }
  let c = @cmath.cos(angle)
  let s = @cmath.sin(angle)
  let m00 = c * sx
  let m01 = s * sy
  let m10 = -s * sx
  let m11 = c * sy
  let base_scale_x = props.uv_scale.0
  let base_scale_y = props.uv_scale.1
  let base_offset_x = props.uv_offset.0
  let base_offset_y = props.uv_offset.1
  data[offset] = m00 * base_scale_x
  data[offset + 1] = m01 * base_scale_y
  data[offset + 2] = m10 * base_scale_x
  data[offset + 3] = m11 * base_scale_y
  data[offset + 4] = m00 * base_offset_x + m01 * base_offset_y + ox
  data[offset + 5] = m10 * base_offset_x + m11 * base_offset_y + oy
  let texture_invert = match texture {
    Some(tex) => tex.invert_y == Some(true)
    None => false
  }
  if texture_invert != legacy_flip_v {
    data[offset + 2] = -data[offset + 2]
    data[offset + 3] = -data[offset + 3]
    data[offset + 5] = 1.0 - data[offset + 5]
  }
  data[offset + 6] = 0.0
  data[offset + 7] = 0.0
}

///|
/// Writes the Standard per-texture UV transform UBO (56 floats, seven channels:
/// d/e/b/s/a/l/o). S4 only has a diffuse texture; the remaining channels stay
/// at identity transforms (with the upstream lightmap V-flip legacy path).
pub fn write_standard_uv_transform_channels(
  props : StandardMaterialProps,
) -> FixedArray[Double] {
  let data = FixedArray::make(56, 0.0)
  write_uv_channel(data, 0, props.diffuse_texture, props, false)
  write_uv_channel(data, 1, None, props, false)
  write_uv_channel(data, 2, None, props, false)
  write_uv_channel(data, 3, None, props, false)
  write_uv_channel(data, 4, None, props, false)
  // S4 has no lightmap texture. Its upstream legacy path applies only when
  // the actual lightmap texture has uAng == PI; an absent texture is identity.
  write_uv_channel(data, 5, None, props, false)
  write_uv_channel(data, 6, None, props, false)
  data
}

///|
fn put_float(
  data : FixedArray[Double],
  offsets : Map[String, Int32],
  name : String,
  value : Double,
) -> Unit {
  match offsets.get(name) {
    Some(offset) => data[offset / 4] = value
    None => ()
  }
}

///|
fn write_texture_uv_transform(
  data : FixedArray[Double],
  offsets : Map[String, Int32],
  name : String,
  texture : @texture.Texture2D?,
) -> Unit {
  match (offsets.get(name + "UVm"), offsets.get(name + "UVt")) {
    (Some(matrix_offset), Some(translate_offset)) => {
      let (sx, sy, ang, ox, oy) = match texture {
        Some(tex) =>
          (
            tex.u_scale.unwrap_or(1.0),
            tex.v_scale.unwrap_or(1.0),
            tex.u_ang.unwrap_or(0.0),
            tex.u_offset.unwrap_or(0.0),
            tex.v_offset.unwrap_or(0.0),
          )
        None => (1.0, 1.0, 0.0, 0.0, 0.0)
      }
      let mi = matrix_offset / 4
      if ang == 0.0 {
        data[mi] = sx
        data[mi + 1] = 0.0
        data[mi + 2] = 0.0
        data[mi + 3] = sy
      } else {
        let c = @cmath.cos(ang)
        let s = @cmath.sin(ang)
        data[mi] = c * sx
        data[mi + 1] = s * sy
        data[mi + 2] = -s * sx
        data[mi + 3] = c * sy
      }
      let ti = translate_offset / 4
      data[ti] = ox
      data[ti + 1] = oy
      data[ti + 2] = 0.0
      data[ti + 3] = 0.0
    }
    _ => ()
  }
}

///|
/// Writes a PBR material UBO using the composed material-UBO layout offsets.
/// Base fields + emissive-color, alpha-test and UV-transform extension slices.
pub fn write_pbr_material_data(
  props : PbrMaterialProps,
  total_bytes : Int32,
  offsets : Map[String, Int32],
) -> FixedArray[Double] {
  let data = FixedArray::make(total_bytes / 4, 0.0)
  put_float(data, offsets, "environmentIntensity", props.environment_intensity)
  put_float(data, offsets, "directIntensity", props.direct_intensity)
  put_float(data, offsets, "reflectance", props.reflectance)
  put_float(data, offsets, "materialAlpha", props.alpha)
  match offsets.get("baseColorFactor") {
    Some(offset) => {
      let index = offset / 4
      let factor = props.base_color_factor.unwrap_or({
        r: 1.0,
        g: 1.0,
        b: 1.0,
        a: 1.0,
      })
      data[index] = factor.r
      data[index + 1] = factor.g
      data[index + 2] = factor.b
      data[index + 3] = factor.a
    }
    None => ()
  }
  put_float(data, offsets, "metallicFactor", props.metallic_factor)
  put_float(data, offsets, "roughnessFactor", props.roughness_factor)
  put_float(data, offsets, "normalScale", props.normal_texture_scale)
  put_float(
    data,
    offsets,
    "lightFalloffMode",
    if props.use_physical_light_falloff {
      1.0
    } else {
      0.0
    },
  )
  match (props._emissive_color, offsets.get("emissiveColor")) {
    (Some(color), Some(offset)) => {
      let index = offset / 4
      data[index] = color.r
      data[index + 1] = color.g
      data[index + 2] = color.b
    }
    _ => ()
  }
  match offsets.get("alphaCutOff") {
    Some(offset) => data[offset / 4] = props._alpha_cut_off.unwrap_or(0.0)
    None => ()
  }
  write_texture_uv_transform(
    data,
    offsets,
    "baseColor",
    props.base_color_texture,
  )
  write_texture_uv_transform(data, offsets, "normal", props.normal_texture)
  write_texture_uv_transform(data, offsets, "orm", props.orm_texture)
  write_texture_uv_transform(data, offsets, "emissive", props.emissive_texture)
  write_texture_uv_transform(data, offsets, "occl", props.occlusion_texture)
  match offsets.get("occlusionStrength") {
    Some(offset) => {
      let index = offset / 4
      data[index] = props.occlusion_strength
      data[index + 1] = 1.0
      data[index + 2] = 1.0
      data[index + 4] = 1.0
      data[index + 5] = 1.0
      data[index + 6] = 1.0
    }
    None => ()
  }
  match offsets.get("unlitColor") {
    Some(offset) =>
      if props._unlit {
        let index = offset / 4
        let color = props._unlit_color.unwrap_or({ r: 1.0, g: 1.0, b: 1.0, })
        data[index] = color.r
        data[index + 1] = color.g
        data[index + 2] = color.b
      }
    None => ()
  }
  data
}
