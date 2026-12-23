///|
/// MoonBit port of the Microsoft Video 1 decoder of FFmpeg 9.0.3
/// (`libavcodec/msvideo1.c`).
///
/// Original FFmpeg code is LGPL-2.1-or-later:
/// Copyright (C) 2003 The FFmpeg project, decoder by Mike Melanson.
/// This port keeps the same license and notices. Ported on 2026-12-16.
///
/// FFmpeg outputs PAL8 in 8-bit mode and RGB555 in 16-bit mode; this port
/// expands palette entries and RGB555 values into the legacy package's
/// packed RGB24 canvas. The 4x4 block traversal, skip runs and 1/2/8-colour
/// flag words follow the original bottom-up block order.

///|
fn msvideo1_put_index(
  canvas : Array[Byte],
  width : Int,
  row : Int,
  col : Int,
  palette : Array[Byte],
  idx : Int,
) -> Unit {
  legacy_put_palette_pixel(canvas, (row * width + col) * 3, palette, idx)
}

///|
fn msvideo1_put_rgb555(
  canvas : Array[Byte],
  width : Int,
  row : Int,
  col : Int,
  color : Int,
) -> Unit {
  legacy_put_rgb555(canvas, (row * width + col) * 3, color)
}

///|
fn msvideo1_decode_8bit(
  canvas : Array[Byte],
  width : Int,
  height : Int,
  palette : Array[Byte],
  data : Bytes,
) -> Bool {
  let blocks_wide = width / 4
  let blocks_high = height / 4
  let mut total_blocks = blocks_wide * blocks_high
  let mut stream_ptr = 0
  let mut skip_blocks = 0
  let colors = Array::make(8, 0)
  let mut block_y = blocks_high
  while block_y > 0 {
    let row_base = block_y * 4 - 1
    let mut block_x = blocks_wide
    while block_x > 0 {
      if skip_blocks != 0 {
        skip_blocks -= 1
        total_blocks -= 1
        block_x -= 1
        continue
      }
      let col = (blocks_wide - block_x) * 4
      if stream_ptr + 2 > data.length() {
        return false
      }
      let byte_a = data[stream_ptr].to_int()
      let byte_b = data[stream_ptr + 1].to_int()
      stream_ptr += 2
      if byte_a == 0 && byte_b == 0 && total_blocks == 0 {
        return true
      } else if (byte_b & 0xFC) == 0x84 {
        skip_blocks = ((byte_b - 0x84) << 8) + byte_a - 1
      } else if byte_b < 0x80 {
        let mut flags = (byte_b << 8) | byte_a
        if stream_ptr + 2 > data.length() {
          return false
        }
        colors[0] = data[stream_ptr].to_int()
        colors[1] = data[stream_ptr + 1].to_int()
        stream_ptr += 2
        for pixel_y in 0..<4 {
          let row = row_base - pixel_y
          for pixel_x in 0..<4 {
            let idx = colors[(flags & 1) ^ 1]
            msvideo1_put_index(
              canvas,
              width,
              row,
              col + pixel_x,
              palette,
              idx,
            )
            flags = flags >> 1
          }
        }
      } else if byte_b >= 0x90 {
        let mut flags = (byte_b << 8) | byte_a
        if stream_ptr + 8 > data.length() {
          return false
        }
        for i in 0..<8 {
          colors[i] = data[stream_ptr + i].to_int()
        }
        stream_ptr += 8
        for pixel_y in 0..<4 {
          let row = row_base - pixel_y
          for pixel_x in 0..<4 {
            let idx = ((pixel_y & 2) << 1) + (pixel_x & 2) +
              ((flags & 1) ^ 1)
            msvideo1_put_index(
              canvas,
              width,
              row,
              col + pixel_x,
              palette,
              colors[idx],
            )
            flags = flags >> 1
          }
        }
      } else {
        for pixel_y in 0..<4 {
          let row = row_base - pixel_y
          for pixel_x in 0..<4 {
            msvideo1_put_index(
              canvas,
              width,
              row,
              col + pixel_x,
              palette,
              byte_a,
            )
          }
        }
      }
      total_blocks -= 1
      block_x -= 1
    }
    block_y -= 1
  }
  true
}

