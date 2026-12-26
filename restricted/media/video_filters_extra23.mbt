// Additional video filters ported from FFmpeg 9.0.3:
// libavfilter/vf_dctdnoiz.c (the dctdnoiz filter).
//
// Copyright (c) 2026 the ffmpeg/moonbit contributors
// Licensed under LGPL-2.1-or-later. See LICENSE.md.
//
// Copyright (c) 2013-2014 Clément Bœsch
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY, including the implied
// warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// `dctdnoiz` options: noise sigma, block overlap, coefficient expression
/// and block size bits.
pub(all) struct VideoDctDnoizOptions {
  sigma : Float
  overlap : Int32
  expr : String?
  n : Int32
}

///|
fn video_extra23_fdct8_1d(
  dst : FixedArray[Float],
  dst_base : Int32,
  dst_stridea : Int32,
  dst_strideb : Int32,
  src : FixedArray[Float],
  src_base : Int32,
  src_stridea : Int32,
  src_strideb : Int32,
) -> Unit {
  for i in 0..<8 {
    let sb = src_base + i * src_strideb
    let db = dst_base + i * dst_strideb
    let p0 = src[sb]
    let p1 = src[sb + src_stridea]
    let p2 = src[sb + 2 * src_stridea]
    let p3 = src[sb + 3 * src_stridea]
    let p4 = src[sb + 4 * src_stridea]
    let p5 = src[sb + 5 * src_stridea]
    let p6 = src[sb + 6 * src_stridea]
    let p7 = src[sb + 7 * src_stridea]
    let x00 = p0 + p7
    let x01 = p1 + p6
    let x02 = p2 + p5
    let x03 = p3 + p4
    let x04 = p0 - p7
    let x05 = p1 - p6
    let x06 = p2 - p5
    let x07 = p3 - p4
    let x08 = x00 + x03
    let x09 = x01 + x02
    let x0a = x00 - x03
    let x0b = x01 - x02
    let x0c = 1.38703984532215F * x04 + 0.275899379282943F * x07
    let x0d = 1.17587560241936F * x05 + 0.785694958387102F * x06
    let x0e = -0.785694958387102F * x05 + 1.17587560241936F * x06
    let x0f = 0.275899379282943F * x04 - 1.38703984532215F * x07
    let x10 = 0.353553390593274F * (x0c - x0d)
    let x11 = 0.353553390593274F * (x0e - x0f)
    dst[db] = 0.353553390593274F * (x08 + x09)
    dst[db + dst_stridea] = 0.353553390593274F * (x0c + x0d)
    dst[db + 2 * dst_stridea] = 0.461939766255643F * x0a +
      0.191341716182545F * x0b
    dst[db + 3 * dst_stridea] = 0.707106781186547F * (x10 - x11)
    dst[db + 4 * dst_stridea] = 0.353553390593274F * (x08 - x09)
    dst[db + 5 * dst_stridea] = 0.707106781186547F * (x10 + x11)
    dst[db + 6 * dst_stridea] = 0.191341716182545F * x0a -
      0.461939766255643F * x0b
    dst[db + 7 * dst_stridea] = 0.353553390593274F * (x0e + x0f)
  }
}

