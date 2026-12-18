///|
/// VP3/Theora DSP ported from FFmpeg 9.0.3 `libavcodec/vp3dsp.c`,
/// `libavcodec/videodsp_template.c` (`emulated_edge_mc`) and the 8x8
/// half-pel / no-rounding average paths of `libavcodec/hpeldsp.c`
/// (`put_no_rnd_pixels8_*` and `no_rnd_avg32`). The VP3-specific diagonal
/// half-pel path is `vp3dsp.c`'s `put_no_rnd_pixels_l2`.
///
/// Original FFmpeg code is LGPL-2.1-or-later:
/// Copyright (C) 2004 The FFmpeg project
/// Copyright (c) 2000, 2001 Fabrice Bellard
/// Copyright (c) 2002-2004 Michael Niedermayer <michaelni@gmx.at>
/// Copyright (c) 2001-2003 BERO <bero@geocities.co.jp>
/// Copyright (c) 2011 Oskar Arvidsson
/// Copyright (c) 2002-2012 Michael Niedermayer
/// Copyright (C) 2012 Ronald S. Bultje
/// This port keeps the same license and notices. Ported on 2026-12-16.

///|
let idct_c1s7 : Int = 64277

///|
let idct_c2s6 : Int = 60547

///|
let idct_c3s5 : Int = 54491

///|
let idct_c4s4 : Int = 46341

///|
let idct_c5s3 : Int = 36410

///|
let idct_c6s2 : Int = 25080

///|
let idct_c7s1 : Int = 12785

///|
fn idct_m(a : Int, b : Int) -> Int {
  (a * b) >> 16
}

///|
/// Truncate to signed 16 bits, matching assignments to FFmpeg's `int16_t`
/// IDCT block.
fn idct_i16(v : Int) -> Int {
  (v << 16) >> 16
}

///|
fn vp3_clip8(v : Int) -> Int {
  if v < 0 {
    0
  } else if v > 255 {
    255
  } else {
    v
  }
}

