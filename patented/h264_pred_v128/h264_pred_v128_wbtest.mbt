///|
/// Whitebox tests for the SIMD (`@v128`) H.264 16x16 / 8x8 intra
/// prediction kernels (`h264_pred_v128.mbt`).
///
/// The `pr_*` functions are verbatim transcriptions of the scalar ports
/// (`libavcodec/h264_pred.mbt`: `h264_pred16x16`, `h264_pred8x8`) — the
/// parent package's privates are not visible from a subpackage, so the
/// reference is carried here. Both kernels must agree on every mode, on
/// every top/left availability combination the C accepts, and on the error
/// cases (missing edge → `Err`).

///|
/// `true` when the call succeeded (both kernels return `Result`).
fn pr_ok(r : Result[Unit, String]) -> Bool {
  match r {
    Ok(_) => true
    Err(_) => false
  }
}

///|
fn pr_clip8(x : Int32, bit_depth : Int32) -> Int32 {
  if x < 0 {
    0
  } else if x > (1 << bit_depth) - 1 {
    (1 << bit_depth) - 1
  } else {
    x
  }
}

///|
let pr_dc : Int32 = 0

///|
let pr_hor : Int32 = 1

///|
let pr_vert : Int32 = 2

///|
let pr_plane : Int32 = 3

///|
let pr_left_dc : Int32 = 4

///|
let pr_top_dc : Int32 = 5

///|
let pr_128_dc : Int32 = 6

///|
/// Verbatim `h264_pred16x16`. */
fn pr_pred16x16(
  dst : Array[Int32],
  off : Int32,
  stride : Int32,
  mode : Int32,
  top : Bool,
  left : Bool,
  bit_depth : Int32,
) -> Result[Unit, String] {
  if mode == pr_vert {
    if !top {
      return Err("no top")
    }
    for j = 0; j < 16; j = j + 1 {
      for i = 0; i < 16; i = i + 1 {
        dst[off + j * stride + i] = dst[off - stride + i]
      }
    }
  } else if mode == pr_hor {
    if !left {
      return Err("no left")
    }
    for j = 0; j < 16; j = j + 1 {
      let v = dst[off - 1 + j * stride]
      for i = 0; i < 16; i = i + 1 {
        dst[off + j * stride + i] = v
      }
    }
  } else if mode == pr_dc ||
    mode == pr_left_dc ||
    mode == pr_top_dc ||
    mode == pr_128_dc {
    let mut dc = 1 << (bit_depth - 1)
    if mode == pr_dc {
      let mut sum = 0
      if top {
        for i = 0; i < 16; i = i + 1 {
          sum = sum + dst[off - stride + i]
        }
      }
      if left {
        for i = 0; i < 16; i = i + 1 {
          sum = sum + dst[off - 1 + i * stride]
        }
      }
      dc = if top && left {
        (sum + 16) >> 5
      } else if top || left {
        (sum + 8) >> 4
      } else {
        1 << (bit_depth - 1)
      }
    } else if mode == pr_left_dc {
      if !left {
        return Err("no left")
      }
      let mut sum = 0
      for i = 0; i < 16; i = i + 1 {
        sum = sum + dst[off - 1 + i * stride]
      }
      dc = (sum + 8) >> 4
    } else if mode == pr_top_dc {
      if !top {
        return Err("no top")
      }
      let mut sum = 0
      for i = 0; i < 16; i = i + 1 {
        sum = sum + dst[off - stride + i]
      }
      dc = (sum + 8) >> 4
    }
    for j = 0; j < 16; j = j + 1 {
      for i = 0; i < 16; i = i + 1 {
        dst[off + j * stride + i] = dc
      }
    }
  } else if mode == pr_plane {
    if !top || !left {
      return Err("no edge")
    }
    let mut h = dst[off - stride + 8] - dst[off - stride + 6]
    let mut v = dst[off + 8 * stride - 1] - dst[off + 6 * stride - 1]
    for k = 2; k <= 8; k = k + 1 {
      h = h + k * (dst[off - stride + 7 + k] - dst[off - stride + 7 - k])
      v = v +
        k * (dst[off + (7 + k) * stride - 1] - dst[off + (7 - k) * stride - 1])
    }
    h = (5 * h + 32) >> 6
    v = (5 * v + 32) >> 6
    let mut a = 16 * (dst[off + 15 * stride - 1] + dst[off - stride + 15] + 1) -
      7 * (v + h)
    for j = 0; j < 16; j = j + 1 {
      let mut b = a
      a = a + v
      for i4 = 0; i4 < 4; i4 = i4 + 1 {
        let p = off + j * stride + 4 * i4
        dst[p] = pr_clip8(b >> 5, bit_depth)
        dst[p + 1] = pr_clip8((b + h) >> 5, bit_depth)
        dst[p + 2] = pr_clip8((b + 2 * h) >> 5, bit_depth)
        dst[p + 3] = pr_clip8((b + 3 * h) >> 5, bit_depth)
        b = b + 4 * h
      }
    }
  } else {
    return Err("bad mode")
  }
  Ok(())
}

///|
/// Verbatim `h264_pred8x8`. */
fn pr_pred8x8(
  dst : Array[Int32],
  off : Int32,
  stride : Int32,
  mode : Int32,
  top : Bool,
  left : Bool,
  bit_depth : Int32,
) -> Result[Unit, String] {
  if mode == pr_vert {
    if !top {
      return Err("no top")
    }
    for j = 0; j < 8; j = j + 1 {
      for i = 0; i < 8; i = i + 1 {
        dst[off + j * stride + i] = dst[off - stride + i]
      }
    }
  } else if mode == pr_hor {
    if !left {
      return Err("no left")
    }
    for j = 0; j < 8; j = j + 1 {
      let v = dst[off - 1 + j * stride]
      for i = 0; i < 8; i = i + 1 {
        dst[off + j * stride + i] = v
      }
    }
  } else if mode == pr_dc {
    if !top || !left {
      return Err("no edge")
    }
    let mut dc0 = 0
    let mut dc1 = 0
    let mut dc2 = 0
    for i = 0; i < 4; i = i + 1 {
      dc0 = dc0 + dst[off - 1 + i * stride] + dst[off - stride + i]
      dc1 = dc1 + dst[off - stride + 4 + i]
      dc2 = dc2 + dst[off - 1 + (i + 4) * stride]
    }
    let v0 = (dc0 + 4) >> 3
    let v1 = (dc1 + 2) >> 2
    let v2 = (dc2 + 2) >> 2
    let v3 = (dc1 + dc2 + 4) >> 3
    for j = 0; j < 8; j = j + 1 {
      let lv = if j < 4 { v0 } else { v2 }
      let rv = if j < 4 { v1 } else { v3 }
      for i = 0; i < 4; i = i + 1 {
        dst[off + j * stride + i] = lv
        dst[off + j * stride + 4 + i] = rv
      }
    }
  } else if mode == pr_left_dc {
    if !left {
      return Err("no left")
    }
    let mut dc0 = 0
    let mut dc1 = 0
    for i = 0; i < 4; i = i + 1 {
      dc0 = dc0 + dst[off - 1 + i * stride]
      dc1 = dc1 + dst[off - 1 + (i + 4) * stride]
    }
    let v0 = (dc0 + 2) >> 2
    let v1 = (dc1 + 2) >> 2
    for j = 0; j < 8; j = j + 1 {
      let v = if j < 4 { v0 } else { v1 }
      for i = 0; i < 8; i = i + 1 {
        dst[off + j * stride + i] = v
      }
    }
  } else if mode == pr_top_dc {
    if !top {
      return Err("no top")
    }
    let mut dc0 = 0
    let mut dc1 = 0
    for i = 0; i < 4; i = i + 1 {
      dc0 = dc0 + dst[off - stride + i]
      dc1 = dc1 + dst[off - stride + 4 + i]
    }
    let v0 = (dc0 + 2) >> 2
    let v1 = (dc1 + 2) >> 2
    for j = 0; j < 8; j = j + 1 {
      for i = 0; i < 4; i = i + 1 {
        dst[off + j * stride + i] = v0
        dst[off + j * stride + 4 + i] = v1
      }
    }
  } else if mode == pr_128_dc {
    for j = 0; j < 8; j = j + 1 {
      for i = 0; i < 8; i = i + 1 {
        dst[off + j * stride + i] = 1 << (bit_depth - 1)
      }
    }
  } else if mode == pr_plane {
    if !top || !left {
      return Err("no edge")
    }
    let mut h = dst[off - stride + 4] - dst[off - stride + 2]
    let mut v = dst[off + 4 * stride - 1] - dst[off + 2 * stride - 1]
    for k = 2; k <= 4; k = k + 1 {
      h = h + k * (dst[off - stride + 3 + k] - dst[off - stride + 3 - k])
      v = v +
        k * (dst[off + (3 + k) * stride - 1] - dst[off + (3 - k) * stride - 1])
    }
    h = (17 * h + 16) >> 5
    v = (17 * v + 16) >> 5
    let mut a = 16 * (dst[off + 7 * stride - 1] + dst[off - stride + 7] + 1) -
      3 * (v + h)
    for j = 0; j < 8; j = j + 1 {
      let b = a
      a = a + v
      for i = 0; i < 8; i = i + 1 {
        dst[off + j * stride + i] = pr_clip8((b + i * h) >> 5, bit_depth)
      }
    }
  } else {
    return Err("bad mode")
  }
  Ok(())
}

///|
/// Deterministic plane generator (LCG) with smooth gradients plus noise —
/// plane mode amplifies sample differences, so a spread of inputs matters.
fn pr_gen(seed : UInt32, n : Int32, max : Int32) -> Array[Int32] {
  let a : Array[Int32] = Array::make(n, 0)
  let mut s = seed
  for i = 0; i < n; i = i + 1 {
    s = s * 1103515245U + 12345U
    a[i] = ((s >> 16) & 0xFFFFU).reinterpret_as_int() % (max + 1)
  }
  a
}

///|
fn pr_copy(a : Array[Int32]) -> Array[Int32] {
  let b : Array[Int32] = Array::make(a.length(), 0)
  for i = 0; i < a.length(); i = i + 1 {
    b[i] = a[i]
  }
  b
}

///|
test "h264 pred v128: 16x16 and 8x8 all modes, depths, availability" {
  let stride : Int32 = 32
  let plane_n = stride * 32
  let modes : Array[Int32] = [0, 1, 2, 3, 4, 5, 6]
  for bit_depth in [8, 10, 12] {
    let max = (1 << bit_depth) - 1
    for mode in modes {
      for
        (top, left) in [
          (true, true),
          (true, false),
          (false, true),
          (false, false),
        ] {
        for k = 0; k < 3; k = k + 1 {
          let src = pr_gen(
            0x9E3779B9U +
            mode.reinterpret_as_uint() * 31U +
            k.reinterpret_as_uint(),
            plane_n,
            max,
          )
          // 16x16
          let d1 = pr_copy(src)
          let d2 = pr_copy(src)
          let off = 8 * stride + 8
          let r1 = pr_pred16x16(d1, off, stride, mode, top, left, bit_depth)
          let r2 = h264_pred16x16_v128(
            d2,
            off,
            stride,
            mode,
            top,
            left,
            bit_depth~,
          )
          assert_eq(pr_ok(r2), pr_ok(r1))
          if pr_ok(r1) {
            let mut i = 0
            while i < plane_n {
              assert_eq(d2[i], d1[i])
              i = i + 1
            }
          }
          // 8x8
          let e1 = pr_copy(src)
          let e2 = pr_copy(src)
          let o2 = 8 * stride + 8
          let s1 = pr_pred8x8(e1, o2, stride, mode, top, left, bit_depth)
          let s2 = h264_pred8x8_v128(
            e2,
            o2,
            stride,
            mode,
            top,
            left,
            bit_depth~,
          )
          assert_eq(pr_ok(s2), pr_ok(s1))
          if pr_ok(s1) {
            let mut i = 0
            while i < plane_n {
              assert_eq(e2[i], e1[i])
              i = i + 1
            }
          }
        }
      }
    }
  }
}

