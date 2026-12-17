// In-memory Ogg/Theora writer, ported from FFmpeg 9.0.3
// (libavformat/oggenc.c, Theora path of the Ogg muxer).
//
// Copyright (c) 2007 Baptiste Coudurier <baptiste dot coudurier at free dot fr>
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY.
//
// Ported on 2026-12-16. Scope: one Theora logical stream. Identification,
// comment (rebuilt from `tags`, like oggenc.c) and setup become the three
// Theora header packets; data packets carry the Theora granule
// ((last keyframe point << kfgshift) | frames since keyframe), and pages
// flush on keyframes, timestamp gaps and the preferred one-second page
// duration. Page writing is shared from `ogg_write.mbt`.

///|
pub struct OggTheoraMuxer {
  serial : Int32
  ident : Bytes
  comment : Bytes
  setup : Bytes
  kfgshift : Int
  vrev : Int
  fps_num : Int
  fps_den : Int
  /// `(data, pts, duration, keyframe)` in the stream timebase (frames).
  packets : Array[(Bytes, Int64, Int64, Bool)]
}

///|
fn ogg_theora_mux_rb16(data : Bytes, pos : Int) -> Int {
  (data[pos].to_int() << 8) | data[pos + 1].to_int()
}

///|
fn ogg_theora_mux_rb32(data : Bytes, pos : Int) -> Int {
  (data[pos].to_int() << 24) |
  (data[pos + 1].to_int() << 16) |
  (data[pos + 2].to_int() << 8) |
  data[pos + 3].to_int()
}

///|
/// Port of `avpriv_split_xiph_headers` for Theora (first header 42):
/// accepts both the 16-bit big-endian length layout produced by the Ogg
/// demuxer and the Xiph lacing used by Matroska/AVI extradata.
fn ogg_theora_mux_split_headers(
  data : Bytes,
) -> Result[(Bytes, Bytes, Bytes), String] {
  let size = data.length()
  let starts : Array[Int] = []
  let lens : Array[Int] = []
  if size >= 6 && ogg_theora_mux_rb16(data, 0) == 42 {
    let mut off = 0
    for _ in 0..<3 {
      if off + 2 > size {
        return Err("EINVAL: truncated Theora extradata")
      }
      let len = ogg_theora_mux_rb16(data, off)
      off += 2
      if len < 0 || off + len > size {
        return Err("EINVAL: truncated Theora extradata")
      }
      starts.push(off)
      lens.push(len)
      off += len
    }
  } else if size >= 3 && data[0].to_int() == 2 {
    let mut off = 1
    for _ in 0..<2 {
      let mut len = 0
      while off < size && data[off].to_int() == 0xff {
        len += 255
        off += 1
      }
      if off >= size {
        return Err("EINVAL: truncated Theora extradata")
      }
      len += data[off].to_int()
      off += 1
      lens.push(len)
    }
    if off + lens[0] + lens[1] > size {
      return Err("EINVAL: truncated Theora extradata")
    }
    starts.push(off)
    starts.push(off + lens[0])
    starts.push(off + lens[0] + lens[1])
    lens.push(size - off - lens[0] - lens[1])
  } else {
    return Err("EINVAL: corrupt Theora extradata")
  }
  Ok((
    data[starts[0]:starts[0] + lens[0]].to_owned(),
    data[starts[1]:starts[1] + lens[1]].to_owned(),
    data[starts[2]:starts[2] + lens[2]].to_owned(),
  ))
}

///|
/// Build a Theora muxer from Xiph-packed extradata (BE16 sizes from the Ogg
/// demuxer or lacing from Matroska/AVI). The comment header is rebuilt from
/// `tags` like `oggenc.c`, with a fresh vendor string.
pub fn ogg_theora_muxer_new(
  extradata : Bytes,
  serial~ : Int32 = 0x54484546,
  tags~ : Array[(String, String)] = [],
) -> Result[OggTheoraMuxer, String] {
  let (ident, _comment, setup) = match
    ogg_theora_mux_split_headers(extradata) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  if ident.length() < 42 || ident[0].to_int() != 0x80 ||
    ident[1:7].to_owned() != b"theora" {
    return Err("EINVAL: not a Theora identification header")
  }
  if setup.length() < 7 || setup[0].to_int() != 0x82 ||
    setup[1:7].to_owned() != b"theora" {
    return Err("EINVAL: not a Theora setup header")
  }
  // The identification header stores FRN then FRD (matches the demuxer's
  // `fps_num` / `fps_den`).
  let fps_num = ogg_theora_mux_rb32(ident, 22)
  let fps_den = ogg_theora_mux_rb32(ident, 26)
  if fps_num <= 0 || fps_den <= 0 {
    return Err("EINVAL: invalid Theora frame rate")
  }
  // KFGSHIFT: width of the low granule section (frames since keyframe).
  let kfgshift = ((ident[40].to_int() & 3) << 3) |
    (ident[41].to_int() >> 5)
  let vrev = ident[9].to_int()
  let comment_bytes : Array[Byte] = []
  comment_bytes.push(b'\x81')
  for b in b"theora" {
    comment_bytes.push(b)
  }
  for b in vorbis_comment_body("moonbit", tags) {
    comment_bytes.push(b)
  }
  Ok({
    serial,
    ident,
    comment: Bytes::from_array(comment_bytes),
    setup,
    kfgshift,
    vrev,
    fps_num,
    fps_den,
    packets: [],
  })
}

///|
/// Append one video packet; `pts` is in stream frames and `duration` defaults
/// to one frame. A keyframe must be marked with `keyframe=true` so the
/// Theora granule and page flushing stay correct.
pub fn OggTheoraMuxer::write_packet(
  self : OggTheoraMuxer,
  packet : Bytes,
  pts : Int64,
  keyframe : Bool,
  duration~ : Int64 = 1L,
) -> Unit {
  self.packets.push((packet, pts, duration, keyframe))
}

