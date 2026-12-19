///|
/// MoonBit port of the Westwood Studios VQA (Vector Quantized Animation)
/// video decoder of FFmpeg 9.0.3 (`libavcodec/vqavideo.c`), PAL8 v1/v2
/// path.
///
/// Original FFmpeg code is LGPL-2.1-or-later:
/// Copyright (c) 2003 Mike Melanson, Copyright (c) 2021 Pekka Väänänen.
/// This port keeps the same license and notices.
///
/// The decoder handles the palette (CPL0), full codebook (CBF0/CBFZ),
/// partial codebook (CBP0/CBPZ), format80 RLE and VPTZ frame-map chunks for
/// VQA versions 1 and 2 in 8-bit paletted mode, and expands the PAL8 canvas
/// to packed RGB24 with the accumulated palette. The 15-bit hicolor mode
/// (`colors == 0`, typically VQA3) uses the CBF0/CBFZ codebook and the
/// VPTR/VPRZ block stream and expands RGB555LE vectors to RGB24. VQA3 with
/// a palette is rejected explicitly.

///|
let vqa_max_codebook_size = 2097152

///|
let vqa_tag_cbf0 = 0x43424630

///|
let vqa_tag_cbfz = 0x4342465A

///|
let vqa_tag_cbp0 = 0x43425030

///|
let vqa_tag_cbpz = 0x4342505A

///|
let vqa_tag_cpl0 = 0x43504C30

///|
let vqa_tag_cplz = 0x43504C5A

///|
let vqa_tag_vptz = 0x5650545A

///|
let vqa_tag_vptr = 0x56505452

///|
let vqa_tag_vprz = 0x5650525A

///|
priv struct VqaReader {
  data : Bytes
  mut pos : Int
}

///|
fn VqaReader::new(data : Bytes) -> VqaReader {
  { data, pos: 0 }
}

///|
fn VqaReader::left(self : VqaReader) -> Int {
  let left = self.data.length() - self.pos
  if left < 0 {
    0
  } else {
    left
  }
}

///|
fn VqaReader::get_u8(self : VqaReader) -> Int {
  if self.pos >= 0 && self.pos < self.data.length() {
    let v = self.data[self.pos].to_int()
    self.pos += 1
    v
  } else {
    0
  }
}

///|
fn VqaReader::peek_u8(self : VqaReader) -> Int {
  if self.pos >= 0 && self.pos < self.data.length() {
    self.data[self.pos].to_int()
  } else {
    0
  }
}

///|
fn VqaReader::get_le16(self : VqaReader) -> Int {
  let lo = self.get_u8()
  let hi = self.get_u8()
  lo | (hi << 8)
}

///|
fn VqaReader::get_be32(self : VqaReader) -> Int {
  let a = self.get_u8()
  let b = self.get_u8()
  let c = self.get_u8()
  let d = self.get_u8()
  (a << 24) | (b << 16) | (c << 8) | d
}

///|
fn VqaReader::skip(self : VqaReader, n : Int) -> Unit {
  if n <= 0 {
    return
  }
  let left = self.left()
  self.pos += if n < left {
    n
  } else {
    left
  }
}

///|
fn VqaReader::seek(self : VqaReader, pos : Int) -> Unit {
  if pos < 0 {
    self.pos = 0
  } else if pos > self.data.length() {
    self.pos = self.data.length()
  } else {
    self.pos = pos
  }
}

///|
fn VqaReader::get_buffer(
  self : VqaReader,
  dest : Array[Byte],
  off : Int,
  count : Int,
) -> Int {
  let mut n = count
  if n < 0 {
    n = 0
  }
  let left = self.left()
  if n > left {
    n = left
  }
  for i in 0..<n {
    if off + i >= 0 && off + i < dest.length() {
      dest[off + i] = self.data[self.pos + i]
    }
  }
  self.pos += n
  n
}

