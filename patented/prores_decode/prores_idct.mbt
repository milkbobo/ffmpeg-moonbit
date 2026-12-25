///|
/// MoonBit port of the ProRes IDCT from FFmpeg 9.0.3
/// `libavcodec/proresdsp.c`, `libavcodec/proresdsp.h`,
/// `libavcodec/simple_idct_template.c` and `libavcodec/proresdata.c`
/// (LGPL-2.1-or-later).
/// Copyright (c) 2010-2011 Maxim Poliakovski, Elvis Presley, Michael Niedermayer.
/// Distributed without warranty, including implied merchantability or
/// fitness for a particular purpose. See LICENSE.md.
///
/// The 10-bit and 12-bit ProRes inverse transforms keep FFmpeg's 32-bit
/// wrapping arithmetic and 16-bit intermediate block precision, so the
/// output pixels match the C implementation bit for bit.

///|
fn pr_wrap_s16(x : Int32) -> Int32 {
  Int16::from_int(x).to_int()
}

///|
fn pr_scan_progressive() -> FixedArray[Int32] {
  [
    0, 1, 8, 9, 2, 3, 10, 11, 16, 17, 24, 25, 18, 19, 26, 27, 4, 5, 12, 20, 13, 6,
    7, 14, 21, 28, 29, 22, 15, 23, 30, 31, 32, 33, 40, 48, 41, 34, 35, 42, 49, 56,
    57, 50, 43, 36, 37, 44, 51, 58, 59, 52, 45, 38, 39, 46, 53, 60, 61, 54, 47, 55,
    62, 63,
  ]
}

///|
fn pr_scan_interlaced() -> FixedArray[Int32] {
  [
    0, 8, 1, 9, 16, 24, 17, 25, 2, 10, 3, 11, 18, 26, 19, 27, 32, 40, 33, 34, 41,
    48, 56, 49, 42, 35, 43, 50, 57, 58, 51, 59, 4, 12, 5, 6, 13, 20, 28, 21, 14,
    7, 15, 22, 29, 36, 44, 37, 30, 23, 31, 38, 45, 52, 60, 53, 46, 39, 47, 54, 61,
    62, 55, 63,
  ]
}

