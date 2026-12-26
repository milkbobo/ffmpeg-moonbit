///|
/// Remaining audio container demuxers wired to WAV: Westwood VQA audio.
/// `SND0` chunks carry PCM (`pcm_u8`/`pcm_s16le`), `SND1` Westwood SND1
/// DPCM and `SND2` IMA ADPCM (Westwood flavour).

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn racc_media_type_audio(media_type : @format_shared.MediaType) -> Bool {
  media_type.equal(@format_shared.MediaType::Audio)
}

///|
/// Decode the audio track of a Westwood Studios VQA file to a 16-bit WAV
/// (24-bit input via SND0 s16 is also written as 16-bit). Video packets are
/// ignored; the first audio stream wins.
pub fn wsvqa_audio_to_wav(data : Bytes) -> Bytes raise {
  let demux = require(@format_decode.av_wsvqa_open(data))
  var audio_stream : @format_decode.WsVqaStream? = None
  let stream = fn() -> @format_decode.WsVqaStream raise {
    match audio_stream {
      Some(st) => st
      None => {
        for st in demux.streams {
          if racc_media_type_audio(st.media_type) {
            audio_stream = Some(st)
            return st
          }
        }
        fail("restricted: VQA file has no audio stream")
      }
    }
  }
  let samples : Array[Int32] = []
  var decoder : @audio_decode.AdpcmDecoder? = None
  for p in demux.packets {
    guard p.stream_index != 0 else { continue }
    let st = stream()
    match st.codec {
      "pcm_u8" => samples.append(racc_pcm_u8_to_s16(p.data))
      "pcm_s16le" => {
        let d = p.data
        samples.append(
          Array::makei(
            d.length() / 2,
            i => (d[i * 2].to_int() | (d[i * 2 + 1].to_int() << 8)) << 16 >> 16,
          ),
        )
      }
      "ws_snd1" => {
        samples.append(require(@audio_decode.decode_ws_snd1(p.data)))
      }
      "adpcm_ima_ws" => {
        let dec = match decoder {
          Some(d) => d
          None => {
            let d = require(
              @audio_decode.adpcm_decoder_new(
                "adpcm_ima_ws",
                st.channels,
                extradata=Some(st.extradata),
              ),
            )
            decoder = Some(d)
            d
          }
        }
        samples.append(require(dec.decode_block(p.data)).samples)
      }
      other => fail("restricted: unsupported VQA audio codec \{other}")
    }
  }
  guard !samples.is_empty() else {
    fail("restricted: VQA file has no audio samples")
  }
  let st = stream()
  acw_wav_from_samples(samples, 16, st.sample_rate, st.channels)
}
