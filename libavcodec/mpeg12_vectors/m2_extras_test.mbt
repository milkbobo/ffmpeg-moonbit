///|
/// Coverage for the added decoder features: composite display extension
/// parsing, the `lowres` output factor and damage recovery/resynchronisation.
/// All streams are derived from `m2_opts_es`, whose clean decode is checked
/// against the FFmpeg 9.0.3 golden MD5s in `m2_opts_test.mbt`.

///|
fn m2l_decode_frames(es : Bytes) -> (Array[@mpeg12.Mpeg12Frame], Int) {
  let dec = @mpeg12.Mpeg12Decoder::new()
  let got : Array[@mpeg12.Mpeg12Frame] = []
  for p in m12v_split(es) {
    for f in dec.decode(p) {
      got.push(f)
    }
  }
  for f in dec.flush() {
    got.push(f)
  }
  (got, dec.error_count())
}

///|
fn m2l_fails(f : () -> Unit raise) -> Bool {
  try {
    f()
    false
  } catch {
    _ => true
  }
}

///|
fn m2l_put_bits(
  buf : Array[Byte],
  bit_base : Int,
  offset : Int,
  count : Int,
  value : Int,
) -> Unit {
  for k in 0..<count {
    let bit = (value >> (count - 1 - k)) & 1
    let pos = bit_base + offset + k
    let byte_idx = pos >> 3
    let mask = 1 << (7 - (pos & 7))
    let cur = buf[byte_idx].to_int()
    let next = if bit != 0 { cur | mask } else { cur & (255 - mask) }
    buf[byte_idx] = (next & 0xFF).to_byte()
  }
}

///|
/// Set `composite_display_flag` and its payload in every MPEG-2 picture
/// coding extension of `es`. Layout after the 0xB5 start code and the 4-bit
/// extension identifier (bit offsets from the start of the extension data):
/// 16 f_code bits, 2 intra_dc_precision, 2 picture_structure,
/// frame_pred_frame_dct, concealment_motion_vectors, q_scale_type,
/// intra_vlc_format, alternate_scan, repeat_first_field, chroma_420_type,
/// progressive_frame (18 to 32), composite_display_flag at 33, v_axis at 34,
/// field_sequence at 35..38, sub_carrier at 38, burst_amplitude at 39..44 and
/// sub_carrier_phase at 44..52.
fn m2c_patch_composite(
  es : Bytes,
  v_axis : Bool,
  field_sequence : Int,
  sub_carrier : Bool,
  burst_amplitude : Int,
  sub_carrier_phase : Int,
) -> (Bytes, Int) {
  // With the flag clear the picture coding extension only carries 34 bits
  // (padded to 5 bytes); setting the flag grows it to 52 bits (7 bytes), so
  // two zero bytes are inserted after the extension before the payload bits
  // are written. Bits after the extension belong to the next start code.
  let out : Array[Byte] = []
  let n = es.length()
  let mut i = 0
  let mut found = 0
  while i < n {
    if i + 8 < n &&
      es[i].to_int() == 0 &&
      es[i + 1].to_int() == 0 &&
      es[i + 2].to_int() == 1 &&
      es[i + 3].to_int() == 0xB5 &&
      (es[i + 4].to_int() >> 4) == 8 {
      let ext : Array[Byte] = []
      for k in 0..<5 {
        ext.push(es[i + 4 + k])
      }
      ext.push(b'\x00')
      ext.push(b'\x00')
      m2l_put_bits(ext, 0, 33, 1, 1)
      m2l_put_bits(ext, 0, 34, 1, if v_axis { 1 } else { 0 })
      m2l_put_bits(ext, 0, 35, 3, field_sequence)
      m2l_put_bits(ext, 0, 38, 1, if sub_carrier { 1 } else { 0 })
      m2l_put_bits(ext, 0, 39, 5, burst_amplitude)
      m2l_put_bits(ext, 0, 44, 8, sub_carrier_phase)
      for k in 0..<4 {
        out.push(es[i + k])
      }
      for b in ext {
        out.push(b)
      }
      found += 1
      i += 9
    } else {
      out.push(es[i])
      i += 1
    }
  }
  (Bytes::from_array(out), found)
}

