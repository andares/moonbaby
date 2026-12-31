// Reusable little-endian GPU upload scratch. The FixedArray backing storage is
// allocated once; the Bytes view is created once and observes in-place updates.

///|
fn upload_scratch_bytes(size : Int32) -> (FixedArray[Byte], Bytes) {
  let data = FixedArray::make(size, b'\x00')
  #trust_unsafe
  let bytes = data.unsafe_reinterpret_as_bytes()
  (data, bytes)
}

///|
fn upload_write_f32(
  data : FixedArray[Byte],
  index : Int32,
  value : Double,
) -> Unit {
  let bits = @float.Float::from_double(value).reinterpret_as_uint()
  let off = index * 4
  data[off] = (bits & 0xffU).reinterpret_as_int().to_byte()
  data[off + 1] = ((bits >> 8) & 0xffU).reinterpret_as_int().to_byte()
  data[off + 2] = ((bits >> 16) & 0xffU).reinterpret_as_int().to_byte()
  data[off + 3] = ((bits >> 24) & 0xffU).reinterpret_as_int().to_byte()
}

///|
fn upload_fill_f32(
  data : FixedArray[Byte],
  values : FixedArray[Double],
) -> Unit {
  for i, value in values {
    upload_write_f32(data, i, value)
  }
}
