///|
/// Silicon Graphics SGI image decoder and encoder: `sgidec.c` and
/// `sgienc.c` of libavcodec. Gray, RGB and RGBA pictures with one or two
/// bytes per channel, uncompressed or run-length coded, one scanline or one
/// channel per packet.
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
/// An SGI picture. Decoding gives `width` x `height` pixels in the native
/// packing of `pix_fmt` (an FFmpeg pixel-format name: `gray`, `gray16be`,
/// `gbrp`, `gbrp16be`, `gbrap` or `gbrap16be`: one plane after the other, G,
/// B, R and A). Encoding takes the packed formats of FFmpeg's encoder instead
/// (`gray8`, `gray16le`, `gray16be`, `rgb24`, `rgba`, `rgb48le`, `rgb48be`,
/// `rgba64le`, `rgba64be`), `palette` is unused.
pub(all) struct SgiImage {
  width : Int32
  height : Int32
  pix_fmt : String
  palette : Bytes
  data : Bytes
}

///|
pub fn SgiImage::width(self : SgiImage) -> Int32 {
  self.width
}

///|
pub fn SgiImage::height(self : SgiImage) -> Int32 {
  self.height
}

///|
pub fn SgiImage::pix_fmt(self : SgiImage) -> String {
  self.pix_fmt
}

///|
pub fn SgiImage::palette(self : SgiImage) -> Bytes {
  self.palette
}

///|
pub fn SgiImage::data(self : SgiImage) -> Bytes {
  self.data
}

///|
priv suberror SgiFailure {
  SgiFailure(String)
}

///|
/// `expand_rle_row8`: one run-length coded line into `out` at `to`, `width`
/// bytes long, reading from `from` of `data`. The number of bytes written
/// and where the reading stopped.
fn sgi_rle_row8(
  out : Array[Byte],
  to : Int,
  width : Int,
  data : Bytes,
  from : Int,
) -> (Int, Int) raise {
  let size = data.length()
  let mut pos = from
  let mut at = to
  let end = to + width
  while at < end {
    if pos >= size {
      raise SgiFailure("Invalid data")
    }
    let pixel = data[pos].to_int()
    pos = pos + 1
    let count = pixel & 0x7F
    if count == 0 {
      break
    }
    if end - at < count {
      raise SgiFailure("Invalid pixel count")
    }
    if (pixel & 0x80) != 0 {
      // the literals are read without a check in FFmpeg: past the end of
      // the packet it reads its zero padding
      for _ in 0..<count {
        out[at] = if pos < size { data[pos] } else { b'\x00' }
        at = at + 1
        pos = pos + 1
      }
    } else {
      let value = if pos < size { data[pos] } else { b'\x00' }
      pos = pos + 1
      for _ in 0..<count {
        out[at] = value
        at = at + 1
      }
    }
  }
  (at - to, pos)
}

///|
/// `expand_rle_row16`: the same with two bytes per sample.
fn sgi_rle_row16(
  out : Array[Byte],
  to : Int,
  width : Int,
  data : Bytes,
  from : Int,
) -> (Int, Int) raise {
  let size = data.length()
  let mut pos = from
  let mut at = to
  let end = to + width * 2
  while at < end {
    if size - pos < 2 {
      raise SgiFailure("Invalid data")
    }
    let pixel = (data[pos].to_int() << 8) | data[pos + 1].to_int()
    pos = pos + 2
    let count = pixel & 0x7F
    if count == 0 {
      break
    }
    if (end - at) / 2 < count {
      raise SgiFailure("Invalid pixel count")
    }
    if (pixel & 0x80) != 0 {
      for _ in 0..<count {
        // the samples are read and written in native order: the two bytes
        // go as they are
        out[at] = if pos < size { data[pos] } else { b'\x00' }
        out[at + 1] = if pos + 1 < size { data[pos + 1] } else { b'\x00' }
        at = at + 2
        pos = pos + 2
      }
    } else {
      let hi = if pos < size { data[pos] } else { b'\x00' }
      let lo = if pos + 1 < size { data[pos + 1] } else { b'\x00' }
      pos = pos + 2
      for _ in 0..<count {
        out[at] = hi
        out[at + 1] = lo
        at = at + 2
      }
    }
  }
  ((at - to) / 2, pos)
}

