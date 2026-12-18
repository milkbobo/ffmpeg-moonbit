///|
/// Decode WMA Lossless (ASF audio stream format tag 0x0163) through the
/// restricted WMA Lossless decoder. The ASF demuxer in `asf_wma.mbt`
/// supplies the 18-byte WAVEFORMATEX extension, channel count, block
/// alignment and packets; decoded frames are collected and written as a
/// 16-bit or 24-bit WAV matching the stream's coded depth.

///|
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
/// Decode an ASF file containing a WMA Lossless audio stream to WAV at the
/// coded sample rate, channel count and bit depth (16-bit streams become
/// 16-bit WAV; 24-bit streams become 24-bit WAV from the decoder's
/// left-aligned 32-bit samples). Missing or unsupported streams, invalid
/// extradata and malformed files raise `DECODE_ERROR`.
pub fn wmalossless_to_wav(data : Bytes) -> Bytes raise {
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
  let decoder = require(
    @audio_decode.wmalossless_decoder_new(
      track.extradata,
      track.sample_rate,
      track.channels,
      track.block_align,
    ),
  )
  let state = WmlState::{
    raw: [],
    bits: 0,
    channels: track.channels,
    rate: track.sample_rate,
  }
  for pkt in packets {
    if pkt.stream_index == 0 {
      let payload = pkt.data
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
  }
  for audio in require(decoder.flush()) {
    state.push(audio)
  }
  guard !state.raw.is_empty() else {
    fail("restricted: ASF WMA Lossless stream has no audio samples")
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
