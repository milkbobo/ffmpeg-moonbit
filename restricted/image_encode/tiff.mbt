///|
/// TIFF image encoder: `tiffenc.c` of libavcodec. Little-endian strips in
/// the pixel formats FFmpeg's encoder knows, uncompressed, PackBits, LZW or
/// Deflate (the last one through `av_zlib_compress`, so not byte for byte
/// what zlib writes).
/// Copyright (c) 2007 Bartlomiej Wolowiec
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
/// Moved to the restricted encoder package on 2026-12-08.

///|
/// A picture to write: `width` x `height` pixels in the native packing of
/// `pix_fmt` (an FFmpeg pixel-format name, the ones the TIFF decoder gives or
/// their `-le` spellings), its planes one after the other. A `pal8` picture
/// needs its 256-entry palette as BGRA bytes.
pub(all) struct TiffEncImage {
  width : Int32
  height : Int32
  pix_fmt : String
  data : Bytes
  palette : Bytes
}

///|
priv struct TiffEnc {
  buf : Array[Byte]
  /// the directory entries, twelve bytes each
  entries : Array[Byte]
  mut num_entries : Int
}

///|
priv struct TiffEncFormat {
  /// bits per sample
  depths : Array[Int]
  /// PhotometricInterpretation
  photo : Int
  log2_cw : Int
  log2_ch : Int
  alpha : Bool
}

///|
fn tiff_e16(out : Array[Byte], v : Int) -> Unit {
  out.push((v & 0xFF).to_byte())
  out.push(((v >> 8) & 0xFF).to_byte())
}

///|
fn tiff_e32(out : Array[Byte], v : Int) -> Unit {
  out.push((v & 0xFF).to_byte())
  out.push(((v >> 8) & 0xFF).to_byte())
  out.push(((v >> 16) & 0xFF).to_byte())
  out.push(((v >> 24) & 0xFF).to_byte())
}

///|
/// The start of a directory entry; the four value bytes follow.
fn TiffEnc::begin(self : TiffEnc, tag : Int, typ : Int, count : Int) -> Unit raise {
  if self.num_entries >= 32 {
    raise TiffFailure("too many directory entries")
  }
  tiff_e16(self.entries, tag)
  tiff_e16(self.entries, typ)
  tiff_e32(self.entries, count)
  self.num_entries = self.num_entries + 1
}

///|
/// `add_entry`: `vals` are the values of the field (a RATIONAL is two of
/// them); they go into the entry when they fit its four bytes, else after
/// the strips.
fn TiffEnc::add_entry(
  self : TiffEnc,
  tag : Int,
  typ : Int,
  count : Int,
  vals : Array[Int],
) -> Unit raise {
  self.begin(tag, typ, count)
  let size = if typ == 3 { 2 } else { 4 }
  if size * vals.length() <= 4 {
    let base = self.entries.length()
    for _ in 0..<4 {
      self.entries.push(0)
    }
    for k in 0..<vals.length() {
      for b in 0..<size {
        self.entries[base + size * k + b] =
          ((vals[k] >> (8 * b)) & 0xFF).to_byte()
      }
    }
  } else {
    tiff_e32(self.entries, self.buf.length())
    for v in vals {
      if typ == 3 {
        tiff_e16(self.buf, v)
      } else {
        tiff_e32(self.buf, v)
      }
    }
  }
}

///|
/// An ASCII field: `text` with its terminating zero.
fn TiffEnc::add_string(self : TiffEnc, tag : Int, text : String) -> Unit raise {
  let bytes : Array[Byte] = []
  for c in text {
    bytes.push((c.to_int() & 0xFF).to_byte())
  }
  bytes.push(0)
  self.begin(tag, 2, bytes.length())
  if bytes.length() <= 4 {
    for b in bytes {
      self.entries.push(b)
    }
    for _ in 0..<(4 - bytes.length()) {
      self.entries.push(0)
    }
  } else {
    tiff_e32(self.entries, self.buf.length())
    for b in bytes {
      self.buf.push(b)
    }
  }
}

