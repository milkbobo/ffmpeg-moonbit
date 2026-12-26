///|
/// `ff_jpegls_decode_picture` for one scan of a JPEG-LS (SOF55) frame. The
/// samples go to `pic`, interleaved (`width * stride` samples a row) as bytes
/// or as 16-bit little-endian; they are scaled by the point transform at the
/// end of every scan. `decoded_rows` is the number of rows the scans before
/// this one have decoded. The result is where the main loop goes on and the
/// new row count.
///
/// Copyright (c) 2003 Michael Niedermayer
/// Copyright (c) 2006 Konstantin Shishkov
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
fn jpegls_decode_scan(
  data : Bytes,
  from : Int32,
  pic : Array[Byte],
  width : Int32,
  height : Int32,
  ncomp : Int32,
  sample_bits : Int32,
  ls_maxval : Int32,
  ls_t1 : Int32,
  ls_t2 : Int32,
  ls_t3 : Int32,
  ls_reset : Int32,
  xfrm : Int32,
  restart_interval : Int32,
  cur_scan : Int,
  near : Int32,
  ilv : Int32,
  pt : Int32,
  decoded_rows : Int,
) -> Result[(Int32, Int), String] {
  let w = width.to_int() * (if ncomp > 1 { 3 } else { 1 })
  let h = height.to_int()
  let stride = if ncomp > 1 { 3 } else { 1 }
  let ncomp = ncomp.to_int()
  let bits = sample_bits.to_int()
  let wide = bits > 8
  let row_bytes = w * (if wide { 2 } else { 1 })
  // bound the decoding work per frame: at most height * MAX_COMPONENTS rows
  if decoded_rows > h * 2 * 4 {
    return Err("Invalid data")
  }
  let st = jls_state_new()
  st.near = near.to_int()
  st.bpp = (if bits < 2 { 2 } else { bits })
  st.maxval = ls_maxval.to_int()
  st.t1 = ls_t1.to_int()
  st.t2 = ls_t2.to_int()
  st.t3 = ls_t3.to_int()
  st.reset = ls_reset.to_int()
  jls_reset_coding_parameters(st)
  // the parameters can be given in LSE or SOF in either order: test them here
  if st.maxval >= (1 << st.bpp) ||
    st.t1 > st.t2 ||
    st.t2 > st.t3 ||
    st.t3 > st.maxval ||
    st.reset > (if st.maxval > 255 { st.maxval } else { 255 }) {
    return Err("Invalid data")
  }
  let shift = pt.to_int() + (if bits <= 8 { 8 - bits } else { 16 - bits })
  if shift >= 16 {
    return Err("Invalid data")
  }
  let ri = restart_interval.to_int()
  let mut restart_count = -1
  let mut gb : JlsBits = { buf: [], size: 0, index: 0 }
  let mut pos = from
  let mut off = 0
  let mut failed = ""
  let mut i = 0
  if ilv == 0 {
    // separate planes: the scan number picks the plane
    if cur_scan > ncomp {
      return Err("Invalid data")
    }
    off = jls_clip(cur_scan - 1, 0, stride - 1)
    let mut last = -1
    let mut t = 0
    while i < h {
      var restart = false
      if ri > 0 {
        if restart_count <= 0 {
          restart_count = ri
          restart = true
        }
        restart_count = restart_count - 1
      } else if restart_count < 0 {
        restart_count = 0
        restart = true
      }
      if restart {
        let (g, p) = jls_unescape(data, pos)
        gb = g
        pos = p
        jls_init_state(st)
        t = 0
        last = -1
      }
      // the plane starts `off` bytes into every row
      let r = jls_decode_line(
        st,
        gb,
        pic,
        (if last < 0 { -1 } else { last + off }),
        i * row_bytes + off,
        t,
        w,
        stride,
        off,
        wide,
      )
      t = if last < 0 {
        0
      } else if wide {
        pic[last + off].to_int() | (pic[last + off + 1].to_int() << 8)
      } else {
        pic[last + off].to_int()
      }
      if r is Err(e) {
        failed = e
        break
      }
      last = i * row_bytes
      i = i + 1
    }
  } else if ilv == 1 {
    // line interleaving
    let mut rc = [0, 0, 0]
    let mut last = -1
    while i < h {
      var restart = false
      if ri > 0 {
        if restart_count <= 0 {
          restart_count = ri
          restart = true
        }
        restart_count = restart_count - 1
      } else if restart_count < 0 {
        restart_count = 0
        restart = true
      }
      if restart {
        let (g, p) = jls_unescape(data, pos)
        gb = g
        pos = p
        jls_init_state(st)
        rc = [0, 0, 0]
        last = -1
      }
      for j in 0..<stride {
        let last_j = if last < 0 { -1 } else { last + j }
        let r = jls_decode_line(
          st, gb, pic, last_j, i * row_bytes + j, rc[j], w, stride, j, false,
        )
        rc[j] = if last < 0 { 0 } else { pic[last + j].to_int() }
        if r is Err(e) {
          failed = e
          break
        }
      }
      if failed != "" {
        break
      }
      last = i * row_bytes
      i = i + 1
    }
  } else if ilv == 2 {
    return Err("PATCHWELCOME: sample interleaved JPEG-LS")
  } else {
    return Err("PATCHWELCOME: unknown JPEG-LS interleave")
  }
  let total = decoded_rows + i
  let full_w = width.to_int() * ncomp
  if xfrm != 0 && ncomp == 3 && !wide {
    // the colour transform of FFmpeg's `ljpeg` RGB encoder, byte arithmetic
    for y in 0..<i {
      let base = y * row_bytes
      var x = off
      while x + 2 < full_w {
        let a = pic[base + x].to_int()
        let b = pic[base + x + 1].to_int()
        if xfrm == 1 {
          pic[base + x] = (a + b + 128).to_byte()
          pic[base + x + 2] = (pic[base + x + 2].to_int() + b + 128).to_byte()
        } else if xfrm == 2 {
          pic[base + x] = (a + b + 128).to_byte()
          let c = pic[base + x + 2].to_int()
          pic[base + x + 2] =
            ((((pic[base + x].to_int() + b) >> 1) + 128 + c) & 0xFF).to_byte()
        } else if xfrm == 3 {
          let g = a - ((pic[base + x + 2].to_int() + b) >> 2) + 64
          pic[base + x] = (pic[base + x + 2].to_int() + g + 128).to_byte()
          pic[base + x + 2] = (b + g + 128).to_byte()
          pic[base + x + 1] = g.to_byte()
        } else if xfrm == 4 {
          let r = a - ((359 * (pic[base + x + 2].to_int() - 128) + 490) >> 8)
          let g = a - ((88 * (b - 128) - 183 * (pic[base + x + 2].to_int() - 128) + 30) >> 8)
          let bl = a + ((454 * (b - 128) + 574) >> 8)
          pic[base + x] = jls_clip(r, 0, 255).to_byte()
          pic[base + x + 1] = jls_clip(g, 0, 255).to_byte()
          pic[base + x + 2] = jls_clip(bl, 0, 255).to_byte()
        }
        x = x + 3
      }
    }
  }
  if shift != 0 {
    // the point transform or the normalization of samples below 8 or 16 bits
    for y in 0..<i {
      let base = y * row_bytes
      if !wide {
        var x = off
        while x < full_w {
          pic[base + x] = ((pic[base + x].to_int() << shift) & 0xFF).to_byte()
          x = x + stride
        }
      } else {
        for x in 0..<full_w {
          let v = pic[base + x * 2].to_int() |
            (pic[base + x * 2 + 1].to_int() << 8)
          let v = (v << shift) & 0xFFFF
          pic[base + x * 2] = (v & 0xFF).to_byte()
          pic[base + x * 2 + 1] = (v >> 8).to_byte()
        }
      }
    }
  }
  if failed != "" {
    return Err(failed)
  }
  Ok((pos, total))
}
