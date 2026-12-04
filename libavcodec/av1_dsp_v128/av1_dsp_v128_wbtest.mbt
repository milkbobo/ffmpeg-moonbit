///|
fn a1r_gen(seed : UInt32, n : Int32, mx : Int32) -> FixedArray[Int32] {
  let a : FixedArray[Int32] = FixedArray::make(n, 0)
  let mut s = seed
  for i = 0; i < n; i = i + 1 {
    s = s * 1664525U + 1013904223U
    a[i] = ((s >> 16) & 0xFFFFU).reinterpret_as_int() % (mx + 1)
  }
  a
}

///|
fn a1r_constrain(diff : Int32, th : Int32, sh : Int32) -> Int32 {
  let ad = if diff < 0 { -diff } else { diff }
  let c = th - (ad >> sh)
  let c0 = if c < 0 { 0 } else { c }
  let v = if ad < c0 { ad } else { c0 }
  if diff < 0 {
    -v
  } else {
    v
  }
}

///|
test "av1_dsp v128: cdef filter core bit-exact across modes, dirs, bit depths" {
  let stride = 16
  for bd in [8, 10, 12] {
    let mx = (1 << bd) - 1
    let snap = a1r_gen(0xCDEF00U + bd.reinterpret_as_uint(), stride * 16, mx)
    let tmp : FixedArray[Int32] = FixedArray::make(144, -32768)
    for y in 0..<8 {
      for x in 0..<8 {
        tmp[(y + 2) * 12 + (x + 2)] = snap[(2 + y) * stride + 2 + x]
      }
    }
    for (pri, sec) in [(16, 4), (16, 0), (0, 4)] {
      for dir in 0..<8 {
        let d1 : FixedArray[Int32] = FixedArray::make(stride * 16, 0)
        let d2 : FixedArray[Int32] = FixedArray::make(stride * 16, 0)
        let pri_tap = 4 - ((pri >> (bd - 8)) & 1)
        let pri_sh = 2
        let sec_sh = 3
        for y in 0..<8 {
          for x in 0..<8 {
            let px = snap[(2 + y) * stride + 2 + x]
            let tb = (y + 2) * 12 + (x + 2)
            let mut sum = 0
            let mut vmin = px
            let mut vmax = px
            if pri != 0 && sec != 0 {
              let mut pt = pri_tap
              for k in 0..<2 {
                let o1 = av1v_cdef_dirs[(dir + 2) * 2 + k]
                let o2 = av1v_cdef_dirs[(dir + 4) * 2 + k]
                let o3 = av1v_cdef_dirs[dir * 2 + k]
                let p0 = tmp[tb + o1]
                let p1 = tmp[tb - o1]
                sum += pt * a1r_constrain(p0 - px, pri, pri_sh) +
                  pt * a1r_constrain(p1 - px, pri, pri_sh)
                pt = (pt & 3) | 2
                if p0.reinterpret_as_uint() < vmin.reinterpret_as_uint() {
                  vmin = p0
                }
                if p1.reinterpret_as_uint() < vmin.reinterpret_as_uint() {
                  vmin = p1
                }
                if p0 > vmax {
                  vmax = p0
                }
                if p1 > vmax {
                  vmax = p1
                }
                let s0 = tmp[tb + o2]
                let s1 = tmp[tb - o2]
                let s2 = tmp[tb + o3]
                let s3 = tmp[tb - o3]
                let st = 2 - k
                sum += st *
                  (
                    a1r_constrain(s0 - px, sec, sec_sh) +
                    a1r_constrain(s1 - px, sec, sec_sh) +
                    a1r_constrain(s2 - px, sec, sec_sh) +
                    a1r_constrain(s3 - px, sec, sec_sh)
                  )
                for sv in [s0, s1, s2, s3] {
                  if sv.reinterpret_as_uint() < vmin.reinterpret_as_uint() {
                    vmin = sv
                  }
                  if sv > vmax {
                    vmax = sv
                  }
                }
              }
              let r = (sum - (if sum < 0 { 1 } else { 0 }) + 8) >> 4
              d1[(2 + y) * stride + 2 + x] = av1v_iclip(px + r, vmin, vmax)
            } else if pri != 0 {
              let mut pt = pri_tap
              for k in 0..<2 {
                let o1 = av1v_cdef_dirs[(dir + 2) * 2 + k]
                sum += pt * a1r_constrain(tmp[tb + o1] - px, pri, pri_sh) +
                  pt * a1r_constrain(tmp[tb - o1] - px, pri, pri_sh)
                pt = (pt & 3) | 2
              }
              let r = (sum - (if sum < 0 { 1 } else { 0 }) + 8) >> 4
              d1[(2 + y) * stride + 2 + x] = av1v_iclip(px + r, 0, mx)
            } else {
              for k in 0..<2 {
                let o1 = av1v_cdef_dirs[(dir + 4) * 2 + k]
                let o2 = av1v_cdef_dirs[dir * 2 + k]
                let st = 2 - k
                sum += st *
                  (
                    a1r_constrain(tmp[tb + o1] - px, sec, sec_sh) +
                    a1r_constrain(tmp[tb - o1] - px, sec, sec_sh) +
                    a1r_constrain(tmp[tb + o2] - px, sec, sec_sh) +
                    a1r_constrain(tmp[tb - o2] - px, sec, sec_sh)
                  )
              }
              let r = (sum - (if sum < 0 { 1 } else { 0 }) + 8) >> 4
              d1[(2 + y) * stride + 2 + x] = av1v_iclip(px + r, 0, mx)
            }
          }
        }
        av1_cdef_filter_core_v128(
          tmp, snap, d2, 2, 2, stride, 8, 8, pri, sec, pri_tap, pri_sh, sec_sh, dir,
          mx,
        )
        assert_eq(d2, d1)
      }
    }
  }
}

