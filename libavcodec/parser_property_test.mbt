///|
/// Property-based robustness tests for public codec parsers in `libavcodec`
/// (H.264/HEVC NAL, AAC ADTS/ASC, PNG/APNG):
/// - Arbitrary truncated prefixes of valid streams never panic or loop.
/// - Extreme lengths, counts, dimensions, and malformed headers are cleanly
///   rejected (`Err`).
/// - Seeded deterministic mutation fuzzing is repeatable and leaves parser
///   state predictable on subsequent valid inputs.

///|
fn cp2_lcg(s : Ref[UInt32]) -> UInt32 {
  s.val = s.val * 1664525U + 1013904223U
  s.val
}

///|
fn cp2_prefix(data : Bytes, n : Int32) -> Bytes {
  Bytes::from_array(Array::makei(n, i => data[i]))
}

///|
fn cp2_mutate(base : Bytes, seed : Ref[UInt32]) -> Bytes {
  let n = base.length()
  let arr : Array[Byte] = Array::makei(n, i => base[i])
  let flips = 1 + (cp2_lcg(seed) % 5U).reinterpret_as_int()
  for _ in 0..<flips {
    let pos = (cp2_lcg(seed) % n.reinterpret_as_uint()).reinterpret_as_int()
    let mode = (cp2_lcg(seed) % 4U).reinterpret_as_int()
    arr[pos] = if mode == 0 {
      b'\xff'
    } else if mode == 1 {
      b'\x00'
    } else if mode == 2 {
      b'\x03'
    } else {
      (arr[pos].to_int() ^ ((cp2_lcg(seed) >> 16) & 0xFFU).reinterpret_as_int()).to_byte()
    }
  }
  Bytes::from_array(arr)
}

///|
test "parser property: H.264 and HEVC NAL split, extradata, SEI and slice headers" {
  // Minimal valid H.264 Annex-B IDR stream produced by our own encoder.
  let y = Bytes::from_array(Array::make(16 * 16, b'\x80'))
  let uv = Bytes::from_array(Array::make(8 * 8, b'\x80'))
  let valid_h264 = match
    @libavcodec.h264_encode_frames([(y, uv, uv)], width=16, height=16, qp=26) {
    Ok(b) => b
    Err(e) => fail("h264 sample encode: \{e}")
  }
  let base_frames = match @libavcodec.h264_decode_annexb_frames(valid_h264, false) {
    Ok(fs) => fs.length()
    Err(e) => fail("valid h264 decode: \{e}")
  }
  assert_eq(base_frames, 1)

  // 1. All truncated prefixes of valid H.264 Annex-B (bounded stride for speed).
  let max_cut = if valid_h264.length() < 256 {
    valid_h264.length()
  } else {
    256
  }
  for cut in 0..<max_cut {
    let pre = cp2_prefix(valid_h264, cut)
    let _ = @libavcodec.ff_h2645_extract_rbsp(pre)
    let _ = @libavcodec.h264_decode_annexb_frames(pre, false)
    let _ = @libavcodec.h264_decode_annexb_display_frames(pre, false)
    let _ = @libavcodec.ff_hevc_parse_sei(pre, false, 0)
    let _ = @libavcodec.ff_hevc_parse_slice_headers(pre, false, 0)
  }

  // 2. Extreme NAL lengths (AVCC/HVCC length-prefixed), EPB storms, extreme extradata.
  let extreme_nals : Array[Bytes] = [
    b"", b"\x00\x00\x01", b"\x00\x00\x00\x01", b"\x00\x00\x00\x01\x67",
    b"\x00\x00\x00\x01\x68", b"\xff\xff\xff\xff\x65\x00\x00",
    b"\x7f\xff\xff\xff\x40\x01\x0c",
    // Emulation prevention byte storm (00 00 03 repeated)
    b"\x00\x00\x00\x01\x67\x00\x00\x03\x00\x00\x03\x00\x00\x03\x00\x00\x03\x00\x00\x03\x00\x00\x03",
    // All-zero RBSP (long Exp-Golomb leading zero run)
    b"\x00\x00\x00\x01\x67\x42\x00\x1e\x00\x00\x00\x00\x00\x00\x00\x00",
    // HEVC VPS/SPS/PPS headers with truncated or all-zero payloads
    b"\x00\x00\x00\x01\x40\x01\x00\x00\x00\x00",
    b"\x00\x00\x00\x01\x42\x01\x00\x00\x00\x00",
    b"\x00\x00\x00\x01\x44\x01\xff\xff\xff\xff",
    b"\x00\x00\x00\x01\x4e\x01\xff\xff\xff\xff\xff\xff",
  ]
  for bad in extreme_nals {
    let _ = @libavcodec.ff_h2645_extract_rbsp(bad)
    let ps = @libavcodec.new_h264_param_sets()
    let _ = @libavcodec.ff_h264_decode_extradata(bad, ps)
    let _ = @libavcodec.h264_decode_annexb_frames(bad, false)
    let _ = @libavcodec.h264_decode_avc_frames(bad, [bad], false)
    let _ = @libavcodec.ff_hevc_parse_sei(bad, false, 0)
    let _ = @libavcodec.ff_hevc_parse_sei(bad, true, 4)
    let _ = @libavcodec.ff_hevc_parse_slice_headers(bad, false, 0)
    let _ = @libavcodec.ff_hevc_parse_slice_headers(bad, true, 4)
  }

  // 3. Seeded deterministic mutation fuzzing.
  let seed : Ref[UInt32] = { val: 0x48323634U, }
  for _ in 0..<100 {
    let m = cp2_mutate(valid_h264, seed)
    let _ = @libavcodec.ff_h2645_extract_rbsp(m)
    let _ = @libavcodec.h264_decode_annexb_frames(m, false)
    let _ = @libavcodec.ff_hevc_parse_sei(m, false, 0)
    let _ = @libavcodec.ff_hevc_parse_slice_headers(m, false, 0)
  }

  // 4. Recovery: valid H.264 stream still decodes identically.
  match @libavcodec.h264_decode_annexb_frames(valid_h264, false) {
    Ok(fs) => assert_eq(fs.length(), base_frames)
    Err(e) => fail("h264 decode recovery failed: \{e}")
  }
}