///|
/// Decode a format80 stream from the reader into `dest`. Returns an error
/// when an opcode would overflow the destination or copy outside it.
fn vqa_decode_format80(
  gb : VqaReader,
  src_size : Int,
  dest : Array[Byte],
  dest_size : Int,
  check_size : Bool,
) -> Result[Unit, String] {
  if src_size < 0 || src_size > gb.left() {
    return Err("vqa: format80 chunk size out of range")
  }
  let mut relative = false
  if gb.peek_u8() == 0x00 {
    relative = true
    ignore(gb.get_u8())
  }
  let start = gb.pos
  let mut dest_index = 0
  while gb.pos - start < src_size {
    let opcode = gb.get_u8()
    if opcode == 0x80 {
      break
    }
    if dest_index >= dest_size {
      return Err("vqa: format80 destination overflow")
    }
    if opcode == 0xFF {
      let count = gb.get_le16()
      let mut src_pos = gb.get_le16()
      if relative {
        src_pos = dest_index - src_pos
      }
      if dest_index + count > dest_size ||
        src_pos < 0 ||
        src_pos + count > dest_size {
        return Err("vqa: format80 copy out of range")
      }
      for i in 0..<count {
        dest[dest_index + i] = dest[src_pos + i]
      }
      dest_index += count
    } else if opcode == 0xFE {
      let count = gb.get_le16()
      let color = gb.get_u8().to_byte()
      if dest_index + count > dest_size {
        return Err("vqa: format80 fill out of range")
      }
      for i in 0..<count {
        dest[dest_index + i] = color
      }
      dest_index += count
    } else if (opcode & 0xC0) == 0xC0 {
      let count = (opcode & 0x3F) + 3
      let mut src_pos = gb.get_le16()
      if relative {
        src_pos = dest_index - src_pos
      }
      if dest_index + count > dest_size ||
        src_pos < 0 ||
        src_pos + count > dest_size {
        return Err("vqa: format80 copy out of range")
      }
      for i in 0..<count {
        dest[dest_index + i] = dest[src_pos + i]
      }
      dest_index += count
    } else if opcode > 0x80 {
      let count = opcode & 0x3F
      if dest_index + count > dest_size {
        return Err("vqa: format80 literal out of range")
      }
      ignore(gb.get_buffer(dest, dest_index, count))
      dest_index += count
    } else {
      let count = ((opcode & 0x70) >> 4) + 3
      let src_pos = gb.get_u8() | ((opcode & 0x0F) << 8)
      let src = dest_index - src_pos
      if dest_index + count > dest_size || src < 0 || src + count > dest_size {
        return Err("vqa: format80 relative copy out of range")
      }
      for i in 0..<count {
        dest[dest_index + i] = dest[src + i]
      }
      dest_index += count
    }
  }
  if check_size && dest_index < dest_size {
    for i in dest_index..<dest_size {
      dest[i] = b'\x00'
    }
  }
  Ok(())
}

///|
/// Decoder session for paletted Westwood VQA v1/v2 video.
pub struct VqaDecoder {
  priv width : Int
  priv height : Int
  priv vector_width : Int
  priv vector_height : Int
  priv version : Int
  priv hicolor : Bool
  priv codebook : Array[Byte]
  priv next_codebook_buffer : Array[Byte]
  priv mut next_codebook_buffer_index : Int
  priv decode_buffer : Array[Byte]
  priv decode_buffer_size : Int
  priv palette : Array[Int]
  priv mut partial_countdown : Int
  priv partial_count : Int
  priv frame : Array[Byte]
  priv mut errors : Int
}