///|
test "av1_dsp v128: wiener H and V filters bit-exact across bit depths and widths" {
  let fh : FixedArray[Int32] = [-2, 6, -18, 156, -18, 6, -2]
  let fv : FixedArray[Int32] = [3, -7, 15, 106, 15, -7, 3]
  for bd in [8, 10, 12] {
    let mx = (1 << bd) - 1
    let rbh = if bd == 12 { 5 } else { 3 }
    let roh = 1 << (rbh - 1)
    let cm = (1 << (bd + 1 + 7 - rbh)) - 1
    let bs = 1 << (bd + 6)
    for w in [4, 7, 16, 35] {
      let src = a1r_gen(
        0x574945U + w.reinterpret_as_uint() + bd.reinterpret_as_uint(),
        w + 16,
        mx,
      )
      let left = a1r_gen(0x1E57U, 8, mx)
      let h1 : FixedArray[Int32] = FixedArray::make(390, 0)
      let h2 : FixedArray[Int32] = FixedArray::make(390, 0)
      for x in 0..<w {
        let mut s = bs + (if bd == 8 { src[4 + x] * 128 } else { 0 })
        for i in 0..<7 {
          let idx = x + i - 3
          let v = if idx < 0 {
            left[4 + idx]
          } else if idx >= w {
            src[4 + w - 1]
          } else {
            src[4 + idx]
          }
          s += v * fh[i]
        }
        h1[x] = av1v_iclip((s + roh) >> rbh, 0, cm)
      }
      av1_lr_wiener_h_v128(h2, 0, Some(left), 0, src, 4, fh, w, 1, bd)
      assert_eq(h2, h1)

      // Vertical combine
      let hor = a1r_gen(0x564552U + w.reinterpret_as_uint(), 6 * 390, cm)
      let row6 = a1r_gen(0x5236U, 390, cm)
      let ptrs : FixedArray[Int32] = [0, 1, 2, 3, 4, 5, 0]
      let p1 : FixedArray[Int32] = FixedArray::make(w + 4, 0)
      let p2 : FixedArray[Int32] = FixedArray::make(w + 4, 0)
      let rbv = if bd == 12 { 9 } else { 11 }
      let rov = 1 << (rbv - 1)
      let ro = 1 << (bd + rbv - 1)
      for i in 0..<w {
        let mut s = -ro
        for k in 0..<6 {
          s += hor[ptrs[k] * 390 + i] * fv[k]
        }
        s += row6[i] * fv[6]
        p1[2 + i] = av1v_iclip((s + rov) >> rbv, 0, mx)
      }
      av1_lr_wiener_v_row_v128(p2, 2, hor, ptrs, row6, 0, fv, w, bd)
      assert_eq(p2, p1)
    }
  }
}

