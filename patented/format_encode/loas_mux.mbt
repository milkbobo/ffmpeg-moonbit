// Moved container framing from libavformat on 2026-12-09.
// FFmpeg n9.0.3 libavformat/latmenc.c, copyright (c) 2011 Kieran Kunhya.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
/// LOAS framing from FFmpeg 9.0.3 latmenc.c (LGPL-2.1-or-later).
pub struct LoasAacMuxer {
  priv asc : Bytes
  priv asc_bits : Int32
  priv config_interval : Int32
  priv mut until_config : Int32
  priv output : Array[Byte]
}

///|
/// Create a LOAS muxer for fixed AAC-LC with an explicit channel configuration.
pub fn LoasAacMuxer::new(
  asc : Bytes,
  config_interval~ : Int32 = 20,
) -> Result[LoasAacMuxer, String] {
  guard config_interval >= 1 && config_interval <= 65535 else {
    return Err("latm: config interval must be in 1..=65535")
  }
  let parsed = match @patented_shared.aac_parse_audio_specific_config(asc) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  guard parsed.config.chan_config != 0 else {
    return Err("latm: muxing requires an explicit channel configuration")
  }
  Ok({
    asc,
    asc_bits: parsed.bits_consumed,
    config_interval,
    until_config: 0,
    output: [],
  })
}

///|
/// Add a raw AAC access unit, without its ADTS header.
pub fn LoasAacMuxer::write_packet(
  self : LoasAacMuxer,
  payload : BytesView,
) -> Result[Unit, String] {
  self.write_framed(payload, packet => {
    guard self.output.length() <= 0x7fffffff - packet.length() else {
      return Err("latm: LOAS frame or stream exceeds its size limit")
    }
    for byte in packet {
      self.output.push(byte)
    }
    Ok(())
  })
}

///|
pub fn LoasAacMuxer::write_framed(
  self : LoasAacMuxer,
  payload : BytesView,
  emit : (Bytes) -> Result[Unit, String],
) -> Result[Unit, String] {
  let size = payload.length()
  guard size > 0 && size <= 0x1fff else {
    return Err("latm: invalid AAC packet size")
  }
  let bits = @shared.BitWriter::new()
  let config = self.until_config == 0
  bits.put_bit(if config { 0 } else { 1 })
  if config {
    bits.put_bit(0) // audioMuxVersion
    bits.put_bit(1) // allStreamsSameTimeFraming
    bits.put(0U, 6 + 4 + 3) // one subframe, program, and layer
    let asc = @shared.BitReader::new(self.asc)
    for _ in 0..<self.asc_bits {
      bits.put(asc.read1(), 1)
    }
    bits.put(0U, 3) // frameLengthType
    bits.put(255U, 8) // latmBufferFullness
    bits.put(0U, 2) // otherDataPresent, crcCheckPresent
  }
  for _ in 0..<(size / 255) {
    bits.put(255U, 8)
  }
  bits.put((size % 255).reinterpret_as_uint(), 8)
  // Like FFmpeg, clear the byte-aligned flag on a leading AAC data-stream
  // element when moving it from a byte-aligned access unit into LATM.
  let first = payload[0].to_int()
  bits.put(
    (if (first & 0xe1) == 0x81 { first & 0xfe } else { first }).reinterpret_as_uint(),
    8,
  )
  for i in 1..<size {
    bits.put(payload[i].to_int().reinterpret_as_uint(), 8)
  }
  let frame = bits.finish()
  let len = frame.length()
  guard len <= 0x1fff else {
    return Err("latm: LOAS frame or stream exceeds its size limit")
  }
  let header = Bytes::from_array([
    0x56,
    (0xe0 | (len >> 8)).to_byte(),
    len.to_byte(),
  ])
  if emit(header + frame) is Err(error) {
    return Err(error)
  }
  self.until_config = if config {
    self.config_interval - 1
  } else {
    self.until_config - 1
  }
  Ok(())
}

///|
pub fn LoasAacMuxer::finish(self : LoasAacMuxer) -> Bytes {
  Bytes::from_array(self.output)
}

///|
/// Remux continuous AAC-LC ADTS frames to LOAS without re-encoding.
pub fn av_loas_from_adts(data : Bytes) -> Result[Bytes, String] {
  let mut pos = id3_skip(data)
  let mut config = None
  let mut mux = None
  while pos < data.length() {
    let header_size = @patented_shared.av_aac_adts_header_size
    guard data.length() - pos >= header_size else {
      return Err("latm: truncated ADTS header")
    }
    let header = match
      @patented_shared.ff_adts_header_parse_buf(
        data[pos:pos + header_size].to_owned(),
      ) {
      Ok(value) => value
      Err(error) => return Err(error)
    }
    let skip = header_size + (if header.crc_absent == 0 { 2 } else { 0 })
    guard header.object_type == 2 &&
      header.chan_config != 0 &&
      header.num_aac_frames == 1 else {
      return Err(
        "latm: expected one AAC-LC block with an explicit ADTS channel configuration",
      )
    }
    guard header.frame_length > skip &&
      header.frame_length <= data.length() - pos else {
      return Err("latm: missing or truncated ADTS payload")
    }
    let key = (header.sampling_index, header.chan_config)
    if mux is None {
      let (rate, ch) = key
      let asc = Bytes::from_array([
        (0x10 | (rate >> 1)).to_byte(),
        (((rate & 1) << 7) | (ch << 3)).to_byte(),
      ])
      match LoasAacMuxer::new(asc) {
        Ok(value) => mux = Some(value)
        Err(error) => return Err(error)
      }
      config = Some(key)
    }
    guard config == Some(key) else {
      return Err("latm: changing ADTS configuration")
    }
    let end = pos + header.frame_length
    match mux.unwrap().write_packet(data[pos + skip:end]) {
      Ok(_) => ()
      Err(error) => return Err(error)
    }
    pos = end
  }
  match mux {
    Some(value) => Ok(value.finish())
    None => Err("latm: missing ADTS frames")
  }
}
