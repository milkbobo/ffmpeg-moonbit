// AAC-specific MPEG-4 audio descriptors and sample entries moved from
// libavformat on 2026-12-09. Based on FFmpeg n9.0.3 libavformat/movenc.c.
// Copyright (c) 2003 Thomas Raivio, (c) 2004 Gildas Bazin, and
// (c) 2009 Baptiste Coudurier. LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
pub fn mp4_mux_rates() -> Array[Int32] {
  [
    96000, 88200, 64000, 48000, 44100, 32000, 24000, 22050, 16000, 12000, 11025,
    8000, 7350,
  ]
}

///|
fn mp4_mux_rate_index(rate : Int32) -> Int32 {
  let rates = mp4_mux_rates()
  for i in 0..<rates.length() {
    if rates[i] == rate {
      return i
    }
  }
  0
}

///|
fn mp4_asc(sample_rate : Int32, channels : Int32) -> Array[Byte] {
  let sr = mp4_mux_rate_index(sample_rate)
  [
    ((2 << 3) | (sr >> 1)).to_byte(),
    (((sr & 1) << 7) | (channels << 3)).to_byte(),
  ]
}

///|
fn mp4_esds(sample_rate : Int32, channels : Int32) -> Array[Byte] {
  let asc = mp4_asc(sample_rate, channels)
  let dcd_len = 15 + asc.length()
  let es_len = 8 + dcd_len
  let body : Array[Byte] = []
  mp4_u32(body, 0U) // version/flags
  body.push(b'\x03') // ES_Descriptor
  body.push(es_len.to_byte())
  mp4_u16(body, 1) // ES_ID
  body.push(b'\x00') // flags
  body.push(b'\x04') // DecoderConfigDescriptor
  body.push(dcd_len.to_byte())
  body.push(b'\x40') // MPEG-4 Audio
  body.push(b'\x15') // audio stream type
  body.push(b'\x00')
  body.push(b'\x00')
  body.push(b'\x00') // buffer size
  for _ in 0..<8 {
    body.push(b'\x00') // max/avg bitrate
  }
  body.push(b'\x05') // DecoderSpecificInfo
  body.push(asc.length().to_byte())
  body.append(asc)
  body.push(b'\x06')
  body.push(b'\x01')
  body.push(b'\x02') // SLConfigDescriptor
  mp4_box("esds", body)
}

///|
/// `AudioSampleEntry` with an `esds` child, shared by the plain and
/// fragmented AAC writers.
pub fn mp4_aac_entry(sample_rate : Int32, channels : Int32) -> Array[Byte] {
  let entry_body : Array[Byte] = []
  for _ in 0..<6 {
    entry_body.push(b'\x00')
  }
  mp4_u16(entry_body, 1) // data_reference_index
  mp4_u16(entry_body, 0) // version
  mp4_u16(entry_body, 0) // revision
  mp4_u32(entry_body, 0U) // vendor
  mp4_u16(entry_body, channels)
  mp4_u16(entry_body, 16) // sample size
  mp4_u16(entry_body, 0) // compression id
  mp4_u16(entry_body, 0) // packet size
  mp4_u32(entry_body, (sample_rate << 16).reinterpret_as_uint())
  entry_body.append(mp4_esds(sample_rate, channels))
  mp4_box("mp4a", entry_body)
}

///|
pub fn mp4_av_asc(rate : Int32, channels : Int32) -> Array[Byte] {
  let rates = mp4_mux_rates()
  let mut idx = 0
  for i in 0..<rates.length() {
    if rates[i] == rate {
      idx = i
    }
  }
  [
    ((2 << 3) | (idx >> 1)).to_byte(),
    (((idx & 1) << 7) | (channels << 3)).to_byte(),
  ]
}

///|
pub fn mp4_av_aac_entry(
  rate : Int32,
  channels : Int32,
  config? : Bytes,
) -> Array[Byte] {
  let asc = match config {
    Some(bytes) => bytes.to_array()
    None => mp4_av_asc(rate, channels)
  }
  let dcd_len = 15 + asc.length()
  let es_len = 8 + dcd_len
  let esds_body : Array[Byte] = []
  mp4_u32(esds_body, 0U)
  esds_body.push(b'\x03')
  esds_body.push(es_len.to_byte())
  mp4_u16(esds_body, 1)
  esds_body.push(b'\x00')
  esds_body.push(b'\x04')
  esds_body.push(dcd_len.to_byte())
  esds_body.push(b'\x40')
  esds_body.push(b'\x15')
  esds_body.push(b'\x00')
  esds_body.push(b'\x00')
  esds_body.push(b'\x00')
  for _ in 0..<8 {
    esds_body.push(b'\x00')
  }
  esds_body.push(b'\x05')
  esds_body.push(asc.length().to_byte())
  esds_body.append(asc)
  esds_body.push(b'\x06')
  esds_body.push(b'\x01')
  esds_body.push(b'\x02')
  let entry : Array[Byte] = []
  for _ in 0..<6 {
    entry.push(b'\x00')
  }
  mp4_u16(entry, 1)
  mp4_u16(entry, 0)
  mp4_u16(entry, 0)
  mp4_u32(entry, 0U)
  mp4_u16(entry, channels)
  mp4_u16(entry, 16)
  mp4_u16(entry, 0)
  mp4_u16(entry, 0)
  mp4_u32(entry, (rate << 16).reinterpret_as_uint())
  entry.append(mp4_box("esds", esds_body))
  mp4_box("mp4a", entry)
}
