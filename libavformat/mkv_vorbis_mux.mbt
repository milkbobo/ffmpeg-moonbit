///|
/// Vorbis-in-Matroska/WebM audio-only writer: one `A_VORBIS` track carrying
/// the Xiph-laced three headers in CodecPrivate and coded packets at
/// millisecond timestamps. Sample rate and channels come from the
/// identification header inside CodecPrivate. The last block can carry
/// DiscardPadding (`finish_trimmed`) for the exact presentation length.
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
/// Copyright (c) 2007 David Conrad

///|
pub struct MkvVorbisMuxer {
  codec_private : Bytes
  sample_rate : Int32
  channels : Int32
  language : String
  doctype : String
  events : Array[MkvAudioEvent]
}

///|
/// Extract the identification header from a Xiph-laced three-header Vorbis
/// CodecPrivate (`[2][lace id][lace comment][id][comment][setup]`).
fn mkv_vorbis_private_id(
  private : Bytes,
) -> Result[(Bytes, Int32, Int32), String] {
  if private.length() < 4 || private[0].to_int() != 2 {
    return Err("EINVAL: invalid Vorbis CodecPrivate")
  }
  let mut cursor = 1
  let sizes : Array[Int32] = []
  for _ in 0..<2 {
    let mut size = 0
    let mut complete = false
    while cursor < private.length() {
      let value = private[cursor].to_int()
      cursor = cursor + 1
      size = size + value
      if value < 255 {
        complete = true
        break
      }
    }
    if !complete {
      return Err("EINVAL: truncated Vorbis CodecPrivate lacing")
    }
    sizes.push(size)
  }
  if sizes[0] < 16 || cursor + sizes[0] > private.length() {
    return Err("EINVAL: missing Vorbis identification header")
  }
  let id = private[cursor:cursor + sizes[0]].to_owned()
  if id.length() < 16 || id[0:7].to_owned() != b"\x01vorbis" {
    return Err("EINVAL: invalid Vorbis identification header")
  }
  let channels = id[11].to_int()
  let sample_rate = (id[12].to_uint() |
    (id[13].to_uint() << 8) |
    (id[14].to_uint() << 16) |
    (id[15].to_uint() << 24)).reinterpret_as_int()
  if channels < 1 || channels > 8 || sample_rate <= 0 {
    return Err("EINVAL: invalid Vorbis identification header")
  }
  Ok((id, channels, sample_rate))
}

///|
pub fn mkv_vorbis_muxer_new(
  codec_private : Bytes,
  language~ : String = "und",
  doctype~ : String = "matroska",
) -> Result[MkvVorbisMuxer, String] {
  if doctype != "webm" && doctype != "matroska" {
    return Err("EINVAL: DocType must be webm or matroska")
  }
  let (_, channels, sample_rate) = match mkv_vorbis_private_id(codec_private) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  Ok({
    codec_private,
    sample_rate,
    channels,
    language: if language == "" {
      "und"
    } else {
      language
    },
    doctype,
    events: [],
  })
}

///|
pub fn MkvVorbisMuxer::write_packet(
  self : MkvVorbisMuxer,
  packet : Bytes,
  pts_ms : Int64,
  duration_ms : Int32,
) -> Result[Unit, String] {
  if packet.length() == 0 || duration_ms < 0 || pts_ms < 0L {
    return Err("EINVAL: invalid MKV/WebM Vorbis packet")
  }
  self.events.push({ pts_ms, data: packet, duration_ms })
  Ok(())
}

///|
pub fn MkvVorbisMuxer::finish(self : MkvVorbisMuxer) -> Bytes {
  self.serialize(None, 0L)
}

///|
/// Finish with an explicit presentation length in milliseconds; a non-zero
/// `discard_padding_ns` trims the end of the last block.
pub fn MkvVorbisMuxer::finish_trimmed(
  self : MkvVorbisMuxer,
  duration_ms : Double,
  discard_padding_ns~ : Int64 = 0L,
) -> Bytes {
  self.serialize(Some(duration_ms), discard_padding_ns)
}

///|
fn MkvVorbisMuxer::serialize(
  self : MkvVorbisMuxer,
  duration_ms : Double?,
  discard_padding_ns : Int64,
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
    "A_VORBIS",
    self.codec_private,
    audio,
    self.events,
    discard_padding=discard_padding_ns,
    language=self.language,
    duration_ms?,
    doctype=self.doctype,
  )
}
