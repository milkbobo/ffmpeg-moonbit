// Additional pixel-domain video filters ported from FFmpeg 9.0.3:
// libavfilter/vf_xbr.c and libavfilter/vf_premultiply.c.
//
// Copyright (c) 2026 the ffmpeg/moonbit contributors
// Licensed under LGPL-2.1-or-later. See LICENSE.md.
//
// Copyright (c) 2011, 2012 Hyllian/Jararaca <sergiogdb@gmail.com>
// Copyright (c) 2014 Arwa Arif <arwaarif1994@gmail.com>
// Copyright (c) 2016 Paul B Mahol
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY, including the implied
// warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// `xbr` options: scale factor (2, 3 or 4).
pub(all) struct VideoXbrOptions {
  n : Int32
}

///|
/// `premultiply` / `unpremultiply` / `premultiply_dynamic` options:
/// plane mask and inplace flag. The restricted chain has one input, so
/// `inplace=1` is required for premultiply/unpremultiply.
pub(all) struct VideoPremultiplyOptions {
  planes : Int32
  inplace : Bool
}

///|
fn video_extra19_xbr_compatible(
  layout : VideoLayout,
  info : VideoPixelInfo,
) -> Bool {
  if info.model != RgbModel ||
    info.depth != 8 ||
    info.is_float ||
    info.big_endian ||
    info.alpha ||
    info.component_bytes != 1 {
    return false
  }
  // AV_PIX_FMT_0RGB32 is BGR0 on little-endian hosts.
  info.red == 2 &&
  info.green == 1 &&
  info.blue == 0 &&
  info.alpha_slot < 0 &&
  (match layout {
    Packed(4) => true
    _ => false
  })
}

///|
fn video_extra19_read_u32(
  data : FixedArray[Byte],
  offset : Int32,
) -> UInt32 {
  let b0 = (data[offset].to_int() & 0xFF).reinterpret_as_uint()
  let b1 = (data[offset + 1].to_int() & 0xFF).reinterpret_as_uint()
  let b2 = (data[offset + 2].to_int() & 0xFF).reinterpret_as_uint()
  let b3 = (data[offset + 3].to_int() & 0xFF).reinterpret_as_uint()
  b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
}

///|
fn video_extra19_write_u32(
  data : FixedArray[Byte],
  offset : Int32,
  value : UInt32,
) -> Unit {
  data[offset] = (value & 0xFFU).reinterpret_as_int().to_byte()
  data[offset + 1] = ((value >> 8) & 0xFFU).reinterpret_as_int().to_byte()
  data[offset + 2] = ((value >> 16) & 0xFFU).reinterpret_as_int().to_byte()
  data[offset + 3] = ((value >> 24) & 0xFFU).reinterpret_as_int().to_byte()
}

///|
fn video_extra19_xbr_yuv(pixel : UInt32) -> UInt32 {
  let r = ((pixel >> 16) & 0xFFU).reinterpret_as_int()
  let g = ((pixel >> 8) & 0xFFU).reinterpret_as_int()
  let b = (pixel & 0xFFU).reinterpret_as_int()
  let rg = r - g
  let bg = b - g
  let uq = (-169 * rg + 500 * bg) / 1000
  let vq = (500 * rg - 81 * bg) / 1000
  let u = uq.reinterpret_as_uint() + 128U
  let v = vq.reinterpret_as_uint() + 128U
  let y = (299 * rg + 1000 * g + 114 * bg) / 1000
  (y.reinterpret_as_uint() << 16) + (u << 8) + v
}

///|
fn video_extra19_absdiff_u32(a : UInt32, b : UInt32) -> UInt32 {
  if a >= b {
    a - b
  } else {
    b - a
  }
}

