// Moved to the restricted format_decode package on 2026-12-08.
///|
/// MoonBit port of the FFmpeg 9.0.3 Microsoft xWMA demuxer (`libavformat/xwma.c`).
/// Copyright (c) 2011 Max Horn
///
/// Parses RIFF `XWMA` containers carrying WMAv2 (`0x0161`) or WMA Pro (`0x0162`)
/// streams with `fmt `, `dpds` (cumulative decoded byte offsets), and `data`
/// chunks, including xWMA bitrate normalization and synthetic codec extradata.
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
const XWMA_DEFAULT_BLOCK_ALIGN : Int32 = 2230

///|
/// One fixed-block packet sliced from an xWMA `data` chunk.
pub(all) struct XwmaPacket {
  pos : Int64
  size : Int32
  pts : Int64
}

///|
/// Opened Microsoft xWMA container (`xwma.c`).
pub(all) struct XwmaDemux {
  codec : String
  format_tag : Int32
  channels : Int32
  sample_rate : Int32
  bit_rate : Int32
  block_align : Int32
  bits_per_sample : Int32
  extradata : Bytes
  dpds : Array[UInt32]
  duration : Int64
  data_offset : Int64
  data_size : Int64
  packets : Array[XwmaPacket]
}

///|
/// Extract one packet's payload bytes from the xWMA buffer.
pub fn XwmaDemux::packet_data(
  _self : XwmaDemux,
  data : Bytes,
  pkt : XwmaPacket,
) -> Result[Bytes, String] {
  let start = pkt.pos
  let sz = pkt.size.to_int64()
  if start < 0L || sz < 0L || start > data.length().to_int64() - sz {
    return Err("xwma: packet extends past end of file")
  }
  Ok(data[start.to_int():(start + sz).to_int()].to_owned())
}

///|
/// `xwma_probe` in `libavformat/xwma.c`: `RIFF` + 4 bytes + `XWMA`.
pub fn av_xwma_probe(buf : Bytes) -> Bool {
  buf.length() >= 12 &&
  buf[0] == b'R' &&
  buf[1] == b'I' &&
  buf[2] == b'F' &&
  buf[3] == b'F' &&
  buf[8] == b'X' &&
  buf[9] == b'W' &&
  buf[10] == b'M' &&
  buf[11] == b'A'
}

///|
fn xwma_rl16(buf : Bytes, off : Int32) -> Int32 {
  buf[off].to_int() | (buf[off + 1].to_int() << 8)
}

///|
fn xwma_rl32(buf : Bytes, off : Int32) -> UInt32 {
  buf[off].to_int().reinterpret_as_uint() |
  (buf[off + 1].to_int().reinterpret_as_uint() << 8) |
  (buf[off + 2].to_int().reinterpret_as_uint() << 16) |
  (buf[off + 3].to_int().reinterpret_as_uint() << 24)
}

///|
fn xwma_fourcc_eq(
  buf : Bytes,
  off : Int32,
  a : Byte,
  b : Byte,
  c : Byte,
  d : Byte,
) -> Bool {
  off + 4 <= buf.length() &&
  buf[off] == a &&
  buf[off + 1] == b &&
  buf[off + 2] == c &&
  buf[off + 3] == d
}

///|
fn xwma_codec_from_tag(tag : Int32) -> String {
  match tag {
    0x0161 => "wmav2"
    0x0162 => "wmapro"
    0x0160 => "wmav1"
    0x0163 => "wmalossless"
    _ => "unknown"
  }
}

