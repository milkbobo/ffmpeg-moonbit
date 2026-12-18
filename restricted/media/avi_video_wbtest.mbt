///|
/// White-box tests for the AVI video track wiring (MSRLE / TSCC).
let avi_msrle4_b64 = "UklGRkQBAABBVkkgTElTVAABAABoZHJsYXZpaDgAAACghgEAAAAAAAAAAAAAAAAAAgAAAAAAAAABAAAAFgAAAAgAAAAEAAAAAAAAAAAAAAAAAAAAAAAAAExJU1S0AAAAc3RybHN0cmg4AAAAdmlkc21ybGUAAAAAAAAAAAAAAAABAAAACgAAAAAAAAACAAAAFgAAAP////8AAAAAAAAAAAgABABzdHJmaAAAACgAAAAIAAAABAAAAAEABAACAAAAAAAAAAAAAAAAAAAAEAAAABAAAAA1HQsApmYwABevVQCI+HoA+UGfAGqKxADb0+kATBwOAL1lMwAurlgAn/d9ABBAogCBiccA8tLsAGMbEQDUZDYATElTVDAAAABtb3ZpMDBkYxYAAAAIEAAABDIEVAAACHYAAAAIEjRWeAAAMDBkYwYAAAAEqwAAAAE="

///|
let avi_tscc24_b64 = "UklGRlQBAABBVkkgTElTVMAAAABoZHJsYXZpaDgAAACghgEAAAAAAAAAAAAAAAAAAgAAAAAAAAABAAAAWwAAABAAAAAIAAAAAAAAAAAAAAAAAAAAAAAAAExJU1R0AAAAc3RybHN0cmg4AAAAdmlkc3RzY2MAAAAAAAAAAAAAAAABAAAACgAAAAAAAAACAAAAWwAAAP////8AAAAAAAAAABAACABzdHJmKAAAACgAAAAQAAAACAAAAAEAGAB0c2NjAAAAAAAAAAAAAAAAAAAAAAAAAABMSVNUgAAAAG1vdmkwMGRjWwAAAHic42BgZ+aI0jjBwMAhqKLHUWn8l4GBQ8kxkmOGnREDA4dxXAvHds90BgYOl+r1HNdC5jAwcITOuMXxNf4iAwNH2lZWDpEsNgYGjvJLBhzGpdYMDAyMAPk5E0IAMDBkYxAAAAB4nGMR2fKBgYGBEQAJnQG+"

///|
test "AVI container: MSRLE stream decodes to RGB24 and rejects malformed inputs" {
  let avi = @base64.decode(avi_msrle4_b64) catch {
    _ => fail("invalid AVI MSRLE fixture base64")
  }
  let (info, frames) = avi_decode_frames(avi)
  guard info is {
    "format": "avi",
    "codec": "msrle",
    "width": Number(w, ..),
    "height": Number(h, ..),
    "pixel_format": "rgb24",
    "frame_count": Number(n, ..),
    ..
  } else {
    fail("unexpected AVI MSRLE info shape")
  }
  assert_eq(w.to_int(), 8)
  assert_eq(h.to_int(), 4)
  assert_eq(n.to_int(), 2)
  assert_eq(frames.length(), 2)
  assert_eq(frames[0].length(), 96)
  assert_eq(md5_hex(frames[0]), "3e4fc751f1257d0c2ded98a2039f9e3d")
  assert_eq(md5_hex(frames[1]), "f2c6d4e32d2bd372448f6bc8e5d2308c")
  // Unsupported BI_ fourcc at offset 188.
  let bad_codec : Array[Byte] = avi.to_array()
  bad_codec[188] = b'z'
  bad_codec[189] = b'z'
  bad_codec[190] = b'z'
  bad_codec[191] = b'z'
  try avi_decode_frames(Bytes::from_array(bad_codec)) catch {
    _ => ()
  } noraise {
    _ => fail("expected unsupported AVI codec rejection")
  }
  // Unsupported MSRLE depth (biBitCount 12) at offset 186.
  let bad_bpp : Array[Byte] = avi.to_array()
  bad_bpp[186] = (12).to_byte()
  bad_bpp[187] = (0).to_byte()
  try avi_decode_frames(Bytes::from_array(bad_bpp)) catch {
    _ => ()
  } noraise {
    _ => fail("expected unsupported AVI MSRLE depth rejection")
  }
  // Turn the video stream into an audio stream ("vids" -> "auds").
  let no_video : Array[Byte] = avi.to_array()
  no_video[108] = b'a'
  no_video[109] = b'u'
  no_video[110] = b'd'
  no_video[111] = b's'
  try avi_decode_frames(Bytes::from_array(no_video)) catch {
    _ => ()
  } noraise {
    _ => fail("expected AVI without video stream rejection")
  }
  try avi_decode_frames(avi[:100].to_owned()) catch {
    _ => ()
  } noraise {
    _ => fail("expected truncated AVI rejection")
  }
  try avi_decode_frames(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk AVI rejection")
  }
  try avi_decode_frames(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty AVI rejection")
  }
}

