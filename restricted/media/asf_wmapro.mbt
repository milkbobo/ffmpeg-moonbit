///|
/// Decode WMA Pro (ASF audio stream format tag 0x0162) through the
/// restricted WMA Pro decoder. The ASF demuxer in `asf_wma.mbt` supplies
/// the 18-byte WAVEFORMATEX extension, channel count, block alignment and
/// packets; each packet is stepped through the decoder until consumed and
/// decoded planar float frames are interleaved to signed 16-bit WAV.

///|
/// Decode an ASF file containing a WMA Pro audio stream to signed 16-bit
/// WAV at the stream sample rate and decoded channel count. Missing or
/// unsupported streams, invalid extradata and malformed files raise
/// `DECODE_ERROR`.
pub fn wmapro_to_wav(data : Bytes) -> Bytes raise {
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
  let decoder = require(
    @audio_decode.wmapro_decoder_new(
      track.extradata,
      track.sample_rate,
      track.channels,
      track.block_align,
    ),
  )
  let channels = decoder.channels()
  guard channels > 0 else {
    fail("restricted: ASF WMA Pro stream has invalid channel layout")
  }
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
          Some(rows) => asf_decode_float_samples(rows, channels, samples)
          None => ()
        }
        if used <= 0 {
          break
        }
        pos += used
      }
    }
  }
  // A short final ASF stub packet is deliberately dropped by the decoder
  // (it sets last_error but yields no frame), matching FFmpeg's behaviour.
  guard !samples.is_empty() else {
    fail("restricted: ASF WMA Pro stream has no audio samples")
  }
  acw_wav_from_samples(samples, 16, track.sample_rate, channels)
}
