// Moved to the restricted format_decode package on 2026-12-08.
///|
/// MoonBit port of the FFmpeg 9.0.3 raw MLP / TrueHD demuxer
/// (`libavformat/mlpdec.c`) and Shorten demuxer (`libavformat/shortendec.c`).
/// Copyright (c) 2001 Fabrice Bellard
/// Copyright (c) 2005 Alex Beregszaszi
/// Copyright (c) 2015 Carl Eugen Hoyos
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
const MLP_MAJOR_SYNC : UInt32 = 0xF8726FBBU

///|
const TRUEHD_MAJOR_SYNC : UInt32 = 0xF8726FBAU

///|
/// One MLP / TrueHD access unit packet.
pub(all) struct MlpPacket {
  pos : Int64
  size : Int32
  pts : Int64
  duration : Int32
  is_major_sync : Bool
}

///|
/// Opened raw MLP or TrueHD container (`mlpdec.c`).
pub(all) struct MlpDemux {
  truehd : Bool
  sample_rate : Int32
  channels : Int32
  bits_per_sample : Int32
  access_unit_samples : Int32
  packets : Array[MlpPacket]
}

///|
/// Extract one access unit's raw bytes.
pub fn MlpDemux::packet_data(
  self : MlpDemux,
  data : Bytes,
  packet : MlpPacket,
) -> Result[Bytes, String] {
  ignore(self)
  let start = packet.pos
  let size = packet.size.to_int64()
  if start < 0L || size < 0L || start > data.length().to_int64() - size {
    return Err("mlp: packet extends past end of file")
  }
  Ok(data[start.to_int():(start + size).to_int()].to_owned())
}

///|
fn mlp_be16(buf : Bytes, pos : Int32) -> UInt32 {
  (buf[pos].to_int().reinterpret_as_uint() << 8) |
  buf[pos + 1].to_int().reinterpret_as_uint()
}

///|
fn mlp_be32(buf : Bytes, pos : Int32) -> UInt32 {
  (buf[pos].to_int().reinterpret_as_uint() << 24) |
  (buf[pos + 1].to_int().reinterpret_as_uint() << 16) |
  (buf[pos + 2].to_int().reinterpret_as_uint() << 8) |
  buf[pos + 3].to_int().reinterpret_as_uint()
}

///|
fn mlp_samplerate_from_bits(bits : Int32) -> Int32 {
  if bits == 0x0F {
    return 0
  }
  let base = if (bits & 8) != 0 { 44100 } else { 48000 }
  base << (bits & 7)
}

///|
fn mlp_au_samples_from_bits(bits : Int32) -> Int32 {
  if bits == 0x0F {
    return 0
  }
  40 << (bits & 7)
}

///|
/// `mlp_thd_probe` in `libavformat/mlpdec.c`, extended to also recognize
/// complete short streams that start with a valid major sync and chain cleanly
/// to the end of the buffer.
fn mlp_thd_probe_impl(buf : Bytes, sync : UInt32) -> Int32 {
  let n = buf.length()
  if n < 12 {
    return 0
  }
  let mut valid = 0
  let mut size = 0
  let mut nsubframes = 0
  let mut last_pos = 0
  let mut pos = 0
  while pos + 8 <= n {
    if mlp_be32(buf, pos + 4) == sync {
      if last_pos + size == pos && size > 0 {
        valid = valid + 1 + nsubframes / 8
      }
      nsubframes = 0
      last_pos = pos
      size = (mlp_be16(buf, pos) & 0x0FFFU).reinterpret_as_int() * 2
    } else if pos - last_pos == size && size > 0 {
      let step = (mlp_be16(buf, pos) & 0x0FFFU).reinterpret_as_int() * 2
      if step >= 4 {
        nsubframes = nsubframes + 1
        size = size + step
      }
    }
    pos = pos + 1
  }
  if valid >= 100 {
    return probe_score_max
  }
  // Short-clip support: if the stream starts directly at a major sync and
  // walks access units cleanly to the exact buffer boundary, score above ext.
  if mlp_be32(buf, 4) == sync {
    let mut cur = 0
    let mut units = 0
    let mut ok = true
    while cur < n {
      if cur + 4 > n {
        ok = false
        break
      }
      let au = (mlp_be16(buf, cur) & 0x0FFFU).reinterpret_as_int() * 2
      if au < 4 || cur + au > n {
        ok = false
        break
      }
      cur = cur + au
      units = units + 1
    }
    if ok && units >= 1 && cur == n {
      return probe_score_extension + 1
    }
  }
  0
}