///|
fn video_extra19_xbr_df(x : UInt32, y : UInt32) -> UInt32 {
  let yuv1 = video_extra19_xbr_yuv(x & 0xFFFFFFU)
  let yuv2 = video_extra19_xbr_yuv(y & 0xFFFFFFU)
  (video_extra19_absdiff_u32(yuv1 & 0xFF0000U, yuv2 & 0xFF0000U) >> 16) +
  (video_extra19_absdiff_u32(yuv1 & 0x00FF00U, yuv2 & 0x00FF00U) >> 8) +
  video_extra19_absdiff_u32(yuv1 & 0x0000FFU, yuv2 & 0x0000FFU)
}

///|
fn video_extra19_xbr_eq(x : UInt32, y : UInt32) -> Bool {
  video_extra19_xbr_df(x, y) < 155U
}

///|
fn video_extra19_blend_base(
  a : UInt32,
  b : UInt32,
  m : UInt32,
  s : Int32,
) -> UInt32 {
  let rb_mask : UInt32 = 0x00FF00FFU
  let g_mask : UInt32 = 0x0000FF00U
  let arb = a & rb_mask
  let brb = b & rb_mask
  let rb = rb_mask & (arb + (((brb - arb) * m) >> s))
  let ag = a & g_mask
  let bg = b & g_mask
  let g = g_mask & (ag + (((bg - ag) * m) >> s))
  rb | g
}

///|
fn video_extra19_blend_128(a : UInt32, b : UInt32) -> UInt32 {
  let lb : UInt32 = 0x00FEFEFEU
  ((a & lb) >> 1) + ((b & lb) >> 1)
}

///|
fn video_extra19_blend_32(a : UInt32, b : UInt32) -> UInt32 {
  video_extra19_blend_base(a, b, 1U, 3)
}

///|
fn video_extra19_blend_64(a : UInt32, b : UInt32) -> UInt32 {
  video_extra19_blend_base(a, b, 1U, 2)
}

///|
fn video_extra19_blend_192(a : UInt32, b : UInt32) -> UInt32 {
  video_extra19_blend_base(a, b, 3U, 2)
}

///|
fn video_extra19_blend_224(a : UInt32, b : UInt32) -> UInt32 {
  video_extra19_blend_base(a, b, 7U, 3)
}

///|
fn video_extra19_filt2(
  out : FixedArray[UInt32],
  base : Int32,
  pe : UInt32,
  pi : UInt32,
  ph : UInt32,
  pf : UInt32,
  pg : UInt32,
  pc : UInt32,
  pd : UInt32,
  pb : UInt32,
  pa : UInt32,
  g5 : UInt32,
  c4 : UInt32,
  g0 : UInt32,
  d0 : UInt32,
  c1 : UInt32,
  b1 : UInt32,
  f4 : UInt32,
  i4 : UInt32,
  h5 : UInt32,
  i5 : UInt32,
  a0 : UInt32,
  a1 : UInt32,
  n0 : Int32,
  n1 : Int32,
  n2 : Int32,
  n3 : Int32,
) -> Unit {
  let _ = (pa, g5, c4, g0, d0, c1, b1, a0, a1, n0)
  if pe != ph && pe != pf {
    let e = video_extra19_xbr_df(pe, pc) +
      video_extra19_xbr_df(pe, pg) +
      video_extra19_xbr_df(pi, h5) +
      video_extra19_xbr_df(pi, f4) +
      (video_extra19_xbr_df(ph, pf) << 2)
    let i = video_extra19_xbr_df(ph, pd) +
      video_extra19_xbr_df(ph, i5) +
      video_extra19_xbr_df(pf, i4) +
      video_extra19_xbr_df(pf, pb) +
      (video_extra19_xbr_df(pe, pi) << 2)
    if e <= i {
      let px = if video_extra19_xbr_df(pe, pf) <=
        video_extra19_xbr_df(pe, ph) {
        pf
      } else {
        ph
      }
      if e < i &&
        ((!video_extra19_xbr_eq(pf, pb) &&
        !video_extra19_xbr_eq(ph, pd)) ||
        (video_extra19_xbr_eq(pe, pi) &&
        (!video_extra19_xbr_eq(pf, i4) &&
        !video_extra19_xbr_eq(ph, i5))) ||
        video_extra19_xbr_eq(pe, pg) ||
        video_extra19_xbr_eq(pe, pc)) {
        let ke = video_extra19_xbr_df(pf, pg)
        let ki = video_extra19_xbr_df(ph, pc)
        let left = (ke << 1) <= ki && pe != pg && pd != pg
        let up = ke >= (ki << 1) && pe != pc && pb != pc
        if left && up {
          out[base + n3] = video_extra19_blend_224(out[base + n3], px)
          out[base + n2] = video_extra19_blend_64(out[base + n2], px)
          out[base + n1] = out[base + n2]
        } else if left {
          out[base + n3] = video_extra19_blend_192(out[base + n3], px)
          out[base + n2] = video_extra19_blend_64(out[base + n2], px)
        } else if up {
          out[base + n3] = video_extra19_blend_192(out[base + n3], px)
          out[base + n1] = video_extra19_blend_64(out[base + n1], px)
        } else {
          out[base + n3] = video_extra19_blend_128(out[base + n3], px)
        }
      } else {
        out[base + n3] = video_extra19_blend_128(out[base + n3], px)
      }
    }
  }
}

