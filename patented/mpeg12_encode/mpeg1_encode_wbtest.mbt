// End-to-end checks of the MPEG-1 Video encoder. The fixture frames are the
// deterministic synthetic 8-bit yuv420p patterns of `m2e_gen_planes`. The
// golden frame MD5s were produced by FFmpeg (ffmpeg-master-latest-win64-gpl)
// decoding the elementary streams this encoder writes:
//   ffmpeg -i out.m1v -pix_fmt yuv420p -f framemd5 -
// and are reproduced bit-exactly by this repository's `Mpeg12Decoder`.
//
// MoonBit port by the project contributors, 2026-12-31.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.

///|
fn m1e_planes(w : Int, h : Int, count : Int) -> Array[(Bytes, Bytes, Bytes)] {
  let frames : Array[(Bytes, Bytes, Bytes)] = []
  for f in 0..<count {
    frames.push(m2e_gen_planes(w, h, f))
  }
  frames
}

///|
/// Append `picture` to `out`.
fn m1e_push(out : Array[Byte], picture : Bytes) -> Unit {
  for b in picture {
    out.push(b)
  }
}

///|
/// Encode every frame of `frames` like `cmd/encode-mpeg1`: I pictures every
/// `gop` frames, P pictures elsewhere, and up to `bframes` B pictures between
/// a reference picture and the next P picture.
fn m1e_encode_all(
  enc : Mpeg1Encoder,
  frames : Array[(Bytes, Bytes, Bytes)],
  gop : Int,
  bframes : Int,
) -> Bytes raise {
  let out : Array[Byte] = []
  m1e_push(out, enc.sequence_header())
  let count = frames.length()
  let mut i = 0
  while i < count {
    let within_gop = i % gop
    let available = if within_gop == 0 {
      0
    } else {
      (gop - within_gop - 1).min(count - i - 1)
    }
    let b_count = bframes.min(available)
    if b_count > 0 {
      enc.set_temporal_reference((i + b_count) & 0x3FF)
      let (ny, nu, nv) = frames[i + b_count]
      m1e_push(out, enc.encode_p_frame(ny, nu, nv))
      for b_index in 0..<b_count {
        let (by, bu, bv) = frames[i + b_index]
        m1e_push(
          out,
          enc.encode_b_frame(by, bu, bv, temporal_reference=(i + b_index) & 0x3FF),
        )
      }
      i += b_count + 1
      continue
    }
    let (y, u, v) = frames[i]
    if i % gop == 0 {
      m1e_push(out, enc.encode_frame(y, u, v))
    } else {
      m1e_push(out, enc.encode_p_frame(y, u, v))
    }
    i += 1
  }
  m1e_push(out, mpeg1_sequence_end())
  Bytes::from_array(out)
}

///|
/// Decode an elementary stream with this repository's decoder and return the
/// per-frame MD5s.
fn m1e_decode_md5s(es : Bytes) -> (Array[String], Int) {
  let (frames, errors) = m2e_decode_all(es)
  let hashes : Array[String] = []
  for frame in frames {
    hashes.push(m2e_md5(frame.data))
  }
  (hashes, errors)
}

///|
/// Whether the four-byte start code `code` (0xB3, 0xB8, 0xB5, ...) occurs.
fn m1e_has_start_code(es : Bytes, code : Int) -> Bool {
  let n = es.length()
  for i in 0..<(n - 3) {
    if es[i].to_int() == 0 &&
      es[i + 1].to_int() == 0 &&
      es[i + 2].to_int() == 1 &&
      es[i + 3].to_int() == code {
      return true
    }
  }
  false
}

///|
test "mpeg1 encoder writes MPEG-1 headers without extension start codes" {
  let enc = Mpeg1Encoder::new(48, 32)
  let header = enc.sequence_header()
  assert_eq(header[:4].to_owned(), b"\x00\x00\x01\xB3")
  // sequence header (64 bits + 4 flags + 12-bit fields) then GOP header
  let gop_at = 12
  assert_eq(header[gop_at:gop_at + 4].to_owned(), b"\x00\x00\x01\xB8")
  assert_false(m1e_has_start_code(header, 0xB5))
  let frames = m1e_planes(48, 32, 6)
  let (y0, u0, v0) = frames[0]
  let (y1, u1, v1) = frames[1]
  let (y2, u2, v2) = frames[2]
  let stream : Array[Byte] = []
  m1e_push(stream, header)
  m1e_push(stream, enc.encode_frame(y0, u0, v0))
  enc.set_temporal_reference(2)
  m1e_push(stream, enc.encode_p_frame(y2, u2, v2))
  m1e_push(stream, enc.encode_b_frame(y1, u1, v1, temporal_reference=1))
  m1e_push(stream, mpeg1_sequence_end())
  let es = Bytes::from_array(stream)
  assert_false(m1e_has_start_code(es, 0xB5))
  // the MPEG-2 encoder still emits its sequence extension
  let mpeg2 = Mpeg2Encoder::new(48, 32)
  assert_true(m1e_has_start_code(mpeg2.sequence_header(), 0xB5))
}

