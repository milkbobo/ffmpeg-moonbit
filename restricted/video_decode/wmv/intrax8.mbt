///|
/// MoonBit port of FFmpeg 9.0.3 `libavcodec/intrax8.c` and
/// `libavcodec/intrax8dsp.c`: the WMV2 IntraX8 ("j_type") I-frame subdecoder.
///
/// Original FFmpeg code is LGPL-2.1-or-later:
/// Copyright (c) 2001 Fabrice Bellard,
/// Copyright (c) 2002-2013 Michael Niedermayer <michaelni@gmx.at>
/// and Copyright (c) 2002 The FFmpeg Project.
/// This port keeps the same license and notices.

///|
let x8_area1 = 0

///|
let x8_area2 = 8

///|
let x8_area3 = 16

///|
let x8_area4 = 17

///|
let x8_area5 = 25

///|
let x8_area6 = 33

///|
let x8_idct_w0 = 2048

///|
let x8_idct_w1 = 2841

///|
let x8_idct_w2 = 2676

///|
let x8_idct_w3 = 2408

let x8_idct_w5 = 1609

///|
let x8_idct_w6 = 1108

///|
let x8_idct_w7 = 565

///|
fn x8_i16(v : Int) -> Int {
  (v << 16) >> 16
}

///|
fn x8_abs(v : Int) -> Int {
  if v < 0 {
    -v
  } else {
    v
  }
}

///|
fn x8_min(a : Int, b : Int) -> Int {
  if a < b {
    a
  } else {
    b
  }
}

///|
fn x8_clip_uint8(v : Int) -> Int {
  if v < 0 {
    0
  } else if v > 255 {
    255
  } else {
    v
  }
}

///|
priv struct X8Tables {
  ac : Array[Array[Array[WmvVlc]]]
  dc : Array[Array[WmvVlc]]
  orient_high : Array[WmvVlc]
  orient_low : Array[WmvVlc]
}

///|
fn x8_vlc_from_pairs(pairs : Array[Int], count : Int) -> WmvVlc {
  let lens : Array[Int] = Array::make(count, 0)
  let symbols : Array[Int] = Array::make(count, 0)
  for i in 0..<count {
    symbols[i] = pairs[i * 2]
    lens[i] = pairs[i * 2 + 1]
  }
  wmv_vlc_from_lengths(lens, symbols, count)
}

///|
fn X8Tables::new() -> X8Tables {
  let ac : Array[Array[Array[WmvVlc]]] = []
  for i in 0..<2 {
    let groups : Array[Array[WmvVlc]] = []
    for j in 0..<2 {
      let tables : Array[WmvVlc] = []
      for k in 0..<8 {
        tables.push(x8_vlc_from_pairs(x8_ac_list[i][j][k], 77))
      }
      groups.push(tables)
    }
    ac.push(groups)
  }
  let dc : Array[Array[WmvVlc]] = []
  for i in 0..<2 {
    let tables : Array[WmvVlc] = []
    for k in 0..<8 {
      tables.push(x8_vlc_from_pairs(x8_dc_list[i][k], 34))
    }
    dc.push(tables)
  }
  let oh : Array[WmvVlc] = []
  for i in 0..<2 {
    oh.push(x8_vlc_from_pairs(x8_orient_high_list[i], 12))
  }
  let ol : Array[WmvVlc] = []
  for i in 0..<4 {
    ol.push(x8_vlc_from_pairs(x8_orient_low_list[i], 12))
  }
  { ac, dc, orient_high: oh, orient_low: ol }
}

///|
priv struct X8State {
  tables : X8Tables
  mb_width : Int
  mb_height : Int
  prediction : Array[Int]
  selected_ac : Array[Int]
  selected_dc : Array[Int]
  mut selected_orient : Int
  block : Array[Int32]
  scratch : Array[Int]
  mut use_quant_matrix : Bool
  mut quant : Int
  mut dquant : Int
  mut qsum : Int
  mut quant_dc_chroma : Int
  mut divide_quant_dc_luma : Int
  mut divide_quant_dc_chroma : Int
  dest : Array[Int]
  mut edges : Int
  mut flat_dc : Bool
  mut predicted_dc : Int
  mut raw_orient : Int
  mut chroma_orient : Int
  mut orient : Int
  mut est_run : Int
  mut mb_x : Int
  mut mb_y : Int
}

///|
fn X8State::new(mb_width : Int, mb_height : Int) -> X8State {
  {
    tables: X8Tables::new(),
    mb_width,
    mb_height,
    prediction: Array::make(mb_width * 4, 0),
    selected_ac: [-1, -1, -1, -1],
    selected_dc: [-1, -1, -1],
    selected_orient: -1,
    block: Array::make(64, 0),
    scratch: Array::make(42, 0),
    use_quant_matrix: false,
    quant: 1,
    dquant: 2,
    qsum: 1,
    quant_dc_chroma: 1,
    divide_quant_dc_luma: 0,
    divide_quant_dc_chroma: 0,
    dest: [0, 0, 0],
    edges: 0,
    flat_dc: false,
    predicted_dc: 0,
    raw_orient: 0,
    chroma_orient: 0,
    orient: 0,
    est_run: 0,
    mb_x: 0,
    mb_y: 0,
  }
}