///|
/// Port of vp3dsp.c's `idct()`: type 1 is `idct_put` (intra, adds 128 in the
/// DC-only path), type 2 is `idct_add`. The first pass works on columns of
/// the transposed block and stores back through `int16_t`, exactly like the
/// C code; the second pass reads rows and writes pixels through signed
/// `stride` from `dst`.
fn vp3_idct(
  plane : Array[Byte],
  dst : Int,
  stride : Int,
  block : Array[Int],
  typ : Int,
) -> Unit {
  // First pass: inverse DCT on the columns (ip += 1 each iteration).
  for i in 0..<8 {
    let x0 = block[i]
    let x1 = block[i + 8]
    let x2 = block[i + 16]
    let x3 = block[i + 24]
    let x4 = block[i + 32]
    let x5 = block[i + 40]
    let x6 = block[i + 48]
    let x7 = block[i + 56]
    if (x0 | x1 | x2 | x3 | x4 | x5 | x6 | x7) != 0 {
      let a = idct_m(idct_c1s7, x1) + idct_m(idct_c7s1, x7)
      let b = idct_m(idct_c7s1, x1) - idct_m(idct_c1s7, x7)
      let c = idct_m(idct_c3s5, x3) + idct_m(idct_c5s3, x5)
      let d = idct_m(idct_c3s5, x5) - idct_m(idct_c5s3, x3)
      let ad = idct_m(idct_c4s4, a - c)
      let bd = idct_m(idct_c4s4, b - d)
      let cd = a + c
      let dd = b + d
      let e = idct_m(idct_c4s4, x0 + x4)
      let f = idct_m(idct_c4s4, x0 - x4)
      let g = idct_m(idct_c2s6, x2) + idct_m(idct_c6s2, x6)
      let h = idct_m(idct_c6s2, x2) - idct_m(idct_c2s6, x6)
      let ed = e - g
      let gd = e + g
      let add = f + ad
      let bdd = bd - h
      let fd = f - ad
      let hd = bd + h
      block[i] = idct_i16(gd + cd)
      block[i + 56] = idct_i16(gd - cd)
      block[i + 8] = idct_i16(add + hd)
      block[i + 16] = idct_i16(add - hd)
      block[i + 24] = idct_i16(ed + dd)
      block[i + 32] = idct_i16(ed - dd)
      block[i + 40] = idct_i16(fd + bdd)
      block[i + 48] = idct_i16(fd - bdd)
    }
  }
  // Second pass: rows of the transposed block, written down each column.
  for i in 0..<8 {
    let r = i * 8
    let y0 = block[r]
    let y1 = block[r + 1]
    let y2 = block[r + 2]
    let y3 = block[r + 3]
    let y4 = block[r + 4]
    let y5 = block[r + 5]
    let y6 = block[r + 6]
    let y7 = block[r + 7]
    let d = dst + i
    if (y1 | y2 | y3 | y4 | y5 | y6 | y7) != 0 {
      let a = idct_m(idct_c1s7, y1) + idct_m(idct_c7s1, y7)
      let b = idct_m(idct_c7s1, y1) - idct_m(idct_c1s7, y7)
      let c = idct_m(idct_c3s5, y3) + idct_m(idct_c5s3, y5)
      let dd = idct_m(idct_c3s5, y5) - idct_m(idct_c5s3, y3)
      let ad = idct_m(idct_c4s4, a - c)
      let bd = idct_m(idct_c4s4, b - dd)
      let cd = a + c
      let ddd = b + dd
      let mut e = idct_m(idct_c4s4, y0 + y4) + 8
      let mut f = idct_m(idct_c4s4, y0 - y4) + 8
      if typ == 1 {
        e += 16 * 128
        f += 16 * 128
      }
      let g = idct_m(idct_c2s6, y2) + idct_m(idct_c6s2, y6)
      let h = idct_m(idct_c6s2, y2) - idct_m(idct_c2s6, y6)
      let ed = e - g
      let gd = e + g
      let add = f + ad
      let bdd = bd - h
      let fd = f - ad
      let hd = bd + h
      if typ == 1 {
        plane[d] = vp3_clip8((gd + cd) >> 4).to_byte()
        plane[d + 7 * stride] = vp3_clip8((gd - cd) >> 4).to_byte()
        plane[d + 1 * stride] = vp3_clip8((add + hd) >> 4).to_byte()
        plane[d + 2 * stride] = vp3_clip8((add - hd) >> 4).to_byte()
        plane[d + 3 * stride] = vp3_clip8((ed + ddd) >> 4).to_byte()
        plane[d + 4 * stride] = vp3_clip8((ed - ddd) >> 4).to_byte()
        plane[d + 5 * stride] = vp3_clip8((fd + bdd) >> 4).to_byte()
        plane[d + 6 * stride] = vp3_clip8((fd - bdd) >> 4).to_byte()
      } else {
        plane[d] = vp3_clip8(
          plane[d].to_int() + ((gd + cd) >> 4),
        ).to_byte()
        plane[d + 7 * stride] = vp3_clip8(
          plane[d + 7 * stride].to_int() + ((gd - cd) >> 4),
        ).to_byte()
        plane[d + 1 * stride] = vp3_clip8(
          plane[d + 1 * stride].to_int() + ((add + hd) >> 4),
        ).to_byte()
        plane[d + 2 * stride] = vp3_clip8(
          plane[d + 2 * stride].to_int() + ((add - hd) >> 4),
        ).to_byte()
        plane[d + 3 * stride] = vp3_clip8(
          plane[d + 3 * stride].to_int() + ((ed + ddd) >> 4),
        ).to_byte()
        plane[d + 4 * stride] = vp3_clip8(
          plane[d + 4 * stride].to_int() + ((ed - ddd) >> 4),
        ).to_byte()
        plane[d + 5 * stride] = vp3_clip8(
          plane[d + 5 * stride].to_int() + ((fd + bdd) >> 4),
        ).to_byte()
        plane[d + 6 * stride] = vp3_clip8(
          plane[d + 6 * stride].to_int() + ((fd - bdd) >> 4),
        ).to_byte()
      }
    } else {
      if typ == 1 {
        let v = vp3_clip8(
          128 + ((idct_c4s4 * y0 + (8 << 16)) >> 20),
        ).to_byte()
        for k in 0..<8 {
          plane[d + k * stride] = v
        }
      } else {
        if y0 != 0 {
          let v = (idct_c4s4 * y0 + (8 << 16)) >> 20
          for k in 0..<8 {
            let p = d + k * stride
            plane[p] = vp3_clip8(plane[p].to_int() + v).to_byte()
          }
        }
      }
    }
  }
}

///|
fn vp3_idct_put(
  plane : Array[Byte],
  dst : Int,
  stride : Int,
  block : Array[Int],
) -> Unit {
  vp3_idct(plane, dst, stride, block, 1)
  for i in 0..<64 {
    block[i] = 0
  }
}

