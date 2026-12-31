///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn m12_next_start_code(data : Bytes, start : Int32) -> Int32? {
  for i = start; i + 3 < data.length(); i = i + 1 {
    if data[i] == 0 && data[i + 1] == 0 && data[i + 2] == 1 {
      return Some(i)
    }
  }
  None
}

///|
fn m12_picture_is_intra(data : Bytes, pos : Int32) -> Bool {
  // picture_coding_type follows the 10-bit temporal_reference.
  ((data[pos + 5].to_int() >> 3) & 7) == 1
}

///|
/// Whether the first coded picture in a packet is an I picture.
///
/// ```mbt check
/// test {
///   assert_true(@mpeg12_decode.first_picture_is_intra(b"\x00\x00\x01\x00\x00\x08"))
/// }
/// ```
pub fn first_picture_is_intra(data : Bytes) -> Bool {
  for pos = 0; m12_next_start_code(data, pos) is Some(i); pos = i + 4 {
    if data[i + 3] == 0 {
      return i + 5 < data.length() && m12_picture_is_intra(data, i)
    }
  }
  false
}

///|
/// Split an MPEG-1/2 elementary stream into coded pictures in decoding
/// order. Each tuple contains the byte offset, packet data and I-picture
/// flag. Sequence and GOP headers travel with the following picture.
///
/// ```mbt check
/// test {
///   let units = @mpeg12_decode.split_pictures(b"\x00\x00\x01\x00\x00\x08")
///   assert_eq(units.length(), 1)
///   assert_true(units[0].2)
/// }
/// ```
pub fn split_pictures(data : Bytes) -> Array[(Int64, Bytes, Bool)] {
  let out = []
  let mut start = -1
  let mut keyframe = false
  let mut have_picture = false
  for pos = 0; m12_next_start_code(data, pos) is Some(i); pos = i + 4 {
    let code = data[i + 3]
    let picture = code == 0 && i + 5 < data.length()
    if picture || code == 0xB3 || code == 0xB8 {
      if have_picture {
        out.push((start.to_int64(), data[start:i].to_owned(), keyframe))
        start = i
      } else if start < 0 {
        start = i
      }
      have_picture = picture
      keyframe = picture && m12_picture_is_intra(data, i)
    }
  }
  if have_picture {
    out.push((start.to_int64(), data[start:].to_owned(), keyframe))
  }
  out
}

///|
/// Read the first valid sequence's width, height and MPEG-2 flag. The
/// sequence extension supplies the upper size bits and identifies MPEG-2.
///
/// ```mbt check
/// test {
///   assert_true(@mpeg12_decode.sequence_dimensions(b"") is None)
/// }
/// ```
pub fn sequence_dimensions(data : Bytes) -> (Int32, Int32, Bool)? {
  let ctx = m12_ctx_new()
  ctx.set_buf(data)
  for pos = 0; m12_next_start_code(data, pos) is Some(i); pos = i + 4 {
    let code = data[i + 3]
    if ctx.width > 0 && ctx.height > 0 {
      if code == 0xB5 && i + 10 <= data.length() &&
        m12_extension_end(data, i + 4) >= i + 10 && data[i + 4] >> 4 == 1 {
        ctx.gpos = (i + 4) * 8 + 4
        ctx.gsize = m12_extension_end(data, i + 4) * 8
        ctx.decode_sequence_extension()
        break
      }
      if code == 0 || code == 0xB3 || code == 0xB8 || code == 0xB7 {
        break
      }
    } else if code == 0xB3 && i + 12 <= data.length() {
      ctx.gpos = (i + 4) * 8
      ctx.gsize = m12_extension_end(data, i + 4) * 8
      if m12_sequence_header_complete(ctx) {
        ctx.decode_sequence()
      }
    }
  }
  if ctx.width > 0 && ctx.height > 0 {
    Some((ctx.width, ctx.height, ctx.is_mpeg2))
  } else {
    None
  }
}
