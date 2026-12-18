///|
/// MoonBit port of the QuickTime Planar RGB (8BPS) decoder of FFmpeg 9.0.3
/// (`libavcodec/8bps.c`).
///
/// Original FFmpeg code is LGPL-2.1-or-later:
/// Copyright (C) 2003 Roberto Togni.
/// This port keeps the same license and notices. Ported on 2026-12-16.
///
/// FFmpeg outputs PAL8 for 8 bpp, GBRP for 24 bpp and GBRAP for 32 bpp;
/// this port decodes the planar row RLE and packs RGB24 (the alpha plane of
/// 32-bit streams is decoded and discarded).

///|
fn eightbps_read_plane(
  plane : Array[Byte],
  width : Int,
  height : Int,
  lp : Int,
  data : Bytes,
  dp_in : Int,
) -> (Bool, Int) {
  let mut dp = dp_in
  let ep = data.length()
  for row in 0..<height {
    if ep - lp < row * 2 + 2 {
      return (false, dp)
    }
    let pos = lp + row * 2
    let mut dlen = (legacy_rd8(data, pos) << 8) | legacy_rd8(data, pos + 1)
    let mut out_pos = row * width
    let mut col = 0
    while dlen > 0 {
      if ep - dp <= 1 {
        return (false, dp)
      }
      let raw_count = data[dp].to_int()
      dp += 1
      if raw_count <= 127 {
        let count = raw_count + 1
        dlen -= count + 1
        if width - col < count {
          break
        }
        if ep - dp < count {
          return (false, dp)
        }
        for i in 0..<count {
          plane[out_pos + i] = data[dp + i]
        }
        out_pos += count
        col += count
        dp += count
      } else {
        let count = 257 - raw_count
        if width - col < count {
          break
        }
        if dp >= ep {
          return (false, dp)
        }
        let value = data[dp]
        for i in 0..<count {
          plane[out_pos + i] = value
        }
        out_pos += count
        col += count
        dp += 1
        dlen -= 2
      }
    }
  }
  (true, dp)
}

///|
pub struct EightBpsDecoder {
  priv width : Int
  priv height : Int
  priv bpp : Int
  priv palette : Array[Byte]
  priv mut errors : Int
}

///|
pub fn EightBpsDecoder::new(
  width : Int32,
  height : Int32,
  bits_per_pixel~ : Int = 24,
  palette~ : Bytes? = None,
) -> EightBpsDecoder {
  let w = width
  let h = height
  {
    width: w,
    height: h,
    bpp: bits_per_pixel,
    palette: legacy_palette(palette),
    errors: 0,
  }
}

///|
pub fn EightBpsDecoder::error_count(self : EightBpsDecoder) -> Int {
  self.errors
}

///|
pub fn EightBpsDecoder::flush(self : EightBpsDecoder) -> Array[LegacyFrame] {
  ignore(self)
  []
}

///|
pub fn EightBpsDecoder::reset(self : EightBpsDecoder) -> Unit {
  self.errors = 0
}

///|
pub fn EightBpsDecoder::decode(
  self : EightBpsDecoder,
  data : Bytes,
) -> Array[LegacyFrame] {
  let out : Array[LegacyFrame] = []
  let planes = if self.bpp == 8 {
    1
  } else if self.bpp == 24 {
    3
  } else if self.bpp == 32 {
    4
  } else {
    0
  }
  if self.width <= 0 || self.height <= 0 || planes == 0 {
    self.errors += 1
    return out
  }
  let min_size = planes * self.height *
    (2 + 2 * ((self.width + 128) / 129))
  if data.length() < min_size {
    self.errors += 1
    return out
  }
  let bufs : Array[Array[Byte]] = []
  for _p in 0..<planes {
    bufs.push(Array::make(self.width * self.height, b'\x00'))
  }
  let mut dp = planes * (self.height * 2)
  for p in 0..<planes {
    let lp = p * (self.height * 2)
    let (ok, next_dp) = eightbps_read_plane(
      bufs[p],
      self.width,
      self.height,
      lp,
      data,
      dp,
    )
    if !ok {
      self.errors += 1
      return out
    }
    dp = next_dp
  }
  let canvas = legacy_rgb24_canvas(self.width, self.height)
  let pixels = self.width * self.height
  if self.bpp == 8 {
    for i in 0..<pixels {
      legacy_put_palette_pixel(
        canvas,
        i * 3,
        self.palette,
        bufs[0][i].to_int(),
      )
    }
  } else {
    let r_plane = bufs[0]
    let g_plane = bufs[1]
    let b_plane = bufs[2]
    for i in 0..<pixels {
      let off = i * 3
      canvas[off] = r_plane[i]
      canvas[off + 1] = g_plane[i]
      canvas[off + 2] = b_plane[i]
    }
  }
  out.push(
    legacy_copy_frame(self.width, self.height, canvas, None),
  )
  out
}
