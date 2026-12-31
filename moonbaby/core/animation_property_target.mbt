// Strongly typed property target adapter (approved S8 D3 mapping of the
// upstream `target: object` reflection API).

///|
/// Runtime writer resolved for one property track.
pub struct PropertyAnimationBinding {
  target_name : String?
  mix_target_id : () -> Int32
  mix_property : String
  write : (FixedArray[Double], Int32) -> Unit
  after_write : (() -> Unit)?
}

///|
/// A strongly typed property animation target. Custom MoonBit structs provide
/// their own path resolver; built-in constructors cover scene nodes, cameras,
/// lights and materials.
pub struct PropertyAnimationTarget {
  resolve : (String, Int32) -> PropertyAnimationBinding raise MoonbabyError
}

///|
pub fn PropertyAnimationTarget::from_resolver(
  resolve : (String, Int32) -> PropertyAnimationBinding raise MoonbabyError,
) -> PropertyAnimationTarget {
  { resolve, }
}

///|
pub fn resolve_property_binding(
  target : PropertyAnimationTarget,
  path : String,
  stride : Int32,
) -> PropertyAnimationBinding raise MoonbabyError {
  (target.resolve)(path, stride)
}

///|
fn animation_expect_stride(
  path : String,
  actual : Int32,
  expected : Int32,
) -> Unit raise MoonbabyError {
  if actual != expected {
    raise animation_error(
      "Animation property \"" +
      path +
      "\" expects " +
      expected.to_string() +
      " value(s), got " +
      actual.to_string(),
    )
  }
}

///|
fn animation_node_binding(
  node : &SceneNode,
  path : String,
  stride : Int32,
) -> PropertyAnimationBinding raise MoonbabyError {
  let target_name = Some(node.name())
  let mix_id = fn() { node.node_state().entity_id() }
  match path {
    "position" => {
      animation_expect_stride(path, stride, 3)
      {
        target_name,
        mix_target_id: mix_id,
        mix_property: path,
        write: fn(values, offset) {
          node
          .position()
          .set(values[offset], values[offset + 1], values[offset + 2])
        },
        after_write: None,
      }
    }
    "position.x" => {
      animation_expect_stride(path, stride, 1)
      {
        target_name,
        mix_target_id: mix_id,
        mix_property: path,
        write: fn(values, offset) { node.position().set_x(values[offset]) },
        after_write: None,
      }
    }
    "position.y" => {
      animation_expect_stride(path, stride, 1)
      {
        target_name,
        mix_target_id: mix_id,
        mix_property: path,
        write: fn(values, offset) { node.position().set_y(values[offset]) },
        after_write: None,
      }
    }
    "position.z" => {
      animation_expect_stride(path, stride, 1)
      {
        target_name,
        mix_target_id: mix_id,
        mix_property: path,
        write: fn(values, offset) { node.position().set_z(values[offset]) },
        after_write: None,
      }
    }
    "scaling" => {
      animation_expect_stride(path, stride, 3)
      {
        target_name,
        mix_target_id: mix_id,
        mix_property: path,
        write: fn(values, offset) {
          node
          .scaling()
          .set(values[offset], values[offset + 1], values[offset + 2])
        },
        after_write: None,
      }
    }
    "scaling.x" => {
      animation_expect_stride(path, stride, 1)
      {
        target_name,
        mix_target_id: mix_id,
        mix_property: path,
        write: fn(values, offset) { node.scaling().set_x(values[offset]) },
        after_write: None,
      }
    }
    "scaling.y" => {
      animation_expect_stride(path, stride, 1)
      {
        target_name,
        mix_target_id: mix_id,
        mix_property: path,
        write: fn(values, offset) { node.scaling().set_y(values[offset]) },
        after_write: None,
      }
    }
    "scaling.z" => {
      animation_expect_stride(path, stride, 1)
      {
        target_name,
        mix_target_id: mix_id,
        mix_property: path,
        write: fn(values, offset) { node.scaling().set_z(values[offset]) },
        after_write: None,
      }
    }
    "rotationQuaternion" => {
      animation_expect_stride(path, stride, 4)
      {
        target_name,
        mix_target_id: mix_id,
        mix_property: path,
        write: fn(values, offset) {
          node
          .rotation_quaternion()
          .set(
            values[offset],
            values[offset + 1],
            values[offset + 2],
            values[offset + 3],
          )
        },
        after_write: None,
      }
    }
    "rotationQuaternion.x" => {
      animation_expect_stride(path, stride, 1)
      {
        target_name,
        mix_target_id: mix_id,
        mix_property: path,
        write: fn(values, offset) {
          node.rotation_quaternion().set_x(values[offset])
        },
        after_write: None,
      }
    }
    "rotationQuaternion.y" => {
      animation_expect_stride(path, stride, 1)
      {
        target_name,
        mix_target_id: mix_id,
        mix_property: path,
        write: fn(values, offset) {
          node.rotation_quaternion().set_y(values[offset])
        },
        after_write: None,
      }
    }
    "rotationQuaternion.z" => {
      animation_expect_stride(path, stride, 1)
      {
        target_name,
        mix_target_id: mix_id,
        mix_property: path,
        write: fn(values, offset) {
          node.rotation_quaternion().set_z(values[offset])
        },
        after_write: None,
      }
    }
    "rotationQuaternion.w" => {
      animation_expect_stride(path, stride, 1)
      {
        target_name,
        mix_target_id: mix_id,
        mix_property: path,
        write: fn(values, offset) {
          node.rotation_quaternion().set_w(values[offset])
        },
        after_write: None,
      }
    }
    "visible" => {
      animation_expect_stride(path, stride, 1)
      {
        target_name,
        mix_target_id: mix_id,
        mix_property: path,
        write: fn(values, offset) { node.set_visible(values[offset] != 0.0) },
        after_write: None,
      }
    }
    _ =>
      raise animation_error(
        "Animation property path \"" + path + "\" is not supported on SceneNode",
      )
  }
}

///|
/// Built-in property target for a scene node.
pub fn create_node_property_animation_target(
  node : &SceneNode,
) -> PropertyAnimationTarget {
  PropertyAnimationTarget::from_resolver((path, stride) => {
    animation_node_binding(node, path, stride)
  })
}

///|
/// Public constructor for custom MoonBit property bindings.
pub fn PropertyAnimationBinding::new(
  target_name : String?,
  mix_target_id : () -> Int32,
  mix_property : String,
  write : (FixedArray[Double], Int32) -> Unit,
  after_write? : () -> Unit,
) -> PropertyAnimationBinding {
  { target_name, mix_target_id, mix_property, write, after_write, }
}
