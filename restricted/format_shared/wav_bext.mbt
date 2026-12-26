// Moved to the restricted format_shared package on 2026-12-08.
///|
/// Broadcast Wave (`bext`) metadata. The layout mirrors FFmpeg 9.0.3
/// `wavdec.c::wav_parse_bext_tag` / `wavenc.c::bwf_write_bext_chunk`:
/// five fixed strings, a 64-bit little-endian time reference, version 1,
/// a 64-byte UMID, 190 reserved bytes and an optional NUL-terminated coding
/// history.
/// Copyright (c) 2001, 2002 Fabrice Bellard
/// Copyright (c) 2009 Daniel Verkamp
/// Copyright (c) 2012 Paul B Mahol
/// Copyright (c) 2013 Daniel Verkamp <daniel@drv.nu>
/// Copyright (c) 2014 Georg Lippitsch <georg.lippitsch@gmx.at>
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
pub(all) struct WavBext {
  description : String
  originator : String
  originator_reference : String
  origination_date : String
  origination_time : String
  time_reference : UInt64
  /// Raw 64-byte UMID; zeros when the file has none.
  umid : Bytes
  coding_history : String
}

///|
pub fn WavBext::new(
  description~ : String = "",
  originator~ : String = "",
  originator_reference~ : String = "",
  origination_date~ : String = "",
  origination_time~ : String = "",
  time_reference~ : UInt64 = 0UL,
  umid~ : Bytes = b"",
  coding_history~ : String = "",
) -> WavBext {
  {
    description,
    originator,
    originator_reference,
    origination_date,
    origination_time,
    time_reference,
    umid,
    coding_history,
  }
}

///|
pub fn wav_bext_u16(data : Bytes, off : Int32) -> Int32 {
  data[off].to_int() | (data[off + 1].to_int() << 8)
}

///|
pub fn wav_bext_u32(data : Bytes, off : Int32) -> Int32 {
  data[off].to_int() |
  (data[off + 1].to_int() << 8) |
  (data[off + 2].to_int() << 16) |
  (data[off + 3].to_int() << 24)
}

///|
pub fn wav_bext_u64(data : Bytes, off : Int32) -> UInt64 {
  let mut v : UInt64 = 0UL
  for i = 0; i < 8; i = i + 1 {
    v = v | (data[off + i].to_uint().to_uint64() << (8 * i))
  }
  v
}

///|
/// Fixed-width, NUL-padded string field.
pub fn wav_bext_string(payload : Bytes, off : Int32, len : Int32) -> String {
  let out : Array[Byte] = []
  for i = 0; i < len; i = i + 1 {
    let b = payload[off + i]
    if b == b'\x00' {
      break
    }
    out.push(b)
  }
  utf8_to_string(out)
}

///|
/// Locate and parse the `bext` chunk of a RIFF/RF64 WAVE file.
pub fn wav_read_bext(data : Bytes) -> WavBext? {
  if data.length() < 12 ||
    data[8] != b'W' ||
    data[9] != b'A' ||
    data[10] != b'V' ||
    data[11] != b'E' {
    return None
  }
  let mut pos = 12
  while pos + 8 <= data.length() {
    let is_bext = data[pos] == b'b' &&
      data[pos + 1] == b'e' &&
      data[pos + 2] == b'x' &&
      data[pos + 3] == b't'
    let size = wav_bext_u32(data, pos + 4)
    let start = pos + 8
    if size < 0 || start + size > data.length() {
      return None
    }
    if is_bext {
      if size < 602 {
        return None
      }
      // 9.0.3: professional coding history rarely exceeds a few KB; a bigger
      // chunk is rejected instead of being read into memory
      if size > 602 + 1024 * 1024 {
        return None
      }
      let payload = data[start:start + size].to_owned()
      let version = wav_bext_u16(payload, 346)
      let umid : Array[Byte] = []
      for i = 0; i < 64; i = i + 1 {
        umid.push(if version >= 1 { payload[348 + i] } else { b'\x00' })
      }
      let coding : Array[Byte] = []
      if size > 602 {
        for i = 602; i < size; i = i + 1 {
          if payload[i] == b'\x00' {
            break
          }
          coding.push(payload[i])
        }
      }
      return Some({
        description: wav_bext_string(payload, 0, 256),
        originator: wav_bext_string(payload, 256, 32),
        originator_reference: wav_bext_string(payload, 288, 32),
        origination_date: wav_bext_string(payload, 320, 10),
        origination_time: wav_bext_string(payload, 330, 8),
        time_reference: wav_bext_u64(payload, 338),
        umid: Bytes::from_array(umid),
        coding_history: utf8_to_string(coding),
      })
    }
    pos = start + size + (size & 1)
  }
  None
}

