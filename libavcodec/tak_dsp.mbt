///|
/// Scalar TAK decorrelation helpers. All arithmetic wraps to 32 bits and
/// filter/residue storage truncates to signed 16-bit, as in the C DSP.

///|
fn tak_i16(value : Int32) -> Int32 {
  let low = value & 0xFFFF
  if low >= 0x8000 {
    low - 0x10000
  } else {
    low
  }
}

///|
fn tak_add(a : Int32, b : Int32) -> Int32 {
  (a.reinterpret_as_uint() + b.reinterpret_as_uint()).reinterpret_as_int()
}

///|
fn tak_sub(a : Int32, b : Int32) -> Int32 {
  (a.reinterpret_as_uint() - b.reinterpret_as_uint()).reinterpret_as_int()
}

///|
fn tak_clip_intp2(value : Int32, bits : Int32) -> Int32 {
  let bound = 1 << bits
  value.clamp(min=-bound, max=bound - 1)
}

///|
fn tak_scalar_signed(
  residues : Array[Int32],
  filter : Array[Int32],
  residue_off : Int32,
  filter_off : Int32,
  length : Int32,
) -> Int32 {
  let mut sum = 0U
  for i in 0..<length {
    let product = tak_i16(residues[residue_off + i]) *
      tak_i16(filter[filter_off + i])
    sum = sum + product.reinterpret_as_uint()
  }
  sum.reinterpret_as_int()
}

///|
fn tak_decorrelate_ls(
  p1 : Array[Int32],
  p2 : Array[Int32],
  off : Int32,
  length : Int32,
) -> Unit {
  for i in 0..<length {
    p2[off + i] = tak_add(p1[off + i], p2[off + i])
  }
}

///|
fn tak_decorrelate_sr(
  p1 : Array[Int32],
  p2 : Array[Int32],
  off : Int32,
  length : Int32,
) -> Unit {
  for i in 0..<length {
    p1[off + i] = tak_sub(p2[off + i], p1[off + i])
  }
}

///|
fn tak_decorrelate_sm(
  p1 : Array[Int32],
  p2 : Array[Int32],
  off : Int32,
  length : Int32,
) -> Unit {
  for i in 0..<length {
    let a = tak_sub(
      p1[off + i].reinterpret_as_uint().reinterpret_as_int(),
      p2[off + i] >> 1,
    )
    p1[off + i] = a
    p2[off + i] = tak_add(a, p2[off + i])
  }
}

///|
fn tak_decorrelate_sf(
  p1 : Array[Int32],
  p2 : Array[Int32],
  off : Int32,
  length : Int32,
  dshift : Int32,
  dfactor : Int32,
) -> Unit {
  for i in 0..<length {
    let shifted = (p2[off + i] >> dshift).reinterpret_as_uint()
    let scaled = dfactor.reinterpret_as_uint() * shifted + 128U
    let reconstructed = ((scaled.reinterpret_as_int() >> 8).reinterpret_as_uint() <<
    dshift).reinterpret_as_int()
    p1[off + i] = tak_sub(reconstructed, p1[off + i])
  }
}
