///|
/// QOI (Quite OK Image format) decoder: `qoidec.c`
/// of libavcodec. RGB and RGBA pictures.
/// Upstream libavcodec/qoidec.c carries no copyright line (LGPL-2.1-or-later only).
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
priv suberror QoiFailure {
  QoiFailure(String)
}

///|
fn qoi_be32(data : Bytes, at : Int32) -> Int32 {
  (data[at].to_int() << 24) |
  (data[at + 1].to_int() << 16) |
  (data[at + 2].to_int() << 8) |
  data[at + 3].to_int()
}

///|
fn qoi_decode(data : Bytes) -> @shared.QoiImage raise {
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
  let size = w.to_int64() * h.to_int64() * channels.to_int64()
  if size > 0x8000000L {
    raise QoiFailure("Picture is too large")
  }
  let len = size.to_int()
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
      if chunk == @shared.QOI_OP_RGB {
        for k in 0..<3 {
          px[k] = data[pos + k]
        }
        pos = pos + 3
      } else if chunk == @shared.QOI_OP_RGBA {
        for k in 0..<4 {
          px[k] = data[pos + k]
        }
        pos = pos + 4
      } else if (chunk & 0xC0) == 0 {
        let at = chunk * 4
        for k in 0..<4 {
          px[k] = index[at + k]
        }
      } else if (chunk & 0xC0) == @shared.QOI_OP_DIFF {
        px[0] = (px[0].to_int() + ((chunk >> 4) & 3) - 2).to_byte()
        px[1] = (px[1].to_int() + ((chunk >> 2) & 3) - 2).to_byte()
        px[2] = (px[2].to_int() + (chunk & 3) - 2).to_byte()
      } else if (chunk & 0xC0) == @shared.QOI_OP_LUMA {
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
  @shared.QoiImage::{
    width: w,
    height: h,
    pix_fmt,
    data: Bytes::from_array(frame),
  }
}

///|
/// Decode a QOI picture.
pub fn av_qoi_decode(data : Bytes) -> Result[@shared.QoiImage, String] {
  Ok(qoi_decode(data)) catch {
    QoiFailure(msg) => Err(msg)
    _ => Err("Invalid data")
  }
}