///|
fn video_extra19_filt3(
  out : FixedArray[UInt32],
  base : Int32,
  pe : UInt32,
  pi : UInt32,
  ph : UInt32,
  pf : UInt32,
  pg : UInt32,
  pc : UInt32,
  pd : UInt32,
  pb : UInt32,
  pa : UInt32,
  g5 : UInt32,
  c4 : UInt32,
  g0 : UInt32,
  d0 : UInt32,
  c1 : UInt32,
  b1 : UInt32,
  f4 : UInt32,
  i4 : UInt32,
  h5 : UInt32,
  i5 : UInt32,
  a0 : UInt32,
  a1 : UInt32,
  n0 : Int32,
  n1 : Int32,
  n2 : Int32,
  n3 : Int32,
  n4 : Int32,
  n5 : Int32,
  n6 : Int32,
  n7 : Int32,
  n8 : Int32,
) -> Unit {
  let _ = (pa, g5, c4, g0, d0, c1, b1, a0, a1, n0, n1, n3, n4)
  if pe != ph && pe != pf {
    let e = video_extra19_xbr_df(pe, pc) +
      video_extra19_xbr_df(pe, pg) +
      video_extra19_xbr_df(pi, h5) +
      video_extra19_xbr_df(pi, f4) +
      (video_extra19_xbr_df(ph, pf) << 2)
    let i = video_extra19_xbr_df(ph, pd) +
      video_extra19_xbr_df(ph, i5) +
      video_extra19_xbr_df(pf, i4) +
      video_extra19_xbr_df(pf, pb) +
      (video_extra19_xbr_df(pe, pi) << 2)
    if e <= i {
      let px = if video_extra19_xbr_df(pe, pf) <=
        video_extra19_xbr_df(pe, ph) {
        pf
      } else {
        ph
      }
      if e < i &&
        ((!video_extra19_xbr_eq(pf, pb) &&
        !video_extra19_xbr_eq(pf, pc)) ||
        (!video_extra19_xbr_eq(ph, pd) &&
        !video_extra19_xbr_eq(ph, pg)) ||
        (video_extra19_xbr_eq(pe, pi) &&
        ((!video_extra19_xbr_eq(pf, f4) &&
        !video_extra19_xbr_eq(pf, i4)) ||
        (!video_extra19_xbr_eq(ph, h5) &&
        !video_extra19_xbr_eq(ph, i5)))) ||
        video_extra19_xbr_eq(pe, pg) ||
        video_extra19_xbr_eq(pe, pc)) {
        let ke = video_extra19_xbr_df(pf, pg)
        let ki = video_extra19_xbr_df(ph, pc)
        let left = (ke << 1) <= ki && pe != pg && pd != pg
        let up = ke >= (ki << 1) && pe != pc && pb != pc
        if left && up {
          out[base + n7] = video_extra19_blend_192(out[base + n7], px)
          out[base + n6] = video_extra19_blend_64(out[base + n6], px)
          out[base + n5] = out[base + n7]
          out[base + n2] = out[base + n6]
          out[base + n8] = px
        } else if left {
          out[base + n7] = video_extra19_blend_192(out[base + n7], px)
          out[base + n5] = video_extra19_blend_64(out[base + n5], px)
          out[base + n6] = video_extra19_blend_64(out[base + n6], px)
          out[base + n8] = px
        } else if up {
          out[base + n5] = video_extra19_blend_192(out[base + n5], px)
          out[base + n7] = video_extra19_blend_64(out[base + n7], px)
          out[base + n2] = video_extra19_blend_64(out[base + n2], px)
          out[base + n8] = px
        } else {
          out[base + n8] = video_extra19_blend_224(out[base + n8], px)
          out[base + n5] = video_extra19_blend_32(out[base + n5], px)
          out[base + n7] = video_extra19_blend_32(out[base + n7], px)
        }
      } else {
        out[base + n8] = video_extra19_blend_128(out[base + n8], px)
      }
    }
  }
}