///|
fn tiff_enc_format(pix_fmt : String) -> Result[TiffEncFormat, String] {
  let fmt : TiffEncFormat = match pix_fmt {
    "rgb24" => { depths: [8, 8, 8], photo: 2, log2_cw: 0, log2_ch: 0, alpha: false }
    "rgb48" | "rgb48le" =>
      { depths: [16, 16, 16], photo: 2, log2_cw: 0, log2_ch: 0, alpha: false }
    "rgba" =>
      { depths: [8, 8, 8, 8], photo: 2, log2_cw: 0, log2_ch: 0, alpha: true }
    "rgba64" | "rgba64le" =>
      { depths: [16, 16, 16, 16], photo: 2, log2_cw: 0, log2_ch: 0, alpha: true }
    "gray8" | "gray" =>
      { depths: [8], photo: 1, log2_cw: 0, log2_ch: 0, alpha: false }
    "gray8a" => { depths: [8, 8], photo: 1, log2_cw: 0, log2_ch: 0, alpha: true }
    "ya16" | "ya16le" =>
      { depths: [16, 16], photo: 1, log2_cw: 0, log2_ch: 0, alpha: true }
    "gray16" | "gray16le" =>
      { depths: [16], photo: 1, log2_cw: 0, log2_ch: 0, alpha: false }
    "monoblack" | "monob" =>
      { depths: [1], photo: 1, log2_cw: 0, log2_ch: 0, alpha: false }
    "monowhite" | "monow" =>
      { depths: [1], photo: 0, log2_cw: 0, log2_ch: 0, alpha: false }
    "pal8" => { depths: [8], photo: 3, log2_cw: 0, log2_ch: 0, alpha: false }
    "yuv444p" => { depths: [8, 8, 8], photo: 6, log2_cw: 0, log2_ch: 0, alpha: false }
    "yuv422p" => { depths: [8, 8, 8], photo: 6, log2_cw: 1, log2_ch: 0, alpha: false }
    "yuv411p" => { depths: [8, 8, 8], photo: 6, log2_cw: 2, log2_ch: 0, alpha: false }
    "yuv440p" => { depths: [8, 8, 8], photo: 6, log2_cw: 0, log2_ch: 1, alpha: false }
    "yuv420p" => { depths: [8, 8, 8], photo: 6, log2_cw: 1, log2_ch: 1, alpha: false }
    "yuv410p" => { depths: [8, 8, 8], photo: 6, log2_cw: 2, log2_ch: 2, alpha: false }
    _ => return Err("This color format is not supported")
  }
  Ok(fmt)
}

///|
/// `pack_yuv`: line `lnum` of a YCbCr picture as the file stores it, the
/// `sh x sv` block of luma samples followed by its two chroma ones.
fn tiff_enc_pack_yuv(
  line : Array[Byte],
  data : Bytes,
  w : Int,
  h : Int,
  sh : Int,
  sv : Int,
  lnum : Int,
) -> Unit {
  let cw = (w + sh - 1) / sh
  let ch = (h + sv - 1) / sv
  let odd = w % sh != 0 || h % sv != 0
  let crow = (lnum / sv) * cw
  for i in 0..<((w - 1) / sh + 1) {
    for j in 0..<sv {
      for k in 0..<sh {
        let mut y = lnum + j
        let mut x = i * sh + k
        if odd {
          y = @shared.tiff_clamp(y, 0, h - 1)
          x = @shared.tiff_clamp(x, 0, w - 1)
        }
        line.push(data[y * w + x])
      }
    }
    line.push(data[w * h + crow + i])
    line.push(data[w * h + cw * ch + crow + i])
  }
}