///|
fn X8State::reset_tables(self : X8State) -> Unit {
  for i in 0..<4 {
    self.selected_ac[i] = -1
  }
  for i in 0..<3 {
    self.selected_dc[i] = -1
  }
  self.selected_orient = -1
}

///|
fn x8_select_ac_table(state : X8State, gb : WmvBits, mode : Int) -> Unit {
  if state.selected_ac[mode] < 0 {
    state.selected_ac[mode] = gb.bits(3)
  }
}

///|
fn x8_ac_table(state : X8State, mode : Int) -> WmvVlc {
  let low = if state.quant < 13 {
    1
  } else {
    0
  }
  state.tables.ac[low][mode >> 1][state.selected_ac[mode]]
}

///|
fn x8_get_orient_vlc(state : X8State, gb : WmvBits) -> Int {
  if state.selected_orient < 0 {
    let nbits = 1 + (if state.quant < 13 {
      1
    } else {
      0
    })
    state.selected_orient = gb.bits(nbits)
  }
  if state.quant < 13 {
    gb.vlc(state.tables.orient_low[state.selected_orient])
  } else {
    gb.vlc(state.tables.orient_high[state.selected_orient])
  }
}

///|
fn x8_get_ac_rlf(
  state : X8State,
  gb : WmvBits,
  mode : Int,
) -> (Int, Int, Int) {
  x8_select_ac_table(state, gb, mode)
  let i0 = gb.vlc(x8_ac_table(state, mode))
  if i0 < 46 {
    if i0 < 0 {
      return (64, 64, 64)
    }
    let end_flag = if i0 > 22 {
      1
    } else {
      0
    }
    let i = i0 - 23 * end_flag
    let l = (0xE50000 >> (i & 0x1E)) & 3
    let mask = 0x01030F >> (l << 3)
    let run = i & mask
    (run, l, end_flag)
  } else if i0 < 73 {
    let idx = i0 - 46
    let sm = x8_ac_decode_table[idx]
    let eb = sm & 0xF
    let e = gb.bits(eb)
    let sm2 = sm >> 8
    let mask = sm2 & 0xFF
    let sm3 = sm2 >> 8
    let run = (sm3 & 0xFF) + (e & mask)
    let level = (sm3 >> 8) + (e & (0xFF ^ mask))
    let end_flag = if idx > (58 - 46) {
      1
    } else {
      0
    }
    (run, level, end_flag)
  } else if i0 < 75 {
    let end_flag = if (i0 & 1) == 0 {
      1
    } else {
      0
    }
    let e = gb.bits(5)
    let run = x8_crazy_mix_runlevel[e] >> 4
    let level = x8_crazy_mix_runlevel[e] & 0x0F
    (run, level, end_flag)
  } else {
    let level = gb.bits(7 - 3 * (i0 & 1))
    let run = gb.bits(6)
    let end_flag = gb.bit()
    (run, level, end_flag)
  }
}

///|
fn x8_get_dc_rlf(
  state : X8State,
  gb : WmvBits,
  mode : Int,
) -> (Int, Bool, Bool) {
  if state.selected_dc[mode] < 0 {
    state.selected_dc[mode] = gb.bits(3)
  }
  let low = if state.quant < 13 {
    1
  } else {
    0
  }
  let i0 = gb.vlc(state.tables.dc[low][state.selected_dc[mode]])
  if i0 < 0 {
    return (0, false, false)
  }
  let end_flag = i0 > 16
  let i = i0 - (if end_flag {
    17
  } else {
    0
  })
  if i <= 0 {
    return (0, end_flag, true)
  }
  let mut c = (i + 1) >> 1
  if c > 1 {
    c -= 1
  }
  let e = gb.bits(c)
  let v = x8_dc_index_offset[i] + (e >> 1)
  let level = if (e & 1) != 0 {
    -v
  } else {
    v
  }
  (level, end_flag, true)
}

///|
fn x8_plane_at(
  y : Array[Int32],
  u : Array[Int32],
  v : Array[Int32],
  chroma : Int,
) -> Array[Int32] {
  if chroma == 0 {
    y
  } else if chroma == 1 {
    u
  } else {
    v
  }
}

///|
fn x8_stride_at(y_stride : Int, c_stride : Int, chroma : Int) -> Int {
  if chroma == 0 {
    y_stride
  } else {
    c_stride
  }
}

