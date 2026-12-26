/// Frame-level decoding for the FFV1 port: packet entry, slice layout,
/// plane/line decoding and picture packing. See `ffv1_decode.mbt` for the
/// header parsing and licensing note.

///|
///
/// Copyright (c) 2003-2013 Michael Niedermayer <michaelni@gmx.at>
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
pub fn ceil_rshift(v : Int, shift : Int) -> Int {
  (v + (1 << shift) - 1) >> shift
}

///|
pub fn has_chroma_planes(pix_fmt : String) -> Bool {
  pix_fmt.contains("yuv") || pix_fmt.contains("yuva")
}

///|
pub fn predict(sb : FixedArray[Int], cur : Int, prev : Int) -> Int {
  let lt = sb[prev - 1]
  let t = sb[prev]
  let l = sb[cur - 1]
  mid_pred(l, l + t - lt, t)
}

///|
pub fn get_context(
  quant : FixedArray[FixedArray[Int]],
  sb : FixedArray[Int],
  src : Int,
  last : Int,
  last2 : Int,
) -> Int {
  let lt = sb[last - 1]
  let t = sb[last]
  let rt = sb[last + 1]
  let l = sb[src - 1]
  if quant[3][127] != 0 || quant[4][127] != 0 {
    let tt = sb[last2]
    let ll = sb[src - 2]
    quant[0][(l - lt) & MAX_QUANT_TABLE_MASK] +
    quant[1][(lt - t) & MAX_QUANT_TABLE_MASK] +
    quant[2][(t - rt) & MAX_QUANT_TABLE_MASK] +
    quant[3][(ll - l) & MAX_QUANT_TABLE_MASK] +
    quant[4][(tt - t) & MAX_QUANT_TABLE_MASK]
  } else {
    quant[0][(l - lt) & MAX_QUANT_TABLE_MASK] +
    quant[1][(lt - t) & MAX_QUANT_TABLE_MASK] +
    quant[2][(t - rt) & MAX_QUANT_TABLE_MASK]
  }
}

///|
/// Allocate the current picture's sample planes for the negotiated pixel
/// format.
fn Ffv1Decoder::alloc_planes(self : Ffv1Decoder) -> Array[FixedArray[Int]] {
  let w = self.width
  let h = self.height
  let cw = ceil_rshift(w, self.chroma_h_shift)
  let ch = ceil_rshift(h, self.chroma_v_shift)
  let fmt = self.pix_fmt
  if fmt == "gray8" ||
    fmt == "gray9le" ||
    fmt == "gray10le" ||
    fmt == "gray12le" ||
    fmt == "gray14le" ||
    fmt == "gray16le" ||
    fmt == "grayf16le" ||
    self.bayer {
    return [FixedArray::make(w * h, 0)]
  }
  if fmt == "ya8" || fmt == "yaf16le" {
    return [FixedArray::make(w * h, 0), FixedArray::make(w * h, 0)]
  }
  if fmt == "0rgb32" || fmt == "bgra" {
    return [FixedArray::make(w * h, 0)]
  }
  if fmt.has_prefix("gbr") {
    let count = if fmt.has_prefix("gbrap") { 4 } else { 3 }
    let planes : Array[FixedArray[Int]] = []
    for i = 0; i < count; i = i + 1 {
      planes.push(FixedArray::make(w * h, 0))
    }
    return planes
  }
  // YUV planar families.
  let planes : Array[FixedArray[Int]] = [FixedArray::make(w * h, 0)]
  planes.push(FixedArray::make(cw * ch, 0))
  planes.push(FixedArray::make(cw * ch, 0))
  if fmt.has_prefix("yuva") {
    planes.push(FixedArray::make(w * h, 0))
  }
  planes
}

