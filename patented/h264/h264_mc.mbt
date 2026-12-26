// Moved to patented/h264 on 2026-12-08.
///|
/// MoonBit port of the H.264 motion compensation half of FFmpeg 9.0.3:
/// the quarter-pel luma interpolation (the 6-tap filter behind
/// `put_h264_qpel*` in `libavcodec/h264_mc_template.h` plus the border
/// replication of `ff_emulated_edge_mc`) and the 1/8-pel chroma filter
/// (`put_h264_chroma_mc8` semantics, `h264_mb.c: mc_dir_part`).
/// Copyright (c) 2003 Michael Niedermayer <michaelni@gmx.at>
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
///
/// The C runs fixed block sizes over a pre-clipped `edge_emu_buffer`; this
/// port keeps the same arithmetic (clip after the horizontal 6-tap, clip
/// after the vertical 6-tap, `(a + b + 1) >> 1` for quarter positions) but
/// fetches pixels through a clamped accessor, which reproduces the border
/// replication for exactly the samples the filters touch.

///|
/// Clamp a sample fetch coordinate into `[0, limit)` (border replication of
/// `ff_emulated_edge_mc`). */
fn h264_mc_clamp(v : Int32, limit : Int32) -> Int32 {
  if v < 0 {
    0
  } else if v >= limit {
    limit - 1
  } else {
    v
  }
}

///|
/// Put a luma block of `w` x `h` from `src` at full-pel offset
/// (`src_x`, `src_y`) relative to the plane origin, with quarter-pel
/// remainders `subx`/`suby` (0..3). `pic_w`/`pic_h` delimit the reference
/// plane; out-of-plane samples are border replicated. `dstoff` is the
/// destination plane offset, `dstride`/`sstride` the strides.
///
/// This is `mc_dir_part`'s luma half: full-pel positions copy, half-pel
/// positions 6-tap filter (horizontally, vertically, or both), and quarter
/// positions average the two neighbouring half-pel/full-pel results with
/// `(a + b + 1) >> 1`.
fn h264_mc_luma(
  dst : Array[Int32],
  dstoff : Int32,
  dstride : Int32,
  src : Array[Int32],
  src_x : Int32,
  src_y : Int32,
  sstride : Int32,
  w : Int32,
  h : Int32,
  subx : Int32,
  suby : Int32,
  pic_w : Int32,
  pic_h : Int32,
  sbase~ : Int32 = 0,
  bit_depth~ : Int32 = 8,
) -> Unit {
  if h264_mc_luma_simd(
      dst, dstoff, dstride, src, src_x, src_y, sstride, w, h, subx, suby, pic_w,
      pic_h, sbase, bit_depth,
    ) {
    return
  }
  fn px(x : Int32, y : Int32) -> Int32 {
    src[sbase + h264_mc_clamp(y, pic_h) * sstride + h264_mc_clamp(x, pic_w)]
  }
  // Unclipped horizontal 6-tap at (x, y). `put_h264_qpelN_hv_lowpass` keeps
  // these sums unshifted and unclipped until the final `(v + 512) >> 10`.
  fn hsum(x : Int32, y : Int32) -> Int32 {
    px(x - 2, y) -
    5 * px(x - 1, y) +
    20 * px(x, y) +
    20 * px(x + 1, y) -
    5 * px(x + 2, y) +
    px(x + 3, y)
  }
  fn vsum(g : (Int32, Int32) -> Int32, x : Int32, y : Int32) -> Int32 {
    g(x, y - 2) -
    5 * g(x, y - 1) +
    20 * g(x, y) +
    20 * g(x, y + 1) -
    5 * g(x, y + 2) +
    g(x, y + 3)
  }
  fn half_h(x : Int32, y : Int32) -> Int32 {
    h264_clip8((hsum(x, y) + 16) >> 5, bit_depth~)
  }
  fn half_v(x : Int32, y : Int32) -> Int32 {
    h264_clip8((vsum(px, x, y) + 16) >> 5, bit_depth~)
  }
  fn half_hv(x : Int32, y : Int32) -> Int32 {
    h264_clip8((vsum(hsum, x, y) + 512) >> 10, bit_depth~)
  }
  for row = 0; row < h; row = row + 1 {
    let y = src_y + row
    for col = 0; col < w; col = col + 1 {
      let x = src_x + col
      // `ff_h264_qpel_pixels_tab[...][subx + 4 * suby]`, i.e. the mcXY
      // functions of h264qpel_template.c.
      let v = if subx == 0 {
        if suby == 0 {
          px(x, y)
        } else if suby == 2 {
          half_v(x, y)
        } else if suby == 1 {
          (px(x, y) + half_v(x, y) + 1) >> 1
        } else {
          (half_v(x, y) + px(x, y + 1) + 1) >> 1
        }
      } else if subx == 2 {
        if suby == 0 {
          half_h(x, y)
        } else if suby == 2 {
          half_hv(x, y)
        } else if suby == 1 {
          (half_h(x, y) + half_hv(x, y) + 1) >> 1
        } else {
          (half_h(x, y + 1) + half_hv(x, y) + 1) >> 1
        }
      } else if subx == 1 {
        if suby == 0 {
          (px(x, y) + half_h(x, y) + 1) >> 1
        } else if suby == 2 {
          (half_v(x, y) + half_hv(x, y) + 1) >> 1
        } else if suby == 1 {
          (half_h(x, y) + half_v(x, y) + 1) >> 1
        } else {
          (half_h(x, y + 1) + half_v(x, y) + 1) >> 1
        }
      } else if suby == 0 {
        (half_h(x, y) + px(x + 1, y) + 1) >> 1
      } else if suby == 2 {
        (half_v(x + 1, y) + half_hv(x, y) + 1) >> 1
      } else if suby == 1 {
        (half_h(x, y) + half_v(x + 1, y) + 1) >> 1
      } else {
        (half_h(x, y + 1) + half_v(x + 1, y) + 1) >> 1
      }
      dst[dstoff + row * dstride + col] = v
    }
  }
}

