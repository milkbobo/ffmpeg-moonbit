// Moved to pending_review/format_decode on 2026-12-08.
///|
/// MoonBit port of FFmpeg 9.0.3 `libavformat/aadec.c` (Audible AA audiobook
/// container with 16-round TEA key derivation and stream decryption, chapter
/// table, metadata dictionary, MP3 `mp332` and SIPR `acelp85`/`acelp16`).
///
/// Copyright (c) 2015 Vesselin Bontchev
/// Copyright (c) 2001-2014, Jim Teeuwen
/// Copyright (c) 2015 Vesselin Bontchev (libavutil/tea.c, LGPL-2.1-or-later)
///
/// Header parsing is borrowed from the jteeuwen/audible project and keeps its
/// BSD-style terms:
///
/// Redistribution and use in source and binary forms, with or without modification,
/// are permitted provided that the following conditions are met:
///
/// 1. Redistributions of source code must retain the above copyright notice, this
///    list of conditions and the following disclaimer.
///
/// THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND
/// ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED
/// WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
/// DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE FOR
/// ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES
/// (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES;
/// LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON
/// ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
/// (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS
/// SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
///
/// The rest of the FFmpeg code (including the TEA usage) is LGPL-2.1-or-later;
/// this port keeps that license. Distributed WITHOUT ANY WARRANTY.

///|
pub struct AaChapter {
  index : Int32
  start_ms : Int64
  end_ms : Int64
}

///|
pub struct AaPacket {
  data : Bytes
  pts : Int64
}

///|
pub struct AaDemux {
  codec : String
  codec_name : String
  sample_rate : Int32
  channels : Int32
  bit_rate : Int32
  block_align : Int32
  duration : Int64
  file_key : Bytes
  metadata : Array[(String, String)]
  chapters : Array[AaChapter]
  packets : Array[AaPacket]
}

///|
fn aa_be32(data : Bytes, off : Int32) -> UInt32 {
  (data[off].to_uint() << 24) |
  (data[off + 1].to_uint() << 16) |
  (data[off + 2].to_uint() << 8) |
  data[off + 3].to_uint()
}

///|
fn aa_put_be32(buf : FixedArray[Byte], off : Int32, v : UInt32) -> Unit {
  buf[off] = ((v >> 24) & 0xffU).to_byte()
  buf[off + 1] = ((v >> 16) & 0xffU).to_byte()
  buf[off + 2] = ((v >> 8) & 0xffU).to_byte()
  buf[off + 3] = (v & 0xffU).to_byte()
}

///|
fn aa_default_fixed_key() -> Bytes {
  // Default `aa_fixed_key` from `aadec.c`: 77214d4b196a87cd520045fd2a51d673
  b"\x77\x21\x4d\x4b\x19\x6a\x87\xcd\x52\x00\x45\xfd\x2a\x51\xd6\x73"
}

///|
/// 16-round TEA ECB block transform (`libavutil/tea.c`, `rounds = 16` => 8 cycles).
fn aa_tea_crypt_inplace(
  key : Bytes,
  buf : FixedArray[Byte],
  n_blocks : Int32,
  decrypt : Bool,
) -> Unit {
  let k0 = aa_be32(key, 0)
  let k1 = aa_be32(key, 4)
  let k2 = aa_be32(key, 8)
  let k3 = aa_be32(key, 12)
  let delta : UInt32 = 0x9E3779B9U
  for b = 0; b < n_blocks; b = b + 1 {
    let off = b * 8
    let mut v0 = (buf[off].to_uint() << 24) |
      (buf[off + 1].to_uint() << 16) |
      (buf[off + 2].to_uint() << 8) |
      buf[off + 3].to_uint()
    let mut v1 = (buf[off + 4].to_uint() << 24) |
      (buf[off + 5].to_uint() << 16) |
      (buf[off + 6].to_uint() << 8) |
      buf[off + 7].to_uint()
    if decrypt {
      let mut sum = delta * 8U
      for _i = 0; _i < 8; _i = _i + 1 {
        v1 = v1 - (((v0 << 4) + k2) ^ (v0 + sum) ^ ((v0 >> 5) + k3))
        v0 = v0 - (((v1 << 4) + k0) ^ (v1 + sum) ^ ((v1 >> 5) + k1))
        sum = sum - delta
      }
    } else {
      let mut sum = 0U
      for _i = 0; _i < 8; _i = _i + 1 {
        sum = sum + delta
        v0 = v0 + (((v1 << 4) + k0) ^ (v1 + sum) ^ ((v1 >> 5) + k1))
        v1 = v1 + (((v0 << 4) + k2) ^ (v0 + sum) ^ ((v0 >> 5) + k3))
      }
    }
    aa_put_be32(buf, off, v0)
    aa_put_be32(buf, off + 4, v1)
  }
}

