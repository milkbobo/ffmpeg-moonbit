// Additional pixel-domain video filters ported from FFmpeg 9.0.3:
// libavfilter/vf_scroll.c, libavfilter/vf_removegrain.c,
// libavfilter/vf_noise.c and libavfilter/vf_noise.h.
//
// Copyright (c) 2026 the ffmpeg/moonbit contributors
// Licensed under LGPL-2.1-or-later. See LICENSE.md.
//
// Copyright (c) 2019 Paul B Mahol
// Copyright (c) 2012 Laurent de Soras
// Copyright (c) 2013 Fredrik Mellbin
// Copyright (c) 2015 Paul B Mahol
// Copyright (c) 2015 James Darnley
// Copyright (c) 2002 Michael Niedermayer <michaelni@gmx.at>
// Copyright (c) 2013 Paul B Mahol
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY, including the implied
// warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// `scroll` options: scroll speeds and initial positions.
pub(all) struct VideoScrollOptions {
  horizontal : Double
  vertical : Double
  hpos : Double
  vpos : Double
}

///|
/// `removegrain` options: per-plane modes (0 to 24).
pub(all) struct VideoRemoveGrainOptions {
  modes : Array[Int32]
}

///|
/// `noise` options: all-component defaults plus four component parameter
/// sets (seed, strength, flags).
pub(all) struct VideoNoiseOptions {
  all_seed : Int32
  all_strength : Int32
  all_flags : Int32
  seeds : Array[Int32]
  strengths : Array[Int32]
  flags : Array[Int32]
}

///|
let video_extra10_noise_max_noise : Int32 = 5120

///|
let video_extra10_noise_max_shift : Int32 = 1024

///|
let video_extra10_noise_max_res : Int32 = 4096

///|
let video_extra10_noise_patt : Array[Int32] = [-1, 0, 1, 0]

///|
priv struct VideoNoiseParamRuntime {
  lfg : AVLFG
  noise : FixedArray[Int32]
  prev_shift : FixedArray[Int32]
  rand_shift : FixedArray[Int32]
  mut rand_shift_init : Bool
}

///|
priv struct VideoNoiseRuntime {
  mut initialized : Bool
  mut params : Array[VideoNoiseParamRuntime]
}

///|
fn video_noise_runtime_new() -> VideoNoiseRuntime {
  { initialized: false, params: [] }
}

///|
fn video_extra10_fmodf(x : Float, y : Float) -> Float {
  let q = video_pixel_trunc((x / y).to_double())
  x - Float::from_int(q) * y
}

///|
fn video_extra10_ceil_shift(value : Int32, shift : Int32) -> Int32 {
  if shift == 0 {
    value
  } else {
    (value + (1 << shift) - 1) >> shift
  }
}

