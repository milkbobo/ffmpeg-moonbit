// WavPack export entry (DecodedAudio facade API). The WvMuxer and the APE
// tag writer moved to restricted/format_encode on 2026-12-09 and stay
// visible here through restricted_format_exports.mbt.

///|
/// Encode `DecodedAudio` as a lossless `.wv` file (16- or 24-bit integer PCM)
/// with optional APEv2 metadata.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn DecodedAudio::to_wv(
  self : DecodedAudio,
  bits~ : Int32 = 16,
  block_samples~ : Int32 = 4096,
  tags~ : Array[(String, String)] = [],
) -> Bytes raise MediaError {
  guard bits == 16 || bits == 24 else {
    raise DecodeError("wv mux: only 16- or 24-bit PCM is supported")
  }
  guard self.channels >= 1 && self.channels <= 2 else {
    raise DecodeError("wv mux: only mono or stereo audio is supported")
  }
  guard self.samples.length() >= self.channels else {
    raise DecodeError("wv mux: missing channel planes")
  }
  let n = self.samples[0].length()
  guard n > 0 else { raise DecodeError("wv mux: empty audio") }
  let scale = if bits == 16 { 32768.0 } else { 8388608.0 }
  let lo = if bits == 16 { -32768 } else { -8388608 }
  let hi = if bits == 16 { 32767 } else { 8388607 }
  let pcm : Array[Int32] = Array::make(n * self.channels, 0)
  for i in 0..<n {
    for ch in 0..<self.channels {
      let scaled = self.samples[ch][i] * scale
      let mut v = if scaled >= 0.0 {
        (scaled + 0.5).to_int()
      } else {
        (scaled - 0.5).to_int()
      }
      if v < lo {
        v = lo
      } else if v > hi {
        v = hi
      }
      pcm[i * self.channels + ch] = v
    }
  }
  let raw_wv = match
    @libavcodec.ff_wavpack_encode(
      pcm[:],
      self.sample_rate,
      self.channels,
      bits,
      block_samples~,
    ) {
    Ok(b) => b
    Err(e) => raise DecodeError(e)
  }
  if tags.is_empty() {
    return raw_wv
  }
  let demux = match av_wv_open(raw_wv) {
    Ok(d) => d
    Err(e) => raise DemuxError(e)
  }
  let mux = @format_encode.WvMuxer::new(tags~)
  for pkt in demux.packets {
    let payload = match demux.packet_data(raw_wv, pkt) {
      Ok(b) => b
      Err(e) => raise DemuxError(e)
    }
    match mux.write_packet(payload) {
      Ok(_) => ()
      Err(e) => raise DemuxError(e)
    }
  }
  mux.finish()
}
