/// MoonBit port of the HuffYUV decoder from FFmpeg 9.0.3
/// `libavcodec/huffyuvdec.c`, `libavcodec/huffyuv.c`, `libavcodec/huffyuvdsp.c`
/// and `libavcodec/lossless_videodsp.c` (LGPL-2.1-or-later).
/// Copyright (c) 2002-2014 Michael Niedermayer. This port keeps the same license.
/// Distributed without warranty, including implied merchantability or
/// fitness for a particular purpose. See LICENSE.md.
///
/// Supported: HuffYUV (`HFYU`) and FFmpeg HuffYUV (`FFVH`), versions 0-3:
/// classic 12/16/24/32 bpp streams, 8-16 bit planar YUV/Gray/RGB/alpha
/// formats and the left/plane/median predictors. Decoded frames are packed
/// plane by plane (G, B, R, A for planar RGB; 16-bit samples are 16-bit
/// little endian). `BGR0` output keeps the unused fourth byte at 0xFF as
/// FFmpeg's decoder writes it.

///|
pub struct HuffyuvFrame {
  width : Int32
  height : Int32
  pix_fmt : String
  bit_depth : Int32
  log2_chroma_w : Int32
  log2_chroma_h : Int32
  has_chroma : Bool
  data : Bytes
}

///|
pub struct HuffyuvDecoder {
  width : Int32
  height : Int32
  pix_fmt : String
  bit_depth : Int32
  log2_chroma_w : Int32
  log2_chroma_h : Int32
  has_chroma : Bool
  version : Int32
  predictor : Int32
  decorrelate : Bool
  bitstream_bpp : Int32
  bps : Int32
  mask : Int32
  vlc_n : Int32
  alpha : Bool
  chroma : Bool
  yuv : Bool
  chroma_h_shift : Int32
  chroma_v_shift : Int32
  interlaced : Bool
  context_tables : Bool
  table_count : Int32
  plane_count : Int32
  plane_sample_bytes : Int32
  mut tables : Array[HyHuff]
  mut error_count : Int32
  init_ok : Bool
}

///|
fn hy_fmt_from_extradata_key(key : Int32) -> String {
  match key {
    0x070 => "gray"
    0x0F0 => "gray16le"
    0x470 => "gbrp"
    0x480 => "gbrp9le"
    0x490 => "gbrp10le"
    0x4B0 => "gbrp12le"
    0x4D0 => "gbrp14le"
    0x4F0 => "gbrp16le"
    0x570 => "gbrap"
    0x670 => "yuv444p"
    0x680 => "yuv444p9le"
    0x690 => "yuv444p10le"
    0x6B0 => "yuv444p12le"
    0x6D0 => "yuv444p14le"
    0x6F0 => "yuv444p16le"
    0x671 => "yuv422p"
    0x681 => "yuv422p9le"
    0x691 => "yuv422p10le"
    0x6B1 => "yuv422p12le"
    0x6D1 => "yuv422p14le"
    0x6F1 => "yuv422p16le"
    0x672 => "yuv411p"
    0x674 => "yuv440p"
    0x675 => "yuv420p"
    0x685 => "yuv420p9le"
    0x695 => "yuv420p10le"
    0x6B5 => "yuv420p12le"
    0x6D5 => "yuv420p14le"
    0x6F5 => "yuv420p16le"
    0x67A => "yuv410p"
    0x770 => "yuva444p"
    0x780 => "yuva444p9le"
    0x790 => "yuva444p10le"
    0x7F0 => "yuva444p16le"
    0x771 => "yuva422p"
    0x781 => "yuva422p9le"
    0x791 => "yuva422p10le"
    0x7F1 => "yuva422p16le"
    0x775 => "yuva420p"
    0x785 => "yuva420p9le"
    0x795 => "yuva420p10le"
    0x7F5 => "yuva420p16le"
    _ => ""
  }
}

