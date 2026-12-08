///|
/// Whitebox tests for the SIMD (`@v128`) VP9 sub-pixel motion-compensation
/// kernels (`vp9_mc_v128.mbt`).
///
/// The `vr_*` functions are verbatim transcriptions of the scalar port
/// (`libavcodec/vp9_inter_recon.mbt`: `Vp9Decoder::mc_kernel`) — the parent
/// package's methods are not visible from a subpackage, so the reference is
/// carried here. Both must agree bit-for-bit on every phase, filter type,
/// size and bit depth.

///|
/// Verbatim `ff_vp9_subpel_filters[3][16][8]`, flattened exactly like
/// `libavcodec/vp9_inter_tables.mbt` (`[type][phase][tap]`, row stride 128).
let vr_subpel_filters : Array[Int32] = [
  0, 0, 0, 128, 0, 0, 0, 0, 0, 1, -5, 126, 8, -3, 1, 0, -1, 3, -10, 122, 18, -6,
  2, 0, -1, 4, -13, 118, 27, -9, 3, -1, -1, 4, -16, 112, 37, -11, 4, -1, -1, 5, -18,
  105, 48, -14, 4, -1, -1, 5, -19, 97, 58, -16, 5, -1, -1, 6, -19, 88, 68, -18, 5,
  -1, -1, 6, -19, 78, 78, -19, 6, -1, -1, 5, -18, 68, 88, -19, 6, -1, -1, 5, -16,
  58, 97, -19, 5, -1, -1, 4, -14, 48, 105, -18, 5, -1, -1, 4, -11, 37, 112, -16,
  4, -1, -1, 3, -9, 27, 118, -13, 4, -1, 0, 2, -6, 18, 122, -10, 3, -1, 0, 1, -3,
  8, 126, -5, 1, 0, 0, 0, 0, 128, 0, 0, 0, 0, -1, 3, -7, 127, 8, -3, 1, 0, -2, 5,
  -13, 125, 17, -6, 3, -1, -3, 7, -17, 121, 27, -10, 5, -2, -4, 9, -20, 115, 37,
  -13, 6, -2, -4, 10, -23, 108, 48, -16, 8, -3, -4, 10, -24, 100, 59, -19, 9, -3,
  -4, 11, -24, 90, 70, -21, 10, -4, -4, 11, -23, 80, 80, -23, 11, -4, -4, 10, -21,
  70, 90, -24, 11, -4, -3, 9, -19, 59, 100, -24, 10, -4, -3, 8, -16, 48, 108, -23,
  10, -4, -2, 6, -13, 37, 115, -20, 9, -4, -2, 5, -10, 27, 121, -17, 7, -3, -1, 3,
  -6, 17, 125, -13, 5, -2, 0, 1, -3, 8, 127, -7, 3, -1, 0, 0, 0, 128, 0, 0, 0, 0,
  -3, -1, 32, 64, 38, 1, -3, 0, -2, -2, 29, 63, 41, 2, -3, 0, -2, -2, 26, 63, 43,
  4, -4, 0, -2, -3, 24, 62, 46, 5, -4, 0, -2, -3, 21, 60, 49, 7, -4, 0, -1, -4, 18,
  59, 51, 9, -4, 0, -1, -4, 16, 57, 53, 12, -4, -1, -1, -4, 14, 55, 55, 14, -4, -1,
  -1, -4, 12, 53, 57, 16, -4, -1, 0, -4, 9, 51, 59, 18, -4, -1, 0, -4, 7, 49, 60,
  21, -3, -2, 0, -4, 5, 46, 62, 24, -3, -2, 0, -4, 4, 43, 63, 26, -2, -2, 0, -3,
  2, 41, 63, 29, -2, -2, 0, -3, 1, 38, 64, 32, -1, -3,
]

///|
/// Filter-mode → table row, as `vp9_filter_to_table`. */
fn vr_filter_to_table(mode : Int32) -> Int32 {
  match mode {
    1 => 2
    2 => 1
    _ => 0
  }
}

///|
fn vr_clip_pixel(v : Int32, max : Int32) -> Int32 {
  if v < 0 {
    0
  } else if v > max {
    max
  } else {
    v
  }
}