///|
fn msvideo1_decode_16bit(
  canvas : Array[Byte],
  width : Int,
  height : Int,
  data : Bytes,
) -> Bool {
  let blocks_wide = width / 4
  let blocks_high = height / 4
  let mut total_blocks = blocks_wide * blocks_high
  let mut stream_ptr = 0
  let mut skip_blocks = 0
  let colors = Array::make(8, 0)
  let mut block_y = blocks_high
  while block_y > 0 {
    let row_base = block_y * 4 - 1
    let mut block_x = blocks_wide
    while block_x > 0 {
      if skip_blocks != 0 {
        skip_blocks -= 1
        total_blocks -= 1
        block_x -= 1
        continue
      }
      let col = (blocks_wide - block_x) * 4
      if stream_ptr + 2 > data.length() {
        return false
      }
      let byte_a = data[stream_ptr].to_int()
      let byte_b = data[stream_ptr + 1].to_int()
      stream_ptr += 2
      if byte_a == 0 && byte_b == 0 && total_blocks == 0 {
        return true
      } else if (byte_b & 0xFC) == 0x84 {
        skip_blocks = ((byte_b - 0x84) << 8) + byte_a - 1
      } else if byte_b < 0x80 {
        let mut flags = (byte_b << 8) | byte_a
        if stream_ptr + 4 > data.length() {
          return false
        }
        colors[0] = data[stream_ptr].to_int() |
          (data[stream_ptr + 1].to_int() << 8)
        colors[1] = data[stream_ptr + 2].to_int() |
          (data[stream_ptr + 3].to_int() << 8)
        stream_ptr += 4
        if (colors[0] & 0x8000) != 0 {
          if stream_ptr + 12 > data.length() {
            return false
          }
          for i in 2..<8 {
            colors[i] = data[stream_ptr].to_int() |
              (data[stream_ptr + 1].to_int() << 8)
            stream_ptr += 2
          }
          for pixel_y in 0..<4 {
            let row = row_base - pixel_y
            for pixel_x in 0..<4 {
              let idx = ((pixel_y & 2) << 1) + (pixel_x & 2) +
                ((flags & 1) ^ 1)
              msvideo1_put_rgb555(
                canvas,
                width,
                row,
                col + pixel_x,
                colors[idx],
              )
              flags = flags >> 1
            }
          }
        } else {
          for pixel_y in 0..<4 {
            let row = row_base - pixel_y
            for pixel_x in 0..<4 {
              msvideo1_put_rgb555(
                canvas,
                width,
                row,
                col + pixel_x,
                colors[(flags & 1) ^ 1],
              )
              flags = flags >> 1
            }
          }
        }
      } else {
        let color = (byte_b << 8) | byte_a
        for pixel_y in 0..<4 {
          let row = row_base - pixel_y
          for pixel_x in 0..<4 {
            msvideo1_put_rgb555(canvas, width, row, col + pixel_x, color)
          }
        }
      }
      total_blocks -= 1
      block_x -= 1
    }
    block_y -= 1
  }
  true
}

///|
/// Microsoft Video 1 decoder session. Skipped blocks leave the previous
/// canvas content, matching FFmpeg's reused frame buffer.
pub struct Msvideo1Decoder {
  priv width : Int
  priv height : Int
  priv bpp : Int
  priv palette : Array[Byte]
  priv canvas : Array[Byte]
  priv mut errors : Int
}

///|
pub fn Msvideo1Decoder::new(
  width : Int32,
  height : Int32,
  bits_per_pixel~ : Int = 8,
  palette~ : Bytes? = None,
) -> Msvideo1Decoder {
  let w = width
  let h = height
  {
    width: w,
    height: h,
    bpp: bits_per_pixel,
    palette: legacy_palette(palette),
    canvas: legacy_rgb24_canvas(w, h),
    errors: 0,
  }
}

///|
pub fn Msvideo1Decoder::error_count(self : Msvideo1Decoder) -> Int {
  self.errors
}

///|
pub fn Msvideo1Decoder::flush(self : Msvideo1Decoder) -> Array[LegacyFrame] {
  for i in 0..<self.canvas.length() {
    self.canvas[i] = b'\x00'
  }
  []
}

///|
pub fn Msvideo1Decoder::reset(self : Msvideo1Decoder) -> Unit {
  self.errors = 0
  for i in 0..<self.canvas.length() {
    self.canvas[i] = b'\x00'
  }
}

///|
pub fn Msvideo1Decoder::decode(
  self : Msvideo1Decoder,
  data : Bytes,
) -> Array[LegacyFrame] {
  let out : Array[LegacyFrame] = []
  if self.width < 4 || self.height < 4 ||
    (self.bpp != 8 && self.bpp != 16) {
    self.errors += 1
    return out
  }
  let min_size = (self.width / 4) * (self.height / 4) / 512
  if data.length() < min_size {
    self.errors += 1
    return out
  }
  let ok = if self.bpp == 8 {
    msvideo1_decode_8bit(
      self.canvas,
      self.width,
      self.height,
      self.palette,
      data,
    )
  } else {
    msvideo1_decode_16bit(self.canvas, self.width, self.height, data)
  }
  if !ok {
    self.errors += 1
    return out
  }
  out.push(
    legacy_copy_frame(self.width, self.height, self.canvas, None),
  )
  out
}