///|
/// Create a decoder from the AVI `strf` fields. Invalid setup does not raise:
/// `error_count()` becomes 1 and `decode` returns no frames.
pub fn HuffyuvDecoder::new(
  width : Int32,
  height : Int32,
  bits_per_coded_sample? : Int32,
  extradata? : Bytes,
) -> HuffyuvDecoder {
  let w = width.to_int()
  let h = height.to_int()
  let bpp_in = match bits_per_coded_sample {
    Some(v) => v.to_int()
    None => 0
  }
  let extra = match extradata {
    Some(e) => e
    None => Bytes::make(0, b'\x00')
  }
  let mut init_ok = w > 0 && h > 0
  let mut version = 0
  let mut predictor = 0
  let mut decorrelate = false
  let mut bitstream_bpp = bpp_in - (bpp_in & 7)
  let mut bps = 8
  let mut mask = 255
  let mut vlc_n = 256
  let mut alpha = false
  let mut chroma = true
  let mut yuv = false
  let mut chroma_h_shift = 0
  let mut chroma_v_shift = 0
  let mut interlaced = h > 288
  let mut context_tables = false
  let mut tables : Array[HyHuff] = []
  let mut table_count = 3
  let mut pix_fmt = ""
  let mut bit_depth = 8
  let mut log2_w = 0
  let mut log2_h = 0
  let mut has_chroma = false
  let mut plane_count = 1
  let mut plane_sample_bytes = 1
  if init_ok {
    if extra.length() > 0 {
      if (bpp_in & 7) != 0 && bpp_in != 12 {
        version = 1
      } else if extra.length() > 3 && extra[3].to_int() == 0 {
        version = 2
      } else {
        version = 3
      }
    } else {
      version = 0
    }
    if version >= 2 {
      if extra.length() < 4 {
        init_ok = false
      } else {
        let pred_method = extra[0].to_int()
        decorrelate = (pred_method & 64) != 0
        predictor = pred_method & 63
        if version == 2 {
          bitstream_bpp = extra[1].to_int()
          if bitstream_bpp == 0 {
            bitstream_bpp = bpp_in - (bpp_in & 7)
          }
        } else {
          bps = (extra[1].to_int() >> 4) + 1
          if bps > 16 {
            init_ok = false
          }
          mask = (1 << bps) - 1
          vlc_n = if 1 << bps < 16384 { 1 << bps } else { 16384 }
          chroma_h_shift = extra[1].to_int() & 3
          chroma_v_shift = (extra[1].to_int() >> 2) & 3
          yuv = (extra[2].to_int() & 1) != 0
          chroma = (extra[2].to_int() & 3) != 0
          alpha = (extra[2].to_int() & 4) != 0
        }
        if init_ok {
          let interlace = (extra[2].to_int() & 0x30) >> 4
          if interlace == 1 {
            interlaced = true
          } else if interlace == 2 {
            interlaced = false
          }
          context_tables = (extra[2].to_int() & 0x40) != 0
          table_count = if version > 2 {
            1 + (if alpha { 1 } else { 0 }) + (if chroma { 2 } else { 0 })
          } else {
            3
          }
          match hy_read_tables(extra, 4, table_count, vlc_n) {
            Some(pair) => {
              let (tables_read, _) = pair
              tables = tables_read
            }
            None => init_ok = false
          }
        }
      }
    } else {
      let low = bpp_in & 7
      if low == 1 {
        predictor = 0
        decorrelate = false
      } else if low == 2 {
        predictor = 0
        decorrelate = true
      } else if low == 3 {
        predictor = 1
        decorrelate = bpp_in >= 24
      } else if low == 4 {
        predictor = 2
        decorrelate = false
      } else {
        predictor = 0
        decorrelate = false
      }
      bitstream_bpp = bpp_in - (bpp_in & 7)
      context_tables = false
      match hy_classic_tables(bitstream_bpp) {
        Some(t) => tables = t
        None => init_ok = false
      }
    }
  }
  if init_ok {
    if version <= 2 {
      if bitstream_bpp == 12 {
        pix_fmt = "yuv420p"
        yuv = true
        chroma_h_shift = 1
        chroma_v_shift = 1
        log2_w = 1
        log2_h = 1
        has_chroma = true
        plane_count = 3
      } else if bitstream_bpp == 16 {
        pix_fmt = "yuv422p"
        yuv = true
        chroma_h_shift = 1
        chroma_v_shift = 0
        log2_w = 1
        log2_h = 0
        has_chroma = true
        plane_count = 3
      } else if bitstream_bpp == 24 {
        pix_fmt = "bgr0"
        yuv = false
        chroma = false
        alpha = false
        plane_count = 1
      } else if bitstream_bpp == 32 {
        pix_fmt = "bgra"
        yuv = false
        chroma = false
        alpha = true
        plane_count = 1
      } else {
        init_ok = false
      }
    } else {
      let key = ((if chroma { 1 } else { 0 }) << 10) |
        ((if yuv { 1 } else { 0 }) << 9) |
        ((if alpha { 1 } else { 0 }) << 8) |
        ((bps - 1) << 4) |
        chroma_h_shift |
        (chroma_v_shift << 2)
      pix_fmt = hy_fmt_from_extradata_key(key)
      if pix_fmt == "" {
        init_ok = false
      } else {
        bit_depth = bps
        plane_sample_bytes = if bps > 8 { 2 } else { 1 }
        plane_count = 1 +
          (if chroma { 2 } else { 0 }) +
          (if alpha { 1 } else { 0 })
        has_chroma = yuv
        log2_w = if yuv { chroma_h_shift } else { 0 }
        log2_h = if yuv { chroma_v_shift } else { 0 }
      }
    }
  }
  if init_ok {
    if (pix_fmt == "yuv422p" || pix_fmt == "yuv420p") && (w & 1) != 0 {
      init_ok = false
    }
    if predictor == 2 && pix_fmt == "yuv422p" && w % 4 != 0 {
      init_ok = false
    }
    if predictor != 0 && predictor != 1 && predictor != 2 {
      init_ok = false
    }
  }
  {
    width,
    height,
    pix_fmt,
    bit_depth,
    log2_chroma_w: log2_w,
    log2_chroma_h: log2_h,
    has_chroma,
    version,
    predictor,
    decorrelate,
    bitstream_bpp,
    bps,
    mask,
    vlc_n,
    alpha,
    chroma,
    yuv,
    chroma_h_shift,
    chroma_v_shift,
    interlaced,
    context_tables,
    table_count,
    plane_count,
    plane_sample_bytes,
    tables,
    error_count: if init_ok {
      0
    } else {
      1
    },
    init_ok,
  }
}