///|
fn video_extra19_filt4(
  out : FixedArray[UInt32],
  base : Int32,
  pe : UInt32,
  pi : UInt32,
  ph : UInt32,
  pf : UInt32,
  pg : UInt32,
  pc : UInt32,
  pd : UInt32,
  pb : UInt32,
  pa : UInt32,
  g5 : UInt32,
  c4 : UInt32,
  g0 : UInt32,
  d0 : UInt32,
  c1 : UInt32,
  b1 : UInt32,
  f4 : UInt32,
  i4 : UInt32,
  h5 : UInt32,
  i5 : UInt32,
  a0 : UInt32,
  a1 : UInt32,
  n15 : Int32,
  n14 : Int32,
  n11 : Int32,
  n3 : Int32,
  n7 : Int32,
  n10 : Int32,
  n13 : Int32,
  n12 : Int32,
  n9 : Int32,
  n6 : Int32,
  n2 : Int32,
  n1 : Int32,
  n5 : Int32,
  n8 : Int32,
  n4 : Int32,
  n0 : Int32,
) -> Unit {
  let _ = (pa, g5, c4, g0, d0, c1, b1, a0, a1, n0, n1, n2, n4, n5, n6, n8, n9)
  if pe != ph && pe != pf {
    let e = video_extra19_xbr_df(pe, pc) +
      video_extra19_xbr_df(pe, pg) +
      video_extra19_xbr_df(pi, h5) +
      video_extra19_xbr_df(pi, f4) +
      (video_extra19_xbr_df(ph, pf) << 2)
    let i = video_extra19_xbr_df(ph, pd) +
      video_extra19_xbr_df(ph, i5) +
      video_extra19_xbr_df(pf, i4) +
      video_extra19_xbr_df(pf, pb) +
      (video_extra19_xbr_df(pe, pi) << 2)
    if e <= i {
      let px = if video_extra19_xbr_df(pe, pf) <=
        video_extra19_xbr_df(pe, ph) {
        pf
      } else {
        ph
      }
      if e < i &&
        ((!video_extra19_xbr_eq(pf, pb) &&
        !video_extra19_xbr_eq(ph, pd)) ||
        (video_extra19_xbr_eq(pe, pi) &&
        (!video_extra19_xbr_eq(pf, i4) &&
        !video_extra19_xbr_eq(ph, i5))) ||
        video_extra19_xbr_eq(pe, pg) ||
        video_extra19_xbr_eq(pe, pc)) {
        let ke = video_extra19_xbr_df(pf, pg)
        let ki = video_extra19_xbr_df(ph, pc)
        let left = (ke << 1) <= ki && pe != pg && pd != pg
        let up = ke >= (ki << 1) && pe != pc && pb != pc
        if left && up {
          out[base + n13] = video_extra19_blend_192(out[base + n13], px)
          out[base + n12] = video_extra19_blend_64(out[base + n12], px)
          out[base + n15] = px
          out[base + n14] = px
          out[base + n11] = px
          out[base + n10] = out[base + n12]
          out[base + n3] = out[base + n12]
          out[base + n7] = out[base + n13]
        } else if left {
          out[base + n11] = video_extra19_blend_192(out[base + n11], px)
          out[base + n13] = video_extra19_blend_192(out[base + n13], px)
          out[base + n10] = video_extra19_blend_64(out[base + n10], px)
          out[base + n12] = video_extra19_blend_64(out[base + n12], px)
          out[base + n14] = px
          out[base + n15] = px
        } else if up {
          out[base + n14] = video_extra19_blend_192(out[base + n14], px)
          out[base + n7] = video_extra19_blend_192(out[base + n7], px)
          out[base + n10] = video_extra19_blend_64(out[base + n10], px)
          out[base + n3] = video_extra19_blend_64(out[base + n3], px)
          out[base + n11] = px
          out[base + n15] = px
        } else {
          out[base + n11] = video_extra19_blend_128(out[base + n11], px)
          out[base + n14] = video_extra19_blend_128(out[base + n14], px)
          out[base + n15] = px
        }
      } else {
        out[base + n15] = video_extra19_blend_128(out[base + n15], px)
      }
    }
  }
}

