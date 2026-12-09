///|
/// FLAC's CAF cookie wraps a dfLa FullBox body containing STREAMINFO.
fn caf_flac_cookie(cookie : Bytes) -> Bytes? {
  guard cookie.length() >= 50 &&
    cookie[0] == 0 &&
    caf_tag(cookie, 4) == "dfLa" &&
    cookie[8] == 0 &&
    (caf_u32be(cookie, 12) & 0x7FFFFFFF) == 34 else {
    return None
  }
  Some(cookie[16:50].to_owned())
}

///|
/// FFmpeg synthesizes a family-0 OpusHead from CAF stream parameters.
fn caf_opus_head(channels : Int32, rate : Int32, priming : Int32) -> Bytes {
  let head = b"OpusHead\x01".to_array()
  head.push(channels.to_byte())
  head.push(priming.to_byte())
  head.push((priming >> 8).to_byte())
  for byte in 0..<4 {
    head.push((rate >> (8 * byte)).to_byte())
  }
  head.append([0, 0, 0]) // output gain and channel mapping family
  Bytes::from_array(head)
}