///|
fn video_extra23_idct8_1d(
  dst : FixedArray[Float],
  dst_base : Int32,
  dst_stridea : Int32,
  dst_strideb : Int32,
  src : FixedArray[Float],
  src_base : Int32,
  src_stridea : Int32,
  src_strideb : Int32,
  add : Bool,
) -> Unit {
  for i in 0..<8 {
    let sb = src_base + i * src_strideb
    let db = dst_base + i * dst_strideb
    let p0 = src[sb]
    let p1 = src[sb + src_stridea]
    let p2 = src[sb + 2 * src_stridea]
    let p3 = src[sb + 3 * src_stridea]
    let p4 = src[sb + 4 * src_stridea]
    let p5 = src[sb + 5 * src_stridea]
    let p6 = src[sb + 6 * src_stridea]
    let p7 = src[sb + 7 * src_stridea]
    let x00 = 1.4142135623731F * p0
    let x01 = 1.38703984532215F * p1 + 0.275899379282943F * p7
    let x02 = 1.30656296487638F * p2 + 0.541196100146197F * p6
    let x03 = 1.17587560241936F * p3 + 0.785694958387102F * p5
    let x04 = 1.4142135623731F * p4
    let x05 = -0.785694958387102F * p3 + 1.17587560241936F * p5
    let x06 = 0.541196100146197F * p2 - 1.30656296487638F * p6
    let x07 = -0.275899379282943F * p1 + 1.38703984532215F * p7
    let x09 = x00 + x04
    let x0a = x01 + x03
    let x0b = 1.4142135623731F * x02
    let x0c = x00 - x04
    let x0d = x01 - x03
    let x0e = 0.353553390593274F * (x09 - x0b)
    let x0f = 0.353553390593274F * (x0c + x0d)
    let x10 = 0.353553390593274F * (x0c - x0d)
    let x11 = 1.4142135623731F * x06
    let x12 = x05 + x07
    let x13 = x05 - x07
    let x14 = 0.353553390593274F * (x11 + x12)
    let x15 = 0.353553390593274F * (x11 - x12)
    let x16 = 0.5F * x13
    let d0 = if add {
      dst[db]
    } else {
      0.0F
    }
    let d1 = if add {
      dst[db + dst_stridea]
    } else {
      0.0F
    }
    let d2 = if add {
      dst[db + 2 * dst_stridea]
    } else {
      0.0F
    }
    let d3 = if add {
      dst[db + 3 * dst_stridea]
    } else {
      0.0F
    }
    let d4 = if add {
      dst[db + 4 * dst_stridea]
    } else {
      0.0F
    }
    let d5 = if add {
      dst[db + 5 * dst_stridea]
    } else {
      0.0F
    }
    let d6 = if add {
      dst[db + 6 * dst_stridea]
    } else {
      0.0F
    }
    let d7 = if add {
      dst[db + 7 * dst_stridea]
    } else {
      0.0F
    }
    dst[db] = d0 + 0.25F * (x09 + x0b) + 0.353553390593274F * x0a
    dst[db + dst_stridea] = d1 + 0.707106781186547F * (x0f + x15)
    dst[db + 2 * dst_stridea] = d2 + 0.707106781186547F * (x0f - x15)
    dst[db + 3 * dst_stridea] = d3 + 0.707106781186547F * (x0e + x16)
    dst[db + 4 * dst_stridea] = d4 + 0.707106781186547F * (x0e - x16)
    dst[db + 5 * dst_stridea] = d5 + 0.707106781186547F * (x10 - x14)
    dst[db + 6 * dst_stridea] = d6 + 0.707106781186547F * (x10 + x14)
    dst[db + 7 * dst_stridea] = d7 + 0.25F * (x09 + x0b) -
      0.353553390593274F * x0a
  }
}
///|
fn video_extra23_fdct16_1d(
  dst : FixedArray[Float],
  dst_base : Int32,
  dst_stridea : Int32,
  dst_strideb : Int32,
  src : FixedArray[Float],
  src_base : Int32,
  src_stridea : Int32,
  src_strideb : Int32,
) -> Unit {
  for i in 0..<16 {
    let sb = src_base + i * src_strideb
    let db = dst_base + i * dst_strideb
    let p0 = src[sb]
    let p1 = src[sb + src_stridea]
    let p2 = src[sb + 2 * src_stridea]
    let p3 = src[sb + 3 * src_stridea]
    let p4 = src[sb + 4 * src_stridea]
    let p5 = src[sb + 5 * src_stridea]
    let p6 = src[sb + 6 * src_stridea]
    let p7 = src[sb + 7 * src_stridea]
    let p8 = src[sb + 8 * src_stridea]
    let p9 = src[sb + 9 * src_stridea]
    let p10 = src[sb + 10 * src_stridea]
    let p11 = src[sb + 11 * src_stridea]
    let p12 = src[sb + 12 * src_stridea]
    let p13 = src[sb + 13 * src_stridea]
    let p14 = src[sb + 14 * src_stridea]
    let p15 = src[sb + 15 * src_stridea]
    let x00 = p0 + p15
    let x01 = p1 + p14
    let x02 = p2 + p13
    let x03 = p3 + p12
    let x04 = p4 + p11
    let x05 = p5 + p10
    let x06 = p6 + p9
    let x07 = p7 + p8
    let x08 = p0 - p15
    let x09 = p1 - p14
    let x0a = p2 - p13
    let x0b = p3 - p12
    let x0c = p4 - p11
    let x0d = p5 - p10
    let x0e = p6 - p9
    let x0f = p7 - p8
    let x10 = x00 + x07
    let x11 = x01 + x06
    let x12 = x02 + x05
    let x13 = x03 + x04
    let x14 = x00 - x07
    let x15 = x01 - x06
    let x16 = x02 - x05
    let x17 = x03 - x04
    let x18 = x10 + x13
    let x19 = x11 + x12
    let x1a = x10 - x13
    let x1b = x11 - x12
    let x1c = 1.38703984532215F * x14 + 0.275899379282943F * x17
    let x1d = 1.17587560241936F * x15 + 0.785694958387102F * x16
    let x1e = -0.785694958387102F * x15 + 1.17587560241936F * x16
    let x1f = 0.275899379282943F * x14 - 1.38703984532215F * x17
    let x20 = 0.25F * (x1c - x1d)
    let x21 = 0.25F * (x1e - x1f)
    let x22 = 1.40740373752638F * x08 + 0.138617169199091F * x0f
    let x23 = 1.35331800117435F * x09 + 0.410524527522357F * x0e
    let x24 = 1.24722501298667F * x0a + 0.666655658477747F * x0d
    let x25 = 1.09320186700176F * x0b + 0.897167586342636F * x0c
    let x26 = -0.897167586342636F * x0b + 1.09320186700176F * x0c
    let x27 = 0.666655658477747F * x0a - 1.24722501298667F * x0d
    let x28 = -0.410524527522357F * x09 + 1.35331800117435F * x0e
    let x29 = 0.138617169199091F * x08 - 1.40740373752638F * x0f
    let x2a = x22 + x25
    let x2b = x23 + x24
    let x2c = x22 - x25
    let x2d = x23 - x24
    let x2e = 0.25F * (x2a - x2b)
    let x2f = 0.326640741219094F * x2c + 0.135299025036549F * x2d
    let x30 = 0.135299025036549F * x2c - 0.326640741219094F * x2d
    let x31 = x26 + x29
    let x32 = x27 + x28
    let x33 = x26 - x29
    let x34 = x27 - x28
    let x35 = 0.25F * (x31 - x32)
    let x36 = 0.326640741219094F * x33 + 0.135299025036549F * x34
    let x37 = 0.135299025036549F * x33 - 0.326640741219094F * x34
    dst[db] = 0.25F * (x18 + x19)
    dst[db + dst_stridea] = 0.25F * (x2a + x2b)
    dst[db + 2 * dst_stridea] = 0.25F * (x1c + x1d)
    dst[db + 3 * dst_stridea] = 0.707106781186547F * (x2f - x37)
    dst[db + 4 * dst_stridea] = 0.326640741219094F * x1a +
      0.135299025036549F * x1b
    dst[db + 5 * dst_stridea] = 0.707106781186547F * (x2f + x37)
    dst[db + 6 * dst_stridea] = 0.707106781186547F * (x20 - x21)
    dst[db + 7 * dst_stridea] = 0.707106781186547F * (x2e + x35)
    dst[db + 8 * dst_stridea] = 0.25F * (x18 - x19)
    dst[db + 9 * dst_stridea] = 0.707106781186547F * (x2e - x35)
    dst[db + 10 * dst_stridea] = 0.707106781186547F * (x20 + x21)
    dst[db + 11 * dst_stridea] = 0.707106781186547F * (x30 - x36)
    dst[db + 12 * dst_stridea] = 0.135299025036549F * x1a -
      0.326640741219094F * x1b
    dst[db + 13 * dst_stridea] = 0.707106781186547F * (x30 + x36)
    dst[db + 14 * dst_stridea] = 0.25F * (x1e + x1f)
    dst[db + 15 * dst_stridea] = 0.25F * (x31 + x32)
  }
}