///|
fn x8_setup_spatial_compensation(
  plane : Array[Int32],
  off : Int,
  stride : Int,
  scratch : Array[Int],
  edges : Int,
) -> (Int, Int) {
  if (edges & 3) == 3 {
    for i in 0..<41 {
      scratch[i] = 0x80
    }
    return (0, 0x80 * (8 + 1 + 8 + 2))
  }
  let mut min_pix = 256
  let mut max_pix = -1
  let mut sum = 0
  let mut c = 0
  if (edges & 1) == 0 {
    for k in 0..<8 {
      let i = 7 - k
      let c1 = plane[off + k * stride - 2].to_int()
      scratch[x8_area1 + i] = c1
      c = plane[off + k * stride - 1].to_int()
      sum += c
      if c < min_pix {
        min_pix = c
      }
      if c > max_pix {
        max_pix = c
      }
      scratch[x8_area2 + i] = c
    }
  }
  if (edges & 2) == 0 {
    for i in 0..<8 {
      c = plane[off - stride + i].to_int()
      sum += c
      if c < min_pix {
        min_pix = c
      }
      if c > max_pix {
        max_pix = c
      }
    }
    if (edges & 4) != 0 {
      for i in 0..<8 {
        scratch[x8_area5 + i] = c
      }
      for i in 0..<8 {
        scratch[x8_area4 + i] = plane[off - stride + i].to_int()
      }
    } else {
      for i in 0..<16 {
        scratch[x8_area4 + i] = plane[off - stride + i].to_int()
      }
    }
    for i in 0..<8 {
      scratch[x8_area6 + i] = plane[off - 2 * stride + i].to_int()
    }
  }
  if (edges & 3) != 0 {
    let avg = (sum + 4) >> 3
    if (edges & 1) != 0 {
      for i in 0..<17 {
        scratch[x8_area1 + i] = avg
      }
    } else {
      for i in 0..<25 {
        scratch[x8_area3 + i] = avg
      }
    }
    sum += avg * 9
  } else {
    c = plane[off - 1 - stride].to_int()
    scratch[x8_area3] = c
    sum += c
  }
  let range = max_pix - min_pix
  sum += scratch[x8_area5] + scratch[x8_area5 + 1]
  (range, sum)
}

///|
fn x8_spatial_0(
  scratch : Array[Int],
  plane : Array[Int32],
  off : Int,
  stride : Int,
) -> Unit {
  let left0 = Array::make(8, 0)
  let left1 = Array::make(8, 0)
  let top0 = Array::make(8, 0)
  let top1 = Array::make(8, 0)
  for i in 0..<8 {
    let a = scratch[x8_area2 + 7 - i] << 4
    for j in 0..<8 {
      let p = x8_abs(i - j)
      let sh = p >> 1
      if (p & 1) == 0 {
        left0[j] = (left0[j] + (a >> sh)) & 0xFFFF
      } else {
        left1[j] = (left1[j] + (a >> sh)) & 0xFFFF
      }
    }
  }
  for i in 0..<8 {
    let a = scratch[x8_area4 + i] << 4
    for j in 0..<8 {
      let p = x8_abs(i - j)
      let sh = p >> 1
      if (p & 1) == 0 {
        top0[j] = (top0[j] + (a >> sh)) & 0xFFFF
      } else {
        top1[j] = (top1[j] + (a >> sh)) & 0xFFFF
      }
    }
  }
  for i in 8..<10 {
    let a = scratch[x8_area4 + i] << 4
    for j in 5..<8 {
      let p = x8_abs(i - j)
      let sh = p >> 1
      if (p & 1) == 0 {
        top0[j] = (top0[j] + (a >> sh)) & 0xFFFF
      } else {
        top1[j] = (top1[j] + (a >> sh)) & 0xFFFF
      }
    }
  }
  for i in 10..<12 {
    let a = scratch[x8_area4 + i] << 4
    for j in 7..<8 {
      let p = x8_abs(i - j)
      let sh = p >> 1
      if (p & 1) == 0 {
        top0[j] = (top0[j] + (a >> sh)) & 0xFFFF
      } else {
        top1[j] = (top1[j] + (a >> sh)) & 0xFFFF
      }
    }
  }
  for i in 0..<8 {
    top0[i] = (top0[i] + ((top1[i] * 181 + 128) >> 8)) & 0xFFFF
    left0[i] = (left0[i] + ((left1[i] * 181 + 128) >> 8)) & 0xFFFF
  }
  for y in 0..<8 {
    let row = off + y * stride
    for x in 0..<8 {
      let v = (top0[x] * x8_zero_prediction_weights[y * 16 + x * 2] +
        left0[y] * x8_zero_prediction_weights[y * 16 + x * 2 + 1] +
        0x8000) >>
        16
      plane[row + x] = v & 0xFF
    }
  }
}