///|
fn vp3_idct_add(
  plane : Array[Byte],
  dst : Int,
  stride : Int,
  block : Array[Int],
) -> Unit {
  vp3_idct(plane, dst, stride, block, 2)
  for i in 0..<64 {
    block[i] = 0
  }
}

///|
fn vp3_idct_dc_add(
  plane : Array[Byte],
  dst : Int,
  stride : Int,
  block : Array[Int],
) -> Unit {
  let dc = (block[0] + 15) >> 5
  for row in 0..<8 {
    let d = dst + row * stride
    for col in 0..<8 {
      let p = d + col
      plane[p] = vp3_clip8(plane[p].to_int() + dc).to_byte()
    }
  }
  block[0] = 0
}

///|
/// Port of `ff_vp3dsp_set_bounding_values`: `arr` has 260 entries and the
/// filter functions index it with `127 + idx` (FFmpeg passes
/// `bounding_values_array + 127`).
fn vp3_set_bounding_values(arr : Array[Int], filter_limit : Int) -> Unit {
  for i in 0..<arr.length() {
    arr[i] = 0
  }
  let mut x = 0
  while x < filter_limit {
    arr[127 - x] = -x
    arr[127 + x] = x
    x += 1
  }
  let mut value = filter_limit
  while x < 128 && value != 0 {
    arr[127 + x] = value
    arr[127 - x] = -value
    x += 1
    value -= 1
  }
  if value != 0 {
    arr[127 + 128] = value
  }
  let patterned = filter_limit * 0x02020202
  for i in 129..<133 {
    arr[127 + i] = patterned
  }
}

///|
/// Horizontal loop filter across a vertical block edge (`count = 8`).
fn vp3_h_loop_filter(
  plane : Array[Byte],
  base : Int,
  stride : Int,
  bounding : Array[Int],
) -> Unit {
  let mut p = base
  for _ in 0..<8 {
    let fv = (plane[p - 2].to_int() - plane[p + 1].to_int()) +
      (plane[p].to_int() - plane[p - 1].to_int()) * 3
    let f = bounding[127 + ((fv + 4) >> 3)]
    plane[p - 1] = vp3_clip8(plane[p - 1].to_int() + f).to_byte()
    plane[p] = vp3_clip8(plane[p].to_int() - f).to_byte()
    p += stride
  }
}

///|
/// Vertical loop filter across a horizontal block edge (`count = 8`).
fn vp3_v_loop_filter(
  plane : Array[Byte],
  base : Int,
  stride : Int,
  bounding : Array[Int],
) -> Unit {
  let nstride = -stride
  for i in 0..<8 {
    let p = base + i
    let fv = (plane[p + 2 * nstride].to_int() -
      plane[p + stride].to_int()) + (plane[p].to_int() -
      plane[p + nstride].to_int()) * 3
    let f = bounding[127 + ((fv + 4) >> 3)]
    plane[p + nstride] = vp3_clip8(plane[p + nstride].to_int() + f).to_byte()
    plane[p] = vp3_clip8(plane[p].to_int() - f).to_byte()
  }
}

///|
/// Copy an 8x8 block (`put_pixels8_8_c`, also `put_no_rnd_pixels_tab[1][0]`).
fn put_pixels8_copy(
  dst : Array[Byte],
  dst_base : Int,
  src : Array[Byte],
  src_base : Int,
  stride : Int,
) -> Unit {
  for row in 0..<8 {
    let d = dst_base + row * stride
    let s = src_base + row * stride
    for col in 0..<8 {
      dst[d + col] = src[s + col]
    }
  }
}