///|
/// Verbatim `mc_kernel`. */
fn vr_mc_kernel(
  dst : FixedArray[Int32],
  dst_off : Int32,
  dst_stride : Int32,
  src : FixedArray[Int32],
  src_off : Int32,
  src_stride : Int32,
  w : Int32,
  h : Int32,
  fx : Int32,
  fy : Int32,
  filter : Int32,
  avg : Bool,
  pixel_max : Int32,
) -> Unit {
  if fx == 0 && fy == 0 {
    let mut so = src_off
    let mut do_ = dst_off
    for _ in 0..<h {
      if avg {
        for x in 0..<w {
          dst[do_ + x] = (dst[do_ + x] + src[so + x] + 1) / 2
        }
      } else {
        for x in 0..<w {
          dst[do_ + x] = src[so + x]
        }
      }
      so += src_stride
      do_ += dst_stride
    }
    return
  }
  if filter == 3 {
    if fy == 0 {
      let mut so = src_off
      let mut do_ = dst_off
      for _ in 0..<h {
        for x in 0..<w {
          let v = vr_clip_pixel(
            src[so + x] + ((fx * (src[so + x + 1] - src[so + x]) + 8) >> 4),
            pixel_max,
          )
          dst[do_ + x] = if avg { (dst[do_ + x] + v + 1) / 2 } else { v }
        }
        so += src_stride
        do_ += dst_stride
      }
    } else if fx == 0 {
      let mut so = src_off
      let mut do_ = dst_off
      for _ in 0..<h {
        for x in 0..<w {
          let v = vr_clip_pixel(
            src[so + x] +
            ((fy * (src[so + x + src_stride] - src[so + x]) + 8) >> 4),
            pixel_max,
          )
          dst[do_ + x] = if avg { (dst[do_ + x] + v + 1) / 2 } else { v }
        }
        so += src_stride
        do_ += dst_stride
      }
    } else {
      let tmp : FixedArray[Int32] = FixedArray::make(64 * (h + 1), 0)
      let mut so = src_off
      let mut to = 0
      for _ in 0..<(h + 1) {
        for x in 0..<w {
          tmp[to + x] = vr_clip_pixel(
            src[so + x] + ((fx * (src[so + x + 1] - src[so + x]) + 8) >> 4),
            pixel_max,
          )
        }
        to += 64
        so += src_stride
      }
      let mut do_ = dst_off
      to = 0
      for _ in 0..<h {
        for x in 0..<w {
          let v = vr_clip_pixel(
            tmp[to + x] + ((fy * (tmp[to + x + 64] - tmp[to + x]) + 8) >> 4),
            pixel_max,
          )
          dst[do_ + x] = if avg { (dst[do_ + x] + v + 1) / 2 } else { v }
        }
        to += 64
        do_ += dst_stride
      }
    }
    return
  }
  let ftab = vr_filter_to_table(filter)
  let filters = vr_subpel_filters
  if fy == 0 {
    let fb = ftab * 128 + fx * 8
    let mut so = src_off
    let mut do_ = dst_off
    for _ in 0..<h {
      for x in 0..<w {
        let v = vr_clip_pixel(
          (
            filters[fb] * src[so + x - 3] +
            filters[fb + 1] * src[so + x - 2] +
            filters[fb + 2] * src[so + x - 1] +
            filters[fb + 3] * src[so + x] +
            filters[fb + 4] * src[so + x + 1] +
            filters[fb + 5] * src[so + x + 2] +
            filters[fb + 6] * src[so + x + 3] +
            filters[fb + 7] * src[so + x + 4] +
            64
          ) >>
          7,
          pixel_max,
        )
        dst[do_ + x] = if avg { (dst[do_ + x] + v + 1) / 2 } else { v }
      }
      so += src_stride
      do_ += dst_stride
    }
  } else if fx == 0 {
    let fb = ftab * 128 + fy * 8
    let mut so = src_off
    let mut do_ = dst_off
    for _ in 0..<h {
      for x in 0..<w {
        let v = vr_clip_pixel(
          (
            filters[fb] * src[so + x - 3 * src_stride] +
            filters[fb + 1] * src[so + x - 2 * src_stride] +
            filters[fb + 2] * src[so + x - src_stride] +
            filters[fb + 3] * src[so + x] +
            filters[fb + 4] * src[so + x + src_stride] +
            filters[fb + 5] * src[so + x + 2 * src_stride] +
            filters[fb + 6] * src[so + x + 3 * src_stride] +
            filters[fb + 7] * src[so + x + 4 * src_stride] +
            64
          ) >>
          7,
          pixel_max,
        )
        dst[do_ + x] = if avg { (dst[do_ + x] + v + 1) / 2 } else { v }
      }
      so += src_stride
      do_ += dst_stride
    }
  } else {
    let tmp : FixedArray[Int32] = FixedArray::make(64 * (h + 7), 0)
    let fb = ftab * 128 + fx * 8
    let mut so = src_off - 3 * src_stride
    let mut to = 0
    for _ in 0..<(h + 7) {
      for x in 0..<w {
        tmp[to + x] = vr_clip_pixel(
          (
            filters[fb] * src[so + x - 3] +
            filters[fb + 1] * src[so + x - 2] +
            filters[fb + 2] * src[so + x - 1] +
            filters[fb + 3] * src[so + x] +
            filters[fb + 4] * src[so + x + 1] +
            filters[fb + 5] * src[so + x + 2] +
            filters[fb + 6] * src[so + x + 3] +
            filters[fb + 7] * src[so + x + 4] +
            64
          ) >>
          7,
          pixel_max,
        )
      }
      to += 64
      so += src_stride
    }
    let fb2 = ftab * 128 + fy * 8
    let mut do_ = dst_off
    to = 3 * 64
    for _ in 0..<h {
      for x in 0..<w {
        let v = vr_clip_pixel(
          (
            filters[fb2] * tmp[to + x - 3 * 64] +
            filters[fb2 + 1] * tmp[to + x - 2 * 64] +
            filters[fb2 + 2] * tmp[to + x - 64] +
            filters[fb2 + 3] * tmp[to + x] +
            filters[fb2 + 4] * tmp[to + x + 64] +
            filters[fb2 + 5] * tmp[to + x + 2 * 64] +
            filters[fb2 + 6] * tmp[to + x + 3 * 64] +
            filters[fb2 + 7] * tmp[to + x + 4 * 64] +
            64
          ) >>
          7,
          pixel_max,
        )
        dst[do_ + x] = if avg { (dst[do_ + x] + v + 1) / 2 } else { v }
      }
      to += 64
      do_ += dst_stride
    }
  }
}