///|
fn x8_spatial_compensation(
  orient : Int,
  scratch : Array[Int],
  plane : Array[Int32],
  off : Int,
  stride : Int,
) -> Unit {
  if orient == 0 {
    x8_spatial_0(scratch, plane, off, stride)
  } else if orient == 1 {
    for y in 0..<8 {
      for x in 0..<8 {
        plane[off + y * stride + x] = scratch[x8_area4 +
        x8_min(2 * y + x + 2, 15)]
      }
    }
  } else if orient == 2 {
    for y in 0..<8 {
      let s = x8_area4 + 1 + y
      for x in 0..<8 {
        plane[off + y * stride + x] = scratch[s + x]
      }
    }
  } else if orient == 3 {
    for y in 0..<8 {
      let s = x8_area4 + ((y + 1) >> 1)
      for x in 0..<8 {
        plane[off + y * stride + x] = scratch[s + x]
      }
    }
  } else if orient == 4 {
    for y in 0..<8 {
      for x in 0..<8 {
        plane[off + y * stride + x] = (scratch[x8_area4 + x] +
          scratch[x8_area6 + x] +
          1) >>
          1
      }
    }
  } else if orient == 5 {
    for y in 0..<8 {
      for x in 0..<8 {
        if 2 * x - y < 0 {
          plane[off + y * stride + x] = scratch[x8_area2 + 9 + 2 * x - y]
        } else {
          plane[off + y * stride + x] = scratch[x8_area4 + x - ((y + 1) >> 1)]
        }
      }
    }
  } else if orient == 6 {
    for y in 0..<8 {
      let s = x8_area3 - y
      for x in 0..<8 {
        plane[off + y * stride + x] = scratch[s + x]
      }
    }
  } else if orient == 7 {
    for y in 0..<8 {
      for x in 0..<8 {
        if x - 2 * y > 0 {
          plane[off + y * stride + x] = (scratch[x8_area3 - 1 + x - 2 * y] +
            scratch[x8_area3 + x - 2 * y] +
            1) >>
            1
        } else {
          plane[off + y * stride + x] = scratch[x8_area2 + 8 - y + (x >> 1)]
        }
      }
    }
  } else if orient == 8 {
    for y in 0..<8 {
      for x in 0..<8 {
        plane[off + y * stride + x] = (scratch[x8_area1 + 7 - y] +
          scratch[x8_area2 + 7 - y] +
          1) >>
          1
      }
    }
  } else if orient == 9 {
    for y in 0..<8 {
      for x in 0..<8 {
        plane[off + y * stride + x] = scratch[x8_area2 +
        6 -
        x8_min(x + y, 6)]
      }
    }
  } else if orient == 10 {
    for y in 0..<8 {
      for x in 0..<8 {
        plane[off + y * stride + x] = (scratch[x8_area2 + 7 - y] * (8 - x) +
          scratch[x8_area4 + x] * x +
          4) >>
          3
      }
    }
  } else {
    for y in 0..<8 {
      for x in 0..<8 {
        plane[off + y * stride + x] = (scratch[x8_area2 + 7 - y] * y +
          scratch[x8_area4 + x] * (8 - y) +
          4) >>
          3
      }
    }
  }
}

///|
fn x8_put_solidcolor(
  pix : Int,
  plane : Array[Int32],
  off : Int,
  stride : Int,
) -> Unit {
  let p = x8_clip_uint8(pix)
  for y in 0..<8 {
    for x in 0..<8 {
      plane[off + y * stride + x] = p
    }
  }
}

///|
fn x8_loop_filter(
  plane : Array[Int32],
  base : Int,
  a_stride : Int,
  b_stride : Int,
  quant : Int,
) -> Unit {
  let ql = (quant + 10) >> 3
  let mut ptr = base
  for _ in 0..<8 {
    let p0 = plane[ptr - 5 * a_stride].to_int()
    let p1 = plane[ptr - 4 * a_stride].to_int()
    let p2 = plane[ptr - 3 * a_stride].to_int()
    let p3 = plane[ptr - 2 * a_stride].to_int()
    let p4 = plane[ptr - 1 * a_stride].to_int()
    let p5 = plane[ptr].to_int()
    let p6 = plane[ptr + 1 * a_stride].to_int()
    let p7 = plane[ptr + 2 * a_stride].to_int()
    let p8 = plane[ptr + 3 * a_stride].to_int()
    let p9 = plane[ptr + 4 * a_stride].to_int()
    let mut t = (if x8_abs(p1 - p2) <= ql {
      1
    } else {
      0
    }) + (if x8_abs(p2 - p3) <= ql {
      1
    } else {
      0
    }) + (if x8_abs(p3 - p4) <= ql {
      1
    } else {
      0
    }) + (if x8_abs(p4 - p5) <= ql {
      1
    } else {
      0
    })
    let mut fast_done = false
    if t > 0 {
      t += (if x8_abs(p5 - p6) <= ql {
        1
      } else {
        0
      }) + (if x8_abs(p6 - p7) <= ql {
        1
      } else {
        0
      }) + (if x8_abs(p7 - p8) <= ql {
        1
      } else {
        0
      }) + (if x8_abs(p8 - p9) <= ql {
        1
      } else {
        0
      }) + (if x8_abs(p0 - p1) <= ql {
        1
      } else {
        0
      })
      if t >= 6 {
        let mut minv = p1
        let mut maxv = p1
        if p3 < minv {
          minv = p3
        }
        if p3 > maxv {
          maxv = p3
        }
        if p5 < minv {
          minv = p5
        }
        if p5 > maxv {
          maxv = p5
        }
        if p8 < minv {
          minv = p8
        }
        if p8 > maxv {
          maxv = p8
        }
        if maxv - minv < 2 * quant {
          if p2 < minv {
            minv = p2
          }
          if p2 > maxv {
            maxv = p2
          }
          if p4 < minv {
            minv = p4
          }
          if p4 > maxv {
            maxv = p4
          }
          if p6 < minv {
            minv = p6
          }
          if p6 > maxv {
            maxv = p6
          }
          if p7 < minv {
            minv = p7
          }
          if p7 > maxv {
            maxv = p7
          }
          if maxv - minv < 2 * quant {
            plane[ptr - 2 * a_stride] = (4 * p2 + 3 * p3 + 1 * p7 + 4) >> 3
            plane[ptr - 1 * a_stride] = (3 * p2 + 3 * p4 + 2 * p7 + 4) >> 3
            plane[ptr] = (2 * p2 + 3 * p5 + 3 * p7 + 4) >> 3
            plane[ptr + 1 * a_stride] = (1 * p2 + 3 * p6 + 4 * p7 + 4) >> 3
            fast_done = true
          }
        }
      }
    }
    if !fast_done {
      let x0 = (2 * p3 - 5 * p4 + 5 * p5 - 2 * p6 + 4) >> 3
      if x8_abs(x0) < quant {
        let x1 = (2 * p1 - 5 * p2 + 5 * p3 - 2 * p4 + 4) >> 3
        let x2 = (2 * p5 - 5 * p6 + 5 * p7 - 2 * p8 + 4) >> 3
        let xv = x8_abs(x0) - x8_min(x8_abs(x1), x8_abs(x2))
        let m0 = p4 - p5
        if xv > 0 && (m0 ^ x0) < 0 {
          let sign = if m0 < 0 {
            -1
          } else {
            0
          }
          let m_abs = if m0 < 0 {
            -m0
          } else {
            m0
          }
          let m = m_abs >> 1
          let mut x = (5 * xv) >> 3
          if x > m {
            x = m
          }
          x = (x ^ sign) - sign
          plane[ptr - a_stride] = (plane[ptr - a_stride].to_int() - x) & 0xFF
          plane[ptr] = (plane[ptr].to_int() + x) & 0xFF
        }
      }
    }
    ptr += b_stride
  }
}

