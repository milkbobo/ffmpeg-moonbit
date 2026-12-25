///|
/// ProRes decoder metadata and rejection paths.
test "prores metadata and error handling" {
  assert_eq(ProresDecoder::new().bit_depth(), 10)
  assert_eq(ProresDecoder::new(bit_depth=12).bit_depth(), 12)
  let proxy = pr_test_packets(pr_test_b64(pr_fix_proxy))
  let frames = match ProresDecoder::new().decode(proxy[0]) {
    Ok(v) => v
    Err(_) => []
  }
  assert_eq(frames.length(), 1)
  assert_eq(frames[0].log2_chroma_w, 1)
  assert_eq(frames[0].log2_chroma_h, 0)
  assert_true(frames[0].has_chroma)
  let alpha = pr_test_packets(pr_test_b64(pr_fix_alpha16_12))
  let aframes = match ProresDecoder::new(bit_depth=12).decode(alpha[0]) {
    Ok(v) => v
    Err(_) => []
  }
  assert_eq(aframes.length(), 1)
  assert_eq(aframes[0].pix_fmt, "yuva444p12le")
  assert_eq(aframes[0].log2_chroma_w, 0)
  assert_true(aframes[0].has_chroma)
  assert_true(ProresDecoder::new(bit_depth=11).decode(proxy[0]) is Err(_))
  let short = ProresDecoder::new().decode(b"short")
  assert_true(short is Err("prores: invalid frame header"))
  let bytes = proxy[0].to_array()
  bytes[4] = b'X'
  let bad_magic = ProresDecoder::new().decode(Bytes::from_array(bytes))
  assert_true(bad_magic is Err("prores: missing icpf frame magic"))
  let bytes2 = proxy[0].to_array()
  bytes2[25] = b'\x0d'
  let bad_alpha = ProresDecoder::new().decode(Bytes::from_array(bytes2))
  assert_true(bad_alpha is Err("prores: invalid alpha mode"))
}
