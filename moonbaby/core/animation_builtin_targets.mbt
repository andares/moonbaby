// Built-in PropertyAnimationTarget adapters for camera, light and material.
// Path validation happens at resolve time; writers preserve dirty/version
// semantics through existing setters or mark_material_ubo_dirty.

///|
fn builtin_target_unsupported(kind : String, path : String) -> String {
  "Animation property path \"" + path + "\" is not supported on " + kind
}

///|
fn builtin_color_write(
  path : String,
  stride : Int32,
  get : () -> @math.Color3,
  set : (@math.Color3) -> Unit,
) -> ((FixedArray[Double], Int32) -> Unit) raise MoonbabyError {
  let suffix = if animation_string_has_suffix(path, ".r") {
    Some(0)
  } else if animation_string_has_suffix(path, ".g") {
    Some(1)
  } else if animation_string_has_suffix(path, ".b") {
    Some(2)
  } else {
    None
  }
  match suffix {
    Some(component) => {
      animation_expect_stride(path, stride, 1)
      fn(values, offset) {
        let c = get()
        let v = values[offset]
        let next = match component {
          0 => @math.Color3::{ r: v, g: c.g, b: c.b, }
          1 => @math.Color3::{ r: c.r, g: v, b: c.b, }
          _ => @math.Color3::{ r: c.r, g: c.g, b: v, }
        }
        set(next)
      }
    }
    None => {
      animation_expect_stride(path, stride, 3)
      fn(values, offset) {
        set(@math.Color3::{
          r: values[offset],
          g: values[offset + 1],
          b: values[offset + 2],
        })
      }
    }
  }
}

///|
fn builtin_scalar_write(
  path : String,
  stride : Int32,
  set : (Double) -> Unit,
) -> ((FixedArray[Double], Int32) -> Unit) raise MoonbabyError {
  animation_expect_stride(path, stride, 1)
  fn(values, offset) { set(values[offset]) }
}

///|
fn builtin_bool_write(
  path : String,
  stride : Int32,
  set : (Bool) -> Unit,
) -> ((FixedArray[Double], Int32) -> Unit) raise MoonbabyError {
  animation_expect_stride(path, stride, 1)
  fn(values, offset) { set(values[offset] != 0.0) }
}

///|
fn builtin_binding(
  name : String?,
  owner_id : () -> Int32,
  property : String,
  write : (FixedArray[Double], Int32) -> Unit,
  after_write : (() -> Unit)?,
) -> PropertyAnimationBinding {
  {
    target_name: name,
    mix_target_id: owner_id,
    mix_property: property,
    write,
    after_write,
  }
}

