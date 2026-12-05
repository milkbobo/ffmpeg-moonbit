///|
/// TIFF image decoder: the strip-organized part of `tiff.c` of libavcodec.
/// Uncompressed, PackBits, LZW and Deflate strips, horizontal differencing
/// (predictor 2), palettes, gray, RGB, CMYK, YA, planar GBR and the subsampled
/// YCbCr layouts. Tiled images, fax, LZMA, embedded JPEG, Bayer patterns,
/// floating point samples and DNG are refused. This file holds the types and
/// the image file directory; `tiff_strip.mbt` decodes the strips and
/// `tiff_frame.mbt` puts the picture together.
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
/// A TIFF picture: `width` x `height` pixels in the native packing of `pix_fmt`
/// (an FFmpeg pixel-format name), its planes one after the other. `palette`
/// holds the 256 entries of a `pal8` picture as BGRA bytes, zeros otherwise.
pub(all) struct TiffImage {
  width : Int32
  height : Int32
  pix_fmt : String
  /// bits per sample
  bit_depth : Int32
  palette : Bytes
  data : Bytes
}

///|
pub fn TiffImage::width(self : TiffImage) -> Int32 {
  self.width
}

///|
pub fn TiffImage::height(self : TiffImage) -> Int32 {
  self.height
}

///|
pub fn TiffImage::pix_fmt(self : TiffImage) -> String {
  self.pix_fmt
}

///|
pub fn TiffImage::bit_depth(self : TiffImage) -> Int32 {
  self.bit_depth
}

///|
pub fn TiffImage::palette(self : TiffImage) -> Bytes {
  self.palette
}

///|
/// The planes one after the other, packed formats as they are stored.
pub fn TiffImage::data(self : TiffImage) -> Bytes {
  self.data
}

///|
priv suberror TiffFailure {
  TiffFailure(String)
}

///|
const TIFF_INT_MAX : Int64 = 2147483647L

///|
const TIFF_UINT_MAX : Int64 = 4294967295L

///|
priv struct TiffCtx {
  data : Bytes
  le : Bool
  palette : Array[Byte]
  /// chroma subsampling (horizontal, vertical)
  sub : Array[Int]
  mut width : Int
  mut height : Int
  /// bits per pixel, all samples together
  mut bpp : Int
  mut bppcount : Int
  mut palette_is_set : Bool
  mut compr : Int
  mut photometric : Int
  mut planar : Bool
  mut predictor : Int
  mut fill_order : Bool
  mut is_dng : Bool
  mut is_tiled : Bool
  mut is_thumbnail : Bool
  mut sub_ifd : Int
  mut rps : Int
  mut strips : Int
  mut strippos : Int
  mut stripoff : Int
  mut sot : Int
  mut stripsizesoff : Int
  mut stripsize : Int
  mut sstype : Int
  // set by `init_image`
  mut pix_fmt : String
  mut create_gray_palette : Bool
  /// `pal8` with fewer than eight bits per sample: the samples are expanded
  mut expand : Bool
  mut log2_cw : Int
  mut log2_ch : Int
}

///|
fn tiff_rd16(data : Bytes, le : Bool, pos : Int) -> Int {
  if pos < 0 || pos + 2 > data.length() {
    return 0
  }
  if le {
    data[pos].to_int() | (data[pos + 1].to_int() << 8)
  } else {
    (data[pos].to_int() << 8) | data[pos + 1].to_int()
  }
}

///|
fn tiff_rd32(data : Bytes, le : Bool, pos : Int) -> Int64 {
  if pos < 0 || pos + 4 > data.length() {
    return 0L
  }
  let b0 = data[pos].to_int64()
  let b1 = data[pos + 1].to_int64()
  let b2 = data[pos + 2].to_int64()
  let b3 = data[pos + 3].to_int64()
  if le {
    b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
  } else {
    (b0 << 24) | (b1 << 16) | (b2 << 8) | b3
  }
}

///|
/// `type_sizes` of `tiff_common.h`, zero for an unknown type.
fn tiff_type_size(typ : Int) -> Int {
  match typ {
    1 | 6 | 7 => 1
    2 => 100
    3 | 8 => 2
    4 | 9 | 11 | 13 => 4
    5 | 10 | 12 => 8
    _ => 0
  }
}

///|
/// `ff_tget`: a value of a BYTE, SHORT or LONG field, `TIFF_UINT_MAX` for any
/// other type.
fn tiff_tget(data : Bytes, le : Bool, typ : Int, pos : Int) -> Int64 {
  match typ {
    1 => if pos >= 0 && pos < data.length() { data[pos].to_int64() } else { 0L }
    3 => tiff_rd16(data, le, pos).to_int64()
    4 => tiff_rd32(data, le, pos)
    _ => TIFF_UINT_MAX
  }
}

