// Ported from FFmpeg libavcodec/flashsv.c:
// Copyright (C) 2004 Alex Beregszaszi
// Copyright (C) 2006 Benjamin Larsson
//
// This file is part of FFmpeg.
//
// FFmpeg is free software; you can redistribute it and/or
// modify it under the terms of the GNU Lesser General Public
// License as published by the Free Software Foundation; either
// version 2.1 of the License, or (at your option) any later version.
//
// FFmpeg is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU
// Lesser General Public License for more details.
//
// Distributed without warranty.
// LGPL-2.1-or-later. See LICENSE.md.

///|
/// Flash Screen Video v1/v2 decoder, following FFmpeg `libavcodec/flashsv.c`.
/// Output is packed BGR24 (`AV_PIX_FMT_BGR24`), in the same vertical order as
/// FFmpeg's decoder (Flash Screen Video stores blocks bottom-up).

///|
pub struct FlashSVFrame {
  width : Int32
  height : Int32
  data : Bytes
}

///|
pub struct FlashSVDecoder {
  ver : Int32
  mut width : Int32
  mut height : Int32
  mut block_width : Int32
  mut block_height : Int32
  mut frame : Array[Byte]?
  mut keyframe : Array[Byte]?
  mut key_blocks : Array[Bytes?]
}

///|
pub fn FlashSVDecoder::new(ver~ : Int32 = 1) -> FlashSVDecoder {
  { ver, width: 0, height: 0, block_width: 0, block_height: 0, frame: None,
    keyframe: None, key_blocks: [], }
}

///|
priv struct FsvBits {
  data : Bytes
  mut bitpos : Int32
}

///|
fn FsvBits::new(data : Bytes) -> FsvBits {
  { data, bitpos: 0 }
}

///|
fn FsvBits::read(self : FsvBits, n : Int32) -> Int32 {
  let mut v = 0
  for i in 0..<n {
    let p = self.bitpos + i
    if p < self.data.length() * 8 {
      let byte = self.data[p / 8].to_int()
      let bit = (byte >> (7 - p % 8)) & 1
      v = (v << 1) | bit
    } else {
      v = v << 1
    }
  }
  self.bitpos = self.bitpos + n
  v
}

///|
fn FsvBits::bits_left(self : FsvBits) -> Int32 {
  self.data.length() * 8 - self.bitpos
}

///|
fn FsvBits::byte_pos(self : FsvBits) -> Int32 {
  self.bitpos / 8
}

///|
fn FsvBits::skip(self : FsvBits, n : Int32) -> Unit {
  self.bitpos = self.bitpos + n
}

///|
fn fsv_palette() -> FixedArray[Int] {
  [
    0x000000, 0x333333, 0x666666, 0x999999, 0xCCCCCC, 0xFFFFFF, 0x330000,
    0x660000, 0x990000, 0xCC0000, 0xFF0000, 0x003300, 0x006600, 0x009900,
    0x00CC00, 0x00FF00, 0x000033, 0x000066, 0x000099, 0x0000CC, 0x0000FF,
    0x333300, 0x666600, 0x999900, 0xCCCC00, 0xFFFF00, 0x003333, 0x006666,
    0x009999, 0x00CCCC, 0x00FFFF, 0x330033, 0x660066, 0x990099, 0xCC00CC,
    0xFF00FF, 0xFFFF33, 0xFFFF66, 0xFFFF99, 0xFFFFCC, 0xFF33FF, 0xFF66FF,
    0xFF99FF, 0xFFCCFF, 0x33FFFF, 0x66FFFF, 0x99FFFF, 0xCCFFFF, 0xCCCC33,
    0xCCCC66, 0xCCCC99, 0xCCCCFF, 0xCC33CC, 0xCC66CC, 0xCC99CC, 0xCCFFCC,
    0x33CCCC, 0x66CCCC, 0x99CCCC, 0xFFCCCC, 0x999933, 0x999966, 0x9999CC,
    0x9999FF, 0x993399, 0x996699, 0x99CC99, 0x99FF99, 0x339999, 0x669999,
    0xCC9999, 0xFF9999, 0x666633, 0x666699, 0x6666CC, 0x6666FF, 0x663366,
    0x669966, 0x66CC66, 0x66FF66, 0x336666, 0x996666, 0xCC6666, 0xFF6666,
    0x333366, 0x333399, 0x3333CC, 0x3333FF, 0x336633, 0x339933, 0x33CC33,
    0x33FF33, 0x663333, 0x993333, 0xCC3333, 0xFF3333, 0x003366, 0x336600,
    0x660033, 0x006633, 0x330066, 0x663300, 0x336699, 0x669933, 0x993366,
    0x339966, 0x663399, 0x996633, 0x6699CC, 0x99CC66, 0xCC6699, 0x66CC99,
    0x9966CC, 0xCC9966, 0x99CCFF, 0xCCFF99, 0xFF99CC, 0x99FFCC, 0xCC99FF,
    0xFFCC99, 0x111111, 0x222222, 0x444444, 0x555555, 0xAAAAAA, 0xBBBBBB,
    0xDDDDDD, 0xEEEEEE,
  ]
}