///|
pub fn wav_bext_push_fixed(dst : Array[Byte], value : String, len : Int32) -> Unit {
  let bytes = utf8_from_string(value)
  for i = 0; i < len; i = i + 1 {
    dst.push(if i < bytes.length() { bytes[i] } else { b'\x00' })
  }
}

///|
pub fn wav_bext_push_u16(dst : Array[Byte], v : Int32) -> Unit {
  dst.push((v & 0xFF).to_byte())
  dst.push(((v >> 8) & 0xFF).to_byte())
}

///|
/// `bext` chunk payload (602 fixed bytes plus the optional coding history)
/// exactly as `bwf_write_bext_chunk` writes it with version 1.
pub fn wav_bext_payload(bext : WavBext) -> Array[Byte] {
  let payload : Array[Byte] = []
  wav_bext_push_fixed(payload, bext.description, 256)
  wav_bext_push_fixed(payload, bext.originator, 32)
  wav_bext_push_fixed(payload, bext.originator_reference, 32)
  wav_bext_push_fixed(payload, bext.origination_date, 10)
  wav_bext_push_fixed(payload, bext.origination_time, 8)
  for i = 0; i < 8; i = i + 1 {
    payload.push(((bext.time_reference >> (8 * i)) & 0xFFUL).to_int().to_byte())
  }
  wav_bext_push_u16(payload, 1) // version 1 (UMID present)
  for i = 0; i < 64; i = i + 1 {
    payload.push(if i < bext.umid.length() { bext.umid[i] } else { b'\x00' })
  }
  for _ in 0..<190 {
    payload.push(b'\x00')
  }
  if bext.coding_history != "" {
    let history = utf8_from_string(bext.coding_history)
    for b in history {
      payload.push(b)
    }
    payload.push(b'\x00')
  }
  payload
}

///|
/// Build the complete `bext` chunk (header, payload and pad byte) exactly as
/// `bwf_write_bext_chunk` does with version 1 and a zero/tagged UMID.
pub fn wav_bext_chunk(bext : WavBext) -> Array[Byte] {
  let payload = wav_bext_payload(bext)
  let out : Array[Byte] = []
  for c in "bext" {
    out.push(c.to_int().to_byte())
  }
  for i = 0; i < 4; i = i + 1 {
    out.push(((payload.length() >> (8 * i)) & 0xFF).to_byte())
  }
  for b in payload {
    out.push(b)
  }
  if (payload.length() & 1) != 0 {
    out.push(b'\x00')
  }
  out
}

///|
fn wav_bext_hex_char(v : Int32) -> Char {
  if v < 10 {
    (48 + v).unsafe_to_char()
  } else {
    (55 + v).unsafe_to_char()
  }
}

///|
/// Format the 64-byte UMID the way FFmpeg's `wav_parse_bext_tag` does for the
/// `umid` metadata value: `0x` plus uppercase hex, 32 bytes for a basic UMID
/// (the last 32 bytes all zero) or 64 bytes for an extended UMID.
pub fn wav_bext_umid_hex(umid : Bytes) -> String {
  let mut basic = true
  let mut i = 32
  while i < 64 {
    let byte = if i < umid.length() { umid[i] } else { b'\x00' }
    if byte != b'\x00' {
      basic = false
    }
    i = i + 1
  }
  let n = if basic { 32 } else { 64 }
  let chars : Array[Char] = ['0', 'x']
  let mut j = 0
  while j < n {
    let byte = if j < umid.length() { umid[j] } else { b'\x00' }
    let v = byte.to_int()
    chars.push(wav_bext_hex_char((v >> 4) & 0x0F))
    chars.push(wav_bext_hex_char(v & 0x0F))
    j = j + 1
  }
  String::from_array(chars[:])
}