///|
/// Number of decoding/initialization errors observed so far.
pub fn HuffyuvDecoder::error_count(self : HuffyuvDecoder) -> Int32 {
  self.error_count
}

///|
/// Output pixel format name (FFmpeg `AV_PIX_FMT_*` spelling, little-endian
/// for 9-16 bit formats).
pub fn HuffyuvDecoder::pix_fmt(self : HuffyuvDecoder) -> String {
  self.pix_fmt
}

///|
/// Bit depth of the decoded samples.
pub fn HuffyuvDecoder::bit_depth(self : HuffyuvDecoder) -> Int32 {
  self.bit_depth
}

///|
/// Swap each 32-bit little-endian bitstream word into big-endian byte order
/// (`bswap_buf`); trailing bytes below a full word are zeroed.
fn hy_bswap_words(data : Bytes) -> Array[Byte] {
  let n = data.length()
  let out : Array[Byte] = Array::make(n, b'\x00')
  let words = n / 4
  for k in 0..<words {
    out[k * 4] = data[k * 4 + 3]
    out[k * 4 + 1] = data[k * 4 + 2]
    out[k * 4 + 2] = data[k * 4 + 1]
    out[k * 4 + 3] = data[k * 4]
  }
  out
}

///|
fn hy_load_sample(buf : Array[Byte], idx : Int32, two : Bool) -> Int32 {
  if two {
    buf[idx * 2].to_int() | (buf[idx * 2 + 1].to_int() << 8)
  } else {
    buf[idx].to_int()
  }
}

///|
fn hy_store_sample(
  buf : Array[Byte],
  idx : Int32,
  v : Int32,
  two : Bool,
) -> Unit {
  if two {
    buf[idx * 2] = (v & 0xFF).to_byte()
    buf[idx * 2 + 1] = ((v >> 8) & 0xFF).to_byte()
  } else {
    buf[idx] = (v & 0xFF).to_byte()
  }
}

///|
fn hy_mid_pred(a : Int32, b : Int32, c : Int32) -> Int32 {
  let (mn, mx) = if a < b { (a, b) } else { (b, a) }
  let m = if c > mx { mx } else { c }
  if m > mn {
    m
  } else {
    mn
  }
}