///|
test "AVI container: TSCC stream decodes to RGB24 and rejects malformed inputs" {
  let avi = @base64.decode(avi_tscc24_b64) catch {
    _ => fail("invalid AVI TSCC fixture base64")
  }
  let (info, frames) = avi_decode_frames(avi)
  guard info is {
    "format": "avi",
    "codec": "tscc",
    "width": Number(w, ..),
    "height": Number(h, ..),
    "pixel_format": "rgb24",
    "frame_count": Number(n, ..),
    ..
  } else {
    fail("unexpected AVI TSCC info shape")
  }
  assert_eq(w.to_int(), 16)
  assert_eq(h.to_int(), 8)
  assert_eq(n.to_int(), 2)
  assert_eq(frames.length(), 2)
  assert_eq(frames[0].length(), 384)
  assert_eq(md5_hex(frames[0]), "6d81647fd936324bd9bffcfc647becaf")
  assert_eq(md5_hex(frames[1]), "176d771c143a27aa9a832be313fd9d50")
  // Unsupported codec fourcc at offset 188.
  let bad_codec : Array[Byte] = avi.to_array()
  bad_codec[188] = b'z'
  bad_codec[189] = b'z'
  bad_codec[190] = b'z'
  bad_codec[191] = b'z'
  try avi_decode_frames(Bytes::from_array(bad_codec)) catch {
    _ => ()
  } noraise {
    _ => fail("expected unsupported AVI TSCC codec rejection")
  }
  // Corrupt the zlib header of the first TSCC packet at offset 232.
  let bad_zlib : Array[Byte] = avi.to_array()
  bad_zlib[232] = b'\xff'
  bad_zlib[233] = b'\xff'
  try avi_decode_frames(Bytes::from_array(bad_zlib)) catch {
    _ => ()
  } noraise {
    _ => fail("expected corrupt TSCC zlib rejection")
  }
  try avi_decode_frames(avi[:100].to_owned()) catch {
    _ => ()
  } noraise {
    _ => fail("expected truncated TSCC AVI rejection")
  }
  try avi_decode_frames(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk TSCC AVI rejection")
  }
  try avi_decode_frames(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty TSCC AVI rejection")
  }
}
///|
fn avi_test_push_bits(bits : Array[Int], value : Int, n : Int) -> Unit {
  for i in 0..<n {
    bits.push((value >> (n - 1 - i)) & 1)
  }
}

///|
fn avi_test_bits_bytes(bits : Array[Int]) -> Array[Byte] {
  let out : Array[Byte] = []
  let mut acc = 0
  let mut n = 0
  for b in bits {
    acc = (acc << 1) | (b & 1)
    n += 1
    if n == 8 {
      out.push(acc.to_byte())
      acc = 0
      n = 0
    }
  }
  if n > 0 {
    out.push((acc << (8 - n)).to_byte())
  }
  out
}