///|
test "composite_display_flag payload is parsed per picture" {
  let (clean0, err0) = m2l_decode_frames(m12v_b64(m2_opts_es))
  assert_eq(err0, 0)
  assert_eq(m12v_md5(clean0[0].data), m2_opts_md5[0])
  let (patched, found) = m2c_patch_composite(m12v_b64(m2_opts_es), true, 5, true, 19, 0xA5)
  assert_eq(found, 12)
  let (got, errors) = m2l_decode_frames(patched)
  assert_eq(errors, 0)
  assert_eq(got.length(), m2_opts_md5.length())
  for i in 0..<got.length() {
    let f = got[i]
    assert_true(f.composite_display_flag)
    assert_true(f.v_axis)
    assert_eq(f.field_sequence, 5)
    assert_true(f.sub_carrier)
    assert_eq(f.burst_amplitude, 19)
    assert_eq(f.sub_carrier_phase, 0xA5)
    // Metadata only: pixels are unchanged from the clean golden stream.
    assert_eq(m12v_md5(f.data), m2_opts_md5[i])
  }
  // A second payload pattern is also carried through and the clean stream
  // (flag cleared) reports no composite data.
  let (patched2, found2) = m2c_patch_composite(m12v_b64(m2_opts_es), false, 2, false, 7, 0x5A)
  assert_eq(found2, 12)
  let (got2, errors2) = m2l_decode_frames(patched2)
  assert_eq(errors2, 0)
  let first = got2[0]
  assert_true(first.composite_display_flag)
  assert_false(first.v_axis)
  assert_eq(first.field_sequence, 2)
  assert_false(first.sub_carrier)
  assert_eq(first.burst_amplitude, 7)
  assert_eq(first.sub_carrier_phase, 0x5A)
  let (clean, errors3) = m2l_decode_frames(m12v_b64(m2_opts_es))
  assert_eq(errors3, 0)
  assert_false(clean[0].composite_display_flag)
  assert_eq(clean[0].field_sequence, 0)
  assert_eq(clean[0].burst_amplitude, 0)
}

///|
test "lowres reconstructs at reduced resolution with a small low-frequency IDCT and scaled motion" {
  let es = m12v_b64(m2_opts_es)
  let (full, full_errors) = m2l_decode_frames(es)
  assert_eq(full_errors, 0)
  for level in [1, 2, 3] {
    let dec = @mpeg12.Mpeg12Decoder::new()
    dec.set_lowres(level)
    assert_eq(dec.lowres(), level)
    let got : Array[@mpeg12.Mpeg12Frame] = []
    for p in m12v_split(es) {
      for f in dec.decode(p) {
        got.push(f)
      }
    }
    for f in dec.flush() {
      got.push(f)
    }
    assert_eq(got.length(), full.length())
    assert_eq(dec.error_count(), 0)
    let n = 1 << level
    for i in 0..<full.length() {
      let f = full[i]
      let l = got[i]
      let w = f.width.to_int()
      let h = f.height.to_int()
      let lw = (w + n - 1) >> level
      let lh = (h + n - 1) >> level
      assert_eq(l.width.to_int(), lw)
      assert_eq(l.height.to_int(), lh)
      let lstride = lw
      let lcstride = (lw + 1) >> 1
      let lch = (lh + 1) >> 1
      assert_eq(l.data.length(), lstride * lh + lcstride * lch * 2)
      // The reduced reconstruction keeps only low-frequency coefficients
      // and scales motion vectors, so it approximates (not equals) the
      // box-filtered full-resolution picture.
      let mut sad = 0
      let mut cnt = 0
      for yy in 0..<lh {
        for xx in 0..<lw {
          let mut sum = 0
          let mut c = 0
          for dy in 0..<n {
            let sy = yy * n + dy
            if sy >= h {
              continue
            }
            for dx in 0..<n {
              let sx = xx * n + dx
              if sx >= w {
                continue
              }
              sum += f.data[sy * w + sx].to_int()
              c += 1
            }
          }
          sad +=
            (l.data[yy * lstride + xx].to_int() - (sum + c / 2) / c).abs()
          cnt += 1
        }
      }
      assert_true(sad * 100 <= cnt * 2200)
      assert_eq(l.pict_type, f.pict_type)
      assert_eq(l.interlaced_frame, f.interlaced_frame)
      assert_eq(l.frame_rate_num, f.frame_rate_num)
      assert_eq(l.profile, f.profile)
    }
  }
  let d = @mpeg12.Mpeg12Decoder::new()
  let bad : () -> Unit raise = fn() raise { d.set_lowres(4) }
  assert_true(m2l_fails(bad))
  let neg : () -> Unit raise = fn() raise { d.set_lowres(-1) }
  assert_true(m2l_fails(neg))
}

