///|
/// SIMD (`@v128`) kernels for HEVC intra prediction
/// (`libavcodec/hevc/pred_template.c`: `pred_planar`, `pred_dc`,
/// `pred_angular`), against `libavcodec/aarch64/hevcpred_neon.S`.
/// Copyright (c) 2026 Jun Zhao <barryjzhao@tencent.com>
/// Copyright (C) 2012 - 2013 Guillaume Martres
///
/// Covers all block sizes (4, 8, 16, 32), all 35 modes (0..34), luma/chroma
/// boundary smoothing, and 8/10/12-bit sample depths. Bit-exact against
/// `libavcodec/hevc_intra.mbt`. Gated to `native`/`wasm`.

///|
#cfg(any(target="native", target="wasm"))
let hpv_angles : FixedArray[Int32] = [
  32, 26, 21, 17, 13, 9, 5, 2, 0, -2, -5, -9, -13, -17, -21, -26, -32, -26, -21,
  -17, -13, -9, -5, -2, 0, 2, 5, 9, 13, 17, 21, 26, 32,
]

///|
#cfg(any(target="native", target="wasm"))
let hpv_inv_angles : FixedArray[Int32] = [
  -4096, -1638, -910, -630, -482, -390, -315, -256, -315, -390, -482, -630, -910,
  -1638, -4096,
]

///|
#cfg(any(target="native", target="wasm"))
fn hpv_load4(a : Array[Int32], at : Int32) -> V128 {
  @simd.i32x4_const(
    a[at].reinterpret_as_uint(),
    a[at + 1].reinterpret_as_uint(),
    a[at + 2].reinterpret_as_uint(),
    a[at + 3].reinterpret_as_uint(),
  )
}

///|
#cfg(any(target="native", target="wasm"))
fn hpv_store4(dst : Array[Int32], at : Int32, v : V128) -> Unit {
  dst[at] = @simd.i32x4_extract_lane(v, 0).reinterpret_as_int()
  dst[at + 1] = @simd.i32x4_extract_lane(v, 1).reinterpret_as_int()
  dst[at + 2] = @simd.i32x4_extract_lane(v, 2).reinterpret_as_int()
  dst[at + 3] = @simd.i32x4_extract_lane(v, 3).reinterpret_as_int()
}

///|
#cfg(any(target="native", target="wasm"))
fn hpv_clip_v(v : V128, bd : Int32) -> V128 {
  let zero = @simd.i32x4_splat(0U)
  let mx = @simd.i32x4_splat(((1 << bd) - 1).reinterpret_as_uint())
  @simd.i32x4_min_s(@simd.i32x4_max_s(v, zero), mx)
}

