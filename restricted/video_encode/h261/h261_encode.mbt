///|
/// MoonBit H.261 encoder.
///
/// The bitstream syntax follows FFmpeg libavcodec/h261enc.c and
/// libavcodec/h261data.c (LGPL-2.1-or-later,
/// Copyright (c) 2002-2004 Michael Niedermayer and
/// Copyright (c) 2004 Maarten Daniels). See LICENSE.md.
///
/// Scope: QCIF (176x144) and CIF (352x288), 8-bit yuv420p, I and P pictures.
/// Each picture has one header and 3 (QCIF) or 12 (CIF) GOBs of 33 macroblocks.
/// I macroblocks use 8-bit intra DC and run-level AC coefficients. P
/// macroblocks use optional integer-pixel motion search and inter residual
/// coding, an optional loop filter, and optional frame-level rate control.

///|
/// H.261 encoder session. `encode_frame` emits an I picture at the start of
/// every GOP (default GOP size 1, so every frame is I) and P pictures in
/// between. It keeps the reconstructed reference picture, matched
/// to the decoder IDCT, for temporal prediction.
pub struct H261Encoder {
  width : Int
  height : Int
  format : Int // 0 = QCIF, 1 = CIF
  mut quantiser_scale : Int
  mut rate_target_bits : Int
  mut rate_bitrate : Int
  mut rate_qscale : Int
  mut rate_balance : Int64
  mut temporal_reference : Int
  mut frame_rate : Int
  mut frame_rate_den : Int
  mut temporal_remainder : Int64
  mut gop_size : Int
  mut frames_since_intra : Int
  mut skip_unchanged : Bool
  mut motion_search : Bool
  mut loop_filter : Bool
  mut motion_range : Int
  ref_y : Array[Int]
  ref_u : Array[Int]
  ref_v : Array[Int]
}

///|
pub fn H261Encoder::new(width : Int, height : Int) -> H261Encoder raise {
  let format = if width == 176 && height == 144 {
    0
  } else if width == 352 && height == 288 {
    1
  } else {
    fail("H261Encoder: width/height must be 176x144 (QCIF) or 352x288 (CIF)")
  }
  let cw = width / 2
  let ch = height / 2
  {
    width,
    height,
    format,
    quantiser_scale: 4,
    rate_target_bits: 0,
    rate_bitrate: 0,
    rate_qscale: 4,
    rate_balance: 0L,
    temporal_reference: 0,
    frame_rate: 0,
    frame_rate_den: 1,
    temporal_remainder: 0L,
    gop_size: 1,
    frames_since_intra: 0,
    skip_unchanged: false,
    motion_search: false,
    loop_filter: false,
    motion_range: 4,
    ref_y: Array::make(width * height, 128),
    ref_u: Array::make(cw * ch, 128),
    ref_v: Array::make(cw * ch, 128),
  }
}

///|
/// Set GQUANT, the 5-bit quantiser scale. Valid values are 1..=31.
pub fn H261Encoder::set_quantiser_scale(
  self : H261Encoder,
  qscale : Int,
) -> Unit raise {
  if qscale < 1 || qscale > 31 {
    fail("H261Encoder: quantiser_scale must be in 1..=31")
  }
  self.quantiser_scale = qscale
  self.rate_qscale = qscale
}

///|
/// Enable approximate frame-level bitrate control. Frame rate is in whole
/// frames per second; bitrate is in bits per second. This also sets the input
/// frame rate used for H.261 temporal references. This does not guarantee
/// constant bitrate or a maximum packet size.
pub fn H261Encoder::set_bitrate(self : H261Encoder, bitrate : Int, fps : Int) -> Unit raise {
  self.set_bitrate_ratio(bitrate, fps, 1)
}

///|
/// Enable approximate bitrate control using a rational input frame rate.
pub fn H261Encoder::set_bitrate_ratio(self : H261Encoder, bitrate : Int, num : Int, den : Int) -> Unit raise {
  if bitrate < 1 || bitrate > 100_000_000 {
    fail("H261Encoder: bitrate must be in 1..=100000000")
  }
  self.set_frame_rate_ratio(num, den)
  self.rate_bitrate = bitrate
  self.rate_target_bits = ((bitrate.to_int64() * den.to_int64() + num.to_int64() / 2L) / num.to_int64()).to_int()
  if self.rate_target_bits == 0 { self.rate_target_bits = 1 }
  self.rate_qscale = self.quantiser_scale
  self.rate_balance = 0L
}