///|
/// `mlp_probe` (`0xF8726FBB`).
pub fn av_mlp_probe(buf : Bytes) -> Int32 {
  mlp_thd_probe_impl(buf, MLP_MAJOR_SYNC)
}

///|
/// `thd_probe` (`0xF8726FBA`).
pub fn av_truehd_probe(buf : Bytes) -> Int32 {
  mlp_thd_probe_impl(buf, TRUEHD_MAJOR_SYNC)
}

///|
fn mlp_open_impl(data : Bytes, truehd : Bool) -> Result[MlpDemux, String] {
  let n = data.length()
  let sync = if truehd { TRUEHD_MAJOR_SYNC } else { MLP_MAJOR_SYNC }
  if n < 12 {
    return Err("mlp: stream too short")
  }
  // Locate the first major sync access unit.
  let mut start = 0
  let mut found = false
  while start + 12 <= n {
    if mlp_be32(data, start + 4) == sync {
      found = true
      break
    }
    let au = @audio_decode.mlp_access_unit_size(data[start:])
    if au >= 4 && start + au <= n {
      start = start + au
    } else {
      start = start + 1
    }
  }
  if !found {
    return Err("mlp: no major sync frame found")
  }
  let rate_bits = if truehd {
    (data[start + 8].to_int() >> 4) & 0x0F
  } else {
    (data[start + 9].to_int() >> 4) & 0x0F
  }
  let mut sample_rate = mlp_samplerate_from_bits(rate_bits)
  let mut au_samples = mlp_au_samples_from_bits(rate_bits)
  let mut channels = 0
  let mut bits_per_sample = 16

  // Decode the first access unit to obtain exact channel count / bit depth.
  let first_au = @audio_decode.mlp_access_unit_size(data[start:])
  if first_au < 12 || start + first_au > n {
    return Err("mlp: invalid first access unit length")
  }
  let probe_dec = @audio_decode.MlpDecoder::new(truehd)
  match probe_dec.decode_packet(data[start:start + first_au].to_owned()) {
    Ok(Some(out)) => {
      sample_rate = out.sample_rate
      channels = out.channels
      bits_per_sample = out.bits
      if out.channels > 0 {
        au_samples = out.samples.length() / out.channels
      }
    }
    Ok(None) => ()
    Err(e) => return Err(e)
  }
  if sample_rate <= 0 {
    return Err("mlp: invalid sample rate")
  }
  if channels <= 0 {
    channels = 2
  }

  let packets : Array[MlpPacket] = []
  let mut pos = start
  let mut pts = 0L
  while pos < n {
    if pos + 4 > n {
      break
    }
    let au = @audio_decode.mlp_access_unit_size(data[pos:])
    if au < 4 || pos + au > n {
      return Err("mlp: invalid access unit length")
    }
    let is_major = pos + 8 <= n && mlp_be32(data, pos + 4) == sync
    packets.push({
      pos: pos.to_int64(),
      size: au,
      pts,
      duration: au_samples,
      is_major_sync: is_major,
    })
    pts = pts + au_samples.to_int64()
    pos = pos + au
  }
  if packets.is_empty() {
    return Err("mlp: no access units found")
  }
  Ok({
    truehd,
    sample_rate,
    channels,
    bits_per_sample,
    access_unit_samples: au_samples,
    packets,
  })
}