///|
fn avi_test_vp3_keyframe() -> Array[Byte] {
  let bits : Array[Int] = []
  avi_test_push_bits(bits, 0, 1) // keyframe
  avi_test_push_bits(bits, 0, 1) // skipped
  avi_test_push_bits(bits, 10, 6) // q index
  avi_test_push_bits(bits, 0, 4) // width code
  avi_test_push_bits(bits, 0, 4) // height code
  avi_test_push_bits(bits, 1, 5) // VP3 version 1
  avi_test_push_bits(bits, 0, 1) // keyframe coding type flag
  avi_test_push_bits(bits, 0, 2) // reserved
  avi_test_push_bits(bits, 0, 4) // dc y table 0
  avi_test_push_bits(bits, 0, 4) // dc c table 0
  avi_test_push_bits(bits, 0x27D, 11) // token 6 (fixed table 0)
  avi_test_push_bits(bits, 0, 12) // EOB run extra
  avi_test_push_bits(bits, 0, 16) // ac indices and padding
  avi_test_bits_bytes(bits)
}

///|
fn avi_test_msmpeg4v1_i_frame() -> Array[Byte] {
  let bits : Array[Int] = []
  avi_test_push_bits(bits, 0x00000100, 32) // start code
  avi_test_push_bits(bits, 0, 5) // frame number
  avi_test_push_bits(bits, 0, 2) // I picture
  avi_test_push_bits(bits, 2, 5) // qscale
  avi_test_push_bits(bits, 1, 5) // one slice row
  avi_test_push_bits(bits, 1, 1) // intra MCBPC symbol 0
  avi_test_push_bits(bits, 3, 4) // CBPY symbol 0 (v1 has no ac_pred bit)
  for _ in 0..<4 {
    avi_test_push_bits(bits, 4, 3) // luma DC level 0
  }
  for _ in 0..<2 {
    avi_test_push_bits(bits, 0, 2) // chroma DC level 0
  }
  avi_test_bits_bytes(bits)
}

///|
fn avi_test_tag(out : Array[Byte], tag : String) -> Unit {
  for i in 0..<4 {
    out.push(tag[i].to_byte())
  }
}

///|
fn avi_test_u32(out : Array[Byte], v : Int) -> Unit {
  out.push((v & 0xff).to_byte())
  out.push(((v >> 8) & 0xff).to_byte())
  out.push(((v >> 16) & 0xff).to_byte())
  out.push(((v >> 24) & 0xff).to_byte())
}

///|
fn avi_test_chunk(tag : String, body : Array[Byte]) -> Array[Byte] {
  let out : Array[Byte] = []
  avi_test_tag(out, tag)
  avi_test_u32(out, body.length())
  for b in body {
    out.push(b)
  }
  if (body.length() & 1) != 0 {
    out.push(b'\x00')
  }
  out
}

///|
fn avi_test_list(kind : String, body : Array[Byte]) -> Array[Byte] {
  let inner : Array[Byte] = []
  avi_test_tag(inner, kind)
  for b in body {
    inner.push(b)
  }
  avi_test_chunk("LIST", inner)
}

