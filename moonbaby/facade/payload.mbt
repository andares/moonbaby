// JS payload builders for rejected errors, screenshots and pick callbacks.

///|
fn error_object(code : Int32, message : String) -> @js.JsValue {
  let obj = @js.JsValue::object()
  obj.set("code", @js.JsValue::from_int(code))
  obj.set("message", @js.JsValue::from_string(message))
  obj
}

///|
fn moonbaby_error_code(err : @core.MoonbabyError) -> Int32 {
  match err {
    @core.MoonbabyError::LiteError(code, _) => code
    @core.MoonbabyError::Gpu(_) => -1
  }
}

///|
fn moonbaby_error_object(err : @core.MoonbabyError) -> @js.JsValue {
  error_object(moonbaby_error_code(err), @core.decode_error(err))
}

///|
fn screenshot_object(shot : @core.Screenshot) -> @js.JsValue {
  let obj = @js.JsValue::object()
  obj.set("width", @js.JsValue::from_int(shot.width))
  obj.set("height", @js.JsValue::from_int(shot.height))
  obj.set("data", @js.JsValue::from_bytes(shot.data))
  obj
}

///|
fn point_array(point : @math.Vec3) -> @js.JsValue {
  @js.JsValue::from_fixed_array([
    @js.JsValue::from_double(point.x),
    @js.JsValue::from_double(point.y),
    @js.JsValue::from_double(point.z),
  ])
}

///|
fn pick_info_object(info : @picking.PickingInfo) -> @js.JsValue {
  let obj = @js.JsValue::object()
  obj.set("hit", @js.JsValue::from_bool(info.hit))
  let id = match info.picked_mesh {
    Some(mesh) =>
      match mesh.get_id() {
        Some(text) => @js.JsValue::from_string(text)
        None => @js.JsValue::null()
      }
    None => @js.JsValue::null()
  }
  obj.set("id", id)
  let point = match info.picked_point {
    Some(value) => point_array(value)
    None => @js.JsValue::null()
  }
  obj.set("point", point)
  obj.set("distance", @js.JsValue::from_double(info.distance))
  obj.set("faceId", @js.JsValue::from_int(info.face_id))
  obj.set("thinInstanceIndex", @js.JsValue::from_int(info.thin_instance_index))
  obj
}

///|
fn deliver_pick(callback : @js.JsValue, info : @picking.PickingInfo) -> Unit {
  js_invoke1(callback, pick_info_object(info))
}