///|
/// Emit one data page carrying complete packets whose granule is the last
/// packet's granule. The caller keeps the lacing count within 255.
fn ogg_theora_mux_emit_page(
  out : Array[Byte],
  serial : Int32,
  seq : Int32,
  packets : Array[(Bytes, Int64)],
  eos : Bool,
) -> Int32 {
  let granule = packets[packets.length() - 1].1
  let lacing : Array[Int32] = []
  for item in packets {
    let mut rem = item.0.length()
    while rem >= 255 {
      lacing.push(255)
      rem -= 255
    }
    lacing.push(rem)
  }
  let flags : Int32 = if eos { 4 } else { 0 }
  let page = ogg_write_page_header(serial, seq, flags, granule, lacing)
  for item in packets {
    for b in item.0 {
      page.push(b)
    }
  }
  ogg_write_finish_page(out, page)
  seq + 1
}

///|
/// Serialize the stream: identification on a BOS page, comment and setup on
/// one page (as `oggenc.c` does), then data pages with Theora granules and
/// EOS on the final page.
pub fn OggTheoraMuxer::finish(self : OggTheoraMuxer) -> Bytes {
  let out : Array[Byte] = []
  let mut seq = 0
  ogg_write_page(out, self.serial, seq, 2, 0L, self.ident)
  seq = seq + 1
  let headers : Array[Bytes] = [self.comment, self.setup]
  let mut header_segments = 0
  let mut header_size = 0
  for packet in headers {
    header_segments += packet.length() / 255 + 1
    header_size += packet.length()
  }
  if header_segments <= 255 && header_size <= 65025 {
    ogg_write_page_multi(out, self.serial, seq, 0, 0L, headers)
    seq = seq + 1
  } else {
    seq = ogg_write_packet_pages(
      out,
      self.serial,
      seq,
      0L,
      self.comment,
      false,
    )
    seq = ogg_write_packet_pages(out, self.serial, seq, 0L, self.setup, false)
  }
  let mask = if self.kfgshift > 0 {
    (1L << self.kfgshift) - 1L
  } else {
    0L
  }
  let limit = 1L << self.kfgshift
  let mut last_kf_pts = 0L
  let mut last_granule = 0L
  let mut page_packets : Array[(Bytes, Int64)] = []
  let mut page_segments = 0
  let mut page_size = 0
  let mut page_start_pts = 0L
  let count = self.packets.length()
  for index in 0..<count {
    let (data, pts, duration, keyframe) = self.packets[index]
    let is_last = index + 1 == count
    // oggenc.c adds the packet duration for version >= 3.2.1 (`vrev >= 1`).
    let pts_eff = if self.vrev < 1 { pts } else { pts + duration }
    if keyframe {
      last_kf_pts = pts_eff
    }
    let mut pframe_count = pts_eff - last_kf_pts
    if pframe_count >= limit {
      last_kf_pts += pframe_count
      pframe_count = 0
    }
    let granule = (last_kf_pts << self.kfgshift) | pframe_count
    let frame_ts = if self.kfgshift > 0 {
      (granule >> self.kfgshift) + (granule & mask)
    } else {
      granule
    }
    let prev_ts = if self.kfgshift > 0 {
      (last_granule >> self.kfgshift) + (last_granule & mask)
    } else {
      last_granule
    }
    let key_granule = self.kfgshift > 0 && (granule & mask) == 0L
    let flush = frame_ts > prev_ts + 1L || key_granule
    // Flush the pending page on keyframes and variable-frame-rate gaps.
    if flush && page_packets.length() > 0 {
      seq = ogg_theora_mux_emit_page(out, self.serial, seq, page_packets, false)
      page_packets = []
      page_segments = 0
      page_size = 0
    }
    let packet_segments = data.length() / 255 + 1
    // Avoid a continued page when the packet would overflow it.
    if page_packets.length() > 0 &&
      (65025 - page_size < data.length() ||
       255 - page_segments < packet_segments) {
      seq = ogg_theora_mux_emit_page(out, self.serial, seq, page_packets, false)
      page_packets = []
      page_segments = 0
      page_size = 0
    }
    if page_packets.length() == 0 && packet_segments > 255 {
      // A single packet that does not fit on one page gets its own pages.
      seq = ogg_write_packet_pages(out, self.serial, seq, granule, data, is_last)
    } else {
      if page_packets.length() == 0 {
        page_start_pts = pts
      }
      page_packets.push((data, granule))
      page_segments += packet_segments
      page_size += data.length()
    }
    if flush && page_packets.length() > 0 {
      seq = ogg_theora_mux_emit_page(
        out,
        self.serial,
        seq,
        page_packets,
        is_last,
      )
      page_packets = []
      page_segments = 0
      page_size = 0
    } else if page_packets.length() > 0 {
      // Preferred one-second page duration (`page_duration` default).
      let start = page_start_pts * self.fps_den.to_int64() * 1000000L /
        self.fps_num.to_int64()
      let next = frame_ts * self.fps_den.to_int64() * 1000000L /
        self.fps_num.to_int64()
      if next - start >= 1000000L {
        seq = ogg_theora_mux_emit_page(
          out,
          self.serial,
          seq,
          page_packets,
          is_last,
        )
        page_packets = []
        page_segments = 0
        page_size = 0
      }
    }
    last_granule = granule
  }
  if page_packets.length() > 0 {
    seq = ogg_theora_mux_emit_page(out, self.serial, seq, page_packets, true)
  }
  Bytes::from_array(out)
}
