///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
using @restricted_format_encode {flv_audio_header, flv_write_audio_tag}

///|
/// Encode a mono PCM track and write the Nellymoser FLV audio tags.
pub fn av_flv_encode_nellymoser(
  pcm : Array[Double],
  sample_rate : Int32,
  encode : (ArrayView[Double]) -> Result[Bytes, String]?,
  flush : () -> Result[Bytes, String]?,
) -> Result[Bytes, String] {
  let (format, rate_code) = match sample_rate {
    8000 => (5, 0)
    16000 => (4, 0)
    11025 => (6, 1)
    22050 => (6, 2)
    44100 => (6, 3)
    _ => return Err("Nellymoser requires 8000, 11025, 16000, 22050 or 44100 Hz")
  }
  guard !pcm.is_empty() else { return Err("Nellymoser FLV: no audio samples") }
  let out = flv_audio_header.to_array()
  let prefix = Bytes::make(
    1,
    ((format << 4) | (rate_code << 2) | 0x02).to_byte(),
  )
  let rate = sample_rate.to_int64()
  let tail = pcm.length().to_int64() % 256L
  // The frame queue stamps a block with its first sample minus the encoder's
  // 128-sample lookahead; the FLV muxer shifts the stream so that the first
  // timestamp is zero.
  let shift = @libavutil.av_rescale(128L, 1000L, rate)
  let mut blocks = 0L
  let mut pos = 0
  while pos < pcm.length() {
    let end = (pos + 256).min(pcm.length())
    match encode(pcm[pos:end]) {
      Some(Ok(block)) => {
        let start = blocks * 256L - 128L
        blocks += 1L
        let timestamp = @libavutil.av_rescale(start, 1000L, rate) + shift
        if flv_write_audio_tag(out, timestamp, prefix, block[:]) is Err(error) {
          return Err(error)
        }
      }
      Some(Err(e)) => return Err(e)
      None => ()
    }
    pos = end
  }
  match flush() {
    Some(Ok(block)) => {
      // The queue is drained: the timestamp comes from its first entry, moved
      // on by the samples the last block was short of. A short frame that no
      // full frame preceded is that entry itself, already past them.
      let short = if blocks == 1L { 0L } else { tail }
      let start = blocks * 256L - 128L - short
      let timestamp = @libavutil.av_rescale(start, 1000L, rate) + shift
      if flv_write_audio_tag(out, timestamp, prefix, block[:]) is Err(error) {
        return Err(error)
      }
    }
    Some(Err(e)) => return Err(e)
    None => ()
  }
  Ok(Bytes::from_array(out))
}