///|
fn x8_update_predictions(state : X8State, orient : Int, est_run : Int) -> Unit {
  state.prediction[state.mb_x * 2 + (state.mb_y & 1)] = ((est_run << 2) +
    (if orient == 4 {
      1
    } else {
      0
    }) +
    (if orient == 8 {
      2
    } else {
      0
    })) &
    0xFF
}

///|
fn x8_get_prediction_chroma(state : X8State) -> Unit {
  let mut edges = 0
  if (state.mb_x >> 1) == 0 {
    edges = edges | 1
  }
  if (state.mb_y >> 1) == 0 {
    edges = edges | 2
  }
  if state.mb_x >= 2 * state.mb_width - 1 {
    edges = edges | 4
  }
  state.edges = edges
  state.raw_orient = 0
  if (edges & 3) != 0 {
    state.chroma_orient = 4 << ((0xCC >> edges) & 1)
  } else {
    state.chroma_orient = (state.prediction[2 * state.mb_x - 2] & 3) << 2
  }
}

///|
fn x8_get_prediction(state : X8State) -> Unit {
  let mut edges = 0
  if state.mb_x == 0 {
    edges = edges | 1
  }
  if state.mb_y == 0 {
    edges = edges | 2
  }
  if state.mb_x >= 2 * state.mb_width - 1 {
    edges = edges | 4
  }
  state.edges = edges
  let e3 = edges & 3
  if e3 == 1 {
    state.est_run = state.prediction[if (state.mb_y & 1) == 0 {
      1
    } else {
      0
    }] >> 2
    state.orient = 1
    return
  }
  if e3 == 2 {
    state.est_run = state.prediction[2 * state.mb_x - 2] >> 2
    state.orient = 2
    return
  }
  if e3 == 3 {
    state.est_run = 16
    state.orient = 0
    return
  }
  let odd = (state.mb_y & 1) == 1
  let by = if odd {
    0
  } else {
    1
  }
  let b = state.prediction[2 * state.mb_x + by]
  let a = state.prediction[2 * state.mb_x - 2 + (state.mb_y & 1)]
  let c = state.prediction[2 * state.mb_x - 2 + by]
  let mut er = x8_min(b, a)
  if (state.mb_x & state.mb_y) != 0 {
    er = x8_min(c, er)
  }
  state.est_run = er >> 2
  let aa = a & 3
  let bb = b & 3
  let cc = c & 3
  let ii = ((0xFFEAF4C4UL >> (2 * bb + 8 * aa)) & 3UL).to_int()
  if ii != 3 {
    state.orient = ii
  } else {
    let q = if state.quant > 12 {
      1
    } else {
      0
    }
    state.orient = ((0xFFEAD8UL >> (2 * cc + 8 * q)) & 3UL).to_int()
  }
}

///|
fn x8_setup_spatial_predictor(
  state : X8State,
  gb : WmvBits,
  chroma : Int,
  y : Array[Int32],
  u : Array[Int32],
  v : Array[Int32],
  y_stride : Int,
  c_stride : Int,
) -> Bool {
  let plane = x8_plane_at(y, u, v, chroma)
  let stride = x8_stride_at(y_stride, c_stride, chroma)
  let off = state.dest[chroma]
  let (range, sum0) = x8_setup_spatial_compensation(
    plane,
    off,
    stride,
    state.scratch,
    state.edges,
  )
  let mut sum = sum0
  let mut quant = state.quant
  if chroma != 0 {
    state.orient = state.chroma_orient
    quant = state.quant_dc_chroma
  } else {
    quant = state.quant
  }
  state.flat_dc = false
  if range < quant || range < 3 {
    state.orient = 0
    if range < 3 {
      state.flat_dc = true
      sum += 9
      state.predicted_dc = (sum * 6899) >> 17
    }
  }
  if chroma != 0 {
    return true
  }
  if range < 2 * state.quant {
    if (state.edges & 3) == 0 {
      if state.orient == 1 {
        state.orient = 11
      }
      if state.orient == 2 {
        state.orient = 10
      }
    } else {
      state.orient = 0
    }
    state.raw_orient = 0
  } else {
    let raw = x8_get_orient_vlc(state, gb)
    if raw < 0 || raw >= 12 {
      return false
    }
    state.raw_orient = raw
    if state.orient < 0 || state.orient >= 3 {
      return false
    }
    state.orient = x8_prediction_shift[state.orient][raw]
  }
  true
}