///|
fn video_pixel_xbr(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoXbrOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra19_xbr_compatible(layout, info) {
    raise VideoGeometryError("xbr does not support this pixel format")
  }
  if options.n < 2 || options.n > 4 {
    raise VideoGeometryError("xbr: scale factor must be between 2 and 4")
  }
  let n = options.n
  let width = frame.width
  let height = frame.height
  let src = video_pixel_copy(frame)
  let pixels = FixedArray::make(width * height, (0 : UInt32))
  for y in 0..<height {
    for x in 0..<width {
      pixels[y * width + x] = video_extra19_read_u32(
        src,
        (y * width + x) * 4,
      )
    }
  }
  let out_w = width * n
  let out_h = height * n
  let out_pixels = FixedArray::make(out_w * out_h, (0 : UInt32))
  let nl = out_w
  let nl1 = nl + nl
  let nl2 = nl1 + nl
  for y in 0..<height {
    let ym2 = video_extra18_clip_i(y - 2, 0, height - 1)
    let ym1 = video_extra18_clip_i(y - 1, 0, height - 1)
    let yp1 = video_extra18_clip_i(y + 1, 0, height - 1)
    let yp2 = video_extra18_clip_i(y + 2, 0, height - 1)
    for x in 0..<width {
      let xm2 = video_extra18_clip_i(x - 2, 0, width - 1)
      let xm1 = video_extra18_clip_i(x - 1, 0, width - 1)
      let xp1 = video_extra18_clip_i(x + 1, 0, width - 1)
      let xp2 = video_extra18_clip_i(x + 2, 0, width - 1)
      let b1 = pixels[ym2 * width + x]
      let c1 = pixels[ym2 * width + xp1]
      let a1 = pixels[ym2 * width + xm1]
      let pb = pixels[ym1 * width + x]
      let pa = pixels[ym1 * width + xm1]
      let a0 = pixels[ym1 * width + xm2]
      let pc = pixels[ym1 * width + xp1]
      let c4 = pixels[ym1 * width + xp2]
      let pe = pixels[y * width + x]
      let pd = pixels[y * width + xm1]
      let d0 = pixels[y * width + xm2]
      let pf = pixels[y * width + xp1]
      let f4 = pixels[y * width + xp2]
      let ph = pixels[yp1 * width + x]
      let pg = pixels[yp1 * width + xm1]
      let g0 = pixels[yp1 * width + xm2]
      let pi = pixels[yp1 * width + xp1]
      let i4 = pixels[yp1 * width + xp2]
      let h5 = pixels[yp2 * width + x]
      let g5 = pixels[yp2 * width + xm1]
      let i5 = pixels[yp2 * width + xp1]
      let base = (y * n) * out_w + x * n
      for ty in 0..<n {
        for tx in 0..<n {
          out_pixels[base + ty * out_w + tx] = pe
        }
      }
      if n == 2 {
        video_extra19_filt2(
          out_pixels, base, pe, pi, ph, pf, pg, pc, pd, pb, pa, g5, c4, g0,
          d0, c1, b1, f4, i4, h5, i5, a0, a1, 0, 1, nl, nl + 1,
        )
        video_extra19_filt2(
          out_pixels, base, pe, pc, pf, pb, pi, pa, ph, pd, pg, i4, a1, i5,
          h5, a0, d0, b1, c1, f4, c4, g5, g0, nl, 0, nl + 1, 1,
        )
        video_extra19_filt2(
          out_pixels, base, pe, pa, pb, pd, pc, pg, pf, ph, pi, c1, g0, c4,
          f4, g5, h5, d0, a0, b1, a1, i4, i5, nl + 1, nl, 1, 0,
        )
        video_extra19_filt2(
          out_pixels, base, pe, pg, pd, ph, pa, pi, pb, pf, pc, a0, i5, a1,
          b1, i4, f4, h5, g5, d0, g0, c1, c4, 1, nl + 1, 0, nl,
        )
      } else if n == 3 {
        video_extra19_filt3(
          out_pixels, base, pe, pi, ph, pf, pg, pc, pd, pb, pa, g5, c4, g0,
          d0, c1, b1, f4, i4, h5, i5, a0, a1, 0, 1, 2, nl, nl + 1, nl + 2,
          nl1, nl1 + 1, nl1 + 2,
        )
        video_extra19_filt3(
          out_pixels, base, pe, pc, pf, pb, pi, pa, ph, pd, pg, i4, a1, i5,
          h5, a0, d0, b1, c1, f4, c4, g5, g0, nl1, nl, 0, nl1 + 1, nl + 1, 1,
          nl1 + 2, nl + 2, 2,
        )
        video_extra19_filt3(
          out_pixels, base, pe, pa, pb, pd, pc, pg, pf, ph, pi, c1, g0, c4,
          f4, g5, h5, d0, a0, b1, a1, i4, i5, nl1 + 2, nl1 + 1, nl1, nl + 2,
          nl + 1, nl, 2, 1, 0,
        )
        video_extra19_filt3(
          out_pixels, base, pe, pg, pd, ph, pa, pi, pb, pf, pc, a0, i5, a1,
          b1, i4, f4, h5, g5, d0, g0, c1, c4, 2, nl + 2, nl1 + 2, 1, nl + 1,
          nl1 + 1, 0, nl, nl1,
        )
      } else {
        video_extra19_filt4(
          out_pixels, base, pe, pi, ph, pf, pg, pc, pd, pb, pa, g5, c4, g0,
          d0, c1, b1, f4, i4, h5, i5, a0, a1, nl2 + 3, nl2 + 2, nl1 + 3, 3,
          nl + 3, nl1 + 2, nl2 + 1, nl2, nl1 + 1, nl + 2, 2, 1, nl + 1, nl1,
          nl, 0,
        )
        video_extra19_filt4(
          out_pixels, base, pe, pc, pf, pb, pi, pa, ph, pd, pg, i4, a1, i5,
          h5, a0, d0, b1, c1, f4, c4, g5, g0, 3, nl + 3, 2, 0, 1, nl + 2,
          nl1 + 3, nl2 + 3, nl1 + 2, nl + 1, nl, nl1, nl1 + 1, nl2 + 2,
          nl2 + 1, nl2,
        )
        video_extra19_filt4(
          out_pixels, base, pe, pa, pb, pd, pc, pg, pf, ph, pi, c1, g0, c4,
          f4, g5, h5, d0, a0, b1, a1, i4, i5, 0, 1, nl, nl2, nl1, nl + 1, 2,
          3, nl + 2, nl1 + 1, nl2 + 1, nl2 + 2, nl1 + 2, nl + 3, nl1 + 3,
          nl2 + 3,
        )
        video_extra19_filt4(
          out_pixels, base, pe, pg, pd, ph, pa, pi, pb, pf, pc, a0, i5, a1,
          b1, i4, f4, h5, g5, d0, g0, c1, c4, nl2, nl1, nl2 + 1, nl2 + 3,
          nl2 + 2, nl1 + 1, nl, 0, nl + 1, nl1 + 2, nl1 + 3, nl + 3, nl + 2,
          1, 2, 3,
        )
      }
    }
  }
  let out = FixedArray::make(out_w * out_h * 4, (0 : Byte))
  for i in 0..<(out_w * out_h) {
    video_extra19_write_u32(out, i * 4, out_pixels[i])
  }
  { width: out_w, height: out_h, data: Bytes::from_array(out[:]) }
}