///|
fn sgi_decode(data : Bytes) -> SgiImage raise {
  if data.length() < 512 {
    raise SgiFailure("buf_size too small")
  }
  if ((data[0].to_int() << 8) | data[1].to_int()) != 474 {
    raise SgiFailure("bad magic number")
  }
  let rle = data[2].to_int() != 0
  let bpc = data[3].to_int()
  let dimension = (data[4].to_int() << 8) | data[5].to_int()
  let width = (data[6].to_int() << 8) | data[7].to_int()
  let height = (data[8].to_int() << 8) | data[9].to_int()
  let ncomp = (data[10].to_int() << 8) | data[11].to_int()
  if bpc != 1 && bpc != 2 {
    raise SgiFailure("wrong channel number")
  }
  if dimension != 2 && dimension != 3 {
    raise SgiFailure("wrong dimension number")
  }
  let pix_fmt = match ncomp {
    1 => if bpc == 2 { "gray16be" } else { "gray" }
    3 => if bpc == 2 { "gbrp16be" } else { "gbrp" }
    4 => if bpc == 2 { "gbrap16be" } else { "gbrap" }
    _ => raise SgiFailure("wrong picture format")
  }
  if width <= 0 || height <= 0 {
    raise SgiFailure("Invalid dimension")
  }
  let rowbytes = width * bpc
  let plane = rowbytes * height
  let out = Array::make(plane * ncomp, b'\x00')
  // component 0 of the file is R, then G, B and A
  let planes : Array[Int] = if ncomp == 1 { [0] } else { [2, 0, 1, 3] }
  if rle {
    let table = height * ncomp * 4
    if table * 2 > data.length() - 512 {
      raise SgiFailure("Invalid data")
    }
    for z in 0..<ncomp {
      let mut dest = planes[z] * plane + (height - 1) * rowbytes
      for y in 0..<height {
        let at = 512 + (z * height + y) * 4
        let offset = (data[at].to_int() << 24) |
          (data[at + 1].to_int() << 16) |
          (data[at + 2].to_int() << 8) |
          data[at + 3].to_int()
        // `bytestream2_seek` keeps the offset inside the packet
        let from = if offset < 0 || offset > data.length() {
          0
        } else {
          offset
        }
        let got = if bpc == 1 {
          sgi_rle_row8(out, dest, width, data, from).0
        } else {
          sgi_rle_row16(out, dest, width, data, from).0
        }
        if got != width {
          raise SgiFailure("Invalid data")
        }
        dest = dest - rowbytes
      }
    }
  } else {
    if rowbytes * height * ncomp > data.length() - 512 {
      raise SgiFailure("Invalid data")
    }
    let mut pos = 512
    for z in 0..<ncomp {
      let mut dest = planes[z] * plane + (height - 1) * rowbytes
      for _ in 0..<height {
        for k in 0..<rowbytes {
          out[dest + k] = data[pos + k]
        }
        dest = dest - rowbytes
        pos = pos + rowbytes
      }
    }
  }
  {
    width,
    height,
    pix_fmt,
    palette: Bytes::make(0, b'\x00'),
    data: Bytes::from_array(out),
  }
}

///|
/// Decode an SGI picture (`sgidec.c`): gray, RGB and RGBA with one or two
/// bytes per channel, uncompressed or run-length coded.
pub fn av_sgi_decode(data : Bytes) -> Result[SgiImage, String] {
  try {
    Ok(sgi_decode(data))
  } catch {
    SgiFailure(msg) => Err(msg)
    _ => Err("Invalid data")
  }
}

///|
/// `sgi_rle_encode`: one line of `w` samples of `bpc` bytes at `from` of
/// `data`, appended to `out`; `None` when `limit` is passed.
fn sgi_rle_line(
  out : Array[Byte],
  data : Bytes,
  from : Int,
  w : Int,
  bpc : Int,
  limit : Int,
) -> Result[Int, Unit] {
  let begin = out.length()
  let mut x = 0
  let mut at = from
  while x < w {
    let mut count = targa_rle_count(data, at, w - x, bpc, true)
    if count > 1 {
      if limit - out.length() < bpc * 2 {
        return Err(())
      }
      if bpc == 2 {
        out.push(0)
      }
      out.push(count.to_byte())
      for k in 0..<bpc {
        out.push(data[at + k])
      }
    } else {
      count = targa_rle_count(data, at, w - x, bpc, false)
      if limit - out.length() < bpc * (count + 1) {
        return Err(())
      }
      if bpc == 2 {
        out.push(0)
      }
      out.push((count | 0x80).to_byte())
      for k in 0..<(bpc * count) {
        out.push(data[at + k])
      }
    }
    x = x + count
    at = at + bpc * count
  }
  Ok(out.length() - begin)
}