///|
pub fn VqaDecoder::new(extradata : Bytes) -> Result[VqaDecoder, String] {
  if extradata.length() < 0x2A {
    return Err("vqa: expected a 42-byte VQHD header")
  }
  let version = extradata[0].to_int()
  if version < 1 || version > 3 {
    return Err("vqa: invalid VQA version")
  }
  let width = extradata[6].to_int() | (extradata[7].to_int() << 8)
  let height = extradata[8].to_int() | (extradata[9].to_int() << 8)
  let vector_width = extradata[10].to_int()
  let vector_height = extradata[11].to_int()
  let partial_count = extradata[13].to_int()
  let colors = (extradata[14].to_int() << 8) | extradata[15].to_int()
  let hicolor = colors == 0
  if vector_width != 4 || (vector_height != 2 && vector_height != 4) {
    return Err("vqa: invalid vector dimensions")
  }
  if width <= 0 || height <= 0 || width % vector_width != 0 ||
    height % vector_height != 0 {
    return Err("vqa: image size is not a multiple of the block size")
  }
  let codebook = Array::make(vqa_max_codebook_size, b'\x00')
  let next_codebook_buffer = Array::make(vqa_max_codebook_size, b'\x00')
  // Initialize the solid-color vectors.
  if vector_height == 4 {
    let mut idx = 0xFF00 * 16
    for i in 0..<256 {
      for _ in 0..<16 {
        codebook[idx] = i.to_byte()
        idx += 1
      }
    }
  } else {
    let mut idx = 0xF00 * 8
    for i in 0..<256 {
      for _ in 0..<8 {
        codebook[idx] = i.to_byte()
        idx += 1
      }
    }
  }
  let blocks = (width / vector_width) * (height / vector_height)
  let decode_buffer_size = blocks * 2
  let decode_buffer = Array::make(decode_buffer_size, b'\x00')
  let frame = Array::make(
    if hicolor {
      width * height * 3
    } else {
      width * height
    },
    b'\x00',
  )
  Ok({
    width,
    height,
    vector_width,
    vector_height,
    version,
    hicolor,
    codebook,
    next_codebook_buffer,
    next_codebook_buffer_index: 0,
    decode_buffer,
    decode_buffer_size,
    palette: Array::make(256, 0),
    partial_countdown: partial_count,
    partial_count,
    frame,
    errors: 0,
  })
}

///|
pub fn VqaDecoder::error_count(self : VqaDecoder) -> Int {
  self.errors
}

///|
pub fn VqaDecoder::flush(self : VqaDecoder) -> Array[LegacyFrame] {
  ignore(self)
  []
}

///|
pub fn VqaDecoder::reset(self : VqaDecoder) -> Unit {
  self.errors = 0
}