///|
fn x8_t(v : Int, dc_level : Int) -> Int {
  (v * dc_level + 0x8000) >> 16
}

///|
fn x8_block_sub(block : Array[Int32], idx : Int, t : Int) -> Unit {
  block[idx] = x8_i16(block[idx].to_int() - t)
}

///|
fn x8_block_add(block : Array[Int32], idx : Int, t : Int) -> Unit {
  block[idx] = x8_i16(block[idx].to_int() + t)
}

///|
fn x8_ac_compensation(state : X8State, direction : Int, dc_level : Int) -> Unit {
  let block = state.block
  if direction == 0 {
    let mut t = x8_t(3811, dc_level)
    x8_block_sub(block, 1, t)
    x8_block_sub(block, 8, t)
    t = x8_t(487, dc_level)
    x8_block_sub(block, 2, t)
    x8_block_sub(block, 16, t)
    t = x8_t(506, dc_level)
    x8_block_sub(block, 3, t)
    x8_block_sub(block, 24, t)
    t = x8_t(135, dc_level)
    x8_block_sub(block, 4, t)
    x8_block_sub(block, 32, t)
    x8_block_add(block, 10, t)
    x8_block_add(block, 17, t)
    x8_block_add(block, 11, t)
    x8_block_add(block, 25, t)
    t = x8_t(173, dc_level)
    x8_block_sub(block, 5, t)
    x8_block_sub(block, 40, t)
    t = x8_t(61, dc_level)
    x8_block_sub(block, 6, t)
    x8_block_sub(block, 48, t)
    x8_block_add(block, 13, t)
    x8_block_add(block, 41, t)
    t = x8_t(42, dc_level)
    x8_block_sub(block, 7, t)
    x8_block_sub(block, 56, t)
    x8_block_add(block, 12, t)
    x8_block_add(block, 33, t)
    x8_block_add(block, 36, t)
    t = x8_t(1084, dc_level)
    x8_block_add(block, 9, t)
  } else if direction == 1 {
    x8_block_sub(block, 8, x8_t(6269, dc_level))
    x8_block_sub(block, 24, x8_t(708, dc_level))
    x8_block_sub(block, 40, x8_t(172, dc_level))
    x8_block_sub(block, 56, x8_t(73, dc_level))
  } else if direction == 2 {
    x8_block_sub(block, 1, x8_t(6269, dc_level))
    x8_block_sub(block, 3, x8_t(708, dc_level))
    x8_block_sub(block, 5, x8_t(172, dc_level))
    x8_block_sub(block, 7, x8_t(73, dc_level))
  }
}

///|
fn x8_idct_row(block : Array[Int32], base : Int) -> Unit {
  let b0 = block[base].to_int()
  let b1 = block[base + 1].to_int()
  let b2 = block[base + 2].to_int()
  let b3 = block[base + 3].to_int()
  let b4 = block[base + 4].to_int()
  let b5 = block[base + 5].to_int()
  let b6 = block[base + 6].to_int()
  let b7 = block[base + 7].to_int()
  let a1 = x8_idct_w1 * b1 + x8_idct_w7 * b7
  let a7 = x8_idct_w7 * b1 - x8_idct_w1 * b7
  let a5 = x8_idct_w5 * b5 + x8_idct_w3 * b3
  let a3 = x8_idct_w3 * b5 - x8_idct_w5 * b3
  let a2 = x8_idct_w2 * b2 + x8_idct_w6 * b6
  let a6 = x8_idct_w6 * b2 - x8_idct_w2 * b6
  let a0 = x8_idct_w0 * b0 + x8_idct_w0 * b4
  let a4 = x8_idct_w0 * b0 - x8_idct_w0 * b4
  let s1 = (181 * (a1 - a5 + a7 - a3) + 128) >> 8
  let s2 = (181 * (a1 - a5 - a7 + a3) + 128) >> 8
  block[base] = x8_i16((a0 + a2 + a1 + a5 + (1 << 7)) >> 8)
  block[base + 1] = x8_i16((a4 + a6 + s1 + (1 << 7)) >> 8)
  block[base + 2] = x8_i16((a4 - a6 + s2 + (1 << 7)) >> 8)
  block[base + 3] = x8_i16((a0 - a2 + a7 + a3 + (1 << 7)) >> 8)
  block[base + 4] = x8_i16((a0 - a2 - a7 - a3 + (1 << 7)) >> 8)
  block[base + 5] = x8_i16((a4 - a6 - s2 + (1 << 7)) >> 8)
  block[base + 6] = x8_i16((a4 + a6 - s1 + (1 << 7)) >> 8)
  block[base + 7] = x8_i16((a0 + a2 - a1 - a5 + (1 << 7)) >> 8)
}