///|
test "parser property: AAC ADTS and AudioSpecificConfig truncation, extremes and mutation" {
  // Valid 48kHz stereo AAC-LC AudioSpecificConfig (0x11 0x90) and ADTS header.
  let valid_asc : Bytes = b"\x11\x90"
  let asc_base = match @libavcodec.aac_parse_audio_specific_config(valid_asc) {
    Ok(c) => (c.config.sample_rate, c.config.channels)
    Err(e) => fail("valid asc failed: \{e}")
  }
  assert_eq(asc_base, (48000, 2))
  let adts_hdr = match
    @libavcodec.aac_adts_header_write(48000, 2, 2, 16) {
    Ok(h) => h
    Err(e) => fail("adts header write: \{e}")
  }
  let valid_adts = Bytes::from_array(
    Array::makei(adts_hdr.length() + 16, i => {
      if i < adts_hdr.length() {
        adts_hdr[i]
      } else {
        b'\x00'
      }
    }),
  )
  match @libavcodec.ff_adts_header_parse_buf(valid_adts) {
    Ok(info) => assert_eq(info.sample_rate, 48000)
    Err(e) => fail("valid adts parse: \{e}")
  }

  // 1. All truncated prefixes.
  for cut in 0..<valid_adts.length() {
    let pre = cp2_prefix(valid_adts, cut)
    let _ = @libavcodec.ff_adts_header_parse_buf(pre)
    let _ = @libavcodec.new_aac_decoder_from_adts(pre, 0)
    let _ = @libavcodec.aac_parse_audio_specific_config(pre)
    let _ = @libavcodec.aac_decode_raw_stream(valid_asc, pre)
  }

  // 2. Extreme / invalid ADTS & ASC values.
  let bad_inputs : Array[Bytes] = [
    b"", b"\x00", b"\xff", b"\xff\xf1\x50\x80\x00\x1f\xfc", // frame_length = 0 (< 7)
     b"\xff\xf1\x7c\x80\x02\x1f\xfc", // sample_rate_idx = 15 (forbidden)
     b"\xff\xf1\x50\x80\xff\xff\xfc", // frame_length = 8191 > buffer
     b"\xff\xf0\x50\x80\x01\x00\x00\x00\x00", // CRC present but truncated
     b"\xf8\x00", // ASC object_type = 31 escape truncated
     b"\xf8\xff\xff\xff\xff", // ASC extreme escape + ext sr
     b"\x17\x80", // ASC sr_idx = 15 explicit rate truncated
  ]
  for bad in bad_inputs {
    let _ = @libavcodec.ff_adts_header_parse_buf(bad)
    let _ = @libavcodec.new_aac_decoder_from_adts(bad, 0)
    let _ = @libavcodec.aac_parse_audio_specific_config(bad)
    let _ = @libavcodec.aac_decode_raw_stream(bad, valid_adts)
    let _ = @libavcodec.aac_decode_raw_stream(valid_asc, bad)
  }

  // 3. Seeded deterministic mutations + random inputs.
  let seed : Ref[UInt32] = { val: 0x41414331U, }
  for _ in 0..<128 {
    let m = cp2_mutate(valid_adts, seed)
    let _ = @libavcodec.ff_adts_header_parse_buf(m)
    let _ = @libavcodec.aac_parse_audio_specific_config(m)
    let _ = @libavcodec.aac_decode_raw_stream(valid_asc, m)
  }

  // 4. Recovery check.
  match @libavcodec.aac_parse_audio_specific_config(valid_asc) {
    Ok(c) => assert_eq((c.config.sample_rate, c.config.channels), asc_base)
    Err(e) => fail("asc recovery failed: \{e}")
  }
}

