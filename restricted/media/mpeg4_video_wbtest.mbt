///|
/// White-box tests for the raw MPEG-4 Part 2 (.m4v) video track wiring.
/// The fixture is an FFmpeg-generated 32x32 two-frame I/P stream; reference
/// frames are FFmpeg's `-cpuflags 0 -vsync 0` yuv420p output.
let mpeg4_video_fixture_b64 = "AAABsAEAAAG1iRMAAAEAAAABIADEjYgAzQEEBBRDAAABskxhdmM1Ny4yNC4xMDEAAAGzABAHAAABthBgbYRgeA/gQb5cBzB4qzWmRDrSttoeKYp803feaL0uSlvkm/YZxpECL9htpigYV/AYMgZUCkBAL8L8HoQBIEsQANFlEsfJh7uKRBLVFT++WFpZimeUZeQ4DaBmwDx6AaDAoQYD7Y9/0GUBBoBxc1NbrSoeAeTjseKvMY222OByONL0+NKGvj1KlV414QQsBUAw6B4T/nB4iATB8z/zBrBgQQDQgqkgKpIJZeXKmuFRcrbTKdLWPqf6xubtgf/kX5MQEdEsRlQQC8GCAPx9qfzYMO1YM2rBR4IOh8PQcCgHioeAea1UHQ4HmVWyxNm0DZerb6BaBc2DKBmgUIII9pfR6B8Rx2IAfDgG6PU4/ni0Py1RiX7cilRnVl1GBw5YHgP4EGEIeiQkVBBHTSsvAOLtHA/TlW/EpsfjjEwKcsmAyyf7W40lLI1jN8XM3GWUgOBZnwYdA8J/zg8RAJg+Z/5gixIAOHgNQOA1BAEfxaPBDLmkjJU1v2i2JyxOqD9plrC8ubLEpczrXw+StNMyd84CnBgQQPBCYZA2mEofJGWOTPpEzSZaxVijRAz03AVrdk1Fu3YdgQxHLxISAwIQ+H2+YYBlbAMlVAoeMNFok4AcXsD0IAfsqBBuiUzWQNapDxpOnahU298AAMM2GgA0eJRKBgUIMClVF7Q4b+ClVj3MU+/1IIacfiOPG+tbsBWjwvVMqOlvi0sbzzeb5wKEGHQPCf84PEQCYPmf+YTAYEMHgIHUENtO0l8rEbZutt40H6eN6OOFRWXRqbpbJiluZ0b7kOh3A4DCEJIHS7YPi8RgZYsU3WU/AMy8hUXbexQVzZlnXDoMEEGEgEJsDwMBtODCWqLi2LNaIze4WysZGg/itRN2scnedQdPFAeLx0DD/4MkVCGX+BvD8GHVAN82kbmj3VbYKVVEvvN30YwfVpM19totLQRZnyzla2ObB0Aw6B4T/nB4iATB8z/zBCAoh6kEIeAhiOPWxAHwlF2D0vZUf+OEhc0P1atssaz7fyxr26oa9v95zMtOBKBgQAYQxG8kVpARBH+372YHjCre36kbA5L28HF6cBmAHg8B/GgoggD+b/wkpfM9LGy5UwopZPXVkqdJ+AX4v5HKg5XhGDNgw7BSiWEMGEAIIMIyUEKM7CxWrElpm3JGqOQ+irNUcYRokHeuGgYQx8JbXgYeJwQB4yClHgMkwFG3R+XB4wXsAGp8Lo3o3BVRpLggNKS2l+xscLKmaYcAAAG2UPAzvwAAwwVP0mYFR8/SELH+3QjGA0c="

///|
fn mpeg4_video_test_find_vop(data : Bytes) -> Int {
  let mut i = 0
  while i + 4 <= data.length() {
    if data[i].to_int() == 0 &&
      data[i + 1].to_int() == 0 &&
      data[i + 2].to_int() == 1 &&
      data[i + 3].to_int() == 0xB6 {
      return i
    }
    i += 1
  }
  -1
}