///|
/// Put a chroma block of `w` x `h` from `src`: (`src_x`, `src_y`) is the
/// block's full-pel chroma position in the reference picture, and the luma
/// quarter-pel MV (`mx`, `my`) displaces it by `(mx >> 3)` full pels plus
/// `mx & 7` eighths horizontally (`mc_dir_part`'s chroma half). Vertically
/// 4:2:0 uses the same `>> 3` / `& 7`; 4:2:2 keeps the luma grid, so the
/// full-pel offset is `my >> 2` and the quarter-pel fraction doubles into
/// the eighth-pel phase (`((unsigned)my << 1) & 7` in the C).
#cfg(any(target="native", target="wasm"))
fn h264_mc_chroma(
  dst : Array[Int32],
  dstoff : Int32,
  dstride : Int32,
  src : Array[Int32],
  src_x : Int32,
  src_y : Int32,
  mx : Int32,
  my : Int32,
  sstride : Int32,
  w : Int32,
  h : Int32,
  pic_w : Int32,
  pic_h : Int32,
  sbase~ : Int32 = 0,
  vshift~ : Int32 = 1,
) -> Unit {
  @h264_chromamc_v128.h264_mc_chroma_v128(
    dst,
    dstoff,
    dstride,
    src,
    src_x,
    src_y,
    mx,
    my,
    sstride,
    w,
    h,
    pic_w,
    pic_h,
    sbase~,
    vshift~,
  )
}

///|
#cfg(not(any(target="native", target="wasm")))
fn h264_mc_chroma(
  dst : Array[Int32],
  dstoff : Int32,
  dstride : Int32,
  src : Array[Int32],
  src_x : Int32,
  src_y : Int32,
  mx : Int32,
  my : Int32,
  sstride : Int32,
  w : Int32,
  h : Int32,
  pic_w : Int32,
  pic_h : Int32,
  sbase~ : Int32 = 0,
  vshift~ : Int32 = 1,
) -> Unit {
  let ysh = 2 + vshift
  let fy = src_y + (my >> ysh)
  let dx = mx & 7
  let dy = if vshift == 1 { my & 7 } else { (my << 1) & 7 }
  // `put_h264_chroma_mc8`: (A*(8-dx)(8-dy) + B*dx(8-dy) + C*(8-dx)dy +
  // D*dx*dy + 32) >> 6.
  let ax = 8 - dx
  let ay = 8 - dy
  for row = 0; row < h; row = row + 1 {
    let y0 = h264_mc_clamp(fy + row, pic_h)
    let y1 = h264_mc_clamp(fy + row + 1, pic_h)
    for col = 0; col < w; col = col + 1 {
      // Chroma blocks are `w` wide, so the B/C taps of the last column may
      // come from `fx + w`; the clamp reproduces edge replication.
      let fx = src_x + (mx >> 3)
      let xa = h264_mc_clamp(fx + col, pic_w)
      let xb = h264_mc_clamp(fx + col + 1, pic_w)
      let a = src[sbase + y0 * sstride + xa]
      let b = src[sbase + y0 * sstride + xb]
      let c = src[sbase + y1 * sstride + xa]
      let d = src[sbase + y1 * sstride + xb]
      dst[dstoff + row * dstride + col] = (
          a * ax * ay + b * dx * ay + c * ax * dy + d * dx * dy + 32
        ) >>
        6
    }
  }
}

