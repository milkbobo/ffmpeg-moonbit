///|
/// MoonBit H.261 intra-frame encoder.
///
/// The bitstream syntax follows FFmpeg libavcodec/h261enc.c and
/// libavcodec/h261data.c (LGPL-2.1-or-later,
/// Copyright (c) 2002-2004 Michael Niedermayer and
/// Copyright (c) 2004 Maarten Daniels). See LICENSE.md.
///
/// Scope: QCIF (176x144) and CIF (352x288), 8-bit yuv420p, I pictures only.
/// Each picture has one header and 3 (QCIF) or 12 (CIF) GOBs of 33 intra
/// macroblocks, with 8-bit intra DC and run-level AC coefficients. P pictures,
/// motion compensation, loop filter signalling and inter coding are not
/// implemented.

///|
/// H.261 intra-frame encoder session. One encoder can emit a sequence of
/// pictures; `temporal_reference` advances modulo 32 after each frame.
pub struct H261Encoder {
  width : Int
  height : Int
  format : Int // 0 = QCIF, 1 = CIF
  mut quantiser_scale : Int
  mut temporal_reference : Int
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
  {
    width,
    height,
    format,
    quantiser_scale: 4,
    temporal_reference: 0,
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
/// Encode one 8x8 intra block: 8-bit DC, run-level AC VLCs and EOB.
fn h261e_encode_block(
  w : H261eWriter,
  plane : Bytes,
  stride : Int,
  x0 : Int,
  y0 : Int,
  qscale : Int,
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
      let alevel = if signed < 0 {
        -signed
      } else {
        signed
      }
      let run = i - last_nonzero - 1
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
      last_nonzero = i
    }
  }
  w.write(0x2, 2) // EOB
}

///|
fn h261e_encode_mb(
  w : H261eWriter,
  y : Bytes,
  u : Bytes,
  v : Bytes,
  width : Int,
  height : Int,
  mb_x : Int,
  mb_y : Int,
  qscale : Int,
) -> Unit {
  let cw = width / 2
  // MBA increment of 1 is the 1-bit code `1`.
  w.write(1, 1)
  // MTYPE symbol 0 (intra, no quant change, no loop filter) is `0001`.
  w.write(0x1, 4)
  let ly = mb_y * 16
  let lx = mb_x * 16
  h261e_encode_block(w, y, width, lx, ly, qscale)
  h261e_encode_block(w, y, width, lx + 8, ly, qscale)
  h261e_encode_block(w, y, width, lx, ly + 8, qscale)
  h261e_encode_block(w, y, width, lx + 8, ly + 8, qscale)
  let cx = mb_x * 8
  let cy = mb_y * 8
  h261e_encode_block(w, u, cw, cx, cy, qscale)
  h261e_encode_block(w, v, cw, cx, cy, qscale)
  ignore(height)
}

///|
/// Encode one 8-bit yuv420p frame as an H.261 I picture. `y` has
/// `width * height` bytes; `u` and `v` each have
/// `(width / 2) * (height / 2)` bytes. The returned bytes are one picture and
/// can be concatenated with later `encode_frame` results into a raw `.h261`
/// elementary stream.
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
  let qscale = self.quantiser_scale
  let w = H261eWriter::new()
  w.write(0x10, 20) // picture start code
  w.write(self.temporal_reference, 5)
  w.write(0, 1) // split screen indicator
  w.write(0, 1) // document camera indicator
  w.write(1, 1) // freeze picture release (I picture)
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
    for m in 0..<33 {
      let local_row = m / 11
      let local_col = m % 11
      let mb_x = ((gob_number - 1) % 2) * 11 + local_col
      let mb_y = ((gob_number - 1) / 2) * 3 + local_row
      h261e_encode_mb(
        w, y, u, v, self.width, self.height, mb_x, mb_y, qscale,
      )
    }
  }
  self.temporal_reference = (self.temporal_reference + 1) & 0x1F
  w.finish()
}