///|
/// Decode one packet. Returns the decoded picture (even when slices were
/// damaged, mirroring the C), or nothing on header errors.
pub fn Ffv1Decoder::decode(self : Ffv1Decoder, data : Bytes) -> Array[Ffv1Frame] {
  let out : Array[Ffv1Frame] = []
  if !self.init_ok || data.length() == 0 {
    self.errors = self.errors + 1
    return out
  }
  let rac : RangeCoder = RangeCoder::make()
  let arr = bytes_to_byte_array(data)
  rac.init_decoder(arr, 0, arr.length())
  rac.build_rac_states(214748364, 256 - 8)
  let keystate : FixedArray[Int] = FixedArray::make(1, 128)
  let key = rac.get_rac(keystate, 0) == 1
  if key {
    if !self.read_header(rac) {
      self.errors = self.errors + 1
        return out
    }
    if self.pix_fmt == "" {
      self.errors = self.errors + 1
        return out
    }
    self.key_frame_ok = true
  } else if !self.key_frame_ok || self.pix_fmt == "" {
    self.errors = self.errors + 1
    return out
  }
  // decode_header's minimum buffer-size checks.
  if self.ac != AC_GOLOMB_RICE {
    if data.length() < self.width * self.height / (128 * 8) {
      self.errors = self.errors + 1
        return out
    }
  } else {
    let s = 1 + self.width / (1 << 23)
    let mut w = self.width / s
    let mut i = 0
    while i < 40 && w > (1 << ff_log2_run[i]) {
      w = w - ff_log2_run[i]
      i = i + 1
    }
    if data.length() < (self.height + i + 6) / 8 * s {
      self.errors = self.errors + 1
        return out
    }
  }
  match self.decode_slices(data, arr, rac, key) {
    Some(frame) => out.push(frame)
    None => ()
  }
  out
}

///|
/// `decode_slices`: locate the slice payloads (backwards via the trailers on
/// versions 2+, sequential for older versions), verify CRCs and decode.
fn Ffv1Decoder::decode_slices(
  self : Ffv1Decoder,
  data : Bytes,
  arr : Array[Byte],
  hdr_rac : RangeCoder,
  key : Bool,
) -> Option[Ffv1Frame] {
  let positions : Array[(Int, Int)] = []
  let mut buf_end = arr.length()
  for i = self.slice_count - 1; i >= 0; i = i - 1 {
    let mut v = buf_end
    if i != 0 || self.version > 2 {
      let trailer = 3 + (if self.ec != 0 { 5 } else { 0 })
      if trailer > buf_end {
        self.errors = self.errors + 1
        return None
      }
      v = rb24(arr, buf_end - trailer) + trailer
    }
    if buf_end < v {
      self.errors = self.errors + 1
      return None
    }
    let pos = if i != 0 { buf_end - v } else { 0 }
    positions.push((pos, v))
    buf_end = buf_end - v
  }
  for i = 0; i < self.slice_count; i = i + 1 {
    let (pos, len) = positions[self.slice_count - 1 - i]
    let sc = self.slices[i]
    sc.slice_damaged = false
    if self.ec != 0 {
      let crc = crc32_range(self.crc_table, arr, pos, pos + len, self.crcref)
      if crc != self.crcref {
        sc.slice_damaged = true
      }
    }
    if i != 0 {
      sc.rac.init_decoder(arr, pos, pos + len)
      sc.rac.build_rac_states(214748364, 256 - 8)
    } else {
      let rc : RangeCoder = RangeCoder::make()
      rc.buf = arr
      rc.base = hdr_rac.base
      rc.pos = hdr_rac.pos
      rc.end = pos + len
      rc.low = hdr_rac.low
      rc.range = hdr_rac.range
      rc.outstanding_count = hdr_rac.outstanding_count
      rc.outstanding_byte = hdr_rac.outstanding_byte
      rc.overread = hdr_rac.overread
      rc.zero_state = hdr_rac.zero_state
      rc.one_state = hdr_rac.one_state
      sc.rac = rc
    }
  }
  self.cur = self.alloc_planes()
  for i = 0; i < self.slice_count; i = i + 1 {
    self.decode_slice(self.slices[i], data, key)
  }
  for i = 0; i < self.slice_count; i = i + 1 {
    let sc = self.slices[i]
    if sc.slice_damaged {
      self.copy_damaged_region(sc)
    }
  }
  self.last = Some({ planes: self.cur })
  Some(self.pack_frame())
}