///|
fn avi_test_make_avi(
  codec_tag : String,
  width : Int,
  height : Int,
  payloads : Array[Array[Byte]],
) -> Bytes {
  let strh : Array[Byte] = Array::make(56, b'\x00')
  let vid = "vids"
  for i in 0..<4 {
    strh[i] = vid[i].to_byte()
  }
  let strf : Array[Byte] = Array::make(40, b'\x00')
  let bi_size : Array[Byte] = []
  avi_test_u32(bi_size, 40)
  for i in 0..<4 {
    strf[i] = bi_size[i]
  }
  let w_bytes : Array[Byte] = []
  avi_test_u32(w_bytes, width)
  for i in 0..<4 {
    strf[4 + i] = w_bytes[i]
  }
  let h_bytes : Array[Byte] = []
  avi_test_u32(h_bytes, height)
  for i in 0..<4 {
    strf[8 + i] = h_bytes[i]
  }
  strf[12] = b'\x01'
  strf[14] = b'\x18'
  for i in 0..<4 {
    strf[16 + i] = codec_tag[i].to_byte()
  }
  let strl_body : Array[Byte] = []
  for b in avi_test_chunk("strh", strh) {
    strl_body.push(b)
  }
  for b in avi_test_chunk("strf", strf) {
    strl_body.push(b)
  }
  let hdrl_body : Array[Byte] = []
  for b in avi_test_list("strl", strl_body) {
    hdrl_body.push(b)
  }
  let movi_body : Array[Byte] = []
  for payload in payloads {
    for b in avi_test_chunk("00dc", payload) {
      movi_body.push(b)
    }
  }
  let avi_body : Array[Byte] = []
  avi_test_tag(avi_body, "AVI ")
  for b in avi_test_list("hdrl", hdrl_body) {
    avi_body.push(b)
  }
  for b in avi_test_list("movi", movi_body) {
    avi_body.push(b)
  }
  let out : Array[Byte] = []
  avi_test_tag(out, "RIFF")
  avi_test_u32(out, avi_body.length())
  for b in avi_body {
    out.push(b)
  }
  Bytes::from_array(out)
}

