/// MoonBit port of the Ut Video decoder from FFmpeg 9.0.3
/// `libavcodec/utvideodec.c`, `libavcodec/utvideodsp.c` and the prediction
/// helpers of `libavcodec/lossless_videodsp.c` (LGPL-2.1-or-later).
/// Copyright (c) 2011 Konstantin Shishkov. This port keeps the same license.
/// Distributed without warranty, including implied merchantability or
/// fitness for a particular purpose. See LICENSE.md.
///
/// Lossless prediction reconstruction (median / gradient, progressive and
/// interlaced) and UTVideo's RGB plane decorrelation. Planes are stored with
/// `stride == width`; `dst` holds one pixel per entry (8-bit values 0..255,
/// 10-bit values 0..1023).

///|
/// Median of three (FFmpeg `median3_c`, used as `mid_pred`).
fn ut_mid_pred(a : Int32, b : Int32, c : Int32) -> Int32 {
  let max2 = if a >= b { a } else { b }
  let min2 = if a >= b { b } else { a }
  let m = if c >= max2 { max2 } else { c }
  if m >= min2 {
    m
  } else {
    min2
  }
}

///|
/// `add_left_pred` for one row of an 8-bit plane, in place.
fn ut_add_left_pred_row(
  dst : FixedArray[Int32],
  row : Int32,
  width : Int32,
  acc0 : Int32,
) -> Int32 {
  let base = row * width
  let mut acc = acc0 & 0xFF
  for x in 0..<width {
    acc = (acc + dst[base + x]) & 0xFF
    dst[base + x] = acc
  }
  acc
}

///|
/// `add_median_pred` for `w` pixels starting at `dst_off`/`top_off`.
/// Returns the updated `(left, left_top)` state like the C version's
/// `int *left, *left_top` in/out arguments.
fn ut_add_median_row(
  dst : FixedArray[Int32],
  dst_off : Int32,
  top_off : Int32,
  w : Int32,
  a0 : Int32,
  b0 : Int32,
) -> (Int32, Int32) {
  let mut l = a0 & 0xFF
  let mut lt = b0 & 0xFF
  for i in 0..<w {
    let top = dst[top_off + i]
    let pred = ut_mid_pred(l, top, (l + top - lt) & 0xFF)
    l = (pred + dst[dst_off + i]) & 0xFF
    lt = top
    dst[dst_off + i] = l
  }
  (l, lt)
}

///|
/// `lossless_videodsp.c: restore_median_planar` for one 8-bit plane.
fn ut_restore_median(
  dst : FixedArray[Int32],
  width : Int32,
  height : Int32,
  slices : Int32,
  rmode : Int32,
) -> Unit {
  let cmask = if rmode != 0 { -2 } else { -1 }
  for slice in 0..<slices {
    let slice_start = (slice * height / slices) & cmask
    let slice_end = ((slice + 1) * height / slices) & cmask
    let slice_height = slice_end - slice_start
    if slice_height > 0 {
      let r0 = slice_start
      dst[r0 * width] = (dst[r0 * width] + 0x80) & 0xFF
      ignore(ut_add_left_pred_row(dst, r0, width, 0))
      if slice_height > 1 {
        let r1 = r0 + 1
        let mut c = dst[r0 * width]
        dst[r1 * width] = (dst[r1 * width] + c) & 0xFF
        let mut a = dst[r1 * width]
        let mut b = a
        let lim = if width < 16 { width } else { 16 }
        for i = 1; i < lim; i = i + 1 {
          b = dst[r0 * width + i]
          let pred = ut_mid_pred(a, b, (a + b - c) & 0xFF)
          dst[r1 * width + i] = (dst[r1 * width + i] + pred) & 0xFF
          c = b
          a = dst[r1 * width + i]
        }
        if width > 16 {
          let (na, nb) = ut_add_median_row(
            dst,
            r1 * width + 16,
            r0 * width + 16,
            width - 16,
            a,
            b,
          )
          a = na
          b = nb
        }
        for j = 2; j < slice_height; j = j + 1 {
          let r = r0 + j
          let (na, nb) = ut_add_median_row(
            dst,
            r * width,
            (r - 1) * width,
            width,
            a,
            b,
          )
          a = na
          b = nb
        }
      }
    }
  }
}

///|
/// `lossless_videodsp.c: restore_median_planar_il` for one 8-bit plane.
fn ut_restore_median_il(
  dst : FixedArray[Int32],
  width : Int32,
  height : Int32,
  slices : Int32,
  rmode : Int32,
) -> Unit {
  let cmask = if rmode != 0 { -4 } else { -2 }
  for slice in 0..<slices {
    let slice_start = (slice * height / slices) & cmask
    let slice_end = ((slice + 1) * height / slices) & cmask
    let slice_height = (slice_end - slice_start) >> 1
    if slice_height > 0 {
      let y0 = slice_start
      dst[y0 * width] = (dst[y0 * width] + 0x80) & 0xFF
      let acc = ut_add_left_pred_row(dst, y0, width, 0)
      ignore(ut_add_left_pred_row(dst, y0 + 1, width, acc))
      if slice_height > 1 {
        // Second "line": pair (y0+2, y0+3), top row is y0 / y0+1.
        let r2 = y0 + 2
        let r3 = y0 + 3
        let mut c = dst[y0 * width]
        dst[r2 * width] = (dst[r2 * width] + c) & 0xFF
        let mut a = dst[r2 * width]
        let mut b = a
        let lim = if width < 16 { width } else { 16 }
        for i = 1; i < lim; i = i + 1 {
          b = dst[y0 * width + i]
          let pred = ut_mid_pred(a, b, (a + b - c) & 0xFF)
          dst[r2 * width + i] = (dst[r2 * width + i] + pred) & 0xFF
          c = b
          a = dst[r2 * width + i]
        }
        if width > 16 {
          let (na, nb) = ut_add_median_row(
            dst,
            r2 * width + 16,
            y0 * width + 16,
            width - 16,
            a,
            b,
          )
          a = na
          b = nb
        }
        let (na, nb) = ut_add_median_row(
          dst,
          r3 * width,
          (y0 + 1) * width,
          width,
          a,
          b,
        )
        a = na
        b = nb
        let mut base = y0 + 4
        for j = 2; j < slice_height; j = j + 1 {
          let (na2, nb2) = ut_add_median_row(
            dst,
            base * width,
            (base - 2) * width,
            width,
            a,
            b,
          )
          a = na2
          b = nb2
          let (na3, nb3) = ut_add_median_row(
            dst,
            (base + 1) * width,
            (base - 1) * width,
            width,
            a,
            b,
          )
          a = na3
          b = nb3
          base += 2
        }
      }
    }
  }
}

