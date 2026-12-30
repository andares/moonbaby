// White-box branch coverage for HDR / .env private helpers.

///|
test "HDR parser line endings, missing FORMAT, and resolution edge cases" {
  // CRLF header without FORMAT and without trailing blank line (EOF ends header loop).
  let crlf = b"#?RADIANCE\r\nFORMAT=32-bit_rle_rgbe\r\n\r\n-Y 1 +X 1\r\n\x80\x80\x80\x80"
  let img = parse_rgbe(crlf)
  assert_eq(img.width, 1)
  assert_eq(img.data[0], 0.5)
  // Resolution unanchored prefix + tabs.
  let res_bytes = b"#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n\nprefix -Y\t2\t+X\t4 suffix\n" +
    Bytes::make(2 * 4 * 4, b'\x80')
  let img2 = parse_rgbe(res_bytes)
  assert_eq(img2.width, 4)
  assert_eq(img2.height, 2)
  // Malformed resolution variants hit every guard in parse_resolution_line.
  let bads = [
    "-Y 1 +X 0", "-Y 1 +X", "-Y1 +X 2", "-Y 1 X 2", "-Y 1 +Y 2", "foo -Y ",
  ]
  for s in bads {
    assert_true(parse_resolution_line(s) is None, msg=s)
  }
  assert_true(parse_resolution_line("-Y 8 +X 8") == Some((8, 8)))
  let eof_msg = try {
    ignore(parse_rgbe(b"#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n"))
    "none"
  } catch {
    e => e.message()
  }
  assert_true(eof_msg.contains("resolution"))
  // RLE literal of exactly 128 bytes (a == 128 takes literal branch with a > 128 false).
  let w = 128
  let head = b"#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n-Y 1 +X 128\n\x02\x02\x00\x80"
  let mut body = b""
  for ch in 0..<4 {
    let _ = ch
    let part = Bytes::makei(129, fn(i) {
      if i == 0 {
        128
      } else {
        (i % 200).to_byte()
      }
    })
    body = body + part
  }
  let img3 = parse_rgbe(head + body)
  assert_eq(img3.width, w)
  // Old-style flat scanline with first bytes [2,2] and width 16 -> RLE width mismatch branch,
  // and width 4 with first bytes [2,2] -> non-RLE path (width < 8).
  let small = parse_rgbe(
    b"#?RADIANCE\n\n-Y 1 +X 4\n\x02\x02\x01\x01\x80\x80\x80\x80\x80\x80\x80\x80\x80\x80\x80\x80",
  )
  assert_eq(small.width, 4)
  // total_weight == 0 guard branch (width*height == 0 impossible via parse_rgbe; call SH directly with 0 width).
  let zero_sh = compute_sh_from_equirect(FixedArray::make(3, 0.0), 0, 1)
  assert_eq(zero_sh.length(), 27)
}

