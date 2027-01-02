// Ogg FLAC (RFC 5334 mapping) demuxer, moved from libavformat
// (ogg_flac.mbt) on 2026-12-09. Validates the mapping header, separates
// metadata blocks from audio packets and assembles a native `fLaC` stream
// that the FLAC decoder consumes directly. The matching writer lives in
// `restricted/format_encode`; scope is a single FLAC logical stream
// (chained/multiplexed streams are rejected).
/// Copyright (C) 2005 Matthieu CASTET
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY.

///|
using @audio_decode {
  flac_frame_samples,
}

///|
pub struct OggFlacFrame {
  data : Bytes
  granule : Int64
  pts : Int64
  pos : Int64
}

///|
pub struct OggFlacDemux {
  serial : Int32
  sample_rate : Int32
  channels : Int32
  bits : Int32
  total_samples : Int64
  /// 34-byte STREAMINFO payload.
  streaminfo : Bytes
  /// Metadata block packets following STREAMINFO (raw block bytes).
  headers : Array[Bytes]
  /// Vorbis comments found in the metadata blocks (generic keys).
  tags : Array[(String, String)]
  frames : Array[OggFlacFrame]
  /// Assembled native FLAC file (`fLaC` + metadata + frames).
  stream : Bytes
}

///|
/// Read `n` bits (MSB first) from the STREAMINFO payload.
pub fn ogg_flac_bits(info : Bytes, off : Int32, n : Int32) -> Int64 {
  let mut v : Int64 = 0L
  for k = 0; k < n; k = k + 1 {
    let bit = off + k
    let byte = info[bit >> 3].to_int()
    v = (v << 1) | ((byte >> (7 - (bit & 7))) & 1).to_int64()
  }
  v
}

///|
pub fn av_ogg_flac_open(data : Bytes) -> Result[OggFlacDemux, String] {
  if data.length() < 27 || data[0:4].to_owned() != b"OggS" {
    return Err("ogg: missing Ogg capture pattern")
  }
  let mut pos = 0
  let mut serial = 0
  let mut have_stream = false
  let mut got_first = false
  let mut num_headers = 0
  let mut headers_seen = 0
  let mut streaminfo = b""
  let mut sample_rate = 0
  let mut channels = 0
  let mut bits = 0
  let mut total_samples = 0L
  let mut pts = 0L
  let mut first_stream : Bytes = b""
  let mut pending : Array[Byte] = []
  let mut pending_pos = 0L
  let headers : Array[Bytes] = []
  let frames : Array[OggFlacFrame] = []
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
      return Err("ogg: invalid FLAC continuation flag")
    }
    let page_pos = pos.to_int64()
    let mut p = pos + 27 + nseg
    for i in 0..<nseg {
      let lace = data[pos + 27 + i].to_int()
      if pending.is_empty() && lace > 0 {
        pending_pos = page_pos
      }
      for j in 0..<lace {
        pending.push(data[p + j])
      }
      p = p + lace
      if lace < 255 {
        let packet = Bytes::from_array(pending)
        pending = []
        if !got_first {
          if packet.length() < 51 ||
            packet[0].to_int() != 0x7F ||
            packet[1:5].to_owned() != b"FLAC" ||
            packet[5].to_int() != 1 ||
            packet[6].to_int() != 0 ||
            packet[9:13].to_owned() != b"fLaC" ||
            (packet[13].to_int() & 0x7F) != 0 ||
            (
              (packet[14].to_int() << 16) |
              (packet[15].to_int() << 8) |
              packet[16].to_int()
            ) !=
            34 {
            return Err("ogg: first packet is not an Ogg FLAC mapping header")
          }
          num_headers = (packet[7].to_int() << 8) | packet[8].to_int()
          streaminfo = packet[17:51].to_owned()
          sample_rate = ogg_flac_bits(streaminfo, 80, 20).to_int()
          channels = ogg_flac_bits(streaminfo, 100, 3).to_int() + 1
          bits = ogg_flac_bits(streaminfo, 103, 5).to_int() + 1
          total_samples = ogg_flac_bits(streaminfo, 108, 36)
          // `fLaC` + STREAMINFO block as stored in the first packet.
          first_stream = packet[9:51].to_owned()
          got_first = true
        } else if headers_seen < num_headers {
          headers.push(packet)
          headers_seen = headers_seen + 1
        } else if !packet.is_empty() {
          let duration = match flac_frame_samples(packet) {
            Ok(value) => value
            Err(error) => return Err(error)
          }
          frames.push({ data: packet, granule, pts, pos: pending_pos, })
          pts += duration.to_int64()
        }
      }
    }
    pos = page_end
  }
  if !got_first {
    return Err("ogg: no Ogg FLAC mapping header")
  }
  if headers_seen != num_headers {
    return Err("ogg: missing Ogg FLAC header packets")
  }
  if !pending.is_empty() {
    return Err("ogg: incomplete FLAC packet")
  }
  // STREAMINFO may carry 0 ("unknown") for streamed encodes.
  if total_samples == 0L {
    total_samples = pts
  }
  let tags : Array[(String, String)] = []
  for block in headers {
    if block.length() >= 4 && (block[0].to_int() & 0x7F) == 4 {
      let size = (block[1].to_int() << 16) |
        (block[2].to_int() << 8) |
        block[3].to_int()
      if 4 + size > block.length() {
        return Err("EINVAL: truncated Ogg FLAC comment block")
      }
      match vorbis_comment_read(block, 4, 4 + size) {
        Ok((t, _)) =>
          for pair in t {
            tags.push(pair)
          }
        Err(e) => return Err(e)
      }
    }
  }
  let joined : Array[Byte] = []
  for b in first_stream {
    joined.push(b)
  }
  for block in headers {
    for b in block {
      joined.push(b)
    }
  }
  for frame in frames {
    for b in frame.data {
      joined.push(b)
    }
  }
  Ok({
    serial,
    sample_rate,
    channels,
    bits,
    total_samples,
    streaminfo,
    headers,
    tags,
    frames,
    stream: Bytes::from_array(joined),
  })
}
