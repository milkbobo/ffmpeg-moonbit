/// Plane and frame assembly for the FFV1 encoder port. See
/// `ffv1_encode.mbt` for configuration and licensing.

///|
/// `encode_plane`: one YUV/gray/alpha plane of one slice.
///
/// Copyright (c) 2003-2013 Michael Niedermayer <michaelni@gmx.at>
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
fn Ffv1Encoder::encode_plane(
  self : Ffv1Encoder,
  sc : EncSlice,
  src : FixedArray[Int],
  pw : Int,
  x_off : Int,
  y_off : Int,
  w : Int,
  h : Int,
  plane_index : Int,
  ac : Int,
  buf : FixedArray[Int],
  mapped_bits? : Int,
) -> Unit {
  let row = w + 6
  let mut off0 = 3
  let mut off1 = row + 3
  sc.run_index = 0
  for i = 0; i < 2 * row; i = i + 1 {
    buf[i] = 0
  }
  for y = 0; y < h; y = y + 1 {
    let t = off0
    off0 = off1
    off1 = t
    let base = (y_off + y) * pw + x_off
    if self.bits_per_raw_sample <= 8 {
      for x = 0; x < w; x = x + 1 {
        buf[off1 + x] = src[base + x] & 0xFF
      }
    } else {
      // packed_at_lsb planes hold their samples directly; the C's int16
      // storage wraps, mirrored here.
      for x = 0; x < w; x = x + 1 {
        buf[off1 + x] = @dec.sx16(src[base + x])
      }
    }
    buf[off1 - 1] = buf[off0]
    buf[off0 + w] = buf[off0 + w - 1]
    self.encode_line(
      sc,
      buf,
      off0,
      off1,
      w,
      plane_index,
      mapped_bits.unwrap_or(if self.bits_per_raw_sample <= 8 { 8 } else { self.bits_per_raw_sample }),
      ac,
      false,
    )
  }
}

///|
/// `encode_rgb_frame` / `encode_rgb_frame32` (`use32` selects the int32
/// template; the int16 template wraps like the decoder's storage).
fn Ffv1Encoder::encode_rgb_frame(
  self : Ffv1Encoder,
  sc : EncSlice,
  planes : Array[FixedArray[Int]],
  w : Int,
  h : Int,
  x_off : Int,
  y_off : Int,
  full_w : Int,
  ac : Int,
  use32 : Bool,
  buf : FixedArray[Int],
  remap_counts? : FixedArray[Int],
) -> Unit {
  let (bits, offset) = @dec.bits_per_plane(
    self.combined_version,
    self.transparency,
    0,
    self.bits_per_raw_sample,
    remap_counts?,
    bayer=self.bayer,
  )
  let lbd = self.bits_per_raw_sample <= 8
  let transparency = self.transparency
  let count = 3 + (if transparency || self.bayer { 1 } else { 0 })
  let row = w + 6
  sc.run_index = 0
  for i = 0; i < 8 * row; i = i + 1 {
    buf[i] = 0
  }
  let rows : Array[Int] = [
    3,
    row + 3,
    2 * row + 3,
    3 * row + 3,
    4 * row + 3,
    5 * row + 3,
    6 * row + 3,
    7 * row + 3,
  ]
  for y = 0; y < h; y = y + 1 {
    // Rotate every plane's row pair first; the current row of plane `p` is
    // `rows[p * 2 + 1]` (mirroring the decoder's convention).
    for p = 0; p < count; p = p + 1 {
      let o0 = rows[p * 2]
      let o1 = rows[p * 2 + 1]
      rows[p * 2] = o1
      rows[p * 2 + 1] = o0
    }
    for x = 0; x < w; x = x + 1 {
      if self.bayer {
        let top = (y_off + y * 2) * full_w + x_off + x * 2
        let mosaic = planes[0]
        let red = mosaic[top]
        let green_red = mosaic[top + 1]
        let green_blue = mosaic[top + full_w]
        let blue = mosaic[top + full_w + 1]
        let green_delta = green_red - green_blue
        let green = green_blue + (green_delta >> 1)
        let blue_delta = blue - green
        let red_delta = red - green
        buf[rows[1] + x] = green + ((blue_delta + red_delta) >> 2)
        buf[rows[3] + x] = green_delta + offset
        buf[rows[5] + x] = blue_delta + offset
        buf[rows[7] + x] = red_delta + offset
        continue
      }
      let idx = (y_off + y) * full_w + x_off + x
      let (g0, b0, r0, a0) = if lbd {
        // Packed `b | g<<8 | r<<16 | a<<24` like the decoder's output.
        let v = planes[0][idx]
        ((v >> 8) & 0xFF, v & 0xFF, (v >> 16) & 0xFF, (v >> 24) & 0xFF)
      } else if transparency || use32 {
        (
          planes[0][idx],
          planes[1][idx],
          planes[2][idx],
          if transparency { planes[3][idx] } else { 0 },
        )
      } else {
        (planes[1][idx], planes[0][idx], planes[2][idx], 0)
      }
      let mut g = g0
      let mut b = b0
      let mut r = r0
      if !use32 {
        g = @dec.sx16(g)
        b = @dec.sx16(b)
        r = @dec.sx16(r)
      }
      // The RCT of `ffv1enc_template.c` (coefficient pair 1/1 for version 3).
      b = b - g
      r = r - g
      g = g + ((b + r) >> 2)
      b = b + offset
      r = r + offset
      buf[rows[1] + x] = g
      buf[rows[3] + x] = b
      buf[rows[5] + x] = r
      buf[rows[7] + x] = a0
    }
    for p = 0; p < count; p = p + 1 {
      let n0 = rows[p * 2]
      let n1 = rows[p * 2 + 1]
      buf[n1 - 1] = buf[n0]
      buf[n0 + w] = buf[n0 + w - 1]
      let b = if bits[p] == 9 { 9 } else { bits[p] }
      let context = if self.bayer { bayer_context(p) } else { (p + 1) / 2 }
      self.encode_line(sc, buf, n0, n1, w, context, b, ac, use32)
    }
  }
}

