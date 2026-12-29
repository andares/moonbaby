///|
test "shader error messages" {
  assert_eq(
    ShaderError::DuplicateFragment("x").message(),
    "Duplicate shader fragment id: x",
  )
  assert_eq(
    ShaderError::MissingDependency("x").message(),
    "Missing shader fragment dependency: x",
  )
  assert_eq(
    ShaderError::CyclicDependency.message(),
    "Cyclic shader fragment dependency",
  )
}
