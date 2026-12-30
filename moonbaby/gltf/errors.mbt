// glTF loader error domain (pure, target-agnostic).

///|
pub suberror GltfError {
  InvalidDocument(String)
  Unsupported(String)
  Resource(String)
}

///|
pub fn GltfError::message(self : GltfError) -> String {
  match self {
    InvalidDocument(msg) => msg
    Unsupported(msg) => msg
    Resource(msg) => msg
  }
}