///|
test "mpeg1 encoder I pictures match FFmpeg golden" {
  let enc = Mpeg1Encoder::new(48, 32)
  enc.set_quantiser_scale_code(4)
  let frames = m1e_planes(48, 32, 4)
  let es = m1e_encode_all(enc, frames, 1, 0)
  let (hashes, errors) = m1e_decode_md5s(es)
  assert_eq(errors, 0)
  assert_eq(hashes, [
    "178fab6dc50c4b6ff01fe79abba200c5",
    "8124546e4fac5fb2b38ab3879c28e5d3",
    "d242f7413cf2ad39585ea300d76187b0",
    "7d6f42aa96d357ba23f19ab906976a30",
  ])
}

///|
test "mpeg1 encoder P pictures match FFmpeg golden" {
  let enc = Mpeg1Encoder::new(48, 32)
  enc.set_quantiser_scale_code(4)
  enc.set_motion_search(true)
  let frames = m1e_planes(48, 32, 8)
  let es = m1e_encode_all(enc, frames, 4, 0)
  let (hashes, errors) = m1e_decode_md5s(es)
  assert_eq(errors, 0)
  assert_eq(hashes, [
    "178fab6dc50c4b6ff01fe79abba200c5",
    "2ea82af7957944edf7611c12322733ec",
    "62f3abc41dc43f195c085ba8b4dbe6ff",
    "8b0ed72884b7049239a942eba137885e",
    "35e69f85fa507215156c25fdff5b76b5",
    "271b1945c7fb1a054c0bdeb019d56412",
    "e6c36ccd32fc86ce60723d5549d1f204",
    "0f16adb97159d914a9872d44f2c65235",
  ])
}

///|
test "mpeg1 encoder B pictures match FFmpeg golden in display order" {
  let enc = Mpeg1Encoder::new(48, 32)
  enc.set_quantiser_scale_code(3)
  enc.set_motion_search(true)
  enc.set_half_pel(true)
  let frames = m1e_planes(48, 32, 8)
  // encode the first three displays by hand to check reference retention
  let out : Array[Byte] = []
  m1e_push(out, enc.sequence_header())
  let (y0, u0, v0) = frames[0]
  m1e_push(out, enc.encode_frame(y0, u0, v0))
  enc.set_temporal_reference(3)
  let (y3, u3, v3) = frames[3]
  m1e_push(out, enc.encode_p_frame(y3, u3, v3))
  let ref_y = enc.inner.ref_y.copy()
  let ref_u = enc.inner.ref_u.copy()
  let ref_v = enc.inner.ref_v.copy()
  for b_index in 1..<3 {
    let (by, bu, bv) = frames[b_index]
    m1e_push(
      out,
      enc.encode_b_frame(by, bu, bv, temporal_reference=b_index),
    )
    assert_eq(enc.inner.ref_y, ref_y)
    assert_eq(enc.inner.ref_u, ref_u)
    assert_eq(enc.inner.ref_v, ref_v)
  }
  // finish the remainder of the 6-frame GOP structure through the helper:
  // the stream so far holds frames 0..=3, the helper restarts its own
  // encoder for frames 4..=7, so encode them here directly instead.
  enc.set_temporal_reference(5)
  let (y5, u5, v5) = frames[5]
  m1e_push(out, enc.encode_p_frame(y5, u5, v5))
  let (y4, u4, v4) = frames[4]
  m1e_push(out, enc.encode_b_frame(y4, u4, v4, temporal_reference=4))
  let (y6, u6, v6) = frames[6]
  m1e_push(out, enc.encode_frame(y6, u6, v6))
  let (y7, u7, v7) = frames[7]
  m1e_push(out, enc.encode_p_frame(y7, u7, v7))
  m1e_push(out, mpeg1_sequence_end())
  let es = Bytes::from_array(out)
  let (hashes, errors) = m1e_decode_md5s(es)
  assert_eq(errors, 0)
  assert_eq(hashes, [
    "4085e3348ef4bab8380d2415bd2bae7a",
    "b006261ddfa52aeca411b2bbf297831e",
    "8ea834d4f68ae150bfb3e5c75acaed70",
    "4147fc9eff4cf1eba939f0615f1faeeb",
    "9ee09cd7482a13694a77aab51463642c",
    "4d440a3374fa98f34ce14a85a3540d9e",
    "149c386b3ec84ee191f0a983dae8ac9a",
    "9f9bc07690caf38391bd1a49f2598871",
  ])
  // the automatic loop reproduces the same bitstream
  let enc2 = Mpeg1Encoder::new(48, 32)
  enc2.set_quantiser_scale_code(3)
  enc2.set_motion_search(true)
  enc2.set_half_pel(true)
  let es2 = m1e_encode_all(enc2, frames, 6, 2)
  let (hashes2, errors2) = m1e_decode_md5s(es2)
  assert_eq(errors2, 0)
  assert_eq(hashes2, hashes)
}

