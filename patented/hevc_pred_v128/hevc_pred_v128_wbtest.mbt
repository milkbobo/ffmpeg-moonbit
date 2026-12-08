///|
fn hpr_gen(seed : UInt32, n : Int32, mx : Int32) -> Array[Int32] {
  let a = Array::make(n, 0)
  let mut s = seed
  for i = 0; i < n; i = i + 1 {
    s = s * 1664525U + 1013904223U
    a[i] = ((s >> 16) & 0xFFFFU).reinterpret_as_int() % (mx + 1)
  }
  a
}

///|
fn hpr_clip(v : Int32, bd : Int32) -> Int32 {
  let mx = (1 << bd) - 1
  if v < 0 { 0 } else if v > mx { mx } else { v }
}

///|
test "hevc_pred v128: planar, dc, angular bit-exact across sizes, modes, bit depths" {
  let stride = 40
  for bd in [8, 10, 12] {
    let mx = (1 << bd) - 1
    for size in [4, 8, 16, 32] {
      let top = hpr_gen(0x48455600U + size.reinterpret_as_uint() + bd.reinterpret_as_uint(), 2 * size + 2, mx)
      let left = hpr_gen(0x48455680U + size.reinterpret_as_uint() + bd.reinterpret_as_uint(), 2 * size + 2, mx)
      let mut log2 = 0
      while (1 << log2) < size {
        log2 = log2 + 1
      }
      // Planar
      let p1 = Array::make(stride * size, 0)
      let p2 = Array::make(stride * size, 0)
      for y in 0..<size {
        for x in 0..<size {
          let v = (size - 1 - x) * left[y + 1] +
            (x + 1) * top[size + 1] +
            (size - 1 - y) * top[x + 1] +
            (y + 1) * left[size + 1] +
            size
          p1[y * stride + x] = v >> (log2 + 1)
        }
      }
      hevc_pred_planar_v128(p2, stride, size, top, left)
      assert_eq(p2, p1)

      // DC (luma & chroma)
      for c_idx in [0, 1] {
        let d1 = Array::make(stride * size, 0)
        let d2 = Array::make(stride * size, 0)
        let mut dc = size
        for i in 0..<size {
          dc = dc + left[i + 1] + top[i + 1]
        }
        dc = dc >> (log2 + 1)
        for y in 0..<size {
          for x in 0..<size {
            d1[y * stride + x] = dc
          }
        }
        if c_idx == 0 && size < 32 {
          d1[0] = (left[1] + 2 * dc + top[1] + 2) >> 2
          for x in 1..<size {
            d1[x] = (top[x + 1] + 3 * dc + 2) >> 2
          }
          for y in 1..<size {
            d1[y * stride] = (left[y + 1] + 3 * dc + 2) >> 2
          }
        }
        hevc_pred_dc_v128(d2, stride, size, top, left, c_idx)
        assert_eq(d2, d1)
      }

      // Angular modes 2..34
      for mode in 2..<=34 {
        for c_idx in [0, 1] {
          let a1 = Array::make(stride * size, 0)
          let a2 = Array::make(stride * size, 0)
          let angle = hpv_angles[mode - 2]
          let last = (size * angle) >> 5
          let off = size
          let refs = Array::make(4 * size + 4, 0)
          if mode >= 18 {
            for k in 0..<=(2 * size) { refs[off + k] = top[k] }
            if angle < 0 && last < -1 {
              for x in last..<=-1 {
                refs[off + x] = left[(x * hpv_inv_angles[mode - 11] + 128) >> 8]
              }
            }
            for y in 0..<size {
              let idx = ((y + 1) * angle) >> 5
              let fact = ((y + 1) * angle) & 31
              for x in 0..<size {
                a1[y * stride + x] = if fact != 0 {
                  ((32 - fact) * refs[off + x + idx + 1] + fact * refs[off + x + idx + 2] + 16) >> 5
                } else {
                  refs[off + x + idx + 1]
                }
              }
            }
            if mode == 26 && c_idx == 0 && size < 32 {
              for y in 0..<size {
                a1[y * stride] = hpr_clip(top[1] + ((left[y + 1] - left[0]) >> 1), bd)
              }
            }
          } else {
            for k in 0..<=(2 * size) { refs[off + k] = left[k] }
            if angle < 0 && last < -1 {
              for x in last..<=-1 {
                refs[off + x] = top[(x * hpv_inv_angles[mode - 11] + 128) >> 8]
              }
            }
            for x in 0..<size {
              let idx = ((x + 1) * angle) >> 5
              let fact = ((x + 1) * angle) & 31
              for y in 0..<size {
                a1[y * stride + x] = if fact != 0 {
                  ((32 - fact) * refs[off + y + idx + 1] + fact * refs[off + y + idx + 2] + 16) >> 5
                } else {
                  refs[off + y + idx + 1]
                }
              }
            }
            if mode == 10 && c_idx == 0 && size < 32 {
              for x in 0..<size {
                a1[x] = hpr_clip(left[1] + ((top[x + 1] - top[0]) >> 1), bd)
              }
            }
          }
          hevc_pred_angular_v128(a2, stride, size, top, left, c_idx, mode, bd)
          assert_eq(a2, a1)
        }
      }
    }
  }
}
