// Wave64 writing split from the complete facade on 2026-12-09.
// Based on FFmpeg n9.0.3 libavformat/w64.c and wavenc.c.
// Copyright (c) 2001, 2002 Fabrice Bellard, (c) 2009 Daniel Verkamp,
// and (c) 2012 Paul B Mahol.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
using @format_shared {
  wav_info_tag,
  w64_align8,
  w64_guid_data,
  w64_guid_fact,
  w64_guid_fmt,
  w64_guid_riff,
  w64_guid_wave,
  w64_summary_guid,
}

///|
pub fn w64_le64(out : Array[Byte], v : Int64) -> Unit {
  for i = 0; i < 8; i = i + 1 {
    out.push(((v >> (8 * i)) & 0xFFL).to_int().to_byte())
  }
}

///|
fn w64_le16(out : Array[Byte], v : Int32) -> Unit {
  out.push((v & 0xFF).to_byte())
  out.push(((v >> 8) & 0xFF).to_byte())
}

///|
fn w64_le32(out : Array[Byte], v : UInt32) -> Unit {
  for i = 0; i < 4; i = i + 1 {
    out.push(((v >> (8 * i)) & 0xFFU).to_byte())
  }
}

///|
/// Write Wave64 fmt, fact and data chunks, with eight-byte alignment.
pub fn w64_mux_fact_data(
  payload : Bytes,
  fmt : Array[Byte],
  frames : Int32,
  include_data_padding~ : Bool = true,
) -> Bytes {
  let fmt_size = w64_align8(24L + fmt.length().to_int64())
  let data_size = 24L + payload.length().to_int64()
  let data_span = w64_align8(data_size)
  let out = w64_guid_riff.to_array()
  w64_le64(out, 40L + fmt_size + 32L + data_span)
  out.append(w64_guid_wave.to_array())
  out.append(w64_guid_fmt.to_array())
  w64_le64(out, fmt_size)
  out.append(fmt)
  while out.length() % 8 != 0 {
    out.push(0)
  }
  out.append(w64_guid_fact.to_array())
  w64_le64(out, 32L)
  w64_le64(out, frames.to_int64())
  out.append(w64_guid_data.to_array())
  w64_le64(out, if include_data_padding { data_span } else { data_size })
  for byte in payload {
    out.push(byte)
  }
  while out.length() % 8 != 0 {
    out.push(0)
  }
  Bytes::from_array(out)
}

///|
/// PCM/float Wave64 writer: one `fmt ` chunk, an optional `fact` chunk for
/// non-PCM formats and one `data` chunk.
pub struct W64Muxer {
  sample_rate : Int32
  channels : Int32
  bits : Int32
  channel_mask : UInt32
  float_samples : Bool
  companding : String
  data : Array[Byte]
  tags : Array[(String, String)]
}

///|
pub fn w64_muxer_new(
  sample_rate : Int32,
  channels : Int32,
  bits : Int32,
  channel_mask~ : UInt32 = 0U,
  float~ : Bool = false,
  companding~ : String = "",
) -> Result[W64Muxer, String] {
  if sample_rate <= 0 || channels < 1 || channels > 64 {
    return Err("EINVAL: invalid Wave64 sample rate or channel count")
  }
  if float {
    guard (bits == 32 || bits == 64) && companding == "" else {
      return Err("EINVAL: IEEE float Wave64 requires 32 or 64 bits")
    }
  } else if companding != "" {
    guard bits == 8 && (companding == "alaw" || companding == "mulaw") else {
      return Err("EINVAL: Wave64 companding requires 8-bit A-law or mu-law")
    }
  } else if bits != 8 && bits != 16 && bits != 24 && bits != 32 {
    return Err("EINVAL: Wave64 integer PCM requires 8/16/24/32 bits")
  }
  let default_mask : UInt32 = match channels {
    1 => 0x4U
    2 => 0x3U
    3 => 0x7U
    4 => 0x33U
    5 => 0x37U
    6 => 0x3FU
    7 => 0x70FU
    8 => 0x63FU
    _ => 0U
  }
  Ok({
    sample_rate,
    channels,
    bits,
    channel_mask: if channel_mask != 0U { channel_mask } else { default_mask },
    float_samples: float,
    companding,
    data: [],
    tags: [],
  })
}

///|
/// Set the `summarylist` tags written by `finish` (RIFF INFO keys such as
/// `title`/`artist`; unknown keys are skipped).
pub fn W64Muxer::set_tags(
  self : W64Muxer,
  tags : Array[(String, String)],
) -> Unit {
  self.tags.clear()
  for pair in tags {
    self.tags.push(pair)
  }
}

