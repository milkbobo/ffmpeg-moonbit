// CENC track defaults and per-sample auxiliary metadata from FFmpeg mov.c.
// Copyright (c) 2001 Fabrice Bellard and (c) 2009 Baptiste Coudurier.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
pub struct MovCencDefaults {
  pattern : (Int32, Int32)?
  per_sample_iv_size : Int32
  constant_iv : FixedArray[Byte]?
}

///|
/// Parse the fields of a tenc full box using the container's byte reader.
pub fn mov_cenc_read_defaults(read_byte : () -> Int32) -> MovCencDefaults {
  let version = read_byte()
  for _ in 0..<4 {
    ignore(read_byte()) // flags and reserved byte
  }
  let raw_pattern = read_byte()
  let pattern = if version > 0 {
    Some((raw_pattern >> 4, raw_pattern & 0xF))
  } else {
    None
  }
  let is_protected = read_byte()
  let per_sample_iv_size = read_byte()
  for _ in 0..<16 {
    ignore(read_byte()) // default key ID
  }
  let constant_iv = if is_protected != 0 && per_sample_iv_size == 0 {
    let size = read_byte().min(16)
    let iv = FixedArray::make(16, b'\x00')
    for i in 0..<size {
      iv[i] = read_byte().to_byte()
    }
    Some(iv)
  } else {
    None
  }
  { pattern, per_sample_iv_size, constant_iv, }
}

///|
/// Parse one IV and its optional subsample list.
pub fn mov_cenc_read_sample(
  per_iv : Int32,
  use_subsamples : Bool,
  read_byte : () -> Int32,
  read_be16 : () -> Int32,
  read_be32 : () -> Int32,
  at_eof : () -> Bool,
) -> Result[MovEncSample, String] {
  guard per_iv >= 0 && per_iv <= 16 else {
    return Err("invalid CENC per-sample IV size")
  }
  let iv = FixedArray::make(16, b'\x00')
  for i in 0..<per_iv {
    iv[i] = read_byte().to_byte()
  }
  let subsamples : Array[MovSubSample] = []
  if use_subsamples {
    let count = read_be16()
    for _ in 0..<count {
      if at_eof() {
        return Err("EOF in senc subsamples")
      }
      let bytes_of_clear = read_be16()
      let bytes_of_protected = read_be32()
      subsamples.push({ bytes_of_clear, bytes_of_protected, })
    }
  }
  Ok({ iv, subsamples, })
}

///|
/// Parse the default size and optional individual sizes from a saiz full box.
pub fn mov_cenc_read_aux_sizes(
  read_byte : () -> UInt32,
  read_be24 : () -> UInt32,
  read_be32 : () -> UInt32,
  at_eof : () -> Bool,
) -> Result[(Int32, Int32, Array[UInt32]), String] {
  ignore(read_byte()) // version
  let flags = read_be24()
  if (flags & 1U) != 0U {
    ignore(read_be32()) // aux_info_type
    ignore(read_be32()) // aux_info_type_parameter
  }
  let default_size = read_byte().reinterpret_as_int()
  let count = read_be32().reinterpret_as_int()
  let sizes : Array[UInt32] = []
  if default_size == 0 {
    guard count > 0 else { return Err("saiz without sizes") }
    for _ in 0..<count {
      guard !at_eof() else { return Err("EOF in saiz") }
      sizes.push(read_byte())
    }
  }
  Ok((default_size, count, sizes))
}

///|
/// Parse the unadjusted chunk offsets from a saio full box.
pub fn mov_cenc_read_aux_offsets(
  read_byte : () -> UInt32,
  read_be24 : () -> UInt32,
  read_be32 : () -> UInt32,
  read_be64 : () -> UInt64,
  at_eof : () -> Bool,
) -> Result[Array[Int64], String] {
  let version = read_byte()
  let flags = read_be24()
  if (flags & 1U) != 0U {
    ignore(read_be32()) // aux_info_type
    ignore(read_be32()) // aux_info_type_parameter
  }
  let count = read_be32().reinterpret_as_int()
  let offsets : Array[Int64] = []
  for _ in 0..<count {
    if at_eof() {
      return Err("EOF in saio")
    }
    offsets.push(
      if version == 0U {
        read_be32().to_int64()
      } else {
        read_be64().reinterpret_as_int64()
      },
    )
  }
  guard !at_eof() else { return Err("EOF in saio") }
  Ok(offsets)
}
