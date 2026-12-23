///|
/// MoonBit port of the QuickTime Graphics (SMC) video decoder of FFmpeg
/// 9.0.3 (`libavcodec/smc.c`).
///
/// Original FFmpeg code is LGPL-2.1-or-later:
/// Copyright (C) 2003 The FFmpeg project, decoder by Mike Melanson. This
/// port keeps the same license and notices.
///
/// Ported on 2026-12-16. Covers block skipping, repeat-last-block and
/// repeat-last-pair, 1/2/4/8/16-colour 4x4 blocks and the rotating colour
/// tables. FFmpeg outputs PAL8; this port expands palette indices to packed
/// RGB24 using a supplied 256-entry RGB palette (or greyscale).

///|
/// SMC decoder session. Colour tables and the RGB canvas persist across
/// frames, matching the original context.
pub struct SmcDecoder {
  priv width : Int
  priv height : Int
  priv palette : Array[Byte]
  priv canvas : Array[Byte]
  priv color_pairs : Array[Int]
  priv color_quads : Array[Int]
  priv color_octets : Array[Int]
  priv mut errors : Int
}

///|
pub fn SmcDecoder::new(
  width : Int32,
  height : Int32,
  palette~ : Bytes? = None,
) -> SmcDecoder {
  let w = width
  let h = height
  {
    width: w,
    height: h,
    palette: legacy_palette(palette),
    canvas: legacy_rgb24_canvas(w, h),
    color_pairs: Array::make(256 * 2, 0),
    color_quads: Array::make(256 * 4, 0),
    color_octets: Array::make(256 * 8, 0),
    errors: 0,
  }
}

///|
pub fn SmcDecoder::error_count(self : SmcDecoder) -> Int {
  self.errors
}

///|
pub fn SmcDecoder::flush(self : SmcDecoder) -> Array[LegacyFrame] {
  ignore(self)
  []
}

///|
pub fn SmcDecoder::reset(self : SmcDecoder) -> Unit {
  self.errors = 0
  for i in 0..<self.canvas.length() {
    self.canvas[i] = b'\x00'
  }
  for i in 0..<self.color_pairs.length() {
    self.color_pairs[i] = 0
  }
  for i in 0..<self.color_quads.length() {
    self.color_quads[i] = 0
  }
  for i in 0..<self.color_octets.length() {
    self.color_octets[i] = 0
  }
}

///|
fn SmcDecoder::put_index(self : SmcDecoder, pixel : Int, index : Int) -> Unit {
  if pixel >= 0 && pixel < self.width * self.height {
    legacy_put_palette_pixel(self.canvas, pixel * 3, self.palette, index)
  }
}

///|
fn SmcDecoder::copy_rgb_pixel(self : SmcDecoder, dst : Int, src : Int) -> Unit {
  let total = self.width * self.height
  if dst < 0 || dst >= total || src < 0 || src >= total {
    return
  }
  let d = dst * 3
  let s = src * 3
  self.canvas[d] = self.canvas[s]
  self.canvas[d + 1] = self.canvas[s + 1]
  self.canvas[d + 2] = self.canvas[s + 2]
}

///|
fn SmcDecoder::copy_block(
  self : SmcDecoder,
  dst_start : Int,
  src_start : Int,
) -> Unit {
  for y in 0..<4 {
    for x in 0..<4 {
      self.copy_rgb_pixel(
        dst_start + y * self.width + x,
        src_start + y * self.width + x,
      )
    }
  }
}

///|
fn SmcDecoder::fill_block_index(
  self : SmcDecoder,
  start : Int,
  index : Int,
) -> Unit {
  for y in 0..<4 {
    for x in 0..<4 {
      self.put_index(start + y * self.width + x, index)
    }
  }
}

///|
fn SmcDecoder::advance(
  self : SmcDecoder,
  state : Array[Int],
) -> Unit {
  ignore(self)
  // state = [row_ptr, pixel_ptr, total_blocks, width, stride]
  let mut pixel_ptr = state[1] + 4
  let mut row_ptr = state[0]
  let width = state[3]
  let stride = state[4]
  if pixel_ptr >= width {
    pixel_ptr = 0
    row_ptr += stride * 4
  }
  state[0] = row_ptr
  state[1] = pixel_ptr
  state[2] = state[2] - 1
}

