// Additional pixel-domain video filters ported from FFmpeg 9.0.3:
// libavfilter/vf_hqx.c, libavfilter/vf_field.c and libavfilter/vf_mix.c
// (the hqx, field and tmix filters).
//
// Copyright (c) 2026 the ffmpeg/moonbit contributors
// Licensed under LGPL-2.1-or-later. See LICENSE.md.
//
// hqx (vf_hqx.c): Copyright (c) 2014 Clément Bœsch
// Permission to use, copy, modify, and/or distribute this software for any
// purpose with or without fee is hereby granted, provided that the above
// copyright notice and this permission notice appear in all copies.
//
// THE SOFTWARE IS PROVIDED "AS IS" AND THE AUTHOR DISCLAIMS ALL WARRANTIES
// WITH REGARD TO THIS SOFTWARE INCLUDING ALL IMPLIED WARRANTIES OF
// MERCHANTABILITY AND FITNESS. IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR
// ANY SPECIAL, DIRECT, INDIRECT, OR CONSEQUENTIAL DAMAGES OR ANY DAMAGES
// WHATSOEVER RESULTING FROM LOSS OF USE, DATA OR PROFITS, WHETHER IN AN
// ACTION OF CONTRACT, NEGLIGENCE OR OTHER TORTIOUS ACTION, ARISING OUT OF
// OR IN CONNECTION WITH THE USE OR PERFORMANCE OF THIS SOFTWARE.
//
// field (vf_field.c): Copyright (c) 2003 Rich Felker,
// Copyright (c) 2012 Stefano Sabatini; LGPL-2.1-or-later.
// tmix (vf_mix.c): Copyright (c) 2017 Paul B Mahol; LGPL-2.1-or-later.
//
// Original FFmpeg code is ISC (hqx) and LGPL-2.1-or-later (field, tmix);
// this port keeps the same licenses. Distributed WITHOUT ANY WARRANTY,
// including the implied warranty of MERCHANTABILITY or FITNESS FOR A
// PARTICULAR PURPOSE.

///|
/// `hqx` options: scale factor 2, 3 or 4.
pub(all) struct VideoHqxOptions {
  n : Int32
}

///|
/// `field` options: select the top or bottom field.
pub(all) struct VideoFieldOptions {
  top : Bool
}

///|
/// `tmix` options after FFmpeg's `parse_weights`: frame window, parsed
/// per-frame weights, normalization factor, fast-path flag and plane mask.
pub(all) struct VideoTmixOptions {
  frames : Int32
  weights : Array[Float]
  wfactor : Float
  fast : Bool
  planes : Int32
}

///|
/// Per-operation `tmix` runtime: the last `frames` input frames (with the
/// first frame duplicated while the window is filling) and the fast-path
/// running sums.
priv struct VideoTmixRuntime {
  frames : Array[Option[FixedArray[Byte]]]
  mut nb_unique : Int32
  mut sum_int : Array[FixedArray[Int32]]
  mut sum_float : Array[FixedArray[Float]]
  mut sum_ready : Bool
  mut sum_width : Int32
  mut sum_height : Int32
  mut sum_planes : Int32
  mut sum_float_mode : Bool
}

///|
fn video_extra21_hqx_rgb_to_yuv(c : UInt32) -> UInt32 {
  let r = ((c >> 16) & 0xFFU).reinterpret_as_int()
  let g = ((c >> 8) & 0xFFU).reinterpret_as_int()
  let b = (c & 0xFFU).reinterpret_as_int()
  let bg = b - g
  let rg = r - g
  let y = (299 * rg + 1000 * g + 114 * bg) / 1000
  let uq = (-169 * rg + 500 * bg) / 1000
  let vq = (500 * rg - 81 * bg) / 1000
  let u = uq.reinterpret_as_uint() + 128U
  let v = vq.reinterpret_as_uint() + 128U
  let yu = y.reinterpret_as_uint()
  (yu << 16) + (u << 8) + v
}

///|
fn video_extra21_hqx_abs_diff(a : UInt32, b : UInt32) -> Int32 {
  let d = a.reinterpret_as_int() - b.reinterpret_as_int()
  if d < 0 {
    -d
  } else {
    d
  }
}

///|
fn video_extra21_hqx_yuv_diff(yuv1 : UInt32, yuv2 : UInt32) -> Bool {
  let dy = video_extra21_hqx_abs_diff(yuv1 & 0xff0000U, yuv2 & 0xff0000U)
  let du = video_extra21_hqx_abs_diff(yuv1 & 0x00ff00U, yuv2 & 0x00ff00U)
  let dv = video_extra21_hqx_abs_diff(yuv1 & 0x0000ffU, yuv2 & 0x0000ffU)
  dy > 3145728 || du > 1792 || dv > 6
}

///|
fn video_extra21_hqx_interp_2px(
  c1 : UInt32,
  w1 : Int32,
  c2 : UInt32,
  w2 : Int32,
  s : Int32,
) -> UInt32 {
  let uw1 = w1.reinterpret_as_uint()
  let uw2 = w2.reinterpret_as_uint()
  let a1 = ((c1 & 0xff00ff00U) >> 8) * uw1
  let a2 = ((c2 & 0xff00ff00U) >> 8) * uw2
  let high = ((a1 + a2) << (8 - s)) & 0xff00ff00U
  let b1 = (c1 & 0x00ff00ffU) * uw1
  let b2 = (c2 & 0x00ff00ffU) * uw2
  let low = ((b1 + b2) >> s) & 0x00ff00ffU
  high | low
}

///|
fn video_extra21_hqx_interp_3px(
  c1 : UInt32,
  w1 : Int32,
  c2 : UInt32,
  w2 : Int32,
  c3 : UInt32,
  w3 : Int32,
  s : Int32,
) -> UInt32 {
  let uw1 = w1.reinterpret_as_uint()
  let uw2 = w2.reinterpret_as_uint()
  let uw3 = w3.reinterpret_as_uint()
  let a1 = ((c1 & 0xff00ff00U) >> 8) * uw1
  let a2 = ((c2 & 0xff00ff00U) >> 8) * uw2
  let a3 = ((c3 & 0xff00ff00U) >> 8) * uw3
  let high = ((a1 + a2 + a3) << (8 - s)) & 0xff00ff00U
  let b1 = (c1 & 0x00ff00ffU) * uw1
  let b2 = (c2 & 0x00ff00ffU) * uw2
  let b3 = (c3 & 0x00ff00ffU) * uw3
  let low = ((b1 + b2 + b3) >> s) & 0x00ff00ffU
  high | low
}

///|
fn video_extra21_hqx_p(k_shuffled : Int32, m : Int32, r : Int32) -> Bool {
  (k_shuffled & m) == r
}