///|
fn tiff_enc_encode(
  image : TiffEncImage,
  compr : Int,
  dpi : Int,
  software : String,
) -> Bytes raise {
  let fmt = match tiff_enc_format(image.pix_fmt) {
    Ok(f) => f
    Err(e) => raise TiffFailure(e)
  }
  let w = image.width.to_int()
  let h = image.height.to_int()
  if w <= 0 || h <= 0 || w > 65536 || h > 65536 {
    raise TiffFailure("Invalid picture size")
  }
  if image.pix_fmt == "pal8" && image.palette.length() < 1024 {
    raise TiffFailure("a pal8 picture needs its palette")
  }
  let yuv = fmt.photo == 6
  let sh = 1 << fmt.log2_cw
  let sv = 1 << fmt.log2_ch
  // bits per pixel, averaged over the chroma subsampling
  let bpp = if yuv {
    ((8 << (fmt.log2_cw + fmt.log2_ch)) + 16) >> (fmt.log2_cw + fmt.log2_ch)
  } else {
    let mut b = 0
    for d in fmt.depths {
      b = b + d
    }
    b
  }
  // Deflate and LZW work best on whole pictures, the others on strips near 8 KiB
  let mut rps = if compr == 5 || compr == 32946 {
    h
  } else {
    let r = 8192 / (((w * bpp) >> 3) + 1)
    if r > 1 { r } else { 1 }
  }
  rps = ((rps - 1) / sv + 1) * sv
  let strips = (h - 1) / rps + 1
  let bytes_per_row = (((w - 1) / sh + 1) * bpp * sh * sv + 7) >> 3
  let data = image.data
  if !yuv && data.length() < bytes_per_row * h {
    raise TiffFailure("the frame is shorter than the picture")
  }
  let enc : TiffEnc = { buf: [], entries: [], num_entries: 0 }
  // header; the directory offset is written once the strips are in place
  tiff_e16(enc.buf, 0x4949)
  tiff_e16(enc.buf, 42)
  tiff_e32(enc.buf, 0)
  let sizes = Array::make(strips, 0)
  let offsets = Array::make(strips, 0)
  let line : Array[Byte] = []
  // a line of the file: line `n` of the frame, or `line` for YCbCr
  if compr == 32946 {
    // the whole strip is deflated at once
    let raw : Array[Byte] = []
    let mut j = 0
    while j < rps && j < h {
      if yuv {
        line.clear()
        tiff_enc_pack_yuv(line, data, w, h, sh, sv, j)
        raw.append(line)
      } else {
        for k in 0..<bytes_per_row {
          raw.push(data[j * bytes_per_row + k])
        }
      }
      j = j + sv
    }
    let z = av_zlib_compress(Bytes::from_array(raw))
    offsets[0] = enc.buf.length()
    for b in z {
      enc.buf.push(b)
    }
    sizes[0] = enc.buf.length() - offsets[0]
  } else {
    let lzw = tiff_lzw_enc(enc.buf)
    let mut i = 0
    while i < h {
      let si = i / rps
      if sizes[si] == 0 {
        offsets[si] = enc.buf.length()
        if compr == 5 {
          lzw.reset()
        }
      }
      if yuv {
        line.clear()
        tiff_enc_pack_yuv(line, data, w, h, sh, sv, i)
      }
      let written = if compr == 1 {
        // uncompressed
        if yuv {
          enc.buf.append(line)
          line.length()
        } else {
          for k in 0..<bytes_per_row {
            enc.buf.push(data[i * bytes_per_row + k])
          }
          bytes_per_row
        }
      } else if compr == 32773 {
        // PackBits, one row at a time
        let before = enc.buf.length()
        if yuv {
          tiff_packbits(enc.buf, Bytes::from_array(line), 0, line.length())
        } else {
          tiff_packbits(enc.buf, data, i * bytes_per_row, bytes_per_row)
        }
        enc.buf.length() - before
      } else {
        // LZW: the row joins the code stream of its strip
        if yuv {
          lzw.encode(Bytes::from_array(line), 0, line.length())
        } else {
          lzw.encode(data, i * bytes_per_row, bytes_per_row)
        }
      }
      sizes[si] = sizes[si] + written
      // a YCbCr line of the file covers `sv` rows
      if yuv {
        i = i + sv - 1
      }
      if compr == 5 && (i == h - 1 || i % rps == rps - 1) {
        sizes[i / rps] = sizes[i / rps] + lzw.flush()
      }
      i = i + 1
    }
  }
  // the directory
  let depths = fmt.depths
  enc.add_entry(0xFE, 4, 1, [0])
  enc.add_entry(0x100, 4, 1, [w])
  enc.add_entry(0x101, 4, 1, [h])
  enc.add_entry(0x102, 3, depths.length(), depths)
  enc.add_entry(0x103, 3, 1, [compr])
  enc.add_entry(0x106, 3, 1, [fmt.photo])
  enc.add_entry(0x111, 4, strips, offsets)
  enc.add_entry(0x115, 3, 1, [depths.length()])
  enc.add_entry(0x116, 4, 1, [rps])
  enc.add_entry(0x117, 4, strips, sizes)
  enc.add_entry(0x11A, 5, 1, [dpi, 1])
  enc.add_entry(0x11B, 5, 1, [dpi, 1])
  enc.add_entry(0x128, 3, 1, [2])
  if software != "" {
    enc.add_string(0x131, software)
  }
  if image.pix_fmt == "pal8" {
    let pal : Array[Int] = []
    // the file has the red, green and blue tables in turn
    for table in 0..<3 {
      for i in 0..<256 {
        pal.push(image.palette[i * 4 + (2 - table)].to_int() * 257)
      }
    }
    enc.add_entry(0x140, 3, 768, pal)
  }
  if fmt.alpha {
    enc.add_entry(0x152, 3, 1, [2])
  }
  if yuv {
    // according to CCIR Recommendation 601.1
    enc.add_entry(0x212, 3, 2, [sh, sv])
    enc.add_entry(0x214, 5, 6, [
      15, 1, 235, 1, 128, 1, 240, 1, 128, 1, 240, 1,
    ])
  }
  let ifd = enc.buf.length()
  tiff_e16(enc.buf, enc.num_entries)
  for b in enc.entries {
    enc.buf.push(b)
  }
  tiff_e32(enc.buf, 0)
  for b in 0..<4 {
    enc.buf[4 + b] = ((ifd >> (8 * b)) & 0xFF).to_byte()
  }
  Bytes::from_array(enc.buf)
}

///|
/// Encode a picture as a TIFF file. `compression` is `"packbits"` (the
/// default), `"raw"`, `"lzw"` or `"deflate"`; `dpi` goes into the resolution
/// tags; a `software` name is written as the Software tag unless empty.
pub fn av_tiff_encode(
  image : TiffEncImage,
  compression~ : String = "packbits",
  dpi~ : Int32 = 72,
  software~ : String = "",
) -> Result[Bytes, String] {
  let compr = match compression {
    "packbits" => 32773
    "raw" => 1
    "lzw" => 5
    "deflate" => 32946
    _ => return Err("Unsupported compression method")
  }
  try {
    Ok(tiff_enc_encode(image, compr, dpi.to_int(), software))
  } catch {
    TiffFailure(msg) => Err(msg)
    _ => Err("Invalid data")
  }
}
///|
priv suberror TiffFailure {
  TiffFailure(String)
}
