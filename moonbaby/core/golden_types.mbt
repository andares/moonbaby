// Golden case types for upstream-generated skybox and scene-size expectations.

///|
pub(all) struct SkyboxShaderGolden {
  id : String
  vertex_wgsl : String
  fragment_wgsl : String
}

///|
pub(all) struct SceneSizeGoldenCase {
  id : String
  has_bounds : Bool
  user_skybox_size : Double
  has_user_size : Bool
  upper_limit : Double
  has_upper_limit : Bool
  ground_size : Double
  skybox_size : Double
  root : FixedArray[Double]
}