///|
fn video_extra23_idct16_1d(
  dst : FixedArray[Float],
  dst_base : Int32,
  dst_stridea : Int32,
  dst_strideb : Int32,
  src : FixedArray[Float],
  src_base : Int32,
  src_stridea : Int32,
  src_strideb : Int32,
  add : Bool,
) -> Unit {
  for i in 0..<16 {
    let sb = src_base + i * src_strideb
    let db = dst_base + i * dst_strideb
    let p0 = src[sb]
    let p1 = src[sb + src_stridea]
    let p2 = src[sb + 2 * src_stridea]
    let p3 = src[sb + 3 * src_stridea]
    let p4 = src[sb + 4 * src_stridea]
    let p5 = src[sb + 5 * src_stridea]
    let p6 = src[sb + 6 * src_stridea]
    let p7 = src[sb + 7 * src_stridea]
    let p8 = src[sb + 8 * src_stridea]
    let p9 = src[sb + 9 * src_stridea]
    let p10 = src[sb + 10 * src_stridea]
    let p11 = src[sb + 11 * src_stridea]
    let p12 = src[sb + 12 * src_stridea]
    let p13 = src[sb + 13 * src_stridea]
    let p14 = src[sb + 14 * src_stridea]
    let p15 = src[sb + 15 * src_stridea]
    let x00 = 1.4142135623731F * p0
    let x01 = 1.40740373752638F * p1 + 0.138617169199091F * p15
    let x02 = 1.38703984532215F * p2 + 0.275899379282943F * p14
    let x03 = 1.35331800117435F * p3 + 0.410524527522357F * p13
    let x04 = 1.30656296487638F * p4 + 0.541196100146197F * p12
    let x05 = 1.24722501298667F * p5 + 0.666655658477747F * p11
    let x06 = 1.17587560241936F * p6 + 0.785694958387102F * p10
    let x07 = 1.09320186700176F * p7 + 0.897167586342636F * p9
    let x08 = 1.4142135623731F * p8
    let x09 = -0.897167586342636F * p7 + 1.09320186700176F * p9
    let x0a = 0.785694958387102F * p6 - 1.17587560241936F * p10
    let x0b = -0.666655658477747F * p5 + 1.24722501298667F * p11
    let x0c = 0.541196100146197F * p4 - 1.30656296487638F * p12
    let x0d = -0.410524527522357F * p3 + 1.35331800117435F * p13
    let x0e = 0.275899379282943F * p2 - 1.38703984532215F * p14
    let x0f = -0.138617169199091F * p1 + 1.40740373752638F * p15
    let x12 = x00 + x08
    let x13 = x01 + x07
    let x14 = x02 + x06
    let x15 = x03 + x05
    let x16 = 1.4142135623731F * x04
    let x17 = x00 - x08
    let x18 = x01 - x07
    let x19 = x02 - x06
    let x1a = x03 - x05
    let x1d = x12 + x16
    let x1e = x13 + x15
    let x1f = 1.4142135623731F * x14
    let x20 = x12 - x16
    let x21 = x13 - x15
    let x22 = 0.25F * (x1d - x1f)
    let x23 = 0.25F * (x20 + x21)
    let x24 = 0.25F * (x20 - x21)
    let x25 = 1.4142135623731F * x17
    let x26 = 1.30656296487638F * x18 + 0.541196100146197F * x1a
    let x27 = 1.4142135623731F * x19
    let x28 = -0.541196100146197F * x18 + 1.30656296487638F * x1a
    let x29 = 0.176776695296637F * (x25 + x27) + 0.25F * x26
    let x2a = 0.25F * (x25 - x27)
    let x2b = 0.176776695296637F * (x25 + x27) - 0.25F * x26
    let x2c = 0.353553390593274F * x28
    let x1b = 0.707106781186547F * (x2a - x2c)
    let x1c = 0.707106781186547F * (x2a + x2c)
    let x2d = 1.4142135623731F * x0c
    let x2e = x0b + x0d
    let x2f = x0a + x0e
    let x30 = x09 + x0f
    let x31 = x09 - x0f
    let x32 = x0a - x0e
    let x33 = x0b - x0d
    let x37 = 1.4142135623731F * x2d
    let x38 = 1.30656296487638F * x2e + 0.541196100146197F * x30
    let x39 = 1.4142135623731F * x2f
    let x3a = -0.541196100146197F * x2e + 1.30656296487638F * x30
    let x3b = 0.176776695296637F * (x37 + x39) + 0.25F * x38
    let x3c = 0.25F * (x37 - x39)
    let x3d = 0.176776695296637F * (x37 + x39) - 0.25F * x38
    let x3e = 0.353553390593274F * x3a
    let x34 = 0.707106781186547F * (x3c - x3e)
    let x35 = 0.707106781186547F * (x3c + x3e)
    let x3f = 1.4142135623731F * x32
    let x40 = x31 + x33
    let x41 = x31 - x33
    let x42 = 0.25F * (x3f + x40)
    let x43 = 0.25F * (x3f - x40)
    let x44 = 0.353553390593274F * x41
    let d0 = if add {
      dst[db]
    } else {
      0.0F
    }
    let d1 = if add {
      dst[db + dst_stridea]
    } else {
      0.0F
    }
    let d2 = if add {
      dst[db + 2 * dst_stridea]
    } else {
      0.0F
    }
    let d3 = if add {
      dst[db + 3 * dst_stridea]
    } else {
      0.0F
    }
    let d4 = if add {
      dst[db + 4 * dst_stridea]
    } else {
      0.0F
    }
    let d5 = if add {
      dst[db + 5 * dst_stridea]
    } else {
      0.0F
    }
    let d6 = if add {
      dst[db + 6 * dst_stridea]
    } else {
      0.0F
    }
    let d7 = if add {
      dst[db + 7 * dst_stridea]
    } else {
      0.0F
    }
    let d8 = if add {
      dst[db + 8 * dst_stridea]
    } else {
      0.0F
    }
    let d9 = if add {
      dst[db + 9 * dst_stridea]
    } else {
      0.0F
    }
    let d10 = if add {
      dst[db + 10 * dst_stridea]
    } else {
      0.0F
    }
    let d11 = if add {
      dst[db + 11 * dst_stridea]
    } else {
      0.0F
    }
    let d12 = if add {
      dst[db + 12 * dst_stridea]
    } else {
      0.0F
    }
    let d13 = if add {
      dst[db + 13 * dst_stridea]
    } else {
      0.0F
    }
    let d14 = if add {
      dst[db + 14 * dst_stridea]
    } else {
      0.0F
    }
    let d15 = if add {
      dst[db + 15 * dst_stridea]
    } else {
      0.0F
    }
    dst[db] = d0 + 0.176776695296637F * (x1d + x1f) + 0.25F * x1e
    dst[db + dst_stridea] = d1 + 0.707106781186547F * (x29 + x3d)
    dst[db + 2 * dst_stridea] = d2 + 0.707106781186547F * (x29 - x3d)
    dst[db + 3 * dst_stridea] = d3 + 0.707106781186547F * (x23 - x43)
    dst[db + 4 * dst_stridea] = d4 + 0.707106781186547F * (x23 + x43)
    dst[db + 5 * dst_stridea] = d5 + 0.707106781186547F * (x1b - x35)
    dst[db + 6 * dst_stridea] = d6 + 0.707106781186547F * (x1b + x35)
    dst[db + 7 * dst_stridea] = d7 + 0.707106781186547F * (x22 + x44)
    dst[db + 8 * dst_stridea] = d8 + 0.707106781186547F * (x22 - x44)
    dst[db + 9 * dst_stridea] = d9 + 0.707106781186547F * (x1c + x34)
    dst[db + 10 * dst_stridea] = d10 + 0.707106781186547F * (x1c - x34)
    dst[db + 11 * dst_stridea] = d11 + 0.707106781186547F * (x24 + x42)
    dst[db + 12 * dst_stridea] = d12 + 0.707106781186547F * (x24 - x42)
    dst[db + 13 * dst_stridea] = d13 + 0.707106781186547F * (x2b - x3b)
    dst[db + 14 * dst_stridea] = d14 + 0.707106781186547F * (x2b + x3b)
    dst[db + 15 * dst_stridea] = d15 + 0.176776695296637F * (x1d + x1f) -
      0.25F * x1e
  }
}
///|
fn video_extra23_filter_freq_8(
  src : FixedArray[Float],
  src_base : Int32,
  src_linesize : Int32,
  dst : FixedArray[Float],
  dst_base : Int32,
  dst_linesize : Int32,
  expr : Option[AvExpr],
  sigma_th : Float,
) -> Unit {
  let t1 = FixedArray::make(64, 0.0F)
  let t2 = FixedArray::make(64, 0.0F)
  video_extra23_fdct8_1d(t1, 0, 1, 8, src, src_base, 1, src_linesize)
  video_extra23_fdct8_1d(t2, 0, 8, 1, t1, 0, 8, 1)
  match expr {
    Some(e) => {
      let vars : Array[Double] = [0.0]
      for i in 0..<64 {
        vars[0] = t2[i].abs().to_double()
        let factor = e.eval(vars)
        t2[i] = Float::from_double(t2[i].to_double() * factor)
      }
    }
    None =>
      for i in 0..<64 {
        if t2[i].abs() < sigma_th {
          t2[i] = 0.0F
        }
      }
  }
  video_extra23_idct8_1d(t1, 0, 1, 8, t2, 0, 1, 8, false)
  video_extra23_idct8_1d(dst, dst_base, dst_linesize, 1, t1, 0, 8, 1, true)
}

