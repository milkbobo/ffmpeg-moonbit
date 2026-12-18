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
