///|
/// MoonBit port of the QuickTime Video (RPZA) decoder of FFmpeg 9.0.3
/// (`libavcodec/rpza.c`).
///
/// Original FFmpeg code is LGPL-2.1-or-later:
/// Copyright (C) 2003 The FFmpeg project, decoder by Roberto Togni. This
/// port keeps the same license and notices.
///
/// Ported on 2026-12-16. Covers the 0x80 skip, 0xa0 one-colour, 0xc0/0x20
/// four-colour and 0x00 sixteen-colour 4x4 block opcodes. FFmpeg emits
/// RGB555; this port expands each 5-bit component to packed RGB24.

///|
/// RPZA decoder session. The RGB canvas persists across frames because skip
/// blocks leave the previous picture in place.
pub struct RpzaDecoder {
  priv width : Int
  priv height : Int
  priv canvas : Array[Byte]
  priv mut errors : Int
}

///|
pub fn RpzaDecoder::new(width : Int32, height : Int32) -> RpzaDecoder {
  let w = width
  let h = height
  { width: w, height: h, canvas: legacy_rgb24_canvas(w, h), errors: 0 }
}

///|
pub fn RpzaDecoder::error_count(self : RpzaDecoder) -> Int {
  self.errors
}

///|
pub fn RpzaDecoder::flush(self : RpzaDecoder) -> Array[LegacyFrame] {
  ignore(self)
  []
}

///|
pub fn RpzaDecoder::reset(self : RpzaDecoder) -> Unit {
  self.errors = 0
  for i in 0..<self.canvas.length() {
    self.canvas[i] = b'\x00'
  }
}

///|
fn RpzaDecoder::put_linear(self : RpzaDecoder, pixel : Int, color : Int) -> Unit {
  if pixel >= 0 && pixel < self.width * self.height {
    legacy_put_rgb555(self.canvas, pixel * 3, color)
  }
}

///|
fn RpzaDecoder::write_block_color(
  self : RpzaDecoder,
  row_ptr : Int,
  pixel_ptr : Int,
  color : Int,
) -> Unit {
  let row_inc = self.width - 4
  let mut block_ptr = row_ptr + pixel_ptr
  for _y in 0..<4 {
    for _x in 0..<4 {
      self.put_linear(block_ptr, color)
      block_ptr += 1
    }
    block_ptr += row_inc
  }
}

///|
fn RpzaDecoder::decode_stream(self : RpzaDecoder, data : Bytes) -> Bool {
  let len = data.length()
  if len < 4 {
    return false
  }
  let mut pos = 4
  ignore(legacy_be32u(data, 0) & 0x00FFFFFF)
  let total_blocks_initial =
    ((self.width + 3) / 4) * ((self.height + 3) / 4)
  if total_blocks_initial / 32 > len - pos {
    return false
  }
  let stride = self.width
  let row_inc = stride - 4
  let mut row_ptr = 0
  let mut pixel_ptr = 0
  let mut total_blocks = total_blocks_initial
  let mut color_a = 0
  while pos < len {
    let mut opcode = legacy_rd8(data, pos)
    pos += 1
    let mut n_blocks = (opcode & 0x1F) + 1
    if (opcode & 0x80) == 0 {
      if pos >= len {
        return false
      }
      color_a = (opcode << 8) | legacy_rd8(data, pos)
      pos += 1
      opcode = 0
      if pos < len && (legacy_rd8(data, pos) & 0x80) != 0 {
        opcode = 0x20
        n_blocks = 1
      }
    }
    if n_blocks > total_blocks {
      n_blocks = total_blocks
    }
    match opcode & 0xE0 {
      0x80 => {
        for _ in 0..<n_blocks {
          if total_blocks < 1 {
            return false
          }
          pixel_ptr += 4
          if pixel_ptr >= self.width {
            pixel_ptr = 0
            row_ptr += stride * 4
          }
          total_blocks -= 1
        }
      }
      0xA0 => {
        if pos + 2 > len {
          return false
        }
        color_a = legacy_be16(data, pos)
        pos += 2
        for _ in 0..<n_blocks {
          if total_blocks < 1 {
            return false
          }
          self.write_block_color(row_ptr, pixel_ptr, color_a)
          pixel_ptr += 4
          if pixel_ptr >= self.width {
            pixel_ptr = 0
            row_ptr += stride * 4
          }
          total_blocks -= 1
        }
      }
      0xC0 | 0x20 => {
        if (opcode & 0xE0) == 0xC0 {
          if pos + 2 > len {
            return false
          }
          color_a = legacy_be16(data, pos)
          pos += 2
        }
        if pos + 2 > len {
          return false
        }
        let color_b = legacy_be16(data, pos)
        pos += 2
        let color4 = Array::make(4, 0)
        color4[0] = color_b
        color4[3] = color_a
        let mut ta = (color_a >> 10) & 0x1F
        let mut tb = (color_b >> 10) & 0x1F
        color4[1] = color4[1] | (((11 * ta + 21 * tb) >> 5) << 10)
        color4[2] = color4[2] | (((21 * ta + 11 * tb) >> 5) << 10)
        ta = (color_a >> 5) & 0x1F
        tb = (color_b >> 5) & 0x1F
        color4[1] = color4[1] | (((11 * ta + 21 * tb) >> 5) << 5)
        color4[2] = color4[2] | (((21 * ta + 11 * tb) >> 5) << 5)
        ta = color_a & 0x1F
        tb = color_b & 0x1F
        color4[1] = color4[1] | ((11 * ta + 21 * tb) >> 5)
        color4[2] = color4[2] | ((21 * ta + 11 * tb) >> 5)
        if len - pos < n_blocks * 4 {
          return false
        }
        for _ in 0..<n_blocks {
          if total_blocks < 1 {
            return false
          }
          let mut block_ptr = row_ptr + pixel_ptr
          for _y in 0..<4 {
            let index = legacy_rd8(data, pos)
            pos += 1
            for px in 0..<4 {
              let idx = (index >> (2 * (3 - px))) & 0x03
              self.put_linear(block_ptr, color4[idx])
              block_ptr += 1
            }
            block_ptr += row_inc
          }
          pixel_ptr += 4
          if pixel_ptr >= self.width {
            pixel_ptr = 0
            row_ptr += stride * 4
          }
          total_blocks -= 1
        }
      }
      0x00 => {
        if len - pos < 30 {
          return false
        }
        for _ in 0..<n_blocks {
          if total_blocks < 1 {
            return false
          }
          let mut block_ptr = row_ptr + pixel_ptr
          for py in 0..<4 {
            for px in 0..<4 {
              if py != 0 || px != 0 {
                color_a = legacy_be16(data, pos)
                pos += 2
              }
              self.put_linear(block_ptr, color_a)
              block_ptr += 1
            }
            block_ptr += row_inc
          }
          pixel_ptr += 4
          if pixel_ptr >= self.width {
            pixel_ptr = 0
            row_ptr += stride * 4
          }
          total_blocks -= 1
        }
      }
      _ => return false
    }
  }
  true
}

///|
pub fn RpzaDecoder::decode(
  self : RpzaDecoder,
  data : Bytes,
) -> Array[LegacyFrame] {
  let out : Array[LegacyFrame] = []
  if self.width <= 0 || self.height <= 0 {
    self.errors = self.errors + 1
    return out
  }
  if !self.decode_stream(data) {
    self.errors = self.errors + 1
    return out
  }
  out.push(legacy_copy_frame(self.width, self.height, self.canvas, None))
  out
}