///|
test "MPEG-4 raw stream decodes I/P frames and rejects malformed inputs" {
  let data = @base64.decode(mpeg4_video_fixture_b64) catch {
    _ => fail("invalid MPEG-4 fixture base64")
  }
  let (info, frames) = mpeg4_decode_frames(data)
  guard info is {
    "format": "m4v",
    "codec": "mpeg4",
    "width": Number(w, ..),
    "height": Number(h, ..),
    "pixel_format": "yuv420p",
    "frame_count": Number(n, ..),
    ..
  } else {
    fail("unexpected MPEG-4 info shape")
  }
  assert_eq(w.to_int(), 32)
  assert_eq(h.to_int(), 32)
  assert_eq(n.to_int(), 2)
  assert_eq(frames.length(), 2)
  assert_eq(frames[0].length(), 32 * 32 * 3 / 2)
  assert_eq(frames[1].length(), 32 * 32 * 3 / 2)
  assert_eq(md5_hex(frames[0]), "144c479d50885e3e993b6ae4ad25d0d3")
  assert_eq(md5_hex(frames[1]), "4e2b0aad376916742b003e6921bbcd97")

  let vop = mpeg4_video_test_find_vop(data)
  assert_true(vop > 0)
  let no_vop = data[:vop].to_owned()
  let no_vol = data[vop:].to_owned()
  let truncated = data[:data.length() - 30].to_owned()
  let cases : Array[(String, Bytes)] = [
    ("junk", b"junk"),
    ("empty", b""),
    ("no-vop", no_vop),
    ("no-vol-header", no_vol),
    ("truncated", truncated),
  ]
  for c in cases {
    let (_label, input) = c
    try mpeg4_decode_frames(input) catch {
      _ => ()
    } noraise {
      _ => fail("expected MPEG-4 rejection")
    }
  }
}
///|
/// FFmpeg-generated 64x48 six-frame quarter-pel stream (`-flags +qpel+mv4
/// -bf 2 -q:v 1 -g 16`); exercises 16x16 and 8x8 qpel phases, B-frame
/// averaging and no_rounding. Reference frames are FFmpeg's yuv420p output.
let mpeg4_qpel_fixture_b64 = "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"

///|
/// FFmpeg-generated 32x32 twelve-frame stream with two GOPs
/// (`-g 10 -bf 2 -q:v 4`); the second GOP header sets time_base = 1 and
/// its trailing B frame must still be decoded after the delayed I frame.
let mpeg4_gop_fixture_b64 = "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"

///|
test "MPEG-4 raw stream decodes quarter-pel frames" {
  let data = @base64.decode(mpeg4_qpel_fixture_b64) catch {
    _ => fail("invalid MPEG-4 qpel fixture base64")
  }
  let (info, frames) = mpeg4_decode_frames(data)
  guard info is {
    "format": "m4v",
    "codec": "mpeg4",
    "width": Number(w, ..),
    "height": Number(h, ..),
    "pixel_format": "yuv420p",
    "frame_count": Number(n, ..),
    ..
  } else {
    fail("unexpected MPEG-4 qpel info shape")
  }
  assert_eq(w.to_int(), 64)
  assert_eq(h.to_int(), 48)
  assert_eq(n.to_int(), 6)
  assert_eq(frames.length(), 6)
  let expected = [
    "2fa4e33ada281062fbabb8c65e6f9d9a",
    "1685d6389cd6811c7e442ed1cdbae0ae",
    "a9f75aa33922ab28ac7b549e72835828",
    "2fd3e58f2bea943b9a86458d6ee7677f",
    "523b4735cf17cf93c23c15dc1e3b7001",
    "728a0c8852647a804fee32773dc35e81",
  ]
  for i in 0..<6 {
    assert_eq(frames[i].length(), 64 * 48 * 3 / 2)
    assert_eq(md5_hex(frames[i]), expected[i])
  }
}

