///|
/// A TIFF picture put together from its strips (`decode_frame` of `tiff.c`
/// without the DNG branches) and the public entry point.
/// Copyright (c) 2006 Konstantin Shishkov
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
/// Moved to the restricted decoder package on 2026-12-08.

///|
/// The planes of the frame: the bytes of one row and the number of rows of
/// each, in the order of the pixel format.
fn TiffCtx::layout(self : TiffCtx) -> (Array[Int], Array[Int]) {
  let w = self.width
  let h = self.height
  let cw = (w + (1 << self.log2_cw) - 1) >> self.log2_cw
  let ch = (h + (1 << self.log2_ch) - 1) >> self.log2_ch
  let rbytes : Array[Int] = []
  let rrows : Array[Int] = []
  if self.pix_fmt.has_prefix("yuv") {
    rbytes.push(w)
    rrows.push(h)
    rbytes.push(cw)
    rrows.push(ch)
    rbytes.push(cw)
    rrows.push(ch)
  } else if self.planar {
    for _ in 0..<self.bppcount {
      rbytes.push(w * self.bpp / 8 / self.bppcount)
      rrows.push(h)
    }
  } else if self.pix_fmt == "pal8" {
    rbytes.push(w)
    rrows.push(h)
  } else if self.pix_fmt == "monoblack" {
    rbytes.push((w + 7) >> 3)
    rrows.push(h)
  } else if self.pix_fmt == "gray12" {
    rbytes.push(w * 2)
    rrows.push(h)
  } else {
    // a CMYKA picture has five samples in the file and four bytes in the frame
    let pp = if self.pix_fmt == "rgba" || self.pix_fmt == "rgb0" {
      4
    } else if self.pix_fmt == "rgb24" {
      3
    } else if self.pix_fmt == "ya8" {
      2
    } else {
      self.bpp / 8
    }
    rbytes.push(w * pp)
    rrows.push(h)
  }
  (rbytes, rrows)
}

