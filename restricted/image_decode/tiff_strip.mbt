///|
/// The strips of a TIFF picture (`tiff_unpack_strip` of `tiff.c` and the LZW
/// decoder of `lzw.c`): unpack, PackBits, LZW and Deflate, the YCbCr and
/// 12-bit gray line layouts, and predictor 2.
/// Copyright (c) 2003 Fabrice Bellard
/// Copyright (c) 2006 Konstantin Shishkov
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
/// Moved to the restricted decoder package on 2026-12-08.

///|
/// `unpack_yuv`: the `sh x sv` blocks of one line of the file into the three
/// planes of `frame`.
fn TiffCtx::unpack_yuv(
  self : TiffCtx,
  frame : Array[Byte],
  line : Array[Byte],
  lnum : Int,
) -> Unit raise {
  let sh = self.sub[0]
  let sv = self.sub[1]
  let w = self.width
  let h = self.height
  let groups = (w - 1) / sh + 1
  let cw = (w + (1 << self.log2_cw) - 1) >> self.log2_cw
  let ch = (h + (1 << self.log2_ch) - 1) >> self.log2_ch
  let odd = w % sh != 0 || h % sv != 0
  let crow = (lnum / sv) * cw
  let mut pos = 0
  for i in 0..<groups {
    for j in 0..<sv {
      for k in 0..<sh {
        let mut y = lnum + j
        let mut x = i * sh + k
        if odd {
          y = @shared.tiff_clamp(y, 0, h - 1)
          x = @shared.tiff_clamp(x, 0, w - 1)
        }
        frame[y * w + x] = tiff_byte(line, pos).to_byte()
        pos = pos + 1
      }
    }
    frame[w * h + crow + i] = tiff_byte(line, pos).to_byte()
    frame[w * h + cw * ch + crow + i] = tiff_byte(line, pos + 1).to_byte()
    pos = pos + 2
  }
}

///|
/// `unpack_gray`: the 12-bit samples of one file line as 16-bit ones.
fn TiffCtx::unpack_gray(
  self : TiffCtx,
  frame : Array[Byte],
  line : Array[Byte],
  lnum : Int,
) -> Unit raise {
  let mut acc = 0
  let mut bits = 0
  let mut pos = 0
  for i in 0..<self.width {
    while bits < self.bpp {
      acc = ((acc << 8) | tiff_byte(line, pos)) & 0x3FFFFF
      bits = bits + 8
      pos = pos + 1
    }
    let v = (acc >> (bits - self.bpp)) & ((1 << self.bpp) - 1)
    bits = bits - self.bpp
    let at = (lnum * self.width + i) * 2
    if at < 0 || at + 1 >= frame.length() {
      raise TiffFailure("Invalid data when processing image")
    }
    frame[at] = (v & 0xFF).to_byte()
    frame[at + 1] = (v >> 8).to_byte()
  }
}

///|
/// A YCbCr line of the file holds `sv` rows, any other line one.
fn TiffCtx::line_step(self : TiffCtx) -> Int {
  if self.pix_fmt.has_prefix("yuv") { self.sub[1] } else { 1 }
}

///|
/// One decoded line of the strip is ready: a YCbCr or 12-bit gray line (it
/// sits in `line`) goes into `frame`, the other formats are already in place.
fn TiffCtx::line_done(
  self : TiffCtx,
  frame : Array[Byte],
  line : Array[Byte],
  lnum : Int,
) -> Unit raise {
  if self.pix_fmt.has_prefix("yuv") {
    self.unpack_yuv(frame, line, lnum)
  } else if self.pix_fmt == "gray12" {
    self.unpack_gray(frame, line, lnum)
  }
}

///|
/// The packed samples of one line of `out` become one byte each in place
/// (`pal8` with fewer than eight bits per sample, after LZW and Deflate).
fn TiffCtx::expand_line(self : TiffCtx, out : Array[Byte], off : Int, width : Int) -> Unit raise {
  if self.expand {
    tiff_hfill(self.bpp, out, off, true, out, off, 0, width, 0)
  }
}

///|
/// `deinvert_buffer`: every byte of a strip with FillOrder 2.
fn tiff_deinvert(src : Array[Byte]) -> Array[Byte] {
  let out = Array::make(src.length(), b'\x00')
  for i in 0..<src.length() {
    out[i] = tiff_reverse(src[i])
  }
  out
}

///|
/// The LZW decoder of `lzw.c` in TIFF mode: codes of 9 to 12 bits, a clear
/// code of 256 and an end code of 257.
priv struct TiffLzw {
  src : Array[Byte]
  stack : Array[Byte]
  suffix : Array[Byte]
  prefix : Array[Int]
  mut pos : Int
  mut bbuf : Int
  mut bbits : Int
  mut cursize : Int
  mut curmask : Int
  mut top_slot : Int
  mut slot : Int
  mut sp : Int
  mut fc : Int
  mut oc : Int
  mut ended : Bool
}