///|
fn aa_read_ascii(data : Bytes, off : Int32, len : Int32) -> String {
  let chars : Array[Char] = []
  let mut i = 0
  while i < len && off + i < data.length() {
    let b = data[off + i].to_int()
    if b == 0 {
      break
    }
    chars.push(b.unsafe_to_char())
    i += 1
  }
  String::from_array(chars)
}

///|
fn aa_parse_u32_decimal(s : String) -> UInt32 {
  let mut i = 0
  let n = s.length()
  while i < n && (s[i] == ' ' || s[i] == '\t') {
    i += 1
  }
  let mut acc : UInt64 = 0UL
  while i < n {
    let c = s[i].to_int()
    if c < '0'.to_int() || c > '9'.to_int() {
      break
    }
    acc = acc * 10UL + (c - '0'.to_int()).to_uint64()
    i += 1
  }
  acc.to_uint()
}

///|
fn aa_parse_header_key(val : String) -> Result[Bytes, String] {
  let parts : Array[UInt32] = []
  let n = val.length()
  let mut i = 0
  while i < n && parts.length() < 4 {
    while i < n && (val[i] == ' ' || val[i] == '\t') {
      i += 1
    }
    if i >= n {
      break
    }
    let mut acc : UInt64 = 0UL
    let mut digits = 0
    while i < n {
      let c = val[i].to_int()
      if c < '0'.to_int() || c > '9'.to_int() {
        break
      }
      acc = acc * 10UL + (c - '0'.to_int()).to_uint64()
      digits += 1
      i += 1
    }
    if digits == 0 {
      return Err("aa: malformed HeaderKey")
    }
    parts.push(acc.to_uint())
  }
  if parts.length() != 4 {
    return Err("aa: HeaderKey must have 4 uint32 parts")
  }
  let out = FixedArray::make(16, b'\x00')
  for idx = 0; idx < 4; idx = idx + 1 {
    aa_put_be32(out, idx * 4, parts[idx])
  }
  Ok(Bytes::from_array(out))
}

///|
/// Probe an Audible AA file (`aadec.c: aa_probe`).
pub fn av_aa_probe(data : Bytes) -> Int32 {
  if data.length() < 8 {
    return 0
  }
  // AA_MAGIC = 1469084982 (0x57907536)
  if aa_be32(data, 4) == 0x57907536U {
    probe_score_max / 2
  } else {
    0
  }
}