///|
fn video_extra23_filter_freq_16(
  src : FixedArray[Float],
  src_base : Int32,
  src_linesize : Int32,
  dst : FixedArray[Float],
  dst_base : Int32,
  dst_linesize : Int32,
  expr : Option[AvExpr],
  sigma_th : Float,
) -> Unit {
  let t1 = FixedArray::make(256, 0.0F)
  let t2 = FixedArray::make(256, 0.0F)
  video_extra23_fdct16_1d(t1, 0, 1, 16, src, src_base, 1, src_linesize)
  video_extra23_fdct16_1d(t2, 0, 16, 1, t1, 0, 16, 1)
  match expr {
    Some(e) => {
      let vars : Array[Double] = [0.0]
      for i in 0..<256 {
        vars[0] = t2[i].abs().to_double()
        let factor = e.eval(vars)
        t2[i] = Float::from_double(t2[i].to_double() * factor)
      }
    }
    None =>
      for i in 0..<256 {
        if t2[i].abs() < sigma_th {
          t2[i] = 0.0F
        }
      }
  }
  video_extra23_idct16_1d(t1, 0, 1, 16, t2, 0, 1, 16, false)
  video_extra23_idct16_1d(dst, dst_base, dst_linesize, 1, t1, 0, 16, 1, true)
}

