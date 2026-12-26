///|
/// QOI (Quite OK Image format) encoder: `qoienc.c`
/// of libavcodec. RGB and RGBA pictures.
/// Upstream libavcodec/qoienc.c carries no copyright line (LGPL-2.1-or-later only).
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
priv suberror QoiFailure {
  QoiFailure(String)
}

///|
fn qoi_same(a : Array[Byte], b : Array[Byte]) -> Bool {
  a[0] == b[0] && a[1] == b[1] && a[2] == b[2] && a[3] == b[3]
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
          out.push((@shared.QOI_OP_RUN | (run - 1)).to_byte())
          run = 0
        }
      } else {
        if run > 0 {
          out.push((@shared.QOI_OP_RUN | (run - 1)).to_byte())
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
              out.push(
                (@shared.QOI_OP_DIFF |
                ((vr + 2) << 4) |
                ((vg + 2) << 2) |
                (vb + 2)).to_byte(),
              )
            } else if vg_r > -9 &&
              vg_r < 8 &&
              vg > -33 &&
              vg < 32 &&
              vg_b > -9 &&
              vg_b < 8 {
              out.push((@shared.QOI_OP_LUMA | (vg + 32)).to_byte())
              out.push((((vg_r + 8) << 4) | (vg_b + 8)).to_byte())
            } else {
              out.push(@shared.QOI_OP_RGB.to_byte())
              out.push(px[0])
              out.push(px[1])
              out.push(px[2])
            }
          } else {
            out.push(@shared.QOI_OP_RGBA.to_byte())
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
    out.push((@shared.QOI_OP_RUN | (run - 1)).to_byte())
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
  Ok(qoi_encode(image, linear)) catch {
    QoiFailure(msg) => Err(msg)
    _ => Err("Invalid data")
  }
}