///|
fn VqaDecoder::decode_pal8(self : VqaDecoder, packet : Bytes) -> Result[Unit, String] {
  let gb = VqaReader::new(packet)
  let mut cbf0 = -1
  let mut cbfz = -1
  let mut cbp0 = -1
  let mut cbpz = -1
  let mut cpl0 = -1
  let mut cplz = -1
  let mut vptz = -1
  while gb.left() >= 8 {
    let chunk_type = gb.get_be32()
    let index = gb.pos
    let chunk_size = gb.get_be32()
    if chunk_size < 0 {
      return Err("vqa: invalid negative chunk size")
    }
    if chunk_type == vqa_tag_cbf0 {
      cbf0 = index
    } else if chunk_type == vqa_tag_cbfz {
      cbfz = index
    } else if chunk_type == vqa_tag_cbp0 {
      cbp0 = index
    } else if chunk_type == vqa_tag_cbpz {
      cbpz = index
    } else if chunk_type == vqa_tag_cpl0 {
      cpl0 = index
    } else if chunk_type == vqa_tag_cplz {
      cplz = index
    } else if chunk_type == vqa_tag_vptz {
      vptz = index
    }
    let byte_skip = chunk_size & 1
    gb.skip(chunk_size + byte_skip)
  }

  if cpl0 >= 0 && cplz >= 0 {
    return Err("vqa: found both CPL0 and CPLZ chunks")
  }
  // CPLZ is not handled by FFmpeg; the palette is left unchanged.
  if cpl0 >= 0 {
    gb.seek(cpl0)
    let chunk_size = gb.get_be32()
    if chunk_size < 0 || chunk_size / 3 > 256 || chunk_size > gb.left() {
      return Err("vqa: invalid palette chunk size")
    }
    let count = chunk_size / 3
    for i in 0..<count {
      let r = (gb.get_u8() * 4) & 0xFF
      let g = (gb.get_u8() * 4) & 0xFF
      let b = (gb.get_u8() * 4) & 0xFF
      let mut color = 0xff000000 | (r << 16) | (g << 8) | b
      color = color | ((color >> 6) & 0x30303)
      self.palette[i] = color
    }
  }

  if cbf0 >= 0 && cbfz >= 0 {
    return Err("vqa: found both CBF0 and CBFZ chunks")
  }
  if cbfz >= 0 {
    gb.seek(cbfz)
    let chunk_size = gb.get_be32()
    match
      vqa_decode_format80(
        gb,
        chunk_size,
        self.codebook,
        vqa_max_codebook_size,
        false,
      ) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  if cbf0 >= 0 {
    gb.seek(cbf0)
    let chunk_size = gb.get_be32()
    if chunk_size < 0 || chunk_size > vqa_max_codebook_size {
      return Err("vqa: CBF0 chunk too large")
    }
    ignore(gb.get_buffer(self.codebook, 0, chunk_size))
  }

  if vptz < 0 {
    return Err("vqa: no VPTZ chunk found")
  }
  gb.seek(vptz)
  let chunk_size = gb.get_be32()
  match
    vqa_decode_format80(
      gb,
      chunk_size,
      self.decode_buffer,
      self.decode_buffer_size,
      true,
    ) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }

  if self.version == 3 {
    return Err("vqa: VQA3 does not use a color palette")
  }
  let index_shift = if self.vector_height == 4 {
    4
  } else {
    3
  }
  let blocks_x = self.width / self.vector_width
  let blocks_y = self.height / self.vector_height
  let mut block_no = 0
  for by in 0..<blocks_y {
    let y = by * self.vector_height
    for bx in 0..<blocks_x {
      let x = bx * 4
      let mut pixel_ptr = y * self.width + x
      let mut vector_index = 0
      let mut lines = 0
      if self.version == 1 {
        let lobyte = self.decode_buffer[block_no * 2].to_int()
        let hibyte = self.decode_buffer[block_no * 2 + 1].to_int()
        vector_index = ((hibyte << 8) | lobyte) >> 3
        vector_index = vector_index << index_shift
        lines = self.vector_height
        if hibyte == 0xFF {
          let value = (255 - lobyte).to_byte()
          for _r in 0..<lines {
            for i in 0..<4 {
              self.frame[pixel_ptr + i] = value
            }
            pixel_ptr += self.width
          }
          lines = 0
        }
      } else {
        let lobyte = self.decode_buffer[block_no].to_int()
        let hibyte = self.decode_buffer[blocks_x * blocks_y + block_no].to_int()
        vector_index = (hibyte << 8) | lobyte
        vector_index = vector_index << index_shift
        lines = self.vector_height
      }
      if lines > 0 &&
        (
          vector_index < 0 ||
          vector_index + lines * 4 > vqa_max_codebook_size
        ) {
        return Err("vqa: codebook index out of range")
      }
      while lines > 0 {
        for i in 0..<4 {
          self.frame[pixel_ptr + i] = self.codebook[vector_index + i]
        }
        vector_index += 4
        pixel_ptr += self.width
        lines -= 1
      }
      block_no += 1
    }
  }

  if cbp0 >= 0 && cbpz >= 0 {
    return Err("vqa: found both CBP0 and CBPZ chunks")
  }
  if cbp0 >= 0 {
    gb.seek(cbp0)
    let chunk_size = gb.get_be32()
    if chunk_size < 0 ||
      chunk_size > vqa_max_codebook_size - self.next_codebook_buffer_index {
      return Err("vqa: CBP0 chunk too large")
    }
    if gb.get_buffer(
      self.next_codebook_buffer,
      self.next_codebook_buffer_index,
      chunk_size,
    ) != chunk_size {
      return Err("vqa: truncated CBP0 partial codebook")
    }
    self.next_codebook_buffer_index += chunk_size
    self.partial_countdown -= 1
    if self.partial_countdown <= 0 {
      for i in 0..<self.next_codebook_buffer_index {
        self.codebook[i] = self.next_codebook_buffer[i]
      }
      self.next_codebook_buffer_index = 0
      self.partial_countdown = self.partial_count
    }
  }
  if cbpz >= 0 {
    gb.seek(cbpz)
    let chunk_size = gb.get_be32()
    if chunk_size < 0 ||
      chunk_size > vqa_max_codebook_size - self.next_codebook_buffer_index {
      return Err("vqa: CBPZ chunk too large")
    }
    if gb.get_buffer(
      self.next_codebook_buffer,
      self.next_codebook_buffer_index,
      chunk_size,
    ) != chunk_size {
      return Err("vqa: truncated CBPZ partial codebook")
    }
    self.next_codebook_buffer_index += chunk_size
    self.partial_countdown -= 1
    if self.partial_countdown <= 0 {
      let buf : Array[Byte] = []
      for i in 0..<self.next_codebook_buffer_index {
        buf.push(self.next_codebook_buffer[i])
      }
      let nb = VqaReader::new(Bytes::from_array(buf))
      match
        vqa_decode_format80(
          nb,
          self.next_codebook_buffer_index,
          self.codebook,
          vqa_max_codebook_size,
          false,
        ) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
      self.next_codebook_buffer_index = 0
      self.partial_countdown = self.partial_count
    }
  }
  Ok(())
}

