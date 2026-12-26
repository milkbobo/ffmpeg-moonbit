///|
/// Silicon Graphics SGI image decoder: `sgidec.c` of libavcodec. Gray, RGB
/// and RGBA pictures with one or two bytes per channel, uncompressed or
/// run-length coded, one scanline or one channel per packet.
/// Upstream author credit: Todd Kirby <doubleshot@pacbell.net>; libavcodec/sgidec.c carry no copyright line (LGPL-2.1-or-later).
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
/// license, distributed without warranty. See LICENSE.md.
/// Moved to the restricted decoder package on 2026-12-08.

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
fn sgi_decode(data : Bytes) -> @shared.SgiImage raise {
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
  @shared.SgiImage::{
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
pub fn av_sgi_decode(data : Bytes) -> Result[@shared.SgiImage, String] {
  try {
    Ok(sgi_decode(data))
  } catch {
    SgiFailure(msg) => Err(msg)
    _ => Err("Invalid data")
  }
}