///|
test "h264 pred v128: unsupported modes report the same error" {
  let stride : Int32 = 16
  let plane_n = stride * 16
  let src = pr_gen(0x12345678U, plane_n, 255)
  let d = pr_copy(src)
  assert_true(
    !pr_ok(
      h264_pred16x16_v128(
        d,
        8 * stride + 8,
        stride,
        99,
        true,
        true,
        bit_depth=8,
      ),
    ),
  )
  assert_true(
    !pr_ok(
      h264_pred8x8_v128(d, 8 * stride + 8, stride, 99, true, true, bit_depth=8),
    ),
  )
  // and the plane is untouched by the rejected call
  let mut i = 0
  while i < plane_n {
    assert_eq(d[i], src[i])
    i = i + 1
  }
}

///|
test "h264 pred v128: DC sums saturate at high bit depth and extremes" {
  // All-max / all-zero edges: the DC average must land on the port's exact
  // rounding, including the (sum + 16) >> 5 / (sum + 8) >> 4 split.
  let stride : Int32 = 32
  let plane_n = stride * 32
  for bit_depth in [8, 10] {
    let max = (1 << bit_depth) - 1
    for fill in [0, max] {
      let src : Array[Int32] = Array::make(plane_n, fill)
      for mode in [pr_dc, pr_top_dc, pr_left_dc, pr_128_dc] {
        let d1 = pr_copy(src)
        let d2 = pr_copy(src)
        let off = 8 * stride + 8
        let r1 = pr_pred16x16(d1, off, stride, mode, true, true, bit_depth)
        let r2 = h264_pred16x16_v128(
          d2,
          off,
          stride,
          mode,
          true,
          true,
          bit_depth~,
        )
        assert_eq(pr_ok(r2), pr_ok(r1))
        let mut i = 0
        while i < plane_n {
          assert_eq(d2[i], d1[i])
          i = i + 1
        }
      }
    }
  }
}

///|
test "h264 pred v128: plane mode with steep and flat gradients" {
  // Terrain where h is large positive, large negative, or zero, so the
  // ramp's clip and the i*h term are both exercised.
  let stride : Int32 = 32
  let plane_n = stride * 32
  let off = 8 * stride + 8
  let shapes : Array[String] = ["flat", "ramp_up", "ramp_down", "checker"]
  for shape in shapes {
    for bit_depth in [8, 10] {
      let max = (1 << bit_depth) - 1
      let src : Array[Int32] = Array::make(plane_n, max / 2)
      if shape == "ramp_up" {
        for r = 0; r < 32; r = r + 1 {
          for c = 0; c < 32; c = c + 1 {
            src[r * stride + c] = (r * 3 + c * 5) % (max + 1)
          }
        }
      } else if shape == "ramp_down" {
        for r = 0; r < 32; r = r + 1 {
          for c = 0; c < 32; c = c + 1 {
            src[r * stride + c] = max - (r * 3 + c * 5) % (max + 1)
          }
        }
      } else if shape == "checker" {
        for r = 0; r < 32; r = r + 1 {
          for c = 0; c < 32; c = c + 1 {
            src[r * stride + c] = if (r + c) % 2 == 0 { 0 } else { max }
          }
        }
      }
      let d1 = pr_copy(src)
      let d2 = pr_copy(src)
      let r1 = pr_pred16x16(d1, off, stride, pr_plane, true, true, bit_depth)
      let r2 = h264_pred16x16_v128(
        d2,
        off,
        stride,
        pr_plane,
        true,
        true,
        bit_depth~,
      )
      assert_eq(pr_ok(r2), pr_ok(r1))
      let mut i = 0
      while i < plane_n {
        assert_eq(d2[i], d1[i])
        i = i + 1
      }
      let e1 = pr_copy(src)
      let e2 = pr_copy(src)
      let s1 = pr_pred8x8(e1, off, stride, pr_plane, true, true, bit_depth)
      let s2 = h264_pred8x8_v128(
        e2,
        off,
        stride,
        pr_plane,
        true,
        true,
        bit_depth~,
      )
      assert_eq(pr_ok(s2), pr_ok(s1))
      let mut j = 0
      while j < plane_n {
        assert_eq(e2[j], e1[j])
        j = j + 1
      }
    }
  }
}

///|
test "h264 pred v128: writes stay inside the predicted block" {
  // Every mode must leave the top row, the left column and the samples past
  // the block untouched (the scalar port's write footprint).
  let stride : Int32 = 32
  let plane_n = stride * 32
  let src = pr_gen(0xFEEDFACEU, plane_n, 255)
  let off = 8 * stride + 8
  for
    mode in [pr_vert, pr_hor, pr_dc, pr_top_dc, pr_left_dc, pr_128_dc, pr_plane] {
    let d2 = pr_copy(src)
    h264_pred16x16_v128(d2, off, stride, mode, true, true, bit_depth=8)
    |> ignore
    let mut r = 0
    while r < 32 {
      let mut c = 0
      while c < 32 {
        let idx = r * stride + c
        let inside = r >= 8 && r < 24 && c >= 8 && c < 24
        if !inside {
          assert_eq(d2[idx], src[idx])
        }
        c = c + 1
      }
      r = r + 1
    }
  }
}

///|
test "h264 pred v128: pred4x4 all 12 modes, depths, availability, topright" {
  let stride : Int32 = 24
  let plane_n = stride * 24
  let off = 6 * stride + 6
  for bd in [8, 10, 12] {
    let max = (1 << bd) - 1
    let clip = fn(v : Int32) -> Int32 {
      if v < 0 {
        0
      } else if v > max {
        max
      } else {
        v
      }
    }
    for mode in 0..<=11 {
      for
        (top, left, tr) in [
          (true, true, true),
          (true, true, false),
          (true, false, true),
          (false, true, false),
          (false, false, false),
        ] {
        let src = pr_gen(
          0x44440000U +
          mode.reinterpret_as_uint() * 19U +
          bd.reinterpret_as_uint(),
          plane_n,
          max,
        )
        let d1 = pr_copy(src)
        let d2 = pr_copy(src)
        let r2 = h264_pred4x4_v128(
          d2,
          off,
          stride,
          mode,
          top,
          left,
          tr,
          bit_depth=bd,
        )
        // Scalar reference verbatim
        let ok_ref = if mode == 0 {
          if !top {
            false
          } else {
            for j = 0; j < 4; j = j + 1 {
              for i = 0; i < 4; i = i + 1 {
                d1[off + j * stride + i] = d1[off - stride + i]
              }
            }
            true
          }
        } else if mode == 1 {
          if !left {
            false
          } else {
            for j = 0; j < 4; j = j + 1 {
              let v = d1[off - 1 + j * stride]
              for i = 0; i < 4; i = i + 1 {
                d1[off + j * stride + i] = v
              }
            }
            true
          }
        } else if mode == 2 {
          let mut s = 0
          if top {
            for i = 0; i < 4; i = i + 1 {
              s += d1[off - stride + i]
            }
          }
          if left {
            for i = 0; i < 4; i = i + 1 {
              s += d1[off - 1 + i * stride]
            }
          }
          let dc = if top && left {
            (s + 4) >> 3
          } else if top || left {
            (s + 2) >> 2
          } else {
            1 << (bd - 1)
          }
          for j = 0; j < 4; j = j + 1 {
            for i = 0; i < 4; i = i + 1 {
              d1[off + j * stride + i] = dc
            }
          }
          true
        } else if mode == 9 {
          if !left {
            false
          } else {
            let mut s = 0
            for i = 0; i < 4; i = i + 1 {
              s += d1[off - 1 + i * stride]
            }
            let dc = (s + 2) >> 2
            for j = 0; j < 4; j = j + 1 {
              for i = 0; i < 4; i = i + 1 {
                d1[off + j * stride + i] = dc
              }
            }
            true
          }
        } else if mode == 10 {
          if !top {
            false
          } else {
            let mut s = 0
            for i = 0; i < 4; i = i + 1 {
              s += d1[off - stride + i]
            }
            let dc = (s + 2) >> 2
            for j = 0; j < 4; j = j + 1 {
              for i = 0; i < 4; i = i + 1 {
                d1[off + j * stride + i] = dc
              }
            }
            true
          }
        } else if mode == 11 {
          let dc = 1 << (bd - 1)
          for j = 0; j < 4; j = j + 1 {
            for i = 0; i < 4; i = i + 1 {
              d1[off + j * stride + i] = dc
            }
          }
          true
        } else {
          let need_t = mode == 3 ||
            mode == 7 ||
            mode == 4 ||
            mode == 5 ||
            mode == 6
          let need_l = mode == 4 || mode == 5 || mode == 6 || mode == 8
          if (need_t && !top) || (need_l && !left) {
            false
          } else {
            let t = Array::make(8, 0)
            let l = Array::make(4, 0)
            if need_t {
              for i = 0; i < 4; i = i + 1 {
                t[i] = d1[off - stride + i]
              }
              for i = 4; i < 8; i = i + 1 {
                t[i] = if tr { d1[off - stride + i] } else { t[3] }
              }
            }
            if need_l {
              for i = 0; i < 4; i = i + 1 {
                l[i] = d1[off - 1 + i * stride]
              }
            }
            let lt = if mode == 4 || mode == 5 || mode == 6 {
              d1[off - stride - 1]
            } else {
              0
            }
            let o = Array::make(16, 0)
            let put = fn(x : Int32, y : Int32, v : Int32) -> Unit {
              o[y * 4 + x] = clip(v)
            }
            if mode == 3 {
              put(0, 0, (t[0] + t[2] + 2 * t[1] + 2) >> 2)
              put(1, 0, (t[1] + t[3] + 2 * t[2] + 2) >> 2)
              put(0, 1, (t[1] + t[3] + 2 * t[2] + 2) >> 2)
              put(2, 0, (t[2] + t[4] + 2 * t[3] + 2) >> 2)
              put(1, 1, (t[2] + t[4] + 2 * t[3] + 2) >> 2)
              put(0, 2, (t[2] + t[4] + 2 * t[3] + 2) >> 2)
              put(3, 0, (t[3] + t[5] + 2 * t[4] + 2) >> 2)
              put(2, 1, (t[3] + t[5] + 2 * t[4] + 2) >> 2)
              put(1, 2, (t[3] + t[5] + 2 * t[4] + 2) >> 2)
              put(0, 3, (t[3] + t[5] + 2 * t[4] + 2) >> 2)
              put(3, 1, (t[4] + t[6] + 2 * t[5] + 2) >> 2)
              put(2, 2, (t[4] + t[6] + 2 * t[5] + 2) >> 2)
              put(1, 3, (t[4] + t[6] + 2 * t[5] + 2) >> 2)
              put(3, 2, (t[5] + t[7] + 2 * t[6] + 2) >> 2)
              put(2, 3, (t[5] + t[7] + 2 * t[6] + 2) >> 2)
              put(3, 3, (t[6] + 3 * t[7] + 2) >> 2)
            } else if mode == 4 {
              put(0, 3, (l[3] + 2 * l[2] + l[1] + 2) >> 2)
              put(0, 2, (l[2] + 2 * l[1] + l[0] + 2) >> 2)
              put(1, 3, (l[2] + 2 * l[1] + l[0] + 2) >> 2)
              put(0, 1, (l[1] + 2 * l[0] + lt + 2) >> 2)
              put(1, 2, (l[1] + 2 * l[0] + lt + 2) >> 2)
              put(2, 3, (l[1] + 2 * l[0] + lt + 2) >> 2)
              put(0, 0, (l[0] + 2 * lt + t[0] + 2) >> 2)
              put(1, 1, (l[0] + 2 * lt + t[0] + 2) >> 2)
              put(2, 2, (l[0] + 2 * lt + t[0] + 2) >> 2)
              put(3, 3, (l[0] + 2 * lt + t[0] + 2) >> 2)
              put(1, 0, (lt + 2 * t[0] + t[1] + 2) >> 2)
              put(2, 1, (lt + 2 * t[0] + t[1] + 2) >> 2)
              put(3, 2, (lt + 2 * t[0] + t[1] + 2) >> 2)
              put(2, 0, (t[0] + 2 * t[1] + t[2] + 2) >> 2)
              put(3, 1, (t[0] + 2 * t[1] + t[2] + 2) >> 2)
              put(3, 0, (t[1] + 2 * t[2] + t[3] + 2) >> 2)
            } else if mode == 5 {
              put(0, 0, (lt + t[0] + 1) >> 1)
              put(1, 2, (lt + t[0] + 1) >> 1)
              put(1, 0, (t[0] + t[1] + 1) >> 1)
              put(2, 2, (t[0] + t[1] + 1) >> 1)
              put(2, 0, (t[1] + t[2] + 1) >> 1)
              put(3, 2, (t[1] + t[2] + 1) >> 1)
              put(3, 0, (t[2] + t[3] + 1) >> 1)
              put(0, 1, (l[0] + 2 * lt + t[0] + 2) >> 2)
              put(1, 3, (l[0] + 2 * lt + t[0] + 2) >> 2)
              put(1, 1, (lt + 2 * t[0] + t[1] + 2) >> 2)
              put(2, 3, (lt + 2 * t[0] + t[1] + 2) >> 2)
              put(2, 1, (t[0] + 2 * t[1] + t[2] + 2) >> 2)
              put(3, 3, (t[0] + 2 * t[1] + t[2] + 2) >> 2)
              put(3, 1, (t[1] + 2 * t[2] + t[3] + 2) >> 2)
              put(0, 2, (lt + 2 * l[0] + l[1] + 2) >> 2)
              put(0, 3, (l[0] + 2 * l[1] + l[2] + 2) >> 2)
            } else if mode == 6 {
              put(0, 0, (lt + l[0] + 1) >> 1)
              put(2, 1, (lt + l[0] + 1) >> 1)
              put(1, 0, (l[0] + 2 * lt + t[0] + 2) >> 2)
              put(3, 1, (l[0] + 2 * lt + t[0] + 2) >> 2)
              put(2, 0, (lt + 2 * t[0] + t[1] + 2) >> 2)
              put(3, 0, (t[0] + 2 * t[1] + t[2] + 2) >> 2)
              put(0, 1, (l[0] + l[1] + 1) >> 1)
              put(2, 2, (l[0] + l[1] + 1) >> 1)
              put(1, 1, (lt + 2 * l[0] + l[1] + 2) >> 2)
              put(3, 2, (lt + 2 * l[0] + l[1] + 2) >> 2)
              put(0, 2, (l[1] + l[2] + 1) >> 1)
              put(2, 3, (l[1] + l[2] + 1) >> 1)
              put(1, 2, (l[0] + 2 * l[1] + l[2] + 2) >> 2)
              put(3, 3, (l[0] + 2 * l[1] + l[2] + 2) >> 2)
              put(0, 3, (l[2] + l[3] + 1) >> 1)
              put(1, 3, (l[1] + 2 * l[2] + l[3] + 2) >> 2)
            } else if mode == 7 {
              put(0, 0, (t[0] + t[1] + 1) >> 1)
              put(1, 0, (t[1] + t[2] + 1) >> 1)
              put(0, 2, (t[1] + t[2] + 1) >> 1)
              put(2, 0, (t[2] + t[3] + 1) >> 1)
              put(1, 2, (t[2] + t[3] + 1) >> 1)
              put(3, 0, (t[3] + t[4] + 1) >> 1)
              put(2, 2, (t[3] + t[4] + 1) >> 1)
              put(3, 2, (t[4] + t[5] + 1) >> 1)
              put(0, 1, (t[0] + 2 * t[1] + t[2] + 2) >> 2)
              put(1, 1, (t[1] + 2 * t[2] + t[3] + 2) >> 2)
              put(0, 3, (t[1] + 2 * t[2] + t[3] + 2) >> 2)
              put(2, 1, (t[2] + 2 * t[3] + t[4] + 2) >> 2)
              put(1, 3, (t[2] + 2 * t[3] + t[4] + 2) >> 2)
              put(3, 1, (t[3] + 2 * t[4] + t[5] + 2) >> 2)
              put(2, 3, (t[3] + 2 * t[4] + t[5] + 2) >> 2)
              put(3, 3, (t[4] + 2 * t[5] + t[6] + 2) >> 2)
            } else {
              put(0, 0, (l[0] + l[1] + 1) >> 1)
              put(1, 0, (l[0] + 2 * l[1] + l[2] + 2) >> 2)
              put(2, 0, (l[1] + l[2] + 1) >> 1)
              put(0, 1, (l[1] + l[2] + 1) >> 1)
              put(3, 0, (l[1] + 2 * l[2] + l[3] + 2) >> 2)
              put(1, 1, (l[1] + 2 * l[2] + l[3] + 2) >> 2)
              put(0, 2, (l[2] + l[3] + 1) >> 1)
              put(2, 1, (l[2] + l[3] + 1) >> 1)
              put(1, 2, (l[2] + 2 * l[3] + l[3] + 2) >> 2)
              put(3, 1, (l[2] + 2 * l[3] + l[3] + 2) >> 2)
              put(0, 3, l[3])
              put(1, 3, l[3])
              put(2, 2, l[3])
              put(2, 3, l[3])
              put(3, 2, l[3])
              put(3, 3, l[3])
            }
            for j = 0; j < 4; j = j + 1 {
              for i = 0; i < 4; i = i + 1 {
                d1[off + j * stride + i] = o[j * 4 + i]
              }
            }
            true
          }
        }
        assert_eq(pr_ok(r2), ok_ref)
        if ok_ref {
          assert_eq(d2, d1)
        }
      }
    }
  }
}

