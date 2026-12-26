///|
/// Lossless and archival audio decode paths: WavPack, TTA, Shorten, QOA, APE
/// and Musepack SV7/SV8. Every function decodes to a RIFF/WAVE file, keeping
/// the source sample rate, channel count and sample depth where the WAV
/// container can represent them.

///|
/// WavPack samples wider than 16 bits are stored left-aligned in 32 bits
/// (FFmpeg's s32 output), so 24-bit streams become 32-bit WAV files.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn wavpack_to_wav(data : Bytes) -> Bytes raise {
  let audio = require(@audio_decode.ff_wavpack_decode(data))
  let bits = if audio.bits > 16 { 32 } else { 16 }
  acw_wav_from_samples(audio.samples, bits, audio.sample_rate, audio.channels)
}

///|
/// TTA keeps its native header depth; sample depths above 16 bits are
/// left-aligned 32-bit values and become 32-bit WAV files.
pub fn tta_to_wav(data : Bytes) -> Bytes raise {
  let audio = require(@audio_decode.ff_tta_decode(data))
  let bits = if audio.bits == 8 {
    8
  } else if audio.bits == 16 {
    16
  } else {
    32
  }
  acw_wav_from_samples(audio.samples, bits, audio.sample_rate, audio.channels)
}

///|
/// Shorten keeps right-aligned signed samples at its header depth; all of
/// 8/16/24/32 bits map directly onto WAV widths.
pub fn shorten_to_wav(data : Bytes) -> Bytes raise {
  // Like FFmpeg, decode the complete blocks of a truncated Shorten stream.
  let audio = require(@audio_decode.ff_shorten_decode(data, allow_truncated=true))
  acw_wav_from_samples(audio.samples, audio.bits, audio.sample_rate, audio.channels)
}

///|
/// Decode a QOA file to 16-bit WAV. The demuxer validates that the frame
/// chain matches the file header's sample count, so the decoded frame count
/// always matches.
pub fn qoa_to_wav(data : Bytes) -> Bytes raise {
  let track = require(@format_decode.av_qoa_open(data))
  let samples : Array[Int32] = []
  for frame in track.frames {
    let start = frame.pos.to_int()
    let (_, decoded) = require(
      @audio_decode.decode_qoa_frame(data[start:start + frame.size].to_owned()),
    )
    samples.append(decoded)
  }
  guard !samples.is_empty() else { fail("restricted: QOA stream has no frames") }
  acw_wav_from_samples(samples, 16, track.sample_rate, track.channels)
}

///|
/// Decode a Monkey's Audio (APE) file to WAV at its native 8/16/24/32-bit
/// depth. Packets come from the APE demuxer and the final packet is trimmed
/// to the header's total sample count.
pub fn ape_to_wav(data : Bytes) -> Bytes raise {
  let demux = require(@format_decode.av_ape_open(data))
  let decoder = require(
    @audio_decode.ape_decoder_new(demux.extradata, demux.channels, demux.bits),
  )
  let samples : Array[Int32] = []
  let mut index = 0
  while demux.packet(index) is Some((packet, _)) {
    // `decode_frame` yields one `blocks_per_loop` chunk per call; feed the
    // same packet again until the decoder reports it is fully consumed.
    for ;; {
      let chunk = require(decoder.decode_frame(packet))
      samples.append(chunk.frame.samples)
      if chunk.packet_done {
        break
      }
    }
    index += 1
  }
  guard !samples.is_empty() else { fail("restricted: APE stream has no frames") }
  let want = demux.total_samples * demux.channels.to_int64()
  let trimmed = if want > 0L && want < samples.length().to_int64() {
    samples[0:want.to_int()].to_owned()
  } else {
    samples
  }
  acw_wav_from_samples(trimmed, demux.bits, demux.sample_rate, demux.channels)
}

///|
/// Interleave planar MPC packet output into a WAV sample buffer.
fn archival_mpc_interleave(
  planar : Array[Array[Int32]],
  channels : Int32,
  samples : Array[Int32],
) -> Unit raise {
  guard planar.length() == channels else {
    fail("restricted: inconsistent Musepack channel data")
  }
  let frames = planar[0].length()
  for plane in planar {
    guard plane.length() == frames else {
      fail("restricted: inconsistent Musepack channel data")
    }
  }
  for i in 0..<frames {
    for c in 0..<channels {
      samples.push(planar[c][i])
    }
  }
}

///|
/// Decode a Musepack SV7 file to 16-bit stereo WAV. SV7 streams are always
/// stereo; packets come from the SV7 demuxer.
pub fn mpc7_to_wav(data : Bytes) -> Bytes raise {
  let demux = require(@format_decode.av_mpc7_open(data))
  let decoder = require(@audio_decode.Mpc7Decoder::new(demux.extradata))
  let samples : Array[Int32] = []
  for i in 0..<demux.frame_count {
    let packet = match demux.packet(i) {
      Some(value) => value
      None => break
    }
    archival_mpc_interleave(
      require(decoder.decode_packet(packet)),
      2,
      samples,
    )
  }
  guard !samples.is_empty() else { fail("restricted: Musepack SV7 stream has no frames") }
  acw_wav_from_samples(samples, 16, demux.sample_rate, 2)
}

///|
/// Decode a Musepack SV8 file to 16-bit WAV at the stream's channel count,
/// trimmed to the header's total sample count.
pub fn mpc8_to_wav(data : Bytes) -> Bytes raise {
  let demux = require(@format_decode.av_mpc8_open(data))
  let decoder = require(@audio_decode.Mpc8Decoder::new(demux.extradata))
  let samples : Array[Int32] = []
  let mut index = 0
  while demux.packet(index) is Some(packet) {
    archival_mpc_interleave(
      require(decoder.decode_packet(packet)),
      demux.channels,
      samples,
    )
    index += 1
  }
  guard !samples.is_empty() else { fail("restricted: Musepack SV8 stream has no frames") }
  let want = demux.samples * demux.channels.to_int64()
  let trimmed = if want > 0L && want < samples.length().to_int64() {
    samples[0:want.to_int()].to_owned()
  } else {
    samples
  }
  acw_wav_from_samples(trimmed, 16, demux.sample_rate, demux.channels)
}