///|
/// Open and demux an Audible AA audiobook (`aadec.c`).
pub fn av_aa_open(
  data : Bytes,
  fixed_key~ : Bytes? = None,
) -> Result[AaDemux, String] {
  let n = data.length()
  if n < 16 || av_aa_probe(data) == 0 {
    return Err("aa: invalid magic")
  }
  let fkey = match fixed_key {
    Some(k) => k
    None => aa_default_fixed_key()
  }
  if fkey.length() != 16 {
    return Err("aa: fixed_key must be 16 bytes")
  }
  let toc_size = aa_be32(data, 8).reinterpret_as_int()
  if toc_size < 2 || toc_size > 16 {
    return Err("aa: invalid TOC size")
  }
  let mut pos = 16
  if pos + toc_size * 12 + 28 > n {
    return Err("aa: truncated TOC")
  }
  let toc_offsets : Array[Int32] = []
  let toc_sizes : Array[Int32] = []
  for _i = 0; _i < toc_size; _i = _i + 1 {
    toc_offsets.push(aa_be32(data, pos + 4).reinterpret_as_int())
    toc_sizes.push(aa_be32(data, pos + 8).reinterpret_as_int())
    pos += 12
  }
  pos += 24 // header termination block
  let npairs = aa_be32(data, pos).reinterpret_as_int()
  pos += 4
  if npairs < 0 || npairs > 128 {
    return Err("aa: invalid dictionary entry count")
  }

  let mut codec_name = ""
  let mut header_seed : UInt32 = 0U
  let mut header_key = Bytes::make(16, b'\x00')
  let metadata : Array[(String, String)] = []
  for _i = 0; _i < npairs; _i = _i + 1 {
    if pos + 9 > n {
      return Err("aa: truncated dictionary entry")
    }
    let nkey = aa_be32(data, pos + 1).reinterpret_as_int()
    let nval = aa_be32(data, pos + 5).reinterpret_as_int()
    pos += 9
    if nkey < 0 || nval < 0 || pos + nkey + nval > n {
      return Err("aa: dictionary string out of bounds")
    }
    let key = aa_read_ascii(data, pos, nkey)
    pos += nkey
    let val = aa_read_ascii(data, pos, nval)
    pos += nval
    if key == "codec" {
      codec_name = val
    } else if key == "HeaderSeed" {
      header_seed = aa_parse_u32_decimal(val)
    } else if key == "HeaderKey" {
      match aa_parse_header_key(val) {
        Ok(hk) => header_key = hk
        Err(e) => return Err(e)
      }
    } else {
      metadata.push((key, val))
    }
  }

  let (codec, codec_second_size, sample_rate, channels, bit_rate, block_align) = match
    codec_name {
    "mp332" => ("mp3", 3982, 22050, 1, 32000, 0)
    "acelp85" => ("sipr", 1045, 8500, 1, 8500, 19)
    "acelp16" => ("sipr", 2000, 16000, 1, 16000, 20)
    _ => return Err("aa: unsupported codec")
  }

  // Derive 16-byte file_key via TEA16 encrypt of [header_seed + 0..5]
  let seed_buf = FixedArray::make(24, b'\x00')
  for i = 0; i < 6; i = i + 1 {
    aa_put_be32(seed_buf, i * 4, header_seed + i.reinterpret_as_uint())
  }
  aa_tea_crypt_inplace(fkey, seed_buf, 3, false)
  let fkey_arr = FixedArray::make(16, b'\x00')
  for i = 0; i < 16; i = i + 1 {
    fkey_arr[i] = (seed_buf[2 + i].to_int() ^ header_key[i].to_int()).to_byte()
  }
  let file_key = Bytes::from_array(fkey_arr)

  // Locate largest TOC entry starting at index 1
  let mut largest_idx = -1
  let mut largest_size = -1
  for i = 1; i < toc_size; i = i + 1 {
    if toc_sizes[i] > largest_size {
      largest_size = toc_sizes[i]
      largest_idx = i
    }
  }
  if largest_idx < 0 || largest_size <= 0 {
    return Err("aa: missing audio TOC entry")
  }
  let content_start = toc_offsets[largest_idx]
  let content_end = content_start + largest_size
  if content_start < 0 || content_end > n {
    return Err("aa: audio content out of bounds")
  }

  // Parse chapter headers and decrypt audio payload
  let chapters : Array[AaChapter] = []
  let decrypted_all : Array[Byte] = []
  let mut cur = content_start
  let mut ch_idx = 0
  let mut cum_bytes = 0L
  while cur + 8 <= content_end {
    let ch_size = aa_be32(data, cur).reinterpret_as_int()
    if ch_size <= 0 {
      break
    }
    cur += 8 // chapter_size + chapter_offset
    if cur + ch_size > content_end {
      return Err("aa: truncated chapter payload")
    }
    let start_ms = cum_bytes * 8000L / bit_rate.to_int64()
    let end_ms = (cum_bytes + ch_size.to_int64()) * 8000L / bit_rate.to_int64()
    chapters.push({ index: ch_idx, start_ms, end_ms, })
    ch_idx += 1
    cum_bytes += ch_size.to_int64()

    let mut rem = ch_size
    while rem > 0 {
      let blk = if rem >= codec_second_size { codec_second_size } else { rem }
      let tmp = FixedArray::makei(blk, i => data[cur + i])
      // Trailing bytes beyond multiple of 8 remain unencrypted (aadec.c:271)
      aa_tea_crypt_inplace(file_key, tmp, blk / 8, true)
      for i = 0; i < blk; i = i + 1 {
        decrypted_all.push(tmp[i])
      }
      cur += blk
      rem -= blk
    }
  }

  let decrypted = Bytes::from_array(decrypted_all)
  let packets : Array[AaPacket] = []
  let mut final_sr = sample_rate
  let mut final_ch = channels
  if codec == "mp3" {
    match av_mp3_open(decrypted) {
      Ok(track) => {
        if track.sample_rate > 0 {
          final_sr = track.sample_rate
        }
        if track.channels > 0 {
          final_ch = track.channels
        }
        for f in track.frames {
          let start = f.pos.to_int()
          packets.push({
            data: Bytes::makei(f.size, i => decrypted[start + i]),
            pts: f.pts,
          })
        }
      }
      Err(_) => {
        let mut off = 0
        let mut pts = 0L
        while off < decrypted.length() {
          let sz = if decrypted.length() - off < 104 {
            decrypted.length() - off
          } else {
            104
          }
          packets.push({ data: Bytes::makei(sz, i => decrypted[off + i]), pts, })
          off += sz
          pts += 1L
        }
      }
    }
  } else {
    // SIPR (acelp85: block_align=19, acelp16: block_align=20)
    let mut off = 0
    let mut pts = 0L
    let frame_samples = if block_align == 20 { 320L } else { 160L }
    while off + block_align <= decrypted.length() {
      packets.push({
        data: Bytes::makei(block_align, i => decrypted[off + i]),
        pts,
      })
      off += block_align
      pts += frame_samples
    }
  }

  let duration = if final_sr > 0 && bit_rate > 0 {
    cum_bytes * 8L * final_sr.to_int64() / bit_rate.to_int64()
  } else {
    0L
  }

  Ok({
    codec,
    codec_name,
    sample_rate: final_sr,
    channels: final_ch,
    bit_rate,
    block_align,
    duration,
    file_key,
    metadata,
    chapters,
    packets,
  })
}
