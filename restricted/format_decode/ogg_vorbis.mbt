// Moved to the restricted format_decode package on 2026-12-08.
///|
/// In-memory Ogg/Vorbis demuxer.  Parses Ogg pages, lacing values and granule
/// positions, validates the three Vorbis headers and emits the audio packets
/// in order.  As in FFmpeg's `oggparsevorbis.c` and `vorbis_parser.c`, each
/// packet carries a presentation timestamp `pts` and a `duration`: durations
/// come from the packet mode's block sizes (the mode table is read backwards
/// from the setup header), and packets sharing a page are timed by walking
/// back from the page granule.  `granule` keeps the raw page granule.  The
/// decoder's first-frame skip is applied by `VorbisDecoder::decode_stream`.
/// Copyright (C) 2005 Michael Ahlberg, Måns Rullgård
/// 
/// The oggparsevorbis.c demuxer code is MIT licensed:
/// 
/// Permission is hereby granted, free of charge, to any person obtaining a
/// copy of this software and associated documentation files (the "Software"),
/// to deal in the Software without restriction, including without limitation
/// the rights to use, copy, modify, merge, publish, distribute, sublicense,
/// and/or sell copies of the Software, and to permit persons to whom the
/// Software is furnished to do so, subject to the following conditions:
/// 
/// The above copyright notice and this permission notice shall be included in
/// all copies or substantial portions of the Software.
/// 
/// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
/// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
/// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL
/// THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
/// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING
/// FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER
/// DEALINGS IN THE SOFTWARE.
/// Copyright (c) 2012 Justin Ruggles
///
/// The rest of the FFmpeg code is LGPL-2.1-or-later; the MIT-licensed part
/// above keeps its own terms.
///
/// Scope: a single Vorbis logical stream (the common `.ogg` audio case).
/// Chained/multiplexed streams and other codecs are rejected.

///|
pub(all) struct OggVorbisPacket {
  data : Bytes
  /// Granule position of the page the packet ends on (-1 when unset).
  granule : Int64
  /// Byte offset of the page start.
  pos : Int64
  /// Presentation timestamp in PCM samples (start of the packet); -1 when
  /// the page granule cannot anchor the packet (FFmpeg `AV_NOPTS_VALUE`).
  pts : Int64
  /// PCM samples this packet contributes, capped by the EOS granule on the
  /// last packet of the final page.
  duration : Int32
  /// Samples to discard from the end of the packet's decoded block
  /// (FFmpeg `end_trimming`), non-zero only on the final packet of an EOS
  /// page whose granule ends before the decoded block does.
  end_trim : Int32
}

///|
pub(all) struct OggVorbisDemux {
  serial : Int32
  channels : Int32
  sample_rate : Int32
  id_header : Bytes
  comment_header : Bytes
  setup_header : Bytes
  /// User comments of the comment header (generic keys).
  tags : Array[(String, String)]
  packets : Array[OggVorbisPacket]
  /// Last granule of the stream (total PCM samples).
  total_samples : Int64
}

///|
fn ogg_vorbis_u32(data : BytesView, off : Int32) -> UInt32 {
  data[off].to_uint() |
  (data[off + 1].to_uint() << 8) |
  (data[off + 2].to_uint() << 16) |
  (data[off + 3].to_uint() << 24)
}

///|
fn ogg_vorbis_u64(data : BytesView, off : Int32) -> Int64 {
  let lo = ogg_vorbis_u32(data, off).to_int64()
  let hi = ogg_vorbis_u32(data, off + 4).to_int64()
  (hi << 32) | (lo & 0xFFFFFFFFL)
}

///|
fn ogg_vorbis_crc_ok(data : Bytes, start : Int32, end : Int32) -> Bool {
  if end - start < 27 {
    return false
  }
  let mut crc = 0U
  for i in start..<end {
    let rel = i - start
    let b = if rel >= 22 && rel < 26 { 0 } else { data[i].to_int() }
    crc = crc ^ (b.reinterpret_as_uint() << 24)
    for _ in 0..<8 {
      crc = if (crc & 0x80000000U) != 0 {
        (crc << 1) ^ 0x04C11DB7U
      } else {
        crc << 1
      }
    }
  }
  crc == ogg_vorbis_u32(data[:], start + 22)
}

///|
fn ogg_vorbis_header_packet(packet : Bytes, kind : Int32) -> Bool {
  if packet.length() < 7 || packet[0].to_int() != kind {
    return false
  }
  let signature : Bytes = b"vorbis"
  for i = 0; i < 6; i = i + 1 {
    if packet[1 + i] != signature[i] {
      return false
    }
  }
  true
}