///|
fn hy_add_left_plane(
  dst : Array[Byte],
  row_start : Int32,
  diff : FixedArray[Int32],
  count : Int32,
  acc : Int32,
  mask : Int32,
  two : Bool,
) -> Int32 {
  let mut a = acc
  for i in 0..<count {
    a = (a + diff[i]) & mask
    hy_store_sample(dst, row_start + i, a, two)
  }
  a
}

///|
fn hy_add_median_plane(
  dst : Array[Byte],
  dst_start : Int32,
  src : Array[Byte],
  src_start : Int32,
  diff : FixedArray[Int32],
  count : Int32,
  left : Ref[Int32],
  left_top : Ref[Int32],
  mask : Int32,
  two : Bool,
) -> Unit {
  for i in 0..<count {
    let s = hy_load_sample(src, src_start + i, two)
    let l = left.val
    let lt = left_top.val
    let pred = hy_mid_pred(l, s, (l + s - lt) & mask)
    let v = (pred + diff[i]) & mask
    left.val = v
    left_top.val = s
    hy_store_sample(dst, dst_start + i, v, two)
  }
}

///|
fn hy_add_plane_bytes(
  dst : Array[Byte],
  dst_start : Int32,
  src_start : Int32,
  count : Int32,
  mask : Int32,
  two : Bool,
) -> Unit {
  for i in 0..<count {
    let a = hy_load_sample(dst, dst_start + i, two)
    let b = hy_load_sample(dst, src_start + i, two)
    hy_store_sample(dst, dst_start + i, (a + b) & mask, two)
  }
}

///|
fn hy_concat_planes(planes : Array[Array[Byte]]) -> Bytes {
  let mut total = 0
  for p in planes {
    total += p.length()
  }
  let out : Array[Byte] = Array::make(total, b'\x00')
  let mut off = 0
  for p in planes {
    for i in 0..<p.length() {
      out[off + i] = p[i]
    }
    off += p.length()
  }
  Bytes::from_array(out)
}

///|
fn HuffyuvDecoder::decode_plane_row(
  self : HuffyuvDecoder,
  br : @shared.BitReader,
  w : Int32,
  plane : Int32,
  errors : Ref[Int32],
) -> FixedArray[Int32] {
  let out = FixedArray::make(w, 0)
  if plane < 0 || plane >= self.tables.length() {
    errors.val += 1
    return out
  }
  let huff = self.tables[plane]
  let mut i = 0
  if self.bps <= 14 {
    let half = w / 2
    while i < half && br.bits_left() > 0 {
      out[2 * i] = hy_huff_decode(huff, br, errors)
      out[2 * i + 1] = hy_huff_decode(huff, br, errors)
      i += 1
    }
    if (w & 1) != 0 && i == half && br.bits_left() > 0 {
      out[w - 1] = hy_huff_decode(huff, br, errors)
    }
  } else {
    let half = w / 2
    while i < half && br.bits_left() > 0 {
      let s0 = hy_huff_decode(huff, br, errors) * 4 +
        br.read(2).reinterpret_as_int()
      let s1 = hy_huff_decode(huff, br, errors) * 4 +
        br.read(2).reinterpret_as_int()
      out[2 * i] = s0
      out[2 * i + 1] = s1
      i += 1
    }
    if (w & 1) != 0 && i == half && br.bits_left() > 0 {
      out[w - 1] = hy_huff_decode(huff, br, errors) * 4 +
        br.read(2).reinterpret_as_int()
    }
  }
  out
}

///|
fn HuffyuvDecoder::decode_gray_row(
  self : HuffyuvDecoder,
  br : @shared.BitReader,
  count : Int32,
  errors : Ref[Int32],
) -> FixedArray[Int32] {
  let out = FixedArray::make(count, 0)
  if self.tables.length() < 1 {
    errors.val += 1
    return out
  }
  let huff = self.tables[0]
  let half = count / 2
  let mut i = 0
  while i < half && br.bits_left() > 0 {
    out[2 * i] = hy_huff_decode(huff, br, errors)
    out[2 * i + 1] = hy_huff_decode(huff, br, errors)
    i += 1
  }
  out
}