///|
/// Worst-case packet buffer size (`ff_ffv1_encode_buffer_size`).
fn Ffv1Encoder::packet_buffer_size(self : Ffv1Encoder) -> Int raise {
  let w = self.width.to_int64() + self.num_h_slices.to_int64()
  let h = self.height.to_int64() + self.num_v_slices.to_int64()
  guard w * h <= 0x7fffffffL else {
    raise Ffv1EncInvalid("ffv1: packet buffer is too large")
  }
  let mut maxsize = w * h * (if self.transparency { 2L } else { 1L })
  if self.chroma_planes {
    let cw = (w + (1L << self.chroma_h_shift) - 1L) >> self.chroma_h_shift
    let ch = (h + (1L << self.chroma_v_shift) - 1L) >> self.chroma_v_shift
    maxsize += cw * ch * 2L
  }
  maxsize += self.slice_count.to_int64() * 800L
  if self.version > 3 {
    maxsize *= (self.bits_per_raw_sample + 1).to_int64()
    if self.float_samples {
      maxsize += w * h * (if self.transparency { 4L } else { 3L }) * 64L
    }
  } else {
    maxsize += self.slice_count.to_int64() * 2L *
      (self.width.to_int64() + self.height.to_int64())
    maxsize *= 8L * (2 * self.bits_per_raw_sample + 5).to_int64()
  }
  let bytes = (maxsize >> 3) + 64L
  guard bytes <= 0x7fffffffL else {
    raise Ffv1EncInvalid("ffv1: packet buffer is too large")
  }
  bytes.to_int()
}