///|
fn sgi_encode(image : SgiImage, rle : Bool) -> Bytes raise {
  let w = image.width.to_int()
  let h = image.height.to_int()
  if w <= 0 || h <= 0 || w > 65535 || h > 65535 {
    raise SgiFailure("image dimensions too large")
  }
  let mut bpc = 1
  let mut pixmax = 0xFF
  let mut dimension = 3
  let mut depth = 1
  let bpp = match image.pix_fmt {
    "gray8" => {
      dimension = 2
      1
    }
    "rgb24" => {
      depth = 3
      3
    }
    "rgba" => {
      depth = 4
      4
    }
    "gray16le" | "gray16be" => {
      bpc = 2
      pixmax = 0xFFFF
      dimension = 2
      2
    }
    "rgb48le" | "rgb48be" => {
      bpc = 2
      pixmax = 0xFFFF
      depth = 3
      6
    }
    "rgba64le" | "rgba64be" => {
      bpc = 2
      pixmax = 0xFFFF
      depth = 4
      8
    }
    _ => raise SgiFailure("Pixel format not supported")
  }
  let data = image.data
  let picsize = w * h * bpp
  if data.length() < picsize {
    raise SgiFailure("the frame is shorter than the picture")
  }
  let out : Array[Byte] = []
  fn put16(v : Int) {
    out.push((v >> 8).to_byte())
    out.push(v.to_byte())
  }
  let put32 = fn(v : Int) {
    out.push((v >> 24).to_byte())
    out.push((v >> 16).to_byte())
    out.push((v >> 8).to_byte())
    out.push(v.to_byte())
  }
  put16(474)
  out.push(if rle { 1 } else { 0 })
  out.push(bpc.to_byte())
  put16(dimension)
  put16(w)
  put16(h)
  put16(depth)
  put32(0)
  put32(pixmax)
  put32(0)
  for _ in 0..<488 {
    out.push(0)
  }
  assert_eq(out.length(), 512)
  if rle {
    let tablesize = depth * h * 4
    let limit = 512 + bpc * (tablesize * 2 + depth * h * (2 * w + 1))
    for _ in 0..<(tablesize * 2) {
      out.push(0)
    }
    // the samples of one line, big-endian
    let line = Array::make(w * bpc, b'\x00')
    for z in 0..<depth {
      for y in 0..<h {
        // the lines go from the bottom up
        let row = (h - 1 - y) * w * bpp + z * bpc
        for x in 0..<w {
          if bpc == 1 {
            line[x] = data[row + x * bpp]
          } else if image.pix_fmt.has_suffix("le") {
            line[x * 2 + 1] = data[row + x * bpp]
            line[x * 2] = data[row + x * bpp + 1]
          } else {
            line[x * 2] = data[row + x * bpp]
            line[x * 2 + 1] = data[row + x * bpp + 1]
          }
        }
        at32(out, 512 + (z * h + y) * 4, out.length())
        let line_bytes = Bytes::from_array(line)
        let length = match sgi_rle_line(out, line_bytes, 0, w, bpc, limit) {
          Ok(n) => n
          Err(_) => raise SgiFailure("Invalid data")
        }
        if length < 1 {
          raise SgiFailure("Invalid data")
        }
        at32(out, 512 + tablesize + (z * h + y) * 4, length)
      }
    }
  } else {
    // one component after the other, their lines from the bottom up; the
    // samples of a two-byte component come out big-endian whatever the frame
    let rowbytes = w * bpp
    for z in 0..<depth {
      for y in 0..<h {
        let from = (h - 1 - y) * rowbytes
        for x in 0..<w {
          if bpc == 1 {
            out.push(data[from + x * bpp + z])
          } else if image.pix_fmt.has_suffix("le") {
            out.push(data[from + x * bpp + z * 2 + 1])
            out.push(data[from + x * bpp + z * 2])
          } else {
            out.push(data[from + x * bpp + z * 2])
            out.push(data[from + x * bpp + z * 2 + 1])
          }
        }
      }
    }
  }
  Bytes::from_array(out)
}

///|
fn at32(out : Array[Byte], at : Int, v : Int) -> Unit {
  out[at] = (v >> 24).to_byte()
  out[at + 1] = (v >> 16).to_byte()
  out[at + 2] = (v >> 8).to_byte()
  out[at + 3] = v.to_byte()
}

///|
/// Encode a picture as an SGI file, run-length coded when `rle` is set (the
/// default).
pub fn av_sgi_encode(image : SgiImage, rle~ : Bool = true) -> Result[Bytes, String] {
  try {
    Ok(sgi_encode(image, rle))
  } catch {
    SgiFailure(msg) => Err(msg)
    _ => Err("Invalid data")
  }
}