///|
/// The eight coefficient taps of `(type, phase)`. */
fn vr_coeffs(mode : Int32, phase : Int32) -> Array[Int32] {
  let fb = vr_filter_to_table(mode) * 128 + phase * 8
  [
    vr_subpel_filters[fb],
    vr_subpel_filters[fb + 1],
    vr_subpel_filters[fb + 2],
    vr_subpel_filters[fb + 3],
    vr_subpel_filters[fb + 4],
    vr_subpel_filters[fb + 5],
    vr_subpel_filters[fb + 6],
    vr_subpel_filters[fb + 7],
  ]
}

///|
/// Deterministic plane generator (LCG). */
fn vr_gen(seed : UInt32, n : Int32, max : Int32) -> FixedArray[Int32] {
  let a : FixedArray[Int32] = FixedArray::make(n, 0)
  let mut s = seed
  for i = 0; i < n; i = i + 1 {
    s = s * 1103515245U + 12345U
    a[i] = ((s >> 16) & 0xFFFFU).reinterpret_as_int() % (max + 1)
  }
  a
}

///|
fn vr_copy(a : FixedArray[Int32]) -> FixedArray[Int32] {
  let b : FixedArray[Int32] = FixedArray::make(a.length(), 0)
  for i = 0; i < a.length(); i = i + 1 {
    b[i] = a[i]
  }
  b
}

///|
fn vr_same(a : FixedArray[Int32], b : FixedArray[Int32]) -> Bool {
  if a.length() != b.length() {
    return false
  }
  for i = 0; i < a.length(); i = i + 1 {
    if a[i] != b[i] {
      return false
    }
  }
  true
}