///|
/// `encode_slice`: header, planes, termination for one slice. The slice's
/// bytes are `buf[start .. start + sc.ac_byte_count)` on return.
fn Ffv1Encoder::encode_slice(
  self : Ffv1Encoder,
  sc : EncSlice,
  pict : Ffv1Picture,
  key : Bool,
  buf : Array[Byte],
  start : Int,
  len : Int,
) -> Unit raise {
  let width = sc.slice_width
  let height = sc.slice_height
  let x = sc.slice_x
  let y = sc.slice_y
  let cw = @dec.ceil_rshift(width, self.chroma_h_shift)
  let ch = @dec.ceil_rshift(height, self.chroma_v_shift)
  let cx = x >> self.chroma_h_shift
  let cy = y >> self.chroma_v_shift
  // Allocate before clearing: the port allocates plane states lazily while
  // the C does it once at init.
  self.init_slice_state(sc)
  if key {
    self.clear_slice_state(sc)
  }
  // Slice 0's coder continues the frame header; slices beyond it start
  // fresh in their own packet region (set up by `encode_frame`).
  if self.ac == @dec.AC_RANGE_CUSTOM_TAB {
    self.apply_custom_transitions(sc.rac)
  }
  if self.version > 2 {
    self.encode_slice_header(sc)
  }
  let ac = self.ac
  if ac == @dec.AC_GOLOMB_RICE {
    // Version 2 multi-slice streams terminate only the first slice's range
    // coder (the frame header); other slices carry golomb data directly.
    sc.ac_byte_count = if self.version > 2 || (x == 0 && y == 0) {
      sc.rac.rac_terminate(if self.version > 2 { 1 } else { 0 })
    } else {
      0
    }
    sc.golomb = @shared.BitWriter::new()
  }
  let sample = FixedArray::make((width + 6) * 12 + 64, 0)
  let fmt = pict.pix_fmt
  if self.float_samples {
    let (indices, counts) = self.write_float_maps(sc, pict, x, y, width, height)
    if self.colorspace == 0 {
      for p, plane in indices {
        let bits = @dec.remap_bits(counts[p])
        self.encode_plane(sc, plane, width, 0, 0, width, height, p, ac, sample, mapped_bits=bits)
      }
    } else {
      self.encode_rgb_frame(
        sc, indices, width, height, 0, 0, width, ac, true, sample,
        remap_counts=counts,
      )
    }
  } else if self.bayer {
    self.encode_rgb_frame(
      sc, pict.planes, width / 2, height / 2, x, y, self.width, ac, true,
      sample,
    )
  } else if fmt == "0rgb32" || fmt == "bgra" || fmt.has_prefix("gbr") {
    if self.use32bit {
      self.encode_rgb_frame(
        sc,
        pict.planes,
        width,
        height,
        x,
        y,
        self.width,
        ac,
        true,
        sample,
      )
    } else {
      self.encode_rgb_frame(
        sc,
        pict.planes,
        width,
        height,
        x,
        y,
        self.width,
        ac,
        false,
        sample,
      )
    }
  } else if fmt == "gray8" || fmt.has_prefix("gray") {
    self.encode_plane(
      sc,
      pict.planes[0],
      self.width,
      x,
      y,
      width,
      height,
      0,
      ac,
      sample,
    )
  } else if fmt == "ya8" {
    self.encode_plane(
      sc,
      pict.planes[0],
      self.width,
      x,
      y,
      width,
      height,
      0,
      ac,
      sample,
    )
    self.encode_plane(
      sc,
      pict.planes[1],
      self.width,
      x,
      y,
      width,
      height,
      1,
      ac,
      sample,
    )
  } else {
    // YUV planar families.
    self.encode_plane(
      sc,
      pict.planes[0],
      self.width,
      x,
      y,
      width,
      height,
      0,
      ac,
      sample,
    )
    let cpw = @dec.ceil_rshift(self.width, self.chroma_h_shift)
    self.encode_plane(
      sc,
      pict.planes[1],
      cpw,
      cx,
      cy,
      cw,
      ch,
      1,
      ac,
      sample,
    )
    self.encode_plane(
      sc,
      pict.planes[2],
      cpw,
      cx,
      cy,
      cw,
      ch,
      1,
      ac,
      sample,
    )
    if self.transparency {
      self.encode_plane(
        sc,
        pict.planes[3],
        self.width,
        x,
        y,
        width,
        height,
        2,
        ac,
        sample,
      )
    }
  }
  if ac != @dec.AC_GOLOMB_RICE {
    sc.ac_byte_count = sc.rac.rac_terminate(1)
    if sc.ac_byte_count > len {
      raise Ffv1EncInvalid("ffv1: encoded slice too large")
    }
  } else {
    let golomb = sc.golomb.finish()
    let gbytes = golomb.length()
    let cap = if len < buf.length() - start { len } else { buf.length() - start }
    if sc.ac_byte_count + gbytes > cap {
      raise Ffv1EncInvalid("ffv1: encoded golomb slice too large")
    }
    for i = 0; i < gbytes; i = i + 1 {
      buf[start + sc.ac_byte_count + i] = golomb[i]
    }
    sc.ac_byte_count = sc.ac_byte_count + gbytes
  }
}