///|
/// Open and demux a Microsoft xWMA container (`xwma_read_header` +
/// `xwma_read_packet` in `libavformat/xwma.c`).
pub fn av_xwma_open(data : Bytes) -> Result[XwmaDemux, String] {
  let n = data.length()
  if !av_xwma_probe(data) {
    return Err("xwma: missing RIFF/XWMA signature")
  }
  if n < 20 || !xwma_fourcc_eq(data, 12, b'f', b'm', b't', b' ') {
    return Err("xwma: missing fmt chunk")
  }
  let fmt_size = xwma_rl32(data, 16).reinterpret_as_int()
  if fmt_size < 16 || 20 + fmt_size > n {
    return Err("xwma: invalid fmt chunk size")
  }
  let mut format_tag = xwma_rl16(data, 20)
  let channels = xwma_rl16(data, 22)
  let sample_rate = xwma_rl32(data, 24).reinterpret_as_int()
  let avg_bps = xwma_rl32(data, 28).reinterpret_as_int()
  let block_align = xwma_rl16(data, 32)
  let bits_per_sample = xwma_rl16(data, 34)
  let mut bit_rate = (avg_bps.to_int64() * 8L).to_int()

  let mut extradata : Bytes = b""
  if fmt_size >= 18 {
    let cb_size = xwma_rl16(data, 36)
    let avail = fmt_size - 18
    let extra_len = if cb_size < avail { cb_size } else { avail }
    if format_tag == 0xFFFE && extra_len >= 22 {
      // WAVE_FORMAT_EXTENSIBLE: SubFormat GUID begins at offset 38 + 6 = 44
      format_tag = xwma_rl16(data, 44)
      if extra_len > 22 {
        extradata = data[60:38 + extra_len].to_owned()
      }
    } else if extra_len > 0 {
      extradata = data[38:38 + extra_len].to_owned()
    }
  }

  let codec = xwma_codec_from_tag(format_tag)
  // Normalize fake xWMA WMAv2 bitrates (xwma.c lines 89-110).
  if codec == "wmav2" {
    if channels == 1 {
      if sample_rate == 22050 && (bit_rate == 48000 || bit_rate == 192000) {
        bit_rate = 20000
      } else if sample_rate == 32000 &&
        (bit_rate == 48000 || bit_rate == 192000) {
        bit_rate = 20000
      } else if sample_rate == 44100 &&
        (bit_rate == 96000 || bit_rate == 192000) {
        bit_rate = 48000
      }
    } else if channels == 2 {
      if sample_rate == 22050 && (bit_rate == 48000 || bit_rate == 192000) {
        bit_rate = 32000
      } else if sample_rate == 32000 && bit_rate == 192000 {
        bit_rate = 48000
      }
    }
  }

  // Synthesize missing extradata for WMAv2 / WMAPro per xwma.c lines 127-148.
  if extradata.is_empty() {
    if codec == "wmapro" {
      let ed : Array[Byte] = Array::make(18, b'\x00')
      ed[0] = (bits_per_sample & 0xFF).to_byte()
      ed[14] = b'\xE0' // 224
      extradata = Bytes::from_array(ed)
    } else if codec == "wmav2" {
      let ed : Array[Byte] = Array::make(6, b'\x00')
      ed[4] = b'\x1F' // 31
      extradata = Bytes::from_array(ed)
    }
  }

  if channels <= 0 {
    return Err("xwma: invalid channel count")
  }
  if sample_rate <= 0 {
    return Err("xwma: invalid sample rate")
  }
  if bits_per_sample <= 0 || bits_per_sample > 64 {
    return Err("xwma: invalid bits_per_coded_sample")
  }

  let mut pos = 20 + fmt_size
  let dpds : Array[UInt32] = []
  let mut has_dpds = false
  let mut data_offset = -1L
  let mut data_size = 0L

  while pos + 8 <= n {
    let chunk_size = xwma_rl32(data, pos + 4).to_int64()
    if xwma_fourcc_eq(data, pos, b'd', b'a', b't', b'a') {
      data_offset = (pos + 8).to_int64()
      let avail = n.to_int64() - data_offset
      data_size = if chunk_size == 0L || chunk_size > avail {
        avail
      } else {
        chunk_size
      }
      break
    } else if xwma_fourcc_eq(data, pos, b'd', b'p', b'd', b's') {
      if has_dpds {
        return Err("xwma: duplicate dpds chunk")
      }
      has_dpds = true
      let entries = (chunk_size / 4L).to_int()
      if entries <= 0 || pos + 8 + chunk_size.to_int() > n {
        return Err("xwma: invalid dpds chunk size")
      }
      for i in 0..<entries {
        dpds.push(xwma_rl32(data, pos + 8 + i * 4))
      }
    }
    if chunk_size < 0L {
      return Err("xwma: negative chunk size")
    }
    pos = pos + 8 + chunk_size.to_int()
  }

  if data_offset < 0L {
    return Err("xwma: missing data chunk")
  }

  let bytes_per_sample = (channels * bits_per_sample) >> 3
  let duration = if !dpds.is_empty() {
    if bytes_per_sample <= 0 {
      return Err("xwma: invalid bytes_per_sample")
    }
    dpds[dpds.length() - 1].to_int64() / bytes_per_sample.to_int64()
  } else if bit_rate > 0 {
    @format_shared.fmt_rescale(
      data_size << 3,
      sample_rate.to_int64(),
      bit_rate.to_int64(),
    )
  } else {
    0L
  }

  let pkt_size = if block_align > 1 {
    block_align
  } else {
    XWMA_DEFAULT_BLOCK_ALIGN
  }
  let packets : Array[XwmaPacket] = []
  let data_end = data_offset + data_size
  let mut cur = data_offset
  let mut idx = 0
  while cur < data_end {
    let rem = data_end - cur
    let sz = if rem < pkt_size.to_int64() { rem.to_int() } else { pkt_size }
    let pts = if idx == 0 {
      0L
    } else if idx - 1 < dpds.length() && bytes_per_sample > 0 {
      dpds[idx - 1].to_int64() / bytes_per_sample.to_int64()
    } else {
      0L
    }
    packets.push({ pos: cur, size: sz, pts, })
    cur = cur + sz.to_int64()
    idx = idx + 1
  }

  Ok({
    codec,
    format_tag,
    channels,
    sample_rate,
    bit_rate,
    block_align: pkt_size,
    bits_per_sample,
    extradata,
    dpds,
    duration,
    data_offset,
    data_size,
    packets,
  })
}
