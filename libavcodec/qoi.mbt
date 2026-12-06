///|
/// QOI (Quite OK Image format) decoder and encoder: `qoidec.c` and `qoienc.c`
/// of libavcodec. RGB and RGBA pictures.
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
/// A QOI picture: `width` x `height` pixels, packed `rgb24` or `rgba`, its
/// rows from top to bottom.
pub(all) struct QoiImage {
  width : Int32
  height : Int32
  pix_fmt : String
  data : Bytes
}

///|
pub fn QoiImage::width(self : QoiImage) -> Int32 {
  self.width
}

///|
pub fn QoiImage::height(self : QoiImage) -> Int32 {
  self.height
}

///|
pub fn QoiImage::pix_fmt(self : QoiImage) -> String {
  self.pix_fmt
}

///|
/// The rows one after the other.
pub fn QoiImage::data(self : QoiImage) -> Bytes {
  self.data
}

///|
priv suberror QoiFailure {
  QoiFailure(String)
}

///|
const QOI_OP_DIFF : Int = 0x40

///|
const QOI_OP_LUMA : Int = 0x80

///|
const QOI_OP_RUN : Int = 0xC0

///|
const QOI_OP_RGB : Int = 0xFE

///|
const QOI_OP_RGBA : Int = 0xFF

///|
fn qoi_be32(data : Bytes, at : Int) -> Int {
  (data[at].to_int() << 24) |
  (data[at + 1].to_int() << 16) |
  (data[at + 2].to_int() << 8) |
  data[at + 3].to_int()
}

///|
fn qoi_color_hash(px : Array[Byte]) -> Int {
  (px[0].to_int() * 3 + px[1].to_int() * 5 + px[2].to_int() * 7 +
  px[3].to_int() * 11) &
  0x3F
}

///|
fn qoi_same(a : Array[Byte], b : Array[Byte]) -> Bool {
  a[0] == b[0] && a[1] == b[1] && a[2] == b[2] && a[3] == b[3]
}

///|
fn qoi_decode(data : Bytes) -> QoiImage raise {
  if data.length() < 20 {
    raise QoiFailure("Invalid data")
  }
  let w = qoi_be32(data, 4)
  let h = qoi_be32(data, 8)
  let channels = data[12].to_int()
  let space = data[13].to_int()
  if space > 1 {
    raise QoiFailure("Invalid data")
  }
  let pix_fmt = match channels {
    3 => "rgb24"
    4 => "rgba"
    _ => raise QoiFailure("Invalid data")
  }
  if w <= 0 || h <= 0 || w > 65536 || h > 65536 {
    raise QoiFailure("Invalid picture size")
  }
  let len = w * h * channels
  if len > 0x8000000 {
    raise QoiFailure("Picture is too large")
  }
  let frame = Array::make(len, b'\x00')
  let index = Array::make(64 * 4, b'\x00')
  let px : Array[Byte] = [0, 0, 0, 255]
  let mut run = 0
  let mut pos = 14
  let mut n = 0
  // the pixels the data does not reach stay as they are
  while n < len {
    if run > 0 {
      run = run - 1
    } else if data.length() - pos > 4 {
      let chunk = data[pos].to_int()
      pos = pos + 1
      if chunk == QOI_OP_RGB {
        for k in 0..<3 {
          px[k] = data[pos + k]
        }
        pos = pos + 3
      } else if chunk == QOI_OP_RGBA {
        for k in 0..<4 {
          px[k] = data[pos + k]
        }
        pos = pos + 4
      } else if (chunk & 0xC0) == 0 {
        let at = chunk * 4
        for k in 0..<4 {
          px[k] = index[at + k]
        }
      } else if (chunk & 0xC0) == QOI_OP_DIFF {
        px[0] = (px[0].to_int() + ((chunk >> 4) & 3) - 2).to_byte()
        px[1] = (px[1].to_int() + ((chunk >> 2) & 3) - 2).to_byte()
        px[2] = (px[2].to_int() + (chunk & 3) - 2).to_byte()
      } else if (chunk & 0xC0) == QOI_OP_LUMA {
        let b2 = data[pos].to_int()
        pos = pos + 1
        let vg = (chunk & 0x3F) - 32
        px[0] = (px[0].to_int() + vg - 8 + ((b2 >> 4) & 0xF)).to_byte()
        px[1] = (px[1].to_int() + vg).to_byte()
        px[2] = (px[2].to_int() + vg - 8 + (b2 & 0xF)).to_byte()
      } else {
        run = chunk & 0x3F
      }
      let at = qoi_color_hash(px) * 4
      for k in 0..<4 {
        index[at + k] = px[k]
      }
    } else {
      break
    }
    for k in 0..<channels {
      frame[n + k] = px[k]
    }
    n = n + channels
  }
  QoiImage::{ width: w, height: h, pix_fmt, data: Bytes::from_array(frame) }
}