///|
/// Open a raw MLP (`.mlp`) stream.
pub fn av_mlp_open(data : Bytes) -> Result[MlpDemux, String] {
  mlp_open_impl(data, false)
}

///|
/// Open a raw TrueHD (`.thd`) stream.
pub fn av_truehd_open(data : Bytes) -> Result[MlpDemux, String] {
  mlp_open_impl(data, true)
}

// ---------------------------------------------------------------------------
// Shorten (shortendec.c: shn_probe + header reader)
// ---------------------------------------------------------------------------

///|
/// Opened raw Shorten (`.shn`) container (`shortendec.c`).
pub(all) struct ShortenDemux {
  version : Int32
  file_type : Int32
  channels : Int32
  block_size : Int32
  sample_rate : Int32
  bits_per_sample : Int32
  data_size : Int32
}

///|
priv struct ShnBitReader {
  data : Bytes
  mut bit_pos : Int32
  total_bits : Int32
}

///|
fn ShnBitReader::read_bit(self : ShnBitReader) -> Int32? {
  if self.bit_pos >= self.total_bits {
    return None
  }
  let byte_idx = self.bit_pos >> 3
  let shift = 7 - (self.bit_pos & 7)
  self.bit_pos = self.bit_pos + 1
  Some((self.data[byte_idx].to_int() >> shift) & 1)
}

///|
fn ShnBitReader::read_bits(self : ShnBitReader, count : Int32) -> UInt32? {
  if count < 0 || count > 31 || self.bit_pos + count > self.total_bits {
    return None
  }
  let mut v = 0U
  for _ in 0..<count {
    match self.read_bit() {
      Some(b) => v = (v << 1) | b.reinterpret_as_uint()
      None => return None
    }
  }
  Some(v)
}

///|
/// `get_ur_golomb_shorten`: count leading zero bits until a 1 bit, then read
/// `k` low bits.
fn ShnBitReader::get_ur_golomb(self : ShnBitReader, k : Int32) -> UInt32? {
  if k < 0 || k > 31 {
    return None
  }
  let mut zeros = 0U
  while true {
    match self.read_bit() {
      Some(1) => break
      Some(_) => {
        zeros = zeros + 1U
        if zeros > 65536U {
          return None
        }
      }
      None => return None
    }
  }
  if k == 0 {
    return Some(zeros)
  }
  match self.read_bits(k) {
    Some(low) => Some((zeros << k) | low)
    None => None
  }
}

///|
fn shn_read_uint(br : ShnBitReader, version : Int32, k_v0 : Int32) -> Int32? {
  let k = if version == 0 {
    k_v0
  } else {
    match br.get_ur_golomb(2) {
      Some(v) => v.reinterpret_as_int()
      None => return None
    }
  }
  if k < 0 || k > 31 {
    return None
  }
  match br.get_ur_golomb(k) {
    Some(v) => Some(v.reinterpret_as_int())
    None => None
  }
}

///|
fn shn_parse_header_with_reader(
  buf : Bytes,
) -> (Int32, Int32, Int32, Int32, ShnBitReader)? {
  if buf.length() < 10 {
    return None
  }
  if buf[0] != b'a' || buf[1] != b'j' || buf[2] != b'k' || buf[3] != b'g' {
    return None
  }
  let version = buf[4].to_int()
  let br : ShnBitReader = {
    data: buf,
    bit_pos: 40,
    total_bits: buf.length() * 8,
  }
  let ftype = match shn_read_uint(br, version, 4) {
    Some(v) => v
    None => return None
  }
  let channels = match shn_read_uint(br, version, 0) {
    Some(v) => v
    None => return None
  }
  let blocksize = if version == 0 {
    256
  } else {
    match shn_read_uint(br, version, 8) {
      Some(v) => v
      None => return None
    }
  }
  if ftype != 2 && ftype != 3 && ftype != 5 {
    return None
  }
  if channels < 1 || channels > 8 {
    return None
  }
  if blocksize < 1 || blocksize > 65535 {
    return None
  }
  Some((version, ftype, channels, blocksize, br))
}

