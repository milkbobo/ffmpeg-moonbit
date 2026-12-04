///|
fn hsr_clip(v : Int32, max_val : Int32) -> Int32 {
  if v < 0 { 0 } else if v > max_val { max_val } else { v }
}

///|
fn hsr_cmp(a : Int32, b : Int32) -> Int32 {
  if a > b { 1 } else if a < b { -1 } else { 0 }
}

///|
test "hevc_sao v128: band and all 4 edge classes bit-exact for 8/10/12-bit" {
  let edge_idx : FixedArray[Int32] = [1, 2, 0, 3, 4]
  let pos : FixedArray[Int32] = [-1, 0, 1, 0, 0, -1, 0, 1, -1, -1, 1, 1, 1, -1, -1, 1]
  for bd in [8, 10, 12] {
    let max_val = (1 << bd) - 1
    let pw = 19
    let ph = 15
    let src = Array::make(pw * ph, 0)
    let mut s = 0x5A0U + bd.reinterpret_as_uint()
    for i = 0; i < src.length(); i = i + 1 {
      s = s * 1664525U + 1013904223U
      src[i] = ((s >> 16) & max_val.reinterpret_as_uint()).reinterpret_as_int()
    }
    // Band filter
    let table = Array::make(32, 0)
    table[5] = 7
    table[6] = -11
    table[7] = 15
    table[8] = -3
    let d1 = Array::makei(src.length(), i => src[i])
    let d2 = Array::makei(src.length(), i => src[i])
    let shift = bd - 5
    for y in 0..<13 {
      for x in 0..<17 {
        let idx = (1 + y) * pw + (1 + x)
        d1[idx] = hsr_clip(src[idx] + table[(src[idx] >> shift) & 31], max_val)
      }
    }
    hevc_sao_band_v128(d2, src, pw, 1, 1, 17, 13, table, shift, max_val)
    assert_eq(d2, d1)

    // Edge filter across all 4 EO classes and boundary positions
    let offs : Array[Int32] = [0, 9, 4, -5, -13]
    for eo in 0..<4 {
      let dx0 = pos[eo * 4]
      let dy0 = pos[eo * 4 + 1]
      let dx1 = pos[eo * 4 + 2]
      let dy1 = pos[eo * 4 + 3]
      for x0 in [0, 3] {
        for y0 in [0, 2] {
          let w = pw - x0
          let h = ph - y0
          let e1 = Array::makei(src.length(), i => src[i])
          let e2 = Array::makei(src.length(), i => src[i])
          for y in 0..<h {
            for x in 0..<w {
              let px = x0 + x
              let pyi = y0 + y
              let idx = pyi * pw + px
              let v = src[idx]
              let nx0 = px + dx0
              let ny0 = pyi + dy0
              let n0 = if nx0 < 0 || nx0 >= pw || ny0 < 0 || ny0 >= ph { v } else { src[ny0 * pw + nx0] }
              let nx1 = px + dx1
              let ny1 = pyi + dy1
              let n1 = if nx1 < 0 || nx1 >= pw || ny1 < 0 || ny1 >= ph { v } else { src[ny1 * pw + nx1] }
              let oi = edge_idx[2 + hsr_cmp(v, n0) + hsr_cmp(v, n1)]
              e1[idx] = hsr_clip(v + offs[oi], max_val)
            }
          }
          hevc_sao_edge_v128(e2, src, pw, pw, ph, x0, y0, w, h, dx0, dy0, dx1, dy1, offs, 0, max_val)
          assert_eq(e2, e1)
        }
      }
    }
  }
}