///|
fn VqaDecoder::decode_hicolor(
  self : VqaDecoder,
  packet : Bytes,
) -> Result[Unit, String] {
  let gb = VqaReader::new(packet)
  let mut cbf0 = -1
  let mut cbfz = -1
  let mut vptr = -1
  let mut vprz = -1
  while gb.left() >= 8 {
    let chunk_type = gb.get_be32()
    let index = gb.pos
    let chunk_size = gb.get_be32()
    if chunk_size < 0 {
      return Err("vqa: invalid negative chunk size")
    }
    if chunk_type == vqa_tag_cbf0 {
      cbf0 = index
    } else if chunk_type == vqa_tag_cbfz {
      cbfz = index
    } else if chunk_type == vqa_tag_vptr {
      vptr = index
    } else if chunk_type == vqa_tag_vprz {
      vprz = index
    }
    let byte_skip = chunk_size & 1
    gb.skip(chunk_size + byte_skip)
  }
  if cbf0 >= 0 && cbfz >= 0 {
    return Err("vqa: found both CBF0 and CBFZ chunks")
  }
  if cbfz >= 0 {
    gb.seek(cbfz)
    let chunk_size = gb.get_be32()
    match
      vqa_decode_format80(
        gb,
        chunk_size,
        self.codebook,
        vqa_max_codebook_size,
        false,
      ) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  if cbf0 >= 0 {
    gb.seek(cbf0)
    let chunk_size = gb.get_be32()
    if chunk_size < 0 || chunk_size > vqa_max_codebook_size {
      return Err("vqa: CBF0 chunk too large")
    }
    ignore(gb.get_buffer(self.codebook, 0, chunk_size))
  }
  if vptr >= 0 {
    gb.seek(vptr)
    let chunk_size = gb.get_be32()
    if chunk_size < 0 || chunk_size > self.decode_buffer_size {
      return Err("vqa: VPTR chunk too large")
    }
    ignore(gb.get_buffer(self.decode_buffer, 0, chunk_size))
  } else if vprz >= 0 {
    gb.seek(vprz)
    let chunk_size = gb.get_be32()
    match
      vqa_decode_format80(
        gb,
        chunk_size,
        self.decode_buffer,
        self.decode_buffer_size,
        false,
      ) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  } else {
    return Err("vqa: frame has no block data")
  }
  let bytes_per_vector = 4 * self.vector_height * 2
  let mut stream_pos = 0
  for by in 0..<(self.height / self.vector_height) {
    let mut x_pos = 0
    while x_pos < self.width {
      if self.decode_buffer_size - stream_pos < 2 {
        return Err("vqa: truncated VPTR chunk")
      }
      let code = self.decode_buffer[stream_pos].to_int() |
        (self.decode_buffer[stream_pos + 1].to_int() << 8)
      stream_pos += 2
      let typ = code >> 13
      let code13 = code & 0x1fff
      if typ == 0 {
        x_pos += 4 * code13
        continue
      }
      let mut vector_index = 0
      let mut count = 0
      if typ < 3 {
        vector_index = code13 & 0xff
        count = ((code13 & 0x1f00) >> 7) + 1 + typ
      } else if typ < 5 {
        vector_index = code13
        count = 1
      } else if typ < 7 {
        vector_index = code13
        if stream_pos >= self.decode_buffer_size {
          return Err("vqa: truncated VPTR count")
        }
        count = self.decode_buffer[stream_pos].to_int()
        stream_pos += 1
      } else {
        return Err("vqa: unknown type in VPTR chunk")
      }
      if count < 0 || count > (self.width - x_pos) / 4 {
        return Err("vqa: invalid vector count")
      }
      while count > 0 && x_pos < self.width {
        if vector_index < 0 || vector_index >= 0x10000 {
          return Err("vqa: codebook vector index out of range")
        }
        let src_off = vector_index * bytes_per_vector
        if src_off + bytes_per_vector > vqa_max_codebook_size {
          return Err("vqa: codebook vector out of range")
        }
        for vy in 0..<self.vector_height {
          let dst_y = by * self.vector_height + vy
          let dst_row = dst_y * self.width * 3
          let src_row = src_off + vy * 8
          for vx in 0..<4 {
            let p = self.codebook[src_row + vx * 2].to_int() |
              (self.codebook[src_row + vx * 2 + 1].to_int() << 8)
            let r5 = (p >> 10) & 0x1f
            let g5 = (p >> 5) & 0x1f
            let b5 = p & 0x1f
            let out_off = dst_row + (x_pos + vx) * 3
            self.frame[out_off] = ((r5 << 3) | (r5 >> 2)).to_byte()
            self.frame[out_off + 1] = ((g5 << 3) | (g5 >> 2)).to_byte()
            self.frame[out_off + 2] = ((b5 << 3) | (b5 >> 2)).to_byte()
          }
        }
        count -= 1
        if typ == 2 && count > 0 {
          if stream_pos >= self.decode_buffer_size {
            return Err("vqa: truncated VPTR vector index")
          }
          vector_index = self.decode_buffer[stream_pos].to_int()
          stream_pos += 1
        }
        x_pos += 4
      }
      if count > 0 {
        return Err("vqa: leftover vectors in VPTR chunk")
      }
    }
  }
  Ok(())
}

///|
fn VqaDecoder::render_rgb(self : VqaDecoder) -> Bytes {
  let pixels = self.width * self.height
  let rgb = Array::make(pixels * 3, b'\x00')
  for i in 0..<pixels {
    let color = self.palette[self.frame[i].to_int()]
    rgb[i * 3] = ((color >> 16) & 0xFF).to_byte()
    rgb[i * 3 + 1] = ((color >> 8) & 0xFF).to_byte()
    rgb[i * 3 + 2] = (color & 0xFF).to_byte()
  }
  Bytes::from_array(rgb)
}

///|
pub fn VqaDecoder::decode(
  self : VqaDecoder,
  packet : Bytes,
) -> Array[LegacyFrame] {
  let out : Array[LegacyFrame] = []
  let decoded = if self.hicolor {
    self.decode_hicolor(packet)
  } else {
    self.decode_pal8(packet)
  }
  match decoded {
    Ok(_) =>
      out.push({
        width: self.width,
        height: self.height,
        pix_fmt: "rgb24",
        data: if self.hicolor {
          Bytes::from_array(self.frame)
        } else {
          self.render_rgb()
        },
      })
    Err(_) => self.errors += 1
  }
  out
}