///|
/// `decode_slice` for one slice.
fn Ffv1Decoder::decode_slice(self : Ffv1Decoder, sc : Ffv1Slice, data : Bytes, key : Bool) -> Unit {
  let mut ac = if self.ac != AC_GOLOMB_RICE { 1 } else { 0 }
  sc.slice_rct_by_coef = 1
  sc.slice_rct_ry_coef = 1
  if self.version > 2 {
    self.init_slice_state(sc)
    if !self.decode_slice_header(sc) {
      sc.slice_x = 0
      sc.slice_y = 0
      sc.slice_height = 0
      sc.slice_width = 0
      sc.slice_damaged = true
      return
    }
  }
  if sc.slice_coding_mode == 1 {
    ac = 1
  }
  self.init_slice_state(sc)
  if key || sc.slice_reset_contexts {
    self.clear_slice_state(sc)
  } else if sc.slice_damaged {
    return
  }
  let width = sc.slice_width
  let height = sc.slice_height
  let x = sc.slice_x
  let y = sc.slice_y
  let maps = if sc.remap != 0 {
    let base_planes = if self.colorspace == 0 { 1 } else { 3 }
    match sc.read_float_maps(base_planes + (if self.transparency { 1 } else { 0 }), self.bits_per_raw_sample) {
      Some(maps) => Some(maps)
      None => {
        sc.slice_damaged = true
        return
      }
    }
  } else {
    None
  }
  let mut gb : @shared.BitReader = @shared.BitReader::new(Bytes::from_array([b'\x00']))
  if ac == 0 {
    if self.combined_version >= 0x30002 {
      let tmp : FixedArray[Int] = FixedArray::make(1, 129)
      ignore(sc.rac.get_rac(tmp, 0))
    }
    sc.ac_byte_count = if self.version > 2 || (x == 0 && y == 0) {
      sc.rac.pos - sc.rac.base - 1
    } else {
      0
    }
    let start = sc.rac.base + sc.ac_byte_count
    let len = sc.rac.end - start
    if len < 0 {
      return
    }
    gb = @shared.BitReader::with_size(
      data[start:sc.rac.end].to_owned(),
      len * 8,
    )
  }
  let planes = self.cur
  let w = self.width
  let cw = ceil_rshift(w, self.chroma_h_shift)
  if self.colorspace == 0 && maps is Some(maps) {
    for p, map in maps {
      if !self.decode_plane(sc, gb, planes[p], w, x, y, width, height, p, p, ac, map~) {
        sc.slice_damaged = true
        return
      }
    }
  } else if self.colorspace == 0 && (self.chroma_planes || !self.transparency) {
    let chw = ceil_rshift(width, self.chroma_h_shift)
    let chh = ceil_rshift(height, self.chroma_v_shift)
    let cx = x >> self.chroma_h_shift
    let cy = y >> self.chroma_v_shift
    let ok = self.decode_plane(
      sc, gb, planes[0], w, x, y, width, height, 0, 0, ac,
    )
    if ok && self.chroma_planes {
      let ok1 = self.decode_plane(
        sc, gb, planes[1], cw, cx, cy, chw, chh, 1, 1, ac,
      )
      let ok2 = self.decode_plane(
        sc, gb, planes[2], cw, cx, cy, chw, chh, 1, 2, ac,
      )
      if !(ok1 && ok2) {
        return
      }
    } else if !ok {
      return
    }
    if self.transparency {
      let idx = if self.version >= 4 && !self.chroma_planes { 1 } else { 2 }
      let ridx = if self.version >= 4 && !self.chroma_planes { 1 } else { 3 }
      ignore(
        self.decode_plane(
          sc, gb, planes[3], w, x, y, width, height, idx, ridx, ac,
        ),
      )
    }
  } else if self.colorspace == 0 {
    // Gray + transparency (`ya8`): the C interleaves both planes into one
    // buffer with a two-byte pixel stride; the port stores them separately.
    if !self.decode_plane(sc, gb, planes[0], w, x, y, width, height, 0, 0, ac) {
      return
    }
    ignore(
      self.decode_plane(sc, gb, planes[1], w, x, y, width, height, 1, 1, ac),
    )
  } else if self.bayer {
    if ((x | y | width | height) & 1) != 0 ||
      !self.decode_rgb_frame(sc, gb, planes, width / 2, height / 2, x, y, w, ac, true, None) {
      sc.slice_damaged = true
      return
    }
  } else if self.use32bit {
    if !self.decode_rgb_frame(
        sc,
        gb,
        planes,
        width,
        height,
        x,
        y,
        w,
        ac,
        true,
        maps,
      ) {
      sc.slice_damaged = true
      return
    }
  } else {
    ignore(
      self.decode_rgb_frame(sc, gb, planes, width, height, x, y, w, ac, false, None),
    )
  }
  if ac != 0 && self.version > 2 {
    let tmp : FixedArray[Int] = FixedArray::make(1, 129)
    ignore(sc.rac.get_rac(tmp, 0))
    let v = sc.rac.end - sc.rac.pos - 2 - (if self.ec != 0 { 5 } else { 0 })
    if v != 0 {
      sc.slice_damaged = true
    }
  }
}