///|
/// Set the input frame rate in whole frames per second. Temporal references
/// use the H.261 30000/1001 Hz clock and wrap after 32 ticks.
pub fn H261Encoder::set_frame_rate(self : H261Encoder, fps : Int) -> Unit raise {
  self.set_frame_rate_ratio(fps, 1)
}

///|
/// Set an exact rational frame rate between 1 and 30 frames per second.
/// Numerator and denominator must each be in 1..=1000000.
pub fn H261Encoder::set_frame_rate_ratio(self : H261Encoder, num : Int, den : Int) -> Unit raise {
  if num < 1 || num > 1_000_000 || den < 1 || den > 1_000_000 || num < den || num.to_int64() > den.to_int64() * 30L {
    fail("H261Encoder: frame rate must be between 1 and 30 fps with numerator and denominator in 1..=1000000")
  }
  self.frame_rate = num
  self.frame_rate_den = den
  self.temporal_remainder = num.to_int64() * 1001L / 2L
  if self.rate_bitrate > 0 {
    self.rate_target_bits = ((self.rate_bitrate.to_int64() * den.to_int64() + num.to_int64() / 2L) / num.to_int64()).to_int()
    if self.rate_target_bits == 0 { self.rate_target_bits = 1 }
    self.rate_balance = 0L
  }
}

///|
/// Disable bitrate control and return to the configured fixed quantiser.
pub fn H261Encoder::disable_bitrate_control(self : H261Encoder) -> Unit {
  self.rate_target_bits = 0
  self.rate_bitrate = 0
  self.rate_balance = 0L
}

///|
/// Set the distance between I pictures. Valid values are 1..=1024; the
/// default 1 emits only I pictures. The next frame after this call is an I
/// picture, followed by `gop_size - 1` P pictures.
pub fn H261Encoder::set_gop_size(self : H261Encoder, gop_size : Int) -> Unit raise {
  if gop_size < 1 || gop_size > 1024 {
    fail("H261Encoder: gop_size must be in 1..=1024")
  }
  self.gop_size = gop_size
  self.frames_since_intra = 0
}

///|
/// Enable skipping P-picture macroblocks whose quantised residual is zero.
pub fn H261Encoder::set_skip_unchanged(self : H261Encoder, enabled : Bool) -> Unit {
  self.skip_unchanged = enabled
}

///|
/// Enable integer-pixel motion search for P pictures.
pub fn H261Encoder::set_motion_search(self : H261Encoder, enabled : Bool) -> Unit {
  self.motion_search = enabled
}

///|
/// Enable H.261 loop filtering for predicted macroblocks.
pub fn H261Encoder::set_loop_filter(self : H261Encoder, enabled : Bool) -> Unit {
  self.loop_filter = enabled
}

///|
/// Set the maximum integer-pixel displacement searched in each direction.
pub fn H261Encoder::set_motion_range(self : H261Encoder, range : Int) -> Unit raise {
  if range < 1 || range > 15 {
    fail("H261Encoder: motion range must be in 1..=15")
  }
  self.motion_range = range
}

///|
fn h261e_find_motion(
  current : Bytes, reference : Array[Int], width : Int, height : Int,
  x0 : Int, y0 : Int, range : Int,
) -> (Int, Int) {
  let mut best = 2147483647
  let mut best_x = 0
  let mut best_y = 0
  let offsets = [0]
  for distance in 1..=range {
    offsets.push(-distance)
    offsets.push(distance)
  }
  for dy in offsets {
    for dx in offsets {
      if x0 + dx >= 0 && y0 + dy >= 0 &&
        x0 + dx + 16 <= width && y0 + dy + 16 <= height {
        let mut sad = if dx == 0 && dy == 0 { 0 } else { 64 }
        for y in 0..<16 {
          for x in 0..<16 {
            let delta = current[(y0 + y) * width + x0 + x].to_int() -
              reference[(y0 + dy + y) * width + x0 + dx + x]
            sad += if delta < 0 { -delta } else { delta }
          }
          if sad >= best {
            break
          }
        }
        if sad < best {
          best = sad
          best_x = dx
          best_y = dy
        }
      }
    }
  }
  (best_x, best_y)
}

