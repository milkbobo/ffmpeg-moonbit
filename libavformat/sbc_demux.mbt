///|
/// Index raw SBC or mSBC frames. Packet offsets address their original bytes
/// and PTS counts PCM samples per channel. Frame bitpool can vary.
///
/// ```mbt check
/// test {
///   assert_true(@libavformat.av_sbc_open(b"") is Err("sbc: empty stream"))
/// }
/// ```
pub fn av_sbc_open(data : Bytes) -> Result[RawAudioTrack, String] {
  if data.is_empty() {
    return Err("sbc: empty stream")
  }
  let first = match @libavcodec.parse_sbc_header(data[:]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let frames : Array[RawAudioFrame] = []
  let mut pos = 0
  let mut pts = 0L
  while pos < data.length() {
    let header = match @libavcodec.parse_sbc_header(data[pos:]) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    if header.frame_bytes > data.length() - pos {
      return Err("sbc: truncated frame")
    }
    if header.sample_rate != first.sample_rate ||
      header.channels != first.channels ||
      header.subbands != first.subbands ||
      header.msbc != first.msbc {
      return Err("sbc: stream parameters changed")
    }
    let duration = header.blocks * header.subbands
    frames.push({
      pos: pos.to_int64(),
      size: header.frame_bytes,
      pts,
      duration,
      is_keyframe: true,
    })
    pos += header.frame_bytes
    pts += duration.to_int64()
  }
  Ok({
    codec: "sbc",
    profile: if first.msbc {
      "mSBC"
    } else {
      "SBC"
    },
    sample_rate: first.sample_rate,
    channels: first.channels,
    frame_size: first.blocks * first.subbands,
    frames,
    total_samples: pts,
    bit_rate: (data.length().to_int64() *
    8L *
    first.sample_rate.to_int64() /
    pts).to_int(),
    id3v2_size: 0,
    info_frame_size: 0,
  })
}

///|
/// Encode mono or stereo as a raw SBC stream, or mono as mSBC. SBC keeps
/// the input rate, which must be 16, 32, 44.1 or 48 kHz; mSBC resamples to
/// 16 kHz. Only whole frames are written, as FFmpeg does, so an incomplete
/// final frame is dropped.
pub fn DecodedAudio::to_sbc(
  self : DecodedAudio,
  msbc~ : Bool = false,
) -> Bytes raise MediaError {
  if msbc {
    guard self.channels == 1 else {
      raise UnsupportedCodec("mSBC export requires a mono track")
    }
  } else {
    guard self.channels == 1 || self.channels == 2 else {
      raise UnsupportedCodec("SBC export requires mono or stereo")
    }
  }
  let audio = if msbc && self.sample_rate != 16000 {
    self.resample_to(16000)
  } else {
    self
  }
  let samples = @swr.swr_flt_planar_to_s16(audio.samples, audio.channels) catch {
    error => raise DecodeError(error.to_string())
  }
  match
    @libavcodec.encode_sbc(samples[:], audio.sample_rate, audio.channels, msbc~) {
    Ok(data) => data
    Err(error) => raise DecodeError(error)
  }
}

///|
/// FFmpeg's raw SBC format uses the extension. Buffer-only playback probes
/// the protected header and checks the next frame boundary when available.
fn probe_sbc(pd : ProbeData) -> Int32 {
  guard @libavcodec.parse_sbc_header(pd.buf[:]) is Ok(first) &&
    first.frame_bytes <= pd.buf.length() else {
    return 0
  }
  if first.frame_bytes == pd.buf.length() ||
    @libavcodec.parse_sbc_header(pd.buf[first.frame_bytes:]) is Ok(_) {
    probe_score_extension + 3
  } else {
    probe_score_extension / 2
  }
}