///|
/// Built-in property target for an arc-rotate camera.
pub fn create_camera_property_animation_target(
  camera : ArcRotateCamera,
) -> PropertyAnimationTarget {
  PropertyAnimationTarget::from_resolver(fn(path, stride) raise MoonbabyError {
    let owner_id = fn() { camera.id }
    let name = camera.name
    match path {
      "alpha" =>
        builtin_binding(
          name,
          owner_id,
          path,
          builtin_scalar_write(path, stride, fn(v) { camera.set_alpha(v) }),
          None,
        )
      "beta" =>
        builtin_binding(
          name,
          owner_id,
          path,
          builtin_scalar_write(path, stride, fn(v) { camera.set_beta(v) }),
          None,
        )
      "radius" =>
        builtin_binding(
          name,
          owner_id,
          path,
          builtin_scalar_write(path, stride, fn(v) { camera.set_radius(v) }),
          None,
        )
      "fov" =>
        builtin_binding(
          name,
          owner_id,
          path,
          builtin_scalar_write(path, stride, fn(v) { camera.set_fov(v) }),
          None,
        )
      "nearPlane" =>
        builtin_binding(
          name,
          owner_id,
          path,
          builtin_scalar_write(path, stride, fn(v) { camera.set_near_plane(v) }),
          None,
        )
      "farPlane" =>
        builtin_binding(
          name,
          owner_id,
          path,
          builtin_scalar_write(path, stride, fn(v) { camera.set_far_plane(v) }),
          None,
        )
      "inertia" =>
        builtin_binding(
          name,
          owner_id,
          path,
          builtin_scalar_write(path, stride, fn(v) { camera.set_inertia(v) }),
          None,
        )
      "panningInertia" =>
        builtin_binding(
          name,
          owner_id,
          path,
          builtin_scalar_write(path, stride, fn(v) {
            camera.set_panning_inertia(v)
          }),
          None,
        )
      "angularSensibility" =>
        builtin_binding(
          name,
          owner_id,
          path,
          builtin_scalar_write(path, stride, fn(v) {
            camera.set_angular_sensibility(v)
          }),
          None,
        )
      "panningSensibility" =>
        builtin_binding(
          name,
          owner_id,
          path,
          builtin_scalar_write(path, stride, fn(v) {
            camera.set_panning_sensibility(v)
          }),
          None,
        )
      "wheelPrecision" =>
        builtin_binding(
          name,
          owner_id,
          path,
          builtin_scalar_write(path, stride, fn(v) {
            camera.set_wheel_precision(v)
          }),
          None,
        )
      "inertialAlphaOffset" =>
        builtin_binding(
          name,
          owner_id,
          path,
          builtin_scalar_write(path, stride, fn(v) {
            camera.set_inertial_alpha_offset(v)
          }),
          None,
        )
      "inertialBetaOffset" =>
        builtin_binding(
          name,
          owner_id,
          path,
          builtin_scalar_write(path, stride, fn(v) {
            camera.set_inertial_beta_offset(v)
          }),
          None,
        )
      "inertialRadiusOffset" =>
        builtin_binding(
          name,
          owner_id,
          path,
          builtin_scalar_write(path, stride, fn(v) {
            camera.set_inertial_radius_offset(v)
          }),
          None,
        )
      "inertialPanningX" =>
        builtin_binding(
          name,
          owner_id,
          path,
          builtin_scalar_write(path, stride, fn(v) {
            camera.set_inertial_panning_x(v)
          }),
          None,
        )
      "inertialPanningY" =>
        builtin_binding(
          name,
          owner_id,
          path,
          builtin_scalar_write(path, stride, fn(v) {
            camera.set_inertial_panning_y(v)
          }),
          None,
        )
      "target" => {
        animation_expect_stride(path, stride, 3)
        builtin_binding(
          name,
          owner_id,
          path,
          fn(values, offset) {
            camera.target.set(
              values[offset],
              values[offset + 1],
              values[offset + 2],
            )
          },
          None,
        )
      }
      "target.x" | "target.y" | "target.z" => {
        animation_expect_stride(path, stride, 1)
        let leaf = animation_string_has_suffix(path, ".x")
        let leaf_y = animation_string_has_suffix(path, ".y")
        builtin_binding(
          name,
          owner_id,
          path,
          fn(values, offset) {
            let v = values[offset]
            if leaf {
              camera.target.set_x(v)
            } else if leaf_y {
              camera.target.set_y(v)
            } else {
              camera.target.set_z(v)
            }
          },
          None,
        )
      }
      _ =>
        raise animation_error(
          builtin_target_unsupported("ArcRotateCamera", path),
        )
    }
  })
}

///|
fn builtin_light_node_binding(
  light : Light,
  path : String,
  stride : Int32,
) -> PropertyAnimationBinding raise MoonbabyError {
  let node = light.as_node()
  animation_node_binding(node, path, stride)
}