///|
fn video_pixel_dctdnoiz(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoDctDnoizOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  let packed = match layout {
    Packed(step) =>
      step == 3 &&
      (info.model is RgbModel) &&
      info.depth == 8 &&
      !info.is_float &&
      !info.big_endian &&
      !info.alpha
    _ => false
  }
  let planar = match layout {
    PlanarRgb(sample_bytes~, alpha~) =>
      sample_bytes == 1 &&
      !alpha &&
      (info.model is RgbModel) &&
      info.depth == 8 &&
      !info.is_float &&
      !info.big_endian
    _ => false
  }
  if !packed && !planar {
    raise VideoGeometryError("dctdnoiz does not support this pixel format")
  }
  let bsize = 1 << options.n
  let overlap = if options.overlap == -1 {
    bsize - 1
  } else {
    options.overlap
  }
  if overlap > bsize - 1 {
    raise VideoGeometryError(
      "Overlap value can not except \{bsize - 1} with a block size of \{bsize}x\{bsize}",
    )
  }
  let step = bsize - overlap
  let width = frame.width
  let height = frame.height
  let pr_width = width - ((width - bsize) % step)
  let pr_height = height - ((height - bsize) % step)
  let max_slice_h = pr_height / ((bsize - 1) * 2)
  if max_slice_h == 0 {
    raise VideoGeometryError("Invalid frame dimensions for dctdnoiz")
  }
  let expr : Option[AvExpr] = match options.expr {
    None => None
    Some(source) =>
      match av_expr_parse(source, const_names=["c"]) {
        Ok(value) => Some(value)
        Err(message) =>
          raise VideoGeometryError(
            "Error when evaluating the expression '\{source}': \{message}",
          )
      }
  }
  let sigma_th = Float::from_double(options.sigma.to_double() * 3.0)
  let linesize = pr_width
  let total = linesize * pr_height
  let src = frame.data.to_fixedarray()
  let cr0 = FixedArray::make(total, 0.0F)
  let cg0 = FixedArray::make(total, 0.0F)
  let cb0 = FixedArray::make(total, 0.0F)
  let cr1 = FixedArray::make(total, 0.0F)
  let cg1 = FixedArray::make(total, 0.0F)
  let cb1 = FixedArray::make(total, 0.0F)
  let d00 = 0.5773502691896258F
  let d01 = 0.5773502691896258F
  let d02 = 0.5773502691896258F
  let d10 = 0.7071067811865475F
  let d12 = -0.7071067811865475F
  let d20 = 0.4082482904638631F
  let d21 = -0.8164965809277261F
  let d22 = 0.4082482904638631F
  let r_ch = info.red
  let g_ch = info.green
  let b_ch = info.blue
  let mut r_off = 0
  let mut g_off = 0
  let mut b_off = 0
  if planar {
    let planes = video_planes(layout)
    let spans = video_pixel_plane_spans(width, height, planes)
    r_off = spans[r_ch].offset
    g_off = spans[g_ch].offset
    b_off = spans[b_ch].offset
    for y in 0..<pr_height {
      for x in 0..<pr_width {
        let so = y * width + x
        let rf = Float::from_int(src[r_off + so].to_int() & 0xFF)
        let gf = Float::from_int(src[g_off + so].to_int() & 0xFF)
        let bf = Float::from_int(src[b_off + so].to_int() & 0xFF)
        let o = y * linesize + x
        cr0[o] = rf * d00 + gf * d01 + bf * d02
        cg0[o] = rf * d10 + bf * d12
        cb0[o] = rf * d20 + gf * d21 + bf * d22
      }
    }
  } else {
    for y in 0..<pr_height {
      for x in 0..<pr_width {
        let so = (y * width + x) * 3
        let rf = Float::from_int(src[so + r_ch].to_int() & 0xFF)
        let gf = Float::from_int(src[so + g_ch].to_int() & 0xFF)
        let bf = Float::from_int(src[so + b_ch].to_int() & 0xFF)
        let o = y * linesize + x
        cr0[o] = rf * d00 + gf * d01 + bf * d02
        cg0[o] = rf * d10 + bf * d12
        cb0[o] = rf * d20 + gf * d21 + bf * d22
      }
    }
  }
  let iweights = FixedArray::make(total, 0)
  let mut wy = 0
  while wy < pr_height - bsize + 1 {
    let mut wx = 0
    while wx < pr_width - bsize + 1 {
      for by in 0..<bsize {
        for bx in 0..<bsize {
          let idx = (wy + by) * linesize + wx + bx
          iweights[idx] += 1
        }
      }
      wx += step
    }
    wy += step
  }
  let weights = FixedArray::make(total, 0.0F)
  for i in 0..<total {
    weights[i] = Float::from_double(1.0 / iweights[i].to_double())
  }
  let slice = FixedArray::make(total, 0.0F)
  let src_planes : Array[FixedArray[Float]] = [cr0, cg0, cb0]
  let dst_planes : Array[FixedArray[Float]] = [cr1, cg1, cb1]
  let slice_h = pr_height - bsize + 1
  for p in 0..<3 {
    let sp = src_planes[p]
    let dp = dst_planes[p]
    for i in 0..<total {
      slice[i] = 0.0F
    }
    let mut by = 0
    while by < slice_h {
      let mut bx = 0
      while bx < pr_width - bsize + 1 {
        let base = by * linesize + bx
        if options.n == 3 {
          video_extra23_filter_freq_8(
            sp, base, linesize, slice, base, linesize, expr, sigma_th,
          )
        } else {
          video_extra23_filter_freq_16(
            sp, base, linesize, slice, base, linesize, expr, sigma_th,
          )
        }
        bx += step
      }
      by += step
    }
    for i in 0..<total {
      dp[i] = slice[i] * weights[i]
    }
  }
  let out = video_pixel_copy(frame)
  if planar {
    for y in 0..<pr_height {
      for x in 0..<pr_width {
        let o = y * linesize + x
        let so = y * width + x
        let rv = cr1[o] * d00 + cg1[o] * d10 + cb1[o] * d20
        let gv = cr1[o] * d01 + cb1[o] * d21
        let bv = cr1[o] * d02 + cg1[o] * d12 + cb1[o] * d22
        out[r_off + so] = video_pixel_clip_uint8_double(rv.to_double()).to_byte()
        out[g_off + so] = video_pixel_clip_uint8_double(gv.to_double()).to_byte()
        out[b_off + so] = video_pixel_clip_uint8_double(bv.to_double()).to_byte()
      }
    }
  } else {
    for y in 0..<pr_height {
      for x in 0..<pr_width {
        let o = y * linesize + x
        let so = (y * width + x) * 3
        let rv = cr1[o] * d00 + cg1[o] * d10 + cb1[o] * d20
        let gv = cr1[o] * d01 + cb1[o] * d21
        let bv = cr1[o] * d02 + cg1[o] * d12 + cb1[o] * d22
        out[so + r_ch] = video_pixel_clip_uint8_double(rv.to_double()).to_byte()
        out[so + g_ch] = video_pixel_clip_uint8_double(gv.to_double()).to_byte()
        out[so + b_ch] = video_pixel_clip_uint8_double(bv.to_double()).to_byte()
      }
    }
  }
  {
    width: frame.width,
    height: frame.height,
    data: Bytes::from_array(out[:]),
  }
}
