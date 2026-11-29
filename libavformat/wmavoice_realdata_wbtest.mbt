///|
/// WMA Voice FATE streams through the ASF demuxer, the codec core and the
/// unified playback facade.  The PCM reference is FFmpeg 9.0.2 with
/// `-cpuflags 0` (pure C path, i.e. the av_tx C codelets this port follows).
/// The port is bit-exact against that path; differences against ffmpeg's
/// default SIMD codelets are an upstream C/SIMD divergence, not a port bug.

///|
fn wmavoice_check_core(
  data : Bytes,
  reference : Bytes,
  rate : Int32,
  expected : Int32,
  label : String,
) -> Unit raise {
  let demux = av_asf_open(data).unwrap()
  let track = demux.tracks[0]
  assert_eq(track.codec, "wmavoice", msg="\{label}: codec")
  assert_eq(track.sample_rate, rate, msg="\{label}: sample rate")
  let dec = @libavcodec.wmavoice_decoder_new(
    track.extradata,
    track.sample_rate,
    track.block_align,
  ).unwrap()
  let samples : Array[Float] = []
  for pkt in demux.packets {
    let payload = pkt.data
    let mut pos = 0
    while pos < payload.length() {
      let (used, frame) = dec.decode_packet(payload[pos:].to_owned()).unwrap()
      match frame {
        Some(f) =>
          for value in f {
            samples.push(value)
          }
        None => ()
      }
      if used <= 0 {
        break
      }
      pos += used
    }
  }
  // AV_CODEC_CAP_DELAY: ffmpeg feeds one empty packet at EOF to drain the
  // cached superframe (playback_wmavoice_flush).
  match dec.decode_packet(b"") {
    Ok((_, Some(f))) =>
      for value in f {
        samples.push(value)
      }
    _ => ()
  }
  assert_eq(
    samples.length(),
    expected,
    msg="\{label}: sample count got=\{samples.length()} want=\{expected}",
  )
  assert_eq(reference.length(), expected * 2, msg="\{label}: reference size")
  let mut max_diff = 0
  for i in 0..<expected {
    let raw = reference[i * 2].to_int() | (reference[i * 2 + 1].to_int() << 8)
    let want = if raw >= 32768 { raw - 65536 } else { raw }
    let got = @swr.swr_flt_to_s16(samples[i].to_double())
    max_diff = max_diff.max((got - want).abs())
  }
  assert_eq(max_diff, 0, msg="\{label}: max s16 difference \{max_diff}")
}

///|
fn wmavoice_check_playback(
  data : Bytes,
  reference : Bytes,
  rate : Int32,
  expected : Int32,
  label : String,
) -> Unit raise {
  let audio = decode_audio_file(data)
  assert_eq(audio.codec_id(), "wmavoice", msg="\{label}: codec")
  assert_eq(audio.sample_rate(), rate, msg="\{label}: sample rate")
  assert_eq(audio.channels(), 1, msg="\{label}: channels")
  assert_eq(audio.read_error(), "", msg="\{label}: read error")
  let samples = audio.samples()[0]
  assert_eq(
    samples.length(),
    expected,
    msg="\{label}: sample count got=\{samples.length()} want=\{expected}",
  )
  let mut max_diff = 0
  for i in 0..<expected {
    let raw = reference[i * 2].to_int() | (reference[i * 2 + 1].to_int() << 8)
    let want = if raw >= 32768 { raw - 65536 } else { raw }
    let got = @swr.swr_flt_to_s16(samples[i])
    max_diff = max_diff.max((got - want).abs())
  }
  assert_eq(max_diff, 0, msg="\{label}: max s16 difference \{max_diff}")
}

///|
test "wmavoice: 7K codec core matches default ffmpeg bit-exactly" {
  wmavoice_check_core(
    @libavutil.av_base64_decode(wmavoice_7k_wma, 1 << 20).unwrap(),
    @libavutil.av_base64_decode(wmavoice_7k_ref_simd, 1 << 20).unwrap(),
    wmavoice_7k_rate,
    wmavoice_7k_samples,
    "7K",
  )
}

///|
test "wmavoice: 11K codec core matches default ffmpeg bit-exactly" {
  wmavoice_check_core(
    @libavutil.av_base64_decode(wmavoice_11k_wma, 1 << 20).unwrap(),
    @libavutil.av_base64_decode(wmavoice_11k_ref_simd, 1 << 20).unwrap(),
    wmavoice_11k_rate,
    wmavoice_11k_samples,
    "11K",
  )
}

///|
test "wmavoice: 19K codec core matches default ffmpeg bit-exactly" {
  wmavoice_check_core(
    @libavutil.av_base64_decode(wmavoice_19k_wma, 1 << 20).unwrap(),
    @libavutil.av_base64_decode(wmavoice_19k_ref_simd, 1 << 20).unwrap(),
    wmavoice_19k_rate,
    wmavoice_19k_samples,
    "19K",
  )
}