///|
/// Built-in property target for any scene light.
pub fn create_light_property_animation_target(
  light : Light,
) -> PropertyAnimationTarget {
  PropertyAnimationTarget::from_resolver(fn(path, stride) raise MoonbabyError {
    let owner_id = fn() { light.id() }
    let name = Some(light.as_node().name())
    match path {
      "intensity" => {
        animation_expect_stride(path, stride, 1)
        builtin_binding(
          name,
          owner_id,
          path,
          fn(values, offset) {
            let v = values[offset]
            match light {
              Light::Hemispheric(l) => l.set_intensity(v)
              Light::Directional(l) => l.set_intensity(v)
              Light::Point(l) => l.set_intensity(v)
              Light::Spot(l) => l.set_intensity(v)
            }
          },
          None,
        )
      }
      "range" => {
        animation_expect_stride(path, stride, 1)
        match light {
          Light::Point(p) =>
            builtin_binding(
              name,
              owner_id,
              path,
              fn(values, offset) { p.set_range(values[offset]) },
              None,
            )
          Light::Spot(s) =>
            builtin_binding(
              name,
              owner_id,
              path,
              fn(values, offset) { s.set_range(values[offset]) },
              None,
            )
          _ => raise animation_error(builtin_target_unsupported("Light", path))
        }
      }
      "angle" => {
        animation_expect_stride(path, stride, 1)
        match light {
          Light::Spot(l) =>
            builtin_binding(
              name,
              owner_id,
              path,
              fn(values, offset) { l.set_angle(values[offset]) },
              None,
            )
          _ => raise animation_error(builtin_target_unsupported("Light", path))
        }
      }
      "exponent" => {
        animation_expect_stride(path, stride, 1)
        match light {
          Light::Spot(l) =>
            builtin_binding(
              name,
              owner_id,
              path,
              fn(values, offset) { l.set_exponent(values[offset]) },
              None,
            )
          _ => raise animation_error(builtin_target_unsupported("Light", path))
        }
      }
      "direction" | "direction.x" | "direction.y" | "direction.z" => {
        let dir = match light {
          Light::Hemispheric(l) => Some(l.direction)
          Light::Directional(l) => Some(l.direction)
          Light::Spot(l) => Some(l.direction)
          Light::Point(_) => None
        }
        match dir {
          None =>
            raise animation_error(builtin_target_unsupported("Light", path))
          Some(d) =>
            if path == "direction" {
              animation_expect_stride(path, stride, 3)
              builtin_binding(
                name,
                owner_id,
                path,
                fn(values, offset) {
                  d.set(values[offset], values[offset + 1], values[offset + 2])
                },
                None,
              )
            } else {
              animation_expect_stride(path, stride, 1)
              let leaf_x = animation_string_has_suffix(path, ".x")
              let leaf_y = animation_string_has_suffix(path, ".y")
              builtin_binding(
                name,
                owner_id,
                path,
                fn(values, offset) {
                  let v = values[offset]
                  if leaf_x {
                    d.set_x(v)
                  } else if leaf_y {
                    d.set_y(v)
                  } else {
                    d.set_z(v)
                  }
                },
                None,
              )
            }
        }
      }
      "diffuse"
      | "diffuse.r"
      | "diffuse.g"
      | "diffuse.b"
      | "diffuseColor"
      | "diffuseColor.r"
      | "diffuseColor.g"
      | "diffuseColor.b" => {
        let get = fn() {
          match light {
            Light::Hemispheric(l) => l.diffuse_color
            Light::Directional(l) => l.diffuse
            Light::Point(l) => l.diffuse
            Light::Spot(l) => l.diffuse
          }
        }
        let set = fn(color : @math.Color3) {
          match light {
            Light::Hemispheric(l) => l.set_diffuse_color(color)
            Light::Directional(l) => l.set_diffuse(color)
            Light::Point(l) => l.set_diffuse(color)
            Light::Spot(l) => l.set_diffuse(color)
          }
        }
        builtin_binding(
          name,
          owner_id,
          path,
          builtin_color_write(path, stride, get, set),
          None,
        )
      }
      "specular"
      | "specular.r"
      | "specular.g"
      | "specular.b"
      | "specularColor"
      | "specularColor.r"
      | "specularColor.g"
      | "specularColor.b" => {
        let get = fn() {
          match light {
            Light::Hemispheric(l) => l.specular_color
            Light::Directional(l) => l.specular
            Light::Point(l) => l.specular
            Light::Spot(l) => l.specular
          }
        }
        let set = fn(color : @math.Color3) {
          match light {
            Light::Hemispheric(l) => l.set_specular_color(color)
            Light::Directional(l) => l.set_specular(color)
            Light::Point(l) => l.set_specular(color)
            Light::Spot(l) => l.set_specular(color)
          }
        }
        builtin_binding(
          name,
          owner_id,
          path,
          builtin_color_write(path, stride, get, set),
          None,
        )
      }
      "groundColor" | "groundColor.r" | "groundColor.g" | "groundColor.b" =>
        match light {
          Light::Hemispheric(l) =>
            builtin_binding(
              name,
              owner_id,
              path,
              builtin_color_write(path, stride, fn() { l.ground_color }, fn(c) {
                l.set_ground_color(c)
              }),
              None,
            )
          _ => raise animation_error(builtin_target_unsupported("Light", path))
        }
      "position"
      | "position.x"
      | "position.y"
      | "position.z"
      | "scaling"
      | "scaling.x"
      | "scaling.y"
      | "scaling.z"
      | "rotationQuaternion"
      | "rotationQuaternion.x"
      | "rotationQuaternion.y"
      | "rotationQuaternion.z"
      | "rotationQuaternion.w"
      | "visible" => builtin_light_node_binding(light, path, stride)
      _ => raise animation_error(builtin_target_unsupported("Light", path))
    }
  })
}