///|
test "AVI container: VP3 and MSMPEG4 v1 streams decode to yuv420p" {
  let vp3 = avi_test_make_avi("VP31", 32, 32, [avi_test_vp3_keyframe()])
  let (info, frames) = avi_decode_frames(vp3)
  guard info is {
    "format": "avi",
    "codec": "vp3",
    "width": Number(w, ..),
    "height": Number(h, ..),
    "pixel_format": "yuv420p",
    "frame_count": Number(n, ..),
    ..
  } else {
    fail("unexpected AVI VP3 info shape")
  }
  assert_eq(w.to_int(), 32)
  assert_eq(h.to_int(), 32)
  assert_eq(n.to_int(), 1)
  assert_eq(frames.length(), 1)
  assert_eq(frames[0].length(), 32 * 32 * 3 / 2)
  assert_eq(frames[0][0].to_int(), 128)
  assert_eq(frames[0][frames[0].length() - 1].to_int(), 128)

  let v1 = avi_test_make_avi("MP41", 16, 16, [avi_test_msmpeg4v1_i_frame()])
  let (v1_info, v1_frames) = avi_decode_frames(v1)
  guard v1_info is {
    "format": "avi",
    "codec": "msmpeg4v1",
    "width": Number(w, ..),
    "height": Number(h, ..),
    "pixel_format": "yuv420p",
    "frame_count": Number(n, ..),
    ..
  } else {
    fail("unexpected AVI MSMPEG4 v1 info shape")
  }
  assert_eq(w.to_int(), 16)
  assert_eq(h.to_int(), 16)
  assert_eq(n.to_int(), 1)
  assert_eq(v1_frames.length(), 1)
  assert_eq(v1_frames[0].length(), 16 * 16 + 2 * 8 * 8)
  let mut all_128 = true
  for b in v1_frames[0] {
    if b.to_int() != 128 {
      all_128 = false
    }
  }
  assert_true(all_128)

  // All FFmpeg AVI tags for these codecs map to the same decoder names.
  for tag in ["VP31", "VP30", "vp31", "vp30"] {
    let avi = avi_test_make_avi(tag, 32, 32, [avi_test_vp3_keyframe()])
    let (i2, _) = avi_decode_frames(avi)
    guard i2 is { "codec": String(c), .. } else { fail("missing codec") }
    assert_eq(c, "vp3")
  }
  for tag in ["MPG4", "mpg4", "MP41", "mp41"] {
    let avi = avi_test_make_avi(tag, 16, 16, [avi_test_msmpeg4v1_i_frame()])
    let (i2, _) = avi_decode_frames(avi)
    guard i2 is { "codec": String(c), .. } else { fail("missing codec") }
    assert_eq(c, "msmpeg4v1")
  }

  // Corrupt payloads and invalid dimensions are rejected.
  let bad_vp3 = avi_test_make_avi("VP31", 32, 32, [[b'\x00', b'\x00']])
  try avi_decode_frames(bad_vp3) catch {
    _ => ()
  } noraise {
    _ => fail("expected damaged AVI VP3 rejection")
  }
  let bad_v1 = avi_test_make_avi("MPG4", 16, 16, [[b'\x00', b'\x00']])
  try avi_decode_frames(bad_v1) catch {
    _ => ()
  } noraise {
    _ => fail("expected damaged AVI MSMPEG4 v1 rejection")
  }
  let zero_dims = avi_test_make_avi("VP31", 0, 32, [avi_test_vp3_keyframe()])
  try avi_decode_frames(zero_dims) catch {
    _ => ()
  } noraise {
    _ => fail("expected invalid AVI VP3 dimensions rejection")
  }
}
///|
test "AVI container: MPEG-4 Part 2 stream decodes to yuv420p and rejects bad input" {
  let raw = @base64.decode(mpeg4_video_fixture_b64) catch {
    _ => fail("invalid MPEG-4 fixture base64")
  }
  let first = mpeg4_video_test_find_vop(raw)
  assert_true(first >= 0)
  let mut second = -1
  let mut i = first + 4
  while i + 4 <= raw.length() {
    if raw[i].to_int() == 0 &&
      raw[i + 1].to_int() == 0 &&
      raw[i + 2].to_int() == 1 &&
      raw[i + 3].to_int() == 0xB6 {
      second = i
      break
    }
    i += 1
  }
  assert_true(second > first)
  let packet = raw[:second].to_owned()
  let avi = avi_test_make_avi("FMP4", 32, 32, [packet.to_array()])
  let (info, frames) = avi_decode_frames(avi)
  guard info is {
    "format": "avi",
    "codec": "mpeg4",
    "width": Number(w, ..),
    "height": Number(h, ..),
    "pixel_format": "yuv420p",
    "frame_count": Number(n, ..),
    ..
  } else {
    fail("unexpected AVI MPEG-4 info shape")
  }
  assert_eq(w.to_int(), 32)
  assert_eq(h.to_int(), 32)
  assert_eq(n.to_int(), 1)
  assert_eq(frames.length(), 1)
  assert_eq(frames[0].length(), 32 * 32 * 3 / 2)
  assert_eq(md5_hex(frames[0]), "144c479d50885e3e993b6ae4ad25d0d3")

  for tag in ["FMP4", "XVID", "xvid", "DIVX", "DX50"] {
    let avi = avi_test_make_avi(tag, 32, 32, [packet.to_array()])
    let (i2, f2) = avi_decode_frames(avi)
    guard i2 is { "codec": String(c), .. } else { fail("missing codec") }
    assert_eq(c, "mpeg4")
    assert_eq(md5_hex(f2[0]), "144c479d50885e3e993b6ae4ad25d0d3")
  }

  let bad = avi_test_make_avi("FMP4", 32, 32, [Array::make(64, b'\x00')])
  try avi_decode_frames(bad) catch {
    _ => ()
  } noraise {
    _ => fail("expected damaged AVI MPEG-4 rejection")
  }
  let zero_dims = avi_test_make_avi("FMP4", 0, 32, [packet.to_array()])
  try avi_decode_frames(zero_dims) catch {
    _ => ()
  } noraise {
    _ => fail("expected invalid AVI MPEG-4 dimensions rejection")
  }
}