///|
/// Decode a QOI picture.
pub fn av_qoi_decode(data : Bytes) -> Result[QoiImage, String] {
  try {
    Ok(qoi_decode(data))
  } catch {
    QoiFailure(msg) => Err(msg)
    _ => Err("Invalid data")
  }
}

///|
fn qoi_encode(image : QoiImage, linear : Bool) -> Bytes raise {
  let w = image.width.to_int()
  let h = image.height.to_int()
  let channels = match image.pix_fmt {
    "rgb24" => 3
    "rgba" => 4
    _ => raise QoiFailure("Pixel format not supported")
  }
  if w <= 0 || h <= 0 || w > 0x7FFFFFFF || h > 0x7FFFFFFF {
    raise QoiFailure("Invalid picture size")
  }
  let src = image.data
  if src.length() < w * h * channels {
    raise QoiFailure("the frame is shorter than the picture")
  }
  let out : Array[Byte] = []
  for b in b"qoif" {
    out.push(b)
  }
  for shift in [24, 16, 8, 0] {
    out.push(((w >> shift) & 0xFF).to_byte())
  }
  for shift in [24, 16, 8, 0] {
    out.push(((h >> shift) & 0xFF).to_byte())
  }
  out.push(channels.to_byte())
  out.push((if linear { 1 } else { 0 }).to_byte())
  let index = Array::make(64 * 4, b'\x00')
  let px_prev : Array[Byte] = [0, 0, 0, 255]
  let px : Array[Byte] = [0, 0, 0, 255]
  let mut run = 0
  let mut at = 0
  for _y in 0..<h {
    for _x in 0..<w {
      for k in 0..<channels {
        px[k] = src[at + k]
      }
      at = at + channels
      if qoi_same(px, px_prev) {
        run = run + 1
        if run == 62 {
          out.push((QOI_OP_RUN | (run - 1)).to_byte())
          run = 0
        }
      } else {
        if run > 0 {
          out.push((QOI_OP_RUN | (run - 1)).to_byte())
          run = 0
        }
        let index_pos = qoi_color_hash(px) * 4
        if index[index_pos] == px[0] &&
          index[index_pos + 1] == px[1] &&
          index[index_pos + 2] == px[2] &&
          index[index_pos + 3] == px[3] {
          out.push((index_pos >> 2).to_byte())
        } else {
          for k in 0..<4 {
            index[index_pos + k] = px[k]
          }
          if px[3] == px_prev[3] {
            // the differences as signed bytes
            let vr = ((px[0].to_int() - px_prev[0].to_int()) & 0xFF) << 24 >> 24
            let vg = ((px[1].to_int() - px_prev[1].to_int()) & 0xFF) << 24 >> 24
            let vb = ((px[2].to_int() - px_prev[2].to_int()) & 0xFF) << 24 >> 24
            let vg_r = ((vr - vg) & 0xFF) << 24 >> 24
            let vg_b = ((vb - vg) & 0xFF) << 24 >> 24
            if vr > -3 && vr < 2 && vg > -3 && vg < 2 && vb > -3 && vb < 2 {
              out.push(((QOI_OP_DIFF | ((vr + 2) << 4)) | ((vg + 2) << 2) | (vb + 2)).to_byte())
            } else if vg_r > -9 &&
              vg_r < 8 &&
              vg > -33 &&
              vg < 32 &&
              vg_b > -9 &&
              vg_b < 8 {
              out.push((QOI_OP_LUMA | (vg + 32)).to_byte())
              out.push((((vg_r + 8) << 4) | (vg_b + 8)).to_byte())
            } else {
              out.push(QOI_OP_RGB.to_byte())
              out.push(px[0])
              out.push(px[1])
              out.push(px[2])
            }
          } else {
            out.push(QOI_OP_RGBA.to_byte())
            out.push(px[0])
            out.push(px[1])
            out.push(px[2])
            out.push(px[3])
          }
        }
      }
      for k in 0..<4 {
        px_prev[k] = px[k]
      }
    }
  }
  if run != 0 {
    out.push((QOI_OP_RUN | (run - 1)).to_byte())
  }
  // the end marker
  for _ in 0..<7 {
    out.push(0)
  }
  out.push(1)
  Bytes::from_array(out)
}

///|
/// Encode a picture as QOI; `linear` sets the colorspace byte to sRGB-linear.
pub fn av_qoi_encode(
  image : QoiImage,
  linear~ : Bool = false,
) -> Result[Bytes, String] {
  try {
    Ok(qoi_encode(image, linear))
  } catch {
    QoiFailure(msg) => Err(msg)
    _ => Err("Invalid data")
  }
}