///|
/// Vorbis frame parser state, matching FFmpeg's `AVVorbisParseContext`:
/// the block sizes from the id header plus the mode table recovered from the
/// setup header.
priv struct OggVorbisParser {
  blocksize0 : Int32
  blocksize1 : Int32
  mode_count : Int32
  mode_mask : Int32
  prev_mask : Int32
  mode_blocksize : Array[Int32]
  mut previous_blocksize : Int32
}

///|
/// MSB-first bit reader over the byte-reversed setup header (`get_bits` in
/// FFmpeg reading backwards from the end of the packet).
priv struct OggVorbisRevBits {
  rev : Bytes
  mut pos : Int32
}

///|
fn OggVorbisRevBits::new(rev : Bytes) -> OggVorbisRevBits {
  { rev, pos: 0 }
}

///|
fn OggVorbisRevBits::left(self : OggVorbisRevBits) -> Int32 {
  self.rev.length() * 8 - self.pos
}

///|
fn OggVorbisRevBits::bit(self : OggVorbisRevBits) -> Int32 {
  let index = self.pos / 8
  let value = if index >= 0 && index < self.rev.length() {
    (self.rev[index].to_int() >> (7 - self.pos % 8)) & 1
  } else {
    0
  }
  self.pos = self.pos + 1
  value
}

///|
fn OggVorbisRevBits::bits(self : OggVorbisRevBits, count : Int32) -> Int32 {
  let mut value = 0
  for _ in 0..<count {
    value = (value << 1) | self.bit()
  }
  value
}

///|
fn OggVorbisRevBits::skip(self : OggVorbisRevBits, count : Int32) -> Unit {
  self.pos = self.pos + count
}

///|
/// FFmpeg's `av_log2`: floor(log2(v)), and 0 for v <= 0.
fn ogg_vorbis_log2(v : Int32) -> Int32 {
  let mut value = v
  let mut result = 0
  while value > 1 {
    value = value >> 1
    result = result + 1
  }
  result
}

///|
/// Build the packet duration parser from the id and setup headers
/// (FFmpeg `ff_vorbis_parse_init`).  Returns `None` when the headers do not
/// yield a mode table; the demuxer then keeps the raw page-granule timestamps.
fn ogg_vorbis_parser_new(
  id : Bytes,
  setup : Bytes,
) -> OggVorbisParser? {
  if id.length() < 30 || setup.length() < 7 {
    return None
  }
  if id[0].to_int() != 1 || setup[0].to_int() != 5 {
    return None
  }
  if (id[29].to_int() & 1) == 0 {
    return None
  }
  let blocksize0 = 1 << (id[28].to_int() & 0xF)
  let blocksize1 = 1 << (id[28].to_int() >> 4)
  // Reverse the setup header so the mode table at its end can be read
  // backwards, like FFmpeg's `parse_setup_header`.
  let reversed : Array[Byte] = Array::make(setup.length(), b'\x00')
  for i in 0..<setup.length() {
    reversed[setup.length() - 1 - i] = setup[i]
  }
  let rev = Bytes::from_array(reversed)
  let gb = OggVorbisRevBits::new(rev)
  // Find the framing bit within the first 97 bits of the reversed header.
  let mut framing = -1
  while gb.left() > 97 {
    if gb.bit() != 0 {
      framing = gb.pos
      break
    }
  }
  if framing < 0 {
    return None
  }
  // Search backwards for plausible mode counts: each mode ends with the
  // 6-bit mode count check, and starts with blockflag/window/transform/
  // mapping (40 bits) followed by the framing bit.
  let mut mode_count = 0
  let mut got_mode_header = false
  let mut last_mode_count = 0
  while gb.left() >= 97 {
    if gb.bits(8) > 63 {
      break
    }
    if gb.bits(16) != 0 {
      break
    }
    if gb.bits(16) != 0 {
      break
    }
    gb.skip(1)
    mode_count = mode_count + 1
    if mode_count > 64 {
      break
    }
    let saved = gb.pos
    let peek = gb.bits(6)
    gb.pos = saved
    if peek + 1 == mode_count {
      got_mode_header = true
      last_mode_count = mode_count
    }
  }
  if !got_mode_header || last_mode_count > 63 {
    return None
  }
  let mode_mask = ((1 << (ogg_vorbis_log2(last_mode_count - 1) + 1)) - 1) << 1
  let prev_mask = (mode_mask | 1) + 1
  gb.pos = framing
  let mode_blocksize = Array::make(last_mode_count, 0)
  for i = last_mode_count - 1; i >= 0; i = i - 1 {
    gb.skip(40)
    mode_blocksize[i] = gb.bit()
  }
  Some({
    blocksize0,
    blocksize1,
    mode_count: last_mode_count,
    mode_mask,
    prev_mask,
    mode_blocksize,
    previous_blocksize: if mode_blocksize[0] != 0 {
      blocksize1
    } else {
      blocksize0
    },
  })
}

