// Part of the FFmpeg MPEG-1/2 decoder port (libavcodec/mpeg12dec.c):
// Copyright (c) 2000, 2001 Fabrice Bellard
// Copyright (c) 2002-2013 Michael Niedermayer <michaelni@gmx.at>
///|
/// MPEG-1/2 user-data side information. Caption triplets follow the A/53
/// representation used by FFmpeg's MPEG-2 decoder. Parsing is bounded to the
/// current user-data start-code payload.

///|
fn m12_user_bits(data : Bytes, bit_offset : Int, count : Int) -> Int {
  let mut value = 0
  for i in 0..<count {
    let pos = bit_offset + i
    value = (value << 1) | ((data[pos / 8].to_int() >> (7 - pos % 8)) & 1)
  }
  value
}

///|
fn m12_reverse_byte(value : Int) -> Int {
  let mut result = 0
  for i in 0..<8 { result = (result << 1) | ((value >> i) & 1) }
  result
}

///|
fn M12Ctx::append_caption(self : M12Ctx, format : Int, data : Array[Byte]) -> Unit {
  if data.length() == 0 || self.pending_cc.length() + data.length() > 6000 { return }
  if self.cc_format != 0 && self.cc_format != format { return }
  self.cc_format = format
  for byte in data { self.pending_cc.push(byte) }
}

///|
fn M12Ctx::decode_user_data(self : M12Ctx, data : Bytes) -> Unit {
  let n = data.length()
  if n >= 5 && data[:4] == b"DTG1"[:] {
    let flags = data[4].to_int()
    let offset = if (flags & 0x80) != 0 { 7 } else { 5 }
    if (flags & 0x40) != 0 && offset < n { self.pending_afd = data[offset].to_int() & 15 }
    return
  }
  if n >= 6 && data[:4] == b"JP3D"[:] && data[4].to_int() == 3 {
    self.pending_stereo_3d = match data[5].to_int() & 0x7F {
      3 => "side_by_side"
      4 => "top_bottom"
      8 => "2d"
      0x23 => "side_by_side_quincunx"
      _ => self.pending_stereo_3d
    }
    return
  }
  if n >= 6 && data[:4] == b"GA94"[:] && data[4].to_int() == 3 && (data[5].to_int() & 0x40) != 0 {
    let count = data[5].to_int() & 31
    if count > 0 && n >= 7 + count * 3 {
      let cc : Array[Byte] = []
      for i in 0..<(count * 3) { cc.push(data[7 + i]) }
      self.append_caption(1, cc)
    }
    return
  }
  if n >= 3 && data[0].to_int() == 3 && (data[1].to_int() & 0x7F) == 1 {
    let count = m12_user_bits(data, 16, 5)
    if count == 0 || n * 8 < 21 + count * 26 { return }
    let cc : Array[Byte] = []
    let mut offset = 21
    for _ in 0..<count {
      let field = m12_user_bits(data, offset + 2, 2)
      let a = m12_user_bits(data, offset + 9, 8)
      let b = m12_user_bits(data, offset + 17, 8)
      if field == 0 {
        cc.push(b'\x00'); cc.push(b'\x00'); cc.push(b'\x00')
      } else {
        let which = if self.top_field_first { if field == 2 { 1 } else { 0 } } else { if field == 2 { 0 } else { 1 } }
        cc.push((4 | which).to_byte())
        cc.push(m12_reverse_byte(a).to_byte())
        cc.push(m12_reverse_byte(b).to_byte())
      }
      offset += 26
    }
    self.append_caption(2, cc)
    return
  }
  if n >= 11 && data[0] == b'C' && data[1] == b'C' && data[2].to_int() == 1 && data[3].to_int() == 0xF8 {
    let cc : Array[Byte] = []
    let first_odd = (data[4].to_int() & 0x80) != 0
    let mut i = 5
    while i + 6 <= n && (data[i].to_int() & 0xFE) == 0xFE {
      cc.push((if data[i].to_int() == 0xFF && first_odd { 0xFC } else { 0xFD }).to_byte())
      cc.push(data[i + 1]); cc.push(data[i + 2])
      cc.push((if data[i + 3].to_int() == 0xFF && !first_odd { 0xFC } else { 0xFD }).to_byte())
      cc.push(data[i + 4]); cc.push(data[i + 5])
      i += 6
    }
    self.append_caption(3, cc)
    return
  }
  if n >= 12 && data[0].to_int() == 5 && data[1].to_int() == 2 {
    let mut offset = 8
    let mut kind = data[7].to_int()
    if kind == 5 && n >= offset + 7 { kind = data[offset + 6].to_int(); offset += 7 }
    let cc : Array[Byte] = []
    if kind == 2 && n >= offset + 4 {
      let a = data[offset + 1]
      let b = data[offset + 2]
      cc.push(b'\xfc'); cc.push(a); cc.push(b)
      if data[offset + 3].to_int() == 4 && (a.to_int() & 0x7F) < 32 {
        cc.push(b'\xfc'); cc.push(a); cc.push(b)
      }
    } else if kind == 4 && n >= offset + 5 {
      for j in 0..<2 { cc.push(b'\xfc'); cc.push(data[offset + 1 + j * 2]); cc.push(data[offset + 2 + j * 2]) }
    }
    self.append_caption(4, cc)
  }
}

///|
/// Attach data encountered after the first slice or between two fields to the
/// picture already being reconstructed, without leaking it into the next one.
fn M12Ctx::attach_pending_user_data(self : M12Ctx) -> Unit {
  match self.cur {
    Some(p) => {
      let combined : Array[Byte] = []
      for byte in p.meta.a53_cc { combined.push(byte) }
      for byte in self.pending_cc { combined.push(byte) }
      p.meta = {
        ..p.meta,
        a53_cc: Bytes::from_array(combined),
        afd: if self.pending_afd >= 0 { self.pending_afd } else { p.meta.afd },
        stereo_3d: if self.pending_stereo_3d != "" { self.pending_stereo_3d } else { p.meta.stereo_3d },
      }
      self.pending_cc.clear()
      self.pending_afd = -1
      self.pending_stereo_3d = ""
    }
    None => ()
  }
}
