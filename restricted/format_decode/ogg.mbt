// Moved to the restricted format_decode package on 2026-12-08.
///|
/// In-memory Ogg/Opus demuxer.  Parses Ogg pages, lacing values and granule
/// positions, validates the OpusHead/OpusTags headers and emits one packet per
/// Opus access unit with 48 kHz PTS (including pre-skip handling).
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
///
/// Scope: a single Opus logical stream (the common `.opus`/`.ogg` audio case).
/// Chained/multiplexed streams and other codecs are rejected.

///|
pub(all) struct OggOpusPacket {
  data : Bytes
  pts : Int64
  duration : Int32
  pos : Int64
  granule : Int64
}

///|
pub(all) struct OggOpusDemux {
  serial : Int32
  channels : Int32
  pre_skip : Int32
  input_sample_rate : Int32
  /// Native speaker mask for mapped surround output.
  channel_mask : UInt32
  /// Number of decoded samples to discard at the end, per channel.
  end_trim : Int32
  extradata : Bytes
  /// OpusTags user comments (generic keys).
  tags : Array[(String, String)]
  packets : Array[OggOpusPacket]
}

///|
pub fn ogg_u32(data : BytesView, off : Int32) -> UInt32 {
  data[off].to_uint() |
  (data[off + 1].to_uint() << 8) |
  (data[off + 2].to_uint() << 16) |
  (data[off + 3].to_uint() << 24)
}

///|
pub fn ogg_u64(data : BytesView, off : Int32) -> Int64 {
  let lo = ogg_u32(data, off).to_int64()
  let hi = ogg_u32(data, off + 4).to_int64()
  (hi << 32) | (lo & 0xFFFFFFFFL)
}

///|
pub fn ogg_crc_ok(data : Bytes, start : Int32, end : Int32) -> Bool {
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
  crc == ogg_u32(data[:], start + 22)
}

///|
pub fn av_ogg_opus_open(data : Bytes) -> Result[OggOpusDemux, String] {
  if data.length() < 27 || data[0:4].to_owned() != b"OggS" {
    return Err("ogg: missing Ogg capture pattern")
  }
  let mut pos = 0
  let mut serial = 0
  let mut have_stream = false
  let mut pre_skip = 0
  let mut head : @shared.OpusHead? = None
  let mut end_trim = 0
  let mut extradata : Bytes? = None
  let mut got_tags = false
  let mut tags : Array[(String, String)] = []
  let mut pending : Array[Byte] = []
  let mut cumulative = 0L
  let packets : Array[OggOpusPacket] = []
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
    if (header_type & 1) != 0 && pending.length() == 0 {
      return Err("ogg: continuation page without a partial packet")
    }
    let page_pos = pos.to_int64()
    let mut p = pos + 27 + nseg
    let completed : Array[(Bytes, Int32)] = []
    for i in 0..<nseg {
      let lace = data[pos + 27 + i].to_int()
      for j in 0..<lace {
        pending.push(data[p + j])
      }
      p = p + lace
      if lace < 255 {
        let packet = Bytes::from_array(pending)
        pending = []
        if head is None {
          match @shared.opus_parse_head(packet) {
            Ok(parsed) => {
              pre_skip = parsed.pre_skip
              extradata = Some(packet)
              head = Some(parsed)
            }
            Err(e) => return Err("ogg: " + e)
          }
        } else if !got_tags {
          if packet.length() < 8 || packet[0:8].to_owned() != b"OpusTags" {
            return Err("ogg: second packet is not OpusTags")
          }
          match vorbis_comment_read(packet, 8, packet.length()) {
            Ok((t, _)) => tags = t
            Err(e) => return Err(e)
          }
          got_tags = true
        } else {
          let parsed = match head.unwrap().parse_packet(packet) {
            Ok(v) => v[0].packet
            Err(e) => return Err(e)
          }
          completed.push((packet, parsed.total_samples()))
        }
      }
    }
    if (header_type & 4) != 0 {
      if !pending.is_empty() {
        return Err("ogg: incomplete Opus packet on EOS page")
      }
      if completed.length() > 0 &&
        granule >= 0L &&
        (granule < cumulative || granule < pre_skip.to_int64()) {
        return Err("ogg: invalid final Opus granule")
      }
    }
    if completed.length() > 0 {
      let end = if granule >= 0L { granule - pre_skip.to_int64() } else { -1L }
      if granule >= 0L && (header_type & 4) == 0 {
        // FFmpeg's opus parser (oggparseopus.c) anchors every packet of a
        // fresh non-EOS page by walking back from the page granule across
        // the durations of the current and following packets. This honours
        // granule gaps - e.g. RFC 7845 muxers that count pre-skip in the
        // first audio page's granule - where a running total anchored at 0
        // would start the stream at -pre_skip.
        let n = completed.length()
        // suffix[i] = sum of the nominals of packets i..n-1, so
        // granule - suffix[i] is packet i's granule at its end.
        let suffix : Array[Int64] = Array::make(n + 1, 0L)
        for i = n - 1; i >= 0; i = i - 1 {
          suffix[i] = suffix[i + 1] + completed[i].1.to_int64()
        }
        for i = 0; i < n; i = i + 1 {
          let (packet, nominal) = completed[i]
          let pts = granule - suffix[i] - pre_skip.to_int64()
          packets.push({
            data: packet,
            pts,
            duration: nominal,
            pos: page_pos,
            granule,
          })
        }
      } else {
        // EOS pages and pages without a granule follow FFmpeg's
        // lastpts/cur_dts chain instead: the first packet continues from
        // the previous page's granule (0 at stream start). A closing
        // granule can exclude samples from more than one packet.
        for i = 0; i < completed.length(); i = i + 1 {
          let (packet, nominal) = completed[i]
          let pts = cumulative - pre_skip.to_int64()
          let duration = if granule >= 0L && (header_type & 4) != 0 {
            (end - pts).max(0L).min(nominal.to_int64()).to_int()
          } else {
            nominal
          }
          end_trim += nominal - duration
          packets.push({ data: packet, pts, duration, pos: page_pos, granule, })
          cumulative = cumulative + nominal.to_int64()
        }
      }
      // The Ogg granule is the authoritative sample position at page end.
      if granule >= 0L {
        cumulative = granule
      }
    } else if granule >= 0L {
      cumulative = granule
    }
    pos = page_end
  }
  guard head is Some(head) else { return Err("ogg: no OpusHead packet") }
  Ok({
    serial,
    channels: head.channels,
    pre_skip,
    input_sample_rate: head.input_sample_rate.reinterpret_as_int(),
    channel_mask: opus_wave_channel_mask(head),
    end_trim,
    extradata: extradata.unwrap(),
    tags,
    packets,
  })
}

///|
/// Family 1 is already reordered from Vorbis order to native WAV order.
pub fn opus_wave_channel_mask(head : @shared.OpusHead) -> UInt32 {
  if head.mapping_family == 1 {
    match head.channels {
      3 => 0x007U
      4 => 0x033U
      5 => 0x037U
      6 => 0x03FU
      7 => 0x70FU
      8 => 0x63FU
      _ => 0U
    }
  } else {
    0U
  }
}