///|
/// `is_input_end`: false when the decoder can continue.
pub fn is_input_end(sc : Ffv1Slice, gb : @shared.BitReader, ac : Int) -> Bool {
  if ac != AC_GOLOMB_RICE {
    sc.rac.overread > MAX_OVERREAD
  } else {
    gb.bits_left() < 1
  }
}

///|
/// `decode_plane` (the int16 template instance; also serves every YUV path).
fn Ffv1Decoder::decode_plane(
  self : Ffv1Decoder,
  sc : Ffv1Slice,
  gb : @shared.BitReader,
  plane : FixedArray[Int],
  pw : Int,
  x_off : Int,
  y_off : Int,
  w : Int,
  h : Int,
  plane_index : Int,
  remap_index : Int,
  ac : Int,
  map? : Array[Int],
) -> Bool {
  let sb = sc.sample_buffer
  let mut off0 = 3
  let mut off1 = w + 6 + 3
  sc.run_index = 0
  for i = 0; i < 2 * (w + 6); i = i + 1 {
    sb[i] = 0
  }
  let bits = match map {
    Some(values) => remap_bits(values.length())
    None => if self.bits_per_raw_sample <= 8 { 8 } else { self.bits_per_raw_sample }
  }
  let shift_out = bits > 8 && !self.packed_at_lsb && bits != 16
  for y = 0; y < h; y = y + 1 {
    let t = off0
    off0 = off1
    off1 = t
    sb[off1 - 1] = sb[off0]
    sb[off0 + w] = sb[off0 + w - 1]
    if !self.decode_line(sc, gb, sb, off0, off1, w, plane_index, bits, ac, false) {
      return false
    }
    let base = (y_off + y) * pw + x_off
    if map is Some(values) {
      let mask = (1 << bits) - 1
      for x = 0; x < w; x = x + 1 {
        let index = sb[off1 + x] & mask
        if index >= values.length() {
          return false
        }
        plane[base + x] = values[index]
      }
    } else if shift_out {
      let bps = self.bits_per_raw_sample
      for x = 0; x < w; x = x + 1 {
        let v = sb[off1 + x]
        plane[base + x] = (v << (16 - bps)) | (v >> (2 * bps - 16))
      }
    } else {
      for x = 0; x < w; x = x + 1 {
        plane[base + x] = sb[off1 + x]
      }
    }
  }
  ignore(remap_index)
  true
}