///|
fn h261e_write_motion(w : H261eWriter, value : Int, previous : Int) -> Unit {
  let codes = [1, 1, 1, 1, 3, 5, 4, 3, 11, 10, 9, 17, 16, 15, 14, 13, 12]
  let lengths = [1, 2, 3, 4, 6, 7, 7, 7, 9, 9, 9, 10, 10, 10, 10, 10, 10]
  let mut diff = value - previous
  if diff > 15 { diff -= 32 }
  if diff <= -16 { diff += 32 }
  let magnitude = if diff < 0 { -diff } else { diff }
  w.write(codes[magnitude], lengths[magnitude])
  if magnitude != 0 {
    w.write(if diff < 0 { 1 } else { 0 }, 1)
  }
}

///|
fn h261e_round(v : Double) -> Int {
  if v >= 0.0 {
    (v + 0.5).to_int()
  } else {
    (v - 0.5).to_int()
  }
}

///|
fn h261e_i16(v : Int) -> Int32 {
  (v << 16) >> 16
}

///|
priv struct H261eWriter {
  out : Array[Byte]
  mut acc : UInt
  mut nbits : Int
}

///|
fn H261eWriter::new() -> H261eWriter {
  { out: [], acc: 0U, nbits: 0 }
}

///|
fn H261eWriter::write(self : H261eWriter, value : Int, n : Int) -> Unit {
  if n <= 0 {
    return
  }
  let mask : UInt = (1U << n) - 1U
  self.acc = (self.acc << n) | (value.reinterpret_as_uint() & mask)
  self.nbits += n
  while self.nbits >= 8 {
    let shift = self.nbits - 8
    self.out.push(((self.acc >> shift) & 0xFFU).reinterpret_as_int().to_byte())
    self.nbits -= 8
    if self.nbits == 0 {
      self.acc = 0U
    } else {
      self.acc = self.acc & ((1U << self.nbits) - 1U)
    }
  }
}

///|
fn H261eWriter::finish(self : H261eWriter) -> Bytes {
  if self.nbits != 0 {
    let pad = 8 - self.nbits
    self.out.push(((self.acc << pad) & 0xFFU).reinterpret_as_int().to_byte())
    self.acc = 0U
    self.nbits = 0
  }
  Bytes::from_array(self.out)
}

///|
/// Orthonormal 8x8 forward DCT (natural `[v*8 + u]` layout).
fn h261e_dct(block : Array[Int]) -> Array[Double] {
  let tmp : Array[Double] = Array::make(64, 0.0)
  let out : Array[Double] = Array::make(64, 0.0)
  let a0 = 0.35355339059327373
  let a1 = 0.5
  for y in 0..<8 {
    for u in 0..<8 {
      let mut s = 0.0
      for x in 0..<8 {
        s += block[y * 8 + x].to_double() * h261e_cos[u * 8 + x]
      }
      tmp[y * 8 + u] = s * (if u == 0 { a0 } else { a1 })
    }
  }
  for v in 0..<8 {
    let av = if v == 0 { a0 } else { a1 }
    for u in 0..<8 {
      let mut s = 0.0
      for y in 0..<8 {
        s += tmp[y * 8 + u] * h261e_cos[v * 8 + y]
      }
      out[v * 8 + u] = s * av
    }
  }
  out
}

///|
fn h261e_quantise_ac(av : Double, qscale : Int, qadd : Int) -> Int {
  let qadd_f = qadd.to_double()
  if av <= qadd_f {
    return 0
  }
  // Round((|F| - qadd) / (2*qscale)). The decoder reconstructs
  // level*(2*qscale) + qadd, so this is the nearest representable step.
  let level = ((av - qadd_f + qscale.to_double()) /
    (qscale * 2).to_double()).to_int()
  if level < 1 {
    0
  } else if level > 127 {
    127
  } else {
    level
  }
}