///|
/// Decode interleaved luma/chroma pairs for the classic YUV streams. The
/// bitstream order per pair is luma, U, luma, V as in `decode_422_bitstream`.
fn HuffyuvDecoder::decode_422_row(
  self : HuffyuvDecoder,
  br : @shared.BitReader,
  count : Int32,
  errors : Ref[Int32],
) -> (FixedArray[Int32], FixedArray[Int32], FixedArray[Int32]) {
  let half = count / 2
  let y = FixedArray::make(count, 0)
  let u = FixedArray::make(half, 0)
  let v = FixedArray::make(half, 0)
  if self.tables.length() < 3 {
    errors.val += 1
    return (y, u, v)
  }
  let mut i = 0
  while i < half && br.bits_left() > 0 {
    y[2 * i] = hy_huff_decode(self.tables[0], br, errors)
    u[i] = hy_huff_decode(self.tables[1], br, errors)
    y[2 * i + 1] = hy_huff_decode(self.tables[0], br, errors)
    v[i] = hy_huff_decode(self.tables[2], br, errors)
    i += 1
  }
  (y, u, v)
}

///|
/// Decode one BGR/BGRA pixel row into per-pixel channel differences in
/// B, G, R, A memory order (`decode_bgr_bitstream` / `decode_bgr_1`).
fn HuffyuvDecoder::decode_bgr_row(
  self : HuffyuvDecoder,
  br : @shared.BitReader,
  count : Int32,
  with_alpha : Bool,
  errors : Ref[Int32],
) -> FixedArray[Int32] {
  let out = FixedArray::make(count * 4, 0)
  if self.tables.length() < 3 {
    errors.val += 1
    return out
  }
  let t0 = self.tables[0]
  let t1 = self.tables[1]
  let t2 = self.tables[2]
  let mut i = 0
  while i < count && br.bits_left() > 0 {
    if self.decorrelate {
      let g = hy_huff_decode(t1, br, errors)
      let b = (hy_huff_decode(t0, br, errors) + g) & 0xFF
      let r = (hy_huff_decode(t2, br, errors) + g) & 0xFF
      out[4 * i] = b
      out[4 * i + 1] = g
      out[4 * i + 2] = r
    } else {
      out[4 * i] = hy_huff_decode(t0, br, errors)
      out[4 * i + 1] = hy_huff_decode(t1, br, errors)
      out[4 * i + 2] = hy_huff_decode(t2, br, errors)
    }
    if with_alpha {
      out[4 * i + 3] = hy_huff_decode(t2, br, errors)
    } else {
      out[4 * i + 3] = 0
    }
    i += 1
  }
  out
}

///|
/// `add_hfyu_left_pred_bgr32`: predict each of B/G/R/A independently across
/// the row; `left` is updated in place to the last reconstructed pixel.
fn hy_add_left_bgr(
  dst : Array[Byte],
  dst_off : Int32,
  diff : FixedArray[Int32],
  count : Int32,
  left : FixedArray[Int32],
) -> Unit {
  for i in 0..<count {
    for c in 0..<4 {
      let v = (left[c] + diff[4 * i + c]) & 0xFF
      left[c] = v
      dst[dst_off + 4 * i + c] = v.to_byte()
    }
  }
}

///|
fn hy_add_bytes_raw(
  dst : Array[Byte],
  dst_off : Int32,
  src_off : Int32,
  count : Int32,
) -> Unit {
  for i in 0..<count {
    dst[dst_off + i] = (dst[dst_off + i].to_int() + dst[src_off + i].to_int()).to_byte()
  }
}