///|
/// Fresh parser with the window state reset (FFmpeg `av_vorbis_parse_reset`).
fn OggVorbisParser::reset(self : OggVorbisParser) -> OggVorbisParser {
  {
    blocksize0: self.blocksize0,
    blocksize1: self.blocksize1,
    mode_count: self.mode_count,
    mode_mask: self.mode_mask,
    prev_mask: self.prev_mask,
    mode_blocksize: self.mode_blocksize,
    previous_blocksize: self.blocksize0,
  }
}

///|
/// Samples produced by one audio packet (FFmpeg `av_vorbis_parse_frame_flags`):
/// `(previous_blocksize + current_blocksize) >> 2`, using the long-block
/// previous-window flag when the mode is a long block.  Header packets and
/// invalid modes contribute 0 and leave the window state unchanged.
fn OggVorbisParser::frame_duration(
  self : OggVorbisParser,
  packet : Bytes,
) -> Int32 {
  if packet.length() == 0 {
    return 0
  }
  let first = packet[0].to_int()
  if (first & 1) != 0 {
    return 0
  }
  let mode = if self.mode_count == 1 {
    0
  } else {
    (first & self.mode_mask) >> 1
  }
  if mode < 0 || mode >= self.mode_count {
    return 0
  }
  let blockflag = self.mode_blocksize[mode]
  let current = if blockflag != 0 { self.blocksize1 } else { self.blocksize0 }
  let previous = if blockflag != 0 {
    if (first & self.prev_mask) != 0 {
      self.blocksize1
    } else {
      self.blocksize0
    }
  } else {
    self.previous_blocksize
  }
  self.previous_blocksize = current
  (previous + current) >> 2
}

///|
/// Time and append the audio packets completed on one Ogg page, returning
/// the stream position at the page end.  Matches FFmpeg `vorbis_packet`:
/// a non-EOS page with a granule walks back over the packet durations of
/// the page to place each packet start (`granule - suffix`), while an EOS
/// page continues from the previous page's granule and shortens the final
/// packet to end at the closing granule.
fn ogg_vorbis_append_page(
  packets : Array[OggVorbisPacket],
  page_packets : Array[Bytes],
  parser : OggVorbisParser,
  granule : Int64,
  page_pos : Int64,
  eos : Bool,
  cumulative : Int64,
) -> Int64 {
  let count = page_packets.length()
  let durations = Array::make(count, 0)
  for i in 0..<count {
    durations[i] = parser.frame_duration(page_packets[i])
  }
  let mut end = cumulative
  if eos {
    let mut start = cumulative
    for i in 0..<count {
      let raw = durations[i]
      let last = i + 1 == count
      let mut duration = raw
      if last && granule >= 0L {
        let remaining = granule - start
        duration = if remaining < 0L {
          0
        } else if remaining < raw.to_int64() {
          remaining.to_int()
        } else {
          raw
        }
      }
      let trim = if last && granule >= 0L { raw - duration } else { 0 }
      packets.push({
        data: page_packets[i],
        granule,
        pos: page_pos,
        pts: start,
        duration,
        end_trim: trim,
      })
      if last && granule >= 0L {
        start = granule
      } else {
        start = start + raw.to_int64()
      }
    }
    end = start
  } else if granule >= 0L {
    let walk = parser.reset()
    let suffix = Array::make(count + 1, 0L)
    for i = count - 1; i >= 0; i = i - 1 {
      suffix[i] = suffix[i + 1] + walk.frame_duration(page_packets[i]).to_int64()
    }
    for i in 0..<count {
      let pts = if granule == 0L && suffix[i] > 0L {
        -durations[i].to_int64()
      } else {
        granule - suffix[i]
      }
      packets.push({
        data: page_packets[i],
        granule,
        pos: page_pos,
        pts,
        duration: durations[i],
        end_trim: 0,
      })
    }
    end = granule
  } else {
    let mut start = cumulative
    for i in 0..<count {
      packets.push({
        data: page_packets[i],
        granule,
        pos: page_pos,
        pts: start,
        duration: durations[i],
        end_trim: 0,
      })
      start = start + durations[i].to_int64()
    }
    end = start
  }
  end
}