///|
/// Independent golden vectors from FFmpeg 9.0.3 `libavcodec_ref.a` pure C (`.scratch/p1_golden_gen.c`, `av_force_cpu_flags(0)`): `ff_h264_pred_init` (H.264, 4:2:0)
/// `pred16x16`/`pred8x8`/`pred4x4`/`pred8x8l` at 8 and 10-bit.
fn hp_golden_plane(n : Int32, max : Int32, a : Int32, b : Int32) -> Array[Int32] {
  Array::makei(n, i => (i * a + b) & max)
}

///|
test "h264 pred v128: FFmpeg 9.0.3 golden pred16x16 and pred8x8" {
  let max_of = fn(bd : Int32) -> Int32 { (1 << bd) - 1 }
  // 16x16: (bd, mode, golden)
  let p16 : Array[(Int32, Int32, Array[Int32])] = [
    (8, 0, [133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133,
      133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133,
      133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133,
      133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133,
      133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133,
      133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133,
      133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133,
      133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133,
      133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133,
      133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133,
      133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133,
      133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133,
      133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133,
      133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133,
      133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133,
      133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133,
      133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133, 133,
      133]),
    (8, 1, [54, 54, 54, 54, 54, 54, 54, 54, 54, 54, 54, 54, 54, 54, 54, 54, 46, 46, 46,
      46, 46, 46, 46, 46, 46, 46, 46, 46, 46, 46, 46, 46, 38, 38, 38, 38, 38, 38,
      38, 38, 38, 38, 38, 38, 38, 38, 38, 38, 30, 30, 30, 30, 30, 30, 30, 30, 30,
      30, 30, 30, 30, 30, 30, 30, 22, 22, 22, 22, 22, 22, 22, 22, 22, 22, 22, 22,
      22, 22, 22, 22, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14, 14,
      14, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 254, 254, 254, 254, 254,
      254, 254, 254, 254, 254, 254, 254, 254, 254, 254, 254, 246, 246, 246, 246,
      246, 246, 246, 246, 246, 246, 246, 246, 246, 246, 246, 246, 238, 238, 238,
      238, 238, 238, 238, 238, 238, 238, 238, 238, 238, 238, 238, 238, 230, 230,
      230, 230, 230, 230, 230, 230, 230, 230, 230, 230, 230, 230, 230, 230, 222,
      222, 222, 222, 222, 222, 222, 222, 222, 222, 222, 222, 222, 222, 222, 222,
      214, 214, 214, 214, 214, 214, 214, 214, 214, 214, 214, 214, 214, 214, 214,
      214, 206, 206, 206, 206, 206, 206, 206, 206, 206, 206, 206, 206, 206, 206,
      206, 206, 198, 198, 198, 198, 198, 198, 198, 198, 198, 198, 198, 198, 198,
      198, 198, 198, 190, 190, 190, 190, 190, 190, 190, 190, 190, 190, 190, 190,
      190, 190, 190, 190]),
    (8, 2, [115, 168, 221, 18, 71, 124, 177, 230, 27, 80, 133, 186, 239, 36, 89, 142,
      115, 168, 221, 18, 71, 124, 177, 230, 27, 80, 133, 186, 239, 36, 89, 142,
      115, 168, 221, 18, 71, 124, 177, 230, 27, 80, 133, 186, 239, 36, 89, 142,
      115, 168, 221, 18, 71, 124, 177, 230, 27, 80, 133, 186, 239, 36, 89, 142,
      115, 168, 221, 18, 71, 124, 177, 230, 27, 80, 133, 186, 239, 36, 89, 142,
      115, 168, 221, 18, 71, 124, 177, 230, 27, 80, 133, 186, 239, 36, 89, 142,
      115, 168, 221, 18, 71, 124, 177, 230, 27, 80, 133, 186, 239, 36, 89, 142,
      115, 168, 221, 18, 71, 124, 177, 230, 27, 80, 133, 186, 239, 36, 89, 142,
      115, 168, 221, 18, 71, 124, 177, 230, 27, 80, 133, 186, 239, 36, 89, 142,
      115, 168, 221, 18, 71, 124, 177, 230, 27, 80, 133, 186, 239, 36, 89, 142,
      115, 168, 221, 18, 71, 124, 177, 230, 27, 80, 133, 186, 239, 36, 89, 142,
      115, 168, 221, 18, 71, 124, 177, 230, 27, 80, 133, 186, 239, 36, 89, 142,
      115, 168, 221, 18, 71, 124, 177, 230, 27, 80, 133, 186, 239, 36, 89, 142,
      115, 168, 221, 18, 71, 124, 177, 230, 27, 80, 133, 186, 239, 36, 89, 142,
      115, 168, 221, 18, 71, 124, 177, 230, 27, 80, 133, 186, 239, 36, 89, 142,
      115, 168, 221, 18, 71, 124, 177, 230, 27, 80, 133, 186, 239, 36, 89, 142]),
    (8, 3, [58, 59, 60, 61, 62, 62, 63, 64, 65, 66, 67, 68, 69, 70, 71, 72, 72, 73, 74,
      75, 76, 77, 78, 79, 80, 81, 82, 82, 83, 84, 85, 86, 87, 88, 89, 90, 91, 92,
      92, 93, 94, 95, 96, 97, 98, 99, 100, 101, 102, 102, 103, 104, 105, 106, 107,
      108, 109, 110, 111, 112, 112, 113, 114, 115, 116, 117, 118, 119, 120, 121,
      122, 122, 123, 124, 125, 126, 127, 128, 129, 130, 131, 132, 132, 133, 134,
      135, 136, 137, 138, 139, 140, 141, 141, 142, 143, 144, 145, 146, 147, 148,
      149, 150, 151, 151, 152, 153, 154, 155, 156, 157, 158, 159, 160, 161, 161,
      162, 163, 164, 165, 166, 167, 168, 169, 170, 171, 171, 172, 173, 174, 175,
      176, 177, 178, 179, 180, 181, 181, 182, 183, 184, 185, 186, 187, 188, 189,
      190, 191, 191, 192, 193, 194, 195, 196, 197, 198, 199, 200, 201, 201, 202,
      203, 204, 205, 206, 207, 208, 209, 210, 211, 211, 212, 213, 214, 215, 216,
      217, 218, 219, 220, 221, 221, 222, 223, 224, 225, 226, 227, 228, 229, 230,
      230, 231, 232, 233, 234, 235, 236, 237, 238, 239, 240, 240, 241, 242, 243,
      244, 245, 246, 247, 248, 249, 250, 250, 251, 252, 253, 254, 255, 255, 255,
      255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255,
      255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255,
      255, 255, 255, 255, 255, 255]),
    (8, 4, [138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138,
      138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138,
      138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138,
      138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138,
      138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138,
      138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138,
      138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138,
      138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138,
      138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138,
      138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138,
      138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138,
      138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138,
      138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138,
      138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138,
      138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138,
      138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138,
      138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138, 138,
      138]),
    (8, 5, [129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129,
      129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129,
      129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129,
      129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129,
      129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129,
      129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129,
      129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129,
      129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129,
      129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129,
      129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129,
      129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129,
      129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129,
      129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129,
      129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129,
      129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129,
      129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129,
      129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129, 129,
      129]),
    (8, 6, [128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128,
      128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128,
      128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128,
      128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128,
      128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128,
      128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128,
      128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128,
      128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128,
      128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128,
      128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128,
      128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128,
      128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128,
      128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128,
      128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128,
      128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128,
      128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128,
      128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128,
      128]),
    (10, 0, [541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541,
      541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541,
      541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541,
      541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541,
      541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541,
      541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541,
      541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541,
      541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541,
      541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541,
      541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541,
      541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541,
      541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541,
      541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541,
      541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541,
      541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541,
      541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541,
      541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541, 541,
      541]),
    (10, 1, [566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566,
      566, 814, 814, 814, 814, 814, 814, 814, 814, 814, 814, 814, 814, 814, 814,
      814, 814, 38, 38, 38, 38, 38, 38, 38, 38, 38, 38, 38, 38, 38, 38, 38, 38,
      286, 286, 286, 286, 286, 286, 286, 286, 286, 286, 286, 286, 286, 286, 286,
      286, 534, 534, 534, 534, 534, 534, 534, 534, 534, 534, 534, 534, 534, 534,
      534, 534, 782, 782, 782, 782, 782, 782, 782, 782, 782, 782, 782, 782, 782,
      782, 782, 782, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 254, 254, 254,
      254, 254, 254, 254, 254, 254, 254, 254, 254, 254, 254, 254, 254, 502, 502,
      502, 502, 502, 502, 502, 502, 502, 502, 502, 502, 502, 502, 502, 502, 750,
      750, 750, 750, 750, 750, 750, 750, 750, 750, 750, 750, 750, 750, 750, 750,
      998, 998, 998, 998, 998, 998, 998, 998, 998, 998, 998, 998, 998, 998, 998,
      998, 222, 222, 222, 222, 222, 222, 222, 222, 222, 222, 222, 222, 222, 222,
      222, 222, 470, 470, 470, 470, 470, 470, 470, 470, 470, 470, 470, 470, 470,
      470, 470, 470, 718, 718, 718, 718, 718, 718, 718, 718, 718, 718, 718, 718,
      718, 718, 718, 718, 966, 966, 966, 966, 966, 966, 966, 966, 966, 966, 966,
      966, 966, 966, 966, 966, 190, 190, 190, 190, 190, 190, 190, 190, 190, 190,
      190, 190, 190, 190, 190, 190]),
    (10, 2, [371, 424, 477, 530, 583, 636, 689, 742, 795, 848, 901, 954, 1007, 36, 89,
      142, 371, 424, 477, 530, 583, 636, 689, 742, 795, 848, 901, 954, 1007, 36,
      89, 142, 371, 424, 477, 530, 583, 636, 689, 742, 795, 848, 901, 954, 1007,
      36, 89, 142, 371, 424, 477, 530, 583, 636, 689, 742, 795, 848, 901, 954,
      1007, 36, 89, 142, 371, 424, 477, 530, 583, 636, 689, 742, 795, 848, 901,
      954, 1007, 36, 89, 142, 371, 424, 477, 530, 583, 636, 689, 742, 795, 848,
      901, 954, 1007, 36, 89, 142, 371, 424, 477, 530, 583, 636, 689, 742, 795,
      848, 901, 954, 1007, 36, 89, 142, 371, 424, 477, 530, 583, 636, 689, 742,
      795, 848, 901, 954, 1007, 36, 89, 142, 371, 424, 477, 530, 583, 636, 689,
      742, 795, 848, 901, 954, 1007, 36, 89, 142, 371, 424, 477, 530, 583, 636,
      689, 742, 795, 848, 901, 954, 1007, 36, 89, 142, 371, 424, 477, 530, 583,
      636, 689, 742, 795, 848, 901, 954, 1007, 36, 89, 142, 371, 424, 477, 530,
      583, 636, 689, 742, 795, 848, 901, 954, 1007, 36, 89, 142, 371, 424, 477,
      530, 583, 636, 689, 742, 795, 848, 901, 954, 1007, 36, 89, 142, 371, 424,
      477, 530, 583, 636, 689, 742, 795, 848, 901, 954, 1007, 36, 89, 142, 371,
      424, 477, 530, 583, 636, 689, 742, 795, 848, 901, 954, 1007, 36, 89, 142,
      371, 424, 477, 530, 583, 636, 689, 742, 795, 848, 901, 954, 1007, 36, 89,
      142]),
    (10, 3, [80, 80, 80, 81, 81, 81, 82, 82, 82, 82, 83, 83, 83, 83, 84, 84, 92, 92, 92,
      93, 93, 93, 94, 94, 94, 94, 95, 95, 95, 96, 96, 96, 104, 104, 104, 105, 105,
      105, 106, 106, 106, 106, 107, 107, 107, 108, 108, 108, 116, 116, 116, 117,
      117, 117, 118, 118, 118, 118, 119, 119, 119, 120, 120, 120, 128, 128, 129,
      129, 129, 129, 130, 130, 130, 130, 131, 131, 131, 132, 132, 132, 140, 140,
      141, 141, 141, 141, 142, 142, 142, 143, 143, 143, 143, 144, 144, 144, 152,
      152, 153, 153, 153, 153, 154, 154, 154, 155, 155, 155, 155, 156, 156, 156,
      164, 164, 165, 165, 165, 165, 166, 166, 166, 167, 167, 167, 167, 168, 168,
      168, 176, 176, 177, 177, 177, 177, 178, 178, 178, 179, 179, 179, 179, 180,
      180, 180, 188, 188, 189, 189, 189, 190, 190, 190, 190, 191, 191, 191, 191,
      192, 192, 192, 200, 200, 201, 201, 201, 202, 202, 202, 202, 203, 203, 203,
      204, 204, 204, 204, 212, 212, 213, 213, 213, 214, 214, 214, 214, 215, 215,
      215, 216, 216, 216, 216, 224, 224, 225, 225, 225, 226, 226, 226, 226, 227,
      227, 227, 228, 228, 228, 228, 236, 237, 237, 237, 237, 238, 238, 238, 238,
      239, 239, 239, 240, 240, 240, 240, 248, 249, 249, 249, 249, 250, 250, 250,
      251, 251, 251, 251, 252, 252, 252, 252, 260, 261, 261, 261, 261, 262, 262,
      262, 263, 263, 263, 263, 264, 264, 264, 265]),
    (10, 4, [506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506,
      506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506,
      506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506,
      506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506,
      506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506,
      506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506,
      506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506,
      506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506,
      506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506,
      506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506,
      506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506,
      506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506,
      506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506,
      506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506,
      506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506,
      506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506,
      506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506, 506,
      506]),
    (10, 5, [577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577,
      577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577,
      577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577,
      577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577,
      577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577,
      577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577,
      577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577,
      577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577,
      577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577,
      577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577,
      577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577,
      577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577,
      577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577,
      577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577,
      577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577,
      577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577,
      577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577, 577,
      577]),
    (10, 6, [512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512,
      512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512,
      512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512,
      512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512,
      512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512,
      512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512,
      512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512,
      512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512,
      512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512,
      512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512,
      512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512,
      512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512,
      512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512,
      512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512,
      512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512,
      512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512,
      512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512,
      512]),
  ]
  for c in p16 {
    let (bd, mode, golden) = c
    let stride = 24
    let dst = hp_golden_plane(stride * 24, max_of(bd), 53, 17)
    assert_eq(
      h264_pred16x16_v128(dst, 2 * stride + 2, stride, mode, true, true, bit_depth=bd),
      Ok(()),
    )
    let got = Array::makei(256, i => dst[(2 + i / 16) * stride + 2 + i % 16])
    assert_eq(got, golden)
  }
  // 8x8: (bd, mode, golden)
  let p8 : Array[(Int32, Int32, Array[Int32])] = [
    (8, 0, [105, 105, 105, 105, 141, 141, 141, 141, 105, 105, 105, 105, 141, 141, 141,
      141, 105, 105, 105, 105, 141, 141, 141, 141, 105, 105, 105, 105, 141, 141,
      141, 141, 106, 106, 106, 106, 123, 123, 123, 123, 106, 106, 106, 106, 123,
      123, 123, 123, 106, 106, 106, 106, 123, 123, 123, 123, 106, 106, 106, 106,
      123, 123, 123, 123]),
    (8, 1, [82, 82, 82, 82, 82, 82, 82, 82, 226, 226, 226, 226, 226, 226, 226, 226, 114,
      114, 114, 114, 114, 114, 114, 114, 2, 2, 2, 2, 2, 2, 2, 2, 146, 146, 146,
      146, 146, 146, 146, 146, 34, 34, 34, 34, 34, 34, 34, 34, 178, 178, 178, 178,
      178, 178, 178, 178, 66, 66, 66, 66, 66, 66, 66, 66]),
    (8, 2, [235, 20, 61, 102, 143, 184, 225, 10, 235, 20, 61, 102, 143, 184, 225, 10,
      235, 20, 61, 102, 143, 184, 225, 10, 235, 20, 61, 102, 143, 184, 225, 10,
      235, 20, 61, 102, 143, 184, 225, 10, 235, 20, 61, 102, 143, 184, 225, 10,
      235, 20, 61, 102, 143, 184, 225, 10, 235, 20, 61, 102, 143, 184, 225, 10]),
    (8, 3, [84, 79, 73, 67, 61, 55, 49, 43, 75, 69, 63, 57, 51, 45, 39, 34, 65, 59, 53,
      48, 42, 36, 30, 24, 56, 50, 44, 38, 32, 26, 20, 14, 46, 40, 34, 28, 23, 17,
      11, 5, 37, 31, 25, 19, 13, 7, 1, 0, 27, 21, 15, 9, 3, 0, 0, 0, 17, 12, 6, 0,
      0, 0, 0, 0]),
    (8, 4, [106, 106, 106, 106, 106, 106, 106, 106, 106, 106, 106, 106, 106, 106, 106,
      106, 106, 106, 106, 106, 106, 106, 106, 106, 106, 106, 106, 106, 106, 106,
      106, 106, 106, 106, 106, 106, 106, 106, 106, 106, 106, 106, 106, 106, 106,
      106, 106, 106, 106, 106, 106, 106, 106, 106, 106, 106, 106, 106, 106, 106,
      106, 106, 106, 106]),
    (8, 5, [105, 105, 105, 105, 141, 141, 141, 141, 105, 105, 105, 105, 141, 141, 141,
      141, 105, 105, 105, 105, 141, 141, 141, 141, 105, 105, 105, 105, 141, 141,
      141, 141, 105, 105, 105, 105, 141, 141, 141, 141, 105, 105, 105, 105, 141,
      141, 141, 141, 105, 105, 105, 105, 141, 141, 141, 141, 105, 105, 105, 105,
      141, 141, 141, 141]),
    (8, 6, [128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128,
      128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128,
      128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128,
      128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128,
      128, 128, 128, 128]),
    (10, 0, [681, 681, 681, 681, 717, 717, 717, 717, 681, 681, 681, 681, 717, 717, 717,
      717, 681, 681, 681, 681, 717, 717, 717, 717, 681, 681, 681, 681, 717, 717,
      717, 717, 618, 618, 618, 618, 667, 667, 667, 667, 618, 618, 618, 618, 667,
      667, 667, 667, 618, 618, 618, 618, 667, 667, 667, 667, 618, 618, 618, 618,
      667, 667, 667, 667]),
    (10, 1, [338, 338, 338, 338, 338, 338, 338, 338, 994, 994, 994, 994, 994, 994, 994,
      994, 626, 626, 626, 626, 626, 626, 626, 626, 258, 258, 258, 258, 258, 258,
      258, 258, 914, 914, 914, 914, 914, 914, 914, 914, 546, 546, 546, 546, 546,
      546, 546, 546, 178, 178, 178, 178, 178, 178, 178, 178, 834, 834, 834, 834,
      834, 834, 834, 834]),
    (10, 2, [747, 788, 829, 870, 911, 952, 993, 10, 747, 788, 829, 870, 911, 952, 993, 10,
      747, 788, 829, 870, 911, 952, 993, 10, 747, 788, 829, 870, 911, 952, 993, 10,
      747, 788, 829, 870, 911, 952, 993, 10, 747, 788, 829, 870, 911, 952, 993, 10,
      747, 788, 829, 870, 911, 952, 993, 10, 747, 788, 829, 870, 911, 952, 993, 10]),
    (10, 3, [532, 505, 478, 451, 424, 396, 369, 342, 523, 495, 468, 441, 414, 387, 360,
      333, 513, 486, 459, 432, 404, 377, 350, 323, 503, 476, 449, 422, 395, 368,
      341, 313, 494, 467, 440, 412, 385, 358, 331, 304, 484, 457, 430, 403, 376,
      349, 321, 294, 475, 448, 420, 393, 366, 339, 312, 285, 465, 438, 411, 384,
      357, 329, 302, 275]),
    (10, 4, [554, 554, 554, 554, 554, 554, 554, 554, 554, 554, 554, 554, 554, 554, 554,
      554, 554, 554, 554, 554, 554, 554, 554, 554, 554, 554, 554, 554, 554, 554,
      554, 554, 618, 618, 618, 618, 618, 618, 618, 618, 618, 618, 618, 618, 618,
      618, 618, 618, 618, 618, 618, 618, 618, 618, 618, 618, 618, 618, 618, 618,
      618, 618, 618, 618]),
    (10, 5, [809, 809, 809, 809, 717, 717, 717, 717, 809, 809, 809, 809, 717, 717, 717,
      717, 809, 809, 809, 809, 717, 717, 717, 717, 809, 809, 809, 809, 717, 717,
      717, 717, 809, 809, 809, 809, 717, 717, 717, 717, 809, 809, 809, 809, 717,
      717, 717, 717, 809, 809, 809, 809, 717, 717, 717, 717, 809, 809, 809, 809,
      717, 717, 717, 717]),
    (10, 6, [512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512,
      512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512,
      512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512,
      512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512,
      512, 512, 512, 512]),
  ]
  for c in p8 {
    let (bd, mode, golden) = c
    let stride = 16
    let dst = hp_golden_plane(stride * 16, max_of(bd), 41, 9)
    assert_eq(
      h264_pred8x8_v128(dst, 2 * stride + 2, stride, mode, true, true, bit_depth=bd),
      Ok(()),
    )
    let got = Array::makei(64, i => dst[(2 + i / 8) * stride + 2 + i % 8])
    assert_eq(got, golden)
  }
}

