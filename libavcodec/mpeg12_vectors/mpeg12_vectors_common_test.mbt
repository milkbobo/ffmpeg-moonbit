///|
/// Shared checks of the MPEG-1/2 real-stream vectors. Each stream is a raw
/// elementary stream; the frames are compared with the framemd5 output and
/// the per-frame flags of FFmpeg 9.0.3 (see emit_mpeg12_vectors.py).

///|
struct M12vRef {
  name : String
  es : Bytes
  md5 : Array[String]
  /// 1 = I, 2 = P, 3 = B, from the reference `pict_type`.
  ptype : Array[Int]
  ilace : Array[Int]
  tff : Array[Int]
  rep : Array[Int]
}

///|
fn m12v_b64(s : Bytes) -> Bytes raise {
  match @libavutil.av_base64_decode(s, 4000000) {
    Ok(b) => b
    Err(e) => fail("base64: " + e)
  }
}

///|
fn m12v_md5(data : Bytes) -> String {
  let digest = FixedArray::make(16, b'\x00')
  @libavutil.av_md5_sum(digest, data, data.length())
  let hex = "0123456789abcdef"
  let text = StringBuilder()
  for byte in digest {
    text.write_char(hex.get_char((byte.to_int() >> 4) & 15).unwrap())
    text.write_char(hex.get_char(byte.to_int() & 15).unwrap())
  }
  text.to_string()
}

///|
/// Split an elementary stream into packets the way FFmpeg's mpegvideo
/// parser does: a picture ends where the next sequence, group or picture
/// start code begins.
fn m12v_split(es : Bytes) -> Array[Bytes] {
  let out : Array[Bytes] = []
  let n = es.length()
  let mut start = 0
  let mut have_picture = false
  for i in 0..<(n - 3) {
    if es[i].to_int() == 0 &&
      es[i + 1].to_int() == 0 &&
      es[i + 2].to_int() == 1 {
      let code = es[i + 3].to_int()
      if code == 0x00 {
        have_picture = true
      }
      if have_picture && (code == 0xB3 || code == 0xB8 || code == 0x00) {
        out.push(es[start:i].to_owned())
        start = i
        have_picture = code == 0x00
      }
    }
  }
  if start < n {
    out.push(es[start:].to_owned())
  }
  out
}

///|
fn m12v_check(r : M12vRef) -> Unit raise {
  let packets = m12v_split(r.es)
  let dec = @mpeg12.Mpeg12Decoder::new()
  let got : Array[@mpeg12.Mpeg12Frame] = []
  for p in packets {
    for f in dec.decode(p) {
      got.push(f)
    }
  }
  for f in dec.flush() {
    got.push(f)
  }
  let label = r.name + " (" + packets.length().to_string() + " packets)"
  if got.length() != r.md5.length() {
    fail(
      "\{label}: got \{got.length()} frames, want \{r.md5.length()}; errors \{dec.error_count()}",
    )
  }
  if dec.error_count() != 0 {
    fail("\{label}: \{dec.error_count()} damaged slices")
  }
  for i in 0..<got.length() {
    let f = got[i]
    if f.corrupt || f.concealed_macroblocks != 0 {
      fail("\{label}: valid frame \{i} marked corrupt or concealed \{f.concealed_macroblocks} macroblocks")
    }
    let hex = m12v_md5(f.data)
    let meta_ok = f.pict_type.to_int() == r.ptype[i] &&
      (if f.interlaced_frame { 1 } else { 0 }) == r.ilace[i] &&
      (if f.top_field_first { 1 } else { 0 }) == r.tff[i] &&
      f.repeat_pict.to_int() == r.rep[i]
    if hex != r.md5[i] || !meta_ok {
      fail(
        "\{label}: frame \{i} differs: type \{f.pict_type}/\{r.ptype[i]} interlaced \{f.interlaced_frame}/\{r.ilace[i]} top first \{f.top_field_first}/\{r.tff[i]} repeat \{f.repeat_pict}/\{r.rep[i]} md5 \{hex}/\{r.md5[i]}",
      )
    }
  }
}
