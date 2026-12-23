// Texture block decompression, adapted from FFmpeg libavcodec/texturedsp.c.
// Moved to the restricted decoder package on 2026-12-08.
// Copyright (C) 2009 Benjamin Dobell, Glass Echidna
// Copyright (C) 2012 Matthäus G. "Anteru" Chajdas (http://anteru.net)
// Copyright (C) 2015 Vittorio Giovara <vittorio.giovara@gmail.com>
//
// Permission is hereby granted, free of charge, to any person obtaining a
// copy of this software and associated documentation files (the "Software"),
// to deal in the Software without restriction, including without limitation
// the rights to use, copy, modify, merge, publish, distribute, sublicense,
// and/or sell copies of the Software, and to permit persons to whom the
// Software is furnished to do so, subject to the following conditions:
// The above copyright notice and this permission notice shall be included
// in all copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS
// IN THE SOFTWARE.

///|
fn dds_color565(word : Int32) -> (Int32, Int32, Int32) {
  let r = (word >> 11) * 255 + 16
  let g = ((word >> 5) & 63) * 255 + 32
  let b = (word & 31) * 255 + 16
  ((r + r / 32) / 32, (g + g / 64) / 64, (b + b / 32) / 32)
}

///|
fn dds_colors(
  block : BytesView,
  offset : Int32,
  bc1 : Bool,
) -> FixedArray[Int32] {
  let c0 = block.unsafe_read_uint16_le(offset).to_int()
  let c1 = block.unsafe_read_uint16_le(offset + 2).to_int()
  let rgb0 = dds_color565(c0)
  let rgb1 = dds_color565(c1)
  fn rgba(r, g, b, a) {
    r | (g << 8) | (b << 16) | (a << 24)
  }
  fn mix(
    first : (Int32, Int32, Int32),
    second : (Int32, Int32, Int32),
    weight,
    sum,
  ) {
    let (r0, g0, b0) = first
    let (r1, g1, b1) = second
    rgba(
      (weight * r0 + r1) / sum,
      (weight * g0 + g1) / sum,
      (weight * b0 + b1) / sum,
      255,
    )
  }
  let (r0, g0, b0) = rgb0
  let (r1, g1, b1) = rgb1
  let three_colors = bc1 && c0 <= c1
  [
    rgba(r0, g0, b0, 255),
    rgba(r1, g1, b1, 255),
    if three_colors {
      mix(rgb0, rgb1, 1, 2)
    } else {
      mix(rgb0, rgb1, 2, 3)
    },
    if three_colors {
      0
    } else {
      mix(rgb1, rgb0, 2, 3)
    },
  ]
}

///|
/// BC3 alpha and BC4/5 channels share the same endpoint and index coding.
fn dds_channel(
  block : BytesView,
  offset : Int32,
  signed : Bool,
) -> (FixedArray[Int32], UInt64) {
  let bias = if signed { 128 } else { 0 }
  let a = block[offset].to_int() ^ bias
  let b = block[offset + 1].to_int() ^ bias
  let table = FixedArray::make(8, 0)
  table[0] = a
  table[1] = b
  let steps = if a > b { 7 } else { 5 }
  for i in 1..<steps {
    table[i + 1] = ((steps - i) * a + i * b) / steps
  }
  if steps == 5 {
    table[7] = 255
  }
  let mut codes = 0UL
  for i in 0..<6 {
    codes = codes | (block[offset + 2 + i].to_uint64() << (8 * i))
  }
  (table, codes)
}

///|
fn dds_channel_sample(
  channel : (FixedArray[Int32], UInt64),
  index : Int32,
) -> Int32 {
  let (table, codes) = channel
  table[((codes >> (3 * index)) & 7).to_int()]
}