///|
test "MPEG-4 raw stream follows GOP headers across packets" {
  let data = @base64.decode(mpeg4_gop_fixture_b64) catch {
    _ => fail("invalid MPEG-4 GOP fixture base64")
  }
  let (info, frames) = mpeg4_decode_frames(data)
  guard info is {
    "format": "m4v",
    "codec": "mpeg4",
    "width": Number(w, ..),
    "height": Number(h, ..),
    "pixel_format": "yuv420p",
    "frame_count": Number(n, ..),
    ..
  } else {
    fail("unexpected MPEG-4 GOP info shape")
  }
  assert_eq(w.to_int(), 32)
  assert_eq(h.to_int(), 32)
  assert_eq(n.to_int(), 12)
  assert_eq(frames.length(), 12)
  let expected = [
    "ca08a132ccffdd3852d49e1105d4daed",
    "ca08a132ccffdd3852d49e1105d4daed",
    "b97327b5bddb12dea72f216c3e273c42",
    "2be7b347650b446f478bc69c596c379b",
    "a34bf91b77a751b25178f20ba89f0b41",
    "a34bf91b77a751b25178f20ba89f0b41",
    "2aee949347f8a7ab6094cf31336fb268",
    "8fc779888f040696a9f2fa1ffe8d326a",
    "8fc779888f040696a9f2fa1ffe8d326a",
    "9c2fb2c91d8c7ff827860be9b57a1aae",
    "d88ad1780533dcb1aca91c8e053aa514",
    "98298b7142d89dbc56f65de9fe16b1ac",
  ]
  for i in 0..<12 {
    assert_eq(frames[i].length(), 32 * 32 * 3 / 2)
    assert_eq(md5_hex(frames[i]), expected[i])
  }
}


///|
test "MPEG-4 raw stream probe reports dimensions and frame rate" {
  let data = @base64.decode(mpeg4_video_fixture_b64) catch {
    _ => fail("invalid MPEG-4 fixture base64")
  }
  guard probe_media(data) is Some(env) else { fail("m4v probe none") }
  let text = env.stringify()
  assert_true(text.contains("\"format_name\":\"m4v\""))
  assert_true(text.contains("\"codec_type\":\"video\""))
  assert_true(text.contains("\"codec_name\":\"mpeg4\""))
  assert_true(text.contains("\"width\":32"))
  assert_true(text.contains("\"height\":32"))
  assert_true(text.contains("\"pix_fmt\":\"yuv420p\""))
  assert_true(text.contains("\"r_frame_rate\":\"25/1\""))
  guard env is {
    "probe": { "format": { "duration": Number(dur, ..), .. }, .. },
    ..
  } else {
    fail("m4v probe missing duration")
  }
  assert_true(dur == 0.0)

  let qpel = @base64.decode(mpeg4_qpel_fixture_b64) catch {
    _ => fail("invalid MPEG-4 qpel fixture base64")
  }
  guard probe_media(qpel) is Some(qenv) else {
    fail("m4v qpel probe none")
  }
  let qtext = qenv.stringify()
  assert_true(qtext.contains("\"width\":64"))
  assert_true(qtext.contains("\"height\":48"))
  assert_true(qtext.contains("\"pix_fmt\":\"yuv420p\""))
  assert_true(qtext.contains("\"r_frame_rate\":\"10/1\""))

  match probe_media(data[:32].to_owned()) {
    Some(_) => fail("truncated m4v accepted")
    None => ()
  }
  match probe_media(b"junk") {
    Some(_) => fail("junk accepted as m4v")
    None => ()
  }
}