///|
fn fsv_decode_hybrid(
  src : Bytes,
  frame : Array[Byte],
  image_height : Int32,
  y_pos : Int32,
  diff_height : Int32,
  x_pos : Int32,
  width : Int32,
  stride : Int32,
) -> Result[Unit, String] {
  let pal = fsv_palette()
  let mut sptr = 0
  let dx = image_height - (y_pos + 1 + diff_height)
  let mut y = dx + diff_height
  while y > dx {
    let mut dst = y * stride + x_pos * 3
    for _ in 0..<width {
      if sptr >= src.length() {
        return Err("flashsv: hybrid block truncated")
      }
      let b0 = src[sptr].to_int()
      if (b0 & 0x80) != 0 {
        if sptr + 2 > src.length() {
          return Err("flashsv: hybrid 15-bit pixel truncated")
        }
        let c = ((b0 & 0x7F) << 8) | src[sptr + 1].to_int()
        let b = c & 0x1F
        let g = (c >> 5) & 0x1F
        let r = (c >> 10) & 0x1F
        frame[dst] = ((b << 3) | (b >> 2)).to_byte()
        frame[dst + 1] = ((g << 3) | (g >> 2)).to_byte()
        frame[dst + 2] = ((r << 3) | (r >> 2)).to_byte()
        dst = dst + 3
        sptr = sptr + 2
      } else {
        let c = pal[b0]
        frame[dst] = (c & 0xFF).to_byte()
        frame[dst + 1] = ((c >> 8) & 0xFF).to_byte()
        frame[dst + 2] = ((c >> 16) & 0xFF).to_byte()
        dst = dst + 3
        sptr = sptr + 1
      }
    }
    y = y - 1
  }
  Ok(())
}

///|
fn fsv_last_32k(data : Bytes) -> Bytes {
  if data.length() <= 32768 {
    return data
  }
  let out : Array[Byte] = []
  let start = data.length() - 32768
  for i in start..<data.length() {
    out.push(data[i])
  }
  Bytes::from_array(out)
}