///|
fn TiffCtx::decode_strips(self : TiffCtx, frame : Array[Byte]) -> Unit raise {
  let w = self.width
  let h = self.height
  let (rbytes, rrows) = self.layout()
  let bases : Array[Int] = []
  let mut total = 0
  for p in 0..<rbytes.length() {
    bases.push(total)
    total = total + rbytes[p] * rrows[p]
  }
  // a CMYKA picture is read into a buffer with five bytes per pixel
  let use_five = self.photometric == 5 && self.pix_fmt == "rgba"
  let five = if use_five { Array::make(h * w * 5, b'\x00') } else { frame }
  // the planes of a planar picture with more than two come out as G, B, R
  let swap = self.planar && self.bppcount > 2
  // rows of a picture whose samples get expanded are padded
  let packed = (w * self.bpp + 7) >> 3
  let rowpad = packed * (8 / self.bpp)
  let size = self.data.length()
  let mut spos = self.strippos
  let mut sszpos = self.stripsizesoff
  let sstep = if self.sot == 1 {
    1
  } else if self.sot == 3 {
    2
  } else if self.sot == 4 {
    4
  } else {
    0
  }
  let zstep = if self.sstype == 1 {
    1
  } else if self.sstype == 3 {
    2
  } else if self.sstype == 4 {
    4
  } else {
    0
  }
  for plane in 0..<rbytes.length() {
    let q = if swap {
      if plane == 0 {
        2
      } else if plane == 1 {
        0
      } else if plane == 2 {
        1
      } else {
        plane
      }
    } else {
      plane
    }
    let base = bases[q]
    let row = rbytes[q]
    let mut i = 0
    while i < h {
      let ssize64 = if self.stripsizesoff != 0 {
        tiff_tget(self.data, self.le, self.sstype, sszpos)
      } else {
        self.stripsize.to_int64()
      }
      if self.stripsizesoff != 0 {
        sszpos = sszpos + zstep
      }
      let soff64 = if self.strippos != 0 {
        tiff_tget(self.data, self.le, self.sot, spos)
      } else {
        self.stripoff.to_int64()
      }
      if self.strippos != 0 {
        spos = spos + sstep
      }
      if soff64 > size.to_int64() || ssize64 > size.to_int64() - soff64 {
        raise TiffFailure("Invalid strip size/offset")
      }
      let soff = soff64.to_int()
      let ssize = ssize64.to_int()
      let lines = @shared.tiff_clamp(h - i, 0, self.rps)
      let src = Array::make(ssize, b'\x00')
      for k in 0..<ssize {
        src[k] = self.data[soff + k]
      }
      // a strip that fails ends its plane, the rows before it stay
      let ok = if use_five {
        (try {
          self.unpack_strip(frame, five, i * w * 5, w * 5, src, i, lines)
          true
        } catch {
          _ => false
        })
      } else if self.expand {
        let tmp = Array::make(lines * rowpad, b'\x00')
        let res = try {
          self.unpack_strip(frame, tmp, 0, rowpad, src, i, lines)
          true
        } catch {
          _ => false
        }
        for l in 0..<lines {
          for k in 0..<w {
            frame[base + (i + l) * row + k] = tmp[l * rowpad + k]
          }
        }
        res
      } else {
        (try {
          self.unpack_strip(
            frame,
            frame,
            base + i * row,
            row,
            src,
            i,
            lines,
          )
          true
        } catch {
          _ => false
        })
      }
      if !ok {
        break
      }
      i = i + self.rps
    }
    let decoded = @shared.tiff_clamp(i, 0, h)
    let buf = if use_five { five } else { frame }
    let bbase = if use_five { 0 } else { base }
    let bstride = if use_five { w * 5 } else { row }
    if self.predictor == 2 {
      if self.photometric == 6 {
        raise TiffFailure("predictor 2 with YUV is unsupported")
      }
      self.predict2(buf, bbase, bstride, decoded)
    }
    if self.photometric == 0 && !use_five {
      // WhiteIsZero: the samples are inverted
      let c = if self.pix_fmt == "pal8" { (1 << self.bpp) - 1 } else { 255 }
      for y in 0..<h {
        for x in 0..<row {
          let at = base + y * row + x
          frame[at] = (c - frame[at].to_int()).to_byte()
        }
      }
    }
    if self.photometric == 5 {
      // Separated (CMYK): the inks become RGB
      if self.pix_fmt == "rgb0" || self.pix_fmt == "rgba" {
        let x = if self.pix_fmt == "rgb0" { 4 } else { 5 }
        for y in 0..<h {
          for j in 0..<w {
            let s = y * bstride + x * j
            let k = 255 - tiff_byte(buf, s + 3)
            let r = (255 - tiff_byte(buf, s)) * k
            let g = (255 - tiff_byte(buf, s + 1)) * k
            let b = (255 - tiff_byte(buf, s + 2)) * k
            let d = base + y * row + 4 * j
            frame[d] = ((r * 257) >> 16).to_byte()
            frame[d + 1] = ((g * 257) >> 16).to_byte()
            frame[d + 2] = ((b * 257) >> 16).to_byte()
            frame[d + 3] = (if self.pix_fmt == "rgba" {
              tiff_byte(buf, s + 4)
            } else {
              255
            }).to_byte()
          }
        }
      } else if self.pix_fmt == "rgba64be" {
        for y in 0..<h {
          for j in 0..<w {
            let d = base + y * row + 8 * j
            let top = 65535L - ((tiff_byte(buf, d + 6).to_int64() << 8) |
              tiff_byte(buf, d + 7).to_int64())
            let r = (65535L - ((tiff_byte(buf, d).to_int64() << 8) |
              tiff_byte(buf, d + 1).to_int64())) *
              top
            let g = (65535L - ((tiff_byte(buf, d + 2).to_int64() << 8) |
              tiff_byte(buf, d + 3).to_int64())) *
              top
            let b = (65535L - ((tiff_byte(buf, d + 4).to_int64() << 8) |
              tiff_byte(buf, d + 5).to_int64())) *
              top
            let vr = ((r * 65537L) >> 32).to_int()
            let vg = ((g * 65537L) >> 32).to_int()
            let vb = ((b * 65537L) >> 32).to_int()
            frame[d] = (vr >> 8).to_byte()
            frame[d + 1] = (vr & 0xFF).to_byte()
            frame[d + 2] = (vg >> 8).to_byte()
            frame[d + 3] = (vg & 0xFF).to_byte()
            frame[d + 4] = (vb >> 8).to_byte()
            frame[d + 5] = (vb & 0xFF).to_byte()
            frame[d + 6] = (255).to_byte()
            frame[d + 7] = (255).to_byte()
          }
        }
      }
    }
  }
}

///|
fn tiff_header(data : Bytes) -> (Bool, Int64) raise {
  if data.length() < 8 {
    raise TiffFailure("Invalid TIFF header")
  }
  let le = match (data[0], data[1]) {
    (b'I', b'I') => true
    (b'M', b'M') => false
    _ => raise TiffFailure("Invalid TIFF header")
  }
  if tiff_rd16(data, le, 2) != 42 {
    raise TiffFailure("Invalid TIFF header")
  }
  let off64 = tiff_rd32(data, le, 4)
  if off64 >= (data.length() - 14).to_int64() {
    raise TiffFailure("IFD offset is greater than image size")
  }
  (le, off64)
}