///|
/// `idctRowCondDC_*` from `simple_idct_template.c`: one 8-point row.
fn pr_idct_row(
  block : FixedArray[Int16],
  base : Int32,
  bit_depth : Int32,
) -> Unit {
  let mut dc_only = true
  for i in 1..<8 {
    if block[(base + i).to_int()] != Int16::from_int(0) {
      dc_only = false
    }
  }
  if dc_only {
    // Both variants reduce to ((row[0] + 1) >> 1) & 0xffff.
    let temp = pr_wrap_s16((block[base.to_int()].to_int() + 1) >> 1)
    for i in 0..<8 {
      block[(base + i).to_int()] = Int16::from_int(temp)
    }
    return
  }
  let w1 : Int32 = if bit_depth == 10 { 22725 } else { 45451 }
  let w2 : Int32 = if bit_depth == 10 { 21407 } else { 42813 }
  let w3 : Int32 = if bit_depth == 10 { 19265 } else { 38531 }
  let w4 : Int32 = if bit_depth == 10 { 16384 } else { 32767 }
  let w5 : Int32 = if bit_depth == 10 { 12873 } else { 25746 }
  let w6 : Int32 = if bit_depth == 10 { 8867 } else { 17734 }
  let w7 : Int32 = if bit_depth == 10 { 4520 } else { 9041 }
  let row_shift : Int32 = if bit_depth == 10 { 13 } else { 16 }
  let extra_shift : Int32 = if bit_depth == 10 { 2 } else { 0 }
  let r0 = block[base.to_int()].to_int()
  let r1 = block[(base + 1).to_int()].to_int()
  let r2 = block[(base + 2).to_int()].to_int()
  let r3 = block[(base + 3).to_int()].to_int()
  let r4 = block[(base + 4).to_int()].to_int()
  let r5 = block[(base + 5).to_int()].to_int()
  let r6 = block[(base + 6).to_int()].to_int()
  let r7 = block[(base + 7).to_int()].to_int()
  let mut a0 = w4 * r0 + (1 << (row_shift + extra_shift - 1))
  let mut a1 = a0
  let mut a2 = a0
  let mut a3 = a0
  a0 = a0 + w2 * r2
  a1 = a1 + w6 * r2
  a2 = a2 - w6 * r2
  a3 = a3 - w2 * r2
  let mut b0 = w1 * r1 + w3 * r3
  let mut b1 = w3 * r1 - w7 * r3
  let mut b2 = w5 * r1 - w1 * r3
  let mut b3 = w7 * r1 - w5 * r3
  if (r4 | r5 | r6 | r7) != 0 {
    a0 = a0 + w4 * r4 + w6 * r6
    a1 = a1 - w4 * r4 - w2 * r6
    a2 = a2 - w4 * r4 + w2 * r6
    a3 = a3 + w4 * r4 - w6 * r6
    b0 = b0 + w5 * r5 + w7 * r7
    b1 = b1 - w1 * r5 - w5 * r7
    b2 = b2 + w7 * r5 + w3 * r7
    b3 = b3 + w3 * r5 - w1 * r7
  }
  let shift = row_shift + extra_shift
  block[base.to_int()] = Int16::from_int((a0 + b0) >> shift)
  block[(base + 7).to_int()] = Int16::from_int((a0 - b0) >> shift)
  block[(base + 1).to_int()] = Int16::from_int((a1 + b1) >> shift)
  block[(base + 6).to_int()] = Int16::from_int((a1 - b1) >> shift)
  block[(base + 2).to_int()] = Int16::from_int((a2 + b2) >> shift)
  block[(base + 5).to_int()] = Int16::from_int((a2 - b2) >> shift)
  block[(base + 3).to_int()] = Int16::from_int((a3 + b3) >> shift)
  block[(base + 4).to_int()] = Int16::from_int((a3 - b3) >> shift)
}

///|
/// `IDCT_COLS` / `idctSparseCol_*` from `simple_idct_template.c`: one 8-point
/// column. `col` is the index of column 0 within the 64-coefficient block.
fn pr_idct_col(
  block : FixedArray[Int16],
  col : Int32,
  bit_depth : Int32,
) -> Unit {
  let w1 : Int32 = if bit_depth == 10 { 22725 } else { 45451 }
  let w2 : Int32 = if bit_depth == 10 { 21407 } else { 42813 }
  let w3 : Int32 = if bit_depth == 10 { 19265 } else { 38531 }
  let w4 : Int32 = if bit_depth == 10 { 16384 } else { 32767 }
  let w5 : Int32 = if bit_depth == 10 { 12873 } else { 25746 }
  let w6 : Int32 = if bit_depth == 10 { 8867 } else { 17734 }
  let w7 : Int32 = if bit_depth == 10 { 4520 } else { 9041 }
  let col_shift : Int32 = if bit_depth == 10 { 18 } else { 17 }
  let c0 = block[col.to_int()].to_int()
  let c1 = block[(col + 8).to_int()].to_int()
  let c2 = block[(col + 16).to_int()].to_int()
  let c3 = block[(col + 24).to_int()].to_int()
  let c4 = block[(col + 32).to_int()].to_int()
  let c5 = block[(col + 40).to_int()].to_int()
  let c6 = block[(col + 48).to_int()].to_int()
  let c7 = block[(col + 56).to_int()].to_int()
  let bias = (1 << (col_shift - 1)) / w4
  let mut a0 = w4 * (c0 + bias)
  let mut a1 = a0
  let mut a2 = a0
  let mut a3 = a0
  a0 = a0 + w2 * c2
  a1 = a1 + w6 * c2
  a2 = a2 - w6 * c2
  a3 = a3 - w2 * c2
  let mut b0 = w1 * c1 + w3 * c3
  let mut b1 = w3 * c1 - w7 * c3
  let mut b2 = w5 * c1 - w1 * c3
  let mut b3 = w7 * c1 - w5 * c3
  if c4 != 0 {
    a0 = a0 + w4 * c4
    a1 = a1 - w4 * c4
    a2 = a2 - w4 * c4
    a3 = a3 + w4 * c4
  }
  if c5 != 0 {
    b0 = b0 + w5 * c5
    b1 = b1 - w1 * c5
    b2 = b2 + w7 * c5
    b3 = b3 + w3 * c5
  }
  if c6 != 0 {
    a0 = a0 + w6 * c6
    a1 = a1 - w2 * c6
    a2 = a2 + w2 * c6
    a3 = a3 - w6 * c6
  }
  if c7 != 0 {
    b0 = b0 + w7 * c7
    b1 = b1 - w5 * c7
    b2 = b2 + w3 * c7
    b3 = b3 - w1 * c7
  }
  block[col.to_int()] = Int16::from_int((a0 + b0) >> col_shift)
  block[(col + 8).to_int()] = Int16::from_int((a1 + b1) >> col_shift)
  block[(col + 16).to_int()] = Int16::from_int((a2 + b2) >> col_shift)
  block[(col + 24).to_int()] = Int16::from_int((a3 + b3) >> col_shift)
  block[(col + 32).to_int()] = Int16::from_int((a3 - b3) >> col_shift)
  block[(col + 40).to_int()] = Int16::from_int((a2 - b2) >> col_shift)
  block[(col + 48).to_int()] = Int16::from_int((a1 - b1) >> col_shift)
  block[(col + 56).to_int()] = Int16::from_int((a0 - b0) >> col_shift)
}

