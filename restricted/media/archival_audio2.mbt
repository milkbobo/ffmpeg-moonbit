///|
/// Remaining lossless / archival / speech decoders with self-describing raw
/// streams in the restricted tree: MLP, TrueHD, G.723.1 and DSD (DSF/DFF,
/// including DST-compressed DSDIFF). Each decodes to a RIFF/WAVE file; the
/// decoded representation is documented per function.

///|
/// Decode a raw MLP (Meridian Lossless Packing) stream to WAV at the native
/// 16- or 24-bit depth. 16-bit streams produce 16-bit WAV; 20/24-bit streams
/// carry left-justified 32-bit samples and are written as 24-bit WAV.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn mlp_to_wav(data : Bytes) -> Bytes raise {
  let audio = require(@audio_decode.ff_mlp_decode_stream(data))
  if audio.bits <= 16 {
    acw_wav_from_samples(audio.samples, 16, audio.sample_rate, audio.channels)
  } else {
    // 20/24-bit samples are left-justified 32-bit values.
    acw_wav_from_samples(
      audio.samples.map(v => v >> 8),
      24,
      audio.sample_rate,
      audio.channels,
    )
  }
}

///|
/// Decode a raw TrueHD (Dolby TrueHD) stream to a 24-bit WAV. TrueHD carries
/// left-justified 32-bit samples; they are written at the coded 24-bit depth.
pub fn truehd_to_wav(data : Bytes) -> Bytes raise {
  let audio = require(@audio_decode.ff_truehd_decode_stream(data))
  acw_wav_from_samples(
    audio.samples.map(v => v >> 8),
    24,
    audio.sample_rate,
    audio.channels,
  )
}
///|
/// Decode a raw G.723.1 stream (24-byte 6.3 kbit/s, 20-byte 5.3 kbit/s or
/// 4-byte SID frames, self-framing from the first byte's low bits) to mono
/// signed 16-bit WAV at 8000 Hz. Each frame decodes to 240 samples and the
/// decoder state carries across frames.
pub fn g7231_to_wav(data : Bytes) -> Bytes raise {
  let track = require(@format_decode.g7231_open(data))
  guard track.sample_rate == 8000 && track.channels == 1 else {
    fail("restricted: unexpected G.723.1 stream parameters")
  }
  let decoder = require(@audio_decode.G7231Decoder::new(track.channels))
  let samples : Array[Int32] = []
  for frame in track.frames {
    let start = frame.pos.to_int()
    let chunk = data[start:start + frame.size].to_owned()
    let (_, decoded) = require(decoder.decode_packet(chunk))
    match decoded {
      Some(values) => samples.append(values)
      None => ()
    }
  }
  guard !samples.is_empty() else { fail("restricted: G.723.1 stream has no frames") }
  let trimmed = if track.total_samples > 0L &&
    track.total_samples < samples.length().to_int64() {
    samples[0:track.total_samples.to_int()].to_owned()
  } else {
    samples
  }
  acw_wav_from_samples(trimmed, 16, 8000, 1)
}

///|
/// Decode a DSD Stream File (DSF) to an IEEE float32 WAV at one eighth of
/// the DSD rate (one float per DSD byte, matching FFmpeg's DSD decoder
/// output of one sample per input byte scaled to [-1, 1)). Bits are
/// interpreted least-significant first per DSF, and the padded final block's
/// channel-plane spacing is skipped.
pub fn dsf_to_wav(data : Bytes) -> Bytes raise {
  dsd_file_to_wav(data, false)
}

///|
/// Decode a DSDIFF (DFF) file to an IEEE float32 WAV at one eighth of the
/// DSD rate. Uncompressed DFF bits are most-significant first and samples
/// are interleaved. DST-compressed DFF (`DST ` audio in `DSTF` frames) is
/// decoded frame by frame through the DST filter bank and the same DSD
/// synthesis filter, producing the same float32 WAV layout.
pub fn dff_to_wav(data : Bytes) -> Bytes raise {
  dsd_file_to_wav(data, true)
}

fn dsd_file_to_wav(data : Bytes, dff : Bool) -> Bytes raise {
  let track = require(if dff {
    @format_decode.av_dff_open(data)
  } else {
    @format_decode.av_dsf_open(data)
  })
  let channels = track.channels
  if track.codec == "dst" {
    let decoder = require(
      @audio_decode.dst_decoder_new(channels, track.sample_rate),
    )
    let planes : Array[Array[Double]] = []
    for ch in 0..<channels {
      ignore(ch)
      planes.push([])
    }
    let mut produced = 0L
    for frame in track.frames {
      let start = frame.pos.to_int()
      let payload = data[start:start + frame.size].to_owned()
      let rows = require(decoder.decode_packet(payload))
      guard rows.length() == channels else {
        fail("restricted: inconsistent DST channel data")
      }
      for ch in 0..<channels {
        planes[ch].append(rows[ch])
      }
      produced += frame.duration.to_int64()
    }
    let frames_out = produced.min(track.total_samples).to_int()
    guard frames_out > 0 else { fail("restricted: DST stream has no samples") }
    return dsd_float_wav(track.sample_rate, channels, planes, frames_out)
  }
  let little_endian_bits = track.codec.has_prefix("dsd_lsbf")
  let planar = track.codec.has_suffix("_planar")
  let decoder = require(
    @audio_decode.dsd_decoder_new(
      channels,
      little_endian_bits=little_endian_bits,
      planar=planar,
    ),
  )
  let planes : Array[Array[Double]] = []
  for ch in 0..<channels {
    ignore(ch)
    planes.push([])
  }
  // DSF pads each channel plane of the final block to the block stride; the
  // demuxer exposes the spacing through `padded_plane_stride`.
  let pad = if dff || planar == false { 0 } else { track.padded_plane_stride }
  let total_bytes = track.total_samples * channels.to_int64()
  let mut produced = 0L
  let count = track.frames[track.frames.length() - 1].size / channels
  for i, frame in track.frames {
    let start = frame.pos.to_int()
    let payload = if pad > 0 && i + 1 == track.frames.length() {
      let packed : Array[Byte] = []
      for ch in 0..<channels {
        let base = start + ch * pad
        for k in 0..<count {
          packed.push(data[base + k])
        }
      }
      Bytes::from_array(packed)
    } else {
      data[start:start + frame.size].to_owned()
    }
    let rows = require(decoder.decode_packet(payload))
    guard rows.length() == channels else {
      fail("restricted: inconsistent DSD channel data")
    }
    for ch in 0..<channels {
      planes[ch].append(rows[ch])
    }
    produced += (payload.length() / channels).to_int64()
    if produced >= total_bytes {
      break
    }
  }
  let frames_out = produced.to_int()
  guard frames_out > 0 else { fail("restricted: DSD stream has no samples") }
  for plane in planes {
    guard plane.length() >= frames_out else {
      fail("restricted: inconsistent DSD channel data")
    }
  }
  dsd_float_wav(track.sample_rate, channels, planes, frames_out)
}

fn dsd_float_wav(
  sample_rate : Int32,
  channels : Int32,
  planes : Array[Array[Double]],
  frames_out : Int,
) -> Bytes raise {
  // The DSD demuxer already reports the decimated output rate (freq / 8).
  let mux = require(
    @format_encode.wav_muxer_new(sample_rate, channels, 32, float=true),
  )
  let interleaved : Array[Float] = []
  for i in 0..<frames_out {
    for ch in 0..<channels {
      interleaved.push(Float::from_double(planes[ch][i]))
    }
  }
  mux.write_float_samples(interleaved)
  mux.finish()
}