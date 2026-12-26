// Moved to the restricted format_encode package on 2026-12-08.
///|
/// AMF0 and tag helpers for the FLV writers.
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
/// Copyright (c) 2003 The FFmpeg Project

///|
fn flv_mux_u24(out : Array[Byte], v : Int) -> Unit {
  out.push(((v >> 16) & 0xFF).to_byte())
  out.push(((v >> 8) & 0xFF).to_byte())
  out.push((v & 0xFF).to_byte())
}

///|
/// Append one tag: 11-byte header, the body and the PreviousTagSize.
fn flv_mux_tag(
  out : Array[Byte],
  tag : Byte,
  ts : Int64,
  body : Bytes,
) -> Result[Unit, String] {
  guard ts >= 0L && ts <= 0x7fffffffL else {
    return Err("flv: tag timestamp out of range")
  }
  guard body.length() < 0xffffff &&
    out.length().to_int64() +
    body.length().to_int64() +
    15L <=
    0x7fffffffL else {
    return Err("flv: tag or file too large")
  }
  out.push(tag)
  flv_mux_u24(out, body.length())
  flv_mux_u24(out, ts.to_int())
  out.push(((ts >> 24) & 0x7f).to_byte())
  for _ in 0..<3 {
    out.push(0)
  }
  for byte in body {
    out.push(byte)
  }
  aiff_mux_u32be(out, (body.length() + 11).reinterpret_as_uint())
  Ok(())
}

///|
fn flv_amf_double(out : Array[Byte], value : Double) -> Unit {
  out.push(0)
  let bits = value.reinterpret_as_uint64()
  for shift = 56; shift >= 0; shift = shift - 8 {
    out.push(((bits >> shift) & 0xFFUL).to_byte())
  }
}

///|
/// Append an AMF0 string body: 16-bit length and UTF-8 bytes.
fn flv_amf_string_body(out : Array[Byte], text : String) -> Unit {
  let bytes = @utf8.encode(text)
  out.push((bytes.length() >> 8).to_byte())
  out.push(bytes.length().to_byte())
  for byte in bytes {
    out.push(byte)
  }
}

///|
/// `onMetaData` script tag, laid out like FFmpeg's `write_metadata`. The
/// offsets of the `duration` and `filesize` values are recorded for `finish`.
fn FlvAvMuxer::write_metadata(self : FlvAvMuxer) -> Result[Unit, String] {
  let has_audio = self.sample_rate > 0
  let count = 4 +
    (if has_audio { 5 } else { 0 }) +
    2 +
    (if self.frame_rate_num > 0 { 1 } else { 0 }) +
    self.tags.length()
  let meta : Array[Byte] = []
  for byte in b"\x02\x00\x0aonMetaData\x08" {
    meta.push(byte)
  }
  aiff_mux_u32be(meta, count.reinterpret_as_uint())
  flv_amf_string_body(meta, "duration")
  self.duration_offset = self.out.length() + 11 + meta.length() + 1
  flv_amf_double(meta, self.initial_duration)
  flv_amf_string_body(meta, "width")
  flv_amf_double(meta, self.width.to_double())
  flv_amf_string_body(meta, "height")
  flv_amf_double(meta, self.height.to_double())
  flv_amf_string_body(meta, "videodatarate")
  flv_amf_double(meta, self.video_bit_rate.to_double() / 1024.0)
  if self.frame_rate_num > 0 {
    flv_amf_string_body(meta, "framerate")
    flv_amf_double(
      meta,
      self.frame_rate_num.to_double() / self.frame_rate_den.to_double(),
    )
  }
  flv_amf_string_body(meta, "videocodecid")
  // Codec tag of H.264 (7) or the fourCC of an Enhanced FLV video codec.
  flv_amf_double(
    meta,
    if self.video_codec == "hevc" {
      1752589105.0 // MKBETAG('h','v','c','1')
    } else if self.video_codec == "vp9" {
      1987063865.0 // MKBETAG('v','p','0','9')
    } else if self.video_codec == "av1" {
      1635135537.0 // MKBETAG('a','v','0','1')
    } else {
      7.0
    },
  )
  if has_audio {
    flv_amf_string_body(meta, "audiodatarate")
    flv_amf_double(meta, self.audio_bit_rate.to_double() / 1024.0)
    flv_amf_string_body(meta, "audiosamplerate")
    flv_amf_double(meta, self.sample_rate.to_double())
    flv_amf_string_body(meta, "audiosamplesize")
    flv_amf_double(meta, 16.0)
    flv_amf_string_body(meta, "stereo")
    meta.push(1)
    meta.push(if self.channels == 2 { 1 } else { 0 })
    flv_amf_string_body(meta, "audiocodecid")
    flv_amf_double(
      meta,
      if self.audio_codec == "mp3" {
        2.0
      } else if self.audio_codec == "opus" {
        1332770163.0 // MKBETAG('O','p','u','s')
      } else {
        10.0
      },
    )
  }
  for tag in self.tags {
    flv_amf_string_body(meta, tag.0)
    meta.push(2)
    flv_amf_string_body(meta, tag.1)
  }
  flv_amf_string_body(meta, "filesize")
  self.filesize_offset = self.out.length() + 11 + meta.length() + 1
  flv_amf_double(meta, 0.0)
  for byte in b"\x00\x00\x09" {
    meta.push(byte)
  }
  flv_mux_tag(self.out, 18, 0L, Bytes::from_array(meta))
}