///|
fn video_extra21_hqx_wdiff(a : UInt32, b : UInt32) -> Bool {
  video_extra21_hqx_yuv_diff(
    video_extra21_hqx_rgb_to_yuv(a),
    video_extra21_hqx_rgb_to_yuv(b),
  )
}

///|
fn video_extra21_hqx_drop4(z : Int32) -> Int32 {
  if z > 4 {
    z - 1
  } else {
    z
  }
}

///|
fn video_extra21_hqx_shf(k : Int32, rot : Bool, n : Int32, p : Int32) -> Int32 {
  let src = video_extra21_hqx_drop4(n)
  let shift = if rot {
    7 - src
  } else {
    src
  }
  let bit = (k >> shift) & 1
  bit << video_extra21_hqx_drop4(p)
}

///|
fn video_extra21_hqx_shuffle(
  k : Int32,
  rot : Bool,
  p0 : Int32,
  p1 : Int32,
  p2 : Int32,
  p3 : Int32,
  p5 : Int32,
  p6 : Int32,
  p7 : Int32,
  p8 : Int32,
) -> Int32 {
  video_extra21_hqx_shf(k, rot, 0, p0) |
  video_extra21_hqx_shf(k, rot, 1, p1) |
  video_extra21_hqx_shf(k, rot, 2, p2) |
  video_extra21_hqx_shf(k, rot, 3, p3) |
  video_extra21_hqx_shf(k, rot, 5, p5) |
  video_extra21_hqx_shf(k, rot, 6, p6) |
  video_extra21_hqx_shf(k, rot, 7, p7) |
  video_extra21_hqx_shf(k, rot, 8, p8)
}

///|
fn video_extra21_hq2x_interp_1x1(
  k : Int32,
  w : FixedArray[UInt32],
  p0 : Int32,
  p1 : Int32,
  p2 : Int32,
  p3 : Int32,
  p4 : Int32,
  p5 : Int32,
  p6 : Int32,
  p7 : Int32,
  p8 : Int32,
) -> UInt32 {
  let ks = video_extra21_hqx_shuffle(
    k,
    false,
    p0,
    p1,
    p2,
    p3,
    p5,
    p6,
    p7,
    p8,
  )
  let w0 = w[p0]
  let w1 = w[p1]
  let w3 = w[p3]
  let w4 = w[p4]
  let w5 = w[p5]
  let w7 = w[p7]
  if ((video_extra21_hqx_p(ks, 0xbf, 0x37) ||
    video_extra21_hqx_p(ks, 0xdb, 0x13)) &&
    video_extra21_hqx_wdiff(w1, w5)) {
    return video_extra21_hqx_interp_2px(w4, 3, w3, 1, 2)
  }
  if ((video_extra21_hqx_p(ks, 0xdb, 0x49) ||
    video_extra21_hqx_p(ks, 0xef, 0x6d)) &&
    video_extra21_hqx_wdiff(w7, w3)) {
    return video_extra21_hqx_interp_2px(w4, 3, w1, 1, 2)
  }
  if ((video_extra21_hqx_p(ks, 0x0b, 0x0b) ||
    video_extra21_hqx_p(ks, 0xfe, 0x4a) ||
    video_extra21_hqx_p(ks, 0xfe, 0x1a)) &&
    video_extra21_hqx_wdiff(w3, w1)) {
    return w4
  }
  if ((video_extra21_hqx_p(ks, 0x6f, 0x2a) ||
    video_extra21_hqx_p(ks, 0x5b, 0x0a) ||
    video_extra21_hqx_p(ks, 0xbf, 0x3a) ||
    video_extra21_hqx_p(ks, 0xdf, 0x5a) ||
    video_extra21_hqx_p(ks, 0x9f, 0x8a) ||
    video_extra21_hqx_p(ks, 0xcf, 0x8a) ||
    video_extra21_hqx_p(ks, 0xef, 0x4e) ||
    video_extra21_hqx_p(ks, 0x3f, 0x0e) ||
    video_extra21_hqx_p(ks, 0xfb, 0x5a) ||
    video_extra21_hqx_p(ks, 0xbb, 0x8a) ||
    video_extra21_hqx_p(ks, 0x7f, 0x5a) ||
    video_extra21_hqx_p(ks, 0xaf, 0x8a) ||
    video_extra21_hqx_p(ks, 0xeb, 0x8a)) &&
    video_extra21_hqx_wdiff(w3, w1)) {
    return video_extra21_hqx_interp_2px(w4, 3, w0, 1, 2)
  }
  if video_extra21_hqx_p(ks, 0x0b, 0x08) {
    return video_extra21_hqx_interp_3px(w4, 2, w0, 1, w1, 1, 2)
  }
  if video_extra21_hqx_p(ks, 0x0b, 0x02) {
    return video_extra21_hqx_interp_3px(w4, 2, w0, 1, w3, 1, 2)
  }
  if video_extra21_hqx_p(ks, 0x2f, 0x2f) {
    return video_extra21_hqx_interp_3px(w4, 14, w3, 1, w1, 1, 4)
  }
  if video_extra21_hqx_p(ks, 0xbf, 0x37) ||
    video_extra21_hqx_p(ks, 0xdb, 0x13) {
    return video_extra21_hqx_interp_3px(w4, 5, w1, 2, w3, 1, 3)
  }
  if video_extra21_hqx_p(ks, 0xdb, 0x49) ||
    video_extra21_hqx_p(ks, 0xef, 0x6d) {
    return video_extra21_hqx_interp_3px(w4, 5, w3, 2, w1, 1, 3)
  }
  if video_extra21_hqx_p(ks, 0x1b, 0x03) ||
    video_extra21_hqx_p(ks, 0x4f, 0x43) ||
    video_extra21_hqx_p(ks, 0x8b, 0x83) ||
    video_extra21_hqx_p(ks, 0x6b, 0x43) {
    return video_extra21_hqx_interp_2px(w4, 3, w3, 1, 2)
  }
  if video_extra21_hqx_p(ks, 0x4b, 0x09) ||
    video_extra21_hqx_p(ks, 0x8b, 0x89) ||
    video_extra21_hqx_p(ks, 0x1f, 0x19) ||
    video_extra21_hqx_p(ks, 0x3b, 0x19) {
    return video_extra21_hqx_interp_2px(w4, 3, w1, 1, 2)
  }
  if video_extra21_hqx_p(ks, 0x7e, 0x2a) ||
    video_extra21_hqx_p(ks, 0xef, 0xab) ||
    video_extra21_hqx_p(ks, 0xbf, 0x8f) ||
    video_extra21_hqx_p(ks, 0x7e, 0x0e) {
    return video_extra21_hqx_interp_3px(w4, 2, w3, 3, w1, 3, 3)
  }
  if video_extra21_hqx_p(ks, 0xfb, 0x6a) ||
    video_extra21_hqx_p(ks, 0x6f, 0x6e) ||
    video_extra21_hqx_p(ks, 0x3f, 0x3e) ||
    video_extra21_hqx_p(ks, 0xfb, 0xfa) ||
    video_extra21_hqx_p(ks, 0xdf, 0xde) ||
    video_extra21_hqx_p(ks, 0xdf, 0x1e) {
    return video_extra21_hqx_interp_2px(w4, 3, w0, 1, 2)
  }
  if video_extra21_hqx_p(ks, 0x0a, 0x00) ||
    video_extra21_hqx_p(ks, 0x4f, 0x4b) ||
    video_extra21_hqx_p(ks, 0x9f, 0x1b) ||
    video_extra21_hqx_p(ks, 0x2f, 0x0b) ||
    video_extra21_hqx_p(ks, 0xbe, 0x0a) ||
    video_extra21_hqx_p(ks, 0xee, 0x0a) ||
    video_extra21_hqx_p(ks, 0x7e, 0x0a) ||
    video_extra21_hqx_p(ks, 0xeb, 0x4b) ||
    video_extra21_hqx_p(ks, 0x3b, 0x1b) {
    return video_extra21_hqx_interp_3px(w4, 2, w3, 1, w1, 1, 2)
  }
  video_extra21_hqx_interp_3px(w4, 6, w3, 1, w1, 1, 3)
}

