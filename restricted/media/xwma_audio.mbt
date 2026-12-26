///|
/// xWMA (RIFF/XWMA) audio decoded to 16-bit WAV. WMA v1/v2 packets are
/// decoded by the pinned FFmpeg-compatible decoder; the container's
/// block_align, bit_rate and codec extradata select the decoder parameters.
/// The decoder's encoder-delay/skip samples are trimmed from the start so
/// the output length matches the coded presentation duration.

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn xwma_rows_to_wav(
  rows : Array[Array[Double]],
  frames : Int,
  channels : Int,
  rate : Int,
) -> Bytes raise {
  let samples : Array[Int32] = []
  for i in 0..<frames {
    for ch in 0..<channels {
      let v = rows[ch][i]
      let s = if v >= 1.0 { 32767 } else if v <= -1.0 { -32768 } else {
        (v * 32768.0).to_int()
      }
      samples.push(s)
    }
  }
  acw_wav_from_samples(samples, 16, rate, channels)
}

///|
/// Decode a Microsoft xWMA file to a 16-bit WAV. Only WMA v1 and v2 audio
/// tracks are supported; WMA Pro/Lossless/Voice raise `DECODE_ERROR`.
pub fn xwma_to_wav(data : Bytes) -> Bytes raise {
  let demux = require(@format_decode.av_xwma_open(data))
  guard demux.codec == "wmav1" || demux.codec == "wmav2" else {
    fail("restricted: xWMA codec \{demux.codec} is not supported")
  }
  let version = if demux.codec == "wmav1" { 1 } else { 2 }
  let offset = if version == 1 { 2 } else { 4 }
  let flags2 = if demux.extradata.length() >= offset + 2 {
    demux.extradata[offset].to_int() |
      (demux.extradata[offset + 1].to_int() << 8)
  } else {
    0
  }
  let decoder = require(
    @audio_decode.wma_decoder_new(
      version,
      demux.sample_rate,
      demux.channels,
      demux.bit_rate,
      demux.block_align,
      flags2,
    ),
  )
  let planes : Array[Array[Double]] = []
  for ch in 0..<demux.channels {
    ignore(ch)
    planes.push([])
  }
  for p in demux.packets {
    let payload = require(demux.packet_data(data, p))
    let rows = require(decoder.decode_packet(payload))
    guard rows.length() == demux.channels else {
      fail("restricted: inconsistent WMA channel data")
    }
    for ch in 0..<demux.channels {
      planes[ch].append(rows[ch])
    }
  }
  // FFmpeg trims the final flush frame (the xWMA container duration counts
  // only the coded packet frames), so only packet-decoded samples are kept.
  let frames = planes[0].length()
  guard frames > 0 else { fail("restricted: xWMA has no presentation samples") }
  xwma_rows_to_wav(planes, frames, demux.channels, demux.sample_rate)
}