///|
test "lowres decodes MPEG-1, interlaced and field-picture vectors" {
  let vectors : Array[(Bytes, Int)] = [
    (m1_420p_es, 1),
    (m2_420i_es, 1),
    (fate_field_es, 3),
  ]
  for vec in vectors {
    let (es, level) = vec
    let (full, full_errors) = m2l_decode_frames(es)
    assert_eq(full_errors, 0)
    let dec = @mpeg12.Mpeg12Decoder::new()
    dec.set_lowres(level)
    let got : Array[@mpeg12.Mpeg12Frame] = []
    for p in m12v_split(es) {
      for f in dec.decode(p) {
        got.push(f)
      }
    }
    for f in dec.flush() {
      got.push(f)
    }
    assert_eq(got.length(), full.length())
    assert_eq(dec.error_count(), 0)
    let n = 1 << level
    for i in 0..<full.length() {
      let f = full[i]
      let l = got[i]
      assert_eq(l.width.to_int(), (f.width.to_int() + n - 1) >> level)
      assert_eq(l.height.to_int(), (f.height.to_int() + n - 1) >> level)
      let lw = l.width.to_int()
      let lh = l.height.to_int()
      let lcw = (lw + 1) >> 1
      let lch = (lh + 1) >> 1
      assert_eq(l.data.length(), lw * lh + lcw * lch * 2)
      assert_eq(l.pict_type, f.pict_type)
      assert_eq(l.interlaced_frame, f.interlaced_frame)
    }
  }
}

///|

test "a damaged slice is concealed and later pictures decode cleanly" {
  let es = m12v_b64(m2_opts_es)
  let (reference, ref_errors) = m2l_decode_frames(es)
  assert_eq(ref_errors, 0)
  // Locate the third picture's first slice and overwrite part of its data
  // with bytes that cannot form valid VLC codes. The start codes around it
  // stay intact, so the decoder must drop the damaged slice, conceal the
  // lost macroblocks and resynchronise on the following slice/picture.
  let packets = m12v_split(es)
  assert_true(packets.length() >= 6)
  let victim = packets[2]
  // Find the first slice start code (0x01..0xAF) in the victim picture.
  let mut slice_at = -1
  let mut i = 0
  while i + 3 < victim.length() {
    if victim[i].to_int() == 0 &&
      victim[i + 1].to_int() == 0 &&
      victim[i + 2].to_int() == 1 &&
      victim[i + 3].to_int() >= 0x01 &&
      victim[i + 3].to_int() <= 0xAF {
      slice_at = i
      break
    }
    i += 1
  }
  guard slice_at >= 0 else { fail("no slice found in third picture") }
  let corrupted : Array[Byte] = []
  for k in 0..<victim.length() {
    if k >= slice_at + 8 && k < slice_at + 48 {
      corrupted.push(b'\xFF')
    } else {
      corrupted.push(victim[k])
    }
  }
  let stream : Array[Byte] = []
  for k in 0..<packets.length() {
    let pkt = if k == 2 { Bytes::from_array(corrupted) } else { packets[k] }
    for b in pkt {
      stream.push(b)
    }
  }
  let (got, errors) = m2l_decode_frames(Bytes::from_array(stream))
  assert_eq(got.length(), reference.length())
  assert_true(errors > 0)
  let mut any_corrupt = false
  let mut clean_after = 0
  for k in 0..<got.length() {
    let f = got[k]
    if f.corrupt {
      any_corrupt = true
      assert_true(f.concealed_macroblocks > 0)
    } else if m2_opts_ptype[k] == 1 {
      // Intra pictures do not depend on earlier damaged references, so any
      // undamaged I picture (here the last one) must again equal the golden
      // decode bit for bit: damage stayed local.
      assert_eq(m12v_md5(f.data), m2_opts_md5[k])
      if k > 2 {
        clean_after += 1
      }
    }
  }
  assert_true(any_corrupt)
  assert_true(clean_after > 0)
  // With concealment disabled the picture is still flagged corrupt but no
  // macroblocks are reported concealed, and recovery still happens.
  let dec = @mpeg12.Mpeg12Decoder::new()
  dec.set_error_concealment(false)
  let got2 : Array[@mpeg12.Mpeg12Frame] = []
  for p in m12v_split(Bytes::from_array(stream)) {
    for f in dec.decode(p) {
      got2.push(f)
    }
  }
  for f in dec.flush() {
    got2.push(f)
  }
  assert_eq(got2.length(), reference.length())
  assert_true(dec.error_count() > 0)
  let mut corrupt2 = false
  let mut clean2 = 0
  for k in 0..<got2.length() {
    if got2[k].corrupt {
      corrupt2 = true
    } else if m2_opts_ptype[k] == 1 {
      clean2 += 1
      assert_eq(m12v_md5(got2[k].data), m2_opts_md5[k])
    }
    assert_eq(got2[k].concealed_macroblocks, 0)
  }
  assert_true(corrupt2)
  assert_true(clean2 > 0)
}