///|
fn HuffyuvDecoder::decode_v3_planes(
  self : HuffyuvDecoder,
  br : @shared.BitReader,
  errors : Ref[Int32],
) -> Bytes {
  let w = self.width.to_int()
  let h = self.height.to_int()
  let two = self.plane_sample_bytes == 2
  let mask = self.mask.to_int()
  let step = if self.interlaced { 2 } else { 1 }
  let planes : Array[Array[Byte]] = []
  for plane in 0..<self.plane_count {
    let mut pw = w
    let mut ph = h
    if self.chroma && (plane == 1 || plane == 2) {
      pw = w >> self.chroma_h_shift
      ph = h >> self.chroma_v_shift
    }
    let buf : Array[Byte] = Array::make(
      pw * ph * self.plane_sample_bytes,
      b'\x00',
    )
    if self.predictor == 0 || self.predictor == 1 {
      let mut left = 0
      for y in 0..<ph {
        let temp = self.decode_plane_row(br, pw, plane, errors)
        left = hy_add_left_plane(buf, y * pw, temp, pw, left, mask, two)
        if self.predictor == 1 && y > (if self.interlaced { 1 } else { 0 }) {
          hy_add_plane_bytes(buf, y * pw, (y - step) * pw, pw, mask, two)
        }
      }
    } else if self.predictor == 2 {
      let mut row = 0
      let mut left = 0
      if ph > 0 {
        let temp = self.decode_plane_row(br, pw, plane, errors)
        left = hy_add_left_plane(buf, 0, temp, pw, 0, mask, two)
        row = 1
      }
      if row < ph && self.interlaced {
        let temp = self.decode_plane_row(br, pw, plane, errors)
        left = hy_add_left_plane(buf, row * pw, temp, pw, left, mask, two)
        row += 1
      }
      if row < ph {
        let left_ref = Ref(left)
        let lt_ref = Ref(hy_load_sample(buf, 0, two) & 0xFF)
        let temp = self.decode_plane_row(br, pw, plane, errors)
        hy_add_median_plane(
          buf,
          row * pw,
          buf,
          0,
          temp,
          pw,
          left_ref,
          lt_ref,
          mask,
          two,
        )
        row += 1
        while row < ph {
          let diff = self.decode_plane_row(br, pw, plane, errors)
          hy_add_median_plane(
            buf,
            row * pw,
            buf,
            (row - step) * pw,
            diff,
            pw,
            left_ref,
            lt_ref,
            mask,
            two,
          )
          row += 1
        }
      }
    }
    planes.push(buf)
  }
  hy_concat_planes(planes)
}