///|
test "vp9 mc v128: 8-tap h/v/hv over all phases, filters, sizes, depths" {
  let sstride : Int32 = 96
  let src_n = sstride * 96
  let dstride : Int32 = 80
  let dst_n = dstride * 96
  // source plane is padded by 4 samples on each side for the 8-tap reach
  let soff = 24 * sstride + 12
  let dstoff = 24 * dstride + 8
  for pixel_max in [255, 1023, 4095] {
    for filter in [0, 1, 2] {
      for
        (fx, fy) in [
          (0, 0),
          (1, 0),
          (4, 0),
          (15, 0),
          (0, 1),
          (0, 4),
          (0, 15),
          (4, 4),
          (7, 9),
          (15, 15),
          (1, 15),
          (15, 1),
        ] {
        for
          (w, h) in [
            (4, 4),
            (8, 8),
            (16, 16),
            (32, 32),
            (2, 2),
            (6, 6),
            (64, 4),
          ] {
          if w > 64 {
            continue
          }
          let src = vr_gen(
            0x9E3779B9U +
            w.reinterpret_as_uint() * 31U +
            h.reinterpret_as_uint() +
            (fx * 16 + fy).reinterpret_as_uint(),
            src_n,
            pixel_max,
          )
          // base destination (for avg paths) must match on both sides
          let base = vr_gen(
            0x5A5A5A5AU + w.reinterpret_as_uint(),
            dst_n,
            pixel_max,
          )
          for avg in [false, true] {
            // ---- 1D horizontal ----
            if fy == 0 && fx != 0 {
              let e1 = vr_copy(base)
              let e2 = vr_copy(base)
              vr_mc_kernel(
                e1, dstoff, dstride, src, soff, sstride, w, h, fx, fy, filter, avg,
                pixel_max,
              )
              vp9_8tap_1d_h_v128(
                e2,
                dstoff,
                dstride,
                src,
                soff,
                sstride,
                w,
                h,
                vr_coeffs(filter, fx),
                pixel_max,
                avg~,
              )
              assert_true(vr_same(e1, e2))
            }
            // ---- 1D vertical ----
            if fx == 0 && fy != 0 && filter != 3 {
              let e1 = vr_copy(base)
              let e2 = vr_copy(base)
              vr_mc_kernel(
                e1, dstoff, dstride, src, soff, sstride, w, h, fx, fy, filter, avg,
                pixel_max,
              )
              vp9_8tap_1d_v_v128(
                e2,
                dstoff,
                dstride,
                src,
                soff,
                sstride,
                w,
                h,
                vr_coeffs(filter, fy),
                pixel_max,
                avg~,
              )
              assert_true(vr_same(e1, e2))
            }
            // ---- 2D ----
            if fx != 0 && fy != 0 && filter != 3 {
              let e1 = vr_copy(base)
              let e2 = vr_copy(base)
              vr_mc_kernel(
                e1, dstoff, dstride, src, soff, sstride, w, h, fx, fy, filter, avg,
                pixel_max,
              )
              let tmp : FixedArray[Int32] = FixedArray::make(64 * (h + 7), 0)
              vp9_8tap_1d_hv_v128(
                e2,
                dstoff,
                dstride,
                src,
                soff,
                sstride,
                tmp,
                64,
                w,
                h,
                vr_coeffs(filter, fx),
                vr_coeffs(filter, fy),
                pixel_max,
                avg~,
              )
              assert_true(vr_same(e1, e2))
            }
          }
        }
      }
    }
  }
}

///|
test "vp9 mc v128: bilinear family all phases and sizes" {
  let sstride : Int32 = 96
  let src_n = sstride * 80
  let dstride : Int32 = 80
  let dst_n = dstride * 80
  let soff = 16 * sstride + 12
  let dstoff = 16 * dstride + 8
  for pixel_max in [255, 1023, 4095] {
    for
      (fx, fy) in [
        (1, 0),
        (7, 0),
        (15, 0),
        (0, 1),
        (0, 7),
        (0, 15),
        (1, 1),
        (7, 9),
        (15, 15),
      ] {
      for (w, h) in [(4, 4), (8, 8), (16, 16), (32, 32), (6, 6), (2, 2)] {
        let src = vr_gen(
          0xDEADBEEFU +
          w.reinterpret_as_uint() +
          (fx * 16 + fy).reinterpret_as_uint(),
          src_n,
          pixel_max,
        )
        let base = vr_gen(
          0xC0FFEE01U + w.reinterpret_as_uint(),
          dst_n,
          pixel_max,
        )
        for avg in [false, true] {
          let e1 = vr_copy(base)
          let e2 = vr_copy(base)
          vr_mc_kernel(
            e1, dstoff, dstride, src, soff, sstride, w, h, fx, fy, 3, avg, pixel_max,
          )
          vp9_bilinear_v128(
            e2,
            dstoff,
            dstride,
            src,
            soff,
            sstride,
            w,
            h,
            fx,
            fy,
            pixel_max,
            avg~,
          )
          assert_true(vr_same(e1, e2))
        }
      }
    }
  }
}