///|
/// Append interleaved samples; 8-bit output is offset to unsigned and the
/// sample bits are packed little-endian (`WavMuxer::write_samples`).
pub fn W64Muxer::write_samples(
  self : W64Muxer,
  samples : ArrayView[Int32],
) -> Unit {
  if self.companding != "" {
    let payload = if self.companding == "alaw" {
      @audio_encode.pcm_alaw_encode(samples)
    } else {
      @audio_encode.pcm_mulaw_encode(samples)
    }
    for byte in payload {
      self.data.push(byte)
    }
    return
  }
  let bytes = self.bits / 8
  for sample in samples {
    let v = if self.bits == 8 {
      (sample + 128).reinterpret_as_uint()
    } else {
      sample.reinterpret_as_uint()
    }
    for i in 0..<bytes {
      self.data.push(((v >> (8 * i)) & 0xFFU).to_byte())
    }
  }
}

///|
/// Append already-packed little-endian sample bytes to the data chunk.
pub fn W64Muxer::write_raw_bytes(
  self : W64Muxer,
  payload : BytesView,
) -> Unit {
  for b in payload {
    self.data.push(b)
  }
}

///|
/// Append interleaved IEEE float64 samples to a 64-bit float Wave64 muxer.
pub fn W64Muxer::write_float64_samples(
  self : W64Muxer,
  samples : ArrayView[Double],
) -> Unit {
  for sample in samples {
    w64_le64(self.data, sample.reinterpret_as_uint64().reinterpret_as_int64())
  }
}

///|
pub fn W64Muxer::finish(self : W64Muxer) -> Bytes {
  let block_align = self.channels * (self.bits / 8)
  let byte_rate = self.sample_rate * block_align
  let base_tag = match self.companding {
    "alaw" => 6
    "mulaw" => 7
    _ => if self.float_samples { 3 } else { 1 }
  }
  let mono_or_stereo = (self.channel_mask == 0x3U && self.channels == 2) ||
    (self.channel_mask == 0x4U && self.channels == 1)
  let other_layout = self.channel_mask != 0U && !mono_or_stereo
  let extensible = self.channels > 2 ||
    other_layout ||
    (self.float_samples && self.bits == 64)
  let fmt_payload : Array[Byte] = []
  w64_le16(fmt_payload, if extensible { 0xFFFE } else { base_tag })
  w64_le16(fmt_payload, self.channels)
  w64_le32(fmt_payload, self.sample_rate.reinterpret_as_uint())
  w64_le32(fmt_payload, byte_rate.reinterpret_as_uint())
  w64_le16(fmt_payload, block_align)
  w64_le16(fmt_payload, self.bits)
  if extensible {
    w64_le16(fmt_payload, 22)
    w64_le16(fmt_payload, self.bits)
    w64_le32(fmt_payload, self.channel_mask)
    let guid : Array[Int32] = [
      base_tag, 0x00, 0x00, 0x00, 0x00, 0x00, 0x10, 0x00, 0x80, 0x00, 0x00,
      0xAA, 0x00, 0x38, 0x9B, 0x71,
    ]
    for b in guid {
      fmt_payload.push(b.to_byte())
    }
  } else if base_tag != 1 {
    // WAVEFORMATEX with cbSize = 0 for float and G.711.
    fmt_payload.push(b'\x00')
    fmt_payload.push(b'\x00')
  }
  let fmt_size = w64_align8(24L + fmt_payload.length().to_int64())
  let fact_size = if base_tag != 1 { 32L } else { 0L }
  let data_size = w64_align8(24L + self.data.length().to_int64())
  let summary = w64_summary_payload(self.tags)
  let summary_size = if summary.length() > 4 {
    w64_align8(24L + summary.length().to_int64())
  } else {
    0L
  }
  let total = 40L + fmt_size + fact_size + data_size + summary_size
  let out : Array[Byte] = []
  for b in w64_guid_riff {
    out.push(b)
  }
  w64_le64(out, total)
  for b in w64_guid_wave {
    out.push(b)
  }
  // fmt chunk
  for b in w64_guid_fmt {
    out.push(b)
  }
  w64_le64(out, fmt_size)
  for b in fmt_payload {
    out.push(b)
  }
  while out.length() % 8 != 0 {
    out.push(b'\x00')
  }
  // fact chunk (non-PCM only): sample frame count.
  if base_tag != 1 {
    for b in w64_guid_fact {
      out.push(b)
    }
    w64_le64(out, 32L)
    w64_le64(out, (self.data.length() / block_align).to_int64())
  }
  // data chunk
  for b in w64_guid_data {
    out.push(b)
  }
  w64_le64(out, data_size)
  for b in self.data {
    out.push(b)
  }
  while out.length() % 8 != 0 {
    out.push(b'\x00')
  }
  if summary_size > 0L {
    for b in w64_summary_guid() {
      out.push(b)
    }
    w64_le64(out, summary_size)
    for b in summary {
      out.push(b)
    }
    while out.length() % 8 != 0 {
      out.push(b'\x00')
    }
  }
  Bytes::from_array(out)
}