///|
fn TiffLzw::get_code(self : TiffLzw) -> Int {
  if self.bbits < self.cursize && self.pos >= self.src.length() {
    return 257
  }
  while self.bbits < self.cursize {
    let b = if self.pos < self.src.length() { self.src[self.pos].to_int() } else { 0 }
    self.bbuf = ((self.bbuf << 8) | b) & 0xFFFFF
    self.bbits = self.bbits + 8
    self.pos = self.pos + 1
  }
  self.bbits = self.bbits - self.cursize
  (self.bbuf >> self.bbits) & self.curmask
}

///|
/// `ff_lzw_decode`: at most `len` bytes into `buf` at `off`; gives the number
/// of bytes written.
fn TiffLzw::decode(self : TiffLzw, buf : Array[Byte], off : Int, len : Int) -> Int {
  if self.ended || off < 0 || off + len > buf.length() {
    return 0
  }
  let mut out = off
  let mut left = len
  let mut done = false
  while !done {
    // the stack holds a string backwards
    while self.sp > 0 {
      self.sp = self.sp - 1
      buf[out] = self.stack[self.sp]
      out = out + 1
      left = left - 1
      if left == 0 {
        done = true
        break
      }
    }
    if done {
      break
    }
    let c = self.get_code()
    if c == 257 {
      self.ended = true
      break
    } else if c == 256 {
      self.cursize = 9
      self.curmask = 511
      self.slot = 258
      self.top_slot = 512
      self.fc = -1
      self.oc = -1
    } else {
      let mut code = c
      if code == self.slot && self.fc >= 0 {
        self.stack[self.sp] = self.fc.to_byte()
        self.sp = self.sp + 1
        code = self.oc
      } else if code >= self.slot {
        self.ended = true
        break
      }
      while code >= 258 {
        self.stack[self.sp] = self.suffix[code]
        self.sp = self.sp + 1
        code = self.prefix[code]
      }
      self.stack[self.sp] = code.to_byte()
      self.sp = self.sp + 1
      if self.slot < self.top_slot && self.oc >= 0 {
        self.suffix[self.slot] = code.to_byte()
        self.prefix[self.slot] = self.oc
        self.slot = self.slot + 1
      }
      self.fc = code
      self.oc = c
      // TIFF keeps one slot in reserve
      if self.slot >= self.top_slot - 1 && self.cursize < 12 {
        self.top_slot = self.top_slot << 1
        self.cursize = self.cursize + 1
        self.curmask = (self.curmask << 1) | 1
      }
    }
  }
  len - left
}