///|
test "mpeg1 encoder handles partial macroblocks at the right and bottom edges" {
  let enc = Mpeg1Encoder::new(40, 24)
  enc.set_quantiser_scale_code(4)
  let frames = m1e_planes(40, 24, 4)
  let es = m1e_encode_all(enc, frames, 1, 0)
  let (hashes, errors) = m1e_decode_md5s(es)
  assert_eq(errors, 0)
  assert_eq(hashes, [
    "8e5b025cfe611f7994abf448995fc7c3",
    "dd05186eeb4f594c5868f19cfd7102f9",
    "fd3c9ae7fec248b33135946cfbf6d017",
    "c79897869df712750e039c5b317a792d",
  ])
}

///|
/// Whether the operation raises.
fn m1e_fails(f : () -> Unit raise) -> Bool {
  try {
    f()
    false
  } catch {
    _ => true
  }
}

///|
test "mpeg1 encoder parameter range checks" {
  let frames = m1e_planes(16, 16, 2)
  let (y, u, v) = frames[0]
  assert_true(m1e_fails(fn() raise { ignore(Mpeg1Encoder::new(0, 16)) }))
  assert_true(m1e_fails(fn() raise { ignore(Mpeg1Encoder::new(16, 0)) }))
  assert_true(m1e_fails(fn() raise { ignore(Mpeg1Encoder::new(4096, 16)) }))
  assert_true(m1e_fails(fn() raise { ignore(Mpeg1Encoder::new(16, 2801)) }))
  // 256 x 176 macroblocks exceeds the 8192-macroblock limit
  assert_true(m1e_fails(fn() raise { ignore(Mpeg1Encoder::new(4096, 2800)) }))
  let enc = Mpeg1Encoder::new(16, 16)
  assert_true(m1e_fails(fn() raise { enc.set_quantiser_scale_code(0) }))
  assert_true(m1e_fails(fn() raise { enc.set_quantiser_scale_code(32) }))
  assert_true(m1e_fails(fn() raise { enc.set_frame_rate_code(0) }))
  assert_true(m1e_fails(fn() raise { enc.set_frame_rate_code(9) }))
  assert_true(m1e_fails(fn() raise { enc.set_aspect_ratio(0) }))
  assert_true(m1e_fails(fn() raise { enc.set_aspect_ratio(15) }))
  assert_true(m1e_fails(fn() raise { enc.set_motion_range(0) }))
  assert_true(m1e_fails(fn() raise { enc.set_motion_range(16) }))
  assert_true(
    m1e_fails(fn() raise { enc.set_intra_matrix(Array::make(63, 8)) }),
  )
  assert_true(
    m1e_fails(fn() raise { enc.set_intra_matrix(Array::make(64, 16)) }),
  )
  assert_true(
    m1e_fails(fn() raise { enc.set_inter_matrix(Array::make(64, 0)) }),
  )
  assert_true(m1e_fails(fn() raise { ignore(enc.encode_p_frame(y, u, v)) }))
  assert_true(
    m1e_fails(fn() raise { ignore(enc.encode_b_frame(y, u, v, temporal_reference=0)) }),
  )
  assert_true(m1e_fails(fn() raise { enc.set_temporal_reference(1024) }))
  assert_true(m1e_fails(fn() raise { enc.set_temporal_reference(-1) }))
  // a valid matrix and quantiser are accepted
  let intra : Array[Int] = Array::make(64, 16)
  intra[0] = 8
  assert_false(m1e_fails(fn() raise { enc.set_intra_matrix(intra) }))
  assert_false(m1e_fails(fn() raise { enc.set_inter_matrix(Array::make(64, 16)) }))
  assert_false(m1e_fails(fn() raise { enc.set_quantiser_scale_code(31) }))
  assert_false(m1e_fails(fn() raise { enc.set_quantiser_scale_code(1) }))
  assert_false(m1e_fails(fn() raise { enc.set_motion_range(15) }))
  assert_false(m1e_fails(fn() raise { enc.set_frame_rate_code(8) }))
  assert_false(m1e_fails(fn() raise { enc.set_aspect_ratio(14) }))
  assert_false(m1e_fails(fn() raise { enc.set_temporal_reference(1023) }))
  // matrices cannot change once encoding began
  let live = Mpeg1Encoder::new(16, 16)
  ignore(live.encode_frame(y, u, v))
  assert_true(
    m1e_fails(fn() raise { live.set_intra_matrix(intra) }),
  )
  assert_true(
    m1e_fails(fn() raise { live.set_inter_matrix(Array::make(64, 16)) }),
  )
}