///|
/// The `colorInfo` metadata tag FFmpeg writes in front of the first HEVC
/// packet: an object holding an empty `colorConfig`.
let flv_hevc_color_info : Bytes = b"\xd4hvc1\x02\x00\x09colorInfo\x03\x00\x0bcolorConfig\x03\x00\x00\x09\x00\x00\x09"

///|
/// Emit the video and audio sequence headers.
fn FlvAvMuxer::write_sequence_headers(self : FlvAvMuxer) -> Result[Unit, String] {
  let head : Array[Byte] = []
  if self.video_codec == "hevc" {
    for byte in b"\x90hvc1" {
      head.push(byte)
    }
  } else if self.video_codec == "vp9" {
    for byte in b"\x90vp09" {
      head.push(byte)
    }
  } else if self.video_codec == "av1" {
    for byte in b"\x90av01" {
      head.push(byte)
    }
  } else {
    for byte in b"\x17\x00\x00\x00\x00" {
      head.push(byte)
    }
  }
  for byte in self.extradata {
    head.push(byte)
  }
  match flv_mux_tag(self.out, 9, 0L, Bytes::from_array(head)) {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  if self.sample_rate > 0 && self.audio_codec == "aac" {
    let head : Array[Byte] = []
    for byte in b"\xaf\x00" {
      head.push(byte)
    }
    for byte in self.aac_asc {
      head.push(byte)
    }
    match flv_mux_tag(self.out, 8, 0L, Bytes::from_array(head)) {
      Ok(_) => ()
      Err(error) => return Err(error)
    }
  } else if self.sample_rate > 0 && self.audio_codec == "opus" {
    let head : Array[Byte] = [b'\x90'] // EX_HEADER | AudioPacketTypeSequenceStart
    for byte in b"Opus" {
      head.push(byte)
    }
    for byte in self.opus_head {
      head.push(byte)
    }
    match flv_mux_tag(self.out, 8, 0L, Bytes::from_array(head)) {
      Ok(_) => ()
      Err(error) => return Err(error)
    }
    let cfg : Array[Byte] = [b'\x94'] // EX_HEADER | AudioPacketTypeMultichannelConfig
    for byte in b"Opus" {
      cfg.push(byte)
    }
    cfg.push(b'\x01') // AudioChannelOrderNative
    cfg.push(self.channels.to_byte())
    let mask = if self.channels == 2 { 0x3 } else { 0x4 }
    cfg.push(((mask >> 24) & 0xFF).to_byte())
    cfg.push(((mask >> 16) & 0xFF).to_byte())
    cfg.push(((mask >> 8) & 0xFF).to_byte())
    cfg.push((mask & 0xFF).to_byte())
    match flv_mux_tag(self.out, 8, 0L, Bytes::from_array(cfg)) {
      Ok(_) => ()
      Err(error) => return Err(error)
    }
  }
  Ok(())
}
