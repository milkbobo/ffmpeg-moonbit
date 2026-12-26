///|
/// JPEG-LS coding state: `JLSState` of `libavcodec/jpegls.h`, with
/// `ff_jpegls_init_state` and `ff_jpegls_reset_coding_parameters` of
/// `jpegls.c`.
/// Copyright (c) 2003 Michael Niedermayer
/// Copyright (c) 2006 Konstantin Shishkov
priv struct JlsState {
  mut t1 : Int
  mut t2 : Int
  mut t3 : Int
  a : Array[Int]
  b : Array[Int]
  c : Array[Int]
  n : Array[Int]
  mut limit : Int
  mut reset : Int
  mut bpp : Int
  mut qbpp : Int
  mut maxval : Int
  mut range : Int
  mut near : Int
  mut twonear : Int
  run_index : Array[Int]
}

///|
fn jls_state_new() -> JlsState {
  {
    t1: 0,
    t2: 0,
    t3: 0,
    a: Array::make(367, 0),
    b: Array::make(367, 0),
    c: Array::make(365, 0),
    n: Array::make(367, 0),
    limit: 0,
    reset: 0,
    bpp: 0,
    qbpp: 0,
    maxval: 0,
    range: 0,
    near: 0,
    twonear: 0,
    run_index: Array::make(4, 0),
  }
}

