// Golden case types for upstream-generated KTX1 expectations.

///|
pub(all) struct Ktx1GoldenCase {
  id : String
  bytes : Bytes
  width : Int32
  height : Int32
  mip_count : Int32
  format : String
  copy_widths : Array[Int32]
  copy_heights : Array[Int32]
  row_bytes : Array[Int32]
}

///|
pub(all) struct Ktx1ErrorCase {
  id : String
  bytes : Bytes
  message_part : String
}