///|
test "DC gradient concealment and lowres damage recovery" {
  let es = m12v_b64(m2_opts_es)
  let packets = m12v_split(es)
  // Damage a slice of the first (intra, no reference) picture so the lost
  // macroblocks have no past picture to copy and go through the DC gradient
  // interpolation fallback.
  let mut victim_idx = -1
  let mut slice_at = -1
  let mut i = 0
  for k in 0..<packets.length() {
    let pkt = packets[k]
    let mut j = 0
    while j + 3 < pkt.length() {
      if pkt[j].to_int() == 0 &&
        pkt[j + 1].to_int() == 0 &&
        pkt[j + 2].to_int() == 1 &&
        pkt[j + 3].to_int() >= 0x01 &&
        pkt[j + 3].to_int() <= 0xAF {
        victim_idx = k
        slice_at = j
        break
      }
      j += 1
    }
    if victim_idx >= 0 {
      break
    }
  }
  guard victim_idx >= 0 && slice_at >= 0 else { fail("no slice in first picture") }
  let victim = packets[victim_idx]
  i = 0
  let corrupted : Array[Byte] = []
  for k in 0..<victim.length() {
    if k >= slice_at + 8 && k < slice_at + 48 {
      corrupted.push(b'\xFF')
    } else {
      corrupted.push(victim[k])
    }
  }
  let stream : Array[Byte] = []
  for k in 0..<packets.length() {
    let pkt = if k == victim_idx { Bytes::from_array(corrupted) } else { packets[k] }
    for b in pkt {
      stream.push(b)
    }
  }
  let (clean, clean_err) = m2l_decode_frames(es)
  assert_eq(clean_err, 0)
  let (got, errors) = m2l_decode_frames(Bytes::from_array(stream))
  assert_eq(got.length(), clean.length())
  assert_true(errors > 0)
  let mut concealed = 0
  let mut corrupt = false
  for f in got {
    if f.corrupt && f.concealed_macroblocks > 0 {
      corrupt = true
      concealed += f.concealed_macroblocks
    }
  }
  assert_true(corrupt)
  assert_true(concealed > 0)
  // The same damaged stream decodes at lowres with the reduced concealment
  // path, producing the expected number of reduced frames.
  let dec = @mpeg12.Mpeg12Decoder::new()
  dec.set_lowres(1)
  let got_low : Array[@mpeg12.Mpeg12Frame] = []
  for pkt in m12v_split(Bytes::from_array(stream)) {
    for f in dec.decode(pkt) {
      got_low.push(f)
    }
  }
  for f in dec.flush() {
    got_low.push(f)
  }
  assert_eq(got_low.length(), clean.length())
  assert_true(dec.error_count() > 0)
  let mut low_corrupt = false
  for f in got_low {
    if f.corrupt && f.concealed_macroblocks > 0 {
      low_corrupt = true
    }
  }
  assert_true(low_corrupt)
}
