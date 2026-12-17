// Ogg/Theora video demuxer ported from FFmpeg 9.0.3
// (libavformat/oggparsetheora.c).
//
// Copyright (C) 2005  Matthieu CASTET, Alex Beregszaszi
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in
// all copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
// SOFTWARE.
//
// Ported on 2026-12-16. Scope: one Theora logical stream with the three
// Xiph-packed headers and one video packet per frame; timestamps follow the
// Theora granule shift in `theora_gptopts`.

///|
/// One demuxed Theora frame packet.
pub(all) struct OggTheoraPacket {
  data : Bytes
  /// Frame number (theora_gptopts) or -1 when the page granule is unset.
  pts : Int64
  keyframe : Bool
  pos : Int64
}

///|
/// An opened Ogg/Theora stream.
pub(all) struct OggTheoraDemux {
  serial : Int32
  width : Int32
  height : Int32
  /// Frame-rate fraction from the identification header (FRN / FRD).
  fps_num : Int32
  fps_den : Int32
  /// Three Xiph-packed headers with 16-bit big-endian sizes, as
  /// oggparsetheora.c builds them.
  extradata : Bytes
  tags : Array[(String, String)]
  packets : Array[OggTheoraPacket]
  /// Last frame number plus one (0 when no timed frame was seen).
  total_frames : Int64
}

///|
/// MSB-first bit reader for the Theora identification header.
priv struct OggTheoraBits {
  data : Bytes
  mut bitpos : Int
}

///|
fn OggTheoraBits::new(data : Bytes) -> OggTheoraBits {
  { data, bitpos: 0 }
}

///|
fn OggTheoraBits::bits(self : OggTheoraBits, n : Int) -> Int {
  let mut value = 0
  for _ in 0..<n {
    let byte = self.bitpos >> 3
    let bit = 7 - (self.bitpos & 7)
    let b = if byte < self.data.length() {
      (self.data[byte].to_int() >> bit) & 1
    } else {
      0
    }
    value = (value << 1) | b
    self.bitpos += 1
  }
  value
}

///|
fn OggTheoraBits::bits32(self : OggTheoraBits) -> Int {
  let hi = self.bits(16)
  let lo = self.bits(16)
  let value = hi.to_int64() * 65536L + lo.to_int64()
  if value > 2147483647L {
    0
  } else {
    value.to_int()
  }
}

///|
fn ogg_theora_header_packet(packet : Bytes, kind : Int) -> Bool {
  if packet.length() < 7 || packet[0].to_int() != kind {
    return false
  }
  let magic : Bytes = b"theora"
  for i = 0; i < 6; i = i + 1 {
    if packet[1 + i] != magic[i] {
      return false
    }
  }
  true
}

///|
/// Parse the Theora identification header the way `oggparsetheora.c` does.
/// Returns (width, height, fps_num, fps_den, version, gpshift, gpmask).
fn ogg_theora_parse_ident(
  packet : Bytes,
) -> Result[(Int32, Int32, Int32, Int32, Int, Int, Int), String] {
  if packet.length() < 42 {
    return Err("ogg: truncated Theora identification header")
  }
  let b = OggTheoraBits::new(packet)
  ignore(b.bits(56)) // 0x80"theora"
  let version = b.bits(24)
  if version < 0x030100 {
    return Err("ogg: unsupported Theora version")
  }
  let mut width = b.bits(16) << 4
  let mut height = b.bits(16) << 4
  if version >= 0x030400 {
    ignore(b.bits(100))
  }
  if version >= 0x030200 {
    let picw = b.bits(24)
    let pich = b.bits(24)
    if picw <= width && picw > width - 16 && pich <= height &&
      pich > height - 16 {
      width = picw
      height = pich
    }
    ignore(b.bits(16))
  }
  let frn = b.bits32()
  let frd = b.bits32()
  let (fps_num, fps_den) = if frn > 0 && frd > 0 {
    (frn, frd)
  } else {
    (25, 1)
  }
  ignore(b.bits(24)) // sample aspect numerator
  ignore(b.bits(24)) // sample aspect denominator
  if version >= 0x030200 {
    ignore(b.bits(38))
  }
  if version >= 0x304000 {
    ignore(b.bits(2))
  }
  let gpshift = b.bits(5)
  let gpmask = (1 << gpshift) - 1
  Ok((width, height, fps_num, fps_den, version, gpshift, gpmask))
}