///|
fn video_extra19_premultiply_compatible(
  layout : VideoLayout,
  info : VideoPixelInfo,
) -> Bool {
  if info.big_endian || !info.alpha {
    return false
  }
  match layout {
    PlanarYuv(sample_bytes~, chroma_w_shift~, chroma_h_shift~, alpha~) =>
      info.model is YuvModel &&
      alpha &&
      sample_bytes == info.component_bytes &&
      !info.full_range &&
      chroma_w_shift == 0 &&
      chroma_h_shift == 0 &&
      (match info.depth {
        8 | 9 | 10 | 12 | 16 => true
        _ => false
      })
    PlanarRgb(sample_bytes~, alpha~) => {
      if info.model != RgbModel ||
        !alpha ||
        sample_bytes != info.component_bytes {
        return false
      }
      if info.is_float {
        info.depth == 32 && info.component_bytes == 4
      } else {
        match info.depth {
          8 | 10 | 12 | 16 => true
          _ => false
        }
      }
    }
    _ => false
  }
}

///|
fn video_pixel_premultiply(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoPremultiplyOptions,
  inverse : Bool,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra19_premultiply_compatible(layout, info) {
    raise VideoGeometryError(
      "premultiply does not support this pixel format",
    )
  }
  if !options.inplace {
    raise VideoGeometryError(
      "premultiply requires inplace=1 in the single-input restricted chain",
    )
  }
  if options.planes < 0 || options.planes > 15 {
    raise VideoGeometryError("premultiply: planes must be between 0 and 15")
  }
  let width = frame.width
  let height = frame.height
  let spans = video_pixel_plane_spans(width, height, video_planes(layout))
  let alpha_span = spans[3]
  let src = video_pixel_copy(frame)
  let out = video_pixel_copy(frame)
  let yuv = match layout {
    PlanarYuv(..) => true
    _ => false
  }
  let f32_mode = info.is_float
  let depth = if f32_mode { 16 } else { info.depth }
  let bytes = info.component_bytes
  let max_value = (1 << depth) - 1
  let half = 1 << (depth - 1)
  let offset = 16 << (depth - 8)
  for p in 0..<spans.length() {
    if p == 3 || ((1 << p) & options.planes) == 0 {
      continue
    }
    let span = spans[p]
    let is_chroma = yuv && (p == 1 || p == 2)
    let is_luma = yuv && p == 0
    for y in 0..<height {
      for x in 0..<width {
        let so = span.offset + (y * span.width + x) * span.step
        let ao = alpha_span.offset + (y * width + x) * alpha_span.step
        if f32_mode {
          let m = video_extra8_read_f32(src, so)
          let a = video_extra8_read_f32(src, ao)
          let result = if inverse {
            if a > 0.0F {
              m / a
            } else {
              m
            }
          } else {
            m * a
          }
          video_extra8_write_f32(out, so, result)
        } else {
          let m = video_pixel_read(src, so, bytes, false)
          let a = video_pixel_read(src, ao, bytes, false)
          let result = if inverse {
            if depth == 8 {
              if is_chroma {
                if a > 0 && a < 255 {
                  let v = ((m - 128) * 255) / a + 128
                  if v < 255 {
                    v
                  } else {
                    255
                  }
                } else {
                  m
                }
              } else if is_luma {
                if a > 0 && a < 255 {
                  let base = m - offset
                  let pos = if base > 0 { base } else { 0 }
                  let v = (pos * 255) / a + offset
                  if v < 255 {
                    v
                  } else {
                    255
                  }
                } else {
                  m
                }
              } else {
                if a > 0 && a < 255 {
                  let v = (m * 255) / a
                  if v < 255 {
                    v
                  } else {
                    255
                  }
                } else {
                  m
                }
              }
            } else {
              if is_chroma {
                if a > 0 && a < max_value {
                  let v = ((m - half).to_int64() * max_value.to_int64()) /
                    a.to_int64()
                  let clamped = video_extra18_clip_i(
                    v.to_int(),
                    -half,
                    half - 1,
                  )
                  clamped + half
                } else {
                  m
                }
              } else if is_luma {
                if a > 0 && a < max_value {
                  let base = m - offset
                  let pos = if base > 0 { base } else { 0 }
                  let v : UInt64 = pos.reinterpret_as_uint().to_uint64() *
                    max_value.reinterpret_as_uint().to_uint64() /
                    a.reinterpret_as_uint().to_uint64() +
                    offset.reinterpret_as_uint().to_uint64()
                  let capped = if v > max_value.reinterpret_as_uint().to_uint64() {
                    max_value
                  } else {
                    v.to_int()
                  }
                  video_extra18_clip_i(capped, 0, max_value)
                } else {
                  m
                }
              } else {
                if a > 0 && a < max_value {
                  let v : UInt64 = m.reinterpret_as_uint().to_uint64() *
                    max_value.reinterpret_as_uint().to_uint64() /
                    a.reinterpret_as_uint().to_uint64()
                  if v > max_value.reinterpret_as_uint().to_uint64() {
                    max_value
                  } else {
                    v.to_int()
                  }
                } else {
                  m
                }
              }
            }
          } else {
            if depth == 8 {
              if is_chroma {
                (((m - 128) * a) >> 8) + 128
              } else if is_luma {
                ((((m - offset) * a) + 128) >> 8) + offset
              } else {
                ((m * a) + 128) >> 8
              }
            } else {
              if is_chroma {
                ((((m - half).to_int64() * a.to_int64()) >> depth) +
                half.to_int64()).to_int()
              } else if is_luma {
                (((((m - offset).to_int64() * a.to_int64()) + half.to_int64()) >>
                depth) +
                offset.to_int64()).to_int()
              } else {
                let v : UInt32 = m.reinterpret_as_uint() *
                  a.reinterpret_as_uint() + half.reinterpret_as_uint()
                (v >> depth).reinterpret_as_int()
              }
            }
          }
          video_pixel_write(out, so, bytes, false, result)
        }
      }
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_pixel_premultiply_dynamic(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra19_premultiply_compatible(layout, info) {
    raise VideoGeometryError(
      "premultiply_dynamic does not support this pixel format",
    )
  }
  // Raw frames carry no alpha_mode metadata; FFmpeg's dynamic filter sees
  // equal input/output modes and clones the frame unchanged.
  { width: frame.width, height: frame.height, data: frame.data }
}
