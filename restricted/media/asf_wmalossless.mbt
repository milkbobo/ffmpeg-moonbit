///|
/// Decode WMA Lossless (format tag 0x0163) from an ASF or RIFF/WAVE
/// container through the restricted WMA Lossless decoder. Decoded frames
/// are collected and written as a 16-bit or 24-bit WAV matching the
/// stream's coded depth.

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
priv struct WmlState {
  raw : Array[Int32]
  mut bits : Int32
  mut channels : Int32
  mut rate : Int32
}

///|
fn WmlState::push(self : WmlState, audio : @audio_decode.WmallAudio) -> Unit {
  self.bits = audio.bits
  self.channels = audio.channels
  self.rate = audio.sample_rate
  for sample in audio.samples {
    self.raw.push(sample)
  }
}

///|
fn wmalossless_decode_packets(
  extra : Bytes,
  rate : Int,
  channel_count : Int,
  block_align : Int,
  packets : Array[Bytes],
) -> Bytes raise {
  let decoder = require(
    @audio_decode.wmalossless_decoder_new(
      extra,
      rate,
      channel_count,
      block_align,
    ),
  )
  let state = WmlState::{
    raw: [],
    bits: 0,
    channels: channel_count,
    rate,
  }
  for payload in packets {
    let mut pos = 0
    while pos < payload.length() {
      let (used, frame) = require(
        decoder.decode_packet(payload[pos:].to_owned()),
      )
      let mut produced = false
      match frame {
        Some(audio) => {
          produced = true
          state.push(audio)
        }
        None => ()
      }
      if used == 0 && produced {
        continue
      }
      if used <= 0 {
        break
      }
      pos += used
    }
  }
  for audio in require(decoder.flush()) {
    state.push(audio)
  }
  guard !state.raw.is_empty() else {
    fail("restricted: WMA Lossless stream has no audio samples")
  }
  guard state.bits == 16 || state.bits == 24 else {
    fail("restricted: unsupported WMA Lossless bit depth \{state.bits}")
  }
  let samples = if state.bits == 24 {
    state.raw.map(sample => sample >> 8)
  } else {
    state.raw
  }
  acw_wav_from_samples(samples, state.bits, state.rate, state.channels)
}

///|
/// Decode a WMA Lossless stream stored in ASF or RIFF/WAVE (format tag
/// 0x0163) to WAV at the coded sample rate, channel count and bit depth
/// (16-bit streams become 16-bit WAV; 24-bit streams become 24-bit WAV
/// from the decoder's left-aligned 32-bit samples). Missing or unsupported
/// streams, invalid extradata and malformed files raise `DECODE_ERROR`.
pub fn wmalossless_to_wav(data : Bytes) -> Bytes raise {
  if data.length() >= 12 && data[0:4] == b"RIFF"[:] &&
    data[8:12] == b"WAVE"[:] {
    let stream = wav_wma_parse(data)
    guard stream.format_tag == 0x0163 else {
      fail("restricted: WAV is not WMA Lossless (0x0163)")
    }
    let packets = wav_wma_packets(stream.payload, stream.block_align)
    return wmalossless_decode_packets(
      stream.extra,
      stream.sample_rate,
      stream.channels,
      stream.block_align,
      packets,
    )
  }
  let file = asf_parse_file(data)
  let tracks : Array[AsfWmaTrack] = []
  for t in file.tracks {
    if !t.is_video && t.codec == "wmalossless" {
      tracks.push(t)
    }
  }
  guard !tracks.is_empty() else {
    fail("restricted: ASF file has no WMA Lossless audio stream")
  }
  let packets = asf_collect_packets(data, file, tracks)
  let track = tracks[0]
  guard track.channels > 0 && track.sample_rate > 0 &&
    track.block_align > 0 else {
    fail("restricted: ASF WMA Lossless stream has invalid parameters")
  }
  let payloads : Array[Bytes] = []
  for pkt in packets {
    if pkt.stream_index == 0 {
      payloads.push(pkt.data)
    }
  }
  wmalossless_decode_packets(
    track.extradata,
    track.sample_rate,
    track.channels,
    track.block_align,
    payloads,
  )
}