///|
/// Decode one TIFF page starting at the IFD offset `off`, returning the
/// decoded picture and the next IFD offset from this IFD's header.
fn tiff_decode_page(
  data : Bytes,
  le : Bool,
  off : Int,
) -> (@shared.TiffImage, Int) raise {
  if off < 0 || off.to_int64() >= (data.length() - 14).to_int64() {
    raise TiffFailure("IFD offset is greater than image size")
  }
  let entries = tiff_rd16(data, le, off)
  if off + 2 + entries * 12 + 4 > data.length() {
    raise TiffFailure("Invalid data")
  }
  let next = tiff_rd32(data, le, off + 2 + entries * 12).to_int()
  let s : TiffCtx = {
    data,
    le,
    palette: Array::make(1024, b'\x00'),
    sub: [0, 0],
    width: 0,
    height: 0,
    bpp: 1,
    bppcount: 1,
    palette_is_set: false,
    compr: 1,
    photometric: -1,
    planar: false,
    predictor: 0,
    fill_order: false,
    is_dng: false,
    is_tiled: false,
    is_thumbnail: false,
    sub_ifd: 0,
    rps: 0,
    strips: 0,
    strippos: 0,
    stripoff: 0,
    sot: 0,
    stripsizesoff: 0,
    stripsize: 0,
    sstype: 0,
    pix_fmt: "",
    create_gray_palette: false,
    expand: false,
    log2_cw: 0,
    log2_ch: 0,
  }
  s.read_ifd(off)
  if s.is_dng {
    raise TiffFailure("DNG pictures are not supported")
  }
  if s.is_tiled {
    raise TiffFailure("Tiled TIFF pictures are not supported")
  }
  if s.strippos == 0 && s.stripoff == 0 {
    raise TiffFailure("Image data is missing")
  }
  s.init_image()
  if s.width <= 0 ||
    s.height <= 0 ||
    s.width > 65536 ||
    s.height > 65536 ||
    s.rps <= 0 ||
    (s.sub[1] > 0 && s.rps % s.sub[1] != 0) {
    raise TiffFailure("Invalid image size")
  }
  if s.strips == 1 && s.stripsize == 0 {
    s.stripsize = s.data.length() - s.stripoff
  }
  if s.stripsizesoff >= s.data.length() || s.strippos >= s.data.length() {
    raise TiffFailure("Invalid data")
  }
  let (rbytes, rrows) = s.layout()
  let mut total = 0
  for p in 0..<rbytes.length() {
    total = total + rbytes[p] * rrows[p]
  }
  if total > 0x8000000 {
    raise TiffFailure("Picture is too large")
  }
  let frame = Array::make(total, b'\x00')
  s.decode_strips(frame)
  let palette = Array::make(1024, b'\x00')
  if s.pix_fmt == "pal8" {
    if s.create_gray_palette {
      // the default grayscale palette
      for i in 0..<(1 << s.bpp) {
        let v = i * 255 / ((1 << s.bpp) - 1)
        palette[i * 4] = v.to_byte()
        palette[i * 4 + 1] = v.to_byte()
        palette[i * 4 + 2] = v.to_byte()
        palette[i * 4 + 3] = (255).to_byte()
      }
    } else {
      for i in 0..<1024 {
        palette[i] = s.palette[i]
      }
    }
  }
  let image : @shared.TiffImage = {
    width: s.width,
    height: s.height,
    pix_fmt: s.pix_fmt,
    bit_depth: (s.bpp / s.bppcount),
    palette: Bytes::from_array(palette),
    data: Bytes::from_array(frame),
  }
  (image, next)
}

///|
/// Decode a TIFF picture. Refuses tiled, fax, LZMA, JPEG-compressed, Bayer,
/// floating point and DNG files, and pictures over 128 MiB.
pub fn av_tiff_decode(data : Bytes) -> Result[@shared.TiffImage, String] {
  try {
    let (le, off64) = tiff_header(data)
    let (image, _) = tiff_decode_page(data, le, off64.to_int())
    Ok(image)
  } catch {
    TiffFailure(msg) => Err(msg)
    _ => Err("Invalid data")
  }
}

///|
/// Decode every page of a multi-page TIFF along the IFD chain. The next IFD
/// offset must strictly increase (preventing loops); up to 4096 pages are
/// accepted. Refuses the same unsupported TIFF variants as `av_tiff_decode`.
pub fn av_tiff_decode_pages(
  data : Bytes,
) -> Result[Array[@shared.TiffImage], String] {
  try {
    let (le, off64) = tiff_header(data)
    let mut off = off64.to_int()
    let mut last_off = -1
    let pages : Array[@shared.TiffImage] = []
    while true {
      if off <= last_off {
        raise TiffFailure("Non increasing TIFF IFD offset")
      }
      if pages.length() >= 4096 {
        raise TiffFailure("Too many TIFF pages")
      }
      let (image, next) = tiff_decode_page(data, le, off)
      pages.push(image)
      last_off = off
      if next == 0 {
        break
      }
      if next <= last_off {
        raise TiffFailure("Non increasing TIFF IFD offset")
      }
      if next.to_int64() >= (data.length() - 14).to_int64() {
        raise TiffFailure("IFD offset is greater than image size")
      }
      off = next
    }
    Ok(pages)
  } catch {
    TiffFailure(msg) => Err(msg)
    _ => Err("Invalid data")
  }
}