///|
fn w64_tags_utf16le(value : String) -> Array[Byte] {
  let out = @utf16.encode(value[:], bom=false, endianness=Little).to_array()
  // Terminating UTF-16 NUL.
  out.push(b'\x00')
  out.push(b'\x00')
  out
}

///|
/// Body of a `summarylist` block for `tags`: entry count, then fourcc,
/// UTF-16LE byte length (including the NUL) and the string.
fn w64_summary_payload(tags : Array[(String, String)]) -> Array[Byte] {
  let entries : Array[(String, Array[Byte])] = []
  for pair in tags {
    let key = wav_info_tag(pair.0)
    if key != "" && pair.1 != "" {
      entries.push((key, w64_tags_utf16le(pair.1)))
    }
  }
  let out : Array[Byte] = []
  let count = entries.length()
  out.push((count & 0xFF).to_byte())
  out.push(((count >> 8) & 0xFF).to_byte())
  out.push(((count >> 16) & 0xFF).to_byte())
  out.push(((count >> 24) & 0xFF).to_byte())
  for entry in entries {
    for c in entry.0 {
      out.push(c.to_int().to_byte())
    }
    let len = entry.1.length()
    out.push((len & 0xFF).to_byte())
    out.push(((len >> 8) & 0xFF).to_byte())
    out.push(((len >> 16) & 0xFF).to_byte())
    out.push(((len >> 24) & 0xFF).to_byte())
    for b in entry.1 {
      out.push(b)
    }
  }
  out
}
///|
/// Replace the Wave64 `summarylist` chunk with `tags` (RIFF INFO keys or
/// four-character INFO ids; unknown keys and empty values are skipped). All
/// other chunks are preserved byte-for-byte and the 64-bit file size is
/// updated; an empty tag list removes the summarylist chunk.
pub fn w64_add_tags(
  file : Bytes,
  tags : Array[(String, String)],
) -> Result[Bytes, String] {
  if file.length() < 40 ||
    file[0:16] != w64_guid_riff ||
    file[24:40] != w64_guid_wave {
    return Err("EINVAL: not a Wave64 file")
  }
  let summary_guid = w64_summary_guid()
  let chunks : Array[Bytes] = []
  let mut pos = 40
  while pos < file.length() {
    if pos + 24 > file.length() {
      return Err("EINVAL: truncated Wave64 chunk header")
    }
    let size = w64_u64_at(file, pos + 16)
    let remaining = (file.length() - pos).to_int64()
    if size < 24L || size > remaining {
      return Err("EINVAL: invalid Wave64 chunk size")
    }
    let span = w64_align8(size)
    if span > remaining {
      return Err("EINVAL: truncated Wave64 chunk")
    }
    let span_i = span.to_int()
    if file[pos:pos + 16] != summary_guid {
      chunks.push(file[pos:pos + span_i].to_owned())
    }
    pos += span_i
  }
  let payload = w64_summary_payload(tags)
  let summary_span = if payload.length() > 4 {
    w64_align8(24L + payload.length().to_int64())
  } else {
    0L
  }
  let mut total = 40L + summary_span
  for chunk in chunks {
    total += chunk.length().to_int64()
  }
  let out : Array[Byte] = []
  for b in file[0:16] {
    out.push(b)
  }
  w64_le64(out, total)
  for b in file[24:40] {
    out.push(b)
  }
  for chunk in chunks {
    for b in chunk {
      out.push(b)
    }
  }
  if summary_span > 0L {
    for b in summary_guid {
      out.push(b)
    }
    w64_le64(out, summary_span)
    for b in payload {
      out.push(b)
    }
    while out.length() % 8 != 0 {
      out.push(b'\x00')
    }
  }
  Ok(Bytes::from_array(out))
}

///|
fn w64_u64_at(file : Bytes, pos : Int) -> Int64 {
  let mut v = 0L
  for i in 0..<8 {
    v = v | (file[pos + i].to_int().to_int64() << (8 * i))
  }
  v
}