///|
fn bayer_context(plane : Int) -> Int {
  if plane == 1 { 2 } else if plane > 1 { 1 } else { 0 }
}

///|
/// `encode_frame`: one output packet. `force_key` overrides the GOP cadence
/// for this frame.
pub fn Ffv1Encoder::encode_frame(
  self : Ffv1Encoder,
  pict : Ffv1Picture,
  force_key? : Bool = false,
) -> Bytes raise {
  if pict.width != self.width || pict.height != self.height {
    raise Ffv1EncInvalid("ffv1: picture size does not match the encoder")
  }
  let maxsize = self.packet_buffer_size()
  let buf : Array[Byte] = Array::make(maxsize, b'\x00')
  let rac0 : @dec.RangeCoder = @dec.RangeCoder::make()
  rac0.init_encoder(buf, 0, maxsize)
  rac0.build_rac_states(214748364, 256 - 8)
  let key = force_key ||
    self.gop_size == 0 ||
    self.picture_number % self.gop_size == 0
  let keystate : FixedArray[Int] = FixedArray::make(1, 128)
  rac0.put_rac(keystate, 0, if key { 1 } else { 0 })
  if key {
    self.write_header(rac0)
  }
  if self.ac == @dec.AC_RANGE_CUSTOM_TAB {
    // encode_frame applies the custom transition table to the frame coder
    // after the header so every slice's coding uses it.
    self.apply_custom_transitions(rac0)
  }
  // Slice regions share the packet buffer; a single slice continues the
  // header coder directly.
  if self.slice_count == 1 {
    self.slices[0].rac = rac0
    self.encode_slice(self.slices[0], pict, key, buf, 0, maxsize)
  } else {
    let len = maxsize / self.slice_count
    self.slices[0].rac = rac0
    self.slices[0].rac.end = len
    for i = 1; i < self.slice_count; i = i + 1 {
      let sc = self.slices[i]
      sc.rac.init_encoder(buf, i * len, i * len + len)
      sc.rac.build_rac_states(214748364, 256 - 8)
    }
    for i = 0; i < self.slice_count; i = i + 1 {
      self.encode_slice(self.slices[i], pict, key, buf, i * len, len)
    }
  }
  // Assemble the packet: slice bytes, 24-bit big-endian size, optional CRC.
  let out : Array[Byte] = []
  for i = 0; i < self.slice_count; i = i + 1 {
    let sc = self.slices[i]
    let bytes = sc.ac_byte_count
    let slice_start = out.length()
    let start = if self.slice_count == 1 { 0 } else { i * (maxsize / self.slice_count) }
    if i > 0 || self.version > 2 {
      guard bytes <= 0xffffff else {
        raise Ffv1EncInvalid("ffv1: encoded slice exceeds its 24-bit size field")
      }
      for j = 0; j < bytes; j = j + 1 {
        out.push(buf[start + j])
      }
      let b = bytes
      out.push(((b >> 16) & 0xFF).to_byte())
      out.push(((b >> 8) & 0xFF).to_byte())
      out.push((b & 0xFF).to_byte())
    } else {
      for j = 0; j < bytes; j = j + 1 {
        out.push(buf[start + j])
      }
    }
    if self.ec != 0 {
      out.push(b'\x00')
      let n = out.length()
      let arr = out
      let crc = @dec.crc32_range(self.crc_table, arr, slice_start, n, self.crcref)
      let v = crc ^ (if self.crcref != 0U { 0x8CD88196U } else { 0U })
      out.push((v.reinterpret_as_int() & 0xFF).to_byte())
      out.push(((v >> 8).reinterpret_as_int() & 0xFF).to_byte())
      out.push(((v >> 16).reinterpret_as_int() & 0xFF).to_byte())
      out.push(((v >> 24).reinterpret_as_int() & 0xFF).to_byte())
    }
  }
  self.picture_number = self.picture_number + 1
  if key && self.pass1_stats is Some(stats) {
    stats.gops += 1
  }
  Bytes::from_array(out)
}

///|
/// `init_slice_state`'s custom transition table application.
fn Ffv1Encoder::apply_custom_transitions(self : Ffv1Encoder, rc : @dec.RangeCoder) -> Unit {
  for j = 1; j < 256; j = j + 1 {
    rc.one_state[j] = self.state_transition[j]
    rc.zero_state[256 - j] = 256 - rc.one_state[j]
  }
}