///|
/// Parse a `0x`-prefixed or bare hex UMID of 1 to 64 bytes, right-padded
/// with zeros to the 64-byte `bext` UMID field.
pub fn wav_bext_umid_from_hex(text : String) -> Result[Bytes, String] {
  let trimmed = text.trim()
  let body = if trimmed.has_prefix("0x") || trimmed.has_prefix("0X") {
    trimmed[2:].to_owned()
  } else {
    trimmed.to_owned()
  }
  let nibbles : Array[Int32] = []
  for c in body {
    let v = if c >= '0' && c <= '9' {
      c.to_int() - 48
    } else if c >= 'a' && c <= 'f' {
      c.to_int() - 87
    } else if c >= 'A' && c <= 'F' {
      c.to_int() - 55
    } else {
      return Err("EINVAL: UMID contains non-hex characters")
    }
    nibbles.push(v)
  }
  if nibbles.length() == 0 ||
    nibbles.length() % 2 != 0 ||
    nibbles.length() > 128 {
    return Err("EINVAL: UMID must be 1-64 bytes of hex digits")
  }
  let out : Array[Byte] = []
  let mut i = 0
  while i < nibbles.length() {
    out.push(((nibbles[i] << 4) | nibbles[i + 1]).to_byte())
    i = i + 2
  }
  while out.length() < 64 {
    out.push(b'\x00')
  }
  Ok(Bytes::from_array(out))
}

///|
/// Decimal rendering of `time_reference` (the `wavdec.c` metadata value).
pub fn wav_bext_time_reference_string(v : UInt64) -> String {
  if v == 0UL {
    return "0"
  }
  let digits : Array[Char] = []
  let mut n = v
  while n > 0UL {
    let digit = (n % 10UL).to_int()
    digits.push((48 + digit).unsafe_to_char())
    n = n / 10UL
  }
  let out : Array[Char] = []
  let mut i = digits.length() - 1
  while i >= 0 {
    out.push(digits[i])
    i = i - 1
  }
  String::from_array(out[:])
}

///|
/// Parse a non-negative decimal UInt64 (`0..18446744073709551615`).
pub fn wav_bext_time_reference_parse(text : String) -> Result[UInt64, String] {
  let trimmed = text.trim()
  if trimmed.is_empty() {
    return Err("EINVAL: empty time_reference")
  }
  let mut v = 0UL
  for c in trimmed {
    if c < '0' || c > '9' {
      return Err("EINVAL: time_reference must be a decimal UInt64")
    }
    let d = (c.to_int() - 48).to_uint64()
    if v > (18446744073709551615UL - d) / 10UL {
      return Err("EINVAL: time_reference out of range")
    }
    v = v * 10UL + d
  }
  Ok(v)
}

///|
/// Insert, replace or remove (`None`) the RIFF/RF64 `bext` chunk of a WAV
/// file. A new chunk goes right after `fmt ` (matching the muxer order);
/// all other chunks, audio data and the RIFF/RF64 sizes are preserved. When
/// no `bext` exists and `None` is requested, the input is returned unchanged.
pub fn wav_set_bext(file : Bytes, bext : WavBext?) -> Result[Bytes, String] {
  let chunks = match wav_tags_chunks(file) {
    Some(c) => c
    None => return Err("EINVAL: not a RIFF/WAVE file")
  }
  let rf64 = wav_tags_fourcc(file, 0) == "RF64"
  let kept : Array[WavTagsChunk] = []
  let mut had_bext = false
  for chunk in chunks {
    if chunk.id == "bext" {
      had_bext = true
    } else {
      kept.push(chunk)
    }
  }
  match bext {
    None =>
      if !had_bext {
        Ok(file)
      } else {
        Ok(wav_tags_assemble(file, kept, rf64))
      }
    Some(b) => {
      let chunk : WavTagsChunk = {
        id: "bext",
        body: Bytes::from_array(wav_bext_payload(b)),
      }
      let ordered : Array[WavTagsChunk] = []
      let mut inserted = false
      for c in kept {
        ordered.push(c)
        if !inserted && c.id == "fmt " {
          ordered.push(chunk)
          inserted = true
        }
      }
      if !inserted {
        let with_bext : Array[WavTagsChunk] = [chunk]
        for c in ordered {
          with_bext.push(c)
        }
        return Ok(wav_tags_assemble(file, with_bext, rf64))
      }
      Ok(wav_tags_assemble(file, ordered, rf64))
    }
  }
}
