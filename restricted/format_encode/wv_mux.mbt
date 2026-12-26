// WavPack container writer and APE tag writer, moved from libavformat
// (wv_mux.mbt) on 2026-12-09. The WavPack encoder comes from
// restricted/audio_encode.
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY.

///|
/// MoonBit port of the FFmpeg 9.0.3 WavPack muxer (`libavformat/wvenc.c`)
/// and APEv2 tag writer (`libavformat/apetag.c`).
/// Copyright (c) 2007 Benjamin Zores <ben@geexbox.org>
/// Copyright (c) 2013 Konstantin Shishkov <kostya.shishkov@gmail.com>
/// Copyright (c) 2012 Paul B Mahol
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
fn wv_push_le32(out : Array[Byte], v : UInt32) -> Unit {
  out.push((v & 0xFFU).to_byte())
  out.push(((v >> 8) & 0xFFU).to_byte())
  out.push(((v >> 16) & 0xFFU).to_byte())
  out.push(((v >> 24) & 0xFFU).to_byte())
}

///|
fn wv_push_ascii(out : Array[Byte], s : String) -> Unit {
  for i in 0..<s.length() {
    out.push((s[i].to_int() & 0xFF).to_byte())
  }
}

///|
fn wv_push_utf8(out : Array[Byte], s : String) -> Unit {
  for ch in s {
    let cp = ch.to_int()
    if cp < 0x80 {
      out.push(cp.to_byte())
    } else if cp < 0x800 {
      out.push((0xC0 | (cp >> 6)).to_byte())
      out.push((0x80 | (cp & 0x3F)).to_byte())
    } else if cp < 0x10000 {
      out.push((0xE0 | (cp >> 12)).to_byte())
      out.push((0x80 | ((cp >> 6) & 0x3F)).to_byte())
      out.push((0x80 | (cp & 0x3F)).to_byte())
    } else {
      out.push((0xF0 | (cp >> 18)).to_byte())
      out.push((0x80 | ((cp >> 12) & 0x3F)).to_byte())
      out.push((0x80 | ((cp >> 6) & 0x3F)).to_byte())
      out.push((0x80 | (cp & 0x3F)).to_byte())
    }
  }
}

///|
fn ape_key_is_ascii(key : String) -> Bool {
  if key.length() == 0 {
    return false
  }
  for i in 0..<key.length() {
    let c = key[i].to_int()
    if c < 0x20 || c > 0x7E {
      return false
    }
  }
  true
}

///|
/// Append an APEv2 tag block (`ff_ape_write_tag` in `apetag.c`).
pub fn av_ape_write_tag(
  out : Array[Byte],
  tags : Array[(String, String)],
) -> Unit {
  let body : Array[Byte] = []
  let mut count = 0U
  for entry in tags {
    let (key, value) = entry
    if !ape_key_is_ascii(key) {
      continue
    }
    let val_bytes : Array[Byte] = []
    wv_push_utf8(val_bytes, value)
    wv_push_le32(body, val_bytes.length().reinterpret_as_uint())
    wv_push_le32(body, 0U)
    wv_push_ascii(body, key)
    body.push(b'\x00')
    for b in val_bytes {
      body.push(b)
    }
    count = count + 1U
  }
  if count == 0U {
    return
  }
  let footer_bytes = 32U
  let size = body.length().reinterpret_as_uint() + footer_bytes
  let flag_has_header = 1U << 31
  let flag_is_header = 1U << 29

  // Header (32 bytes)
  wv_push_ascii(out, "APETAGEX")
  wv_push_le32(out, 2000U)
  wv_push_le32(out, size)
  wv_push_le32(out, count)
  wv_push_le32(out, flag_has_header | flag_is_header)
  for _ in 0..<8 {
    out.push(b'\x00')
  }

  for b in body {
    out.push(b)
  }

  // Footer (32 bytes)
  wv_push_ascii(out, "APETAGEX")
  wv_push_le32(out, 2000U)
  wv_push_le32(out, size)
  wv_push_le32(out, count)
  wv_push_le32(out, flag_has_header)
  for _ in 0..<8 {
    out.push(b'\x00')
  }
}

///|
/// Streaming WavPack container muxer (`wvenc.c`).
pub struct WvMuxer {
  buf : Array[Byte]
  tags : Array[(String, String)]
  mut total_samples : Int64
}

///|
/// Create a new WavPack muxer.
pub fn WvMuxer::new(tags~ : Array[(String, String)] = []) -> WvMuxer {
  let copy : Array[(String, String)] = []
  for kv in tags {
    copy.push(kv)
  }
  { buf: [], tags: copy, total_samples: 0L, }
}

///|
/// Append one metadata tag to be written as an APEv2 trailer.
pub fn WvMuxer::add_tag(self : WvMuxer, key : String, value : String) -> Unit {
  self.tags.push((key, value))
}

///|
/// Write one WavPack packet (`wv_write_packet` in `wvenc.c`).
pub fn WvMuxer::write_packet(
  self : WvMuxer,
  packet : Bytes,
) -> Result[Unit, String] {
  if packet.length() < WV_HEADER_SIZE {
    return Err("wv: packet shorter than header")
  }
  let hdr = match av_wv_parse_header(packet) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  self.total_samples = self.total_samples + hdr.samples.to_int64()
  for b in packet {
    self.buf.push(b)
  }
  Ok(())
}

///|
/// Finalize the stream: patch `total_samples` in the first block header and
/// append an APEv2 tag when metadata is present (`wv_write_trailer`).
pub fn WvMuxer::finish(self : WvMuxer) -> Bytes {
  if self.buf.length() >= WV_HEADER_SIZE &&
    self.total_samples > 0L &&
    self.total_samples < 0xFFFFFFFFL {
    let total = self.total_samples.to_int().reinterpret_as_uint()
    self.buf[12] = (total & 0xFFU).to_byte()
    self.buf[13] = ((total >> 8) & 0xFFU).to_byte()
    self.buf[14] = ((total >> 16) & 0xFFU).to_byte()
    self.buf[15] = ((total >> 24) & 0xFFU).to_byte()
  }
  av_ape_write_tag(self.buf, self.tags)
  Bytes::from_array(self.buf)
}

///|
/// Mux pre-encoded WavPack packets and optional APEv2 metadata into a `.wv`
/// file.
pub fn av_wv_mux(
  packets : Array[Bytes],
  tags~ : Array[(String, String)] = [],
) -> Result[Bytes, String] {
  let mux = WvMuxer::new(tags~)
  for pkt in packets {
    match mux.write_packet(pkt) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  Ok(mux.finish())
}