///|
test "MPEG-4 raw stream muxes into a Matroska video track" {
  let data = @base64.decode(mpeg4_video_fixture_b64) catch {
    _ => fail("invalid MPEG-4 fixture base64")
  }
  let vop = mpeg4_video_test_find_vop(data)
  assert_true(vop > 0)
  let mkv = mpeg4_to_mkv(data)
  let len = mkv.length()
  let (id, ds, size, unknown) = mkv_read_header(mkv, 0, len)
  assert_eq(id, 0x1A45DFA3U)
  assert_true(!unknown)
  let pos = ds + size.to_int()
  let (sid, sds, ssize, _) = mkv_read_header(mkv, pos, len)
  assert_eq(sid, 0x18538067U)
  let seg_end = sds + ssize.to_int()
  let mut p = sds
  let mut saw_tracks = false
  let timestamps : Array[Int] = []
  let flags : Array[Int] = []
  let payloads : Array[Bytes] = []
  let mut private_bytes = Bytes::from_array([])
  let mut codec_id = ""
  let mut width = 0
  let mut height = 0
  let mut default_dur = 0L
  while p < seg_end {
    let (cid, cds, csize, cunknown) = mkv_read_header(mkv, p, seg_end)
    assert_true(!cunknown)
    let e = cds + csize.to_int()
    if cid == 0x1654AE6BU {
      saw_tracks = true
      let mut tp = cds
      while tp < e {
        let (tid, tds, tsize, _) = mkv_read_header(mkv, tp, e)
        let te = tds + tsize.to_int()
        if tid == 0xAEU {
          let mut ep = tds
          while ep < te {
            let (eid, eds, esize, _) = mkv_read_header(mkv, ep, te)
            let ee = eds + esize.to_int()
            if eid == 0x83U {
              assert_eq(mkv_read_uint(mkv, eds, ee), 1)
            } else if eid == 0x86U {
              codec_id = mkv_read_string(mkv, eds, ee)
            } else if eid == 0x63A2U {
              private_bytes = mkv[eds:ee].to_owned()
            } else if eid == 0x23E383U {
              default_dur = mkv_read_u64(mkv, eds, ee)
            } else if eid == 0xE0U {
              let mut vp = eds
              while vp < ee {
                let (vid, vds, vsize, _) = mkv_read_header(mkv, vp, ee)
                let ve = vds + vsize.to_int()
                if vid == 0xB0U {
                  width = mkv_read_uint(mkv, vds, ve)
                } else if vid == 0xBAU {
                  height = mkv_read_uint(mkv, vds, ve)
                }
                vp = ve
              }
            }
            ep = ee
          }
        }
        tp = te
      }
    } else if cid == 0x1F43B675U {
      let mut cp = cds
      while cp < e {
        let (bid, bds, bsize, _) = mkv_read_header(mkv, cp, e)
        let be = bds + bsize.to_int()
        if bid == 0xA3U {
          assert_eq(mkv[bds].to_int() & 0x7f, 1)
          let rel = (mkv[bds + 1].to_int() << 8) | mkv[bds + 2].to_int()
          timestamps.push(rel)
          flags.push(mkv[bds + 3].to_int())
          payloads.push(mkv[bds + 4:be].to_owned())
        }
        cp = be
      }
    }
    p = e
  }
  assert_true(saw_tracks)
  assert_eq(codec_id, "V_MPEG4/ISO/ASP")
  assert_eq(private_bytes, data[:vop].to_owned())
  assert_eq(width, 32)
  assert_eq(height, 32)
  assert_eq(default_dur, 40000000L)
  assert_eq(timestamps, [0, 40])
  assert_eq(flags, [0x80, 0x00])
  assert_eq(payloads.length(), 2)
  let joined : Array[Byte] = []
  for payload in payloads {
    for b in payload {
      joined.push(b)
    }
  }
  assert_eq(Bytes::from_array(joined), data)
  guard probe_media(mkv) is Some(env) else { fail("m4v mkv probe none") }
  let probe_text = env.stringify()
  assert_true(probe_text.contains("\"format_name\":\"matroska,webm\""))
  assert_true(probe_text.contains("\"codec_name\":\"mpeg4\""))
  assert_true(probe_text.contains("\"codec_type\":\"video\""))
  assert_true(probe_text.contains("\"r_frame_rate\":\"25/1\""))
  assert_true(probe_text.contains("\"width\":32"))
  assert_true(probe_text.contains("\"height\":32"))
  guard env is { "probe": { "format": { "duration": Number(dur, ..), .. }, .. }, .. } else {
    fail("m4v mkv probe shape")
  }
  assert_true((dur - 0.08).abs() < 0.001)
  for input in [b"", b"junk", data[:vop].to_owned()] {
    try
      mpeg4_to_mkv(input)
    catch {
      _ => ()
    } noraise {
      _ => fail("expected m4v mux rejection")
    }
  }
}