///|
fn jls_clip(v : Int, lo : Int, hi : Int) -> Int {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
/// `iso_clip`: a value out of range gives the lower bound.
fn jls_iso_clip(v : Int, vmin : Int, vmax : Int) -> Int {
  if v > vmax || v < vmin {
    vmin
  } else {
    v
  }
}

///|
/// The default thresholds when the file does not give them (`T1` to `T3` are
/// 0).
fn jls_reset_coding_parameters(st : JlsState) -> Unit {
  if st.maxval == 0 {
    st.maxval = (1 << st.bpp) - 1
  }
  let near = st.near
  if st.maxval >= 128 {
    let factor = ((if st.maxval < 4095 { st.maxval } else { 4095 }) + 128) >> 8
    if st.t1 == 0 {
      st.t1 = jls_iso_clip(factor * 1 + 2 + 3 * near, near + 1, st.maxval)
    }
    if st.t2 == 0 {
      st.t2 = jls_iso_clip(factor * 4 + 3 + 5 * near, st.t1, st.maxval)
    }
    if st.t3 == 0 {
      st.t3 = jls_iso_clip(factor * 17 + 4 + 7 * near, st.t2, st.maxval)
    }
  } else {
    let factor = 256 / (st.maxval + 1)
    if st.t1 == 0 {
      st.t1 = jls_iso_clip(
        (if 2 > 3 / factor + 3 * near { 2 } else { 3 / factor + 3 * near }),
        near + 1,
        st.maxval,
      )
    }
    if st.t2 == 0 {
      st.t2 = jls_iso_clip(
        (if 3 > 7 / factor + 5 * near { 3 } else { 7 / factor + 5 * near }),
        st.t1,
        st.maxval,
      )
    }
    if st.t3 == 0 {
      st.t3 = jls_iso_clip(
        (if 4 > 21 / factor + 7 * near { 4 } else { 21 / factor + 7 * near }),
        st.t2,
        st.maxval,
      )
    }
  }
  if st.reset == 0 {
    st.reset = 64
  }
}

///|
/// `ff_jpegls_init_state`: the statistics start at their defaults.
fn jls_init_state(st : JlsState) -> Unit {
  st.twonear = st.near * 2 + 1
  st.range = (st.maxval + st.twonear - 1) / st.twonear + 1
  st.qbpp = 0
  while (1 << st.qbpp) < st.range {
    st.qbpp = st.qbpp + 1
  }
  st.limit = 2 * (st.bpp + (if st.bpp > 8 { st.bpp } else { 8 })) - st.qbpp
  let init = (st.range + 32) >> 6
  for i in 0..<367 {
    st.a[i] = (if init > 2 { init } else { 2 })
    st.n[i] = 1
    st.b[i] = 0
  }
  for i in 0..<365 {
    st.c[i] = 0
  }
  for i in 0..<4 {
    st.run_index[i] = 0
  }
}

///|
/// `ff_jpegls_quantize`: the quantized local gradient (-4 to 4).
fn jls_quantize(st : JlsState, v : Int) -> Int {
  if v == 0 {
    return 0
  }
  if v < 0 {
    if v <= -st.t3 {
      -4
    } else if v <= -st.t2 {
      -3
    } else if v <= -st.t1 {
      -2
    } else if v < -st.near {
      -1
    } else {
      0
    }
  } else if v <= st.near {
    0
  } else if v < st.t1 {
    1
  } else if v < st.t2 {
    2
  } else if v < st.t3 {
    3
  } else {
    4
  }
}

///|
fn jls_downscale(st : JlsState, q : Int) -> Unit {
  if st.n[q] == st.reset {
    st.a[q] = st.a[q] >> 1
    st.b[q] = st.b[q] >> 1
    st.n[q] = st.n[q] >> 1
  }
  st.n[q] = st.n[q] + 1
}

///|
/// `ff_jpegls_update_state_regular`; -0x10000 when the error is too large.
fn jls_update_state_regular(st : JlsState, q : Int, err0 : Int) -> Int {
  let abs = if err0 < 0 { -err0 } else { err0 }
  if abs > 0xFFFF || abs > 2147483647 - st.a[q] {
    return -0x10000
  }
  st.a[q] = st.a[q] + abs
  let err = err0 * st.twonear
  st.b[q] = st.b[q] + err
  jls_downscale(st, q)
  if st.b[q] <= -st.n[q] {
    st.b[q] = (if st.b[q] + st.n[q] > 1 - st.n[q] { st.b[q] + st.n[q] } else {
      1 - st.n[q]
    })
    if st.c[q] > -128 {
      st.c[q] = st.c[q] - 1
    }
  } else if st.b[q] > 0 {
    st.b[q] = (if st.b[q] - st.n[q] < 0 { st.b[q] - st.n[q] } else { 0 })
    if st.c[q] < 127 {
      st.c[q] = st.c[q] + 1
    }
  }
  err
}

///|
/// The bit stream of one restart interval, after the byte stuffing is
/// removed at the bit level; `index` can go past `size` and reads zeros.
priv struct JlsBits {
  buf : Array[Byte]
  size : Int
  mut index : Int
}

///|
fn JlsBits::get1(self : JlsBits) -> Int {
  let i = self.index
  self.index = i + 1
  if i < self.size {
    (self.buf[i >> 3].to_int() >> (7 - (i & 7))) & 1
  } else {
    0
  }
}

///|
fn JlsBits::get(self : JlsBits, n : Int) -> Int {
  let mut v = 0
  for _ in 0..<n {
    v = (v << 1) | self.get1()
  }
  v
}

///|
/// `get_ur_golomb_jpegls` (the slow path, which the fast one agrees with):
/// `i` zeros, a one, then `k` bits give `i * 2 ** k + bits`; `i == limit - 1`
/// is the escape code, `esc_len` bits plus one. -1 when the zeros reach the
/// limit (one more bit is consumed then, as FFmpeg's reader does).
fn jls_golomb(gb : JlsBits, k : Int, limit : Int, esc : Int) -> Int {
  let mut i = 0
  while i < limit && gb.get1() == 0 {
    i = i + 1
  }
  if i >= limit {
    // FFmpeg's reader steps over the stop bit even when there was none
    let _ = gb.get1()
  }
  if i < limit - 1 {
    (i << k) + gb.get(k)
  } else if esc != 0 && i == limit - 1 {
    gb.get(esc) + 1
  } else {
    -1
  }
}

///|
/// The smallest `k` with `N * 2 ** k >= a`, compared without a sign as in
/// FFmpeg.
fn jls_golomb_k(n : Int, a : Int) -> Int {
  let mut k = 0
  while
    (n << k).reinterpret_as_uint() <
    a.reinterpret_as_uint() {
    k = k + 1
  }
  k
}

///|
/// `ls_get_code_regular`: the error of a regular-mode sample.
fn jls_get_code_regular(gb : JlsBits, st : JlsState, q : Int) -> Int {
  let k = jls_golomb_k(st.n[q], st.a[q])
  let mut ret = jls_golomb(gb, k, st.limit, st.qbpp)
  if (ret & 1) == 1 {
    ret = -((ret + 1) >> 1)
  } else {
    ret = ret >> 1
  }

  // for NEAR=0, k=0 and 2*B[Q] <= -N[Q] the mapping is reversed
  if st.near == 0 && k == 0 && 2 * st.b[q] <= -st.n[q] {
    ret = -(ret + 1)
  }
  jls_update_state_regular(st, q, ret)
}

///|
/// `ls_get_code_runterm`: the error that ends a run; -0x10000 when too large.
fn jls_get_code_runterm(gb : JlsBits, st : JlsState, ritype : Int, limit_add : Int) -> Int {
  let q = 365 + ritype
  let mut temp = st.a[q]
  if ritype != 0 {
    temp = temp + (st.n[q] >> 1)
  }
  let k = jls_golomb_k(st.n[q], temp)
  let mut ret = jls_golomb(gb, k, st.limit - limit_add - 1, st.qbpp)
  if ret < 0 {
    return -0x10000
  }
  let map = if k == 0 && (ritype != 0 || ret != 0) && 2 * st.b[q] < st.n[q] {
    1
  } else {
    0
  }
  ret = ret + ritype + map
  if (ret & 1) == 1 {
    ret = map - ((ret + 1) >> 1)
    st.b[q] = st.b[q] + 1
  } else {
    ret = ret >> 1
  }
  if ret > 0xFFFF || ret < -0xFFFF {
    return -0x10000
  }

  // update state
  st.a[q] = st.a[q] + (if ret < 0 { -ret } else { ret }) - ritype
  ret = ret * st.twonear
  jls_downscale(st, q)
  ret
}

///|
let jls_log2_run : FixedArray[Int] = [
  0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 9,
  10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24,
]

///|
/// `ff_mjpeg_unescape_sos` for JPEG-LS: the scan data from `from`, with the
/// bit stuffing removed. A `FF` byte followed by a byte below 0x80 becomes
/// the 15 bits `1111111` and the low 7 bits of the second byte (the stuffed
/// zero bit is dropped). A restart marker ends the data after itself, any
/// other marker before itself. The result is the bits and the position where
/// the main loop goes on.
fn jls_unescape(data : Bytes, from : Int) -> (JlsBits, Int) {
  let out : Array[Byte] = []
  let mut nbits = 0
  let put = fn(v : Int, n : Int) -> Unit {
    for i = n - 1; i >= 0; i = i - 1 {
      if (nbits & 7) == 0 {
        out.push(b'\x00')
      }
      if ((v >> i) & 1) == 1 {
        let at = nbits >> 3
        out[at] = (out[at].to_int() | (1 << (7 - (nbits & 7)))).to_byte()
      }
      nbits = nbits + 1
    }
  }
  let len = data.length()
  let mut at = from
  let mut src = from
  let mut next = len
  while at < len {
    if data[at].to_int() != 0xFF {
      at = at + 1
      continue
    }
    at = at + 1
    if at >= len {
      break
    }
    while src < at - 1 {
      put(data[src].to_int(), 8)
      src = src + 1
    }
    let mut x = data[at].to_int()
    at = at + 1
    while x == 0xFF && at < len {
      x = data[at].to_int()
      at = at + 1
    }
    src = at
    if x < 0x80 {

      // stuffed zero bit
      put(0x7F80 | x, 15)
    } else if x >= 0xD0 && x <= 0xD7 {
      next = at
      return ({ buf: out, size: nbits, index: 0 }, next)
    } else {
      next = at - 2
      return ({ buf: out, size: nbits, index: 0 }, next)
    }
  }
  while src < len {
    put(data[src].to_int(), 8)
    src = src + 1
  }
  ({ buf: out, size: nbits, index: 0 }, len)
}

///|
/// `ls_decode_line`: one line, `w` samples with `stride` apart. `last` and
/// `cur` are the offsets of the rows in `pic` (-1 for the zero row above the
/// first), `last2` the sample before the start of the previous row, `comp`
/// the run index to use. Samples are bytes, or 16-bit little-endian when
/// `wide`.
fn jls_decode_line(
  st : JlsState,
  gb : JlsBits,
  pic : Array[Byte],
  last : Int,
  cur : Int,
  last2 : Int,
  w : Int,
  stride : Int,
  comp : Int,
  wide : Bool,
) -> Result[Unit, String] {
  let read = fn(at : Int, i : Int) -> Int {
    if at < 0 {
      0
    } else if wide {
      pic[at + i * 2].to_int() | (pic[at + i * 2 + 1].to_int() << 8)
    } else {
      pic[at + i].to_int()
    }
  }
  let write = fn(at : Int, i : Int, v : Int) -> Unit {
    if wide {
      pic[at + i * 2] = (v & 0xFF).to_byte()
      pic[at + i * 2 + 1] = ((v >> 8) & 0xFF).to_byte()
    } else {
      pic[at + i] = v.to_byte()
    }
  }
  let near = st.near
  let mut x = 0
  while x < w {
    if gb.index >= gb.size {
      return Err("Invalid data")
    }
    let ra = if x > 0 { read(cur, x - stride) } else { read(last, x) }
    let mut rb = read(last, x)
    let rc = if x > 0 { read(last, x - stride) } else { last2 }
    let rd = if x >= w - stride { rb } else { read(last, x + stride) }
    let d0 = rd - rb
    let d1 = rb - rc
    let d2 = rc - ra
    let mut pred = 0
    if jls_abs(d0) <= near && jls_abs(d1) <= near && jls_abs(d2) <= near {
      // run mode
      // decode full runs while available
      while gb.get1() == 1 {
        let full = 1 << jls_log2_run[st.run_index[comp]].to_int()
        let mut r = full
        if x + r * stride > w {
          r = (w - x) / stride
        }
        for _ in 0..<r {
          write(cur, x, ra)
          x = x + stride
        }

        // if EOL reached, we stop decoding
        if r != full {
          return Ok(())
        }
        if st.run_index[comp] < 31 {
          st.run_index[comp] = st.run_index[comp] + 1
        }
        if x + stride > w {
          return Ok(())
        }
      }

      // decode aborted run
      let mut r = jls_log2_run[st.run_index[comp]].to_int()
      if r > 0 {
        r = gb.get(r)
      }
      if x + r * stride > w {
        r = (w - x) / stride
      }
      for _ in 0..<r {
        write(cur, x, ra)
        x = x + stride
      }
      if x >= w {
        return Err("Invalid data")
      }

      // decode run termination value
      rb = read(last, x)
      let ritype = if jls_abs(ra - rb) <= near { 1 } else { 0 }
      let err = jls_get_code_runterm(
        gb,
        st,
        ritype,
        jls_log2_run[st.run_index[comp]].to_int(),
      )
      if st.run_index[comp] > 0 {
        st.run_index[comp] = st.run_index[comp] - 1
      }
      if near > 0 && ritype == 1 {
        pred = ra + err
      } else if rb < ra {
        pred = rb - err
      } else {
        pred = rb + err
      }
    } else {
      // regular mode
      let mut context = jls_quantize(st, d0) * 81 +
        jls_quantize(st, d1) * 9 +
        jls_quantize(st, d2)
      // `mid_pred`: the median of Ra, Ra + Rb - Rc and Rb
      let mut ma = ra
      let mid = ra + rb - rc
      if ma > mid {
        ma = mid
        pred = ra
      } else {
        pred = mid
      }
      if pred > rb {
        pred = rb
        if ma > pred {
          pred = ma
        }
      }
      let mut err = 0
      if context < 0 {
        context = -context
        pred = jls_clip(pred - st.c[context], 0, st.maxval)
        err = -jls_get_code_regular(gb, st, context)
      } else {
        pred = jls_clip(pred + st.c[context], 0, st.maxval)
        err = jls_get_code_regular(gb, st, context)
      }
      pred = pred + err
    }

    // we have to do something more for near-lossless coding
    if near > 0 {
      if pred < -near {
        pred = pred + st.range * st.twonear
      } else if pred > st.maxval + near {
        pred = pred - st.range * st.twonear
      }
      pred = jls_clip(pred, 0, st.maxval)
    }
    pred = pred & st.maxval
    write(cur, x, pred)
    x = x + stride
  }
  Ok(())
}

///|
fn jls_abs(v : Int) -> Int {
  if v < 0 {
    -v
  } else {
    v
  }
}