///|
/// `decode_line` for both sample widths (`use32` selects the int32 template
/// storage; the int16 storage wraps to signed 16-bit like the C buffer).
fn Ffv1Decoder::decode_line(
  self : Ffv1Decoder,
  sc : Ffv1Slice,
  gb : @shared.BitReader,
  sb : FixedArray[Int],
  off0 : Int,
  off1 : Int,
  w : Int,
  plane_index : Int,
  bits : Int,
  ac : Int,
  use32 : Bool,
) -> Bool {
  let p = sc.plane[plane_index]
  let quant = self.quant_tables[p.quant_table_index]
  if bits == 0 {
    for x = 0; x < w; x = x + 1 {
      sb[off1 + x] = 0
    }
    return true
  }
  if is_input_end(sc, gb, ac) {
    return false
  }
  let mask = (1 << bits) - 1
  if sc.slice_coding_mode == 1 {
    let st : FixedArray[Int] = FixedArray::make(1, 128)
    for x = 0; x < w; x = x + 1 {
      let mut v = 0
      for i = 0; i < bits; i = i + 1 {
        st[0] = 128
        v = v + v + sc.rac.get_rac(st, 0)
      }
      sb[off1 + x] = if use32 { v } else { sx16(v) }
    }
    return true
  }
  let mut run_count = 0
  let mut run_mode = 0
  let mut run_index = sc.run_index
  let mut x = 0
  while x < w {
    if (x & 1023) == 0 {
      if is_input_end(sc, gb, ac) {
        sc.run_index = run_index
        return false
      }
    }
    let mut context = get_context(quant, sb, off1 + x, off0 + x, off1 + x)
    let sign = context < 0
    if sign {
      context = -context
    }
    if p.context_count <= 0 {
      sc.run_index = run_index
      return false
    }
    if context >= p.context_count {
      context = context % p.context_count
    }
    let mut diff = 0
    if ac != 0 {
      diff = get_symbol(sc.rac, p.state, context * CONTEXT_SIZE, true)
    } else {
      let br = gb
      if context == 0 && run_mode == 0 {
        run_mode = 1
      }
      if run_mode != 0 {
        if run_count == 0 && run_mode == 1 {
          if br.read1() == 1U {
            run_count = 1 << ff_log2_run[run_index]
            if x + run_count <= w {
              run_index = run_index + 1
            }
          } else {
            if ff_log2_run[run_index] != 0 {
              run_count = br.read(ff_log2_run[run_index]).reinterpret_as_int()
            } else {
              run_count = 0
            }
            if run_index != 0 {
              run_index = run_index - 1
            }
            run_mode = 2
          }
        }
        if sb[off1 + x - 1] == sb[off0 + x - 1] {
          while run_count > 1 && w - x > 1 {
            sb[off1 + x] = sb[off0 + x]
            x = x + 1
            run_count = run_count - 1
          }
        } else {
          while run_count > 1 && w - x > 1 {
            sb[off1 + x] = predict(sb, off1 + x, off0 + x)
            x = x + 1
            run_count = run_count - 1
          }
        }
        run_count = run_count - 1
        if run_count < 0 {
          run_mode = 0
          run_count = 0
          diff = get_vlc_symbol(br, p.vlc_state[context], bits)
          if diff >= 0 {
            diff = diff + 1
          }
        } else {
          diff = 0
        }
      } else {
        diff = get_vlc_symbol(br, p.vlc_state[context], bits)
      }
    }
    if sign {
      diff = -diff
    }
    let v = predict(sb, off1 + x, off0 + x) + diff
    let masked = v & mask
    sb[off1 + x] = if use32 { masked } else { sx16(masked) }
    x = x + 1
  }
  sc.run_index = run_index
  true
}