///|
test "vp9 mc v128: whole-pixel copy and avg" {
  let sstride : Int32 = 96
  let src_n = sstride * 80
  let dstride : Int32 = 80
  let dst_n = dstride * 80
  let soff = 16 * sstride + 12
  let dstoff = 16 * dstride + 8
  for pixel_max in [255, 1023] {
    for (w, h) in [(4, 4), (8, 8), (16, 16), (32, 32), (64, 8), (6, 6)] {
      let src = vr_gen(0xABCDEF01U + w.reinterpret_as_uint(), src_n, pixel_max)
      let base = vr_gen(0x13572468U + w.reinterpret_as_uint(), dst_n, pixel_max)
      for avg in [false, true] {
        let e1 = vr_copy(base)
        let e2 = vr_copy(base)
        vr_mc_kernel(
          e1, dstoff, dstride, src, soff, sstride, w, h, 0, 0, 0, avg, pixel_max,
        )
        vp9_fpel_copy_v128(e2, dstoff, dstride, src, soff, sstride, w, h, avg~)
        assert_true(vr_same(e1, e2))
      }
    }
  }
}

///|
test "vp9 mc v128: extreme pixel values stay clipped" {
  // All-zero and all-max sources drive the negative filter taps into both
  // clamp rails; the outputs must match the scalar reference exactly.
  let sstride : Int32 = 96
  let src_n = sstride * 80
  let dstride : Int32 = 80
  let dst_n = dstride * 80
  let soff = 16 * sstride + 12
  let dstoff = 16 * dstride + 8
  for pixel_max in [255, 1023] {
    for fill in [0, pixel_max] {
      let src : FixedArray[Int32] = FixedArray::make(src_n, fill)
      let base : FixedArray[Int32] = FixedArray::make(dst_n, fill / 2)
      for filter in [0, 1, 2] {
        for (fx, fy) in [(4, 0), (0, 4), (4, 4), (15, 15)] {
          let e1 = vr_copy(base)
          let e2 = vr_copy(base)
          vr_mc_kernel(
            e1, dstoff, dstride, src, soff, sstride, 8, 8, fx, fy, filter, false,
            pixel_max,
          )
          if fy == 0 {
            vp9_8tap_1d_h_v128(
              e2,
              dstoff,
              dstride,
              src,
              soff,
              sstride,
              8,
              8,
              vr_coeffs(filter, fx),
              pixel_max,
            )
          } else if fx == 0 {
            vp9_8tap_1d_v_v128(
              e2,
              dstoff,
              dstride,
              src,
              soff,
              sstride,
              8,
              8,
              vr_coeffs(filter, fy),
              pixel_max,
            )
          } else {
            let tmp : FixedArray[Int32] = FixedArray::make(64 * 15, 0)
            vp9_8tap_1d_hv_v128(
              e2,
              dstoff,
              dstride,
              src,
              soff,
              sstride,
              tmp,
              64,
              8,
              8,
              vr_coeffs(filter, fx),
              vr_coeffs(filter, fy),
              pixel_max,
            )
          }
          assert_true(vr_same(e1, e2))
        }
      }
    }
  }
}