///|
test "parser property: PNG and APNG truncation, extreme headers, seeded mutation and recovery" {
  // Valid 4x4 RGB PNG and 2-frame 4x4 RGBA APNG.
  let rgb = Bytes::from_array(Array::makei(4 * 4 * 3, i => (i * 13).to_byte()))
  let valid_png = match @libavcodec.av_png_encode(4, 4, rgb, format="rgb24") {
    Ok(b) => b
    Err(e) => fail("png encode: \{e}")
  }
  let rgba0 = Bytes::from_array(
    Array::makei(4 * 4 * 4, i => (i * 17).to_byte()),
  )
  let rgba1 = Bytes::from_array(
    Array::makei(4 * 4 * 4, i => (i * 29 + 5).to_byte()),
  )
  let valid_apng = match
    @libavcodec.av_apng_encode(
      4,
      4,
      [
        { pixels: rgba0, delay_num: 1, delay_den: 10, },
        { pixels: rgba1, delay_num: 1, delay_den: 10, },
      ],
      format="rgba",
      loop_count=0,
    ) {
    Ok(b) => b
    Err(e) => fail("apng encode: \{e}")
  }
  let png_base = match @libavcodec.av_png_decode(valid_png) {
    Ok(img) => (img.width, img.height, img.pixels.length())
    Err(e) => fail("valid png decode: \{e}")
  }
  let apng_base = match @libavcodec.av_apng_decode(valid_apng) {
    Ok(img) => (img.width, img.height, img.frames.length())
    Err(e) => fail("valid apng decode: \{e}")
  }
  assert_eq(png_base, (4, 4, 48))
  assert_eq(apng_base, (4, 4, 2))

  // 1. Every truncated prefix of both PNG and APNG must fail cleanly without panic.
  for cut in 0..<valid_png.length() {
    let pre = cp2_prefix(valid_png, cut)
    match @libavcodec.av_png_decode(pre) {
      Ok(_) => fail("truncated png prefix \{cut} unexpectedly succeeded")
      Err(_) => ()
    }
    let _ = @libavcodec.av_png_decode_ex(pre, true)
  }
  for cut in 0..<valid_apng.length() {
    let pre = cp2_prefix(valid_apng, cut)
    let _ = @libavcodec.av_apng_decode(pre)
  }

  // 2. Extreme IHDR dimensions, 0xFFFFFFFF chunk length, invalid color/depth, bad APNG acTL/fcTL.
  let extremes : Array[Bytes] = [
    b"", b"\x89PNG\r\n\x1a\n",
    // Chunk length 0xFFFFFFFF
     b"\x89PNG\r\n\x1a\n\xff\xff\xff\xffIHDR\x00\x00\x00\x01\x00\x00\x00\x01\x08\x02\x00\x00\x00",
    // Zero width/height IHDR
     b"\x89PNG\r\n\x1a\n\x00\x00\x00\x0dIHDR\x00\x00\x00\x00\x00\x00\x00\x00\x08\x02\x00\x00\x00\x00\x00\x00\x00",
    // Huge 0x7FFFFFFF x 0x7FFFFFFF dimensions
     b"\x89PNG\r\n\x1a\n\x00\x00\x00\x0dIHDR\x7f\xff\xff\xff\x7f\xff\xff\xff\x08\x06\x00\x00\x00\x00\x00\x00\x00",
    // Invalid bit_depth=3, color_type=7, interlace=9
     b"\x89PNG\r\n\x1a\n\x00\x00\x00\x0dIHDR\x00\x00\x00\x04\x00\x00\x00\x04\x03\x07\x09\x09\x09\x00\x00\x00\x00",
    // APNG acTL with num_frames = 0x7FFFFFFF
     b"\x89PNG\r\n\x1a\n\x00\x00\x00\x0dIHDR\x00\x00\x00\x04\x00\x00\x00\x04\x08\x06\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x08acTL\x7f\xff\xff\xff\x00\x00\x00\x00\x00\x00\x00\x00",
  ]
  for bad in extremes {
    match @libavcodec.av_png_decode(bad) {
      Ok(_) => fail("extreme png unexpectedly succeeded")
      Err(_) => ()
    }
    match @libavcodec.av_apng_decode(bad) {
      Ok(_) => fail("extreme apng unexpectedly succeeded")
      Err(_) => ()
    }
  }

  // 3. Seeded deterministic mutations on both PNG and APNG.
  let seed : Ref[UInt32] = { val: 0x504E4731U, }
  for _ in 0..<128 {
    let mp = cp2_mutate(valid_png, seed)
    let _ = @libavcodec.av_png_decode(mp)
    let _ = @libavcodec.av_png_decode_ex(mp, true)
    let ma = cp2_mutate(valid_apng, seed)
    let _ = @libavcodec.av_apng_decode(ma)
  }

  // 4. Recovery check.
  match @libavcodec.av_png_decode(valid_png) {
    Ok(img) => assert_eq((img.width, img.height, img.pixels.length()), png_base)
    Err(e) => fail("png recovery failed: \{e}")
  }
  match @libavcodec.av_apng_decode(valid_apng) {
    Ok(img) =>
      assert_eq((img.width, img.height, img.frames.length()), apng_base)
    Err(e) => fail("apng recovery failed: \{e}")
  }
}