///|
/// `prores_idct_10` / `prores_idct_12` from `proresdsp.c`.
fn pr_idct(
  block : FixedArray[Int16],
  qmat : FixedArray[Int16],
  bit_depth : Int32,
) -> Unit {
  for i in 0..<64 {
    let v = block[i].to_int() * qmat[i].to_int()
    block[i] = Int16::from_int(v)
  }
  for r in 0..<8 {
    pr_idct_row(block, r << 3, bit_depth)
  }
  for c in 0..<8 {
    let idx = c.to_int()
    block[idx] = Int16::from_int(block[idx].to_int() + 8192)
    pr_idct_col(block, c, bit_depth)
  }
}

///|
/// Dequantize, inverse transform and clip one 8x8 block into a packed
/// little-endian 16-bit plane. Coordinates are in plane pixels; `row_step`
/// is 1 for progressive and 2 for one interlaced field. Pixels outside the
/// visible plane are skipped, matching FFmpeg's padded-frame behaviour.
fn pr_idct_put(
  block : FixedArray[Int16],
  qmat : FixedArray[Int16],
  bit_depth : Int32,
  dst : Array[Byte],
  plane_w : Int32,
  plane_h : Int32,
  x0 : Int32,
  y0 : Int32,
  row_step : Int32,
) -> Unit {
  pr_idct(block, qmat, bit_depth)
  let max_x = if 8 < plane_w - x0 { 8 } else { plane_w - x0 }
  if max_x <= 0 {
    return
  }
  let avail_y = if plane_h > y0 {
    (plane_h - y0 + row_step - 1) / row_step
  } else {
    0
  }
  let max_y = if 8 < avail_y { 8 } else { avail_y }
  if max_y <= 0 {
    return
  }
  let max_val = if bit_depth == 10 { 1019 } else { 4091 }
  for y in 0..<max_y {
    let py = y0 + y * row_step
    for x in 0..<max_x {
      let mut v = block[((y << 3) + x).to_int()].to_int()
      if v < 4 {
        v = 4
      } else if v > max_val {
        v = max_val
      }
      let off = ((py * plane_w + x0 + x) << 1).to_int()
      dst[off] = (v & 0xFF).to_byte()
      dst[off + 1] = ((v >> 8) & 0xFF).to_byte()
    }
  }
}