///|
fn x8_idct_col(block : Array[Int32], ci : Int) -> Unit {
  let b0 = block[ci].to_int()
  let b1 = block[ci + 8].to_int()
  let b2 = block[ci + 16].to_int()
  let b3 = block[ci + 24].to_int()
  let b4 = block[ci + 32].to_int()
  let b5 = block[ci + 40].to_int()
  let b6 = block[ci + 48].to_int()
  let b7 = block[ci + 56].to_int()
  let a1 = (x8_idct_w1 * b1 + x8_idct_w7 * b7 + 4) >> 3
  let a7 = (x8_idct_w7 * b1 - x8_idct_w1 * b7 + 4) >> 3
  let a5 = (x8_idct_w5 * b5 + x8_idct_w3 * b3 + 4) >> 3
  let a3 = (x8_idct_w3 * b5 - x8_idct_w5 * b3 + 4) >> 3
  let a2 = (x8_idct_w2 * b2 + x8_idct_w6 * b6 + 4) >> 3
  let a6 = (x8_idct_w6 * b2 - x8_idct_w2 * b6 + 4) >> 3
  let a0 = (x8_idct_w0 * b0 + x8_idct_w0 * b4) >> 3
  let a4 = (x8_idct_w0 * b0 - x8_idct_w0 * b4) >> 3
  let s1 = (181 * (a1 - a5 + a7 - a3) + 128) >> 8
  let s2 = (181 * (a1 - a5 - a7 + a3) + 128) >> 8
  block[ci] = x8_i16((a0 + a2 + a1 + a5 + (1 << 13)) >> 14)
  block[ci + 8] = x8_i16((a4 + a6 + s1 + (1 << 13)) >> 14)
  block[ci + 16] = x8_i16((a4 - a6 + s2 + (1 << 13)) >> 14)
  block[ci + 24] = x8_i16((a0 - a2 + a7 + a3 + (1 << 13)) >> 14)
  block[ci + 32] = x8_i16((a0 - a2 - a7 - a3 + (1 << 13)) >> 14)
  block[ci + 40] = x8_i16((a4 - a6 - s2 + (1 << 13)) >> 14)
  block[ci + 48] = x8_i16((a4 + a6 - s1 + (1 << 13)) >> 14)
  block[ci + 56] = x8_i16((a0 + a2 - a1 - a5 + (1 << 13)) >> 14)
}

///|
fn x8_idct_add(
  plane : Array[Int32],
  off : Int,
  stride : Int,
  block : Array[Int32],
) -> Unit {
  for i in 0..<8 {
    x8_idct_row(block, i * 8)
  }
  for i in 0..<8 {
    x8_idct_col(block, i)
  }
  for r in 0..<8 {
    for c in 0..<8 {
      let idx = off + r * stride + c
      plane[idx] = x8_clip_uint8(plane[idx].to_int() + block[r * 8 + c].to_int())
    }
  }
}

///|
fn x8_decode_intra_mb(
  state : X8State,
  gb : WmvBits,
  chroma : Int,
  y : Array[Int32],
  u : Array[Int32],
  v : Array[Int32],
  y_stride : Int,
  c_stride : Int,
  loop_filter : Bool,
) -> Bool {
  let plane = x8_plane_at(y, u, v, chroma)
  let stride = x8_stride_at(y_stride, c_stride, chroma)
  let off = state.dest[chroma]
  for i in 0..<64 {
    state.block[i] = 0
  }
  let dc_mode = if chroma != 0 {
    2
  } else if state.est_run != 0 {
    1
  } else {
    0
  }
  let (dc0, end_flag, ok) = x8_get_dc_rlf(state, gb, dc_mode)
  if !ok {
    return false
  }
  let mut n = 0
  let mut zeros_only = false
  let mut placed_solid = false
  if !end_flag {
    let mut use_qm = state.use_quant_matrix
    let mut ac_mode = 0
    let mut est_run = 0
    if chroma != 0 {
      ac_mode = 1
      est_run = 64
    } else {
      if state.raw_orient < 3 {
        use_qm = false
      }
      if state.raw_orient > 4 {
        ac_mode = 0
        est_run = 64
      } else if state.est_run > 1 {
        ac_mode = 2
        est_run = state.est_run
      } else {
        ac_mode = 3
        est_run = 64
      }
    }
    x8_select_ac_table(state, gb, ac_mode)
    let sel = (0x928548 >> (2 * state.orient)) & 3
    let scan : Array[Int] = if sel == 0 {
      x8_wmv1_scan0
    } else if sel == 1 {
      x8_wmv1_scan2
    } else {
      x8_wmv1_scan3
    }
    let mut pos = 0
    let mut done = false
    while !done {
      n += 1
      if n >= est_run {
        ac_mode = 3
        x8_select_ac_table(state, gb, 3)
      }
      let (run, level0, final2) = x8_get_ac_rlf(state, gb, ac_mode)
      pos += run + 1
      if pos > 63 {
        return false
      }
      let mut level = (level0 + 1) * state.dquant
      level += state.qsum
      let sign = gb.bit()
      if sign != 0 {
        level = -level
      }
      if use_qm {
        level = (level * x8_quant_table[pos]) >> 8
      }
      state.block[scan[pos]] = x8_i16(level)
      done = final2 != 0
    }
  } else {
    if state.flat_dc && dc0 >= -1 && dc0 <= 1 {
      let mut dc_level = dc0
      let divide_quant = if chroma != 0 {
        state.divide_quant_dc_chroma
      } else {
        state.divide_quant_dc_luma
      }
      let dc_quant = if chroma != 0 {
        state.quant_dc_chroma
      } else {
        state.quant
      }
      dc_level += (state.predicted_dc * divide_quant + (1 << 12)) >> 13
      let pix = x8_clip_uint8((dc_level * dc_quant + 4) >> 3)
      x8_put_solidcolor(pix, plane, off, stride)
      placed_solid = true
    } else {
      zeros_only = dc0 == 0
    }
  }
  if !placed_solid {
    let dc_level = dc0
    if chroma == 0 {
      state.block[0] = x8_i16(dc_level * state.quant)
    } else {
      state.block[0] = x8_i16(dc_level * state.quant_dc_chroma)
    }
    if (dc_level < -1 || dc_level > 1) && (state.edges & 3) != 3 {
      let direction = (0x6A017C >> (state.orient * 2)) & 3
      if direction != 3 {
        x8_ac_compensation(state, direction, state.block[0].to_int())
      }
    }
    if state.flat_dc {
      x8_put_solidcolor(state.predicted_dc, plane, off, stride)
    } else {
      x8_spatial_compensation(state.orient, state.scratch, plane, off, stride)
    }
    if !zeros_only {
      x8_idct_add(plane, off, stride, state.block)
    }
  }
  if chroma == 0 {
    x8_update_predictions(state, state.orient, n)
  }
  if loop_filter {
    if !((state.edges & 2) != 0 ||
      (zeros_only && (state.orient | 4) == 4)) {
      x8_loop_filter(plane, off, stride, 1, state.quant)
    }
    if !((state.edges & 1) != 0 ||
      (zeros_only && (state.orient | 8) == 8)) {
      x8_loop_filter(plane, off, 1, stride, state.quant)
    }
  }
  true
}