///|
/// Dequantised coefficient value matching the decoder for both intra AC and
/// inter coefficients (normal VLC and escape use the same reconstruction).
fn h261e_dequant(signed : Int, qscale : Int, qadd : Int) -> Int {
  if signed > 0 {
    signed * (qscale << 1) + qadd
  } else {
    signed * (qscale << 1) - qadd
  }
}

///|
fn h261e_idct_put_plane(
  plane : Array[Int],
  stride : Int,
  x0 : Int,
  y0 : Int,
  blk : Array[Int32],
) -> Unit {
  let tmp : Array[Int32] = Array::make(64, 0)
  @shared.ff_simple_idct_put_int16_8bit(tmp, 8, blk)
  for r in 0..<8 {
    for x in 0..<8 {
      plane[(y0 + r) * stride + x0 + x] = tmp[r * 8 + x].to_int()
    }
  }
}

///|
fn h261e_idct_add_plane(
  plane : Array[Int],
  stride : Int,
  x0 : Int,
  y0 : Int,
  blk : Array[Int32],
) -> Unit {
  let tmp : Array[Int32] = Array::make(64, 0)
  for r in 0..<8 {
    for x in 0..<8 {
      tmp[r * 8 + x] = h261e_i16(plane[(y0 + r) * stride + x0 + x])
    }
  }
  @shared.ff_simple_idct_add_int16_8bit(tmp, 8, blk)
  for r in 0..<8 {
    for x in 0..<8 {
      plane[(y0 + r) * stride + x0 + x] = tmp[r * 8 + x].to_int()
    }
  }
}

///|
fn h261e_write_tcoef(w : H261eWriter, signed : Int, run : Int) -> Unit {
  let alevel = if signed < 0 {
    -signed
  } else {
    signed
  }
  let mut found = false
  let mut code = 0
  let mut bits = 0
  for k in 1..<64 {
    if !found && h261e_tcoeff_run[k] == run &&
      h261e_tcoeff_level[k] == alevel {
      code = h261e_tcoeff_vlc[k * 2]
      bits = h261e_tcoeff_vlc[k * 2 + 1]
      found = true
    }
  }
  if found {
    let sign = if signed < 0 {
      1
    } else {
      0
    }
    w.write((code << 1) | sign, bits + 1)
  } else {
    // Escape: 000001 + 6-bit run + signed 8-bit level.
    w.write(1, 6)
    w.write(run, 6)
    w.write(signed & 0xFF, 8)
  }
}

///|
/// Encode one 8x8 intra block (8-bit DC, run-level AC VLCs and EOB) and
/// reconstruct it into the reference plane with the decoder IDCT.
fn h261e_intra_block(
  w : H261eWriter,
  plane : Bytes,
  stride : Int,
  x0 : Int,
  y0 : Int,
  qscale : Int,
  ref_plane : Array[Int],
) -> Unit {
  let block : Array[Int] = Array::make(64, 0)
  for y in 0..<8 {
    for x in 0..<8 {
      block[y * 8 + x] = plane[(y0 + y) * stride + x0 + x].to_int()
    }
  }
  let f = h261e_dct(block)
  let mut dc = h261e_round(f[0] / 8.0)
  if dc < 1 {
    dc = 1
  } else if dc > 254 {
    dc = 254
  }
  if dc == 128 {
    // The decoder maps 0xFF to 128; 0x80 is reserved as an invalid DC code.
    w.write(0xFF, 8)
  } else {
    w.write(dc, 8)
  }
  let qadd = (qscale - 1) | 1
  let coeffs : Array[Int32] = Array::make(64, 0)
  coeffs[0] = h261e_i16(dc * 8)
  let mut last_nonzero = 0
  for i in 1..<64 {
    let j = h261e_zigzag[i]
    let v = f[j]
    let av = if v < 0.0 {
      -v
    } else {
      v
    }
    let level = h261e_quantise_ac(av, qscale, qadd)
    if level != 0 {
      let signed = if v < 0.0 {
        -level
      } else {
        level
      }
      let run = i - last_nonzero - 1
      h261e_write_tcoef(w, signed, run)
      coeffs[j] = h261e_i16(h261e_dequant(signed, qscale, qadd))
      last_nonzero = i
    }
  }
  w.write(0x2, 2) // EOB
  h261e_idct_put_plane(ref_plane, stride, x0, y0, coeffs)
}