///|
fn video_pixel_scroll(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoScrollOptions,
  state : VideoFrameFilterState,
  index : Int32,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra9_avgblur_compatible(layout, info) {
    raise VideoGeometryError("scroll does not support this pixel format")
  }
  let width_f = Float::from_int(frame.width)
  let height_f = Float::from_int(frame.height)
  if !state.scroll_init[index] {
    let h_ipos = Float::from_double(options.hpos)
    let v_ipos = Float::from_double(options.vpos)
    state.scroll_h_pos[index] = (1.0F - h_ipos) * width_f
    state.scroll_v_pos[index] = (1.0F - v_ipos) * height_f
    state.scroll_init[index] = true
  }
  let h_pos = video_extra10_fmodf(state.scroll_h_pos[index], width_f)
  let v_pos = video_extra10_fmodf(state.scroll_v_pos[index], height_f)
  let mut h_int = video_pixel_trunc(h_pos.to_double())
  let mut v_int = video_pixel_trunc(v_pos.to_double())
  if h_int < 0 {
    h_int += frame.width
  }
  if v_int < 0 {
    v_int += frame.height
  }
  let (hsub, vsub) = match layout {
    PlanarYuv(chroma_w_shift~, chroma_h_shift~, ..) =>
      (chroma_w_shift, chroma_h_shift)
    _ => (0, 0)
  }
  let bytes = info.component_bytes
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  let out = video_pixel_copy(frame)
  for p in 0..<spans.length() {
    let span = spans[p]
    let chroma = p == 1 || p == 2
    let pos_v = if chroma {
      video_extra10_ceil_shift(v_int, vsub)
    } else {
      v_int
    }
    let pos_h_pixels = if chroma {
      video_extra10_ceil_shift(h_int, hsub)
    } else {
      h_int
    }
    let w_bytes = span.width * bytes
    let pos_h = pos_h_pixels * bytes
    let shift_mod = if w_bytes > 0 {
      pos_h % w_bytes
    } else {
      0
    }
    let stride = w_bytes
    for y in 0..<span.height {
      let yy = (y + pos_v) % span.height
      let dst_base = span.offset + y * stride
      let src_base = span.offset + yy * stride
      for i in 0..<w_bytes {
        out[dst_base + i] = frame.data[
          src_base + (i + shift_mod) % w_bytes
        ]
      }
    }
  }
  state.scroll_h_pos[index] = h_pos +
  Float::from_double(options.horizontal) * width_f
  state.scroll_v_pos[index] = v_pos +
  Float::from_double(options.vertical) * height_f
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_extra10_removegrain_compatible(
  layout : VideoLayout,
  info : VideoPixelInfo,
) -> Bool {
  if info.is_float || info.big_endian || info.depth != 8 {
    return false
  }
  match layout {
    Packed(_) => info.model is GrayModel && !info.alpha
    PlanarYuv(
      sample_bytes~,
      chroma_w_shift~,
      chroma_h_shift~,
      alpha~,
    ) => {
      let sampling = video_extra8_sampling(chroma_w_shift, chroma_h_shift)
      let allowed = if info.full_range {
        !info.alpha &&
        (sampling == 411 ||
        sampling == 420 ||
        sampling == 422 ||
        sampling == 440 ||
        sampling == 444)
      } else if info.alpha {
        sampling == 420 || sampling == 422 || sampling == 444
      } else {
        sampling == 410 ||
        sampling == 411 ||
        sampling == 420 ||
        sampling == 422 ||
        sampling == 440 ||
        sampling == 444
      }
      info.model is YuvModel &&
      sample_bytes == 1 &&
      info.component_bytes == 1 &&
      alpha == info.alpha &&
      allowed
    }
    PlanarRgb(sample_bytes~, alpha~) =>
      info.model is RgbModel &&
      sample_bytes == 1 &&
      info.component_bytes == 1 &&
      alpha == info.alpha
    _ => false
  }
}

///|
fn video_extra10_sort8(
  a1 : Int32,
  a2 : Int32,
  a3 : Int32,
  a4 : Int32,
  a5 : Int32,
  a6 : Int32,
  a7 : Int32,
  a8 : Int32,
) -> FixedArray[Int32] {
  let arr = FixedArray::from_array([a1, a2, a3, a4, a5, a6, a7, a8])
  for i in 1..<8 {
    let key = arr[i]
    let mut j = i - 1
    while j >= 0 && arr[j] > key {
      arr[j + 1] = arr[j]
      j -= 1
    }
    arr[j + 1] = key
  }
  arr
}

///|
fn video_extra10_clip_uint16(value : Int32) -> Int32 {
  video_pixel_clip(value, 0, 65535)
}

///|
fn video_extra10_removegrain_value(
  mode : Int32,
  c : Int32,
  a1 : Int32,
  a2 : Int32,
  a3 : Int32,
  a4 : Int32,
  a5 : Int32,
  a6 : Int32,
  a7 : Int32,
  a8 : Int32,
) -> Int32 {
  match mode {
    1 => {
      let s = video_extra10_sort8(a1, a2, a3, a4, a5, a6, a7, a8)
      video_pixel_clip(c, s[0], s[7])
    }
    2 => {
      let s = video_extra10_sort8(a1, a2, a3, a4, a5, a6, a7, a8)
      video_pixel_clip(c, s[1], s[6])
    }
    3 => {
      let s = video_extra10_sort8(a1, a2, a3, a4, a5, a6, a7, a8)
      video_pixel_clip(c, s[2], s[5])
    }
    4 => {
      let s = video_extra10_sort8(a1, a2, a3, a4, a5, a6, a7, a8)
      video_pixel_clip(c, s[3], s[4])
    }
    5 | 6 | 7 | 8 | 9 | 17 | 23 | 24 => {
      let ma1 = if a1 > a8 { a1 } else { a8 }
      let mi1 = if a1 > a8 { a8 } else { a1 }
      let ma2 = if a2 > a7 { a2 } else { a7 }
      let mi2 = if a2 > a7 { a7 } else { a2 }
      let ma3 = if a3 > a6 { a3 } else { a6 }
      let mi3 = if a3 > a6 { a6 } else { a3 }
      let ma4 = if a4 > a5 { a4 } else { a5 }
      let mi4 = if a4 > a5 { a5 } else { a4 }
      if mode >= 23 {
        let d1 = ma1 - mi1
        let d2 = ma2 - mi2
        let d3 = ma3 - mi3
        let d4 = ma4 - mi4
        if mode == 23 {
          let u1 = (c - ma1).min(d1)
          let u2 = (c - ma2).min(d2)
          let u3 = (c - ma3).min(d3)
          let u4 = (c - ma4).min(d4)
          let u = u1.max(u2).max(u3).max(u4).max(0)
          let v1 = (mi1 - c).min(d1)
          let v2 = (mi2 - c).min(d2)
          let v3 = (mi3 - c).min(d3)
          let v4 = (mi4 - c).min(d4)
          let d = v1.max(v2).max(v3).max(v4).max(0)
          c - u + d
        } else {
          let tu1 = c - ma1
          let tu2 = c - ma2
          let tu3 = c - ma3
          let tu4 = c - ma4
          let u1 = tu1.min(d1 - tu1)
          let u2 = tu2.min(d2 - tu2)
          let u3 = tu3.min(d3 - tu3)
          let u4 = tu4.min(d4 - tu4)
          let u = u1.max(u2).max(u3).max(u4).max(0)
          let td1 = mi1 - c
          let td2 = mi2 - c
          let td3 = mi3 - c
          let td4 = mi4 - c
          let v1 = td1.min(d1 - td1)
          let v2 = td2.min(d2 - td2)
          let v3 = td3.min(d3 - td3)
          let v4 = td4.min(d4 - td4)
          let d = v1.max(v2).max(v3).max(v4).max(0)
          c - u + d
        }
      } else if mode == 5 {
        let cli1 = video_pixel_clip(c, mi1, ma1)
        let cli2 = video_pixel_clip(c, mi2, ma2)
        let cli3 = video_pixel_clip(c, mi3, ma3)
        let cli4 = video_pixel_clip(c, mi4, ma4)
        let c1 = (c - cli1).abs()
        let c2 = (c - cli2).abs()
        let c3 = (c - cli3).abs()
        let c4 = (c - cli4).abs()
        let mindiff = c1.min(c2).min(c3).min(c4)
        if mindiff == c4 {
          cli4
        } else if mindiff == c2 {
          cli2
        } else if mindiff == c3 {
          cli3
        } else {
          cli1
        }
      } else if mode == 6 {
        let d1 = ma1 - mi1
        let d2 = ma2 - mi2
        let d3 = ma3 - mi3
        let d4 = ma4 - mi4
        let cli1 = video_pixel_clip(c, mi1, ma1)
        let cli2 = video_pixel_clip(c, mi2, ma2)
        let cli3 = video_pixel_clip(c, mi3, ma3)
        let cli4 = video_pixel_clip(c, mi4, ma4)
        let c1 = video_extra10_clip_uint16(
          ((c - cli1).abs() << 1) + d1,
        )
        let c2 = video_extra10_clip_uint16(
          ((c - cli2).abs() << 1) + d2,
        )
        let c3 = video_extra10_clip_uint16(
          ((c - cli3).abs() << 1) + d3,
        )
        let c4 = video_extra10_clip_uint16(
          ((c - cli4).abs() << 1) + d4,
        )
        let mindiff = c1.min(c2).min(c3).min(c4)
        if mindiff == c4 {
          cli4
        } else if mindiff == c2 {
          cli2
        } else if mindiff == c3 {
          cli3
        } else {
          cli1
        }
      } else if mode == 7 {
        let d1 = ma1 - mi1
        let d2 = ma2 - mi2
        let d3 = ma3 - mi3
        let d4 = ma4 - mi4
        let cli1 = video_pixel_clip(c, mi1, ma1)
        let cli2 = video_pixel_clip(c, mi2, ma2)
        let cli3 = video_pixel_clip(c, mi3, ma3)
        let cli4 = video_pixel_clip(c, mi4, ma4)
        let c1 = (c - cli1).abs() + d1
        let c2 = (c - cli2).abs() + d2
        let c3 = (c - cli3).abs() + d3
        let c4 = (c - cli4).abs() + d4
        let mindiff = c1.min(c2).min(c3).min(c4)
        if mindiff == c4 {
          cli4
        } else if mindiff == c2 {
          cli2
        } else if mindiff == c3 {
          cli3
        } else {
          cli1
        }
      } else if mode == 8 {
        let d1 = ma1 - mi1
        let d2 = ma2 - mi2
        let d3 = ma3 - mi3
        let d4 = ma4 - mi4
        let cli1 = video_pixel_clip(c, mi1, ma1)
        let cli2 = video_pixel_clip(c, mi2, ma2)
        let cli3 = video_pixel_clip(c, mi3, ma3)
        let cli4 = video_pixel_clip(c, mi4, ma4)
        let c1 = video_extra10_clip_uint16((c - cli1).abs() + (d1 << 1))
        let c2 = video_extra10_clip_uint16((c - cli2).abs() + (d2 << 1))
        let c3 = video_extra10_clip_uint16((c - cli3).abs() + (d3 << 1))
        let c4 = video_extra10_clip_uint16((c - cli4).abs() + (d4 << 1))
        let mindiff = c1.min(c2).min(c3).min(c4)
        if mindiff == c4 {
          cli4
        } else if mindiff == c2 {
          cli2
        } else if mindiff == c3 {
          cli3
        } else {
          cli1
        }
      } else if mode == 9 {
        let d1 = ma1 - mi1
        let d2 = ma2 - mi2
        let d3 = ma3 - mi3
        let d4 = ma4 - mi4
        let mindiff = d1.min(d2).min(d3).min(d4)
        if mindiff == d4 {
          video_pixel_clip(c, mi4, ma4)
        } else if mindiff == d2 {
          video_pixel_clip(c, mi2, ma2)
        } else if mindiff == d3 {
          video_pixel_clip(c, mi3, ma3)
        } else {
          video_pixel_clip(c, mi1, ma1)
        }
      } else {
        let l = mi1.max(mi2).max(mi3).max(mi4)
        let u = ma1.min(ma2).min(ma3).min(ma4)
        video_pixel_clip(c, l.min(u), l.max(u))
      }
    }
    10 => {
      let d1 = (c - a1).abs()
      let d2 = (c - a2).abs()
      let d3 = (c - a3).abs()
      let d4 = (c - a4).abs()
      let d5 = (c - a5).abs()
      let d6 = (c - a6).abs()
      let d7 = (c - a7).abs()
      let d8 = (c - a8).abs()
      let mindiff = d1.min(d2).min(d3).min(d4).min(d5).min(d6).min(d7).min(d8)
      if mindiff == d7 {
        a7
      } else if mindiff == d8 {
        a8
      } else if mindiff == d6 {
        a6
      } else if mindiff == d2 {
        a2
      } else if mindiff == d3 {
        a3
      } else if mindiff == d1 {
        a1
      } else if mindiff == d5 {
        a5
      } else {
        a4
      }
    }
    11 | 12 => {
      let sum = 4 * c + 2 * (a2 + a4 + a5 + a7) + a1 + a3 + a6 + a8
      (sum + 8) >> 4
    }
    13 | 14 => {
      let d1 = (a1 - a8).abs()
      let d2 = (a2 - a7).abs()
      let d3 = (a3 - a6).abs()
      let mindiff = d1.min(d2).min(d3)
      if mindiff == d2 {
        (a2 + a7 + 1) >> 1
      } else if mindiff == d3 {
        (a3 + a6 + 1) >> 1
      } else {
        (a1 + a8 + 1) >> 1
      }
    }
    15 | 16 => {
      let d1 = (a1 - a8).abs()
      let d2 = (a2 - a7).abs()
      let d3 = (a3 - a6).abs()
      let mindiff = d1.min(d2).min(d3)
      let average = (2 * (a2 + a7) + a1 + a3 + a6 + a8 + 4) >> 3
      if mindiff == d2 {
        video_pixel_clip(average, a2.min(a7), a2.max(a7))
      } else if mindiff == d3 {
        video_pixel_clip(average, a3.min(a6), a3.max(a6))
      } else {
        video_pixel_clip(average, a1.min(a8), a1.max(a8))
      }
    }
    18 => {
      let d1 = (c - a1).abs().max((c - a8).abs())
      let d2 = (c - a2).abs().max((c - a7).abs())
      let d3 = (c - a3).abs().max((c - a6).abs())
      let d4 = (c - a4).abs().max((c - a5).abs())
      let mindiff = d1.min(d2).min(d3).min(d4)
      if mindiff == d4 {
        video_pixel_clip(c, a4.min(a5), a4.max(a5))
      } else if mindiff == d2 {
        video_pixel_clip(c, a2.min(a7), a2.max(a7))
      } else if mindiff == d3 {
        video_pixel_clip(c, a3.min(a6), a3.max(a6))
      } else {
        video_pixel_clip(c, a1.min(a8), a1.max(a8))
      }
    }
    19 => {
      let sum = a1 + a2 + a3 + a4 + a5 + a6 + a7 + a8
      (sum + 4) >> 3
    }
    20 => {
      let sum = a1 + a2 + a3 + a4 + c + a5 + a6 + a7 + a8
      (sum + 4) / 9
    }
    21 => {
      let l1l = (a1 + a8) >> 1
      let l2l = (a2 + a7) >> 1
      let l3l = (a3 + a6) >> 1
      let l4l = (a4 + a5) >> 1
      let l1h = (a1 + a8 + 1) >> 1
      let l2h = (a2 + a7 + 1) >> 1
      let l3h = (a3 + a6 + 1) >> 1
      let l4h = (a4 + a5 + 1) >> 1
      let mi = l1l.min(l2l).min(l3l).min(l4l)
      let ma = l1h.max(l2h).max(l3h).max(l4h)
      video_pixel_clip(c, mi, ma)
    }
    22 => {
      let l1 = (a1 + a8 + 1) >> 1
      let l2 = (a2 + a7 + 1) >> 1
      let l3 = (a3 + a6 + 1) >> 1
      let l4 = (a4 + a5 + 1) >> 1
      let mi = l1.min(l2).min(l3).min(l4)
      let ma = l1.max(l2).max(l3).max(l4)
      video_pixel_clip(c, mi, ma)
    }
    _ => c
  }
}

///|
fn video_pixel_removegrain(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoRemoveGrainOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra10_removegrain_compatible(layout, info) {
    raise VideoGeometryError("removegrain does not support this pixel format")
  }
  let mut skip_odd = false
  let mut skip_even = false
  for i in 0..<4 {
    let mode = options.modes[i]
    if mode == 13 || mode == 15 {
      skip_odd = true
    }
    if mode == 14 || mode == 16 {
      skip_even = true
    }
  }
  let src = video_pixel_copy(frame)
  let out = video_pixel_copy(frame)
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  for p in 0..<spans.length() {
    let mode = options.modes[p]
    if mode == 0 {
      continue
    }
    let span = spans[p]
    let w = span.width
    let h = span.height
    if w <= 2 || h <= 2 {
      continue
    }
    for y in 1..<(h - 1) {
      if (skip_even && (y & 1) == 0) || (skip_odd && (y & 1) != 0) {
        continue
      }
      for x in 1..<(w - 1) {
        let a1 = video_pixel_read(
          src,
          span.offset + ((y - 1) * w + x - 1) * span.step,
          1,
          false,
        )
        let a2 = video_pixel_read(
          src,
          span.offset + ((y - 1) * w + x) * span.step,
          1,
          false,
        )
        let a3 = video_pixel_read(
          src,
          span.offset + ((y - 1) * w + x + 1) * span.step,
          1,
          false,
        )
        let a4 = video_pixel_read(
          src,
          span.offset + (y * w + x - 1) * span.step,
          1,
          false,
        )
        let c = video_pixel_read(
          src,
          span.offset + (y * w + x) * span.step,
          1,
          false,
        )
        let a5 = video_pixel_read(
          src,
          span.offset + (y * w + x + 1) * span.step,
          1,
          false,
        )
        let a6 = video_pixel_read(
          src,
          span.offset + ((y + 1) * w + x - 1) * span.step,
          1,
          false,
        )
        let a7 = video_pixel_read(
          src,
          span.offset + ((y + 1) * w + x) * span.step,
          1,
          false,
        )
        let a8 = video_pixel_read(
          src,
          span.offset + ((y + 1) * w + x + 1) * span.step,
          1,
          false,
        )
        let result = video_extra10_removegrain_value(
          mode,
          c,
          a1,
          a2,
          a3,
          a4,
          a5,
          a6,
          a7,
          a8,
        )
        video_pixel_write(
          out,
          span.offset + (y * w + x) * span.step,
          1,
          false,
          result,
        )
      }
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_extra10_noise_compatible(
  layout : VideoLayout,
  info : VideoPixelInfo,
) -> Bool {
  match layout {
    PlanarYuv(sample_bytes~, alpha~, ..) =>
      info.model is YuvModel &&
      (((!info.is_float && (info.depth == 8 || info.depth == 16))) ||
      (info.is_float && info.depth == 32)) &&
      sample_bytes == info.component_bytes &&
      alpha == info.alpha
    PlanarRgb(sample_bytes~, alpha~) =>
      info.model is RgbModel &&
      (((!info.is_float && (info.depth == 8 || info.depth == 16))) ||
      (info.is_float && info.depth == 32)) &&
      sample_bytes == info.component_bytes &&
      alpha == info.alpha
    _ => false
  }
}

///|
fn video_extra10_noise_rand_n(lfg : AVLFG, range : Int32) -> Int32 {
  let value = range.to_double() * av_lfg_get(lfg).to_double() / 4294967296.0
  video_pixel_trunc(value)
}

///|
fn video_extra10_build_noise(
  lfg : AVLFG,
  strength : Int32,
  flags : Int32,
) -> FixedArray[Int32] {
  let noise = FixedArray::make(video_extra10_noise_max_noise, 0)
  let mut i = 0
  let mut j = 0
  while i < video_extra10_noise_max_noise {
    let patt = video_extra10_noise_patt[j % 4]
    let mut value : Int32 = 0
    if (flags & 1) != 0 {
      if (flags & 8) != 0 {
        if (flags & 16) != 0 {
          let a = (video_extra10_noise_rand_n(lfg, strength) - strength / 2) /
            6
          let b = patt.to_double() * strength.to_double() * 0.25 / 3.0
          value = video_pixel_trunc(a.to_double() + b)
        } else {
          value = (video_extra10_noise_rand_n(lfg, strength) - strength / 2) /
            3
        }
      } else if (flags & 16) != 0 {
        let a = (video_extra10_noise_rand_n(lfg, strength) - strength / 2) / 2
        let b = patt.to_double() * strength.to_double() * 0.25
        value = video_pixel_trunc(a.to_double() + b)
      } else {
        value = video_extra10_noise_rand_n(lfg, strength) - strength / 2
      }
    } else {
      let mut x1 = 0.0
      let mut x2 = 0.0
      let mut w = 1.0
      while true {
        x1 = 2.0 * av_lfg_get(lfg).to_double() / 4294967296.0 - 1.0
        x2 = 2.0 * av_lfg_get(lfg).to_double() / 4294967296.0 - 1.0
        w = x1 * x1 + x2 * x2
        if w < 1.0 {
          break
        }
      }
      w = ((-2.0 * av_log(w)) / w).sqrt()
      let mut y1 = x1 * w
      y1 *= strength.to_double() / (3.0 : Double).sqrt()
      if (flags & 16) != 0 {
        y1 /= 2.0
        y1 += patt.to_double() * strength.to_double() * 0.35
      }
      y1 = video_extra4_clipf(
        Float::from_double(y1),
        Float::from_double(-128.0),
        Float::from_double(127.0),
      ).to_double()
      if (flags & 8) != 0 {
        y1 /= 3.0
      }
      value = video_pixel_trunc(y1)
    }
    noise[i] = value
    if video_extra10_noise_rand_n(lfg, 6) != 0 {
      j += 1
    }
    i += 1
  }
  noise
}

///|
fn video_extra10_line_noise(
  src : FixedArray[Byte],
  src_base : Int32,
  out : FixedArray[Byte],
  out_base : Int32,
  noise : FixedArray[Int32],
  length : Int32,
  shift : Int32,
) -> Unit {
  for i in 0..<length {
    let value = (src[src_base + i].to_int() & 0xFF) + noise[shift + i]
    out[out_base + i] = video_pixel_clip(value, 0, 255).to_byte()
  }
}

///|
fn video_extra10_line_noise_avg(
  src : FixedArray[Byte],
  src_base : Int32,
  out : FixedArray[Byte],
  out_base : Int32,
  noise : FixedArray[Int32],
  prev_shift : FixedArray[Int32],
  prev_index : Int32,
  length : Int32,
) -> Unit {
  let o0 = prev_shift[prev_index * 3]
  let o1 = prev_shift[prev_index * 3 + 1]
  let o2 = prev_shift[prev_index * 3 + 2]
  for i in 0..<length {
    let n = noise[o0 + i] + noise[o1 + i] + noise[o2 + i]
    let byte = src[src_base + i].to_int() & 0xFF
    let signed = if byte >= 128 { byte - 256 } else { byte }
    out[out_base + i] = ((signed + ((n * signed) >> 7)) & 0xFF).to_byte()
  }
}

///|
fn video_pixel_noise(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoNoiseOptions,
  state : VideoFrameFilterState,
  index : Int32,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra10_noise_compatible(layout, info) {
    raise VideoGeometryError("noise does not support this pixel format")
  }
  let strengths = FixedArray::make(4, 0)
  let flags_arr = FixedArray::make(4, 0)
  for i in 0..<4 {
    strengths[i] = if options.all_strength != 0 {
      options.all_strength
    } else {
      options.strengths[i]
    }
    flags_arr[i] = if options.all_flags != 0 {
      options.all_flags
    } else {
      options.flags[i]
    }
  }
  let runtime = state.noise_states[index]
  if !runtime.initialized {
    let params : Array[VideoNoiseParamRuntime] = []
    for comp in 0..<4 {
      let lfg = av_lfg_new()
      let mut noise = FixedArray::make(0, 0)
      let mut prev_shift = FixedArray::make(0, 0)
      let mut rand_shift = FixedArray::make(0, 0)
      let strength = strengths[comp]
      let flags = flags_arr[comp]
      if strength != 0 {
        let seed = if options.all_seed >= 0 {
          options.all_seed
        } else {
          123457
        }
        av_lfg_init(lfg, (seed + comp * 31415).reinterpret_as_uint())
        noise = video_extra10_build_noise(lfg, strength, flags)
        prev_shift = FixedArray::make(
          video_extra10_noise_max_res * 3,
          0,
        )
        rand_shift = FixedArray::make(video_extra10_noise_max_res, 0)
        for i in 0..<video_extra10_noise_max_res {
          for j in 0..<3 {
            prev_shift[i * 3 + j] = (av_lfg_get(lfg) & 1023U).to_int()
          }
        }
      }
      params.push({
        lfg,
        noise,
        prev_shift,
        rand_shift,
        rand_shift_init: false,
      })
    }
    runtime.params = params
    runtime.initialized = true
  }
  let src = video_pixel_copy(frame)
  let out = video_pixel_copy(frame)
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  for p in 0..<spans.length() {
    let strength = strengths[p]
    if strength == 0 {
      continue
    }
    let param = runtime.params[p]
    let flags = flags_arr[p]
    if !param.rand_shift_init || (flags & 2) != 0 {
      for i in 0..<video_extra10_noise_max_res {
        param.rand_shift[i] = (av_lfg_get(param.lfg) & 1023U).to_int()
      }
      param.rand_shift_init = true
    }
    let span = spans[p]
    let byte_width = span.width * span.step
    for y in 0..<span.height {
      let ix = y & (video_extra10_noise_max_res - 1)
      let shift = param.rand_shift[ix]
      let row_base = span.offset + y * byte_width
      let mut x = 0
      while x < byte_width {
        let length = (byte_width - x).min(video_extra10_noise_max_res)
        if (flags & 8) != 0 {
          video_extra10_line_noise_avg(
            src,
            row_base + x,
            out,
            row_base + x,
            param.noise,
            param.prev_shift,
            ix,
            length,
          )
          param.prev_shift[ix * 3 + shift % 3] = shift
        } else {
          video_extra10_line_noise(
            src,
            row_base + x,
            out,
            row_base + x,
            param.noise,
            length,
            shift,
          )
        }
        x += video_extra10_noise_max_res
      }
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}
