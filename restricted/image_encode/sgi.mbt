///|
/// Silicon Graphics SGI image encoder: `sgienc.c` of libavcodec.
/// Upstream author credit: Todd Kirby <doubleshot@pacbell.net>; libavcodec/sgienc.c carry no copyright line (LGPL-2.1-or-later).
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
/// license, distributed without warranty. See LICENSE.md.
/// Moved to the restricted encoder package on 2026-12-08.

///|
priv suberror SgiFailure {
  SgiFailure(String)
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
    let mut count = @shared.ff_rle_count_pixels(data, at, w - x, bpc, true)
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
      count = @shared.ff_rle_count_pixels(data, at, w - x, bpc, false)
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
fn sgi_encode(image : @shared.SgiImage, rle : Bool) -> Bytes raise {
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
pub fn av_sgi_encode(image : @shared.SgiImage, rle~ : Bool = true) -> Result[Bytes, String] {
  try {
    Ok(sgi_encode(image, rle))
  } catch {
    SgiFailure(msg) => Err(msg)
    _ => Err("Invalid data")
  }
}