///|
#cfg(any(target="native", target="wasm"))
pub fn hevc_pred_planar_v128(
  dst : Array[Int32],
  stride : Int32,
  size : Int32,
  top : Array[Int32],
  left : Array[Int32],
) -> Unit {
  let mut log2 = 0
  while (1 << log2) < size {
    log2 = log2 + 1
  }
  let shift = log2 + 1
  let top_right = top[size + 1]
  let left_bottom = left[size + 1]
  let v_tr = @simd.i32x4_splat(top_right.reinterpret_as_uint())
  let v_0123 = @simd.i32x4_const(0U, 1U, 2U, 3U)
  let v_1234 = @simd.i32x4_const(1U, 2U, 3U, 4U)
  for y in 0..<size {
    let ly = left[y + 1]
    let v_ly = @simd.i32x4_splat(ly.reinterpret_as_uint())
    let v_wy = @simd.i32x4_splat((size - 1 - y).reinterpret_as_uint())
    let base_c = (y + 1) * left_bottom + size
    let v_c = @simd.i32x4_splat(base_c.reinterpret_as_uint())
    let row = y * stride
    let mut x = 0
    while x + 4 <= size {
      let vx_rev = @simd.i32x4_sub(
        @simd.i32x4_splat((size - 1 - x).reinterpret_as_uint()),
        v_0123,
      )
      let vx_fwd = @simd.i32x4_add(
        @simd.i32x4_splat(x.reinterpret_as_uint()),
        v_1234,
      )
      let vt = hpv_load4(top, x + 1)
      let acc = @simd.i32x4_add(
        @simd.i32x4_add(@simd.i32x4_mul(vx_rev, v_ly), @simd.i32x4_mul(vx_fwd, v_tr)),
        @simd.i32x4_add(@simd.i32x4_mul(v_wy, vt), v_c),
      )
      hpv_store4(dst, row + x, @simd.i32x4_shr_s(acc, shift))
      x = x + 4
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
pub fn hevc_pred_dc_v128(
  dst : Array[Int32],
  stride : Int32,
  size : Int32,
  top : Array[Int32],
  left : Array[Int32],
  c_idx : Int32,
) -> Unit {
  let mut log2 = 0
  while (1 << log2) < size {
    log2 = log2 + 1
  }
  let mut acc = @simd.i32x4_splat(0U)
  let mut i = 0
  while i + 4 <= size {
    acc = @simd.i32x4_add(
      acc,
      @simd.i32x4_add(hpv_load4(left, i + 1), hpv_load4(top, i + 1)),
    )
    i = i + 4
  }
  let mut dc = size +
    @simd.i32x4_extract_lane(acc, 0).reinterpret_as_int() +
    @simd.i32x4_extract_lane(acc, 1).reinterpret_as_int() +
    @simd.i32x4_extract_lane(acc, 2).reinterpret_as_int() +
    @simd.i32x4_extract_lane(acc, 3).reinterpret_as_int()
  dc = dc >> (log2 + 1)
  let vdc = @simd.i32x4_splat(dc.reinterpret_as_uint())
  for y in 0..<size {
    let row = y * stride
    let mut x = 0
    while x + 4 <= size {
      hpv_store4(dst, row + x, vdc)
      x = x + 4
    }
  }
  if c_idx == 0 && size < 32 {
    let v3dc2 = @simd.i32x4_splat((3 * dc + 2).reinterpret_as_uint())
    let mut x = 0
    while x + 4 <= size {
      let sm = @simd.i32x4_shr_s(@simd.i32x4_add(hpv_load4(top, x + 1), v3dc2), 2)
      hpv_store4(dst, x, sm)
      x = x + 4
    }
    dst[0] = (left[1] + 2 * dc + top[1] + 2) >> 2
    let mut y = 1
    while y + 4 <= size {
      let sm = @simd.i32x4_shr_s(@simd.i32x4_add(hpv_load4(left, y + 1), v3dc2), 2)
      dst[y * stride] = @simd.i32x4_extract_lane(sm, 0).reinterpret_as_int()
      dst[(y + 1) * stride] = @simd.i32x4_extract_lane(sm, 1).reinterpret_as_int()
      dst[(y + 2) * stride] = @simd.i32x4_extract_lane(sm, 2).reinterpret_as_int()
      dst[(y + 3) * stride] = @simd.i32x4_extract_lane(sm, 3).reinterpret_as_int()
      y = y + 4
    }
    while y < size {
      dst[y * stride] = (left[y + 1] + 3 * dc + 2) >> 2
      y = y + 1
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
pub fn hevc_pred_angular_v128(
  dst : Array[Int32],
  stride : Int32,
  size : Int32,
  top : Array[Int32],
  left : Array[Int32],
  c_idx : Int32,
  mode : Int32,
  bd : Int32,
) -> Unit {
  if mode < 2 || mode > 34 {
    return
  }
  let angle = hpv_angles[mode - 2]
  let last = (size * angle) >> 5
  let off = size
  let refs : Array[Int32] = Array::make(4 * size + 4, 0)
  let vrnd = @simd.i32x4_splat(16U)
  if mode >= 18 {
    for k in 0..<=(2 * size) {
      refs[off + k] = top[k]
    }
    if angle < 0 && last < -1 {
      for x in last..<=-1 {
        let v = (x * hpv_inv_angles[mode - 11] + 128) >> 8
        refs[off + x] = left[v]
      }
    }
    for y in 0..<size {
      let idx = ((y + 1) * angle) >> 5
      let fact = ((y + 1) * angle) & 31
      let row = y * stride
      let rbase = off + idx + 1
      if fact != 0 {
        let vw0 = @simd.i32x4_splat((32 - fact).reinterpret_as_uint())
        let vw1 = @simd.i32x4_splat(fact.reinterpret_as_uint())
        let mut x = 0
        while x + 4 <= size {
          let a = hpv_load4(refs, rbase + x)
          let b = hpv_load4(refs, rbase + x + 1)
          let p = @simd.i32x4_shr_s(
            @simd.i32x4_add(
              @simd.i32x4_add(@simd.i32x4_mul(vw0, a), @simd.i32x4_mul(vw1, b)),
              vrnd,
            ),
            5,
          )
          hpv_store4(dst, row + x, p)
          x = x + 4
        }
      } else {
        let mut x = 0
        while x + 4 <= size {
          hpv_store4(dst, row + x, hpv_load4(refs, rbase + x))
          x = x + 4
        }
      }
    }
    if mode == 26 && c_idx == 0 && size < 32 {
      let vt1 = @simd.i32x4_splat(top[1].reinterpret_as_uint())
      let vl0 = @simd.i32x4_splat(left[0].reinterpret_as_uint())
      let mut y = 0
      while y + 4 <= size {
        let vl = hpv_load4(left, y + 1)
        let f = hpv_clip_v(
          @simd.i32x4_add(vt1, @simd.i32x4_shr_s(@simd.i32x4_sub(vl, vl0), 1)),
          bd,
        )
        dst[y * stride] = @simd.i32x4_extract_lane(f, 0).reinterpret_as_int()
        dst[(y + 1) * stride] = @simd.i32x4_extract_lane(f, 1).reinterpret_as_int()
        dst[(y + 2) * stride] = @simd.i32x4_extract_lane(f, 2).reinterpret_as_int()
        dst[(y + 3) * stride] = @simd.i32x4_extract_lane(f, 3).reinterpret_as_int()
        y = y + 4
      }
    }
  } else {
    for k in 0..<=(2 * size) {
      refs[off + k] = left[k]
    }
    if angle < 0 && last < -1 {
      for x in last..<=-1 {
        let v = (x * hpv_inv_angles[mode - 11] + 128) >> 8
        refs[off + x] = top[v]
      }
    }
    for x in 0..<size {
      let idx = ((x + 1) * angle) >> 5
      let fact = ((x + 1) * angle) & 31
      let rbase = off + idx + 1
      if fact != 0 {
        let vw0 = @simd.i32x4_splat((32 - fact).reinterpret_as_uint())
        let vw1 = @simd.i32x4_splat(fact.reinterpret_as_uint())
        let mut y = 0
        while y + 4 <= size {
          let a = hpv_load4(refs, rbase + y)
          let b = hpv_load4(refs, rbase + y + 1)
          let p = @simd.i32x4_shr_s(
            @simd.i32x4_add(
              @simd.i32x4_add(@simd.i32x4_mul(vw0, a), @simd.i32x4_mul(vw1, b)),
              vrnd,
            ),
            5,
          )
          dst[y * stride + x] = @simd.i32x4_extract_lane(p, 0).reinterpret_as_int()
          dst[(y + 1) * stride + x] = @simd.i32x4_extract_lane(p, 1).reinterpret_as_int()
          dst[(y + 2) * stride + x] = @simd.i32x4_extract_lane(p, 2).reinterpret_as_int()
          dst[(y + 3) * stride + x] = @simd.i32x4_extract_lane(p, 3).reinterpret_as_int()
          y = y + 4
        }
      } else {
        let mut y = 0
        while y + 4 <= size {
          let p = hpv_load4(refs, rbase + y)
          dst[y * stride + x] = @simd.i32x4_extract_lane(p, 0).reinterpret_as_int()
          dst[(y + 1) * stride + x] = @simd.i32x4_extract_lane(p, 1).reinterpret_as_int()
          dst[(y + 2) * stride + x] = @simd.i32x4_extract_lane(p, 2).reinterpret_as_int()
          dst[(y + 3) * stride + x] = @simd.i32x4_extract_lane(p, 3).reinterpret_as_int()
          y = y + 4
        }
      }
    }
    if mode == 10 && c_idx == 0 && size < 32 {
      let vl1 = @simd.i32x4_splat(left[1].reinterpret_as_uint())
      let vt0 = @simd.i32x4_splat(top[0].reinterpret_as_uint())
      let mut x = 0
      while x + 4 <= size {
        let vt = hpv_load4(top, x + 1)
        let f = hpv_clip_v(
          @simd.i32x4_add(vl1, @simd.i32x4_shr_s(@simd.i32x4_sub(vt, vt0), 1)),
          bd,
        )
        hpv_store4(dst, x, f)
        x = x + 4
      }
    }
  }
}