///|
/// `decode_rgb_frame` / `decode_rgb_frame32`. `use32` selects the int32
/// template (16-bit RGB); otherwise the int16 template storage applies.
fn Ffv1Decoder::decode_rgb_frame(
  self : Ffv1Decoder,
  sc : Ffv1Slice,
  gb : @shared.BitReader,
  planes : Array[FixedArray[Int]],
  w : Int,
  h : Int,
  x_off : Int,
  y_off : Int,
  full_w : Int,
  ac : Int,
  use32 : Bool,
  maps : Array[Array[Int]]?,
) -> Bool {
  let remap_counts = maps.map(fn(planes) {
    FixedArray::makei(4, fn(p) { if p < planes.length() { planes[p].length() } else { 1 } })
  })
  let (bits, offset) = bits_per_plane(
    self.combined_version,
    self.transparency,
    sc.slice_coding_mode,
    self.bits_per_raw_sample,
    remap_counts?,
    bayer=self.bayer,
  )
  let lbd = self.bits_per_raw_sample <= 8
  let transparency = self.transparency
  let mut ac = ac
  if sc.slice_coding_mode == 1 {
    ac = 1
  }
  let sb = if use32 { sc.sample_buffer32 } else { sc.sample_buffer }
  let rows : Array[Int] = [
    3,
    (w + 6) + 3,
    2 * (w + 6) + 3,
    3 * (w + 6) + 3,
    4 * (w + 6) + 3,
    5 * (w + 6) + 3,
    6 * (w + 6) + 3,
    7 * (w + 6) + 3,
  ]
  sc.run_index = 0
  for i = 0; i < 8 * (w + 6); i = i + 1 {
    sb[i] = 0
  }
  for y = 0; y < h; y = y + 1 {
    for p = 0; p < 3 + (if transparency || self.bayer { 1 } else { 0 }); p = p + 1 {
      let o0 = rows[p * 2]
      let o1 = rows[p * 2 + 1]
      rows[p * 2] = o1
      rows[p * 2 + 1] = o0
      let n0 = rows[p * 2]
      let n1 = rows[p * 2 + 1]
      sb[n1 - 1] = sb[n0]
      sb[n0 + w] = sb[n0 + w - 1]
      let b = if bits[p] == 9 { 9 } else { bits[p] }
      let context = if self.bayer {
        if p == 1 { 2 } else if p > 1 { 1 } else { 0 }
      } else {
        (p + 1) / 2
      }
      if !self.decode_line(sc, gb, sb, n0, n1, w, context, b, ac, use32) {
        return false
      }
    }
    for x = 0; x < w; x = x + 1 {
      if self.bayer {
        let mut green_red = sb[rows[1] + x]
        let mut green_blue = sb[rows[3] + x]
        let mut blue = sb[rows[5] + x]
        let mut red = sb[rows[7] + x]
        if sc.slice_coding_mode != 1 {
          let blue_delta = blue - offset
          let red_delta = red - offset
          let green = green_red -
            ((blue_delta * sc.slice_rct_by_coef + red_delta * sc.slice_rct_ry_coef) >> 2)
          let green_delta = green_blue - offset
          green_blue = green - (green_delta >> 1)
          green_red = green_blue + green_delta
          blue = blue_delta + green
          red = red_delta + green
        }
        let top = (y_off + y * 2) * full_w + x_off + x * 2
        let mosaic = planes[0]
        mosaic[top] = red & 0xffff
        mosaic[top + 1] = green_red & 0xffff
        mosaic[top + full_w] = green_blue & 0xffff
        mosaic[top + full_w + 1] = blue & 0xffff
        continue
      }
      let mut g = sb[rows[1] + x]
      let mut b = sb[rows[3] + x]
      let mut r = sb[rows[5] + x]
      let mut a = sb[rows[7] + x]
      if sc.slice_coding_mode != 1 {
        b = b - offset
        r = r - offset
        g = g - ((b * sc.slice_rct_by_coef + r * sc.slice_rct_ry_coef) >> 2)
        b = b + g
        r = r + g
      }
      if maps is Some(map) {
        if g < 0 || g >= map[0].length() || b < 0 || b >= map[1].length() ||
          r < 0 || r >= map[2].length() ||
          (transparency && (a < 0 || a >= map[3].length())) {
          return false
        }
        g = map[0][g]
        b = map[1][b]
        r = map[2][r]
        if transparency {
          a = map[3][a]
        }
      }
      let idx = (y_off + y) * full_w + x_off + x
      if lbd {
        planes[0][idx] = b + (g << 8) + (r << 16) + (a << 24)
      } else if use32 || transparency {
        planes[0][idx] = g
        planes[1][idx] = b
        planes[2][idx] = r
        if transparency {
          planes[3][idx] = a
        }
      } else {
        planes[0][idx] = b & 0xFFFF
        planes[1][idx] = g & 0xFFFF
        planes[2][idx] = r & 0xFFFF
      }
    }
  }
  true
}