///|
/// `lossless_videodsp.c: restore_gradient_planar` for one 8-bit plane.
fn ut_restore_gradient(
  dst : FixedArray[Int32],
  width : Int32,
  height : Int32,
  slices : Int32,
  rmode : Int32,
) -> Unit {
  let cmask = if rmode != 0 { -2 } else { -1 }
  for slice in 0..<slices {
    let slice_start = (slice * height / slices) & cmask
    let slice_end = ((slice + 1) * height / slices) & cmask
    let slice_height = slice_end - slice_start
    if slice_height > 0 {
      let r0 = slice_start
      dst[r0 * width] = (dst[r0 * width] + 0x80) & 0xFF
      ignore(ut_add_left_pred_row(dst, r0, width, 0))
      if slice_height > 1 {
        for j = 1; j < slice_height; j = j + 1 {
          let r = r0 + j
          let t = r - 1
          let rb = r * width
          let tb = t * width
          dst[rb] = (dst[rb] + dst[tb]) & 0xFF
          for i = 1; i < width; i = i + 1 {
            let a = dst[tb + i]
            let b = dst[tb + i - 1]
            let c = dst[rb + i - 1]
            dst[rb + i] = (a - b + c + dst[rb + i]) & 0xFF
          }
        }
      }
    }
  }
}

///|
/// `lossless_videodsp.c: restore_gradient_planar_il` for one 8-bit plane.
fn ut_restore_gradient_il(
  dst : FixedArray[Int32],
  width : Int32,
  height : Int32,
  slices : Int32,
  rmode : Int32,
) -> Unit {
  let cmask = if rmode != 0 { -4 } else { -2 }
  for slice in 0..<slices {
    let slice_start = (slice * height / slices) & cmask
    let slice_end = ((slice + 1) * height / slices) & cmask
    let slice_height = (slice_end - slice_start) >> 1
    if slice_height > 0 {
      let y0 = slice_start
      dst[y0 * width] = (dst[y0 * width] + 0x80) & 0xFF
      let acc = ut_add_left_pred_row(dst, y0, width, 0)
      ignore(ut_add_left_pred_row(dst, y0 + 1, width, acc))
      if slice_height > 1 {
        let mut cur = y0 + 2
        for j = 1; j < slice_height; j = j + 1 {
          // First row of the pair: field prediction from `cur - 2`.
          let cb = cur * width
          let tb = (cur - 2) * width
          dst[cb] = (dst[cb] + dst[tb]) & 0xFF
          for i = 1; i < width; i = i + 1 {
            let a = dst[tb + i]
            let b = dst[tb + i - 1]
            let c = dst[cb + i - 1]
            dst[cb + i] = (a - b + c + dst[cb + i]) & 0xFF
          }
          // Second row of the pair: `cur + 1`, top field row `cur - 1`.
          let r2 = cur + 1
          let r2b = r2 * width
          let t1b = (cur - 1) * width
          let t0b = (cur - 2) * width
          let a0 = dst[t1b]
          let b0 = dst[t0b + width - 1]
          let c0 = dst[cb + width - 1]
          dst[r2b] = (a0 - b0 + c0 + dst[r2b]) & 0xFF
          for i = 1; i < width; i = i + 1 {
            let a = dst[t1b + i]
            let b = dst[t1b + i - 1]
            let c = dst[r2b + i - 1]
            dst[r2b + i] = (a - b + c + dst[r2b + i]) & 0xFF
          }
          cur += 2
        }
      }
    }
  }
}

///|
/// `utvideodsp.c: restore_rgb_planes` for GBRP/GBRAP (8-bit). Plane order is
/// G, B, R, A; G stays untouched, R and B add G - 0x80 modulo 256.
fn ut_restore_rgb_planes(
  planes : Array[FixedArray[Int32]],
  pixel_count : Int32,
) -> Unit {
  let g = planes[0]
  let b = planes[1]
  let r = planes[2]
  for i in 0..<pixel_count {
    let gv = g[i]
    r[i] = (r[i] + gv - 0x80) & 0xFF
    b[i] = (b[i] + gv - 0x80) & 0xFF
  }
}

///|
/// `utvideodsp.c: restore_rgb_planes10` for GBRP10/GBRAP10. Samples stay as
/// 10-bit values in `Int` entries.
fn ut_restore_rgb_planes10(
  planes : Array[FixedArray[Int32]],
  pixel_count : Int32,
) -> Unit {
  let g = planes[0]
  let b = planes[1]
  let r = planes[2]
  for i in 0..<pixel_count {
    let gv = g[i] & 0x3FF
    r[i] = (r[i] + gv - 0x200) & 0x3FF
    b[i] = (b[i] + gv - 0x200) & 0x3FF
  }
}