///|
fn tiff_reverse(b : Byte) -> Byte {
  let mut v = b.to_int()
  v = ((v >> 1) & 0x55) | ((v & 0x55) << 1)
  v = ((v >> 2) & 0x33) | ((v & 0x33) << 2)
  v = ((v >> 4) & 0x0F) | ((v & 0x0F) << 4)
  v.to_byte()
}

///|
fn tiff_clamp(v : Int, lo : Int, hi : Int) -> Int {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
fn tiff_byte(buf : Array[Byte], at : Int) -> Int raise {
  if at < 0 || at >= buf.length() {
    raise TiffFailure("Invalid data when processing image")
  }
  buf[at].to_int()
}

///|
/// `horizontal_fill`: `width` packed samples of 1, 2 or 4 bits become eight,
/// four or two bytes each (the sample value) at `offset` samples of the row;
/// with any other `bpp` the bytes are copied as they are, or set to `c`.
fn tiff_hfill(
  bpp : Int,
  dst : Array[Byte],
  dstoff : Int,
  use_ptr : Bool,
  src : Array[Byte],
  srcoff : Int,
  c : Int,
  width : Int,
  offset : Int,
) -> Unit raise {
  if bpp == 1 || bpp == 2 || bpp == 4 {
    let per = 8 / bpp
    let mut w = width - 1
    while w >= 0 {
      let v = if use_ptr { tiff_byte(src, srcoff + w) } else { c }
      let base = dstoff + (w + offset) * per
      if base < 0 || base + per > dst.length() {
        raise TiffFailure("Invalid data when processing image")
      }
      for k in 0..<per {
        let shift = 8 - (k + 1) * bpp
        dst[base + k] = ((v >> shift) & ((1 << bpp) - 1)).to_byte()
      }
      w = w - 1
    }
  } else if use_ptr {
    if dstoff + offset < 0 ||
      dstoff + offset + width > dst.length() ||
      srcoff + width > src.length() {
      raise TiffFailure("Invalid data when processing image")
    }
    for i in 0..<width {
      dst[dstoff + offset + i] = src[srcoff + i]
    }
  } else {
    if dstoff + offset < 0 || dstoff + offset + width > dst.length() {
      raise TiffFailure("Invalid data when processing image")
    }
    for i in 0..<width {
      dst[dstoff + offset + i] = (c & 0xFF).to_byte()
    }
  }
}

///|
/// One entry of the image file directory at `pos`. Gives the position of the
/// next entry and the greatest tag number seen so far (tags must ascend,
/// except for StripByteCounts, which is tolerated out of order).
fn TiffCtx::decode_tag(
  self : TiffCtx,
  pos : Int,
  last_tag : Int,
) -> (Int, Int) raise {
  let d = self.data
  if pos < 0 || pos + 12 > d.length() {
    raise TiffFailure("Invalid data")
  }
  let tag = tiff_rd16(d, self.le, pos)
  let typ = tiff_rd16(d, self.le, pos + 2)
  let count = tiff_rd32(d, self.le, pos + 4)
  if typ <= 0 || typ >= 14 {
    raise TiffFailure("Invalid data")
  }
  let next = pos + 12
  // the EXIF, GPS and interoperability IFDs always hold an offset, as do
  // values that do not fit the four bytes of the entry
  let ifd_tag = tag == 0x8769 || tag == 0x8825 || tag == 0xA005
  let fits = tiff_type_size(typ).to_int64() * count <= 4L || typ == 2
  let mut at = pos + 8
  if ifd_tag || count > 4L || !fits {
    let o = tiff_rd32(d, self.le, pos + 8)
    at = if o > d.length().to_int64() { d.length() } else { o.to_int() }
  }
  if tag <= last_tag {
    raise TiffFailure("Invalid data")
  }
  let mut last = last_tag
  if tag != 0x117 {
    last = tag
  }
  let mut value = TIFF_UINT_MAX
  let mut value2 = 1L
  if count == 1L {
    match typ {
      1 | 3 | 4 => value = tiff_tget(d, self.le, typ, at)
      5 | 10 => {
        value = tiff_rd32(d, self.le, at)
        value2 = tiff_rd32(d, self.le, at + 4)
        if value2 == 0L {
          value2 = 1L
        }
      }
      2 => if count <= 4L { value = 0L } else { value = TIFF_UINT_MAX }
      _ => value = TIFF_UINT_MAX
    }
  }
  let big = value > TIFF_INT_MAX
  match tag {
    0xFE => { self.is_thumbnail = value != 0L }
    0x100 => {
      if big {
        raise TiffFailure("Invalid data")
      }
      self.width = value.to_int()
    }
    0x101 => {
      if big {
        raise TiffFailure("Invalid data")
      }
      self.height = value.to_int()
    }
    0x102 => {
      // BitsPerSample
      if count > 5L || count <= 0L {
        raise TiffFailure("Invalid data")
      }
      self.bppcount = count.to_int()
      if count == 1L {
        if big {
          raise TiffFailure("Invalid data")
        }
        self.bpp = value.to_int()
      } else if typ == 1 || typ == 3 || typ == 4 {
        let size = tiff_type_size(typ)
        if at < 0 || d.length() - at < size * count.to_int() {
          raise TiffFailure("Invalid data")
        }
        self.bpp = 0
        for i in 0..<count.to_int() {
          self.bpp = self.bpp + tiff_tget(d, self.le, typ, at + i * size).to_int()
        }
      } else {
        self.bpp = -1
      }
    }
    0x103 => {
      // Compression
      match value {
        1L | 5L | 8L | 32773L | 32946L => ()
        _ => raise TiffFailure("Unknown compression method")
      }
      self.compr = value.to_int()
      self.predictor = 0
    }
    0x106 => {
      // PhotometricInterpretation
      match value {
        0L | 1L | 2L | 3L | 5L | 6L => { self.photometric = value.to_int() }
        32803L | 34892L =>
          raise TiffFailure("Bayer and linear raw pictures are not supported")
        _ => raise TiffFailure("PhotometricInterpretation is unknown")
      }
    }
    0x10A => {
      // FillOrder
      if value != 1L && value != 2L {
        self.fill_order = false
      } else {
        self.fill_order = value == 2L
      }
    }
    0x111 => {
      // StripOffsets
      if count == 1L {
        if big {
          raise TiffFailure("Invalid data")
        }
        self.strippos = 0
        self.stripoff = value.to_int()
      } else {
        self.strippos = at
      }
      self.strips = if count > TIFF_INT_MAX { 2147483647 } else { count.to_int() }
      if self.strips == self.bppcount {
        self.rps = self.height
      }
      self.sot = typ
    }
    0x115 => {
      // SamplesPerPixel
      if count != 1L || value > 5L || value <= 0L {
        raise TiffFailure("Invalid data")
      }
      if self.bppcount == 1 {
        self.bpp = self.bpp * value.to_int()
      }
      self.bppcount = value.to_int()
    }
    0x116 => {
      // RowsPerStrip
      let mut v = value
      if v == 0L || (typ == 4 && v == TIFF_UINT_MAX) {
        v = self.height.to_int64()
      }
      if v > self.height.to_int64() {
        v = self.height.to_int64()
      }
      self.rps = v.to_int()
    }
    0x117 => {
      // StripByteCounts
      if count == 1L {
        if big {
          raise TiffFailure("Invalid data")
        }
        self.stripsizesoff = 0
        self.stripsize = value.to_int()
        self.strips = 1
      } else {
        self.stripsizesoff = at
      }
      self.strips = if count > TIFF_INT_MAX { 2147483647 } else { count.to_int() }
      self.sstype = typ
    }
    0x11C => { self.planar = value == 2L }
    0x13D => {
      if big {
        raise TiffFailure("Invalid data")
      }
      self.predictor = value.to_int()
    }
    0x140 => {
      // ColorMap: the red, green and blue tables one after the other
      let size = tiff_type_size(typ)
      let shift = (size - 1) << 3
      let n = count / 3L
      if at < 0 ||
        shift > 31 ||
        n > 256L ||
        d.length() - at < (n * size.to_int64() * 3L).to_int() {
        raise TiffFailure("Invalid data")
      }
      let n = n.to_int()
      for i in 0..<n {
        let r = (tiff_tget(d, self.le, typ, at + i * size) >> shift) & 0xFFL
        let g = (tiff_tget(d, self.le, typ, at + (n + i) * size) >> shift) & 0xFFL
        let b = (tiff_tget(d, self.le, typ, at + (2 * n + i) * size) >> shift) &
          0xFFL
        self.palette[i * 4] = b.to_byte()
        self.palette[i * 4 + 1] = g.to_byte()
        self.palette[i * 4 + 2] = r.to_byte()
        self.palette[i * 4 + 3] = b'\xFF'
      }
      self.palette_is_set = true
    }
    0x142 | 0x143 | 0x144 | 0x145 => { self.is_tiled = true }
    0x14A => {
      // SubIFDs: only the first offset is followed
      if count == 1L {
        self.sub_ifd = tiff_clamp(value.to_int(), 0, d.length())
      } else if count > 1L {
        self.sub_ifd = tiff_clamp(tiff_rd32(d, self.le, at).to_int(), 0, d.length())
      }
    }
    0x212 => {
      // YCbCrSubSampling
      if count != 2L {
        raise TiffFailure("Invalid data")
      }
      for i in 0..<2 {
        let v = tiff_tget(d, self.le, typ, at + i * tiff_type_size(typ))
        if v <= 0L {
          self.sub[i] = 1
          raise TiffFailure("Invalid data")
        }
        self.sub[i] = v.to_int()
      }
    }
    0x828D | 0x828E => raise TiffFailure("Bayer pictures are not supported")
    0xC612 => {
      if count == 4L {
        self.is_dng = true
      }
    }
    _ => ()
  }
  if self.bpp > 128 || self.bpp < 0 {
    self.bpp = 0
    raise TiffFailure("This format is not supported")
  }
  (next, last)
}

///|
/// The image file directory at `off`; the SubIFD of a thumbnail is the
/// picture that gets shown.
fn TiffCtx::read_ifd(self : TiffCtx, off0 : Int) -> Unit raise {
  let d = self.data
  let mut off = off0
  let mut last_off = 0
  let mut again = true
  while again {
    again = false
    self.is_thumbnail = false
    self.bppcount = 1
    self.bpp = 1
    self.photometric = -1
    self.compr = 1
    self.fill_order = false
    self.is_dng = false
    self.is_tiled = false
    let entries = tiff_rd16(d, self.le, off)
    if off < 0 || off + 2 > d.length() || d.length() - off - 2 < entries * 12 {
      raise TiffFailure("Invalid data")
    }
    let mut pos = off + 2
    let mut last_tag = 0
    for _ in 0..<entries {
      let (next, last) = self.decode_tag(pos, last_tag)
      pos = next
      last_tag = last
    }
    if self.sub_ifd > 0 && self.is_thumbnail {
      if self.sub_ifd <= last_off {
        raise TiffFailure("Requested entry not found")
      }
      last_off = self.sub_ifd
      off = self.sub_ifd
      if d.length() < off + 14 {
        raise TiffFailure("IFD offset is greater than image size")
      }
      self.sub_ifd = 0
      again = true
    }
  }
}

///|
/// `init_image`: the pixel format of the sample counts.
fn TiffCtx::init_image(self : TiffCtx) -> Unit raise {
  if self.bpp > 128 || self.bppcount >= 10 {
    raise TiffFailure("Unsupported image parameters")
  }
  let key = (if self.planar { 10000 } else { 0 }) + self.bpp * 10 + self.bppcount
  let le = self.le
  let yuv = match (self.sub[0], self.sub[1]) {
    (1, 1) => Some(("yuv444p", 0, 0))
    (2, 1) => Some(("yuv422p", 1, 0))
    (4, 1) => Some(("yuv411p", 2, 0))
    (1, 2) => Some(("yuv440p", 0, 1))
    (2, 2) => Some(("yuv420p", 1, 1))
    (4, 4) => Some(("yuv410p", 2, 2))
    _ => None
  }
  let fmt = match key {
    11 => if self.palette_is_set { "pal8" } else { "monoblack" }
    21 | 41 => {
      if !self.palette_is_set {
        self.create_gray_palette = true
      }
      "pal8"
    }
    81 => if self.palette_is_set { "pal8" } else { "gray8" }
    121 => "gray12"
    161 => if le { "gray16" } else { "gray16be" }
    162 => "ya8"
    243 =>
      if self.photometric == 6 {
        match yuv {
          Some((name, lw, lh)) => {
            self.log2_cw = lw
            self.log2_ch = lh
            name
          }
          None => raise TiffFailure("Unsupported YCbCr subsampling")
        }
      } else {
        "rgb24"
      }
    322 => if le { "ya16" } else { "ya16be" }
    324 => if self.photometric == 5 { "rgb0" } else { "rgba" }
    405 =>
      if self.photometric == 5 {
        "rgba"
      } else {
        raise TiffFailure("bpp=40 without PHOTOMETRIC_SEPARATED is unsupported")
      }
    483 => if le { "rgb48" } else { "rgb48be" }
    644 => if le { "rgba64" } else { "rgba64be" }
    10243 => "gbrp"
    10324 => "gbrap"
    10483 => if le { "gbrp16" } else { "gbrp16be" }
    10644 => if le { "gbrap16" } else { "gbrap16be" }
    _ => raise TiffFailure("This format is not supported")
  }
  if self.photometric == 6 && !fmt.has_prefix("yuv") {
    raise TiffFailure("Unsupported YCbCr variant")
  }
  self.pix_fmt = fmt
  self.expand = self.bpp < 8 && fmt == "pal8"
}
