// Small JSON access helpers used by the pure glTF parser.

///|
fn gltf_fail(msg : String) -> GltfError {
  GltfError::InvalidDocument(msg)
}

///|
fn as_object(v : Json, what : String) -> Map[String, Json] raise GltfError {
  match v {
    Json::Object(m) => m
    _ => raise gltf_fail("glTF: expected object for " + what)
  }
}

///|
fn as_array(v : Json, what : String) -> Array[Json] raise GltfError {
  match v {
    Json::Array(a) => a
    _ => raise gltf_fail("glTF: expected array for " + what)
  }
}

///|
fn as_number(v : Json, what : String) -> Double raise GltfError {
  match v {
    Json::Number(n, ..) => n
    _ => raise gltf_fail("glTF: expected number for " + what)
  }
}

///|
fn as_int(v : Json, what : String) -> Int32 raise GltfError {
  let n = as_number(v, what)
  if n < 0.0 || n > 2147483647.0 || n != n.floor() {
    raise gltf_fail("glTF: expected non-negative integer for " + what)
  }
  n.to_int()
}

///|
fn as_bool(v : Json, what : String) -> Bool raise GltfError {
  match v {
    Json::True => true
    Json::False => false
    _ => raise gltf_fail("glTF: expected boolean for " + what)
  }
}

///|
fn field_obj_opt(
  obj : Map[String, Json],
  key : String,
) -> Map[String, Json]? raise GltfError {
  match obj.get(key) {
    Some(Json::Object(m)) => Some(m)
    Some(_) => raise gltf_fail("glTF: expected object for " + key)
    None => None
  }
}

///|
fn field_arr_opt(
  obj : Map[String, Json],
  key : String,
) -> Array[Json]? raise GltfError {
  match obj.get(key) {
    Some(Json::Array(a)) => Some(a)
    Some(_) => raise gltf_fail("glTF: expected array for " + key)
    None => None
  }
}

///|
fn field_int_opt(
  obj : Map[String, Json],
  key : String,
) -> Int32? raise GltfError {
  match obj.get(key) {
    Some(v) => Some(as_int(v, key))
    None => None
  }
}

///|
fn field_str_opt(
  obj : Map[String, Json],
  key : String,
) -> String? raise GltfError {
  match obj.get(key) {
    Some(Json::String(s)) => Some(s)
    Some(_) => raise gltf_fail("glTF: expected string for " + key)
    None => None
  }
}

///|
fn field_bool_opt(
  obj : Map[String, Json],
  key : String,
) -> Bool? raise GltfError {
  match obj.get(key) {
    Some(v) => Some(as_bool(v, key))
    None => None
  }
}

///|
fn required_obj(
  obj : Map[String, Json],
  key : String,
) -> Map[String, Json] raise GltfError {
  match obj.get(key) {
    Some(v) => as_object(v, key)
    None => raise gltf_fail("glTF: missing object " + key)
  }
}

///|
fn required_arr(
  obj : Map[String, Json],
  key : String,
) -> Array[Json] raise GltfError {
  match obj.get(key) {
    Some(v) => as_array(v, key)
    None => raise gltf_fail("glTF: missing array " + key)
  }
}

///|
fn required_index(
  obj : Map[String, Json],
  key : String,
) -> Int32 raise GltfError {
  match obj.get(key) {
    Some(v) => as_int(v, key)
    None => raise gltf_fail("glTF: missing integer " + key)
  }
}