///|
/// `shn_probe` in `libavformat/shortendec.c`.
pub fn av_shorten_probe(buf : Bytes) -> Int32 {
  match shn_parse_header_with_reader(buf) {
    Some(_) => probe_score_extension + 1
    None => 0
  }
}

///|
/// Open a raw Shorten (`.shn`) container, extracting stream parameters from
/// the Shorten header and optional bit-aligned VERBATIM WAV header.
pub fn av_shorten_open(data : Bytes) -> Result[ShortenDemux, String] {
  let (version, file_type, channels, block_size, br) = match
    shn_parse_header_with_reader(data) {
    Some(v) => v
    None => return Err("shorten: invalid Shorten header")
  }
  let mut sample_rate = 44100
  let mut bits_per_sample = if file_type == 2 { 8 } else { 16 }
  let mut ok_header = true
  if version > 0 {
    match shn_read_uint(br, version, 2) {
      Some(_) => ()
      None => ok_header = false
    }
    if ok_header {
      match shn_read_uint(br, version, 0) {
        Some(_) => ()
        None => ok_header = false
      }
    }
    if ok_header {
      match shn_read_uint(br, version, 1) {
        Some(skip) =>
          if skip >= 0 && br.bit_pos + skip * 8 <= br.total_bits {
            br.bit_pos = br.bit_pos + skip * 8
          } else {
            ok_header = false
          }
        None => ok_header = false
      }
    }
  }
  if ok_header {
    match br.get_ur_golomb(2) {
      Some(9U) =>
        match br.get_ur_golomb(5) {
          Some(sz) if sz >= 44U && sz < 16384U => {
            let n = sz.reinterpret_as_int()
            let hdr : Array[Byte] = Array::make(n, b'\x00')
            let mut valid = true
            for i in 0..<n {
              match br.get_ur_golomb(8) {
                Some(b) => hdr[i] = (b & 0xFFU).to_byte()
                None => {
                  valid = false
                  break
                }
              }
            }
            if valid &&
              hdr[0] == b'R' &&
              hdr[1] == b'I' &&
              hdr[2] == b'F' &&
              hdr[3] == b'F' &&
              hdr[8] == b'W' &&
              hdr[9] == b'A' &&
              hdr[10] == b'V' &&
              hdr[11] == b'E' {
              let mut q = 12
              while q + 8 <= n {
                let csz = hdr[q + 4].to_int() |
                  (hdr[q + 5].to_int() << 8) |
                  (hdr[q + 6].to_int() << 16) |
                  (hdr[q + 7].to_int() << 24)
                if hdr[q] == b'f' &&
                  hdr[q + 1] == b'm' &&
                  hdr[q + 2] == b't' &&
                  hdr[q + 3] == b' ' &&
                  q + 24 <= n {
                  let sr = hdr[q + 12].to_int() |
                    (hdr[q + 13].to_int() << 8) |
                    (hdr[q + 14].to_int() << 16) |
                    (hdr[q + 15].to_int() << 24)
                  let bps = hdr[q + 22].to_int() | (hdr[q + 23].to_int() << 8)
                  if sr > 0 {
                    sample_rate = sr
                  }
                  if bps > 0 {
                    bits_per_sample = bps
                  }
                  break
                }
                if csz < 0 {
                  break
                }
                q = q + 8 + csz + (csz & 1)
              }
            }
          }
          _ => ()
        }
      _ => ()
    }
  }
  Ok({
    version,
    file_type,
    channels,
    block_size,
    sample_rate,
    bits_per_sample,
    data_size: data.length(),
  })
}