///|
test "parse_env_file structural error branches" {
  let bad_json_type = b"\x86\x16\x87\x96\xf6\xd6\x96\x36[]\x00"
  assert_true(env_err_text2(bad_json_type).contains("object"))
  let no_width = b"\x86\x16\x87\x96\xf6\xd6\x96\x36{}\x00"
  assert_true(env_err_text2(no_width).contains("width"))
  let nonint_w = b"\x86\x16\x87\x96\xf6\xd6\x96\x36{\"width\":1.5}\x00"
  assert_true(env_err_text2(nonint_w).contains("width"))
  let bad_irr_arr = b"\x86\x16\x87\x96\xf6\xd6\x96\x36{\"width\":8,\"irradiance\":{\"x\":\"s\"}}\x00"
  assert_true(env_err_text2(bad_irr_arr).contains("irradiance"))
  let bad_irr_elem = b"\x86\x16\x87\x96\xf6\xd6\x96\x36{\"width\":8,\"irradiance\":{\"x\":[1,\"a\",2],\"y\":[1,2,3],\"z\":[1,2,3],\"xx\":[1,2,3],\"yy\":[1,2,3],\"zz\":[1,2,3],\"yz\":[1,2,3],\"zx\":[1,2,3],\"xy\":[1,2,3]},\"specular\":{\"mipmaps\":[]}}\x00"
  assert_true(env_err_text2(bad_irr_elem).contains("irradiance"))
  let bad_spec = b"\x86\x16\x87\x96\xf6\xd6\x96\x36{\"width\":8,\"irradiance\":{\"x\":[1,2,3],\"y\":[1,2,3],\"z\":[1,2,3],\"xx\":[1,2,3],\"yy\":[1,2,3],\"zz\":[1,2,3],\"yz\":[1,2,3],\"zx\":[1,2,3],\"xy\":[1,2,3]},\"specular\":{}}\x00"
  assert_true(env_err_text2(bad_spec).contains("mipmaps"))
  let bad_entry = b"\x86\x16\x87\x96\xf6\xd6\x96\x36{\"width\":8,\"irradiance\":{\"x\":[1,2,3],\"y\":[1,2,3],\"z\":[1,2,3],\"xx\":[1,2,3],\"yy\":[1,2,3],\"zz\":[1,2,3],\"yz\":[1,2,3],\"zx\":[1,2,3],\"xy\":[1,2,3]},\"specular\":{\"mipmaps\":[1]}}\x00"
  assert_true(env_err_text2(bad_entry).contains("mipmap entry"))
  let no_len = b"\x86\x16\x87\x96\xf6\xd6\x96\x36{\"width\":8,\"irradiance\":{\"x\":[1,2,3],\"y\":[1,2,3],\"z\":[1,2,3],\"xx\":[1,2,3],\"yy\":[1,2,3],\"zz\":[1,2,3],\"yz\":[1,2,3],\"zx\":[1,2,3],\"xy\":[1,2,3]},\"specular\":{\"mipmaps\":[{\"position\":-1}]}}\x00"
  assert_true(env_err_text2(no_len).contains("position/length"))
  let neg_pos = b"\x86\x16\x87\x96\xf6\xd6\x96\x36{\"width\":8,\"imageType\":\"image/png\",\"irradiance\":{\"x\":[1,2,3],\"y\":[1,2,3],\"z\":[1,2,3],\"xx\":[1,2,3],\"yy\":[1,2,3],\"zz\":[1,2,3],\"yz\":[1,2,3],\"zx\":[1,2,3],\"xy\":[1,2,3]},\"specular\":{\"mipmaps\":[{\"position\":-1,\"length\":2}]}}\x00"
  assert_true(env_err_text2(neg_pos).contains("out of bounds"))
  // Near-Int32-max positions must be rejected before narrowing/addition can
  // overflow and abort Bytes.exact_view.
  let huge_pos = b"\x86\x16\x87\x96\xf6\xd6\x96\x36{\"width\":8,\"imageType\":\"image/png\",\"irradiance\":{\"x\":[1,2,3],\"y\":[1,2,3],\"z\":[1,2,3],\"xx\":[1,2,3],\"yy\":[1,2,3],\"zz\":[1,2,3],\"yz\":[1,2,3],\"zx\":[1,2,3],\"xy\":[1,2,3]},\"specular\":{\"mipmaps\":[{\"position\":2147483647,\"length\":0}]}}\x00"
  assert_true(env_err_text2(huge_pos).contains("out of bounds"))
  let fractional_pos = b"\x86\x16\x87\x96\xf6\xd6\x96\x36{\"width\":8,\"imageType\":\"image/png\",\"irradiance\":{\"x\":[1,2,3],\"y\":[1,2,3],\"z\":[1,2,3],\"xx\":[1,2,3],\"yy\":[1,2,3],\"zz\":[1,2,3],\"yz\":[1,2,3],\"zx\":[1,2,3],\"xy\":[1,2,3]},\"specular\":{\"mipmaps\":[{\"position\":0.5,\"length\":0}]}}\x00"
  assert_true(env_err_text2(fractional_pos).contains("position/length"))
  let huge_width = b"\x86\x16\x87\x96\xf6\xd6\x96\x36{\"width\":2147483648}\x00"
  assert_true(env_err_text2(huge_width).contains("width"))
  let no_irr = b"\x86\x16\x87\x96\xf6\xd6\x96\x36{\"width\":8}\x00"
  assert_true(env_err_text2(no_irr).contains("irradiance"))
  let no_spec = b"\x86\x16\x87\x96\xf6\xd6\x96\x36{\"width\":8,\"irradiance\":{\"x\":[1,2,3],\"y\":[1,2,3],\"z\":[1,2,3],\"xx\":[1,2,3],\"yy\":[1,2,3],\"zz\":[1,2,3],\"yz\":[1,2,3],\"zx\":[1,2,3],\"xy\":[1,2,3]}}\x00"
  assert_true(env_err_text2(no_spec).contains("specular"))
  // imageType omitted -> defaults to image/png.
  let ok_min = b"\x86\x16\x87\x96\xf6\xd6\x96\x36{\"width\":4,\"irradiance\":{\"x\":[1,2,3],\"y\":[1,2,3],\"z\":[1,2,3],\"xx\":[1,2,3],\"yy\":[1,2,3],\"zz\":[1,2,3],\"yz\":[1,2,3],\"zx\":[1,2,3],\"xy\":[1,2,3]},\"specular\":{\"mipmaps\":[{\"position\":0,\"length\":0}]}}\x00"
  let p = parse_env_file(ok_min)
  assert_eq(p.mip_count, 3)
  assert_eq(p.image_type, "image/png")
  assert_eq(p.face_bytes[0].length(), 0)
}

///|
fn env_err_text2(bytes : Bytes) -> String {
  let mut out = ""
  ignore(parse_env_file(bytes)) catch {
    e => out = e.message()
  }
  out
}

///|
test "EnvironmentError message covers all three variants" {
  assert_eq(EnvironmentError::InvalidHdr("h").message(), "h")
  assert_eq(EnvironmentError::InvalidEnv("e").message(), "e")
  assert_eq(EnvironmentError::Unsupported("u").message(), "u")
}
