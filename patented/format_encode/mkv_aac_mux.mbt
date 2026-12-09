// AAC-specific Matroska writing, moved from libavformat on 2026-12-09.
// Based on FFmpeg n9.0.3 libavformat/matroskaenc.c, copyright (c) 2007 David Conrad.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
/// One AAC-in-Matroska track. `asc` defaults to the AAC-LC
/// AudioSpecificConfig derived from the sample rate/channel count.
pub struct MkvAacMuxer {
  sample_rate : Int32
  channels : Int32
  asc : Bytes
  codec_delay : UInt64
  language : String
  events : Array[MkvAudioEvent]
}

///|
pub fn mkv_aac_muxer_new(
  sample_rate : Int32,
  channels~ : Int32 = 2,
  asc~ : Bytes? = None,
  codec_delay_ns~ : UInt64 = 0UL,
  language~ : String = "und",
) -> Result[MkvAacMuxer, String] {
  if sample_rate <= 0 || channels < 1 || channels > 7 {
    return Err("EINVAL: invalid MKV/AAC stream parameters")
  }
  let asc_bytes = match asc {
    Some(a) =>
      if a.length() < 2 {
        return Err("EINVAL: invalid AudioSpecificConfig")
      } else {
        a
      }
    None => Bytes::from_array(mp4_av_asc(sample_rate, channels))
  }
  Ok({
    sample_rate,
    channels,
    asc: asc_bytes,
    codec_delay: codec_delay_ns,
    language: if language == "" {
      "und"
    } else {
      language
    },
    events: [],
  })
}

///|
pub fn MkvAacMuxer::write_packet(
  self : MkvAacMuxer,
  packet : Bytes,
  pts_ms : Int64,
  duration_ms : Int32,
) -> Result[Unit, String] {
  if packet.length() == 0 || duration_ms <= 0 || pts_ms < 0L {
    return Err("EINVAL: invalid MKV/AAC packet")
  }
  self.events.push({ pts_ms, data: packet, duration_ms, })
  Ok(())
}

///|
pub fn MkvAacMuxer::finish(self : MkvAacMuxer) -> Bytes {
  self.serialize(None, 0L)
}

///|
pub fn MkvAacMuxer::serialize(
  self : MkvAacMuxer,
  duration_ms : Double?,
  discard_padding : Int64,
) -> Bytes {
  let audio : Array[Byte] = []
  webm_float_elem(audio, 0xB5, 1, self.sample_rate.to_double())
  webm_uint_elem(
    audio,
    0x9F,
    1,
    self.channels.reinterpret_as_uint().to_uint64(),
  )
  mkv_audio_document(
    "A_AAC",
    self.asc,
    audio,
    self.events,
    codec_delay=self.codec_delay,
    discard_padding~,
    language=self.language,
    duration_ms?,
  )
}

///|
/// Default AAC CodecPrivate for the combined A/V Matroska muxer: the
/// AAC-LC AudioSpecificConfig derived from the declared rate/channels.
pub fn mkv_av_aac_asc(sample_rate : Int32, channels : Int32) -> Bytes {
  Bytes::from_array(mp4_av_asc(sample_rate, channels))
}
