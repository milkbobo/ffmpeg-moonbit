///|
/// AVI muxer facade. The container writer lives in
/// `restricted/format_encode/avi_mux.mbt` (moved out of libavformat on
/// 2026-12-25); this file re-exports its public API and keeps the
/// `DecodedAudio` export helper.
/// Copyright (c) 2000 Fabrice Bellard
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
/// Preserve libavformat API for the restricted AVI muxer
/// (`restricted/format_encode`).
pub using @format_encode {
  av_avi_mux_audio,
  avi_mux_tag,
  type AviMuxer,
  type AviAudioStreamConfig,
  type AviVideoStreamConfig,
}

///|
using @format_encode { avi_mux_gcd }

///|
/// Export `DecodedAudio` as a standard 16-bit PCM AVI file.
pub fn DecodedAudio::to_avi_pcm(
  self : DecodedAudio,
  tags~ : Array[(String, String)] = [],
) -> Bytes raise MediaError {
  guard self.channels >= 1 && self.sample_rate > 0 else {
    raise DecodeError("avi mux: invalid audio format")
  }
  guard self.samples.length() >= self.channels else {
    raise DecodeError("avi mux: missing channel planes")
  }
  let n = self.samples[0].length()
  let ch = self.channels
  let block_align = ch * 2
  let cfg = AviAudioStreamConfig::new(
    "pcm_s16le",
    self.sample_rate,
    ch,
    bits_per_sample=16,
    block_align~,
  )
  let mux = match AviMuxer::new([cfg], tags~) {
    Ok(m) => m
    Err(e) => raise DemuxError(e)
  }
  // Write in ~1024-sample chunks (standard AVI audio chunking)
  let chunk_samples = 1024
  let mut pos = 0
  while pos < n {
    let take = (n - pos).min(chunk_samples)
    let raw : Array[Byte] = Array::make(take * block_align, b'\x00')
    let mut off = 0
    for i in pos..<(pos + take) {
      for c in 0..<ch {
        let scaled = self.samples[c][i] * 32768.0
        let mut v = if scaled >= 0.0 {
          (scaled + 0.5).to_int()
        } else {
          (scaled - 0.5).to_int()
        }
        if v < -32768 {
          v = -32768
        } else if v > 32767 {
          v = 32767
        }
        let u = v.reinterpret_as_uint()
        raw[off] = (u & 0xFFU).to_byte()
        raw[off + 1] = ((u >> 8) & 0xFFU).to_byte()
        off = off + 2
      }
    }
    match mux.write_packet(0, Bytes::from_array(raw)) {
      Ok(_) => ()
      Err(e) => raise DemuxError(e)
    }
    pos = pos + take
  }
  mux.finish()
}