///|
/// `tiff_unpack_strip`: the rows of one strip as they are stored in the file,
/// at `off`, `stride` bytes apart. `out` is the frame, the five-sample buffer
/// of a CMYKA picture, or the padded rows of a picture whose samples get
/// expanded; YCbCr and 12-bit gray lines go through a line buffer.
fn TiffCtx::unpack_strip(
  self : TiffCtx,
  frame : Array[Byte],
  out0 : Array[Byte],
  off0 : Int,
  stride : Int,
  src : Array[Byte],
  strip_start : Int,
  lines : Int,
) -> Unit raise {
  let mut width = (self.width * self.bpp + 7) >> 3
  if self.planar {
    width = width / self.bppcount
  }
  let is_yuv = self.pix_fmt.has_prefix("yuv")
  let gray12 = self.pix_fmt == "gray12"
  let size = src.length()
  if size <= 0 {
    raise TiffFailure("Invalid data")
  }
  let mut out = out0
  let mut off = off0
  let mut st = stride
  if is_yuv {
    let groups = (self.width - 1) / self.sub[0] + 1
    width = groups * self.sub[0] * self.sub[1] + 2 * groups
    out = Array::make(width, b'\x00')
    off = 0
    st = 0
  }
  if gray12 {
    out = Array::make(width, b'\x00')
    off = 0
    st = 0
  }
  let fill_bpp = if self.pix_fmt == "pal8" { self.bpp } else { 0 }
  let step = self.line_step()
  let mut line = 0

  // Deflate: the whole strip at once
  if self.compr == 8 || self.compr == 32946 {
    let input = if self.fill_order { tiff_deinvert(src) } else { src }
    let rows = if is_yuv { (lines + self.sub[1] - 1) / self.sub[1] } else { lines }
    let zbuf = match inflate_zlib(Bytes::from_array(input[:]), width * lines + 1) {
      Ok(z) => z
      Err(_) => raise TiffFailure("Uncompressing failed")
    }
    if zbuf.length() < width * rows {
      raise TiffFailure("Deflated bytes are missing")
    }
    while line < lines {
      let from = width * (line / step)
      if off + width > out.length() {
        raise TiffFailure("Invalid data when processing image")
      }
      for i in 0..<width {
        out[off + i] = zbuf[from + i]
      }
      self.expand_line(out, off, width)
      self.line_done(frame, out, strip_start + line)
      off = off + st
      line = line + step
    }
    return
  }

  // LZW: one line per call
  if self.compr == 5 {
    let input = if self.fill_order { tiff_deinvert(src) } else { src }
    let lzw = TiffLzw::{
      src: input,
      stack: Array::make(4096, b'\x00'),
      suffix: Array::make(4096, b'\x00'),
      prefix: Array::make(4096, 0),
      pos: 0,
      bbuf: 0,
      bbits: 0,
      cursize: 9,
      curmask: 511,
      top_slot: 512,
      slot: 258,
      sp: 0,
      fc: -1,
      oc: -1,
      ended: false,
    }
    while line < lines {
      if lzw.decode(out, off, width) < width {
        raise TiffFailure("Decoded too few bytes")
      }
      self.expand_line(out, off, width)
      self.line_done(frame, out, strip_start + line)
      off = off + st
      line = line + step
    }
    return
  }

  // uncompressed and PackBits: one line at a time
  let mut pos = 0
  while line < lines {
    if pos >= size {
      break
    }
    if self.compr == 1 {
      if size - pos < width {
        raise TiffFailure("Invalid data")
      }
      if !self.fill_order {
        tiff_hfill(fill_bpp, out, off, true, src, pos, 0, width, 0)
      } else {
        if off + width > out.length() {
          raise TiffFailure("Invalid data when processing image")
        }
        for i in 0..<width {
          out[off + i] = tiff_reverse(src[pos + i])
        }
      }
      pos = pos + width
    } else {
      let mut pixels = 0
      while pixels < width {
        if size - pos < 2 {
          raise TiffFailure("Read went out of bounds")
        }
        let c0 = (if self.fill_order {
          tiff_reverse(src[pos])
        } else {
          src[pos]
        }).to_int()
        pos = pos + 1
        let code = if c0 >= 128 { c0 - 256 } else { c0 }
        if code >= 0 {
          let n = code + 1
          if pixels + n > width || size - pos < n {
            raise TiffFailure("Copy went out of bounds")
          }
          tiff_hfill(fill_bpp, out, off, true, src, pos, 0, n, pixels)
          pos = pos + n
          pixels = pixels + n
        } else if code != -128 {
          let n = -code + 1
          if pixels + n > width {
            raise TiffFailure("Run went out of bounds")
          }
          let c = tiff_byte(src, pos)
          pos = pos + 1
          tiff_hfill(fill_bpp, out, off, false, src, 0, c, n, pixels)
          pixels = pixels + n
        }
      }
      if self.fill_order {
        if off + width > out.length() {
          raise TiffFailure("Invalid data when processing image")
        }
        for i in 0..<width {
          out[off + i] = tiff_reverse(out[off + i])
        }
      }
    }
    self.line_done(frame, out, strip_start + line)
    off = off + st
    line = line + step
  }
}

///|
fn tiff_is_wide(fmt : String) -> Bool {
  match fmt {
    "gray16"
    | "gray16be"
    | "ya16"
    | "ya16be"
    | "rgb48"
    | "rgb48be"
    | "rgba64"
    | "rgba64be"
    | "gbrp16"
    | "gbrp16be"
    | "gbrap16"
    | "gbrap16be" => true
    _ => false
  }
}

///|
/// Predictor 2 over `rows` rows at `base`: every sample gets the one to its
/// left added; the first sample of the pixel group stays as it is.
fn TiffCtx::predict2(
  self : TiffCtx,
  buf : Array[Byte],
  base : Int,
  stride : Int,
  rows : Int,
) -> Unit raise {
  let mut soff = self.bpp >> 3
  if self.planar {
    soff = soff / self.bppcount
    if soff < 1 {
      soff = 1
    }
  }
  let ssize = self.width * soff
  let wide = tiff_is_wide(self.pix_fmt)
  let le = !self.pix_fmt.has_suffix("be")
  for i in 0..<rows {
    let row = base + i * stride
    if wide {
      let mut j = soff
      while j < ssize {
        let a = tiff_byte(buf, row + j)
        let b = tiff_byte(buf, row + j + 1)
        let c = tiff_byte(buf, row + j - soff)
        let d = tiff_byte(buf, row + j - soff + 1)
        let v = if le {
          (a | (b << 8)) + (c | (d << 8))
        } else {
          ((a << 8) | b) + ((c << 8) | d)
        }
        buf[row + j] = (if le { v & 0xFF } else { (v >> 8) & 0xFF }).to_byte()
        buf[row + j + 1] =
          (if le { (v >> 8) & 0xFF } else { v & 0xFF }).to_byte()
        j = j + 2
      }
    } else {
      let mut j = soff
      while j < ssize {
        buf[row + j] = ((tiff_byte(buf, row + j) + tiff_byte(buf, row + j - soff)) &
          0xFF).to_byte()
        j = j + 1
      }
    }
  }
}