///|
fn builtin_material_binding(
  material : @material.Material,
  path : String,
  stride : Int32,
  owner_id : () -> Int32,
) -> PropertyAnimationBinding raise MoonbabyError {
  let mark = fn() { @material.mark_material_ubo_dirty(material) }
  let name : String? = None
  let simple_f = fn(write : (FixedArray[Double], Int32) -> Unit) {
    builtin_binding(name, owner_id, path, write, Some(mark))
  }
  match material {
    @material.Material::Standard(props) =>
      match path {
        "diffuseColor"
        | "diffuseColor.r"
        | "diffuseColor.g"
        | "diffuseColor.b"
        | "diffuse"
        | "diffuse.r"
        | "diffuse.g"
        | "diffuse.b" =>
          simple_f(
            builtin_color_write(path, stride, fn() { props.diffuse_color }, fn(
              c,
            ) {
              props.diffuse_color = c
            }),
          )
        "emissiveColor"
        | "emissiveColor.r"
        | "emissiveColor.g"
        | "emissiveColor.b"
        | "emissive"
        | "emissive.r"
        | "emissive.g"
        | "emissive.b" =>
          simple_f(
            builtin_color_write(path, stride, fn() { props.emissive_color }, fn(
              c,
            ) {
              props.emissive_color = c
            }),
          )
        "ambientColor"
        | "ambientColor.r"
        | "ambientColor.g"
        | "ambientColor.b"
        | "ambient"
        | "ambient.r"
        | "ambient.g"
        | "ambient.b" =>
          simple_f(
            builtin_color_write(path, stride, fn() { props.ambient_color }, fn(
              c,
            ) {
              props.ambient_color = c
            }),
          )
        "specularColor"
        | "specularColor.r"
        | "specularColor.g"
        | "specularColor.b"
        | "specular"
        | "specular.r"
        | "specular.g"
        | "specular.b" =>
          simple_f(
            builtin_color_write(path, stride, fn() { props.specular_color }, fn(
              c,
            ) {
              props.specular_color = c
            }),
          )
        "alpha" =>
          simple_f(
            builtin_scalar_write(path, stride, fn(v) { props.alpha = v }),
          )
        "specularPower" =>
          simple_f(
            builtin_scalar_write(path, stride, fn(v) {
              props.specular_power = v
            }),
          )
        "alphaCutOff" =>
          simple_f(
            builtin_scalar_write(path, stride, fn(v) { props.alpha_cut_off = v }),
          )
        "reflectionLevel" =>
          simple_f(
            builtin_scalar_write(path, stride, fn(v) {
              props.reflection_level = v
            }),
          )
        "uvScale" => {
          animation_expect_stride(path, stride, 2)
          simple_f(fn(values, offset) {
            props.uv_scale = (values[offset], values[offset + 1])
          })
        }
        "uvOffset" => {
          animation_expect_stride(path, stride, 2)
          simple_f(fn(values, offset) {
            props.uv_offset = (values[offset], values[offset + 1])
          })
        }
        "disableLighting" =>
          simple_f(
            builtin_bool_write(path, stride, fn(b) {
              props.disable_lighting = b
            }),
          )
        "backFaceCulling" =>
          simple_f(
            builtin_bool_write(path, stride, fn(b) {
              props.back_face_culling = b
            }),
          )
        _ =>
          raise animation_error(
            builtin_target_unsupported("StandardMaterial", path),
          )
      }
    @material.Material::Pbr(props) =>
      match path {
        "baseColor"
        | "baseColor.r"
        | "baseColor.g"
        | "baseColor.b"
        | "baseColorFactor"
        | "baseColorFactor.r"
        | "baseColorFactor.g"
        | "baseColorFactor.b"
        | "baseColorFactor.a" => {
          let is_alpha = animation_string_has_suffix(path, ".a")
          let leaf = if animation_string_has_suffix(path, ".r") {
            Some(0)
          } else if animation_string_has_suffix(path, ".g") {
            Some(1)
          } else if animation_string_has_suffix(path, ".b") {
            Some(2)
          } else {
            None
          }
          let current = fn() {
            props.base_color_factor.unwrap_or(@math.Color4::{
              r: 1.0,
              g: 1.0,
              b: 1.0,
              a: 1.0,
            })
          }
          if is_alpha {
            simple_f(
              builtin_scalar_write(path, stride, fn(v) {
                let c = current()
                props.base_color_factor = Some(@math.Color4::{
                  r: c.r,
                  g: c.g,
                  b: c.b,
                  a: v,
                })
              }),
            )
          } else {
            match leaf {
              Some(component) => {
                animation_expect_stride(path, stride, 1)
                simple_f(fn(values, offset) {
                  let c = current()
                  let v = values[offset]
                  props.base_color_factor = Some(
                    match component {
                      0 => @math.Color4::{ r: v, g: c.g, b: c.b, a: c.a, }
                      1 => @math.Color4::{ r: c.r, g: v, b: c.b, a: c.a, }
                      _ => @math.Color4::{ r: c.r, g: c.g, b: v, a: c.a, }
                    },
                  )
                })
              }
              None => {
                animation_expect_stride(path, stride, 4)
                simple_f(fn(values, offset) {
                  props.base_color_factor = Some(@math.Color4::{
                    r: values[offset],
                    g: values[offset + 1],
                    b: values[offset + 2],
                    a: values[offset + 3],
                  })
                })
              }
            }
          }
        }
        "emissiveColor"
        | "emissiveColor.r"
        | "emissiveColor.g"
        | "emissiveColor.b"
        | "emissive"
        | "emissive.r"
        | "emissive.g"
        | "emissive.b" => {
          let leaf = if animation_string_has_suffix(path, ".r") {
            Some(0)
          } else if animation_string_has_suffix(path, ".g") {
            Some(1)
          } else if animation_string_has_suffix(path, ".b") {
            Some(2)
          } else {
            None
          }
          let current = fn() {
            props._emissive_color.unwrap_or(@math.Color3::{
              r: 0.0,
              g: 0.0,
              b: 0.0,
            })
          }
          match leaf {
            Some(component) => {
              animation_expect_stride(path, stride, 1)
              simple_f(fn(values, offset) {
                let c = current()
                let v = values[offset]
                let next = match component {
                  0 => @math.Color3::{ r: v, g: c.g, b: c.b, }
                  1 => @math.Color3::{ r: c.r, g: v, b: c.b, }
                  _ => @math.Color3::{ r: c.r, g: c.g, b: v, }
                }
                @material.set_pbr_emissive(props, next)
              })
            }
            None => {
              animation_expect_stride(path, stride, 3)
              simple_f(fn(values, offset) {
                @material.set_pbr_emissive(props, @math.Color3::{
                  r: values[offset],
                  g: values[offset + 1],
                  b: values[offset + 2],
                })
              })
            }
          }
        }
        "alpha" =>
          simple_f(
            builtin_scalar_write(path, stride, fn(v) { props.alpha = v }),
          )
        "metallic" =>
          simple_f(
            builtin_scalar_write(path, stride, fn(v) {
              props.metallic_factor = v
            }),
          )
        "roughness" =>
          simple_f(
            builtin_scalar_write(path, stride, fn(v) {
              props.roughness_factor = v
            }),
          )
        "reflectance" =>
          simple_f(
            builtin_scalar_write(path, stride, fn(v) { props.reflectance = v }),
          )
        "directIntensity" =>
          simple_f(
            builtin_scalar_write(path, stride, fn(v) {
              props.direct_intensity = v
            }),
          )
        "environmentIntensity" =>
          simple_f(
            builtin_scalar_write(path, stride, fn(v) {
              props.environment_intensity = v
            }),
          )
        "normalScale" =>
          simple_f(
            builtin_scalar_write(path, stride, fn(v) {
              props.normal_texture_scale = v
            }),
          )
        "occlusionStrength" =>
          simple_f(
            builtin_scalar_write(path, stride, fn(v) {
              props.occlusion_strength = v
            }),
          )
        "doubleSided" =>
          simple_f(
            builtin_bool_write(path, stride, fn(b) { props.double_sided = b }),
          )
        "alphaBlend" =>
          simple_f(
            builtin_bool_write(path, stride, fn(b) { props.alpha_blend = b }),
          )
        "enableSpecularAA" =>
          simple_f(
            builtin_bool_write(path, stride, fn(b) {
              props.enable_specular_aa = b
            }),
          )
        _ =>
          raise animation_error(builtin_target_unsupported("PbrMaterial", path))
      }
  }
}

///|
/// Built-in property target for Standard/PBR materials. Feature-changing
/// fields still require the caller to rebuild the material/renderables.
pub fn create_material_property_animation_target(
  material : @material.Material,
) -> PropertyAnimationTarget {
  let owner_id_value = next_entity_id()
  PropertyAnimationTarget::from_resolver(fn(path, stride) raise MoonbabyError {
    builtin_material_binding(material, path, stride, fn() { owner_id_value })
  })
}
