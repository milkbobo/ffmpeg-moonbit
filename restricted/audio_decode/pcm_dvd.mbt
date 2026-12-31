// Ported from FFmpeg libavcodec/pcm-dvd.c:
// Copyright (c) 2013 Christian Schmidt
///|
/// DVD LPCM decoder ported from FFmpeg 9.0.3 `libavcodec/pcm-dvd.c`,
/// copyright Christian Schmidt (2013). LGPL
// Moved to the restricted decoder package on 2026-12-08.-2.1-or-later.

///|
/// Parsed 3-byte DVD LPCM packet header.
pub struct PcmDvdHeader {
  sample_rate : Int32
  channels : Int32
  bits : Int32
}

///|
let pcm_dvd_frequencies : FixedArray[Int32] = [48000, 96000, 44100, 32000]

///|
/// Parse the 3-byte header at the start of a `pcm_dvd` PES payload.
pub fn parse_pcm_dvd_header(data : Bytes) -> Result[PcmDvdHeader, String] {
  if data.length() < 3 {
    return Err("pcm_dvd: truncated header")
  }
  let h1 = data[1].to_int()
  let bits = 16 + ((h1 >> 6) & 3) * 4
  if bits == 28 {
    return Err("pcm_dvd: unsupported sample depth 28")
  }
  let sample_rate = pcm_dvd_frequencies[(h1 >> 4) & 3]
  let channels = 1 + (h1 & 7)
  Ok({ sample_rate, channels, bits, })
}

///|
/// Stateful DVD LPCM decoder handling 16-, 20- and 24-bit big-endian packed
/// sample blocks across PES boundaries.
pub struct PcmDvdDecoder {
  mut last_header : Int32
  mut block_size : Int32
  mut last_block_size : Int32
  mut samples_per_block : Int32
  mut groups_per_block : Int32
  mut sample_rate : Int32
  mut channels : Int32
  mut bits : Int32
  extra_samples : Array[Byte]
}

///|
/// Create a fresh DVD LPCM decoder.
pub fn PcmDvdDecoder::new() -> PcmDvdDecoder {
  {
    last_header: -1,
    block_size: 0,
    last_block_size: 0,
    samples_per_block: 0,
    groups_per_block: 0,
    sample_rate: 0,
    channels: 0,
    bits: 0,
    extra_samples: [],
  }
}