///|
fn h261e_intra_mb(
  w : H261eWriter,
  y : Bytes,
  u : Bytes,
  v : Bytes,
  width : Int,
  height : Int,
  mb_x : Int,
  mb_y : Int,
  qscale : Int,
  ref_y : Array[Int],
  ref_u : Array[Int],
  ref_v : Array[Int],
) -> Unit {
  let cw = width / 2
  // MBA increment of 1 is the 1-bit code `1`.
  w.write(1, 1)
  // MTYPE symbol 0 (intra, no quant change, no loop filter) is `0001`.
  w.write(0x1, 4)
  let ly = mb_y * 16
  let lx = mb_x * 16
  h261e_intra_block(w, y, width, lx, ly, qscale, ref_y)
  h261e_intra_block(w, y, width, lx + 8, ly, qscale, ref_y)
  h261e_intra_block(w, y, width, lx, ly + 8, qscale, ref_y)
  h261e_intra_block(w, y, width, lx + 8, ly + 8, qscale, ref_y)
  let cx = mb_x * 8
  let cy = mb_y * 8
  h261e_intra_block(w, u, cw, cx, cy, qscale, ref_u)
  h261e_intra_block(w, v, cw, cx, cy, qscale, ref_v)
  ignore(height)
}

///|
/// Quantised inter block: scan-order signed levels, dequantised natural-layout
/// coefficients for IDCT reconstruction, and whether any coefficient is coded.
priv struct H261eInterBlock {
  levels : Array[Int]
  blk : Array[Int32]
  coded : Bool
}

///|
fn h261e_quantise_inter_block(
  plane : Bytes,
  stride : Int,
  x0 : Int,
  y0 : Int,
  ref_plane : Array[Int],
  qscale : Int,
) -> H261eInterBlock {
  let residual : Array[Int] = Array::make(64, 0)
  for y in 0..<8 {
    for x in 0..<8 {
      let pos = (y0 + y) * stride + x0 + x
      residual[y * 8 + x] = plane[pos].to_int() - ref_plane[pos]
    }
  }
  let f = h261e_dct(residual)
  let qadd = (qscale - 1) | 1
  let levels : Array[Int] = Array::make(64, 0)
  let blk : Array[Int32] = Array::make(64, 0)
  let mut coded = false
  for i in 0..<64 {
    let j = h261e_zigzag[i]
    let v = f[j]
    let av = if v < 0.0 {
      -v
    } else {
      v
    }
    let mag = h261e_quantise_ac(av, qscale, qadd)
    if mag != 0 {
      let signed = if v < 0.0 {
        -mag
      } else {
        mag
      }
      levels[i] = signed
      blk[j] = h261e_i16(h261e_dequant(signed, qscale, qadd))
      coded = true
    }
  }
  { levels, blk, coded }
}

///|
/// Write a coded inter block. `levels[0]` equal to +1 or -1 uses the special
/// 2-bit first-coefficient code (`10` positive, `11` negative); otherwise
/// coefficients are run-level coded starting at scan index 0 with the decoder's
/// initial i = -1 position. EOB is always written for a coded block.
fn h261e_write_inter_block(
  w : H261eWriter,
  block : H261eInterBlock,
) -> Unit {
  let mut start = 0
  let mut last_nonzero = -1
  if block.levels[0] == 1 || block.levels[0] == -1 {
    if block.levels[0] > 0 {
      w.write(2, 2)
    } else {
      w.write(3, 2)
    }
    start = 1
    last_nonzero = 0
  }
  for i in start..<64 {
    let lv = block.levels[i]
    if lv != 0 {
      let run = i - last_nonzero - 1
      h261e_write_tcoef(w, lv, run)
      last_nonzero = i
    }
  }
  w.write(0x2, 2) // EOB
}

