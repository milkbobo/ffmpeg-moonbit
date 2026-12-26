// AC-3 / E-AC-3 / MP3 audio tracks in Matroska, moved from libavformat
// (mkv_audio_mux.mbt) on 2026-12-09. The codec state is fully in-band, so no
// CodecPrivate is written; the generic EBML writers live in
// `restricted/format_encode`.
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY.
// Ported from FFmpeg n9.0.3: libavformat/matroskaenc.c.
// Copyright (c) 2007 David Conrad

///|
/// One AC-3, E-AC-3 or MP3 track in Matroska (`A_AC3` / `A_EAC3` /
/// `A_MPEG/L3`).
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub struct MkvAc3Muxer {
  codec_id : String
  sample_rate : Int32
  channels : Int32
  language : String
  events : Array[MkvAudioEvent]
}

///|
pub fn mkv_ac3_muxer_new(
  sample_rate : Int32,
  channels : Int32,
  language~ : String = "und",
) -> Result[MkvAc3Muxer, String] {
  if sample_rate <= 0 || channels < 1 || channels > 6 {
    return Err("EINVAL: invalid MKV/AC-3 stream parameters")
  }
  Ok({
    codec_id: "A_AC3",
    sample_rate,
    channels,
    language: if language == "" {
      "und"
    } else {
      language
    },
    events: [],
  })
}

///|
pub fn mkv_eac3_muxer_new(
  sample_rate : Int32,
  channels : Int32,
  language~ : String = "und",
) -> Result[MkvAc3Muxer, String] {
  if sample_rate <= 0 || channels < 1 || channels > 6 {
    return Err("EINVAL: invalid MKV/E-AC-3 stream parameters")
  }
  Ok({
    codec_id: "A_EAC3",
    sample_rate,
    channels,
    language: if language == "" {
      "und"
    } else {
      language
    },
    events: [],
  })
}

///|
/// One MP3 track in Matroska (`A_MPEG/L3`).  MP3 frames are self-describing,
/// so no CodecPrivate is written.
pub fn mkv_mp3_muxer_new(
  sample_rate : Int32,
  channels : Int32,
  language~ : String = "und",
) -> Result[MkvAc3Muxer, String] {
  if sample_rate <= 0 || channels < 1 || channels > 2 {
    return Err("EINVAL: invalid MKV/MP3 stream parameters")
  }
  Ok({
    codec_id: "A_MPEG/L3",
    sample_rate,
    channels,
    language: if language == "" {
      "und"
    } else {
      language
    },
    events: [],
  })
}

///|
pub fn MkvAc3Muxer::write_packet(
  self : MkvAc3Muxer,
  packet : Bytes,
  pts_ms : Int64,
  duration_ms : Int32,
) -> Result[Unit, String] {
  if packet.length() < 2 || duration_ms <= 0 || pts_ms < 0L {
    return Err("EINVAL: invalid MKV/AC-3 packet")
  }
  self.events.push({ pts_ms, data: packet, duration_ms, })
  Ok(())
}

///|
pub fn MkvAc3Muxer::finish(self : MkvAc3Muxer) -> Bytes {
  let audio : Array[Byte] = []
  webm_float_elem(audio, 0xB5, 1, self.sample_rate.to_double())
  webm_uint_elem(
    audio,
    0x9F,
    1,
    self.channels.reinterpret_as_uint().to_uint64(),
  )
  mkv_audio_document(
    self.codec_id,
    b"",
    audio,
    self.events,
    language=self.language,
  )
}