///|
/// `put_no_rnd_pixels_tab[1][idx]` for idx 0 (copy), 1 (horizontal half-pel)
/// and 2 (vertical half-pel). Every average is the per-byte floor average
/// (`no_rnd_avg32`), so `(a + b) >> 1`.
fn put_no_rnd_pixels8(
  dst : Array[Byte],
  dst_base : Int,
  src : Array[Byte],
  src_base : Int,
  stride : Int,
  idx : Int,
) -> Unit {
  if idx == 0 {
    put_pixels8_copy(dst, dst_base, src, src_base, stride)
  } else if idx == 1 {
    for row in 0..<8 {
      let d = dst_base + row * stride
      let s = src_base + row * stride
      for col in 0..<8 {
        let v = (src[s + col].to_int() + src[s + col + 1].to_int()) >> 1
        dst[d + col] = v.to_byte()
      }
    }
  } else if idx == 2 {
    for row in 0..<8 {
      let d = dst_base + row * stride
      let s = src_base + row * stride
      for col in 0..<8 {
        let v = (src[s + col].to_int() +
          src[s + stride + col].to_int()) >> 1
        dst[d + col] = v.to_byte()
      }
    }
  } else {
    for row in 0..<8 {
      let d = dst_base + row * stride
      let s = src_base + row * stride
      for col in 0..<8 {
        let v = (src[s + col].to_int() +
          src[s + col + 1].to_int() + src[s + stride + col].to_int() +
          src[s + stride + col + 1].to_int() + 2) >> 2
        dst[d + col] = v.to_byte()
      }
    }
  }
}

///|
/// Port of `vp3dsp.c`'s `put_no_rnd_pixels_l2`: the diagonal half-pel path
/// averages two 8x8 blocks with `no_rnd_avg32` (floor average per byte).
fn put_no_rnd_pixels_l2(
  dst : Array[Byte],
  dst_base : Int,
  src : Array[Byte],
  src1_base : Int,
  src2_base : Int,
  stride : Int,
) -> Unit {
  for row in 0..<8 {
    let d = dst_base + row * stride
    let s1 = src1_base + row * stride
    let s2 = src2_base + row * stride
    for col in 0..<8 {
      let v = (src[s1 + col].to_int() + src[s2 + col].to_int()) >> 1
      dst[d + col] = v.to_byte()
    }
  }
}

///|
/// Port of `videodsp_template.c`'s `emulated_edge_mc` for 8-bit pixels.
/// `src` / `dst` are represented as offset + signed stride into byte arrays.
/// `src_x` / `src_y` are the block origin coordinates used for clamping;
/// `w` / `h` are the plane dimensions.
fn emulated_edge_mc(
  dst_buf : Array[Byte],
  dst_base : Int,
  dst_linesize : Int,
  src_buf : Array[Byte],
  src_start : Int,
  src_linesize : Int,
  block_w : Int,
  block_h : Int,
  src_x_in : Int,
  src_y_in : Int,
  w_in : Int,
  h_in : Int,
) -> Unit {
  if w_in == 0 || h_in == 0 {
    return
  }
  let w = w_in
  let h = h_in
  let mut src = src_start
  let mut src_x = src_x_in
  let mut src_y = src_y_in
  if src_y >= h {
    src -= src_y * src_linesize
    src += (h - 1) * src_linesize
    src_y = h - 1
  } else if src_y <= -block_h {
    src -= src_y * src_linesize
    src += (1 - block_h) * src_linesize
    src_y = 1 - block_h
  }
  if src_x >= w {
    src -= 1 + src_x - w
    src_x = w - 1
  } else if src_x <= -block_w {
    src += 1 - block_w - src_x
    src_x = 1 - block_w
  }
  let start_y = if -src_y > 0 { -src_y } else { 0 }
  let start_x = if -src_x > 0 { -src_x } else { 0 }
  let end_y = if block_h < h - src_y { block_h } else { h - src_y }
  let end_x = if block_w < w - src_x { block_w } else { w - src_x }
  if start_y >= end_y || start_x >= end_x {
    return
  }
  let copy_w = end_x - start_x
  src += start_y * src_linesize + start_x
  let mut buf = dst_base + start_x
  let mut y = 0
  while y < start_y {
    for k in 0..<copy_w {
      dst_buf[buf + k] = src_buf[src + k]
    }
    buf += dst_linesize
    y += 1
  }
  while y < end_y {
    for k in 0..<copy_w {
      dst_buf[buf + k] = src_buf[src + k]
    }
    src += src_linesize
    buf += dst_linesize
    y += 1
  }
  src -= src_linesize
  while y < block_h {
    for k in 0..<copy_w {
      dst_buf[buf + k] = src_buf[src + k]
    }
    buf += dst_linesize
    y += 1
  }
  let mut row = dst_base
  for _ in 0..<block_h {
    for x in 0..<start_x {
      dst_buf[row + x] = dst_buf[row + start_x]
    }
    for x in end_x..<block_w {
      dst_buf[row + x] = dst_buf[row + end_x - 1]
    }
    row += dst_linesize
  }
}