///|
fn dds_expand_block(
  block : BytesView,
  format : DdsBlock,
  rgba : FixedArray[Byte],
) -> Unit {
  match format {
    Bc4(signed~) => {
      let channel = dds_channel(block, 0, signed)
      for i in 0..<16 {
        let gray = dds_channel_sample(channel, i).to_byte()
        rgba[4 * i] = gray
        rgba[4 * i + 1] = gray
        rgba[4 * i + 2] = gray
        rgba[4 * i + 3] = 255
      }
    }
    Bc5(signed~, swap_rg~) => {
      let red = dds_channel(block, if swap_rg { 8 } else { 0 }, signed)
      let green = dds_channel(block, if swap_rg { 0 } else { 8 }, signed)
      for i in 0..<16 {
        let r = dds_channel_sample(red, i)
        let g = dds_channel_sample(green, i)
        let squared = (255 * 255 - r * r - g * g) / 2
        let b = if squared > 0 {
          (squared.to_double().sqrt() + 0.5).to_int()
        } else {
          127
        }
        rgba[4 * i] = r.to_byte()
        rgba[4 * i + 1] = g.to_byte()
        rgba[4 * i + 2] = b.to_byte()
        rgba[4 * i + 3] = 255
      }
    }
    Bc1 | Bc2(_) | Bc3(_) | Bc3Ycocg(_) => {
      let bc1 = format is Bc1
      let offset = if bc1 { 0 } else { 8 }
      let colors = dds_colors(block, offset, bc1)
      let selectors = block.unsafe_read_uint32_le(offset + 4)
      let alpha_channel = if format is (Bc3(_) | Bc3Ycocg(_)) {
        Some(dds_channel(block, 0, false))
      } else {
        None
      }
      let premultiplied = match format {
        Bc2(premultiplied~) | Bc3(premultiplied~) => premultiplied
        _ => false
      }
      for i in 0..<16 {
        let color = colors[((selectors >> (2 * i)) & 3).reinterpret_as_int()]
        let a = match alpha_channel {
          Some(channel) => dds_channel_sample(channel, i)
          None if bc1 => (color >> 24) & 255
          None => ((block[i / 2].to_int() >> (4 * (i % 2))) & 15) * 17
        }
        for component in 0..<3 {
          let value = (color >> (8 * component)) & 255
          rgba[4 * i + component] = if premultiplied && a > 0 {
            (value * 255 / a).min(255).to_byte()
          } else {
            value.to_byte()
          }
        }
        rgba[4 * i + 3] = a.to_byte()
      }
      if format is Bc3Ycocg(scaled~) {
        for i in 0..<16 {
          let r = rgba[4 * i].to_int()
          let g = rgba[4 * i + 1].to_int()
          let b = rgba[4 * i + 2].to_int()
          let a = rgba[4 * i + 3].to_int()
          let s = if scaled { (b >> 3) + 1 } else { 1 }
          let co = (r - 128) / s
          let cg = (g - 128) / s
          rgba[4 * i] = dds_clip_u8(a + co - cg)
          rgba[4 * i + 1] = dds_clip_u8(a + cg)
          rgba[4 * i + 2] = dds_clip_u8(a - co - cg)
          rgba[4 * i + 3] = (if scaled { 255 } else { b }).to_byte()
        }
      }
    }
  }
}

///|
fn dds_decode_blocks(
  data : BytesView,
  width : Int32,
  height : Int32,
  format : DdsBlock,
) -> Bytes raise DdsFailure {
  let blocks_w = (width + 3) / 4
  let blocks_h = (height + 3) / 4
  let block_size = match format {
    Bc1 | Bc4(_) => 8
    _ => 16
  }
  if blocks_w * blocks_h * block_size > data.length() {
    raise DdsFailure("Truncated DDS blocks")
  }
  let output = FixedArray::make(width * height * 4, (0 : Byte))
  let rgba = FixedArray::make(64, (0 : Byte))
  for by in 0..<blocks_h {
    let rows = (height - 4 * by).min(4)
    for bx in 0..<blocks_w {
      let offset = (by * blocks_w + bx) * block_size
      dds_expand_block(data[offset:offset + block_size], format, rgba)
      let row_bytes = (width - 4 * bx).min(4) * 4
      for row in 0..<rows {
        let dst = ((4 * by + row) * width + 4 * bx) * 4
        for i in 0..<row_bytes {
          output[dst + i] = rgba[16 * row + i]
        }
      }
    }
  }
  Bytes::from_array(output[:])
}