///|
/// Independent golden vectors from FFmpeg 9.0.3 `libavcodec_ref.a` pure C (`.scratch/p1_golden_gen.c`, `av_force_cpu_flags(0)`): `ff_vp9dsp_init` `mc[][][][][]`
/// (8-tap smooth/regular/sharp, bilinear, fpel put/avg) at 8 and 10-bit.
/// (bd, w, h, filter, avg, mx, my, extreme source, golden)
test "vp9 mc v128: FFmpeg 9.0.3 golden mc" {
  let cases : Array[
    (Int32, Int32, Int32, Int32, Bool, Int32, Int32, Bool, Array[Int32]),
  ] = [
    (
      8,
      8,
      8,
      1,
      false,
      0,
      0,
      false,
      [
        207, 254, 45, 92, 139, 186, 233, 24, 175, 222, 13, 60, 107, 154, 201, 248,
        143, 190, 237, 28, 75, 122, 169, 216, 111, 158, 205, 252, 43, 90, 137, 184,
        79, 126, 173, 220, 11, 58, 105, 152, 47, 94, 141, 188, 235, 26, 73, 120,
        15, 62, 109, 156, 203, 250, 41, 88, 239, 30, 77, 124, 171, 218, 9, 56,
      ],
    ),
    (
      8,
      8,
      8,
      1,
      true,
      0,
      0,
      false,
      [
        166, 199, 104, 137, 170, 203, 236, 13, 198, 231, 8, 41, 74, 107, 140, 173,
        102, 135, 168, 73, 106, 139, 172, 205, 134, 167, 200, 233, 138, 171, 76,
        109, 166, 71, 104, 137, 42, 75, 108, 141, 70, 103, 136, 169, 202, 107, 140,
        173, 102, 135, 168, 201, 106, 139, 44, 77, 134, 39, 72, 105, 138, 171, 76,
        109,
      ],
    ),
    (
      8,
      8,
      8,
      3,
      false,
      5,
      0,
      false,
      [
        222, 189, 60, 107, 154, 201, 168, 39, 190, 157, 28, 75, 122, 169, 216, 183,
        158, 205, 172, 43, 90, 137, 184, 151, 126, 173, 220, 187, 58, 105, 152, 199,
        94, 141, 188, 155, 26, 73, 120, 167, 62, 109, 156, 203, 170, 41, 88, 135,
        30, 77, 124, 171, 218, 185, 56, 103, 174, 45, 92, 139, 186, 153, 24, 71,
      ],
    ),
    (
      8,
      8,
      8,
      3,
      true,
      0,
      11,
      false,
      [
        155, 188, 93, 126, 159, 192, 225, 90, 187, 220, 85, 30, 63, 96, 129, 162,
        91, 124, 157, 150, 95, 128, 161, 194, 123, 156, 189, 222, 127, 160, 65, 98,
        155, 60, 93, 126, 119, 64, 97, 130, 59, 92, 125, 158, 191, 184, 129, 162,
        179, 124, 157, 190, 95, 128, 33, 66, 123, 116, 61, 94, 127, 160, 153, 98,
      ],
    ),
    (
      8,
      8,
      8,
      3,
      false,
      15,
      1,
      true,
      [
        225, 30, 225, 30, 225, 30, 225, 30, 30, 225, 30, 225, 30, 225, 30, 225, 225,
        30, 225, 30, 225, 30, 225, 30, 30, 225, 30, 225, 30, 225, 30, 225, 225, 30,
        225, 30, 225, 30, 225, 30, 30, 225, 30, 225, 30, 225, 30, 225, 225, 30, 225,
        30, 225, 30, 225, 30, 30, 225, 30, 225, 30, 225, 30, 225,
      ],
    ),
    (
      8,
      8,
      8,
      1,
      false,
      7,
      0,
      true,
      [
        106, 149, 106, 149, 106, 149, 106, 149, 149, 106, 149, 106, 149, 106, 149,
        106, 106, 149, 106, 149, 106, 149, 106, 149, 149, 106, 149, 106, 149, 106,
        149, 106, 106, 149, 106, 149, 106, 149, 106, 149, 149, 106, 149, 106, 149,
        106, 149, 106, 106, 149, 106, 149, 106, 149, 106, 149, 149, 106, 149, 106,
        149, 106, 149, 106,
      ],
    ),
    (
      8,
      8,
      8,
      0,
      false,
      0,
      9,
      false,
      [
        199, 222, 49, 64, 121, 170, 201, 142, 159, 214, 131, 64, 87, 136, 193, 216,
        125, 174, 205, 146, 47, 102, 153, 208, 91, 140, 197, 220, 47, 62, 119, 168,
        51, 106, 157, 212, 129, 62, 85, 134, 51, 66, 123, 172, 203, 144, 45, 100,
        133, 66, 89, 138, 195, 218, 45, 60, 207, 148, 49, 104, 155, 210, 127, 60,
      ],
    ),
    (
      8,
      8,
      8,
      2,
      true,
      13,
      6,
      true,
      [
        146, 117, 165, 136, 184, 155, 203, 46, 155, 203, 46, 94, 65, 113, 84, 132,
        114, 85, 133, 104, 152, 123, 171, 142, 123, 171, 142, 190, 161, 209, 52,
        100, 210, 53, 101, 72, 120, 91, 139, 110, 91, 139, 110, 158, 129, 177, 148,
        196, 178, 149, 197, 168, 88, 59, 107, 78, 59, 107, 78, 126, 97, 145, 116,
        164,
      ],
    ),
    (
      8,
      4,
      4,
      1,
      false,
      3,
      14,
      true,
      [210, 45, 210, 45, 45, 210, 45, 210, 210, 45, 210, 45, 45, 210, 45, 210],
    ),
    (
      10,
      8,
      8,
      1,
      false,
      0,
      0,
      false,
      [
        207, 254, 301, 348, 395, 442, 489, 536, 687, 734, 781, 828, 875, 922, 969,
        1016, 143, 190, 237, 284, 331, 378, 425, 472, 623, 670, 717, 764, 811, 858,
        905, 952, 79, 126, 173, 220, 267, 314, 361, 408, 559, 606, 653, 700, 747,
        794, 841, 888, 15, 62, 109, 156, 203, 250, 297, 344, 495, 542, 589, 636,
        683, 730, 777, 824,
      ],
    ),
    (
      10,
      8,
      8,
      1,
      true,
      0,
      0,
      false,
      [
        422, 455, 488, 521, 554, 587, 620, 653, 454, 487, 520, 553, 586, 619, 652,
        685, 486, 519, 552, 585, 618, 651, 684, 717, 518, 551, 584, 617, 650, 683,
        716, 749, 550, 71, 104, 137, 170, 203, 236, 269, 582, 615, 648, 681, 714,
        747, 780, 813, 102, 135, 168, 201, 234, 267, 300, 333, 646, 679, 712, 745,
        778, 811, 844, 877,
      ],
    ),
    (
      10,
      8,
      8,
      3,
      false,
      5,
      0,
      false,
      [
        222, 269, 316, 363, 410, 457, 504, 551, 702, 749, 796, 843, 890, 937, 984,
        711, 158, 205, 252, 299, 346, 393, 440, 487, 638, 685, 732, 779, 826, 873,
        920, 967, 94, 141, 188, 235, 282, 329, 376, 423, 574, 621, 668, 715, 762,
        809, 856, 903, 30, 77, 124, 171, 218, 265, 312, 359, 510, 557, 604, 651,
        698, 745, 792, 839,
      ],
    ),
    (
      10,
      8,
      8,
      3,
      true,
      0,
      11,
      false,
      [
        587, 620, 653, 686, 719, 752, 785, 818, 267, 300, 333, 366, 399, 432, 465,
        498, 651, 684, 717, 750, 783, 816, 849, 882, 331, 364, 397, 430, 463, 496,
        529, 562, 715, 236, 269, 302, 335, 368, 401, 434, 395, 428, 461, 494, 527,
        560, 593, 626, 267, 300, 333, 366, 399, 432, 465, 498, 811, 844, 525, 558,
        591, 624, 657, 690,
      ],
    ),
    (
      10,
      8,
      8,
      3,
      false,
      15,
      1,
      true,
      [
        903, 120, 903, 120, 903, 120, 903, 120, 120, 903, 120, 903, 120, 903, 120,
        903, 903, 120, 903, 120, 903, 120, 903, 120, 120, 903, 120, 903, 120, 903,
        120, 903, 903, 120, 903, 120, 903, 120, 903, 120, 120, 903, 120, 903, 120,
        903, 120, 903, 903, 120, 903, 120, 903, 120, 903, 120, 120, 903, 120, 903,
        120, 903, 120, 903,
      ],
    ),
    (
      10,
      8,
      8,
      1,
      false,
      7,
      0,
      true,
      [
        424, 599, 424, 599, 424, 599, 424, 599, 599, 424, 599, 424, 599, 424, 599,
        424, 424, 599, 424, 599, 424, 599, 424, 599, 599, 424, 599, 424, 599, 424,
        599, 424, 424, 599, 424, 599, 424, 599, 424, 599, 599, 424, 599, 424, 599,
        424, 599, 424, 424, 599, 424, 599, 424, 599, 424, 599, 599, 424, 599, 424,
        599, 424, 599, 424,
      ],
    ),
    (
      10,
      8,
      8,
      0,
      false,
      0,
      9,
      false,
      [
        445, 492, 539, 586, 633, 688, 639, 686, 413, 460, 507, 554, 601, 648, 727,
        774, 381, 428, 475, 522, 569, 616, 671, 718, 349, 396, 443, 490, 537, 584,
        631, 678, 309, 356, 411, 458, 505, 552, 599, 646, 253, 300, 379, 426, 473,
        520, 567, 614, 373, 420, 339, 394, 441, 488, 535, 582, 645, 692, 283, 362,
        409, 456, 503, 550,
      ],
    ),
    (
      10,
      8,
      8,
      2,
      true,
      13,
      6,
      true,
      [
        652, 506, 671, 525, 690, 544, 709, 563, 289, 454, 308, 473, 327, 492, 346,
        511, 748, 602, 767, 621, 786, 640, 805, 659, 385, 550, 404, 569, 423, 588,
        442, 607, 844, 186, 351, 205, 370, 224, 389, 243, 481, 646, 500, 665, 519,
        684, 538, 703, 428, 282, 447, 301, 466, 320, 485, 339, 577, 742, 596, 761,
        615, 780, 634, 799,
      ],
    ),
    (
      10,
      4,
      4,
      1,
      false,
      3,
      14,
      true,
      [
        841, 182, 841, 182, 182, 841, 182, 841, 841, 182, 841, 182, 182, 841, 182,
        841,
      ],
    ),
    (
      8,
      4,
      4,
      3,
      false,
      5,
      0,
      false,
      [
        222, 189, 60, 107, 190, 157, 28, 75, 158, 205, 172, 43, 126, 173, 220, 187,
      ],
    ),
    (
      8,
      4,
      4,
      0,
      false,
      0,
      9,
      false,
      [
        199, 222, 49, 64, 159, 214, 131, 64, 125, 174, 205, 146, 91, 140, 197, 220,
      ],
    ),
    (
      8,
      4,
      4,
      2,
      true,
      13,
      6,
      true,
      [
        146, 117, 165, 136, 155, 203, 46, 94, 114, 85, 133, 104, 123, 171, 142, 190,
      ],
    ),
    (
      10,
      4,
      4,
      3,
      false,
      5,
      0,
      false,
      [
        222, 269, 316, 363, 702, 749, 796, 843, 158, 205, 252, 299, 638, 685, 732,
        779,
      ],
    ),
    (
      10,
      4,
      4,
      0,
      false,
      0,
      9,
      false,
      [
        445, 492, 539, 586, 413, 460, 507, 554, 381, 428, 475, 522, 349, 396, 443,
        490,
      ],
    ),
    (
      10,
      4,
      4,
      2,
      true,
      13,
      6,
      true,
      [
        652, 506, 671, 525, 289, 454, 308, 473, 748, 602, 767, 621, 385, 550, 404,
        569,
      ],
    ),
  ]
  for c in cases {
    let (bd, w, h, filter, avg, mx, my, extreme, golden) = c
    let max = (1 << bd) - 1
    let n = 32 * 32
    let src : FixedArray[Int32] = FixedArray::makei(n, i => {
      let x = i & 31
      let y = i >> 5
      if extreme {
        if ((x + y) & 1) == 1 {
          max
        } else {
          0
        }
      } else {
        (i * 47 + 23) & max
      }
    })
    let dst : FixedArray[Int32] = FixedArray::makei(n, i => (i * 19 + 101) & max)
    let soff = 6 * 32 + 8
    let doff = 4 * 32 + 8
    if mx == 0 && my == 0 {
      vp9_fpel_copy_v128(dst, doff, 32, src, soff, 32, w, h, avg~)
    } else if filter == 3 {
      vp9_bilinear_v128(dst, doff, 32, src, soff, 32, w, h, mx, my, max, avg~)
    } else {
      // FFmpeg VP9DSPContext filter: 0=smooth, 1=regular, 2=sharp;
      // MoonBit vr_filter_to_table:  0=regular, 1=smooth, 2=sharp.
      let mb_filt = if filter == 0 { 1 } else if filter == 1 { 0 } else { 2 }
      let fxc = vr_coeffs(mb_filt, mx)
      let fyc = vr_coeffs(mb_filt, my)
      if mx != 0 && my != 0 {
        let tmp : FixedArray[Int32] = FixedArray::make(16 * (h + 7), 0)
        vp9_8tap_1d_hv_v128(
          dst,
          doff,
          32,
          src,
          soff,
          32,
          tmp,
          16,
          w,
          h,
          fxc,
          fyc,
          max,
          avg~,
        )
      } else if mx != 0 {
        vp9_8tap_1d_h_v128(dst, doff, 32, src, soff, 32, w, h, fxc, max, avg~)
      } else {
        vp9_8tap_1d_v_v128(dst, doff, 32, src, soff, 32, w, h, fyc, max, avg~)
      }
    }
    let got = Array::makei(w * h, i => dst[(4 + i / w) * 32 + 8 + i % w])
    assert_eq(got, golden)
  }
}
