///|
/// Syntax smoke test for the E-AC-3 writer over the fixed coefficient
/// pipeline: frame sizes from the bit rate, header fields (bsid=16,
/// numblkscod, fscod, acmod) and per-frame syncwords.
test "eac3 fixed syntax: frame header fields and frame sizes" {
  let samples = FixedArray::make(2 * 1536, 0)
  let raw = match
    ff_eac3_fixed_encode_stream([samples, samples], 48000, 192000, 3) {
    Ok(b) => b
    Err(e) => abort("eac3 err: " + e)
  }
  // 192 kbps / 48 kHz / 6 blocks: wpf=384 words -> 768 bytes per frame
  assert_eq(raw.length(), 2 * 768)
  // frame 0: syncword 0x0b77, then strmtyp(2)=0, substreamid(3)=0,
  // frmsiz(11)=383, fscod(2)=0, numblkscod(2)=3, acmod(3)=2, lfe=0,
  // bsid(5)=16.
  assert_eq(raw[0], b'\x0b')
  assert_eq(raw[1], b'\x77')
  assert_eq((raw[2].to_int() >> 3) & 0x1f, 0) // strmtyp + substreamid
  let frmsiz = ((raw[2].to_int() & 0x07) << 8) | raw[3].to_int()
  assert_eq(frmsiz, 383)
  let b4 = raw[4].to_int()
  assert_eq((b4 >> 6) & 3, 0) // fscod: 48 kHz
  assert_eq((b4 >> 4) & 3, 3) // numblkscod: 6 blocks
  assert_eq((b4 >> 1) & 7, 2) // acmod: stereo
  assert_eq(b4 & 1, 0) // no LFE
  assert_eq((raw[5].to_int() >> 3) & 0x1f, 16) // bsid: E-AC-3
  // frame 1 carries its own syncword
  assert_eq(raw[768], b'\x0b')
  assert_eq(raw[769], b'\x77')
  assert_eq(((raw[770].to_int() & 0x07) << 8) | raw[771].to_int(), 383)
}

///|
/// Two-block E-AC-3: the block-count search keeps 6 blocks while the bit
/// rate fits under 2048*sr/1536*16 and 3 blocks under 2048*sr/768*16;
/// 3 Mbps at 48 kHz stops at two blocks (512 samples, numblkscod=1).
test "eac3 fixed syntax: two block frame" {
  let samples = FixedArray::make(512, 0)
  let raw = match
    ff_eac3_fixed_encode_stream([samples, samples], 48000, 3000000, 3) {
    Ok(b) => b
    Err(e) => abort("two-block err: " + e)
  }
  // wpf = (3000000/16)*512/48000 = 2000 words -> 4000 bytes per frame.
  let b4 = raw[4].to_int()
  assert_eq((b4 >> 4) & 3, 1) // numblkscod: 2 blocks
  assert_eq(raw.length(), 4000)
  let frmsiz = ((raw[2].to_int() & 0x07) << 8) | raw[3].to_int()
  assert_eq(frmsiz, 1999)
}

///|
test "eac3 float: end-to-end stereo 48k 192k" {
  let samples : FixedArray[Float] = FixedArray::make(2 * 1536, 0.0)
  let raw = match ff_eac3_encode_stream([samples, samples], 48000, 192000, 3) {
    Ok(b) => b
    Err(e) => abort("eac3 float encode failed: \{e}")
  }
  assert_eq(raw[0], b'\x0b')
  assert_eq(raw[1], b'\x77')
  assert_eq((raw[5].to_int() >> 3) & 0x1f, 16) // bsid: E-AC-3
}
