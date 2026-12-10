// SoX native format reading split on 2026-12-09 from the FFmpeg n9.0.3 soxdec.c port.
// Copyright (c) 2009 Daniel Verkamp. Based on libSoX sox-fmt.c,
// copyright (c) 2008 robs@users.sourceforge.net.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
/// Native SoX format from FFmpeg 9.0.3 soxdec.c and soxenc.c.
/// Copyright (c) 2009 Daniel Verkamp. LGPL-2.1-or-later.
pub fn probe_sox(pd : ProbeData) -> Int32 {
  let data = pd.buf
  if data.length() >= 28 &&
    (data[:4] == b".SoX" || data[:4] == b"XoS.") &&
    wav_u32(data[:], 4, false) != 0L &&
    wav_u32(data[:], 24, false) != 0L {
    probe_score_max
  } else {
    0
  }
}

///|
pub fn sox_open(data : Bytes) -> Result[RawAudioTrack, String] {
  guard data.length() >= 32 && probe_sox(ProbeData::new(data)) > 0 else {
    return Err("sox: invalid header")
  }
  let be = data[:4] == b"XoS."
  let view = data[:]
  let header_size = wav_u32(view, 4, be)
  let channels = wav_u32(view, 24, be)
  let comment = wav_u32(view, 28, be)
  let start = header_size + 4L
  guard header_size >= 28L + comment &&
    start % 8L == 0L &&
    start < data.length().to_int64() &&
    channels >= 1L &&
    channels <= 65535L else {
    return Err("sox: invalid header extent or channel count")
  }
  let low = wav_u32(view, if be { 20 } else { 16 }, be)
  let high = wav_u32(view, if be { 16 } else { 20 }, be)
  let rate = ((high << 32) | low)
    .reinterpret_as_uint64()
    .reinterpret_as_double()
  guard rate >= 1.0 && rate <= 2147483647.0 else {
    return Err("sox: invalid sample rate")
  }
  let ch = channels.to_int()
  let align = ch * 4
  let payload_size = data.length() - start.to_int()
  guard payload_size % align == 0 else {
    return Err("sox: incomplete PCM frame")
  }
  let codec = if be { "pcm_s32be" } else { "pcm_s32le" }
  Ok(raw_pcm_track(data.length(), start.to_int(), codec, rate.to_int(), ch, 4))
}