///|
fn h261e_loop_filter(plane : Array[Int], off : Int, stride : Int) -> Unit {
  let temp : Array[Int] = Array::make(64, 0)
  for x in 0..<8 {
    temp[x] = 4 * plane[off + x]
    temp[x + 56] = 4 * plane[off + 7 * stride + x]
  }
  for y in 1..<7 {
    for x in 0..<8 {
      let p = off + y * stride + x
      temp[y * 8 + x] = plane[p - stride] + 2 * plane[p] + plane[p + stride]
    }
  }
  for y in 0..<8 {
    plane[off + y * stride] = (temp[y * 8] + 2) >> 2
    plane[off + y * stride + 7] = (temp[y * 8 + 7] + 2) >> 2
    for x in 1..<7 {
      let p = y * 8 + x
      plane[off + y * stride + x] = (temp[p - 1] + 2 * temp[p] + temp[p + 1] + 8) >> 4
    }
  }
}

///|
fn h261e_inter_mb(
  w : H261eWriter,
  y : Bytes,
  u : Bytes,
  v : Bytes,
  width : Int,
  height : Int,
  mb_x : Int,
  mb_y : Int,
  qscale : Int,
  ref_y : Array[Int],
  ref_u : Array[Int],
  ref_v : Array[Int],
  old_y : Array[Int],
  old_u : Array[Int],
  old_v : Array[Int],
  pred_y : Array[Int],
  pred_u : Array[Int],
  pred_v : Array[Int],
  predictor : Array[Int],
  motion_search : Bool,
  motion_range : Int,
  row_start : Bool,
  skipped : Int,
  skip_unchanged : Bool,
  loop_filter : Bool,
) -> Bool {
  let cw = width / 2
  let lx = mb_x * 16
  let ly = mb_y * 16
  let cx = mb_x * 8
  let cy = mb_y * 8
  let (dx, dy) = if motion_search {
    h261e_find_motion(y, old_y, width, height, lx, ly, motion_range)
  } else {
    (0, 0)
  }
  let moving = dx != 0 || dy != 0
  if row_start || skipped != 0 {
    predictor[0] = 0
    predictor[1] = 0
  }
  if moving {
    let chroma_x = if dx < 0 { -((-dx) / 2) } else { dx / 2 }
    let chroma_y = if dy < 0 { -((-dy) / 2) } else { dy / 2 }
    for yy in 0..<16 {
      for xx in 0..<16 {
        let pos = (ly + yy) * width + lx + xx
        pred_y[pos] = old_y[(ly + dy + yy) * width + lx + dx + xx]
      }
    }
    for yy in 0..<8 {
      for xx in 0..<8 {
        let pos = (cy + yy) * cw + cx + xx
        let source = (cy + chroma_y + yy) * cw + cx + chroma_x + xx
        pred_u[pos] = old_u[source]
        pred_v[pos] = old_v[source]
      }
    }
  }
  if loop_filter {
    let yoff = ly * width + lx
    h261e_loop_filter(pred_y, yoff, width)
    h261e_loop_filter(pred_y, yoff + 8, width)
    h261e_loop_filter(pred_y, yoff + 8 * width, width)
    h261e_loop_filter(pred_y, yoff + 8 * width + 8, width)
    h261e_loop_filter(pred_u, cy * cw + cx, cw)
    h261e_loop_filter(pred_v, cy * cw + cx, cw)
  }
  let blocks : Array[H261eInterBlock] = [
    h261e_quantise_inter_block(y, width, lx, ly, pred_y, qscale),
    h261e_quantise_inter_block(y, width, lx + 8, ly, pred_y, qscale),
    h261e_quantise_inter_block(y, width, lx, ly + 8, pred_y, qscale),
    h261e_quantise_inter_block(y, width, lx + 8, ly + 8, pred_y, qscale),
    h261e_quantise_inter_block(u, cw, cx, cy, pred_u, qscale),
    h261e_quantise_inter_block(v, cw, cx, cy, pred_v, qscale),
  ]
  let mut cbp = 0
  for b in blocks {
    cbp = cbp << 1
    if b.coded {
      cbp = cbp | 1
    }
  }
  if cbp == 0 && skip_unchanged && !moving {
    let mut same = true
    if loop_filter {
      for yy in 0..<16 {
        for xx in 0..<16 {
          let pos = (ly + yy) * width + lx + xx
          if pred_y[pos] != old_y[pos] { same = false }
        }
      }
      for yy in 0..<8 {
        for xx in 0..<8 {
          let pos = (cy + yy) * cw + cx + xx
          if pred_u[pos] != old_u[pos] || pred_v[pos] != old_v[pos] { same = false }
        }
      }
    }
    if same {
      predictor[0] = 0
      predictor[1] = 0
      return false
    }
  }
  let mba_code = [
    1, 3, 2, 3, 2, 3, 2, 7, 6, 11, 10, 9, 8, 7, 6, 23, 22, 21,
    20, 19, 18, 35, 34, 33, 32, 31, 30, 29, 28, 27, 26, 25, 24,
  ]
  let mba_bits = [
    1, 3, 3, 4, 4, 5, 5, 7, 7, 8, 8, 8, 8, 8, 8, 10, 10, 10,
    10, 10, 10, 11, 11, 11, 11, 11, 11, 11, 11, 11, 11, 11, 11,
  ]
  w.write(mba_code[skipped], mba_bits[skipped])
  if moving || loop_filter {
    for yy in 0..<16 {
      for xx in 0..<16 {
        let pos = (ly + yy) * width + lx + xx
        ref_y[pos] = pred_y[pos]
      }
    }
    for yy in 0..<8 {
      for xx in 0..<8 {
        let pos = (cy + yy) * cw + cx + xx
        ref_u[pos] = pred_u[pos]
        ref_v[pos] = pred_v[pos]
      }
    }
  }
  if cbp == 0 {
    // Symbols 4 and 7 carry motion without CBP, with optional filtering.
    w.write(1, h261e_mtype_bits[if loop_filter { 7 } else { 4 }])
    h261e_write_motion(w, dx, predictor[0])
    h261e_write_motion(w, dy, predictor[1])
    predictor[0] = dx
    predictor[1] = dy
  } else {
    // Symbols 5 and 8 carry motion and CBP; symbol 2 uses zero motion.
    if moving || loop_filter {
      w.write(1, h261e_mtype_bits[if loop_filter { 8 } else { 5 }])
      h261e_write_motion(w, dx, predictor[0])
      h261e_write_motion(w, dy, predictor[1])
      predictor[0] = dx
      predictor[1] = dy
    } else {
      w.write(1, h261e_mtype_bits[2])
      predictor[0] = 0
      predictor[1] = 0
    }
    let idx = (cbp - 1) * 2
    w.write(h261e_cbp_tab[idx], h261e_cbp_tab[idx + 1])
    for b in blocks {
      if b.coded {
        h261e_write_inter_block(w, b)
      }
    }
    let planes : Array[Array[Int]] = [ref_y, ref_y, ref_y, ref_y, ref_u, ref_v]
    let xs : Array[Int] = [lx, lx + 8, lx, lx + 8, cx, cx]
    let ys : Array[Int] = [ly, ly, ly + 8, ly + 8, cy, cy]
    let strides : Array[Int] = [width, width, width, width, cw, cw]
    for i in 0..<6 {
      if blocks[i].coded {
        h261e_idct_add_plane(
          planes[i], strides[i], xs[i], ys[i], blocks[i].blk,
        )
      }
    }
  }
  true
}