///|
fn HuffyuvDecoder::decode_v2_yuv(
  self : HuffyuvDecoder,
  br : @shared.BitReader,
  errors : Ref[Int32],
) -> Bytes {
  let w = self.width.to_int()
  let h = self.height.to_int()
  let width2 = w / 2
  let ch = if self.bitstream_bpp == 12 { h / 2 } else { h }
  let yp : Array[Byte] = Array::make(w * h, b'\x00')
  let up : Array[Byte] = Array::make(width2 * ch, b'\x00')
  let vp : Array[Byte] = Array::make(width2 * ch, b'\x00')
  let mut leftv = br.read(8).reinterpret_as_int()
  hy_store_sample(vp, 0, leftv, false)
  let mut lefty = br.read(8).reinterpret_as_int()
  hy_store_sample(yp, 1, lefty, false)
  let mut leftu = br.read(8).reinterpret_as_int()
  hy_store_sample(up, 0, leftu, false)
  hy_store_sample(yp, 0, br.read(8).reinterpret_as_int(), false)
  let mut y = 1
  let mut cy = 1
  let step = if self.interlaced { 2 } else { 1 }
  if self.predictor == 2 {
    let first = self.decode_422_row(br, w - 2, errors)
    let (fy, fu, fv) = first
    lefty = hy_add_left_plane(yp, 2, fy, w - 2, lefty, 0xFF, false)
    leftu = hy_add_left_plane(up, 1, fu, width2 - 1, leftu, 0xFF, false)
    leftv = hy_add_left_plane(vp, 1, fv, width2 - 1, leftv, 0xFF, false)
    if y >= h {
      return hy_concat_planes([yp, up, vp])
    }
    if self.interlaced {
      let second = self.decode_422_row(br, w, errors)
      let (sy, su, sv) = second
      lefty = hy_add_left_plane(yp, y * w, sy, w, lefty, 0xFF, false)
      leftu = hy_add_left_plane(up, cy * width2, su, width2, leftu, 0xFF, false)
      leftv = hy_add_left_plane(vp, cy * width2, sv, width2, leftv, 0xFF, false)
      y += 1
      cy += 1
      if y >= h {
        return hy_concat_planes([yp, up, vp])
      }
    }
    let y_left = Ref(lefty)
    let u_left = Ref(leftu)
    let v_left = Ref(leftv)
    let y_lt = Ref(hy_load_sample(yp, 3, false) & 0xFF)
    let u_lt = Ref(hy_load_sample(up, 1, false) & 0xFF)
    let v_lt = Ref(hy_load_sample(vp, 1, false) & 0xFF)
    let prefix = self.decode_422_row(br, 4, errors)
    let (py, pu, pv) = prefix
    y_left.val = hy_add_left_plane(yp, y * w, py, 4, y_left.val, 0xFF, false)
    u_left.val = hy_add_left_plane(
      up,
      cy * width2,
      pu,
      2,
      u_left.val,
      0xFF,
      false,
    )
    v_left.val = hy_add_left_plane(
      vp,
      cy * width2,
      pv,
      2,
      v_left.val,
      0xFF,
      false,
    )
    let rest = self.decode_422_row(br, w - 4, errors)
    let (ry, ru, rv) = rest
    hy_add_median_plane(
      yp,
      y * w + 4,
      yp,
      4,
      ry,
      w - 4,
      y_left,
      y_lt,
      0xFF,
      false,
    )
    hy_add_median_plane(
      up,
      cy * width2 + 2,
      up,
      2,
      ru,
      width2 - 2,
      u_left,
      u_lt,
      0xFF,
      false,
    )
    hy_add_median_plane(
      vp,
      cy * width2 + 2,
      vp,
      2,
      rv,
      width2 - 2,
      v_left,
      v_lt,
      0xFF,
      false,
    )
    y += 1
    cy += 1
    while y < h {
      if self.bitstream_bpp == 12 {
        while 2 * cy > y && y < h {
          let gray = self.decode_gray_row(br, w, errors)
          hy_add_median_plane(
            yp,
            y * w,
            yp,
            (y - step) * w,
            gray,
            w,
            y_left,
            y_lt,
            0xFF,
            false,
          )
          y += 1
        }
        if y >= h {
          break
        }
      }
      let row = self.decode_422_row(br, w, errors)
      let (dy, du, dv) = row
      hy_add_median_plane(
        yp,
        y * w,
        yp,
        (y - step) * w,
        dy,
        w,
        y_left,
        y_lt,
        0xFF,
        false,
      )
      hy_add_median_plane(
        up,
        cy * width2,
        up,
        (cy - step) * width2,
        du,
        width2,
        u_left,
        u_lt,
        0xFF,
        false,
      )
      hy_add_median_plane(
        vp,
        cy * width2,
        vp,
        (cy - step) * width2,
        dv,
        width2,
        v_left,
        v_lt,
        0xFF,
        false,
      )
      y += 1
      cy += 1
    }
  } else {
    let first = self.decode_422_row(br, w - 2, errors)
    let (fy, fu, fv) = first
    lefty = hy_add_left_plane(yp, 2, fy, w - 2, lefty, 0xFF, false)
    leftu = hy_add_left_plane(up, 1, fu, width2 - 1, leftu, 0xFF, false)
    leftv = hy_add_left_plane(vp, 1, fv, width2 - 1, leftv, 0xFF, false)
    while y < h {
      if self.bitstream_bpp == 12 {
        let gray = self.decode_gray_row(br, w, errors)
        lefty = hy_add_left_plane(yp, y * w, gray, w, lefty, 0xFF, false)
        if self.predictor == 1 && y > (if self.interlaced { 1 } else { 0 }) {
          hy_add_plane_bytes(yp, y * w, (y - step) * w, w, 0xFF, false)
        }
        y += 1
        if y >= h {
          break
        }
      }
      let row = self.decode_422_row(br, w, errors)
      let (dy, du, dv) = row
      lefty = hy_add_left_plane(yp, y * w, dy, w, lefty, 0xFF, false)
      leftu = hy_add_left_plane(up, cy * width2, du, width2, leftu, 0xFF, false)
      leftv = hy_add_left_plane(vp, cy * width2, dv, width2, leftv, 0xFF, false)
      if self.predictor == 1 && cy > (if self.interlaced { 1 } else { 0 }) {
        hy_add_plane_bytes(yp, y * w, (y - step) * w, w, 0xFF, false)
        hy_add_plane_bytes(
          up,
          cy * width2,
          (cy - step) * width2,
          width2,
          0xFF,
          false,
        )
        hy_add_plane_bytes(
          vp,
          cy * width2,
          (cy - step) * width2,
          width2,
          0xFF,
          false,
        )
      }
      y += 1
      cy += 1
    }
  }
  hy_concat_planes([yp, up, vp])
}