///|
/// Partition geometry: 8x8 index (0..3) plus sub-partition type
/// (0: 8x8, 1: 8x4, 2: 4x8, 3: 4x4) to sub-block list of
/// (xoff, yoff, w, h) in luma pixels.
fn h264_sub_partitions(
  part : Int32,
  x8 : Int32,
  y8 : Int32,
) -> Array[(Int32, Int32, Int32, Int32)] {
  let x = x8 * 8
  let y = y8 * 8
  if part == 0 {
    [(x, y, 8, 8)]
  } else if part == 1 {
    [(x, y, 8, 4), (x, y + 4, 8, 4)]
  } else if part == 2 {
    [(x, y, 4, 8), (x + 4, y, 4, 8)]
  } else {
    [(x, y, 4, 4), (x + 4, y, 4, 4), (x, y + 4, 4, 4), (x + 4, y + 4, 4, 4)]
  }
}

///|
/// Interior-region H.264 half-pel/qpel dispatch through `h264_qpel_v128`.
/// Border-overlapping blocks fall back to the clamped scalar loop.
#cfg(any(target="native", target="wasm"))
fn h264_mc_luma_simd(
  dst : Array[Int32],
  dstoff : Int32,
  dstride : Int32,
  src : Array[Int32],
  src_x : Int32,
  src_y : Int32,
  sstride : Int32,
  w : Int32,
  h : Int32,
  subx : Int32,
  suby : Int32,
  pic_w : Int32,
  pic_h : Int32,
  sbase : Int32,
  bit_depth : Int32,
) -> Bool {
  if subx == 0 && suby == 0 {
    return false
  }
  let need_h = subx != 0
  let need_v = suby != 0
  let x_lo = if need_h { src_x - 2 } else { src_x }
  let x_hi = if need_h { src_x + w + 3 } else { src_x + w }
  let y_lo = if need_v { src_y - 2 } else { src_y }
  let y_hi = if need_v { src_y + h + 3 } else { src_y + h }
  if x_lo < 0 || x_hi > pic_w || y_lo < 0 || y_hi > pic_h {
    return false
  }
  let soff = sbase + src_y * sstride + src_x
  if subx == 2 && suby == 0 {
    @h264_qpel_v128.h264_qpel_h_lowpass_v128(
      dst,
      dstoff,
      dstride,
      src,
      soff,
      sstride,
      w,
      h,
      bit_depth~,
    )
    true
  } else if subx == 0 && suby == 2 {
    @h264_qpel_v128.h264_qpel_v_lowpass_v128(
      dst,
      dstoff,
      dstride,
      src,
      soff,
      sstride,
      w,
      h,
      bit_depth~,
    )
    true
  } else if subx == 2 && suby == 2 {
    @h264_qpel_v128.h264_qpel_hv_lowpass_v128(
      dst,
      dstoff,
      dstride,
      src,
      soff - 2 * sstride,
      sstride,
      w,
      h,
      bit_depth~,
    )
    true
  } else {
    // Quarter-pel positions: need extra +1 col/row if subx==3 or suby==3
    if (subx == 3 && src_x + w + 4 > pic_w) ||
      (suby == 3 && src_y + h + 4 > pic_h) {
      return false
    }
    let a : Array[Int32] = Array::make(w * h, 0)
    let b : Array[Int32] = Array::make(w * h, 0)
    if subx == 0 {
      // (0,1): avg(full(0,0), v(0,0)); (0,3): avg(v(0,0), full(0,1))
      @h264_qpel_v128.h264_qpel_v_lowpass_v128(
        a,
        0,
        w,
        src,
        soff,
        sstride,
        w,
        h,
        bit_depth~,
      )
      let foff = if suby == 1 { soff } else { soff + sstride }
      for r = 0; r < h; r = r + 1 {
        for c = 0; c < w; c = c + 1 {
          dst[dstoff + r * dstride + c] = (
              a[r * w + c] + src[foff + r * sstride + c] + 1
            ) >>
            1
        }
      }
    } else if suby == 0 {
      // (1,0): avg(full(0,0), h(0,0)); (3,0): avg(h(0,0), full(1,0))
      @h264_qpel_v128.h264_qpel_h_lowpass_v128(
        a,
        0,
        w,
        src,
        soff,
        sstride,
        w,
        h,
        bit_depth~,
      )
      let foff = if subx == 1 { soff } else { soff + 1 }
      for r = 0; r < h; r = r + 1 {
        for c = 0; c < w; c = c + 1 {
          dst[dstoff + r * dstride + c] = (
              a[r * w + c] + src[foff + r * sstride + c] + 1
            ) >>
            1
        }
      }
    } else if subx == 2 {
      // (2,1): avg(h(0,0), hv(0,0)); (2,3): avg(h(0,1), hv(0,0))
      let hoff = if suby == 1 { soff } else { soff + sstride }
      @h264_qpel_v128.h264_qpel_h_lowpass_v128(
        a,
        0,
        w,
        src,
        hoff,
        sstride,
        w,
        h,
        bit_depth~,
      )
      @h264_qpel_v128.h264_qpel_hv_lowpass_v128(
        b,
        0,
        w,
        src,
        soff - 2 * sstride,
        sstride,
        w,
        h,
        bit_depth~,
      )
      for r = 0; r < h; r = r + 1 {
        for c = 0; c < w; c = c + 1 {
          dst[dstoff + r * dstride + c] = (a[r * w + c] + b[r * w + c] + 1) >> 1
        }
      }
    } else if suby == 2 {
      // (1,2): avg(v(0,0), hv(0,0)); (3,2): avg(v(1,0), hv(0,0))
      let voff = if subx == 1 { soff } else { soff + 1 }
      @h264_qpel_v128.h264_qpel_v_lowpass_v128(
        a,
        0,
        w,
        src,
        voff,
        sstride,
        w,
        h,
        bit_depth~,
      )
      @h264_qpel_v128.h264_qpel_hv_lowpass_v128(
        b,
        0,
        w,
        src,
        soff - 2 * sstride,
        sstride,
        w,
        h,
        bit_depth~,
      )
      for r = 0; r < h; r = r + 1 {
        for c = 0; c < w; c = c + 1 {
          dst[dstoff + r * dstride + c] = (a[r * w + c] + b[r * w + c] + 1) >> 1
        }
      }
    } else {
      // Diagonal quarter-pel: (1,1), (1,3), (3,1), (3,3) -> avg(h(0, dy), v(dx, 0))
      let hoff = if suby == 1 { soff } else { soff + sstride }
      let voff = if subx == 1 { soff } else { soff + 1 }
      @h264_qpel_v128.h264_qpel_h_lowpass_v128(
        a,
        0,
        w,
        src,
        hoff,
        sstride,
        w,
        h,
        bit_depth~,
      )
      @h264_qpel_v128.h264_qpel_v_lowpass_v128(
        b,
        0,
        w,
        src,
        voff,
        sstride,
        w,
        h,
        bit_depth~,
      )
      for r = 0; r < h; r = r + 1 {
        for c = 0; c < w; c = c + 1 {
          dst[dstoff + r * dstride + c] = (a[r * w + c] + b[r * w + c] + 1) >> 1
        }
      }
    }
    true
  }
}

///|
#cfg(not(any(target="native", target="wasm")))
fn h264_mc_luma_simd(
  dst : Array[Int32],
  dstoff : Int32,
  dstride : Int32,
  src : Array[Int32],
  src_x : Int32,
  src_y : Int32,
  sstride : Int32,
  w : Int32,
  h : Int32,
  subx : Int32,
  suby : Int32,
  pic_w : Int32,
  pic_h : Int32,
  sbase : Int32,
  bit_depth : Int32,
) -> Bool {
  ignore(dst)
  ignore(dstoff)
  ignore(dstride)
  ignore(src)
  ignore(src_x)
  ignore(src_y)
  ignore(sstride)
  ignore(w)
  ignore(h)
  ignore(subx)
  ignore(suby)
  ignore(pic_w)
  ignore(pic_h)
  ignore(sbase)
  ignore(bit_depth)
  false
}
