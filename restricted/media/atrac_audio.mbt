///|
/// ATRAC1 audio from AEA containers decoded to IEEE float32 WAV. AEA files
/// carry 212-byte sound units per channel; the decoder emits 512 planar
/// float samples per channel and the rate is fixed at 44100 Hz.

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn aea_planes_to_wav(
  planes : Array[Array[Double]],
  frames_out : Int,
  channels : Int,
  rate : Int,
) -> Bytes raise {
  let mux = require(@format_encode.wav_muxer_new(rate, channels, 32, float=true))
  let interleaved : Array[Float] = []
  for i in 0..<frames_out {
    for ch in 0..<channels {
      interleaved.push(Float::from_double(planes[ch][i]))
    }
  }
  mux.write_float_samples(interleaved)
  mux.finish()
}

///|
/// Decode an MD STUDIO AEA file to an IEEE float32 WAV at 44100 Hz. Each
/// 212-byte sound unit per channel decodes to 512 float samples. The title
/// in the AEA header is ignored. Damaged sound units raise `DECODE_ERROR`.
pub fn aea_to_wav(data : Bytes) -> Bytes raise {
  let track = require(@format_decode.av_aea_open(data))
  guard track.frames.length() > 0 else {
    fail("restricted: AEA file has no sound units")
  }
  let channels = track.channels
  let decoder = require(@audio_decode.Atrac1Decoder::new(channels))
  let planes : Array[Array[Double]] = []
  for ch in 0..<channels {
    ignore(ch)
    planes.push([])
  }
  for f in track.frames {
    let start = f.pos.to_int()
    let payload = data[start:start + f.size].to_owned()
    let rows = require(decoder.decode_frame(payload))
    guard rows.length() == channels else {
      fail("restricted: inconsistent ATRAC1 channel data")
    }
    for ch in 0..<channels {
      planes[ch].append(rows[ch])
    }
  }
  let frames_out = track.frames.length() * 512
  aea_planes_to_wav(planes, frames_out, channels, 44100)
}