///|
fn video_extra21_hqx_write_u32(
  out : FixedArray[Byte],
  pixel_index : Int32,
  value : UInt32,
) -> Unit {
  video_extra15_write_pixel32(out, pixel_index * 4, value.reinterpret_as_int())
}
///|
fn video_extra21_hq3x_interp_2x1(
  out : FixedArray[Byte],
  out_width : Int32,
  tile : Int32,
  base : Int32,
  pos00 : Int32,
  pos01 : Int32,
  k : Int32,
  w : FixedArray[UInt32],
  p0 : Int32,
  p1 : Int32,
  p2 : Int32,
  p3 : Int32,
  p4 : Int32,
  p5 : Int32,
  p6 : Int32,
  p7 : Int32,
  p8 : Int32,
  rotate : Bool,
) -> Unit {
  let ks = video_extra21_hqx_shuffle(
    k,
    rotate,
    p0,
    p1,
    p2,
    p3,
    p5,
    p6,
    p7,
    p8,
  )
  let w0 = w[p0]
  let w1 = w[p1]
  let w3 = w[p3]
  let w4 = w[p4]
  let w5 = w[p5]
  let w7 = w[p7]
  let dst00 : UInt32 = if ((video_extra21_hqx_p(ks, 0xdb, 0x49) ||
    video_extra21_hqx_p(ks, 0xef, 0x6d)) &&
    video_extra21_hqx_wdiff(w7, w3)) {
    video_extra21_hqx_interp_2px(w4, 3, w1, 1, 2)
  } else if ((video_extra21_hqx_p(ks, 0xbf, 0x37) ||
    video_extra21_hqx_p(ks, 0xdb, 0x13)) &&
    video_extra21_hqx_wdiff(w1, w5)) {
    video_extra21_hqx_interp_2px(w4, 3, w3, 1, 2)
  } else if ((video_extra21_hqx_p(ks, 0x0b, 0x0b) ||
    video_extra21_hqx_p(ks, 0xfe, 0x4a) ||
    video_extra21_hqx_p(ks, 0xfe, 0x1a)) &&
    video_extra21_hqx_wdiff(w3, w1)) {
    w4
  } else if ((video_extra21_hqx_p(ks, 0x6f, 0x2a) ||
    video_extra21_hqx_p(ks, 0x5b, 0x0a) ||
    video_extra21_hqx_p(ks, 0xbf, 0x3a) ||
    video_extra21_hqx_p(ks, 0xdf, 0x5a) ||
    video_extra21_hqx_p(ks, 0x9f, 0x8a) ||
    video_extra21_hqx_p(ks, 0xcf, 0x8a) ||
    video_extra21_hqx_p(ks, 0xef, 0x4e) ||
    video_extra21_hqx_p(ks, 0x3f, 0x0e) ||
    video_extra21_hqx_p(ks, 0xfb, 0x5a) ||
    video_extra21_hqx_p(ks, 0xbb, 0x8a) ||
    video_extra21_hqx_p(ks, 0x7f, 0x5a) ||
    video_extra21_hqx_p(ks, 0xaf, 0x8a) ||
    video_extra21_hqx_p(ks, 0xeb, 0x8a)) &&
    video_extra21_hqx_wdiff(w3, w1)) {
    video_extra21_hqx_interp_2px(w4, 3, w0, 1, 2)
  } else if (video_extra21_hqx_p(ks, 0x4b, 0x09) ||
    video_extra21_hqx_p(ks, 0x8b, 0x89) ||
    video_extra21_hqx_p(ks, 0x1f, 0x19) ||
    video_extra21_hqx_p(ks, 0x3b, 0x19)) {
    video_extra21_hqx_interp_2px(w4, 3, w1, 1, 2)
  } else if (video_extra21_hqx_p(ks, 0x1b, 0x03) ||
    video_extra21_hqx_p(ks, 0x4f, 0x43) ||
    video_extra21_hqx_p(ks, 0x8b, 0x83) ||
    video_extra21_hqx_p(ks, 0x6b, 0x43)) {
    video_extra21_hqx_interp_2px(w4, 3, w3, 1, 2)
  } else if (video_extra21_hqx_p(ks, 0x7e, 0x2a) ||
    video_extra21_hqx_p(ks, 0xef, 0xab) ||
    video_extra21_hqx_p(ks, 0xbf, 0x8f) ||
    video_extra21_hqx_p(ks, 0x7e, 0x0e)) {
    video_extra21_hqx_interp_2px(w3, 1, w1, 1, 1)
  } else if (video_extra21_hqx_p(ks, 0x4f, 0x4b) ||
    video_extra21_hqx_p(ks, 0x9f, 0x1b) ||
    video_extra21_hqx_p(ks, 0x2f, 0x0b) ||
    video_extra21_hqx_p(ks, 0xbe, 0x0a) ||
    video_extra21_hqx_p(ks, 0xee, 0x0a) ||
    video_extra21_hqx_p(ks, 0x7e, 0x0a) ||
    video_extra21_hqx_p(ks, 0xeb, 0x4b) ||
    video_extra21_hqx_p(ks, 0x3b, 0x1b)) {
    video_extra21_hqx_interp_3px(w4, 2, w3, 7, w1, 7, 4)
  } else if (video_extra21_hqx_p(ks, 0x0b, 0x08) ||
    video_extra21_hqx_p(ks, 0xf9, 0x68) ||
    video_extra21_hqx_p(ks, 0xf3, 0x62) ||
    video_extra21_hqx_p(ks, 0x6d, 0x6c) ||
    video_extra21_hqx_p(ks, 0x67, 0x66) ||
    video_extra21_hqx_p(ks, 0x3d, 0x3c) ||
    video_extra21_hqx_p(ks, 0x37, 0x36) ||
    video_extra21_hqx_p(ks, 0xf9, 0xf8) ||
    video_extra21_hqx_p(ks, 0xdd, 0xdc) ||
    video_extra21_hqx_p(ks, 0xf3, 0xf2) ||
    video_extra21_hqx_p(ks, 0xd7, 0xd6) ||
    video_extra21_hqx_p(ks, 0xdd, 0x1c) ||
    video_extra21_hqx_p(ks, 0xd7, 0x16) ||
    video_extra21_hqx_p(ks, 0x0b, 0x02)) {
    video_extra21_hqx_interp_2px(w4, 3, w0, 1, 2)
  } else {
    video_extra21_hqx_interp_3px(w4, 2, w3, 1, w1, 1, 2)
  }
  let dst01 : UInt32 = if ((video_extra21_hqx_p(ks, 0xfe, 0xde) ||
    video_extra21_hqx_p(ks, 0x9e, 0x16) ||
    video_extra21_hqx_p(ks, 0xda, 0x12) ||
    video_extra21_hqx_p(ks, 0x17, 0x16) ||
    video_extra21_hqx_p(ks, 0x5b, 0x12) ||
    video_extra21_hqx_p(ks, 0xbb, 0x12)) &&
    video_extra21_hqx_wdiff(w1, w5)) {
    w4
  } else if ((video_extra21_hqx_p(ks, 0x0f, 0x0b) ||
    video_extra21_hqx_p(ks, 0x5e, 0x0a) ||
    video_extra21_hqx_p(ks, 0xfb, 0x7b) ||
    video_extra21_hqx_p(ks, 0x3b, 0x0b) ||
    video_extra21_hqx_p(ks, 0xbe, 0x0a) ||
    video_extra21_hqx_p(ks, 0x7a, 0x0a)) &&
    video_extra21_hqx_wdiff(w3, w1)) {
    w4
  } else if (video_extra21_hqx_p(ks, 0xbf, 0x8f) ||
    video_extra21_hqx_p(ks, 0x7e, 0x0e) ||
    video_extra21_hqx_p(ks, 0xbf, 0x37) ||
    video_extra21_hqx_p(ks, 0xdb, 0x13)) {
    video_extra21_hqx_interp_2px(w1, 3, w4, 1, 2)
  } else if (video_extra21_hqx_p(ks, 0x02, 0x00) ||
    video_extra21_hqx_p(ks, 0x7c, 0x28) ||
    video_extra21_hqx_p(ks, 0xed, 0xa9) ||
    video_extra21_hqx_p(ks, 0xf5, 0xb4) ||
    video_extra21_hqx_p(ks, 0xd9, 0x90)) {
    video_extra21_hqx_interp_2px(w4, 3, w1, 1, 2)
  } else if (video_extra21_hqx_p(ks, 0x4f, 0x4b) ||
    video_extra21_hqx_p(ks, 0xfb, 0x7b) ||
    video_extra21_hqx_p(ks, 0xfe, 0x7e) ||
    video_extra21_hqx_p(ks, 0x9f, 0x1b) ||
    video_extra21_hqx_p(ks, 0x2f, 0x0b) ||
    video_extra21_hqx_p(ks, 0xbe, 0x0a) ||
    video_extra21_hqx_p(ks, 0x7e, 0x0a) ||
    video_extra21_hqx_p(ks, 0xfb, 0x4b) ||
    video_extra21_hqx_p(ks, 0xfb, 0xdb) ||
    video_extra21_hqx_p(ks, 0xfe, 0xde) ||
    video_extra21_hqx_p(ks, 0xfe, 0x56) ||
    video_extra21_hqx_p(ks, 0x57, 0x56) ||
    video_extra21_hqx_p(ks, 0x97, 0x16) ||
    video_extra21_hqx_p(ks, 0x3f, 0x1e) ||
    video_extra21_hqx_p(ks, 0xdb, 0x12) ||
    video_extra21_hqx_p(ks, 0xbb, 0x12)) {
    video_extra21_hqx_interp_2px(w4, 7, w1, 1, 3)
  } else {
    w4
  }
  video_extra21_hqx_write_u32(
    out,
    tile + base + (pos00 >> 1) * out_width + (pos00 & 1),
    dst00,
  )
  video_extra21_hqx_write_u32(
    out,
    tile + base + (pos01 >> 1) * out_width + (pos01 & 1),
    dst01,
  )
}
///|
fn video_extra21_hq4x_interp_2x2(
  out : FixedArray[Byte],
  out_width : Int32,
  tile : Int32,
  base : Int32,
  pos00 : Int32,
  pos01 : Int32,
  pos10 : Int32,
  pos11 : Int32,
  k : Int32,
  w : FixedArray[UInt32],
  p0 : Int32,
  p1 : Int32,
  p2 : Int32,
  p3 : Int32,
  p4 : Int32,
  p5 : Int32,
  p6 : Int32,
  p7 : Int32,
  p8 : Int32,
) -> Unit {
  let ks = video_extra21_hqx_shuffle(
    k,
    false,
    p0,
    p1,
    p2,
    p3,
    p5,
    p6,
    p7,
    p8,
  )
  let w0 = w[p0]
  let w1 = w[p1]
  let w3 = w[p3]
  let w4 = w[p4]
  let w5 = w[p5]
  let w7 = w[p7]
  let cond00 = (video_extra21_hqx_p(ks, 0xbf, 0x37) ||
    video_extra21_hqx_p(ks, 0xdb, 0x13)) &&
    video_extra21_hqx_wdiff(w1, w5)
  let cond01 = (video_extra21_hqx_p(ks, 0xdb, 0x49) ||
    video_extra21_hqx_p(ks, 0xef, 0x6d)) &&
    video_extra21_hqx_wdiff(w7, w3)
  let cond02 = (video_extra21_hqx_p(ks, 0x6f, 0x2a) ||
    video_extra21_hqx_p(ks, 0x5b, 0x0a) ||
    video_extra21_hqx_p(ks, 0xbf, 0x3a) ||
    video_extra21_hqx_p(ks, 0xdf, 0x5a) ||
    video_extra21_hqx_p(ks, 0x9f, 0x8a) ||
    video_extra21_hqx_p(ks, 0xcf, 0x8a) ||
    video_extra21_hqx_p(ks, 0xef, 0x4e) ||
    video_extra21_hqx_p(ks, 0x3f, 0x0e) ||
    video_extra21_hqx_p(ks, 0xfb, 0x5a) ||
    video_extra21_hqx_p(ks, 0xbb, 0x8a) ||
    video_extra21_hqx_p(ks, 0x7f, 0x5a) ||
    video_extra21_hqx_p(ks, 0xaf, 0x8a) ||
    video_extra21_hqx_p(ks, 0xeb, 0x8a)) &&
    video_extra21_hqx_wdiff(w3, w1)
  let cond03 = video_extra21_hqx_p(ks, 0xdb, 0x49) ||
    video_extra21_hqx_p(ks, 0xef, 0x6d)
  let cond04 = video_extra21_hqx_p(ks, 0xbf, 0x37) ||
    video_extra21_hqx_p(ks, 0xdb, 0x13)
  let cond05 = video_extra21_hqx_p(ks, 0x1b, 0x03) ||
    video_extra21_hqx_p(ks, 0x4f, 0x43) ||
    video_extra21_hqx_p(ks, 0x8b, 0x83) ||
    video_extra21_hqx_p(ks, 0x6b, 0x43)
  let cond06 = video_extra21_hqx_p(ks, 0x4b, 0x09) ||
    video_extra21_hqx_p(ks, 0x8b, 0x89) ||
    video_extra21_hqx_p(ks, 0x1f, 0x19) ||
    video_extra21_hqx_p(ks, 0x3b, 0x19)
  let cond07 = video_extra21_hqx_p(ks, 0x0b, 0x08) ||
    video_extra21_hqx_p(ks, 0xf9, 0x68) ||
    video_extra21_hqx_p(ks, 0xf3, 0x62) ||
    video_extra21_hqx_p(ks, 0x6d, 0x6c) ||
    video_extra21_hqx_p(ks, 0x67, 0x66) ||
    video_extra21_hqx_p(ks, 0x3d, 0x3c) ||
    video_extra21_hqx_p(ks, 0x37, 0x36) ||
    video_extra21_hqx_p(ks, 0xf9, 0xf8) ||
    video_extra21_hqx_p(ks, 0xdd, 0xdc) ||
    video_extra21_hqx_p(ks, 0xf3, 0xf2) ||
    video_extra21_hqx_p(ks, 0xd7, 0xd6) ||
    video_extra21_hqx_p(ks, 0xdd, 0x1c) ||
    video_extra21_hqx_p(ks, 0xd7, 0x16) ||
    video_extra21_hqx_p(ks, 0x0b, 0x02)
  let cond08 = (video_extra21_hqx_p(ks, 0x0f, 0x0b) ||
    video_extra21_hqx_p(ks, 0x2b, 0x0b) ||
    video_extra21_hqx_p(ks, 0xfe, 0x4a) ||
    video_extra21_hqx_p(ks, 0xfe, 0x1a)) &&
    video_extra21_hqx_wdiff(w3, w1)
  let cond09 = video_extra21_hqx_p(ks, 0x2f, 0x2f)
  let cond10 = video_extra21_hqx_p(ks, 0x0a, 0x00)
  let cond11 = video_extra21_hqx_p(ks, 0x0b, 0x09)
  let cond12 = video_extra21_hqx_p(ks, 0x7e, 0x2a) ||
    video_extra21_hqx_p(ks, 0xef, 0xab)
  let cond13 = video_extra21_hqx_p(ks, 0xbf, 0x8f) ||
    video_extra21_hqx_p(ks, 0x7e, 0x0e)
  let cond14 = video_extra21_hqx_p(ks, 0x4f, 0x4b) ||
    video_extra21_hqx_p(ks, 0x9f, 0x1b) ||
    video_extra21_hqx_p(ks, 0x2f, 0x0b) ||
    video_extra21_hqx_p(ks, 0xbe, 0x0a) ||
    video_extra21_hqx_p(ks, 0xee, 0x0a) ||
    video_extra21_hqx_p(ks, 0x7e, 0x0a) ||
    video_extra21_hqx_p(ks, 0xeb, 0x4b) ||
    video_extra21_hqx_p(ks, 0x3b, 0x1b)
  let cond15 = video_extra21_hqx_p(ks, 0x0b, 0x03)
  let dst00 : UInt32 = if cond00 {
    video_extra21_hqx_interp_2px(w4, 5, w3, 3, 3)
  } else if cond01 {
    video_extra21_hqx_interp_2px(w4, 5, w1, 3, 3)
  } else if ((video_extra21_hqx_p(ks, 0x0b, 0x0b) ||
    video_extra21_hqx_p(ks, 0xfe, 0x4a) ||
    video_extra21_hqx_p(ks, 0xfe, 0x1a)) &&
    video_extra21_hqx_wdiff(w3, w1)) {
    w4
  } else if cond02 {
    video_extra21_hqx_interp_2px(w4, 5, w0, 3, 3)
  } else if cond03 {
    video_extra21_hqx_interp_2px(w4, 3, w3, 1, 2)
  } else if cond04 {
    video_extra21_hqx_interp_2px(w4, 3, w1, 1, 2)
  } else if cond05 {
    video_extra21_hqx_interp_2px(w4, 5, w3, 3, 3)
  } else if cond06 {
    video_extra21_hqx_interp_2px(w4, 5, w1, 3, 3)
  } else if (video_extra21_hqx_p(ks, 0x0f, 0x0b) ||
    video_extra21_hqx_p(ks, 0x5e, 0x0a) ||
    video_extra21_hqx_p(ks, 0x2b, 0x0b) ||
    video_extra21_hqx_p(ks, 0xbe, 0x0a) ||
    video_extra21_hqx_p(ks, 0x7a, 0x0a) ||
    video_extra21_hqx_p(ks, 0xee, 0x0a)) {
    video_extra21_hqx_interp_2px(w1, 1, w3, 1, 1)
  } else if cond07 {
    video_extra21_hqx_interp_2px(w4, 5, w0, 3, 3)
  } else {
    video_extra21_hqx_interp_3px(w4, 2, w1, 1, w3, 1, 2)
  }
  let dst01 : UInt32 = if cond00 {
    video_extra21_hqx_interp_2px(w4, 7, w3, 1, 3)
  } else if cond08 {
    w4
  } else if cond02 {
    video_extra21_hqx_interp_2px(w4, 3, w0, 1, 2)
  } else if cond09 {
    w4
  } else if cond10 {
    video_extra21_hqx_interp_3px(w4, 5, w1, 2, w3, 1, 3)
  } else if video_extra21_hqx_p(ks, 0x0b, 0x08) {
    video_extra21_hqx_interp_3px(w4, 5, w1, 2, w0, 1, 3)
  } else if cond11 {
    video_extra21_hqx_interp_2px(w4, 5, w1, 3, 3)
  } else if cond04 {
    video_extra21_hqx_interp_2px(w1, 3, w4, 1, 2)
  } else if cond12 {
    video_extra21_hqx_interp_3px(w1, 2, w4, 1, w3, 1, 2)
  } else if cond13 {
    video_extra21_hqx_interp_2px(w1, 5, w3, 3, 3)
  } else if cond05 {
    video_extra21_hqx_interp_2px(w4, 7, w3, 1, 3)
  } else if (video_extra21_hqx_p(ks, 0xf3, 0x62) ||
    video_extra21_hqx_p(ks, 0x67, 0x66) ||
    video_extra21_hqx_p(ks, 0x37, 0x36) ||
    video_extra21_hqx_p(ks, 0xf3, 0xf2) ||
    video_extra21_hqx_p(ks, 0xd7, 0xd6) ||
    video_extra21_hqx_p(ks, 0xd7, 0x16) ||
    video_extra21_hqx_p(ks, 0x0b, 0x02)) {
    video_extra21_hqx_interp_2px(w4, 3, w0, 1, 2)
  } else if cond14 {
    video_extra21_hqx_interp_2px(w1, 1, w4, 1, 1)
  } else {
    video_extra21_hqx_interp_2px(w4, 3, w1, 1, 2)
  }
  let dst10 : UInt32 = if cond01 {
    video_extra21_hqx_interp_2px(w4, 7, w1, 1, 3)
  } else if cond08 {
    w4
  } else if cond02 {
    video_extra21_hqx_interp_2px(w4, 3, w0, 1, 2)
  } else if cond09 {
    w4
  } else if cond10 {
    video_extra21_hqx_interp_3px(w4, 5, w3, 2, w1, 1, 3)
  } else if video_extra21_hqx_p(ks, 0x0b, 0x02) {
    video_extra21_hqx_interp_3px(w4, 5, w3, 2, w0, 1, 3)
  } else if cond15 {
    video_extra21_hqx_interp_2px(w4, 5, w3, 3, 3)
  } else if cond03 {
    video_extra21_hqx_interp_2px(w3, 3, w4, 1, 2)
  } else if cond13 {
    video_extra21_hqx_interp_3px(w3, 2, w4, 1, w1, 1, 2)
  } else if cond12 {
    video_extra21_hqx_interp_2px(w3, 5, w1, 3, 3)
  } else if cond06 {
    video_extra21_hqx_interp_2px(w4, 7, w1, 1, 3)
  } else if (video_extra21_hqx_p(ks, 0x0b, 0x08) ||
    video_extra21_hqx_p(ks, 0xf9, 0x68) ||
    video_extra21_hqx_p(ks, 0x6d, 0x6c) ||
    video_extra21_hqx_p(ks, 0x3d, 0x3c) ||
    video_extra21_hqx_p(ks, 0xf9, 0xf8) ||
    video_extra21_hqx_p(ks, 0xdd, 0xdc) ||
    video_extra21_hqx_p(ks, 0xdd, 0x1c)) {
    video_extra21_hqx_interp_2px(w4, 3, w0, 1, 2)
  } else if cond14 {
    video_extra21_hqx_interp_2px(w3, 1, w4, 1, 1)
  } else {
    video_extra21_hqx_interp_2px(w4, 3, w3, 1, 2)
  }
  let dst11 : UInt32 = if ((video_extra21_hqx_p(ks, 0x7f, 0x2b) ||
    video_extra21_hqx_p(ks, 0xef, 0xab) ||
    video_extra21_hqx_p(ks, 0xbf, 0x8f) ||
    video_extra21_hqx_p(ks, 0x7f, 0x0f)) &&
    video_extra21_hqx_wdiff(w3, w1)) {
    w4
  } else if cond02 {
    video_extra21_hqx_interp_2px(w4, 7, w0, 1, 3)
  } else if cond15 {
    video_extra21_hqx_interp_2px(w4, 7, w3, 1, 3)
  } else if cond11 {
    video_extra21_hqx_interp_2px(w4, 7, w1, 1, 3)
  } else if (video_extra21_hqx_p(ks, 0x0a, 0x00) ||
    video_extra21_hqx_p(ks, 0x7e, 0x2a) ||
    video_extra21_hqx_p(ks, 0xef, 0xab) ||
    video_extra21_hqx_p(ks, 0xbf, 0x8f) ||
    video_extra21_hqx_p(ks, 0x7e, 0x0e)) {
    video_extra21_hqx_interp_3px(w4, 6, w3, 1, w1, 1, 3)
  } else if cond07 {
    video_extra21_hqx_interp_2px(w4, 7, w0, 1, 3)
  } else {
    w4
  }
  video_extra21_hqx_write_u32(
    out,
    tile + base + (pos00 >> 1) * out_width + (pos00 & 1),
    dst00,
  )
  video_extra21_hqx_write_u32(
    out,
    tile + base + (pos01 >> 1) * out_width + (pos01 & 1),
    dst01,
  )
  video_extra21_hqx_write_u32(
    out,
    tile + base + (pos10 >> 1) * out_width + (pos10 & 1),
    dst10,
  )
  video_extra21_hqx_write_u32(
    out,
    tile + base + (pos11 >> 1) * out_width + (pos11 & 1),
    dst11,
  )
}
///|
fn video_pixel_hqx(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoHqxOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  let valid = match layout {
    Packed(step) =>
      step == 4 &&
      (info.model is RgbModel) &&
      info.depth == 8 &&
      !info.is_float &&
      !info.big_endian &&
      info.alpha &&
      info.red == 2 &&
      info.green == 1 &&
      info.blue == 0 &&
      info.alpha_slot == 3
    _ => false
  }
  if !valid {
    raise VideoGeometryError("hqx does not support this pixel format")
  }
  let src = video_pixel_copy(frame)
  let width = frame.width
  let height = frame.height
  let n = options.n
  let out_w = width * n
  let out_h = height * n
  let out = FixedArray::make(out_w * out_h * 4, (0 : Byte))
  let w = FixedArray::make(9, (0 : UInt32))
  for y in 0..<height {
    let up = if y > 0 {
      y - 1
    } else {
      0
    }
    let down = if y + 1 < height {
      y + 1
    } else {
      height - 1
    }
    for x in 0..<width {
      let left = if x > 0 {
        x - 1
      } else {
        0
      }
      let right = if x + 1 < width {
        x + 1
      } else {
        width - 1
      }
      w[0] = video_extra15_read_pixel32(
        src,
        (up * width + left) * 4,
      ).reinterpret_as_uint()
      w[1] = video_extra15_read_pixel32(
        src,
        (up * width + x) * 4,
      ).reinterpret_as_uint()
      w[2] = video_extra15_read_pixel32(
        src,
        (up * width + right) * 4,
      ).reinterpret_as_uint()
      w[3] = video_extra15_read_pixel32(
        src,
        (y * width + left) * 4,
      ).reinterpret_as_uint()
      w[4] = video_extra15_read_pixel32(
        src,
        (y * width + x) * 4,
      ).reinterpret_as_uint()
      w[5] = video_extra15_read_pixel32(
        src,
        (y * width + right) * 4,
      ).reinterpret_as_uint()
      w[6] = video_extra15_read_pixel32(
        src,
        (down * width + left) * 4,
      ).reinterpret_as_uint()
      w[7] = video_extra15_read_pixel32(
        src,
        (down * width + x) * 4,
      ).reinterpret_as_uint()
      w[8] = video_extra15_read_pixel32(
        src,
        (down * width + right) * 4,
      ).reinterpret_as_uint()
      let yuv1 = video_extra21_hqx_rgb_to_yuv(w[4])
      let mut pattern = 0
      for bit in 0..<8 {
        let wi = if bit < 4 {
          bit
        } else {
          bit + 1
        }
        if w[4] != w[wi] &&
          video_extra21_hqx_yuv_diff(
            yuv1,
            video_extra21_hqx_rgb_to_yuv(w[wi]),
          ) {
          pattern = pattern | (1 << bit)
        }
      }
      let tile = (y * n) * out_w + x * n
      if n == 2 {
        let v00 = video_extra21_hq2x_interp_1x1(
          pattern,
          w,
          0,
          1,
          2,
          3,
          4,
          5,
          6,
          7,
          8,
        )
        let v01 = video_extra21_hq2x_interp_1x1(
          pattern,
          w,
          2,
          1,
          0,
          5,
          4,
          3,
          8,
          7,
          6,
        )
        let v10 = video_extra21_hq2x_interp_1x1(
          pattern,
          w,
          6,
          7,
          8,
          3,
          4,
          5,
          0,
          1,
          2,
        )
        let v11 = video_extra21_hq2x_interp_1x1(
          pattern,
          w,
          8,
          7,
          6,
          5,
          4,
          3,
          2,
          1,
          0,
        )
        video_extra21_hqx_write_u32(out, tile, v00)
        video_extra21_hqx_write_u32(out, tile + 1, v01)
        video_extra21_hqx_write_u32(out, tile + out_w, v10)
        video_extra21_hqx_write_u32(out, tile + out_w + 1, v11)
      } else if n == 3 {
        video_extra21_hq3x_interp_2x1(
          out,
          out_w,
          tile,
          0,
          0,
          1,
          pattern,
          w,
          0,
          1,
          2,
          3,
          4,
          5,
          6,
          7,
          8,
          false,
        )
        video_extra21_hq3x_interp_2x1(
          out,
          out_w,
          tile,
          1,
          1,
          3,
          pattern,
          w,
          2,
          5,
          8,
          1,
          4,
          7,
          0,
          3,
          6,
          true,
        )
        video_extra21_hq3x_interp_2x1(
          out,
          out_w,
          tile,
          out_w,
          2,
          0,
          pattern,
          w,
          6,
          3,
          0,
          7,
          4,
          1,
          8,
          5,
          2,
          true,
        )
        video_extra21_hq3x_interp_2x1(
          out,
          out_w,
          tile,
          out_w + 1,
          3,
          2,
          pattern,
          w,
          8,
          7,
          6,
          5,
          4,
          3,
          2,
          1,
          0,
          false,
        )
        video_extra21_hqx_write_u32(out, tile + out_w + 1, w[4])
      } else {
        video_extra21_hq4x_interp_2x2(
          out,
          out_w,
          tile,
          0,
          0,
          1,
          2,
          3,
          pattern,
          w,
          0,
          1,
          2,
          3,
          4,
          5,
          6,
          7,
          8,
        )
        video_extra21_hq4x_interp_2x2(
          out,
          out_w,
          tile,
          2,
          1,
          0,
          3,
          2,
          pattern,
          w,
          2,
          1,
          0,
          5,
          4,
          3,
          8,
          7,
          6,
        )
        video_extra21_hq4x_interp_2x2(
          out,
          out_w,
          tile,
          2 * out_w,
          2,
          3,
          0,
          1,
          pattern,
          w,
          6,
          7,
          8,
          3,
          4,
          5,
          0,
          1,
          2,
        )
        video_extra21_hq4x_interp_2x2(
          out,
          out_w,
          tile,
          2 * out_w + 2,
          3,
          2,
          1,
          0,
          pattern,
          w,
          8,
          7,
          6,
          5,
          4,
          3,
          2,
          1,
          0,
        )
      }
    }
  }
  { width: out_w, height: out_h, data: Bytes::from_array(out[:]) }
}
///|
fn video_pixel_field(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoFieldOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  ignore(info)
  let width = frame.width
  let height = frame.height
  let top = options.top
  let out_h = (height + (if top {
    1
  } else {
    0
  })) / 2
  if out_h == 0 {
    raise VideoGeometryError("Height \{height} is too small")
  }
  if !top {
    let vsub = match layout {
      PlanarYuv(chroma_h_shift~, ..) => chroma_h_shift
      _ => 0
    }
    if video_plane_extent(out_h, vsub) >
      video_plane_extent(height, vsub) / 2 {
      raise VideoGeometryError(
        "The chroma planes of height \{height} have no complete bottom field",
      )
    }
  }
  let src = frame.data.to_fixedarray()
  let planes = video_planes(layout)
  let in_spans = video_pixel_plane_spans(width, height, planes)
  let out_spans = video_pixel_plane_spans(width, out_h, planes)
  let palette_size = if layout is Indexed {
    1024
  } else {
    0
  }
  let mut out_plane_bytes = 0
  for span in out_spans {
    out_plane_bytes += span.width * span.height * span.step
  }
  let in_plane_bytes = frame.data.length() - palette_size
  let out = FixedArray::make(out_plane_bytes + palette_size, (0 : Byte))
  let row_shift = if top {
    0
  } else {
    1
  }
  for p in 0..<in_spans.length() {
    let in_span = in_spans[p]
    let out_span = out_spans[p]
    let row_bytes = in_span.width * in_span.step
    for y in 0..<out_span.height {
      let src_row = 2 * y + row_shift
      let src_off = in_span.offset + src_row * row_bytes
      let dst_off = out_span.offset + y * row_bytes
      for i in 0..<row_bytes {
        out[dst_off + i] = src[src_off + i]
      }
    }
  }
  for i in 0..<palette_size {
    out[out_plane_bytes + i] = src[in_plane_bytes + i]
  }
  { width, height: out_h, data: Bytes::from_array(out[:]) }
}
///|
fn video_extra21_tmix_runtime_for(
  state : VideoFrameFilterState,
  index : Int32,
  n : Int32,
) -> VideoTmixRuntime {
  match state.tmix_states[index] {
    Some(runtime) => runtime
    None => {
      let runtime = {
        frames: Array::make(n.to_int(), (None : Option[FixedArray[Byte]])),
        nb_unique: 0,
        sum_int: [],
        sum_float: [],
        sum_ready: false,
        sum_width: 0,
        sum_height: 0,
        sum_planes: 0,
        sum_float_mode: false,
      }
      state.tmix_states[index] = Some(runtime)
      runtime
    }
  }
}