///|
/// Copy a damaged slice's region from the previous picture.
fn Ffv1Decoder::copy_damaged_region(self : Ffv1Decoder, sc : Ffv1Slice) -> Unit {
  let snap = match self.last {
    Some(s) => s
    None => return
  }
  if snap.planes.length() != self.cur.length() {
    return
  }
  let w = self.width
  let h = self.height
  let cw = ceil_rshift(w, self.chroma_h_shift)
  let ch = ceil_rshift(h, self.chroma_v_shift)
  let fmt = self.pix_fmt
  if fmt.has_prefix("yuv") {
    self.blit_plane(snap.planes[0], self.cur[0], w, h, sc.slice_x, sc.slice_y, sc.slice_width, sc.slice_height)
    if fmt.has_prefix("yuva") {
      self.blit_plane(snap.planes[3], self.cur[3], w, h, sc.slice_x, sc.slice_y, sc.slice_width, sc.slice_height)
    }
    if self.chroma_planes && snap.planes.length() >= 3 {
      let cx = sc.slice_x >> self.chroma_h_shift
      let cy = sc.slice_y >> self.chroma_v_shift
      self.blit_plane(snap.planes[1], self.cur[1], cw, ch, cx, cy, sc.slice_width, sc.slice_height)
      self.blit_plane(snap.planes[2], self.cur[2], cw, ch, cx, cy, sc.slice_width, sc.slice_height)
    }
  } else if fmt == "ya8" {
    self.blit_plane(snap.planes[0], self.cur[0], w, h, sc.slice_x, sc.slice_y, sc.slice_width, sc.slice_height)
    self.blit_plane(snap.planes[1], self.cur[1], w, h, sc.slice_x, sc.slice_y, sc.slice_width, sc.slice_height)
  } else {
    for p = 0; p < self.cur.length(); p = p + 1 {
      self.blit_plane(snap.planes[p], self.cur[p], w, h, sc.slice_x, sc.slice_y, sc.slice_width, sc.slice_height)
    }
  }
}

///|
fn Ffv1Decoder::blit_plane(
  self : Ffv1Decoder,
  src : FixedArray[Int],
  dst : FixedArray[Int],
  pw : Int,
  ph : Int,
  x0 : Int,
  y0 : Int,
  rw : Int,
  rh : Int,
) -> Unit {
  let x0 = if x0 < 0 { 0 } else { x0 }
  let y0 = if y0 < 0 { 0 } else { y0 }
  let rw = if x0 + rw > pw { pw - x0 } else { rw }
  let rh = if y0 + rh > ph { ph - y0 } else { rh }
  if rw <= 0 || rh <= 0 {
    return
  }
  for y = 0; y < rh; y = y + 1 {
    let base = (y0 + y) * pw + x0
    for x = 0; x < rw; x = x + 1 {
      dst[base + x] = src[base + x]
    }
  }
  ignore(self)
}

