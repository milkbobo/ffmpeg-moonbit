///|
fn hdr_clip(v : Int32, lo : Int32, hi : Int32) -> Int32 {
  if v < lo { lo } else if v > hi { hi } else { v }
}

///|
fn hdr_abs(v : Int32) -> Int32 {
  if v < 0 { -v } else { v }
}

///|
fn hdr_luma_ref(
  plane : Array[Int32],
  base : Int32,
  xp : Int32,
  yp : Int32,
  beta : Int32,
  tc : Int32,
  max : Int32,
) -> Unit {
  let p3 = plane[base - 4 * xp]
  let p2 = plane[base - 3 * xp]
  let p1 = plane[base - 2 * xp]
  let p0 = plane[base - xp]
  let q0 = plane[base]
  let q1 = plane[base + xp]
  let q2 = plane[base + 2 * xp]
  let q3 = plane[base + 3 * xp]
  let dp0 = hdr_abs(p2 - 2 * p1 + p0)
  let dq0 = hdr_abs(q2 - 2 * q1 + q0)
  let dp3 = hdr_abs(plane[base - 3 * xp + 3 * yp] - 2 * plane[base - 2 * xp + 3 * yp] + plane[base - xp + 3 * yp])
  let dq3 = hdr_abs(plane[base + 2 * xp + 3 * yp] - 2 * plane[base + xp + 3 * yp] + plane[base + 3 * yp])
  let d0 = dp0 + dq0
  let d3 = dp3 + dq3
  if d0 + d3 < beta {
    let beta_3 = beta >> 3
    let beta_2 = beta >> 2
    let tc25 = (tc * 5 + 1) >> 1
    let tp3 = plane[base - 4 * xp + 3 * yp]
    let tp0 = plane[base - xp + 3 * yp]
    let tq0 = plane[base + 3 * yp]
    let tq3 = plane[base + 3 * xp + 3 * yp]
    let strong = hdr_abs(p3 - p0) + hdr_abs(q3 - q0) < beta_3 &&
      hdr_abs(p0 - q0) < tc25 &&
      hdr_abs(tp3 - tp0) + hdr_abs(tq3 - tq0) < beta_3 &&
      hdr_abs(tp0 - tq0) < tc25 &&
      d0 << 1 < beta_2 &&
      d3 << 1 < beta_2
    if strong {
      let tc2 = tc << 1
      for d in 0..<4 {
        let b = base + d * yp
        let pp3 = plane[b - 4 * xp]
        let pp2 = plane[b - 3 * xp]
        let pp1 = plane[b - 2 * xp]
        let pp0 = plane[b - xp]
        let qq0 = plane[b]
        let qq1 = plane[b + xp]
        let qq2 = plane[b + 2 * xp]
        let qq3 = plane[b + 3 * xp]
        plane[b - xp] = hdr_clip(pp0 + hdr_clip(((pp2 + 2 * pp1 + 2 * pp0 + 2 * qq0 + qq1 + 4) >> 3) - pp0, -tc2, tc2), 0, max)
        plane[b - 2 * xp] = hdr_clip(pp1 + hdr_clip(((pp2 + pp1 + pp0 + qq0 + 2) >> 2) - pp1, -tc2, tc2), 0, max)
        plane[b - 3 * xp] = hdr_clip(pp2 + hdr_clip(((2 * pp3 + 3 * pp2 + pp1 + pp0 + qq0 + 4) >> 3) - pp2, -tc2, tc2), 0, max)
        plane[b] = hdr_clip(qq0 + hdr_clip(((pp1 + 2 * pp0 + 2 * qq0 + 2 * qq1 + qq2 + 4) >> 3) - qq0, -tc2, tc2), 0, max)
        plane[b + xp] = hdr_clip(qq1 + hdr_clip(((pp0 + qq0 + qq1 + qq2 + 2) >> 2) - qq1, -tc2, tc2), 0, max)
        plane[b + 2 * xp] = hdr_clip(qq2 + hdr_clip(((2 * qq3 + 3 * qq2 + qq1 + qq0 + pp0 + 4) >> 3) - qq2, -tc2, tc2), 0, max)
      }
    } else {
      let nd_p = if dp0 + dp3 < (beta + (beta >> 1)) >> 3 { 2 } else { 1 }
      let nd_q = if dq0 + dq3 < (beta + (beta >> 1)) >> 3 { 2 } else { 1 }
      let tc_2 = tc >> 1
      for d in 0..<4 {
        let b = base + d * yp
        let pp2 = plane[b - 3 * xp]
        let pp1 = plane[b - 2 * xp]
        let pp0 = plane[b - xp]
        let qq0 = plane[b]
        let qq1 = plane[b + xp]
        let qq2 = plane[b + 2 * xp]
        let mut delta0 = (9 * (qq0 - pp0) - 3 * (qq1 - pp1) + 8) >> 4
        if hdr_abs(delta0) < 10 * tc {
          delta0 = hdr_clip(delta0, -tc, tc)
          plane[b - xp] = hdr_clip(pp0 + delta0, 0, max)
          plane[b] = hdr_clip(qq0 - delta0, 0, max)
          if nd_p > 1 {
            let deltap1 = hdr_clip((((pp2 + pp0 + 1) >> 1) - pp1 + delta0) >> 1, -tc_2, tc_2)
            plane[b - 2 * xp] = hdr_clip(pp1 + deltap1, 0, max)
          }
          if nd_q > 1 {
            let deltaq1 = hdr_clip((((qq2 + qq0 + 1) >> 1) - qq1 - delta0) >> 1, -tc_2, tc_2)
            plane[b + xp] = hdr_clip(qq1 + deltaq1, 0, max)
          }
        }
      }
    }
  }
}