///|
/// In-memory Ogg/Theora demuxer. Parses Ogg pages, lacing and granules,
/// validates the three Theora headers, builds the Xiph-packed extradata and
/// emits one packet per video frame.
pub fn av_ogg_theora_open(data : Bytes) -> Result[OggTheoraDemux, String] {
  if data.length() < 27 || data[0:4].to_owned() != b"OggS" {
    return Err("ogg: missing Ogg capture pattern")
  }
  let mut pos = 0
  let mut serial = 0
  let mut have_stream = false
  let mut ident : Bytes? = None
  let mut comment : Bytes? = None
  let mut setup : Bytes? = None
  let mut pending : Array[Byte] = []
  let packets : Array[OggTheoraPacket] = []
  let mut tags : Array[(String, String)] = []
  let mut width = 0
  let mut height = 0
  let mut fps_num = 25
  let mut fps_den = 1
  let mut version = 0
  let mut gpshift = 0
  let mut gpmask = 0
  let mut total_frames = 0L
  while pos + 27 <= data.length() {
    if data[pos:pos + 4].to_owned() != b"OggS" {
      return Err("ogg: page lost sync")
    }
    if data[pos + 4].to_int() != 0 {
      return Err("ogg: unsupported version")
    }
    let header_type = data[pos + 5].to_int()
    let granule = ogg_u64(data[:], pos + 6)
    let page_serial = ogg_u32(data[:], pos + 14).reinterpret_as_int()
    let nseg = data[pos + 26].to_int()
    if pos + 27 + nseg > data.length() {
      return Err("ogg: truncated segment table")
    }
    let mut payload_len = 0
    for i in 0..<nseg {
      payload_len = payload_len + data[pos + 27 + i].to_int()
    }
    let page_end = pos + 27 + nseg + payload_len
    if page_end > data.length() {
      return Err("ogg: truncated page payload")
    }
    if !ogg_crc_ok(data, pos, page_end) {
      return Err("ogg: page CRC mismatch")
    }
    if !have_stream {
      serial = page_serial
      have_stream = true
    }
    if page_serial != serial {
      pos = page_end
      continue
    }
    if ((header_type & 1) != 0) != !pending.is_empty() {
      return Err("ogg: invalid Theora continuation flag")
    }
    let page_pos = pos.to_int64()
    let page_packets : Array[Bytes] = []
    let mut p = pos + 27 + nseg
    for i in 0..<nseg {
      let lace = data[pos + 27 + i].to_int()
      for j in 0..<lace {
        pending.push(data[p + j])
      }
      p = p + lace
      if lace < 255 {
        let packet = Bytes::from_array(pending)
        pending = []
        if ident is None {
          if !ogg_theora_header_packet(packet, 0x80) {
            return Err(
              "ogg: first packet is not a Theora identification header",
            )
          }
          match ogg_theora_parse_ident(packet) {
            Ok(v) => {
              let (w, h, fnum, fden, ver, gs, gm) = v
              width = w
              height = h
              fps_num = fnum
              fps_den = fden
              version = ver
              gpshift = gs
              gpmask = gm
            }
            Err(e) => return Err(e)
          }
          ident = Some(packet)
        } else if comment is None {
          if !ogg_theora_header_packet(packet, 0x81) {
            return Err("ogg: second packet is not a Theora comment header")
          }
          if packet.length() > 7 {
            match vorbis_comment_read(packet, 7, packet.length()) {
              Ok((t, _)) => tags = t
              Err(_) => ()
            }
          }
          comment = Some(packet)
        } else if setup is None {
          if !ogg_theora_header_packet(packet, 0x82) {
            return Err("ogg: third packet is not a Theora setup header")
          }
          setup = Some(packet)
        } else {
          page_packets.push(packet)
        }
      }
    }
    let count = page_packets.length()
    if count > 0 {
      if granule >= 0L {
        let mut iframe = granule >> gpshift
        let pframe = granule & gpmask.to_int64()
        if version < 0x030201 {
          iframe += 1L
        }
        // Theora granules count the frame after the last packet on the page
        // (oggenc.c writes pts + duration), so the last packet's frame number
        // is `gptopts - 1`, matching theora_gptopts plus the demuxer's
        // page-relative back count.
        let last_pts = iframe + pframe - 1L
        for j, packet in page_packets {
          let back = (count - 1 - j).to_int64()
          let pts = last_pts - back
          let keyframe = back == 0L && pframe == 0L
          packets.push({
            data: packet,
            pts,
            keyframe,
            pos: page_pos,
          })
        }
        if last_pts + 1L > total_frames {
          total_frames = last_pts + 1L
        }
      } else {
        for packet in page_packets {
          packets.push({
            data: packet,
            pts: -1L,
            keyframe: false,
            pos: page_pos,
          })
        }
      }
    }
    pos = page_end
  }
  if !pending.is_empty() {
    return Err("ogg: incomplete Theora packet")
  }
  let h0 = match ident {
    Some(v) => v
    None => return Err("ogg: no Theora identification header")
  }
  let h1 = match comment {
    Some(v) => v
    None => return Err("ogg: no Theora comment header")
  }
  let h2 = match setup {
    Some(v) => v
    None => return Err("ogg: no Theora setup header")
  }
  let extra : Array[Byte] = []
  for h in [h0, h1, h2] {
    let size = h.length()
    extra.push(((size >> 8) & 0xFF).to_byte())
    extra.push((size & 0xFF).to_byte())
    for b in h {
      extra.push(b)
    }
  }
  Ok({
    serial,
    width,
    height,
    fps_num,
    fps_den,
    extradata: Bytes::from_array(extra),
    tags,
    packets,
    total_frames,
  })
}