///|
/// Pack the decoded sample planes into the output picture bytes.
fn Ffv1Decoder::pack_frame(self : Ffv1Decoder) -> Ffv1Frame {
  let w = self.width
  let h = self.height
  let cw = ceil_rshift(w, self.chroma_h_shift)
  let ch = ceil_rshift(h, self.chroma_v_shift)
  let fmt = self.pix_fmt
  let bits = self.bits_per_raw_sample
  let depth : Int = if bits > 0 { bits } else { 8 }
  let chromatic = has_chroma_planes(fmt)
  let bytes = if fmt.has_prefix("yuv") {
    if bits <= 8 {
      let y = self.cur[0]
      let u = self.cur[1]
      let v = self.cur[2]
      let out : Array[Byte] = Array::make(w * h + 2 * cw * ch, b'\x00')
      for i = 0; i < w * h; i = i + 1 {
        out[i] = y[i].to_byte()
      }
      let base = w * h
      for i = 0; i < cw * ch; i = i + 1 {
        out[base + i] = u[i].to_byte()
        out[base + cw * ch + i] = v[i].to_byte()
      }
      if fmt.has_prefix("yuva") {
        let a = self.cur[3]
        for i = 0; i < w * h; i = i + 1 {
          out.push(a[i].to_byte())
        }
      }
      Bytes::from_array(out)
    } else {
      let count = if fmt.has_prefix("yuva") { 4 } else { 3 }
      let sizes : Array[Int] = [w * h, cw * ch, cw * ch, w * h]
      let samples = if count == 4 {
        2 * w * h + 2 * cw * ch
      } else {
        w * h + 2 * cw * ch
      }
      let out : Array[Byte] = Array::make(2 * samples, b'\x00')
      let mut off = 0
      for p = 0; p < count; p = p + 1 {
        let plane = self.cur[p]
        let n = sizes[p]
        for i = 0; i < n; i = i + 1 {
          let v = plane[i] & 0xFFFF
          out[off + 2 * i] = (v & 0xFF).to_byte()
          out[off + 2 * i + 1] = ((v >> 8) & 0xFF).to_byte()
        }
        off = off + 2 * n
      }
      Bytes::from_array(out)
    }
  } else if fmt == "gray8" {
    let y = self.cur[0]
    let out : Array[Byte] = Array::make(w * h, b'\x00')
    for i = 0; i < w * h; i = i + 1 {
      out[i] = y[i].to_byte()
    }
    Bytes::from_array(out)
  } else if fmt.has_prefix("gray") || self.bayer {
    let y = self.cur[0]
    let out : Array[Byte] = Array::make(2 * w * h, b'\x00')
    for i = 0; i < w * h; i = i + 1 {
      let v = y[i] & 0xFFFF
      out[2 * i] = (v & 0xFF).to_byte()
      out[2 * i + 1] = ((v >> 8) & 0xFF).to_byte()
    }
    Bytes::from_array(out)
  } else if fmt == "ya8" || fmt == "yaf16le" {
    let y = self.cur[0]
    let a = self.cur[1]
    let step = if fmt == "yaf16le" { 2 } else { 1 }
    let out : Array[Byte] = Array::make(2 * step * w * h, b'\x00')
    for i = 0; i < w * h; i = i + 1 {
      for byte in 0..<step {
        out[2 * step * i + byte] = (y[i] >> (8 * byte)).to_byte()
        out[2 * step * i + step + byte] = (a[i] >> (8 * byte)).to_byte()
      }
    }
    Bytes::from_array(out)
  } else if fmt == "0rgb32" || fmt == "bgra" {
    let p = self.cur[0]
    let out : Array[Byte] = Array::make(4 * w * h, b'\x00')
    for i = 0; i < w * h; i = i + 1 {
      let v = p[i]
      out[4 * i] = (v & 0xFF).to_byte()
      out[4 * i + 1] = ((v >> 8) & 0xFF).to_byte()
      out[4 * i + 2] = ((v >> 16) & 0xFF).to_byte()
      out[4 * i + 3] = ((v >> 24) & 0xFF).to_byte()
    }
    Bytes::from_array(out)
  } else {
    // gbrp*/gbrap* planar RGB.
    let count = if fmt.has_prefix("gbrap") { 4 } else { 3 }
    let step = if bits == 32 { 4 } else { 2 }
    let out : Array[Byte] = Array::make(step * count * w * h, b'\x00')
    for p = 0; p < count; p = p + 1 {
      let plane = self.cur[p]
      let base = step * p * w * h
      for i = 0; i < w * h; i = i + 1 {
        for byte in 0..<step {
          out[base + step * i + byte] = ((plane[i] >> (8 * byte)) & 0xFF).to_byte()
        }
      }
    }
    Bytes::from_array(out)
  }
  {
    width: w,
    height: h,
    pix_fmt: fmt,
    bit_depth: depth,
    log2_chroma_w: if chromatic { self.chroma_h_shift } else { 0 },
    log2_chroma_h: if chromatic { self.chroma_v_shift } else { 0 },
    has_chroma: chromatic,
    data: bytes,
  }
}