///|
test "wmavoice: unified playback matches the pure-C reference on all streams" {
  wmavoice_check_playback(
    @libavutil.av_base64_decode(wmavoice_7k_wma, 1 << 20).unwrap(),
    @libavutil.av_base64_decode(wmavoice_7k_ref_simd, 1 << 20).unwrap(),
    wmavoice_7k_rate,
    wmavoice_7k_samples,
    "7K",
  )
  wmavoice_check_playback(
    @libavutil.av_base64_decode(wmavoice_11k_wma, 1 << 20).unwrap(),
    @libavutil.av_base64_decode(wmavoice_11k_ref_simd, 1 << 20).unwrap(),
    wmavoice_11k_rate,
    wmavoice_11k_samples,
    "11K",
  )
  wmavoice_check_playback(
    @libavutil.av_base64_decode(wmavoice_19k_wma, 1 << 20).unwrap(),
    @libavutil.av_base64_decode(wmavoice_19k_ref_simd, 1 << 20).unwrap(),
    wmavoice_19k_rate,
    wmavoice_19k_samples,
    "19K",
  )
}

///|
fn wmavoice_valid_extradata() -> Bytes raise {
  let data = av_asf_open(
      @libavutil.av_base64_decode(wmavoice_7k_wma, 1 << 20).unwrap(),
    ).unwrap().tracks[0].extradata
  assert_eq(data.length(), 46)
  data
}

///|
/// bytes 18..21 hold little-endian flags; bit 2..5 is the denoise strength.
fn wmavoice_extradata_with_flags(extradata : Bytes, flags : Int32) -> Bytes {
  let raw = extradata.to_array()
  raw[18] = (flags & 0xFF).to_byte()
  raw[19] = ((flags >> 8) & 0xFF).to_byte()
  raw[20] = ((flags >> 16) & 0xFF).to_byte()
  raw[21] = ((flags >> 24) & 0xFF).to_byte()
  Bytes::from_array(raw)
}

///|
test "wmavoice: decoder init rejects bad extradata, denoise strength and VBM tree" {
  assert_eq(
    @libavcodec.wmavoice_decoder_new(b"\x00", 8000, 100).unwrap_err(),
    "wmavoice: invalid extradata size (expected 46)",
  )
  let extradata = wmavoice_valid_extradata()
  assert_eq(
    @libavcodec.wmavoice_decoder_new(extradata, 8000, 0).unwrap_err(),
    "wmavoice: invalid block alignment",
  )
  let flags = extradata[18].to_int() |
    (extradata[19].to_int() << 8) |
    (extradata[20].to_int() << 16) |
    (extradata[21].to_int() << 24)
  // denoise_strength = (flags >> 2) & 0xF; 12 is the first invalid value.
  let bad_strength = flags - (flags & 0x3C) + (12 << 2)
  assert_eq(
    @libavcodec.wmavoice_decoder_new(
      wmavoice_extradata_with_flags(extradata, bad_strength),
      8000,
      100,
    ).unwrap_err(),
    "wmavoice: invalid denoise filter strength",
  )
  // A VBM tree with every symbol in bucket 0 overflows its three slots.
  let bad_tree = extradata.to_array()
  for i in 22..<46 {
    bad_tree[i] = b'\x00'
  }
  assert_eq(
    @libavcodec.wmavoice_decoder_new(Bytes::from_array(bad_tree), 8000, 100).unwrap_err(),
    "wmavoice: invalid VBM tree",
  )
  assert_eq(
    @libavcodec.wmavoice_decoder_new(extradata, 0, 100).unwrap_err(),
    "wmavoice: unsupported sample rate",
  )
}

///|
test "wmavoice: truncated packet header and WMAPro-in-WMAVoice bit are rejected" {
  let extradata = wmavoice_valid_extradata()
  // block_align=1 ⇒ spillover_bitsize=3; a single byte cannot hold the
  // 4+1+6+3 header bits.
  let tiny = @libavcodec.wmavoice_decoder_new(extradata, 8000, 1).unwrap()
  assert_eq(
    tiny.decode_packet(b"\x00").unwrap_err(),
    "wmavoice: truncated packet header",
  )
  // block_align=2 ⇒ header is 15 bits.  Bits 5..10 = 2 (two superframes)
  // and bit 15 = 0 (speech/music flag off) leaves the superframe starting
  // with a WMAPro-in-WMAVoice marker.
  let dec = @libavcodec.wmavoice_decoder_new(extradata, 8000, 2).unwrap()
  assert_eq(
    dec.decode_packet(b"\x00\x40").unwrap_err(),
    "wmavoice: WMAPro-in-WMAVoice is not supported",
  )
}

///|
test "wmavoice: 7K stream exercises cross-packet superframe caching" {
  let data = @libavutil.av_base64_decode(wmavoice_7k_wma, 1 << 20).unwrap()
  let demux = av_asf_open(data).unwrap()
  let track = demux.tracks[0]
  let dec = @libavcodec.wmavoice_decoder_new(
    track.extradata,
    track.sample_rate,
    track.block_align,
  ).unwrap()
  let mut cached = 0
  let mut decoded = 0
  for pkt in demux.packets {
    let payload = pkt.data
    let mut pos = 0
    while pos < payload.length() {
      let (used, frame) = dec.decode_packet(payload[pos:].to_owned()).unwrap()
      match frame {
        Some(_) => decoded += 1
        None => cached += 1
      }
      if used <= 0 {
        break
      }
      pos += used
    }
  }
  assert_true(cached > 0, msg="expected at least one spillover cache call")
  assert_true(decoded > 0, msg="expected decoded superframes")
}

///|
test "wmavoice: flush resets the decoder state" {
  let extradata = wmavoice_valid_extradata()
  let dec = @libavcodec.wmavoice_decoder_new(extradata, 8000, 100).unwrap()
  dec.flush()
  match dec.decode_packet(b"") {
    Ok(_) => ()
    Err(e) => fail(e)
  }
}