///|
test "h264 pred v128: FFmpeg 9.0.3 golden pred4x4 and pred8x8l" {
  let max_of = fn(bd : Int32) -> Int32 { (1 << bd) - 1 }
  // 4x4: (bd, mode, golden)
  let p4 : Array[(Int32, Int32, Array[Int32])] = [
    (8, 0, [1, 72, 143, 214, 1, 72, 143, 214, 1, 72, 143, 214, 1, 72, 143, 214]),
    (8, 1, [42, 42, 42, 42, 154, 154, 154, 154, 10, 10, 10, 10, 122, 122, 122, 122]),
    (8, 2, [95, 95, 95, 95, 95, 95, 95, 95, 95, 95, 95, 95, 95, 95, 95, 95]),
    (8, 3, [72, 143, 150, 93, 143, 150, 93, 100, 150, 93, 100, 171, 93, 100, 171, 224]),
    (8, 4, [104, 65, 72, 143, 106, 104, 65, 72, 90, 106, 104, 65, 74, 90, 106, 104]),
    (8, 5, [94, 37, 108, 179, 104, 65, 72, 143, 106, 94, 37, 108, 90, 104, 65, 72]),
    (8, 6, [114, 104, 65, 72, 98, 106, 114, 104, 82, 90, 98, 106, 66, 74, 82, 90]),
    (8, 7, [37, 108, 179, 122, 72, 143, 150, 93, 108, 179, 122, 65, 143, 150, 93, 100]),
    (8, 8, [98, 90, 82, 74, 82, 74, 66, 94, 66, 94, 122, 122, 122, 122, 122, 122]),
    (8, 9, [82, 82, 82, 82, 82, 82, 82, 82, 82, 82, 82, 82, 82, 82, 82, 82]),
    (8, 10, [108, 108, 108, 108, 108, 108, 108, 108, 108, 108, 108, 108, 108, 108, 108,
      108]),
    (8, 11, [128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128,
      128]),
    (10, 0, [257, 328, 399, 470, 257, 328, 399, 470, 257, 328, 399, 470, 257, 328, 399,
      470]),
    (10, 1, [298, 298, 298, 298, 410, 410, 410, 410, 522, 522, 522, 522, 634, 634, 634,
      634]),
    (10, 2, [415, 415, 415, 415, 415, 415, 415, 415, 415, 415, 415, 415, 415, 415, 415,
      415]),
    (10, 3, [328, 399, 470, 541, 399, 470, 541, 612, 470, 541, 612, 683, 541, 612, 683,
      736]),
    (10, 4, [232, 257, 328, 399, 298, 232, 257, 328, 410, 298, 232, 257, 522, 410, 298,
      232]),
    (10, 5, [222, 293, 364, 435, 232, 257, 328, 399, 298, 222, 293, 364, 410, 232, 257,
      328]),
    (10, 6, [242, 232, 257, 328, 354, 298, 242, 232, 466, 410, 354, 298, 578, 522, 466,
      410]),
    (10, 7, [293, 364, 435, 506, 328, 399, 470, 541, 364, 435, 506, 577, 399, 470, 541,
      612]),
    (10, 8, [354, 410, 466, 522, 466, 522, 578, 606, 578, 606, 634, 634, 634, 634, 634,
      634]),
    (10, 9, [466, 466, 466, 466, 466, 466, 466, 466, 466, 466, 466, 466, 466, 466, 466,
      466]),
    (10, 10, [364, 364, 364, 364, 364, 364, 364, 364, 364, 364, 364, 364, 364, 364, 364,
      364]),
    (10, 11, [512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512,
      512]),
  ]
  for c in p4 {
    let (bd, mode, golden) = c
    let stride = 16
    let dst = hp_golden_plane(stride * 16, max_of(bd), 71, 3)
    assert_eq(
      h264_pred4x4_v128(
        dst,
        2 * stride + 2,
        stride,
        mode,
        true,
        true,
        true,
        bit_depth=bd,
      ),
      Ok(()),
    )
    let got = Array::makei(16, i => dst[(2 + i / 4) * stride + 2 + i % 4])
    assert_eq(got, golden)
  }
  // 8x8l: (bd, topleft, topright, mode, golden)
  let p8l : Array[(Int32, Bool, Bool, Int32, Array[Int32])] = [
    (8, true, true, 0, [69, 130, 191, 188, 121, 118, 179, 176, 69, 130, 191, 188, 121, 118, 179, 176,
      69, 130, 191, 188, 121, 118, 179, 176, 69, 130, 191, 188, 121, 118, 179, 176,
      69, 130, 191, 188, 121, 118, 179, 176, 69, 130, 191, 188, 121, 118, 179, 176,
      69, 130, 191, 188, 121, 118, 179, 176, 69, 130, 191, 188, 121, 118, 179, 176]),
    (8, true, true, 1, [128, 128, 128, 128, 128, 128, 128, 128, 120, 120, 120, 120, 120, 120, 120,
      120, 112, 112, 112, 112, 112, 112, 112, 112, 168, 168, 168, 168, 168, 168,
      168, 168, 160, 160, 160, 160, 160, 160, 160, 160, 88, 88, 88, 88, 88, 88, 88,
      88, 80, 80, 80, 80, 80, 80, 80, 80, 154, 154, 154, 154, 154, 154, 154, 154]),
    (8, true, true, 2, [136, 136, 136, 136, 136, 136, 136, 136, 136, 136, 136, 136, 136, 136, 136,
      136, 136, 136, 136, 136, 136, 136, 136, 136, 136, 136, 136, 136, 136, 136,
      136, 136, 136, 136, 136, 136, 136, 136, 136, 136, 136, 136, 136, 136, 136,
      136, 136, 136, 136, 136, 136, 136, 136, 136, 136, 136, 136, 136, 136, 136,
      136, 136, 136, 136]),
    (8, true, true, 3, [130, 175, 172, 137, 134, 163, 160, 125, 175, 172, 137, 134, 163, 160, 125,
      122, 172, 137, 134, 163, 160, 125, 122, 151, 137, 134, 163, 160, 125, 122,
      151, 148, 134, 163, 160, 125, 122, 151, 148, 113, 163, 160, 125, 122, 151,
      148, 113, 110, 160, 125, 122, 151, 148, 113, 110, 151, 125, 122, 151, 148,
      113, 110, 151, 190]),
    (8, true, true, 4, [84, 84, 130, 175, 172, 137, 134, 163, 111, 84, 84, 130, 175, 172, 137, 134,
      120, 111, 84, 84, 130, 175, 172, 137, 128, 120, 111, 84, 84, 130, 175, 172,
      152, 128, 120, 111, 84, 84, 130, 175, 144, 152, 128, 120, 111, 84, 84, 130,
      104, 144, 152, 128, 120, 111, 84, 84, 101, 104, 144, 152, 128, 120, 111, 84]),
    (8, true, true, 5, [69, 100, 161, 190, 155, 120, 149, 178, 84, 84, 130, 175, 172, 137, 134, 163,
      111, 69, 100, 161, 190, 155, 120, 149, 120, 84, 84, 130, 175, 172, 137, 134,
      128, 111, 69, 100, 161, 190, 155, 120, 152, 120, 84, 84, 130, 175, 172, 137,
      144, 128, 111, 69, 100, 161, 190, 155, 104, 152, 120, 84, 84, 130, 175, 172]),
    (8, true, true, 6, [99, 84, 84, 130, 175, 172, 137, 134, 124, 111, 99, 84, 84, 130, 175, 172,
      116, 120, 124, 111, 99, 84, 84, 130, 140, 128, 116, 120, 124, 111, 99, 84,
      164, 152, 140, 128, 116, 120, 124, 111, 124, 144, 164, 152, 140, 128, 116,
      120, 84, 104, 124, 144, 164, 152, 140, 128, 117, 101, 84, 104, 124, 144, 164,
      152]),
    (8, true, true, 7, [100, 161, 190, 155, 120, 149, 178, 143, 130, 175, 172, 137, 134, 163, 160,
      125, 161, 190, 155, 120, 149, 178, 143, 108, 175, 172, 137, 134, 163, 160,
      125, 122, 190, 155, 120, 149, 178, 143, 108, 137, 172, 137, 134, 163, 160,
      125, 122, 151, 155, 120, 149, 178, 143, 108, 137, 166, 137, 134, 163, 160,
      125, 122, 151, 148]),
    (8, true, true, 8, [124, 120, 116, 128, 140, 152, 164, 144, 116, 128, 140, 152, 164, 144, 124,
      104, 140, 152, 164, 144, 124, 104, 84, 101, 164, 144, 124, 104, 84, 101, 117,
      136, 124, 104, 84, 101, 117, 136, 154, 154, 84, 101, 117, 136, 154, 154, 154,
      154, 117, 136, 154, 154, 154, 154, 154, 154, 154, 154, 154, 154, 154, 154,
      154, 154]),
    (8, true, true, 9, [126, 126, 126, 126, 126, 126, 126, 126, 126, 126, 126, 126, 126, 126, 126,
      126, 126, 126, 126, 126, 126, 126, 126, 126, 126, 126, 126, 126, 126, 126,
      126, 126, 126, 126, 126, 126, 126, 126, 126, 126, 126, 126, 126, 126, 126,
      126, 126, 126, 126, 126, 126, 126, 126, 126, 126, 126, 126, 126, 126, 126,
      126, 126, 126, 126]),
    (8, true, true, 10, [147, 147, 147, 147, 147, 147, 147, 147, 147, 147, 147, 147, 147, 147, 147,
      147, 147, 147, 147, 147, 147, 147, 147, 147, 147, 147, 147, 147, 147, 147,
      147, 147, 147, 147, 147, 147, 147, 147, 147, 147, 147, 147, 147, 147, 147,
      147, 147, 147, 147, 147, 147, 147, 147, 147, 147, 147, 147, 147, 147, 147,
      147, 147, 147, 147]),
    (8, true, true, 11, [128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128,
      128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128,
      128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128,
      128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128,
      128, 128, 128, 128]),
    (8, false, true, 0, [84, 130, 191, 188, 121, 118, 179, 176, 84, 130, 191, 188, 121, 118, 179, 176,
      84, 130, 191, 188, 121, 118, 179, 176, 84, 130, 191, 188, 121, 118, 179, 176,
      84, 130, 191, 188, 121, 118, 179, 176, 84, 130, 191, 188, 121, 118, 179, 176,
      84, 130, 191, 188, 121, 118, 179, 176, 84, 130, 191, 188, 121, 118, 179, 176]),
    (8, false, true, 1, [174, 174, 174, 174, 174, 174, 174, 174, 120, 120, 120, 120, 120, 120, 120,
      120, 112, 112, 112, 112, 112, 112, 112, 112, 168, 168, 168, 168, 168, 168,
      168, 168, 160, 160, 160, 160, 160, 160, 160, 160, 88, 88, 88, 88, 88, 88, 88,
      88, 80, 80, 80, 80, 80, 80, 80, 80, 154, 154, 154, 154, 154, 154, 154, 154]),
    (8, false, true, 2, [140, 140, 140, 140, 140, 140, 140, 140, 140, 140, 140, 140, 140, 140, 140,
      140, 140, 140, 140, 140, 140, 140, 140, 140, 140, 140, 140, 140, 140, 140,
      140, 140, 140, 140, 140, 140, 140, 140, 140, 140, 140, 140, 140, 140, 140,
      140, 140, 140, 140, 140, 140, 140, 140, 140, 140, 140, 140, 140, 140, 140,
      140, 140, 140, 140]),
    (8, false, true, 3, [134, 175, 172, 137, 134, 163, 160, 125, 175, 172, 137, 134, 163, 160, 125,
      122, 172, 137, 134, 163, 160, 125, 122, 151, 137, 134, 163, 160, 125, 122,
      151, 148, 134, 163, 160, 125, 122, 151, 148, 113, 163, 160, 125, 122, 151,
      148, 113, 110, 160, 125, 122, 151, 148, 113, 110, 151, 125, 122, 151, 148,
      113, 110, 151, 190]),
    (8, false, true, 7, [107, 161, 190, 155, 120, 149, 178, 143, 134, 175, 172, 137, 134, 163, 160,
      125, 161, 190, 155, 120, 149, 178, 143, 108, 175, 172, 137, 134, 163, 160,
      125, 122, 190, 155, 120, 149, 178, 143, 108, 137, 172, 137, 134, 163, 160,
      125, 122, 151, 155, 120, 149, 178, 143, 108, 137, 166, 137, 134, 163, 160,
      125, 122, 151, 148]),
    (8, false, true, 8, [147, 132, 116, 128, 140, 152, 164, 144, 116, 128, 140, 152, 164, 144, 124,
      104, 140, 152, 164, 144, 124, 104, 84, 101, 164, 144, 124, 104, 84, 101, 117,
      136, 124, 104, 84, 101, 117, 136, 154, 154, 84, 101, 117, 136, 154, 154, 154,
      154, 117, 136, 154, 154, 154, 154, 154, 154, 154, 154, 154, 154, 154, 154,
      154, 154]),
    (8, false, true, 9, [132, 132, 132, 132, 132, 132, 132, 132, 132, 132, 132, 132, 132, 132, 132,
      132, 132, 132, 132, 132, 132, 132, 132, 132, 132, 132, 132, 132, 132, 132,
      132, 132, 132, 132, 132, 132, 132, 132, 132, 132, 132, 132, 132, 132, 132,
      132, 132, 132, 132, 132, 132, 132, 132, 132, 132, 132, 132, 132, 132, 132,
      132, 132, 132, 132]),
    (8, false, true, 10, [148, 148, 148, 148, 148, 148, 148, 148, 148, 148, 148, 148, 148, 148, 148,
      148, 148, 148, 148, 148, 148, 148, 148, 148, 148, 148, 148, 148, 148, 148,
      148, 148, 148, 148, 148, 148, 148, 148, 148, 148, 148, 148, 148, 148, 148,
      148, 148, 148, 148, 148, 148, 148, 148, 148, 148, 148, 148, 148, 148, 148,
      148, 148, 148, 148]),
    (8, false, true, 11, [128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128,
      128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128,
      128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128,
      128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128,
      128, 128, 128, 128]),
    (8, true, false, 0, [69, 130, 191, 188, 121, 118, 179, 225, 69, 130, 191, 188, 121, 118, 179, 225,
      69, 130, 191, 188, 121, 118, 179, 225, 69, 130, 191, 188, 121, 118, 179, 225,
      69, 130, 191, 188, 121, 118, 179, 225, 69, 130, 191, 188, 121, 118, 179, 225,
      69, 130, 191, 188, 121, 118, 179, 225, 69, 130, 191, 188, 121, 118, 179, 225]),
    (8, true, false, 1, [128, 128, 128, 128, 128, 128, 128, 128, 120, 120, 120, 120, 120, 120, 120,
      120, 112, 112, 112, 112, 112, 112, 112, 112, 168, 168, 168, 168, 168, 168,
      168, 168, 160, 160, 160, 160, 160, 160, 160, 160, 88, 88, 88, 88, 88, 88, 88,
      88, 80, 80, 80, 80, 80, 80, 80, 80, 154, 154, 154, 154, 154, 154, 154, 154]),
    (8, true, false, 2, [139, 139, 139, 139, 139, 139, 139, 139, 139, 139, 139, 139, 139, 139, 139,
      139, 139, 139, 139, 139, 139, 139, 139, 139, 139, 139, 139, 139, 139, 139,
      139, 139, 139, 139, 139, 139, 139, 139, 139, 139, 139, 139, 139, 139, 139,
      139, 139, 139, 139, 139, 139, 139, 139, 139, 139, 139, 139, 139, 139, 139,
      139, 139, 139, 139]),
    (8, true, false, 3, [130, 175, 172, 137, 134, 175, 217, 236, 175, 172, 137, 134, 175, 217, 236,
      240, 172, 137, 134, 175, 217, 236, 240, 240, 137, 134, 175, 217, 236, 240,
      240, 240, 134, 175, 217, 236, 240, 240, 240, 240, 175, 217, 236, 240, 240,
      240, 240, 240, 217, 236, 240, 240, 240, 240, 240, 240, 236, 240, 240, 240,
      240, 240, 240, 240]),
    (8, true, false, 4, [84, 84, 130, 175, 172, 137, 134, 175, 111, 84, 84, 130, 175, 172, 137, 134,
      120, 111, 84, 84, 130, 175, 172, 137, 128, 120, 111, 84, 84, 130, 175, 172,
      152, 128, 120, 111, 84, 84, 130, 175, 144, 152, 128, 120, 111, 84, 84, 130,
      104, 144, 152, 128, 120, 111, 84, 84, 101, 104, 144, 152, 128, 120, 111, 84]),
    (8, true, false, 5, [69, 100, 161, 190, 155, 120, 149, 202, 84, 84, 130, 175, 172, 137, 134, 175,
      111, 69, 100, 161, 190, 155, 120, 149, 120, 84, 84, 130, 175, 172, 137, 134,
      128, 111, 69, 100, 161, 190, 155, 120, 152, 120, 84, 84, 130, 175, 172, 137,
      144, 128, 111, 69, 100, 161, 190, 155, 104, 152, 120, 84, 84, 130, 175, 172]),
    (8, true, false, 6, [99, 84, 84, 130, 175, 172, 137, 134, 124, 111, 99, 84, 84, 130, 175, 172,
      116, 120, 124, 111, 99, 84, 84, 130, 140, 128, 116, 120, 124, 111, 99, 84,
      164, 152, 140, 128, 116, 120, 124, 111, 124, 144, 164, 152, 140, 128, 116,
      120, 84, 104, 124, 144, 164, 152, 140, 128, 117, 101, 84, 104, 124, 144, 164,
      152]),
    (8, true, false, 7, [100, 161, 190, 155, 120, 149, 202, 233, 130, 175, 172, 137, 134, 175, 217,
      236, 161, 190, 155, 120, 149, 202, 233, 240, 175, 172, 137, 134, 175, 217,
      236, 240, 190, 155, 120, 149, 202, 233, 240, 240, 172, 137, 134, 175, 217,
      236, 240, 240, 155, 120, 149, 202, 233, 240, 240, 240, 137, 134, 175, 217,
      236, 240, 240, 240]),
    (8, true, false, 8, [124, 120, 116, 128, 140, 152, 164, 144, 116, 128, 140, 152, 164, 144, 124,
      104, 140, 152, 164, 144, 124, 104, 84, 101, 164, 144, 124, 104, 84, 101, 117,
      136, 124, 104, 84, 101, 117, 136, 154, 154, 84, 101, 117, 136, 154, 154, 154,
      154, 117, 136, 154, 154, 154, 154, 154, 154, 154, 154, 154, 154, 154, 154,
      154, 154]),
    (8, true, false, 9, [126, 126, 126, 126, 126, 126, 126, 126, 126, 126, 126, 126, 126, 126, 126,
      126, 126, 126, 126, 126, 126, 126, 126, 126, 126, 126, 126, 126, 126, 126,
      126, 126, 126, 126, 126, 126, 126, 126, 126, 126, 126, 126, 126, 126, 126,
      126, 126, 126, 126, 126, 126, 126, 126, 126, 126, 126, 126, 126, 126, 126,
      126, 126, 126, 126]),
    (8, true, false, 10, [153, 153, 153, 153, 153, 153, 153, 153, 153, 153, 153, 153, 153, 153, 153,
      153, 153, 153, 153, 153, 153, 153, 153, 153, 153, 153, 153, 153, 153, 153,
      153, 153, 153, 153, 153, 153, 153, 153, 153, 153, 153, 153, 153, 153, 153,
      153, 153, 153, 153, 153, 153, 153, 153, 153, 153, 153, 153, 153, 153, 153,
      153, 153, 153, 153]),
    (8, true, false, 11, [128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128,
      128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128,
      128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128,
      128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128,
      128, 128, 128, 128]),
    (8, false, false, 0, [84, 130, 191, 188, 121, 118, 179, 225, 84, 130, 191, 188, 121, 118, 179, 225,
      84, 130, 191, 188, 121, 118, 179, 225, 84, 130, 191, 188, 121, 118, 179, 225,
      84, 130, 191, 188, 121, 118, 179, 225, 84, 130, 191, 188, 121, 118, 179, 225,
      84, 130, 191, 188, 121, 118, 179, 225, 84, 130, 191, 188, 121, 118, 179, 225]),
    (8, false, false, 1, [174, 174, 174, 174, 174, 174, 174, 174, 120, 120, 120, 120, 120, 120, 120,
      120, 112, 112, 112, 112, 112, 112, 112, 112, 168, 168, 168, 168, 168, 168,
      168, 168, 160, 160, 160, 160, 160, 160, 160, 160, 88, 88, 88, 88, 88, 88, 88,
      88, 80, 80, 80, 80, 80, 80, 80, 80, 154, 154, 154, 154, 154, 154, 154, 154]),
    (8, false, false, 2, [143, 143, 143, 143, 143, 143, 143, 143, 143, 143, 143, 143, 143, 143, 143,
      143, 143, 143, 143, 143, 143, 143, 143, 143, 143, 143, 143, 143, 143, 143,
      143, 143, 143, 143, 143, 143, 143, 143, 143, 143, 143, 143, 143, 143, 143,
      143, 143, 143, 143, 143, 143, 143, 143, 143, 143, 143, 143, 143, 143, 143,
      143, 143, 143, 143]),
    (8, false, false, 3, [134, 175, 172, 137, 134, 175, 217, 236, 175, 172, 137, 134, 175, 217, 236,
      240, 172, 137, 134, 175, 217, 236, 240, 240, 137, 134, 175, 217, 236, 240,
      240, 240, 134, 175, 217, 236, 240, 240, 240, 240, 175, 217, 236, 240, 240,
      240, 240, 240, 217, 236, 240, 240, 240, 240, 240, 240, 236, 240, 240, 240,
      240, 240, 240, 240]),
    (8, false, false, 7, [107, 161, 190, 155, 120, 149, 202, 233, 134, 175, 172, 137, 134, 175, 217,
      236, 161, 190, 155, 120, 149, 202, 233, 240, 175, 172, 137, 134, 175, 217,
      236, 240, 190, 155, 120, 149, 202, 233, 240, 240, 172, 137, 134, 175, 217,
      236, 240, 240, 155, 120, 149, 202, 233, 240, 240, 240, 137, 134, 175, 217,
      236, 240, 240, 240]),
    (8, false, false, 8, [147, 132, 116, 128, 140, 152, 164, 144, 116, 128, 140, 152, 164, 144, 124,
      104, 140, 152, 164, 144, 124, 104, 84, 101, 164, 144, 124, 104, 84, 101, 117,
      136, 124, 104, 84, 101, 117, 136, 154, 154, 84, 101, 117, 136, 154, 154, 154,
      154, 117, 136, 154, 154, 154, 154, 154, 154, 154, 154, 154, 154, 154, 154,
      154, 154]),
    (8, false, false, 9, [132, 132, 132, 132, 132, 132, 132, 132, 132, 132, 132, 132, 132, 132, 132,
      132, 132, 132, 132, 132, 132, 132, 132, 132, 132, 132, 132, 132, 132, 132,
      132, 132, 132, 132, 132, 132, 132, 132, 132, 132, 132, 132, 132, 132, 132,
      132, 132, 132, 132, 132, 132, 132, 132, 132, 132, 132, 132, 132, 132, 132,
      132, 132, 132, 132]),
    (8, false, false, 10, [155, 155, 155, 155, 155, 155, 155, 155, 155, 155, 155, 155, 155, 155, 155,
      155, 155, 155, 155, 155, 155, 155, 155, 155, 155, 155, 155, 155, 155, 155,
      155, 155, 155, 155, 155, 155, 155, 155, 155, 155, 155, 155, 155, 155, 155,
      155, 155, 155, 155, 155, 155, 155, 155, 155, 155, 155, 155, 155, 155, 155,
      155, 155, 155, 155]),
    (8, false, false, 11, [128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128,
      128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128,
      128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128,
      128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128,
      128, 128, 128, 128]),
    (10, true, true, 0, [581, 642, 703, 764, 825, 886, 947, 752, 581, 642, 703, 764, 825, 886, 947,
      752, 581, 642, 703, 764, 825, 886, 947, 752, 581, 642, 703, 764, 825, 886,
      947, 752, 581, 642, 703, 764, 825, 886, 947, 752, 581, 642, 703, 764, 825,
      886, 947, 752, 581, 642, 703, 764, 825, 886, 947, 752, 581, 642, 703, 764,
      825, 886, 947, 752]),
    (10, true, true, 1, [704, 704, 704, 704, 704, 704, 704, 704, 632, 632, 632, 632, 632, 632, 632,
      632, 560, 560, 560, 560, 560, 560, 560, 560, 488, 488, 488, 488, 488, 488,
      488, 488, 416, 416, 416, 416, 416, 416, 416, 416, 344, 344, 344, 344, 344,
      344, 344, 344, 528, 528, 528, 528, 528, 528, 528, 528, 858, 858, 858, 858,
      858, 858, 858, 858]),
    (10, true, true, 2, [664, 664, 664, 664, 664, 664, 664, 664, 664, 664, 664, 664, 664, 664, 664,
      664, 664, 664, 664, 664, 664, 664, 664, 664, 664, 664, 664, 664, 664, 664,
      664, 664, 664, 664, 664, 664, 664, 664, 664, 664, 664, 664, 664, 664, 664,
      664, 664, 664, 664, 664, 664, 664, 664, 664, 664, 664, 664, 664, 664, 664,
      664, 664, 664, 664]),
    (10, true, true, 3, [642, 703, 764, 825, 886, 883, 688, 365, 703, 764, 825, 886, 883, 688, 365,
      170, 764, 825, 886, 883, 688, 365, 170, 167, 825, 886, 883, 688, 365, 170,
      167, 228, 886, 883, 688, 365, 170, 167, 228, 289, 883, 688, 365, 170, 167,
      228, 289, 350, 688, 365, 170, 167, 228, 289, 350, 407, 365, 170, 167, 228,
      289, 350, 407, 446]),
    (10, true, true, 4, [644, 612, 642, 703, 764, 825, 886, 883, 671, 644, 612, 642, 703, 764, 825,
      886, 632, 671, 644, 612, 642, 703, 764, 825, 560, 632, 671, 644, 612, 642,
      703, 764, 488, 560, 632, 671, 644, 612, 642, 703, 416, 488, 560, 632, 671,
      644, 612, 642, 408, 416, 488, 560, 632, 671, 644, 612, 565, 408, 416, 488,
      560, 632, 671, 644]),
    (10, true, true, 5, [613, 612, 673, 734, 795, 856, 917, 850, 644, 612, 642, 703, 764, 825, 886,
      883, 671, 613, 612, 673, 734, 795, 856, 917, 632, 644, 612, 642, 703, 764,
      825, 886, 560, 671, 613, 612, 673, 734, 795, 856, 488, 632, 644, 612, 642,
      703, 764, 825, 416, 560, 671, 613, 612, 673, 734, 795, 408, 488, 632, 644,
      612, 642, 703, 764]),
    (10, true, true, 6, [675, 644, 612, 642, 703, 764, 825, 886, 668, 671, 675, 644, 612, 642, 703,
      764, 596, 632, 668, 671, 675, 644, 612, 642, 524, 560, 596, 632, 668, 671,
      675, 644, 452, 488, 524, 560, 596, 632, 668, 671, 380, 416, 452, 488, 524,
      560, 596, 632, 436, 408, 380, 416, 452, 488, 524, 560, 693, 565, 436, 408,
      380, 416, 452, 488]),
    (10, true, true, 7, [612, 673, 734, 795, 856, 917, 850, 527, 642, 703, 764, 825, 886, 883, 688,
      365, 673, 734, 795, 856, 917, 850, 527, 204, 703, 764, 825, 886, 883, 688,
      365, 170, 734, 795, 856, 917, 850, 527, 204, 137, 764, 825, 886, 883, 688,
      365, 170, 167, 795, 856, 917, 850, 527, 204, 137, 198, 825, 886, 883, 688,
      365, 170, 167, 228]),
    (10, true, true, 8, [668, 632, 596, 560, 524, 488, 452, 416, 596, 560, 524, 488, 452, 416, 380,
      408, 524, 488, 452, 416, 380, 408, 436, 565, 452, 416, 380, 408, 436, 565,
      693, 776, 380, 408, 436, 565, 693, 776, 858, 858, 436, 565, 693, 776, 858,
      858, 858, 858, 693, 776, 858, 858, 858, 858, 858, 858, 858, 858, 858, 858,
      858, 858, 858, 858]),
    (10, true, true, 9, [566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566,
      566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566,
      566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566,
      566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566,
      566, 566, 566, 566]),
    (10, true, true, 10, [763, 763, 763, 763, 763, 763, 763, 763, 763, 763, 763, 763, 763, 763, 763,
      763, 763, 763, 763, 763, 763, 763, 763, 763, 763, 763, 763, 763, 763, 763,
      763, 763, 763, 763, 763, 763, 763, 763, 763, 763, 763, 763, 763, 763, 763,
      763, 763, 763, 763, 763, 763, 763, 763, 763, 763, 763, 763, 763, 763, 763,
      763, 763, 763, 763]),
    (10, true, true, 11, [512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512,
      512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512,
      512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512,
      512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512,
      512, 512, 512, 512]),
    (10, false, true, 0, [596, 642, 703, 764, 825, 886, 947, 752, 596, 642, 703, 764, 825, 886, 947,
      752, 596, 642, 703, 764, 825, 886, 947, 752, 596, 642, 703, 764, 825, 886,
      947, 752, 596, 642, 703, 764, 825, 886, 947, 752, 596, 642, 703, 764, 825,
      886, 947, 752, 596, 642, 703, 764, 825, 886, 947, 752, 596, 642, 703, 764,
      825, 886, 947, 752]),
    (10, false, true, 1, [814, 814, 814, 814, 814, 814, 814, 814, 632, 632, 632, 632, 632, 632, 632,
      632, 560, 560, 560, 560, 560, 560, 560, 560, 488, 488, 488, 488, 488, 488,
      488, 488, 416, 416, 416, 416, 416, 416, 416, 416, 344, 344, 344, 344, 344,
      344, 344, 344, 528, 528, 528, 528, 528, 528, 528, 528, 858, 858, 858, 858,
      858, 858, 858, 858]),
    (10, false, true, 2, [672, 672, 672, 672, 672, 672, 672, 672, 672, 672, 672, 672, 672, 672, 672,
      672, 672, 672, 672, 672, 672, 672, 672, 672, 672, 672, 672, 672, 672, 672,
      672, 672, 672, 672, 672, 672, 672, 672, 672, 672, 672, 672, 672, 672, 672,
      672, 672, 672, 672, 672, 672, 672, 672, 672, 672, 672, 672, 672, 672, 672,
      672, 672, 672, 672]),
    (10, false, true, 3, [646, 703, 764, 825, 886, 883, 688, 365, 703, 764, 825, 886, 883, 688, 365,
      170, 764, 825, 886, 883, 688, 365, 170, 167, 825, 886, 883, 688, 365, 170,
      167, 228, 886, 883, 688, 365, 170, 167, 228, 289, 883, 688, 365, 170, 167,
      228, 289, 350, 688, 365, 170, 167, 228, 289, 350, 407, 365, 170, 167, 228,
      289, 350, 407, 446]),
    (10, false, true, 7, [619, 673, 734, 795, 856, 917, 850, 527, 646, 703, 764, 825, 886, 883, 688,
      365, 673, 734, 795, 856, 917, 850, 527, 204, 703, 764, 825, 886, 883, 688,
      365, 170, 734, 795, 856, 917, 850, 527, 204, 137, 764, 825, 886, 883, 688,
      365, 170, 167, 795, 856, 917, 850, 527, 204, 137, 198, 825, 886, 883, 688,
      365, 170, 167, 228]),
    (10, false, true, 8, [723, 660, 596, 560, 524, 488, 452, 416, 596, 560, 524, 488, 452, 416, 380,
      408, 524, 488, 452, 416, 380, 408, 436, 565, 452, 416, 380, 408, 436, 565,
      693, 776, 380, 408, 436, 565, 693, 776, 858, 858, 436, 565, 693, 776, 858,
      858, 858, 858, 693, 776, 858, 858, 858, 858, 858, 858, 858, 858, 858, 858,
      858, 858, 858, 858]),
    (10, false, true, 9, [580, 580, 580, 580, 580, 580, 580, 580, 580, 580, 580, 580, 580, 580, 580,
      580, 580, 580, 580, 580, 580, 580, 580, 580, 580, 580, 580, 580, 580, 580,
      580, 580, 580, 580, 580, 580, 580, 580, 580, 580, 580, 580, 580, 580, 580,
      580, 580, 580, 580, 580, 580, 580, 580, 580, 580, 580, 580, 580, 580, 580,
      580, 580, 580, 580]),
    (10, false, true, 10, [764, 764, 764, 764, 764, 764, 764, 764, 764, 764, 764, 764, 764, 764, 764,
      764, 764, 764, 764, 764, 764, 764, 764, 764, 764, 764, 764, 764, 764, 764,
      764, 764, 764, 764, 764, 764, 764, 764, 764, 764, 764, 764, 764, 764, 764,
      764, 764, 764, 764, 764, 764, 764, 764, 764, 764, 764, 764, 764, 764, 764,
      764, 764, 764, 764]),
    (10, false, true, 11, [512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512,
      512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512,
      512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512,
      512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512,
      512, 512, 512, 512]),
    (10, true, false, 0, [581, 642, 703, 764, 825, 886, 947, 993, 581, 642, 703, 764, 825, 886, 947,
      993, 581, 642, 703, 764, 825, 886, 947, 993, 581, 642, 703, 764, 825, 886,
      947, 993, 581, 642, 703, 764, 825, 886, 947, 993, 581, 642, 703, 764, 825,
      886, 947, 993, 581, 642, 703, 764, 825, 886, 947, 993, 581, 642, 703, 764,
      825, 886, 947, 993]),
    (10, true, false, 1, [704, 704, 704, 704, 704, 704, 704, 704, 632, 632, 632, 632, 632, 632, 632,
      632, 560, 560, 560, 560, 560, 560, 560, 560, 488, 488, 488, 488, 488, 488,
      488, 488, 416, 416, 416, 416, 416, 416, 416, 416, 344, 344, 344, 344, 344,
      344, 344, 344, 528, 528, 528, 528, 528, 528, 528, 528, 858, 858, 858, 858,
      858, 858, 858, 858]),
    (10, true, false, 2, [679, 679, 679, 679, 679, 679, 679, 679, 679, 679, 679, 679, 679, 679, 679,
      679, 679, 679, 679, 679, 679, 679, 679, 679, 679, 679, 679, 679, 679, 679,
      679, 679, 679, 679, 679, 679, 679, 679, 679, 679, 679, 679, 679, 679, 679,
      679, 679, 679, 679, 679, 679, 679, 679, 679, 679, 679, 679, 679, 679, 679,
      679, 679, 679, 679]),
    (10, true, false, 3, [642, 703, 764, 825, 886, 943, 985, 1004, 703, 764, 825, 886, 943, 985, 1004,
      1008, 764, 825, 886, 943, 985, 1004, 1008, 1008, 825, 886, 943, 985, 1004,
      1008, 1008, 1008, 886, 943, 985, 1004, 1008, 1008, 1008, 1008, 943, 985,
      1004, 1008, 1008, 1008, 1008, 1008, 985, 1004, 1008, 1008, 1008, 1008, 1008,
      1008, 1004, 1008, 1008, 1008, 1008, 1008, 1008, 1008]),
    (10, true, false, 4, [644, 612, 642, 703, 764, 825, 886, 943, 671, 644, 612, 642, 703, 764, 825,
      886, 632, 671, 644, 612, 642, 703, 764, 825, 560, 632, 671, 644, 612, 642,
      703, 764, 488, 560, 632, 671, 644, 612, 642, 703, 416, 488, 560, 632, 671,
      644, 612, 642, 408, 416, 488, 560, 632, 671, 644, 612, 565, 408, 416, 488,
      560, 632, 671, 644]),
    (10, true, false, 5, [613, 612, 673, 734, 795, 856, 917, 970, 644, 612, 642, 703, 764, 825, 886,
      943, 671, 613, 612, 673, 734, 795, 856, 917, 632, 644, 612, 642, 703, 764,
      825, 886, 560, 671, 613, 612, 673, 734, 795, 856, 488, 632, 644, 612, 642,
      703, 764, 825, 416, 560, 671, 613, 612, 673, 734, 795, 408, 488, 632, 644,
      612, 642, 703, 764]),
    (10, true, false, 6, [675, 644, 612, 642, 703, 764, 825, 886, 668, 671, 675, 644, 612, 642, 703,
      764, 596, 632, 668, 671, 675, 644, 612, 642, 524, 560, 596, 632, 668, 671,
      675, 644, 452, 488, 524, 560, 596, 632, 668, 671, 380, 416, 452, 488, 524,
      560, 596, 632, 436, 408, 380, 416, 452, 488, 524, 560, 693, 565, 436, 408,
      380, 416, 452, 488]),
    (10, true, false, 7, [612, 673, 734, 795, 856, 917, 970, 1001, 642, 703, 764, 825, 886, 943, 985,
      1004, 673, 734, 795, 856, 917, 970, 1001, 1008, 703, 764, 825, 886, 943, 985,
      1004, 1008, 734, 795, 856, 917, 970, 1001, 1008, 1008, 764, 825, 886, 943,
      985, 1004, 1008, 1008, 795, 856, 917, 970, 1001, 1008, 1008, 1008, 825, 886,
      943, 985, 1004, 1008, 1008, 1008]),
    (10, true, false, 8, [668, 632, 596, 560, 524, 488, 452, 416, 596, 560, 524, 488, 452, 416, 380,
      408, 524, 488, 452, 416, 380, 408, 436, 565, 452, 416, 380, 408, 436, 565,
      693, 776, 380, 408, 436, 565, 693, 776, 858, 858, 436, 565, 693, 776, 858,
      858, 858, 858, 693, 776, 858, 858, 858, 858, 858, 858, 858, 858, 858, 858,
      858, 858, 858, 858]),
    (10, true, false, 9, [566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566,
      566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566,
      566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566,
      566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566, 566,
      566, 566, 566, 566]),
    (10, true, false, 10, [793, 793, 793, 793, 793, 793, 793, 793, 793, 793, 793, 793, 793, 793, 793,
      793, 793, 793, 793, 793, 793, 793, 793, 793, 793, 793, 793, 793, 793, 793,
      793, 793, 793, 793, 793, 793, 793, 793, 793, 793, 793, 793, 793, 793, 793,
      793, 793, 793, 793, 793, 793, 793, 793, 793, 793, 793, 793, 793, 793, 793,
      793, 793, 793, 793]),
    (10, true, false, 11, [512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512,
      512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512,
      512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512,
      512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512,
      512, 512, 512, 512]),
    (10, false, false, 0, [596, 642, 703, 764, 825, 886, 947, 993, 596, 642, 703, 764, 825, 886, 947,
      993, 596, 642, 703, 764, 825, 886, 947, 993, 596, 642, 703, 764, 825, 886,
      947, 993, 596, 642, 703, 764, 825, 886, 947, 993, 596, 642, 703, 764, 825,
      886, 947, 993, 596, 642, 703, 764, 825, 886, 947, 993, 596, 642, 703, 764,
      825, 886, 947, 993]),
    (10, false, false, 1, [814, 814, 814, 814, 814, 814, 814, 814, 632, 632, 632, 632, 632, 632, 632,
      632, 560, 560, 560, 560, 560, 560, 560, 560, 488, 488, 488, 488, 488, 488,
      488, 488, 416, 416, 416, 416, 416, 416, 416, 416, 344, 344, 344, 344, 344,
      344, 344, 344, 528, 528, 528, 528, 528, 528, 528, 528, 858, 858, 858, 858,
      858, 858, 858, 858]),
    (10, false, false, 2, [687, 687, 687, 687, 687, 687, 687, 687, 687, 687, 687, 687, 687, 687, 687,
      687, 687, 687, 687, 687, 687, 687, 687, 687, 687, 687, 687, 687, 687, 687,
      687, 687, 687, 687, 687, 687, 687, 687, 687, 687, 687, 687, 687, 687, 687,
      687, 687, 687, 687, 687, 687, 687, 687, 687, 687, 687, 687, 687, 687, 687,
      687, 687, 687, 687]),
    (10, false, false, 3, [646, 703, 764, 825, 886, 943, 985, 1004, 703, 764, 825, 886, 943, 985, 1004,
      1008, 764, 825, 886, 943, 985, 1004, 1008, 1008, 825, 886, 943, 985, 1004,
      1008, 1008, 1008, 886, 943, 985, 1004, 1008, 1008, 1008, 1008, 943, 985,
      1004, 1008, 1008, 1008, 1008, 1008, 985, 1004, 1008, 1008, 1008, 1008, 1008,
      1008, 1004, 1008, 1008, 1008, 1008, 1008, 1008, 1008]),
    (10, false, false, 7, [619, 673, 734, 795, 856, 917, 970, 1001, 646, 703, 764, 825, 886, 943, 985,
      1004, 673, 734, 795, 856, 917, 970, 1001, 1008, 703, 764, 825, 886, 943, 985,
      1004, 1008, 734, 795, 856, 917, 970, 1001, 1008, 1008, 764, 825, 886, 943,
      985, 1004, 1008, 1008, 795, 856, 917, 970, 1001, 1008, 1008, 1008, 825, 886,
      943, 985, 1004, 1008, 1008, 1008]),
    (10, false, false, 8, [723, 660, 596, 560, 524, 488, 452, 416, 596, 560, 524, 488, 452, 416, 380,
      408, 524, 488, 452, 416, 380, 408, 436, 565, 452, 416, 380, 408, 436, 565,
      693, 776, 380, 408, 436, 565, 693, 776, 858, 858, 436, 565, 693, 776, 858,
      858, 858, 858, 693, 776, 858, 858, 858, 858, 858, 858, 858, 858, 858, 858,
      858, 858, 858, 858]),
    (10, false, false, 9, [580, 580, 580, 580, 580, 580, 580, 580, 580, 580, 580, 580, 580, 580, 580,
      580, 580, 580, 580, 580, 580, 580, 580, 580, 580, 580, 580, 580, 580, 580,
      580, 580, 580, 580, 580, 580, 580, 580, 580, 580, 580, 580, 580, 580, 580,
      580, 580, 580, 580, 580, 580, 580, 580, 580, 580, 580, 580, 580, 580, 580,
      580, 580, 580, 580]),
    (10, false, false, 10, [795, 795, 795, 795, 795, 795, 795, 795, 795, 795, 795, 795, 795, 795, 795,
      795, 795, 795, 795, 795, 795, 795, 795, 795, 795, 795, 795, 795, 795, 795,
      795, 795, 795, 795, 795, 795, 795, 795, 795, 795, 795, 795, 795, 795, 795,
      795, 795, 795, 795, 795, 795, 795, 795, 795, 795, 795, 795, 795, 795, 795,
      795, 795, 795, 795]),
    (10, false, false, 11, [512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512,
      512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512,
      512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512,
      512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512, 512,
      512, 512, 512, 512]),
  ]
  for c in p8l {
    let (bd, tl, tr, mode, golden) = c
    let stride = 24
    let dst = hp_golden_plane(stride * 24, max_of(bd), 61, 19)
    assert_eq(
      h264_pred8x8l_v128(
        dst,
        2 * stride + 2,
        stride,
        mode,
        true,
        true,
        tr,
        topleft=tl,
        bit_depth=bd,
      ),
      Ok(()),
    )
    let got = Array::makei(64, i => dst[(2 + i / 8) * stride + 2 + i % 8])
    assert_eq(got, golden)
  }
}
