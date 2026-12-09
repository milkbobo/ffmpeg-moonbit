// CAF AAC cookie reading moved from libavformat on 2026-12-09.
// Based on FFmpeg n9.0.3 libavformat/cafdec.c, mov_esds.c and isom.c.
// Copyright (c) 2007 Justin Ruggles and (c) 2009 Peter Ross.
// Copyright (c) 2001 Fabrice Bellard, (c) 2002 Francois Revol <revol@free.fr>,
// and (c) 2006 Baptiste Coudurier <baptiste.coudurier@free.fr>.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
/// Read a descriptor bounded by the containing ESDS descriptor.
fn caf_es_descriptor(
  cookie : Bytes,
  offset : Int32,
  end : Int32,
  read_length : (Bytes, Int32, Int32) -> (Int32, Int32)?,
) -> (Int32, Int32, Int32)? {
  guard offset < end else { return None }
  guard read_length(cookie, offset + 1, end) is Some((size, start)) &&
    size <= end - start else {
    return None
  }
  Some((cookie[offset].to_int(), start, start + size))
}

///|
/// The AAC cookie is the body of the ESDS FullBox. Extract its ASC.
pub fn caf_aac_cookie(
  cookie : Bytes,
  read_length : (Bytes, Int32, Int32) -> (Int32, Int32)?,
) -> Bytes? {
  guard caf_es_descriptor(cookie, 4, cookie.length(), read_length)
    is Some((es_tag, es_start, es_end)) &&
    es_tag == 0x03 &&
    es_end - es_start >= 3 else {
    return None
  }
  let flags = cookie[es_start + 2].to_int()
  let mut offset = es_start + 3
  if (flags & 0x80) != 0 {
    offset += 2
  }
  if (flags & 0x40) != 0 {
    guard offset < es_end else { return None }
    offset += 1 + cookie[offset].to_int()
  }
  if (flags & 0x20) != 0 {
    offset += 2
  }
  guard caf_es_descriptor(cookie, offset, es_end, read_length)
    is Some((config_tag, config_start, config_end)) &&
    config_tag == 0x04 &&
    config_end - config_start >= 13 &&
    mp4_aac_object_type(cookie[config_start].to_int()) else {
    return None
  }
  guard caf_es_descriptor(cookie, config_start + 13, config_end, read_length)
    is Some((specific_tag, start, end)) &&
    specific_tag == 0x05 &&
    end > start else {
    return None
  }
  Some(cookie[start:end].to_owned())
}
