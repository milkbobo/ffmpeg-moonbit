// avr_audio demuxer, moved from libavformat on 2026-12-09. The export entry
// (DecodedAudio facade API) stays in the facade.
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY.

///|
/// Audio Visual Research PCM layout from FFmpeg 9.0.3 and SoX avr.c.
/// Copyright (c) 2012 Paul B Mahol
pub let avr_header_size = 128

///|
pub fn probe_avr(pd : ProbeData) -> Int32 {
  let data = pd.buf
  if data.length() < 16 || data[:4] != b"2BIT" {
    return 0
  }
  let channel_flag = pb_be16(data, 12)
  let bits = pb_be16(data, 14)
  if (channel_flag == 0U || channel_flag == 0xffffU) &&
    (bits == 8U || bits == 16U) {
    probe_score_extension
  } else {
    probe_score_extension / 2
  }
}

///|
pub fn avr_open(data : Bytes) -> Result[RawAudioTrack, String] {
  guard data.length() > avr_header_size && data[:4] == b"2BIT" else {
    return Err("avr: missing header or PCM payload")
  }
  let channels = match pb_be16(data, 12) {
    0U => 1
    0xffffU => 2
    _ => return Err("avr: unsupported channel flag")
  }
  let bits = pb_be16(data, 14)
  let codec = match (bits, pb_be16(data, 16)) {
    (8U, 0U) => "pcm_u8"
    (8U, 0xffffU) => "pcm_s8"
    (16U, 0U) => "pcm_u16be"
    (16U, 0xffffU) => "pcm_s16be"
    _ => return Err("avr: unsupported PCM depth or signedness")
  }
  let rate = (pb_be32(data, 22) & 0xffffffU).reinterpret_as_int()
  let width = bits.reinterpret_as_int() / 8
  guard rate > 0 && (data.length() - avr_header_size) % (channels * width) == 0 else {
    return Err("avr: invalid sample rate or incomplete PCM frame")
  }
  Ok(
    raw_pcm_track(data.length(), avr_header_size, codec, rate, channels, width),
  )
}