///|
test "Matroska MPEG-4 video track decodes frames and rejects invalid inputs" {
  let data = @base64.decode(mpeg4_video_fixture_b64) catch {
    _ => fail("invalid MPEG-4 fixture base64")
  }
  let (ref_info, ref_frames) = mpeg4_decode_frames(data)
  let mkv = mpeg4_to_mkv(data)
  let (info, frames) = mkv_decode_frames(mkv)
  guard info is {
    "format": "matroska,webm",
    "codec": "mpeg4",
    "width": Number(w, ..),
    "height": Number(h, ..),
    "pixel_format": "yuv420p",
    "frame_count": Number(n, ..),
    ..
  } else {
    fail("unexpected Matroska MPEG-4 info shape")
  }
  assert_eq(w.to_int(), 32)
  assert_eq(h.to_int(), 32)
  assert_eq(n.to_int(), 2)
  let _ = ref_info
  assert_eq(frames.length(), ref_frames.length())
  for i in 0..<frames.length() {
    assert_eq(frames[i], ref_frames[i])
  }
  assert_eq(md5_hex(frames[0]), "144c479d50885e3e993b6ae4ad25d0d3")
  assert_eq(md5_hex(frames[1]), "4e2b0aad376916742b003e6921bbcd97")
  for input in [b"", b"junk", mkv[:mkv.length() / 2].to_owned()] {
    try
      mkv_decode_frames(input)
    catch {
      _ => ()
    } noraise {
      _ => fail("expected Matroska MPEG-4 decode rejection")
    }
  }
}

///|
test "Matroska MPEG-4 track extracts back to the original m4v stream" {
  let data = @base64.decode(mpeg4_video_fixture_b64) catch {
    _ => fail("invalid MPEG-4 fixture base64")
  }
  let mkv = mpeg4_to_mkv(data)
  assert_eq(mkv_to_m4v(mkv), data)

  // A VOP-only Matroska track prepends CodecPrivate during extraction.
  let vop = mpeg4_video_test_find_vop(data)
  assert_true(vop > 0)
  let ranges = mpeg4_packet_ranges(data)
  let events : Array[@format_encode.MkvVideoEvent] = []
  for k, range in ranges {
    let (start, end) = range
    let packet = if k == 0 {
      data[vop:end].to_owned()
    } else {
      data[start:end].to_owned()
    }
    events.push({
      pts_ms: (k * 40).to_int64(),
      data: packet,
      keyframe: k == 0,
    })
  }
  let vop_only = @format_encode.mkv_video_document(
    "V_MPEG4/ISO/ASP",
    data[:vop].to_owned(),
    32,
    32,
    events,
    default_duration_ns=40000000UL,
    duration_ms=0.08,
  )
  assert_eq(mkv_to_m4v(vop_only), data)

  for input in [b"", b"junk"] {
    try
      mkv_to_m4v(input)
    catch {
      _ => ()
    } noraise {
      _ => fail("expected mkv_to_m4v rejection")
    }
  }
}

///|
/// FFmpeg 9.0.3 libxvid `-gmc 1 -mpeg_quant 1 -q:v 4 -mbd 2` 64x48 stream:
/// 3-point affine GMC (`num_sprite_warping_points=3`, `sprite_warping_accuracy=3`,
/// `VOLC`), 20 frames. Reference MD5 is FFmpeg `-idct simple` yuv420p output.
let mpeg4_gmc_fixture_b64 = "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"

///|
test "MPEG-4 raw stream decodes 3-point affine GMC frames" {
  let data = @base64.decode(mpeg4_gmc_fixture_b64) catch {
    _ => fail("invalid GMC fixture base64")
  }
  let (info, frames) = mpeg4_decode_frames(data)
  guard info is {
    "format": "m4v",
    "codec": "mpeg4",
    "width": Number(w, ..),
    "height": Number(h, ..),
    "pixel_format": "yuv420p",
    "frame_count": Number(n, ..),
    ..
  } else {
    fail("unexpected GMC info shape")
  }
  assert_eq(w.to_int(), 64)
  assert_eq(h.to_int(), 48)
  assert_eq(n.to_int(), 20)
  assert_eq(frames.length(), 20)
  let cat : Array[Byte] = []
  for frame in frames {
    assert_eq(frame.length(), 64 * 48 * 3 / 2)
    for b in frame {
      cat.push(b)
    }
  }
  assert_eq(md5_hex(Bytes::from_array(cat)), "df221fc1ffdea623077d6ca0e6ac7e74")
  let mkv = mpeg4_to_mkv(data)
  assert_true(mkv.length() > data.length())
}