///|
fn PcmDvdDecoder::parse_header(
  self : PcmDvdDecoder,
  data : Bytes,
) -> Result[Unit, String] {
  let h0 = data[0].to_int()
  let h1 = data[1].to_int()
  let h2 = data[2].to_int()
  let header_int = (h0 & 0xE0) | (h1 << 8) | (h2 << 16)
  if self.last_header == header_int {
    return Ok(())
  }
  self.last_header = -1
  let hdr = match parse_pcm_dvd_header(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  self.extra_samples.clear()
  self.bits = hdr.bits
  self.sample_rate = hdr.sample_rate
  self.channels = hdr.channels
  if hdr.bits == 16 {
    self.samples_per_block = 1
    self.block_size = hdr.channels * 2
    self.groups_per_block = 0
  } else {
    match hdr.channels {
      1 | 2 | 4 => {
        self.block_size = 4 * hdr.bits / 8
        self.samples_per_block = 4 / hdr.channels
        self.groups_per_block = 1
      }
      8 => {
        self.block_size = 8 * hdr.bits / 8
        self.samples_per_block = 1
        self.groups_per_block = 2
      }
      _ => {
        self.block_size = 4 * hdr.channels * hdr.bits / 8
        self.samples_per_block = 4
        self.groups_per_block = hdr.channels
      }
    }
  }
  self.last_header = header_int
  Ok(())
}

///|
fn pcm_dvd_be16_u(src : BytesView, pos : Int32) -> Int32 {
  (src[pos].to_int() << 8) | src[pos + 1].to_int()
}

///|
fn pcm_dvd_be16_s(src : BytesView, pos : Int32) -> Int32 {
  let v = pcm_dvd_be16_u(src, pos)
  if v >= 32768 {
    v - 65536
  } else {
    v
  }
}

///|
fn PcmDvdDecoder::decode_blocks(
  self : PcmDvdDecoder,
  src : BytesView,
  blocks : Int32,
  out : Array[Int32],
) -> Unit {
  let mut p = 0
  match self.bits {
    16 => {
      let total = blocks * self.channels
      for _ in 0..<total {
        out.push(pcm_dvd_be16_s(src, p))
        p = p + 2
      }
    }
    20 =>
      if self.channels == 1 {
        for _ in 0..<blocks {
          for _ in 0..<2 {
            let s0 = pcm_dvd_be16_u(src, p) << 16
            let s1 = pcm_dvd_be16_u(src, p + 2) << 16
            let t = src[p + 4].to_int()
            p = p + 5
            out.push(s0 + ((t & 0xF0) << 8))
            out.push(s1 + ((t & 0x0F) << 12))
          }
        }
      } else {
        for _ in 0..<blocks {
          for _ in 0..<self.groups_per_block {
            let s0 = pcm_dvd_be16_u(src, p) << 16
            let s1 = pcm_dvd_be16_u(src, p + 2) << 16
            let s2 = pcm_dvd_be16_u(src, p + 4) << 16
            let s3 = pcm_dvd_be16_u(src, p + 6) << 16
            let t0 = src[p + 8].to_int()
            let t1 = src[p + 9].to_int()
            p = p + 10
            out.push(s0 + ((t0 & 0xF0) << 8))
            out.push(s1 + ((t0 & 0x0F) << 12))
            out.push(s2 + ((t1 & 0xF0) << 8))
            out.push(s3 + ((t1 & 0x0F) << 12))
          }
        }
      }
    24 =>
      if self.channels == 1 {
        for _ in 0..<blocks {
          for _ in 0..<2 {
            let s0 = pcm_dvd_be16_u(src, p) << 16
            let s1 = pcm_dvd_be16_u(src, p + 2) << 16
            let b0 = src[p + 4].to_int()
            let b1 = src[p + 5].to_int()
            p = p + 6
            out.push(s0 + (b0 << 8))
            out.push(s1 + (b1 << 8))
          }
        }
      } else {
        for _ in 0..<blocks {
          for _ in 0..<self.groups_per_block {
            let s0 = pcm_dvd_be16_u(src, p) << 16
            let s1 = pcm_dvd_be16_u(src, p + 2) << 16
            let s2 = pcm_dvd_be16_u(src, p + 4) << 16
            let s3 = pcm_dvd_be16_u(src, p + 6) << 16
            let b0 = src[p + 8].to_int()
            let b1 = src[p + 9].to_int()
            let b2 = src[p + 10].to_int()
            let b3 = src[p + 11].to_int()
            p = p + 12
            out.push(s0 + (b0 << 8))
            out.push(s1 + (b1 << 8))
            out.push(s2 + (b2 << 8))
            out.push(s3 + (b3 << 8))
          }
        }
      }
    _ => ()
  }
}

///|
/// Decode one `pcm_dvd` PES packet into interleaved signed integers
/// (16-bit in `[-32768, 32767]`; 20/24-bit left-shifted into 32-bit signed).
/// Returns `(channels, sample_rate, bits, samples)`.
pub fn PcmDvdDecoder::decode_packet(
  self : PcmDvdDecoder,
  data : Bytes,
) -> Result[(Int32, Int32, Int32, Array[Int32]), String] {
  if data.length() < 3 {
    return Err("pcm_dvd: packet too small")
  }
  match self.parse_header(data) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if self.last_block_size != 0 && self.last_block_size != self.block_size {
    self.extra_samples.clear()
  }
  self.last_block_size = self.block_size
  let mut src_pos = 3
  let mut buf_size = data.length() - 3
  let mut blocks = (buf_size + self.extra_samples.length()) / self.block_size
  let out : Array[Int32] = []
  if !self.extra_samples.is_empty() {
    let missing = self.block_size - self.extra_samples.length()
    if buf_size >= missing {
      for i in 0..<missing {
        self.extra_samples.push(data[src_pos + i])
      }
      let extra_bytes = Bytes::from_array(self.extra_samples)
      self.decode_blocks(extra_bytes[:], 1, out)
      src_pos = src_pos + missing
      buf_size = buf_size - missing
      self.extra_samples.clear()
      blocks = blocks - 1
    } else {
      for i in 0..<buf_size {
        self.extra_samples.push(data[src_pos + i])
      }
      return Ok((self.channels, self.sample_rate, self.bits, out))
    }
  }
  if blocks > 0 {
    let take = blocks * self.block_size
    self.decode_blocks(data[src_pos:src_pos + take], blocks, out)
    src_pos = src_pos + take
    buf_size = buf_size - take
  }
  if buf_size > 0 {
    for i in 0..<buf_size {
      self.extra_samples.push(data[src_pos + i])
    }
  }
  Ok((self.channels, self.sample_rate, self.bits, out))
}