///|
pub fn av_ogg_vorbis_open(data : Bytes) -> Result[OggVorbisDemux, String] {
  if data.length() < 27 || data[0:4].to_owned() != b"OggS" {
    return Err("ogg: missing Ogg capture pattern")
  }
  let mut pos = 0
  let mut serial = 0
  let mut have_stream = false
  let mut id_header : Bytes? = None
  let mut comment_header : Bytes? = None
  let mut setup_header : Bytes? = None
  let mut pending : Array[Byte] = []
  let packets : Array[OggVorbisPacket] = []
  let mut total_samples = 0L
  let mut parser : OggVorbisParser? = None
  let mut cumulative = 0L
  while pos + 27 <= data.length() {
    if data[pos:pos + 4].to_owned() != b"OggS" {
      return Err("ogg: page lost sync")
    }
    if data[pos + 4].to_int() != 0 {
      return Err("ogg: unsupported version")
    }
    let header_type = data[pos + 5].to_int()
    let granule = ogg_vorbis_u64(data[:], pos + 6)
    let page_serial = ogg_vorbis_u32(data[:], pos + 14).reinterpret_as_int()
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
    if !ogg_vorbis_crc_ok(data, pos, page_end) {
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
      return Err("ogg: invalid Vorbis continuation flag")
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
        if id_header is None {
          if !ogg_vorbis_header_packet(packet, 1) {
            return Err("ogg: first packet is not a Vorbis id header")
          }
          id_header = Some(packet)
        } else if comment_header is None {
          if !ogg_vorbis_header_packet(packet, 3) {
            return Err("ogg: second packet is not a Vorbis comment header")
          }
          comment_header = Some(packet)
        } else if setup_header is None {
          if !ogg_vorbis_header_packet(packet, 5) {
            return Err("ogg: third packet is not a Vorbis setup header")
          }
          setup_header = Some(packet)
        } else {
          page_packets.push(packet)
        }
      }
    }
    if (header_type & 4) != 0 && granule >= 0L && granule < total_samples {
      return Err("ogg: invalid final Vorbis granule")
    }
    if granule >= 0L {
      total_samples = granule
    }
    if !page_packets.is_empty() {
      if parser is None {
        let id = match id_header {
          Some(v) => v
          None => return Err("ogg: no Vorbis identification header")
        }
        let setup = match setup_header {
          Some(v) => v
          None => return Err("ogg: no Vorbis setup header")
        }
        parser = ogg_vorbis_parser_new(id, setup)
      }
      match parser {
        Some(parse) =>
          cumulative = ogg_vorbis_append_page(
            packets,
            page_packets,
            parse,
            granule,
            page_pos,
            (header_type & 4) != 0,
            cumulative,
          )
        None =>
          for packet in page_packets {
            packets.push({
              data: packet,
              granule,
              pos: page_pos,
              pts: granule,
              duration: 0,
              end_trim: 0,
            })
          }
      }
    }
    pos = page_end
  }
  if !pending.is_empty() {
    return Err("ogg: incomplete Vorbis packet")
  }
  let id = match id_header {
    Some(h) => h
    None => return Err("ogg: no Vorbis identification header")
  }
  let comment = match comment_header {
    Some(h) => h
    None => return Err("ogg: no Vorbis comment header")
  }
  let setup = match setup_header {
    Some(h) => h
    None => return Err("ogg: no Vorbis setup header")
  }
  let (tags, _) = match vorbis_comment_read(comment, 7, comment.length()) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  // Bytes 11..15 of the id header: channels and sample rate.
  let channels = id[11].to_int()
  let sample_rate = (id[12].to_uint() |
  (id[13].to_uint() << 8) |
  (id[14].to_uint() << 16) |
  (id[15].to_uint() << 24)).reinterpret_as_int()
  Ok({
    serial,
    channels,
    sample_rate,
    id_header: id,
    comment_header: comment,
    setup_header: setup,
    tags,
    packets,
    total_samples,
  })
}

///|
/// Decoded block duration in PCM samples for each Vorbis audio packet,
/// using the mode table from `setup_header` (the same parser state machine
/// as the Ogg demuxer). Header/invalid packets report zero.
pub fn ogg_vorbis_packet_durations(
  id_header : Bytes,
  setup_header : Bytes,
  packets : Array[Bytes],
) -> Result[Array[Int32], String] {
  let parser = match ogg_vorbis_parser_new(id_header, setup_header) {
    Some(v) => v
    None => return Err("ogg: invalid Vorbis setup header")
  }
  let durations = Array::make(packets.length(), 0)
  for i, packet in packets {
    durations[i] = parser.frame_duration(packet)
  }
  Ok(durations)
}