///|
fn SmcDecoder::decode_stream(self : SmcDecoder, data : Bytes) -> Bool {
  let len = data.length()
  if len < 4 {
    return false
  }
  let mut pos = 4
  let total = ((self.width + 3) / 4) * ((self.height + 3) / 4)
  let width = self.width
  let stride = width
  let image_size = self.height * stride
  let row_inc = stride - 4
  // [row_ptr, pixel_ptr, total_blocks, width, stride]
  let state = [0, 0, total, width, stride]
  let mut color_pair_index = 0
  let mut color_quad_index = 0
  let mut color_octet_index = 0
  while state[2] > 0 {
    let row_ptr = state[0]
    let pixel_ptr = state[1]
    if row_ptr >= image_size {
      return false
    }
    if pos >= len {
      return false
    }
    let opcode = legacy_rd8(data, pos)
    pos += 1
    let kind = opcode & 0xF0
    if kind == 0x00 || kind == 0x10 {
      let n_blocks = if (opcode & 0x10) != 0 {
        if pos >= len {
          return false
        }
        let v = 1 + legacy_rd8(data, pos)
        pos += 1
        v
      } else {
        1 + (opcode & 0x0F)
      }
      for _ in 0..<n_blocks {
        if state[2] < 1 {
          return false
        }
        self.advance(state)
      }
    } else if kind == 0x20 || kind == 0x30 {
      let n_blocks = if (opcode & 0x10) != 0 {
        if pos >= len {
          return false
        }
        let v = 1 + legacy_rd8(data, pos)
        pos += 1
        v
      } else {
        1 + (opcode & 0x0F)
      }
      if row_ptr == 0 && pixel_ptr == 0 {
        return false
      }
      let prev1 = if pixel_ptr == 0 {
        (row_ptr - width * 4) + width - 4
      } else {
        row_ptr + pixel_ptr - 4
      }
      for _ in 0..<n_blocks {
        if state[2] < 1 {
          return false
        }
        self.copy_block(state[0] + state[1], prev1)
        self.advance(state)
      }
    } else if kind == 0x40 || kind == 0x50 {
      let base_blocks = if (opcode & 0x10) != 0 {
        if pos >= len {
          return false
        }
        let v = 1 + legacy_rd8(data, pos)
        pos += 1
        v
      } else {
        1 + (opcode & 0x0F)
      }
      let n_blocks = base_blocks * 2
      if row_ptr == 0 && pixel_ptr < 8 {
        return false
      }
      let prev1 = if pixel_ptr == 0 {
        (row_ptr - width * 4) + width - 4 * 2
      } else if pixel_ptr == 4 {
        (row_ptr - width * 4) + row_inc
      } else {
        row_ptr + pixel_ptr - 4 * 2
      }
      let prev2 = if pixel_ptr == 0 {
        (row_ptr - width * 4) + row_inc
      } else {
        row_ptr + pixel_ptr - 4
      }
      let mut prev_flag = false
      for _ in 0..<n_blocks {
        if state[2] < 1 {
          return false
        }
        let src = if prev_flag { prev2 } else { prev1 }
        prev_flag = !prev_flag
        self.copy_block(state[0] + state[1], src)
        self.advance(state)
      }
    } else if kind == 0x60 || kind == 0x70 {
      let n_blocks = if (opcode & 0x10) != 0 {
        if pos >= len {
          return false
        }
        let v = 1 + legacy_rd8(data, pos)
        pos += 1
        v
      } else {
        1 + (opcode & 0x0F)
      }
      if pos >= len {
        return false
      }
      let pixel = legacy_rd8(data, pos)
      pos += 1
      for _ in 0..<n_blocks {
        if state[2] < 1 {
          return false
        }
        self.fill_block_index(state[0] + state[1], pixel)
        self.advance(state)
      }
    } else if kind == 0x80 || kind == 0x90 {
      let n_blocks = (opcode & 0x0F) + 1
      let base = if kind == 0x80 {
        let idx = color_pair_index
        for i in 0..<2 {
          if pos >= len {
            return false
          }
          self.color_pairs[idx * 2 + i] = legacy_rd8(data, pos)
          pos += 1
        }
        color_pair_index = (color_pair_index + 1) % 256
        idx * 2
      } else {
        if pos >= len {
          return false
        }
        let idx = legacy_rd8(data, pos)
        pos += 1
        idx * 2
      }
      for _ in 0..<n_blocks {
        if state[2] < 1 {
          return false
        }
        if pos + 2 > len {
          return false
        }
        let flags = legacy_be16(data, pos)
        pos += 2
        let mut flag_mask = 0x8000
        let mut block_ptr = state[0] + state[1]
        for _y in 0..<4 {
          for _x in 0..<4 {
            let pixel = if (flags & flag_mask) != 0 { base + 1 } else { base }
            flag_mask = flag_mask >> 1
            self.put_index(block_ptr, self.color_pairs[pixel])
            block_ptr += 1
          }
          block_ptr += row_inc
        }
        self.advance(state)
      }
    } else if kind == 0xA0 || kind == 0xB0 {
      let n_blocks = (opcode & 0x0F) + 1
      let base = if kind == 0xA0 {
        let idx = color_quad_index
        for i in 0..<4 {
          if pos >= len {
            return false
          }
          self.color_quads[idx * 4 + i] = legacy_rd8(data, pos)
          pos += 1
        }
        color_quad_index = (color_quad_index + 1) % 256
        idx * 4
      } else {
        if pos >= len {
          return false
        }
        let idx = legacy_rd8(data, pos)
        pos += 1
        idx * 4
      }
      for _ in 0..<n_blocks {
        if state[2] < 1 {
          return false
        }
        if pos + 4 > len {
          return false
        }
        let flags = legacy_be32u(data, pos)
        pos += 4
        let mut block_ptr = state[0] + state[1]
        let mut p = 0
        for _y in 0..<4 {
          for _x in 0..<4 {
            let idx = ((flags >> (30 - 2 * p)) & 3).to_int()
            self.put_index(block_ptr, self.color_quads[base + idx])
            block_ptr += 1
            p += 1
          }
          block_ptr += row_inc
        }
        self.advance(state)
      }
    } else if kind == 0xC0 || kind == 0xD0 {
      let n_blocks = (opcode & 0x0F) + 1
      let base = if kind == 0xC0 {
        let idx = color_octet_index
        for i in 0..<8 {
          if pos >= len {
            return false
          }
          self.color_octets[idx * 8 + i] = legacy_rd8(data, pos)
          pos += 1
        }
        color_octet_index = (color_octet_index + 1) % 256
        idx * 8
      } else {
        if pos >= len {
          return false
        }
        let idx = legacy_rd8(data, pos)
        pos += 1
        idx * 8
      }
      for _ in 0..<n_blocks {
        if state[2] < 1 {
          return false
        }
        if pos + 6 > len {
          return false
        }
        let val1 = legacy_be16(data, pos)
        let val2 = legacy_be16(data, pos + 2)
        let val3 = legacy_be16(data, pos + 4)
        pos += 6
        let flags_a : UInt64 = ((val1 & 0xFFF0).to_uint64() << 8) |
          (val2 >> 4).to_uint64()
        let flags_b : UInt64 = ((val3 & 0xFFF0).to_uint64() << 8) |
          ((val1 & 0x0F).to_uint64() << 8) |
          ((val2 & 0x0F).to_uint64() << 4) |
          (val3 & 0x0F).to_uint64()
        let mut block_ptr = state[0] + state[1]
        for py in 0..<4 {
          let flags = if py < 2 { flags_a } else { flags_b }
          let row_base = (py & 1) * 4
          for px in 0..<4 {
            let shift = 21 - (row_base + px) * 3
            let idx = ((flags >> shift) & 7).to_int()
            self.put_index(block_ptr, self.color_octets[base + idx])
            block_ptr += 1
          }
          block_ptr += row_inc
        }
        self.advance(state)
      }
    } else if kind == 0xE0 || kind == 0xF0 {
      let n_blocks = (opcode & 0x0F) + 1
      for _ in 0..<n_blocks {
        if state[2] < 1 {
          return false
        }
        if pos + 16 > len {
          return false
        }
        let mut block_ptr = state[0] + state[1]
        for _y in 0..<4 {
          for _x in 0..<4 {
            let idx = legacy_rd8(data, pos)
            pos += 1
            self.put_index(block_ptr, idx)
            block_ptr += 1
          }
          block_ptr += row_inc
        }
        self.advance(state)
      }
    }
  }
  true
}

///|
pub fn SmcDecoder::decode(
  self : SmcDecoder,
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