///|
/// Decode one Flash Screen Video packet. `keyframe` is the container keyframe
/// flag (used by version 2 only; version 1 ignores it).
pub fn FlashSVDecoder::decode(
  self : FlashSVDecoder,
  packet : Bytes,
  keyframe~ : Bool = true,
) -> Result[FlashSVFrame, String] {
  if self.ver != 1 && self.ver != 2 {
    return Err("flashsv: unsupported version")
  }
  if packet.length() < 4 {
    return Err("flashsv: packet too short")
  }
  let bits = FsvBits::new(packet)
  let block_width = 16 * (bits.read(4) + 1)
  let image_width = bits.read(12)
  let block_height = 16 * (bits.read(4) + 1)
  let image_height = bits.read(12)
  if image_width <= 0 || image_height <= 0 {
    return Err("flashsv: invalid image dimensions")
  }
  if self.ver == 2 {
    bits.skip(6)
    if bits.read(1) != 0 {
      return Err("flashsv: iframe unsupported")
    }
    if bits.read(1) != 0 {
      return Err("flashsv: custom palette unsupported")
    }
  }
  let h_blocks = image_width / block_width
  let h_part = image_width % block_width
  let v_blocks = image_height / block_height
  let v_part = image_height % block_height
  let cols = h_blocks + (if h_part != 0 { 1 } else { 0 })
  let rows = v_blocks + (if v_part != 0 { 1 } else { 0 })
  if h_blocks * v_blocks * 16 > bits.bits_left() {
    return Err("flashsv: packet too short for block table")
  }
  if self.width == 0 && self.height == 0 {
    self.width = image_width
    self.height = image_height
  }
  if self.width != image_width || self.height != image_height {
    return Err("flashsv: frame dimensions changed")
  }
  if self.block_width != block_width || self.block_height != block_height {
    self.block_width = block_width
    self.block_height = block_height
    self.key_blocks = []
  }
  let is_keyframe = self.ver == 2 && keyframe
  if is_keyframe {
    let cleared : Array[Bytes?] = []
    for _ in 0..<(cols * rows) {
      cleared.push(None)
    }
    self.key_blocks = cleared
  } else if self.ver == 2 && self.key_blocks.length() != cols * rows {
    let empty : Array[Bytes?] = []
    for _ in 0..<(cols * rows) {
      empty.push(None)
    }
    self.key_blocks = empty
  }
  let frame : Array[Byte] = match self.frame {
    Some(prev) => {
      let copy : Array[Byte] = []
      for b in prev {
        copy.push(b)
      }
      copy
    }
    None => Array::make(image_width * image_height * 3, b'\x00')
  }
  let old_keyframe : Array[Byte]? = self.keyframe
  let stride = image_width * 3
  let block_bytes = block_width * block_height * 3
  for j in 0..<rows {
    let y_pos = j * block_height
    let cur_blk_height = if j < v_blocks { block_height } else { v_part }
    for i in 0..<cols {
      let x_pos = i * block_width
      let cur_blk_width = if i < h_blocks { block_width } else { h_part }
      let blk_idx = i + j * cols
      let mut size = bits.read(16)
      if 8 * size > bits.bits_left() {
        return Err("flashsv: block extends past packet")
      }
      let mut color_depth = 0
      let mut has_diff = false
      let mut zlibprime_curr = false
      let mut zlibprime_prev = false
      let mut diff_start = 0
      let mut diff_height = cur_blk_height
      if self.ver == 2 && size != 0 {
        bits.skip(3)
        color_depth = bits.read(2)
        has_diff = bits.read(1) != 0
        zlibprime_curr = bits.read(1) != 0
        zlibprime_prev = bits.read(1) != 0
        if color_depth != 0 && color_depth != 2 {
          return Err("flashsv: invalid color depth")
        }
        if has_diff {
          if size < 3 {
            return Err("flashsv: block size too small for diff")
          }
          match old_keyframe {
            Some(_) => ()
            None => return Err("flashsv: inter frame without keyframe")
          }
          diff_start = bits.read(8)
          diff_height = bits.read(8)
          if diff_start + diff_height > cur_blk_height {
            return Err("flashsv: invalid diff block geometry")
          }
          size = size - 2
        }
        if zlibprime_curr {
          if size < 3 {
            return Err("flashsv: block size too small for zlibprime_curr")
          }
          let _col = bits.read(8)
          let _row = bits.read(8)
          return Err("flashsv: zlibprime_curr unsupported")
        }
        size = size - 1
      }
      if has_diff {
        match old_keyframe {
          Some(key) => {
            let mut off = (image_height - y_pos - 1) * stride + x_pos * 3
            for _ in 0..<cur_blk_height {
              for x in 0..<(cur_blk_width * 3) {
                frame[off + x] = key[off + x]
              }
              off = off - stride
            }
          }
          None => return Err("flashsv: inter frame without keyframe")
        }
      }
      if size != 0 {
        let comp_start = bits.byte_pos()
        if comp_start + size > packet.length() {
          return Err("flashsv: block data truncated")
        }
        let chunk : Array[Byte] = []
        for x in 0..<size {
          chunk.push(packet[comp_start + x])
        }
        let comp = Bytes::from_array(chunk)
        let inflated : Bytes = if zlibprime_prev {
          if blk_idx >= self.key_blocks.length() {
            return Err("flashsv: no keyframe block for priming")
          }
          match self.key_blocks[blk_idx] {
            Some(prev) =>
              match
                @image_decode.inflate_deflate_raw_history(
                  comp,
                  block_bytes,
                  fsv_last_32k(prev),
                ) {
                Ok(out) => out
                Err(e) => return Err("flashsv: primed deflate: " + e)
              }
            None => return Err("flashsv: no keyframe block for priming")
          }
        } else {
          match @image_decode.inflate_zlib(comp, block_bytes) {
            Ok(out) => out
            Err(e) => return Err("flashsv: " + e)
          }
        }
        bits.skip(8 * size)
        let y_adj = y_pos + diff_start
        if color_depth == 0 {
          if inflated.length() < cur_blk_width * 3 * diff_height {
            return Err("flashsv: inflated block too small")
          }
          let mut line = 0
          for k in 1..<=diff_height {
            let dst_row = image_height - y_adj - k
            let dst = dst_row * stride + x_pos * 3
            for x in 0..<(cur_blk_width * 3) {
              frame[dst + x] = inflated[line + x]
            }
            line = line + cur_blk_width * 3
          }
        } else {
          match
            fsv_decode_hybrid(
              inflated,
              frame,
              image_height,
              y_adj,
              diff_height,
              x_pos,
              cur_blk_width,
              stride,
            ) {
            Ok(_) => ()
            Err(e) => return Err(e)
          }
        }
        if is_keyframe {
          let stored : Array[Bytes?] = []
          for q in 0..<self.key_blocks.length() {
            stored.push(self.key_blocks[q])
          }
          stored[blk_idx] = Some(inflated)
          self.key_blocks = stored
        }
      }
    }
  }
  if is_keyframe {
    let key : Array[Byte] = []
    for b in frame {
      key.push(b)
    }
    self.keyframe = Some(key)
  }
  let next_frame : Array[Byte] = []
  for b in frame {
    next_frame.push(b)
  }
  self.frame = Some(next_frame)
  Ok({
    width: image_width,
    height: image_height,
    data: Bytes::from_array(frame),
  })
}