///|
/// Independent AOM AV1 spec golden vectors (`.scratch/av1_spec_golden.c`).
test "av1_dsp v128: AOM AV1 spec golden CDEF and Wiener vectors" {
  // CDEF: (bd, dir, pri_base, sec_base, damping_base, golden 8x8)
  let cdef_cases : Array[(Int32, Int32, Int32, Int32, Int32, Array[Int32])] = [
    (
      8,
      2,
      8,
      2,
      5,
      [
        107, 118, 129, 125, 136, 147, 143, 151, 119, 115, 126, 137, 133, 144, 155,
        151, 119, 127, 123, 134, 145, 141, 152, 163, 131, 127, 135, 131, 142, 153,
        149, 160, 128, 139, 135, 143, 139, 150, 161, 157, 125, 136, 147, 143, 151,
        147, 158, 169, 137, 133, 144, 155, 151, 159, 155, 166, 134, 145, 141, 152,
        163, 159, 167, 163,
      ],
    ),
    (
      8,
      5,
      12,
      0,
      5,
      [
        108, 118, 128, 126, 136, 146, 144, 150, 118, 116, 126, 136, 134, 144, 154,
        152, 120, 126, 124, 134, 144, 142, 152, 162, 130, 128, 134, 132, 142, 152,
        150, 160, 128, 138, 136, 142, 140, 150, 160, 158, 126, 136, 146, 144, 150,
        148, 158, 168, 136, 134, 144, 154, 152, 158, 156, 166, 134, 144, 142, 152,
        162, 160, 166, 164,
      ],
    ),
    (
      8,
      0,
      0,
      4,
      4,
      [
        105, 118, 131, 123, 136, 149, 141, 153, 121, 113, 126, 139, 131, 144, 157,
        149, 117, 129, 121, 134, 147, 139, 152, 165, 133, 125, 137, 129, 142, 155,
        147, 160, 128, 141, 133, 145, 137, 150, 163, 155, 123, 136, 149, 141, 153,
        145, 158, 171, 139, 131, 144, 157, 149, 161, 153, 166, 134, 147, 139, 152,
        165, 157, 169, 161,
      ],
    ),
    (
      8,
      7,
      15,
      4,
      6,
      [
        113, 118, 126, 128, 136, 141, 146, 148, 116, 121, 126, 134, 136, 144, 149,
        154, 122, 124, 129, 134, 142, 144, 152, 157, 125, 130, 132, 137, 142, 150,
        152, 160, 128, 133, 138, 140, 145, 150, 158, 160, 128, 136, 141, 146, 148,
        153, 158, 166, 134, 136, 144, 149, 154, 156, 161, 166, 134, 142, 144, 152,
        157, 162, 164, 169,
      ],
    ),
    (
      10,
      2,
      8,
      2,
      5,
      [
        426, 473, 518, 498, 543, 590, 571, 605, 477, 458, 505, 550, 530, 575, 622,
        603, 475, 509, 490, 537, 582, 562, 607, 654, 526, 507, 541, 522, 569, 614,
        594, 639, 511, 558, 539, 573, 554, 601, 646, 626, 498, 543, 590, 571, 605,
        586, 633, 678, 550, 530, 575, 622, 603, 637, 618, 665, 537, 582, 562, 607,
        654, 635, 669, 650,
      ],
    ),
    (
      10,
      5,
      12,
      0,
      5,
      [
        431, 472, 513, 503, 544, 585, 575, 601, 473, 463, 504, 545, 535, 576, 617,
        607, 479, 505, 495, 536, 577, 567, 608, 649, 521, 511, 537, 527, 568, 609,
        599, 640, 512, 553, 543, 569, 559, 600, 641, 631, 503, 544, 585, 575, 601,
        591, 632, 673, 545, 535, 576, 617, 607, 633, 623, 664, 536, 577, 567, 608,
        649, 639, 665, 655,
      ],
    ),
    (
      10,
      0,
      0,
      4,
      4,
      [
        418, 472, 526, 490, 544, 598, 562, 614, 486, 450, 504, 558, 522, 576, 630,
        594, 466, 518, 482, 536, 590, 554, 608, 662, 534, 498, 550, 514, 568, 622,
        586, 640, 512, 566, 530, 582, 546, 600, 654, 618, 490, 544, 598, 562, 614,
        578, 632, 686, 558, 522, 576, 630, 594, 646, 610, 664, 536, 590, 554, 608,
        662, 626, 678, 642,
      ],
    ),
    (
      10,
      7,
      15,
      4,
      6,
      [
        449, 472, 507, 509, 544, 567, 581, 595, 467, 481, 504, 539, 541, 576, 599,
        613, 485, 499, 513, 536, 571, 573, 608, 631, 503, 517, 531, 545, 568, 603,
        605, 640, 512, 535, 549, 563, 577, 600, 635, 637, 509, 544, 567, 581, 595,
        609, 632, 667, 539, 541, 576, 599, 613, 627, 641, 664, 536, 571, 573, 608,
        631, 645, 659, 673,
      ],
    ),
    (
      12,
      2,
      8,
      2,
      5,
      [
        1706, 1891, 2070, 1994, 2173, 2358, 2283, 2421, 1909, 1834, 2019, 2198, 2122,
        2301, 2486, 2411, 1899, 2037, 1962, 2147, 2326, 2250, 2429, 2614, 2102, 2027,
        2165, 2090, 2275, 2454, 2378, 2557, 2045, 2230, 2155, 2293, 2218, 2403, 2582,
        2506, 1994, 2173, 2358, 2283, 2421, 2346, 2531, 2710, 2198, 2122, 2301, 2486,
        2411, 2549, 2474, 2659, 2147, 2326, 2250, 2429, 2614, 2539, 2677, 2602,
      ],
    ),
    (
      12,
      5,
      12,
      0,
      5,
      [
        1725, 1888, 2051, 2013, 2176, 2339, 2301, 2403, 1891, 1853, 2016, 2179, 2141,
        2304, 2467, 2429, 1917, 2019, 1981, 2144, 2307, 2269, 2432, 2595, 2083, 2045,
        2147, 2109, 2272, 2435, 2397, 2560, 2048, 2211, 2173, 2275, 2237, 2400, 2563,
        2525, 2013, 2176, 2339, 2301, 2403, 2365, 2528, 2691, 2179, 2141, 2304, 2467,
        2429, 2531, 2493, 2656, 2144, 2307, 2269, 2432, 2595, 2557, 2659, 2621,
      ],
    ),
    (
      12,
      0,
      0,
      4,
      4,
      [
        1672, 1888, 2104, 1960, 2176, 2392, 2249, 2455, 1943, 1800, 2016, 2232, 2088,
        2304, 2520, 2377, 1865, 2071, 1928, 2144, 2360, 2216, 2432, 2648, 2136, 1993,
        2199, 2056, 2272, 2488, 2344, 2560, 2048, 2264, 2121, 2327, 2184, 2400, 2616,
        2472, 1960, 2176, 2392, 2249, 2455, 2312, 2528, 2744, 2232, 2088, 2304, 2520,
        2377, 2583, 2440, 2656, 2144, 2360, 2216, 2432, 2648, 2505, 2711, 2568,
      ],
    ),
    (
      12,
      7,
      15,
      4,
      6,
      [
        1796, 1888, 2029, 2035, 2176, 2268, 2323, 2381, 1869, 1924, 2016, 2157, 2163,
        2304, 2396, 2451, 1939, 1997, 2052, 2144, 2285, 2291, 2432, 2524, 2012, 2067,
        2125, 2180, 2272, 2413, 2419, 2560, 2048, 2140, 2195, 2253, 2308, 2400, 2541,
        2547, 2035, 2176, 2268, 2323, 2381, 2436, 2528, 2669, 2157, 2163, 2304, 2396,
        2451, 2509, 2564, 2656, 2144, 2285, 2291, 2432, 2524, 2579, 2637, 2692,
      ],
    ),
  ]
  for item in cdef_cases {
    let (bd, dir, pri_b, sec_b, damp_b, golden) = item
    let sh = bd - 8
    let mx = (1 << bd) - 1
    let pri = pri_b << sh
    let sec = sec_b << sh
    let damp = damp_b + sh
    let floor_log2 = fn(v : Int32) -> Int32 {
      let mut x = v
      let mut r = 0
      while x > 1 {
        x = x >> 1
        r += 1
      }
      r
    }
    let pri_shift = if pri == 0 {
      0
    } else {
      let s = damp - floor_log2(pri)
      if s < 0 {
        0
      } else {
        s
      }
    }
    let sec_shift = if sec == 0 {
      0
    } else {
      let s = damp - floor_log2(sec)
      if s < 0 {
        0
      } else {
        s
      }
    }
    let pri_tap = 4 - ((pri >> sh) & 1)
    let tmp : FixedArray[Int32] = FixedArray::makei(144, i => {
      let x = i % 12
      let y = i / 12
      ((100 + x * 5 + y * 3 + (((x * 3 + y * 5) & 7) - 4) * 3) * (1 << sh)) & mx
    })
    let snap : FixedArray[Int32] = FixedArray::make(16 * 16, 0)
    for y in 0..<8 {
      for x in 0..<8 {
        snap[(2 + y) * 16 + 2 + x] = tmp[(y + 2) * 12 + (x + 2)]
      }
    }
    let dst : FixedArray[Int32] = FixedArray::make(16 * 16, 0)
    av1_cdef_filter_core_v128(
      tmp, snap, dst, 2, 2, 16, 8, 8, pri, sec, pri_tap, pri_shift, sec_shift, dir,
      mx,
    )
    let got = Array::makei(64, i => dst[(2 + i / 8) * 16 + 2 + i % 8])
    assert_eq(got, golden)
  }

  // Wiener H & V: (bd, golden H, golden V)
  let fh : FixedArray[Int32] = [3, -7, 15, 106, 15, -7, 3]
  let fv : FixedArray[Int32] = [-2, 6, -18, 156, -18, 6, -2]
  let w_cases : Array[(Int32, Array[Int32], Array[Int32])] = [
    (
      8,
      [3219, 8191, 7321, 4960, 3648, 8191, 7840, 5824, 3808, 2422, 7993, 6666],
      [145, 112, 117, 127, 138, 143, 110, 115, 126, 136, 141, 147],
    ),
    (
      10,
      [
        9283, 11384, 15017, 17568, 21616, 22848, 12432, 13664, 17328, 20918, 22249,
        11562,
      ],
      [529, 496, 501, 511, 522, 527, 494, 499, 510, 520, 525, 531],
    ),
    (
      12,
      [
        8465, 8990, 9898, 10632, 11420, 12208, 12996, 13784, 14572, 15342, 16154,
        16874,
      ],
      [2115, 1983, 2003, 2046, 2088, 2108, 1976, 1997, 2039, 2081, 2099, 2126],
    ),
  ]
  for item in w_cases {
    let (bd, g_h, g_v) = item
    let mx = (1 << bd) - 1
    let rbh = if bd == 12 { 5 } else { 3 }
    let hmax = (1 << (bd + 1 + 7 - rbh)) - 1
    let src : FixedArray[Int32] = FixedArray::makei(16, i => (i * 197 + 19) & mx)
    let left : FixedArray[Int32] = FixedArray::makei(8, i => (i * 131 + 7) & mx)
    let hor : FixedArray[Int32] = FixedArray::make(390, 0)
    av1_lr_wiener_h_v128(hor, 0, Some(left), 0, src, 0, fh, 12, 1, bd)
    let got_h = Array::makei(12, i => hor[i])
    assert_eq(got_h, g_h)

    let hrows : FixedArray[Int32] = FixedArray::make(6 * 390, 0)
    let row6 : FixedArray[Int32] = FixedArray::make(390, 0)
    for r in 0..<6 {
      for x in 0..<12 {
        hrows[r * 390 + x] = hmax / 2 + (((r * 313 + x * 97 + 41) & 511) - 256)
      }
    }
    for x in 0..<12 {
      row6[x] = hmax / 2 + (((6 * 313 + x * 97 + 41) & 511) - 256)
    }
    let ptrs : FixedArray[Int32] = [0, 1, 2, 3, 4, 5, 0]
    let out_v : FixedArray[Int32] = FixedArray::make(16, 0)
    av1_lr_wiener_v_row_v128(out_v, 2, hrows, ptrs, row6, 0, fv, 12, bd)
    let got_v = Array::makei(12, i => out_v[2 + i])
    assert_eq(got_v, g_v)
  }
}
