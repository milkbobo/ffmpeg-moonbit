///|
/// Decode WMA Pro (format tag 0x0162) from an ASF or RIFF/WAVE container
/// through the restricted WMA Pro decoder. Packets are stepped through the
/// decoder until consumed and decoded planar float frames are interleaved
/// to signed 16-bit WAV.

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn wmapro_decode_packets(
  extra : Bytes,
  rate : Int,
  channel_count : Int,
  block_align : Int,
  packets : Array[Bytes],
) -> Bytes raise {
  let decoder = require(
    @audio_decode.wmapro_decoder_new(
      extra,
      rate,
      channel_count,
      block_align,
    ),
  )
  let channels = decoder.channels()
  guard channels > 0 else {
    fail("restricted: WMA Pro stream has invalid channel layout")
  }
  let samples : Array[Int32] = []
  for payload in packets {
    let mut pos = 0
    while pos < payload.length() {
      let (used, frame) = require(
        decoder.decode_packet(payload[pos:].to_owned()),
      )
      match frame {
        Some(rows) => asf_decode_float_samples(rows, channels, samples)
        None => ()
      }
      if used <= 0 {
        break
      }
      pos += used
    }
  }
  // A short final stub packet is deliberately dropped by the decoder,
  // matching FFmpeg's behaviour.
  guard !samples.is_empty() else {
    fail("restricted: WMA Pro stream has no audio samples")
  }
  acw_wav_from_samples(samples, 16, rate, channels)
}

///|
/// Decode a WMA Pro stream stored in ASF or RIFF/WAVE (format tag 0x0162)
/// to signed 16-bit WAV at the stream sample rate and decoded channel
/// count. Missing or unsupported streams, invalid extradata and malformed
/// files raise `DECODE_ERROR`.
pub fn wmapro_to_wav(data : Bytes) -> Bytes raise {
  if data.length() >= 12 && data[0:4] == b"RIFF"[:] &&
    data[8:12] == b"WAVE"[:] {
    let stream = wav_wma_parse(data)
    guard stream.format_tag == 0x0162 else {
      fail("restricted: WAV is not WMA Pro (0x0162)")
    }
    let packets = wav_wma_packets(stream.payload, stream.block_align)
    return wmapro_decode_packets(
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
    if !t.is_video && t.codec == "wmapro" {
      tracks.push(t)
    }
  }
  guard !tracks.is_empty() else {
    fail("restricted: ASF file has no WMA Pro audio stream")
  }
  let packets = asf_collect_packets(data, file, tracks)
  let track = tracks[0]
  guard track.channels > 0 && track.sample_rate > 0 &&
    track.block_align > 0 else {
    fail("restricted: ASF WMA Pro stream has invalid parameters")
  }
  let payloads : Array[Bytes] = []
  for pkt in packets {
    if pkt.stream_index == 0 {
      payloads.push(pkt.data)
    }
  }
  wmapro_decode_packets(
    track.extradata,
    track.sample_rate,
    track.channels,
    track.block_align,
    payloads,
  )
}
