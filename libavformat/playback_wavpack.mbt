///|
/// Decode one WavPack packet (a single block or multi-block packet) into an
/// `AudioFrame` by normalizing the block's `total_samples` header field to its
/// own `block_samples` before calling `ff_wavpack_decode`.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn playback_decode_wavpack_packet(
  data : Bytes,
  pts : Int64,
) -> AudioFrame raise MediaError {
  guard data.length() >= WV_HEADER_SIZE else {
    raise DecodeError("wavpack: truncated packet")
  }
  let patched : Array[Byte] = Array::makei(data.length(), i => data[i])
  patched[12] = patched[20]
  patched[13] = patched[21]
  patched[14] = patched[22]
  patched[15] = patched[23]
  let out = match @libavcodec.ff_wavpack_decode(Bytes::from_array(patched)) {
    Ok(v) => v
    Err(e) => raise DecodeError(e)
  }
  let scale = if out.bits <= 16 { 32768.0 } else { 2147483648.0 }
  playback_integer_audio_frame(
    out.samples,
    out.channels,
    out.sample_rate,
    scale,
    pts,
  )
}