///|
/// Encode one 8-bit yuv420p frame as an H.261 picture. `y` has
/// `width * height` bytes; `u` and `v` each have
/// `(width / 2) * (height / 2)` bytes. The picture is I when the GOP requires
/// an intra refresh (or `gop_size == 1`), otherwise a P picture
/// predicted from the reconstructed previous frame. The returned bytes are one
/// picture and can be concatenated with later `encode_frame` results into a
/// raw `.h261` elementary stream.
pub fn H261Encoder::encode_frame(
  self : H261Encoder,
  y : Bytes,
  u : Bytes,
  v : Bytes,
) -> Bytes raise {
  let cw = self.width / 2
  let ch = self.height / 2
  if y.length() != self.width * self.height ||
    u.length() != cw * ch ||
    v.length() != cw * ch {
    fail("H261Encoder: plane size does not match QCIF/CIF 8-bit yuv420p")
  }
  let intra = self.gop_size == 1 || self.frames_since_intra == 0
  let qscale = if self.rate_target_bits > 0 { self.rate_qscale } else { self.quantiser_scale }
  let search = (self.motion_search || self.loop_filter) && !intra
  let old_y = if search { self.ref_y.copy() } else { self.ref_y }
  let old_u = if search { self.ref_u.copy() } else { self.ref_u }
  let old_v = if search { self.ref_v.copy() } else { self.ref_v }
  let pred_y = if search { old_y.copy() } else { old_y }
  let pred_u = if search { old_u.copy() } else { old_u }
  let pred_v = if search { old_v.copy() } else { old_v }
  let w = H261eWriter::new()
  w.write(0x10, 20) // picture start code
  w.write(self.temporal_reference, 5)
  w.write(0, 1) // split screen indicator
  w.write(0, 1) // document camera indicator
  w.write(if intra { 1 } else { 0 }, 1) // freeze picture release: 1 = I
  w.write(self.format, 1) // 0 = QCIF, 1 = CIF
  w.write(0, 1) // still image mode
  w.write(0, 1) // reserved
  w.write(0, 1) // PEI = 0
  let gob_count = if self.format == 0 {
    3
  } else {
    12
  }
  for g in 0..<gob_count {
    let gob_number = if self.format == 0 {
      g * 2 + 1
    } else {
      g + 1
    }
    w.write(1, 16) // GOB start code
    w.write(gob_number, 4)
    w.write(qscale, 5)
    w.write(0, 1) // no GEI
    let mut skipped = 0
    let predictor = [0, 0]
    for m in 0..<33 {
      let local_row = m / 11
      let local_col = m % 11
      let mb_x = ((gob_number - 1) % 2) * 11 + local_col
      let mb_y = ((gob_number - 1) / 2) * 3 + local_row
      if intra {
        h261e_intra_mb(
          w, y, u, v, self.width, self.height, mb_x, mb_y, qscale,
          self.ref_y, self.ref_u, self.ref_v,
        )
      } else {
        if h261e_inter_mb(
          w, y, u, v, self.width, self.height, mb_x, mb_y, qscale,
          self.ref_y, self.ref_u, self.ref_v,
          old_y, old_u, old_v, pred_y, pred_u, pred_v,
          predictor, self.motion_search, self.motion_range, local_col == 0,
          skipped, self.skip_unchanged, self.loop_filter,
        ) {
          skipped = 0
        } else {
          skipped += 1
        }
      }
    }
  }
  if intra {
    self.frames_since_intra = if self.gop_size == 1 { 0 } else { 1 }
  } else {
    self.frames_since_intra += 1
    if self.frames_since_intra >= self.gop_size {
      self.frames_since_intra = 0
    }
  }
  if self.frame_rate == 0 {
    self.temporal_reference = (self.temporal_reference + 1) & 0x1F
  } else {
    let denominator = self.frame_rate.to_int64() * 1001L
    let elapsed = self.temporal_remainder + 30000L * self.frame_rate_den.to_int64()
    self.temporal_reference = (self.temporal_reference + (elapsed / denominator).to_int()) & 0x1F
    self.temporal_remainder = elapsed % denominator
  }
  let packet = w.finish()
  if self.rate_target_bits > 0 {
    let target = self.rate_target_bits.to_int64()
    let actual = packet.length().to_int64() * 8L
    let limit = target * 8L
    let balance = self.rate_balance + actual - target
    self.rate_balance = if balance > limit { limit } else if balance < -limit { -limit } else { balance }
    let pressure = actual + self.rate_balance / 4L
    if pressure > target * 3L / 2L {
      self.rate_qscale = if qscale + 2 > 31 { 31 } else { qscale + 2 }
    } else if pressure > target * 11L / 10L {
      self.rate_qscale = if qscale < 31 { qscale + 1 } else { 31 }
    } else if pressure < target * 3L / 4L {
      self.rate_qscale = if qscale > 1 { qscale - 1 } else { 1 }
    }
  }
  packet
}