///|
fn video_pixel_tmix(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoTmixOptions,
  state : VideoFrameFilterState,
  index : Int32,
) -> TransformedVideoFrame raise VideoGeometryError {
  if info.big_endian || layout is Indexed {
    raise VideoGeometryError("tmix does not support this pixel format")
  }
  if options.frames == 1 {
    return frame
  }
  let n = options.frames
  let runtime = video_extra21_tmix_runtime_for(state, index, n)
  let current = frame.data.to_fixedarray()
  if runtime.nb_unique == 0 {
    for i in 0..<n {
      runtime.frames[i] = Some(current)
    }
    runtime.nb_unique = 1
  } else {
    for i in 0..<(n - 1) {
      runtime.frames[i] = runtime.frames[i + 1]
    }
    runtime.frames[n - 1] = Some(current)
    runtime.nb_unique = if runtime.nb_unique + 1 < n {
      runtime.nb_unique + 1
    } else {
      n
    }
  }
  let frame_list : Array[FixedArray[Byte]] = []
  for i in 0..<n {
    match runtime.frames[i] {
      Some(value) => frame_list.push(value)
      None => raise VideoGeometryError("tmix frame window is incomplete")
    }
  }
  let width = frame.width
  let height = frame.height
  let planes = video_planes(layout)
  let spans = video_pixel_plane_spans(width, height, planes)
  let float_mode = info.depth > 16
  let type_size = if info.depth <= 8 {
    1
  } else if info.depth <= 16 {
    2
  } else {
    4
  }
  if !runtime.sum_ready ||
    runtime.sum_width != width ||
    runtime.sum_height != height ||
    runtime.sum_planes != spans.length() ||
    runtime.sum_float_mode != float_mode {
    runtime.sum_int = []
    runtime.sum_float = []
    for p in 0..<spans.length() {
      let span = spans[p]
      let cols = (span.width * span.step) / type_size
      let total = cols * span.height
      if float_mode {
        runtime.sum_float.push(FixedArray::make(total, 0.0F))
      } else {
        runtime.sum_int.push(FixedArray::make(total, 0))
      }
    }
    runtime.sum_ready = true
    runtime.sum_width = width
    runtime.sum_height = height
    runtime.sum_planes = spans.length()
    runtime.sum_float_mode = float_mode
  }
  let out = FixedArray::make(frame.data.length(), (0 : Byte))
  let planes_mask = options.planes
  let src0 = frame_list[0]
  for p in 0..<spans.length() {
    let span = spans[p]
    let row_bytes = span.width * span.step
    if (planes_mask & (1 << p)) == 0 {
      let total = row_bytes * span.height
      for i in 0..<total {
        out[span.offset + i] = src0[span.offset + i]
      }
      continue
    }
    let cols = row_bytes / type_size
    if options.fast {
      let idx = if n - runtime.nb_unique > 0 {
        n - runtime.nb_unique
      } else {
        0
      }
      let factor = if idx == n - 1 {
        n
      } else {
        1
      }
      let oldest = frame_list[idx]
      let newest = frame_list[n - 1]
      if info.depth <= 8 {
        let sum = runtime.sum_int[p]
        let round = n >> 1
        for y in 0..<span.height {
          let row_off = span.offset + y * row_bytes
          let sum_base = y * cols
          for x in 0..<cols {
            let off = row_off + x * type_size
            let newest_v = newest[off].to_int() & 0xFF
            let oldest_v = oldest[off].to_int() & 0xFF
            let mut s = (sum[sum_base + x] + newest_v * factor) & 0xFFFF
            out[off] = (((s + round) / n) & 0xFF).to_byte()
            s = (s - oldest_v) & 0xFFFF
            sum[sum_base + x] = s
          }
        }
      } else if info.depth <= 16 {
        let sum = runtime.sum_int[p]
        let round = n >> 1
        for y in 0..<span.height {
          let row_off = span.offset + y * row_bytes
          let sum_base = y * cols
          for x in 0..<cols {
            let off = row_off + x * type_size
            let newest_v = video_pixel_read(newest, off, 2, false)
            let oldest_v = video_pixel_read(oldest, off, 2, false)
            let mut s = sum[sum_base + x] + newest_v * factor
            let value = ((s + round) / n) & 0xFFFF
            video_pixel_write(out, off, 2, false, value)
            s -= oldest_v
            sum[sum_base + x] = s
          }
        }
      } else {
        let sum = runtime.sum_float[p]
        for y in 0..<span.height {
          let row_off = span.offset + y * row_bytes
          let sum_base = y * cols
          for x in 0..<cols {
            let off = row_off + x * type_size
            let newest_v = video_extra8_read_f32(newest, off)
            let oldest_v = video_extra8_read_f32(oldest, off)
            let s = sum[sum_base + x] +
              newest_v * Float::from_int(factor)
            let value = s / Float::from_int(n)
            video_extra8_write_f32(out, off, value)
            sum[sum_base + x] = s - oldest_v
          }
        }
      }
    } else {
      let max_val = if info.depth <= 16 {
        (1 << info.depth) - 1
      } else {
        0
      }
      for y in 0..<span.height {
        let row_off = span.offset + y * row_bytes
        for x in 0..<cols {
          let off = row_off + x * type_size
          let mut val : Float = 0.0F
          if info.depth <= 8 {
            for i in 0..<n {
              let src = Float::from_int(frame_list[i][off].to_int() & 0xFF)
              val = val + src * options.weights[i]
            }
          } else if info.depth <= 16 {
            for i in 0..<n {
              let src = Float::from_int(
                video_pixel_read(frame_list[i], off, 2, false),
              )
              val = val + src * options.weights[i]
            }
          } else {
            for i in 0..<n {
              let src = video_extra8_read_f32(frame_list[i], off)
              val = val + src * options.weights[i]
            }
          }
          let scaled = val * options.wfactor
          if info.depth <= 8 {
            let rounded = video_filter_llrint(scaled.to_double()).to_int()
            let value = if rounded == -2147483648 {
              255
            } else if rounded < 0 {
              0
            } else if rounded > 255 {
              255
            } else {
              rounded
            }
            out[off] = value.to_byte()
          } else if info.depth <= 16 {
            let rounded = video_filter_llrint(scaled.to_double()).to_int()
            let value = video_pixel_clip(rounded, 0, max_val)
            video_pixel_write(out, off, 2, false, value)
          } else {
            video_extra8_write_f32(out, off, scaled)
          }
        }
      }
    }
  }
  { width, height, data: Bytes::from_array(out[:]) }
}
