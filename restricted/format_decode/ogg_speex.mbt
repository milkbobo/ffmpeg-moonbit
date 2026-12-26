// Moved to the restricted format_decode package on 2026-12-08.
///|
/// Ogg Speex demuxer (the mapping of `oggparsespeex.c`). The first packet
/// is the "Speex   " header (kept whole as the decoder's extradata), the
/// second holds Vorbis comments, and every further packet carries
/// `frames_per_packet` frames. Granule positions count decoded samples.
/// Copyright (C) 2008 Reimar Döffinger
/// 
/// The oggparsespeex.c demuxer code is MIT licensed:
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
///
/// Scope: a single Speex logical stream; chained/multiplexed streams are
/// rejected.

///|
pub(all) struct OggSpeexPacket {
  data : Bytes
  pts : Int64
  mut duration : Int32
}

///|
pub(all) struct OggSpeexDemux {
  serial : Int32
  rate : Int32
  channels : Int32
  mode : Int32
  /// Samples per frame (the header's frame_size field).
  frame_size : Int32
  frames_per_packet : Int32
  vbr : Bool
  bitrate : Int32
  /// Samples carried by one audio packet.
  samples_per_packet : Int32
  /// The first header packet, whole, as the decoder's extradata.
  extradata : Bytes
  /// The second header packet (Vorbis comment payload) verbatim.
  comment_header : Bytes
  tags : Array[(String, String)]
  packets : Array[OggSpeexPacket]
  /// Total samples indicated by the final Ogg granule position.
  total_samples : Int64
}

///|
fn ogg_speex_le32(data : BytesView, off : Int32) -> Int32 {
  (data[off].to_int() |
  (data[off + 1].to_int() << 8) |
  (data[off + 2].to_int() << 16) |
  (data[off + 3].to_int() << 24))
  .reinterpret_as_uint()
  .reinterpret_as_int()
}

///|
pub fn av_ogg_speex_open(data : Bytes) -> Result[OggSpeexDemux, String] {
  if data.length() < 27 || data[0:4].to_owned() != b"OggS" {
    return Err("ogg: missing Ogg capture pattern")
  }
  let mut pos = 0
  let mut serial = 0
  let mut have_stream = false
  let mut seq = 0
  let mut rate = 0
  let mut channels = 0
  let mut mode = 0
  let mut frame_size = 0
  let mut frames_per_packet = 0
  let mut vbr = false
  let mut bitrate = 0
  let mut extradata : Bytes = b""
  let mut comment_header : Bytes = b""
  let tags : Array[(String, String)] = []
  let mut pending : Array[Byte] = []
  let packets : Array[OggSpeexPacket] = []
  let mut samples_per_packet = 0
  let mut pts : Int64 = 0L
  let mut next_pts : Int64? = Some(0L)
  let mut eos_granule : Int64 = 0L
  let mut eos_previous : Int64 = 0L
  let mut eos_page_total = 0
  let magic = b"Speex   "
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
    if (header_type & 4) != 0 && granule > 0L {
      eos_granule = granule
    }
    let mut p = pos + 27 + nseg
    // `ogg_page_packets`: every segment shorter than 255 ends a packet,
    // counted for the whole page up front.
    let mut page_total = 0
    for i in 0..<nseg {
      if data[pos + 27 + i].to_int() < 255 {
        page_total += 1
      }
    }
    let page_start_pts = next_pts
    if (header_type & 4) != 0 && granule > 0L {
      eos_previous = page_start_pts.unwrap_or(pts)
      eos_page_total = page_total
    }
    let mut page_packet = 0
    for i in 0..<nseg {
      let lace = data[pos + 27 + i].to_int()
      for j in 0..<lace {
        pending.push(data[p + j])
      }
      p = p + lace
      if lace < 255 {
        let packet = Bytes::from_array(pending)
        pending = []
        if seq == 0 {
          if packet.length() < 68 {
            return Err("ogg: speex packet too small")
          }
          for k in 0..<8 {
            if packet[k] != magic[k] {
              return Err("ogg: not a Speex stream")
            }
          }
          rate = ogg_speex_le32(packet[:], 36)
          if rate <= 0 {
            return Err("ogg: invalid speex sample rate")
          }
          channels = ogg_speex_le32(packet[:], 48)
          if channels < 1 || channels > 2 {
            return Err("ogg: speex must be mono or stereo")
          }
          mode = ogg_speex_le32(packet[:], 40)
          frame_size = ogg_speex_le32(packet[:], 56)
          vbr = ogg_speex_le32(packet[:], 60) != 0
          bitrate = ogg_speex_le32(packet[:], 52)
          frames_per_packet = ogg_speex_le32(packet[:], 64)
          if frame_size < 0 ||
            frames_per_packet < 0 ||
            frame_size.to_int64() * frames_per_packet.to_int64() >
            0x7fffffffL / 256L {
            return Err("ogg: invalid speex packet size")
          }
          samples_per_packet = if frames_per_packet > 0 {
            frame_size * frames_per_packet
          } else {
            frame_size
          }
          extradata = packet
        } else if seq == 1 {
          comment_header = packet
          match vorbis_comment_read(packet, 0, packet.length()) {
            Ok((t, _)) =>
              for pair in t {
                tags.push(pair)
              }
            Err(e) => return Err(e)
          }
        } else if !packet.is_empty() {
          let packet_pts = if samples_per_packet > 0 && packets.is_empty() {
            // First audio packet: its timestamp is the page granule minus
            // the samples of every packet on the page.
            if granule > 0L {
              granule - samples_per_packet.to_int64() * page_total.to_int64()
            } else {
              0L
            }
          } else if page_packet == 0 {
            next_pts.unwrap_or(pts)
          } else {
            pts
          }
          packets.push({
            data: packet,
            pts: packet_pts,
            duration: samples_per_packet,
          })
          pts = packet_pts + samples_per_packet.to_int64()
        }
        seq += 1
        if page_packet == page_total - 1 && granule != -1L {
          next_pts = Some(granule)
        }
        page_packet += 1
      }
    }
    pos = page_end
  }
  if seq == 0 {
    return Err("ogg: no Speex header packet")
  }
  // The final packet on the last page is trimmed to the EOS granule.
  let count = packets.length()
  if count > 0 && eos_granule > 0L && eos_page_total > 0 {
    let last = eos_granule -
      eos_previous -
      samples_per_packet.to_int64() * (eos_page_total - 1).to_int64()
    if last > 0L {
      packets[count - 1].duration = last.to_int()
    }
  }
  let total = if eos_granule > 0L { eos_granule } else { pts }
  Ok({
    serial,
    rate,
    channels,
    mode,
    frame_size,
    frames_per_packet,
    vbr,
    bitrate,
    samples_per_packet,
    extradata,
    comment_header,
    tags,
    packets,
    total_samples: total,
  })
}