///|
fn HuffyuvDecoder::decode_v2_bgr(
  self : HuffyuvDecoder,
  br : @shared.BitReader,
  errors : Ref[Int32],
) -> Bytes {
  let w = self.width.to_int()
  let h = self.height.to_int()
  let out : Array[Byte] = Array::make(w * h * 4, b'\x00')
  let left = FixedArray::make(4, 0)
  let last = (h - 1) * w * 4
  if self.bitstream_bpp == 32 {
    let a = br.read(8).reinterpret_as_int()
    left[3] = a
    out[last + 3] = a.to_byte()
    let r = br.read(8).reinterpret_as_int()
    left[2] = r
    out[last + 2] = r.to_byte()
    let g = br.read(8).reinterpret_as_int()
    left[1] = g
    out[last + 1] = g.to_byte()
    let b = br.read(8).reinterpret_as_int()
    left[0] = b
    out[last] = b.to_byte()
  } else {
    let r = br.read(8).reinterpret_as_int()
    left[2] = r
    out[last + 2] = r.to_byte()
    let g = br.read(8).reinterpret_as_int()
    left[1] = g
    out[last + 1] = g.to_byte()
    let b = br.read(8).reinterpret_as_int()
    left[0] = b
    out[last] = b.to_byte()
    left[3] = 255
    out[last + 3] = b'\xff'
    let _ = br.read(8)
  }
  if self.predictor != 0 && self.predictor != 1 {
    errors.val += 1
    return Bytes::from_array(out)
  }
  let with_alpha = self.bitstream_bpp == 32
  let first = self.decode_bgr_row(br, w - 1, with_alpha, errors)
  hy_add_left_bgr(out, last + 4, first, w - 1, left)
  let step = if self.interlaced { 2 } else { 1 }
  let mut y = h - 2
  while y >= 0 {
    let row = self.decode_bgr_row(br, w, with_alpha, errors)
    let dst = y * w * 4
    hy_add_left_bgr(out, dst, row, w, left)
    if self.predictor == 1 {
      if self.bitstream_bpp != 32 {
        left[3] = 0
      }
      if y < h - 1 - (if self.interlaced { 1 } else { 0 }) {
        hy_add_bytes_raw(out, dst, (y + step) * w * 4, 4 * w)
      }
    }
    y -= 1
  }
  Bytes::from_array(out)
}

///|
/// Decode one HuffYUV/FFVH packet into a frame. Invalid setup returns no
/// frames; malformed packets increment `error_count` and are skipped.
pub fn HuffyuvDecoder::decode(
  self : HuffyuvDecoder,
  packet : Bytes,
) -> Array[HuffyuvFrame] {
  let out : Array[HuffyuvFrame] = []
  if !self.init_ok {
    self.error_count += 1
    return out
  }
  let w = self.width.to_int()
  let h = self.height.to_int()
  let buf_size = packet.length()
  if buf_size < (w * h + 7) / 8 {
    self.error_count += 1
    return out
  }
  let swapped_arr = hy_bswap_words(packet)
  let swapped = Bytes::from_array(swapped_arr)
  let mut table_size = 0
  if self.context_tables {
    match hy_read_tables(swapped, 0, self.table_count, self.vlc_n) {
      Some(pair) => {
        let (new_tables, used) = pair
        self.tables = new_tables
        table_size = used
      }
      None => {
        self.error_count += 1
        return out
      }
    }
  }
  if table_size >= buf_size {
    self.error_count += 1
    return out
  }
  let bits_bytes = buf_size - table_size
  if bits_bytes >= 2147483647 / 8 {
    self.error_count += 1
    return out
  }
  let payload = if table_size == 0 {
    swapped
  } else {
    swapped[table_size:].to_owned()
  }
  let br = @shared.BitReader::with_size(payload, bits_bytes * 8)
  let errors = Ref(0)
  let frame_bytes = if self.version > 2 {
    self.decode_v3_planes(br, errors)
  } else if self.bitstream_bpp < 24 {
    self.decode_v2_yuv(br, errors)
  } else {
    self.decode_v2_bgr(br, errors)
  }
  if errors.val > 0 {
    self.error_count += errors.val
  }
  out.push({
    width: self.width,
    height: self.height,
    pix_fmt: self.pix_fmt,
    bit_depth: self.bit_depth,
    log2_chroma_w: self.log2_chroma_w,
    log2_chroma_h: self.log2_chroma_h,
    has_chroma: self.has_chroma,
    data: frame_bytes,
  })
  out
}