///|
test "hevc_deblock v128: luma strong/weak and chroma bit-exact across 8/10/12-bit" {
  let stride = 16
  for bd in [8, 10, 12] {
    let max_val = (1 << bd) - 1
    let shift = bd - 8
    // Test both smooth (triggers strong) and noisy (triggers weak / bypass) planes
    for smooth in [true, false] {
      let src = Array::make(stride * stride, 0)
      let mut s = 0xDEB1U + bd.reinterpret_as_uint() + (if smooth { 0U } else { 99U })
      for i = 0; i < src.length(); i = i + 1 {
        s = s * 1664525U + 1013904223U
        let raw = ((s >> 16) & max_val.reinterpret_as_uint()).reinterpret_as_int()
        src[i] = if smooth { (max_val / 2) + ((raw & 15) - 8) } else { raw }
      }
      for vertical in [true, false] {
        let xp = if vertical { 1 } else { stride }
        let yp = if vertical { stride } else { 1 }
        let base = 6 * stride + 6
        for beta in [12 << shift, 48 << shift, 84 << shift] {
          for tc in [2 << shift, 10 << shift, 24 << shift] {
            let a = Array::makei(src.length(), i => src[i])
            let b = Array::makei(src.length(), i => src[i])
            hdr_luma_ref(a, base, xp, yp, beta, tc, max_val)
            hevc_luma_group_v128(b, base, xp, yp, beta, tc, max_val)
            assert_eq(b, a)
          }
        }
        for no_p in [false, true] {
          for no_q in [false, true] {
            let a = Array::makei(src.length(), i => src[i])
            let b = Array::makei(src.length(), i => src[i])
            let tc = 12 << shift
            for d in 0..<4 {
              let g = base + d * yp
              let delta0 = hdr_clip(((a[g] - a[g - xp]) * 4 + a[g - 2 * xp] - a[g + xp] + 4) >> 3, -tc, tc)
              if !no_p { a[g - xp] = hdr_clip(a[g - xp] + delta0, 0, max_val) }
              if !no_q { a[g] = hdr_clip(a[g] - delta0, 0, max_val) }
            }
            hevc_chroma_group_v128(b, base, xp, yp, tc, max_val, no_p, no_q)
            assert_eq(b, a)
          }
        }
      }
    }
  }
}