///|
fn x8_decode_picture(
  state : X8State,
  gb : WmvBits,
  y : Array[Int32],
  u : Array[Int32],
  v : Array[Int32],
  y_stride : Int,
  c_stride : Int,
  dquant : Int,
  quant_offset : Int,
  loop_filter : Bool,
) -> Bool {
  state.dquant = dquant
  state.quant = dquant >> 1
  state.qsum = quant_offset
  state.use_quant_matrix = gb.bit() != 0
  state.mb_x = 0
  state.mb_y = 0
  if state.quant <= 0 {
    return false
  }
  state.divide_quant_dc_luma = ((1 << 16) + (state.quant >> 1)) / state.quant
  if state.quant < 5 {
    state.quant_dc_chroma = state.quant
    state.divide_quant_dc_chroma = state.divide_quant_dc_luma
  } else {
    state.quant_dc_chroma = state.quant + ((state.quant + 3) >> 3)
    state.divide_quant_dc_chroma = ((1 << 16) +
    (state.quant_dc_chroma >> 1)) /
    state.quant_dc_chroma
  }
  state.reset_tables()
  let rows = state.mb_height * 2
  let cols = state.mb_width * 2
  for row in 0..<rows {
    state.mb_y = row
    state.dest[0] = row * y_stride * 8
    let chroma_row = (row - (row & 1)) * c_stride * 4
    state.dest[1] = chroma_row
    state.dest[2] = chroma_row
    if gb.left() < 1 {
      return false
    }
    for col in 0..<cols {
      state.mb_x = col
      x8_get_prediction(state)
      if !x8_setup_spatial_predictor(
        state, gb, 0, y, u, v, y_stride, c_stride,
      ) {
        return false
      }
      if !x8_decode_intra_mb(
        state, gb, 0, y, u, v, y_stride, c_stride, loop_filter,
      ) {
        return false
      }
      if (col & row & 1) != 0 {
        x8_get_prediction_chroma(state)
        if !x8_setup_spatial_predictor(
          state, gb, 1, y, u, v, y_stride, c_stride,
        ) {
          return false
        }
        if !x8_decode_intra_mb(
          state, gb, 1, y, u, v, y_stride, c_stride, loop_filter,
        ) {
          return false
        }
        if !x8_setup_spatial_predictor(
          state, gb, 2, y, u, v, y_stride, c_stride,
        ) {
          return false
        }
        if !x8_decode_intra_mb(
          state, gb, 2, y, u, v, y_stride, c_stride, loop_filter,
        ) {
          return false
        }
        state.dest[1] += 8
        state.dest[2] += 8
      }
      state.dest[0] += 8
    }
  }
  true
}

///|
fn WmvDecoder::decode_intrax8_frame(self : WmvDecoder) -> Bool {
  let state = match self.x8 {
    Some(s) => s
    None => {
      let s = X8State::new(self.mb_width, self.mb_height)
      self.x8 = Some(s)
      s
    }
  }
  x8_decode_picture(
    state,
    self.gb,
    self.cur_y,
    self.cur_u,
    self.cur_v,
    self.y_stride,
    self.c_stride,
    2 * self.qscale,
    (self.qscale - 1) | 1,
    self.loop_filter,
  )
}
