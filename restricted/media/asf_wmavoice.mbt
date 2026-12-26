///|
/// Decode WMA Voice (ASF audio stream format tag 0x000A) through the
/// restricted WMA Voice decoder. The ASF demuxer in `asf_wma.mbt` supplies
/// the 46-byte codec extradata, block alignment and packets; packets are
/// fed until consumed, each completed 480-sample superframe is converted
/// with FFmpeg's lrintf rounding, and one empty packet drains the cached
/// superframe at EOF.

///|
/// Decode an ASF file containing a mono WMA Voice stream to signed 16-bit
/// WAV at the stream sample rate. Missing/unsupported streams, invalid
/// extradata or malformed files raise `DECODE_ERROR`.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn wmavoice_to_wav(data : Bytes) -> Bytes raise {
  let file = asf_parse_file(data)
  let tracks : Array[AsfWmaTrack] = []
  for t in file.tracks {
    if !t.is_video && t.codec == "wmavoice" {
      tracks.push(t)
    }
  }
  guard !tracks.is_empty() else {
    fail("restricted: ASF file has no WMA Voice audio stream")
  }
  let packets = asf_collect_packets(data, file, tracks)
  let track = tracks[0]
  guard track.channels == 1 && track.sample_rate > 0 &&
    track.block_align > 0 else {
    fail("restricted: ASF WMA Voice stream has invalid parameters")
  }
  let decoder = require(
    @audio_decode.wmavoice_decoder_new(
      track.extradata,
      track.sample_rate,
      track.block_align,
    ),
  )
  let samples : Array[Int32] = []
  for pkt in packets {
    if pkt.stream_index == 0 {
      let payload = pkt.data
      let mut pos = 0
      while pos < payload.length() {
        let (used, frame) = require(
          decoder.decode_packet(payload[pos:].to_owned()),
        )
        match frame {
          Some(values) =>
            for value in values {
              samples.push(pm_flt_to_s16(value.to_double()))
            }
          None => ()
        }
        if used <= 0 {
          break
        }
        pos += used
      }
    }
  }
  // AV_CODEC_CAP_DELAY: one empty packet completes the cached superframe.
  let (_, tail) = require(decoder.decode_packet(b""))
  match tail {
    Some(values) =>
      for value in values {
        samples.push(pm_flt_to_s16(value.to_double()))
      }
    None => ()
  }
  guard !samples.is_empty() else {
    fail("restricted: ASF WMA Voice stream has no audio samples")
  }
  acw_wav_from_samples(samples, 16, track.sample_rate, 1)
}
