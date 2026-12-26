///|
/// MPEG-4 Part 2 Studio profile decoding (`studio_profile`, `vo_type` 14/15),
/// ported from FFmpeg 9.0.3 `libavcodec/mpeg4videodec.c`
/// (`decode_studio_block`, `mpeg4_decode_dpcm_macroblock`,
/// `ff_mpeg4_decode_studio_slice_header`, `ff_mpeg4_decode_studio`,
/// `decode_studio_vol_header`, `decode_studio_vop_header`,
/// `decode_studiovisualobject`, `read_quant_matrix_ext`) and
/// `libavcodec/simple_idct_template.c` (`ff_simple_idct_put_int32_10bit`).
/// Copyright (c) 2000,2001 Fabrice Bellard
/// Copyright (c) 2002-2010 Michael Niedermayer <michaelni@gmx.at>
/// Copyright (c) 2001 Michael Niedermayer <michaelni@gmx.at>
///
/// Original FFmpeg code is LGPL-2.1-or-later. Ported on 2026-12-24.

///|
/// Advance to the next byte-aligned `00 00 01` start code prefix.
fn m4_next_start_code_studio(gb : M4Bits) -> Unit {
  let r = gb.pos & 7
  if r != 0 {
    gb.skip(8 - r)
  }
  while gb.left() >= 24 && gb.peek(24) != 1 {
    gb.skip(8)
  }
}

///|
/// `read_quant_matrix_ext` (`mpeg4videodec.c:2489`).
fn Mpeg4Decoder::read_studio_quant_matrix_ext(
  self : Mpeg4Decoder,
) -> Bool {
  let gb = self.gb
  let flags = gb.bits(4)
  if (flags & 8) != 0 {
    if gb.left() < 512 {
      return false
    }
    for i in 0..<64 {
      let v = gb.bits(8)
      let j = m4_zigzag[i]
      self.intra_matrix[j] = v
      self.studio_chroma_intra_matrix[j] = v
    }
  }
  if (flags & 4) != 0 {
    if gb.left() < 512 {
      return false
    }
    gb.skip(512)
  }
  if (flags & 2) != 0 {
    if gb.left() < 512 {
      return false
    }
    for i in 0..<64 {
      let v = gb.bits(8)
      self.studio_chroma_intra_matrix[m4_zigzag[i]] = v
    }
  }
  if (flags & 1) != 0 {
    if gb.left() < 512 {
      return false
    }
    gb.skip(512)
  }
  m4_next_start_code_studio(gb)
  true
}

///|
/// `extension_and_user_data` for studio profile (`mpeg4videodec.c:2538`).
fn Mpeg4Decoder::extension_and_user_data_studio(
  self : Mpeg4Decoder,
  id : Int,
) -> Unit {
  let gb = self.gb
  if gb.left() < 32 {
    return
  }
  let sc = gb.peek(32)
  if sc == 0x1B2 || sc == 0x1B8 {
    if (id == 2 || id == 4) && sc == 0x1B8 {
      gb.skip(32)
      let ext = gb.bits(4)
      if ext == 3 {
        ignore(self.read_studio_quant_matrix_ext())
      }
    }
  }
}

///|
fn Mpeg4Decoder::reset_studio_dc_predictors(self : Mpeg4Decoder) -> Unit {
  let v = 1 << (10 + self.dct_precision + self.intra_dc_precision - 1)
  self.last_dc[0] = v
  self.last_dc[1] = v
  self.last_dc[2] = v
}

///|
/// `decode_studiovisualobject` (`mpeg4videodec.c:3413`).
fn Mpeg4Decoder::decode_studiovisualobject(self : Mpeg4Decoder) -> Bool {
  let gb = self.gb
  gb.skip(4)
  let vot = gb.bits(4)
  if vot != 1 {
    return false
  }
  m4_next_start_code_studio(gb)
  self.extension_and_user_data_studio(1)
  gb.left() >= 0
}

///|
/// `decode_studio_vol_header` (`mpeg4videodec.c:2555`), called from
/// `decode_vol_header` after `random_access` (1 bit) and `vo_type` (8 bits).
fn Mpeg4Decoder::decode_studio_vol_header(self : Mpeg4Decoder) -> Bool {
  let gb = self.gb
  self.studio_profile = true
  gb.skip(4)
  self.shape = gb.bits(2)
  gb.skip(4)
  gb.skip(1)
  if self.shape != 0 {
    return false
  }
  let rgb = gb.bit() != 0
  let cf = gb.bits(2)
  if cf == 0 || cf == 1 || (rgb && cf == 2) {
    return false
  }
  let bits_per_raw_sample = gb.bits(4)
  if bits_per_raw_sample != 10 {
    return false
  }
  self.rgb = rgb
  self.chroma_format = cf
  self.chroma_x_shift = if cf == 2 {
    1
  } else {
    0
  }
  self.chroma_y_shift = 0
  self.studio_pix_fmt = if rgb {
    "gbrp10le"
  } else if cf == 2 {
    "yuv422p10le"
  } else {
    "yuv444p10le"
  }
  gb.skip(1)
  let width = gb.bits(14)
  gb.skip(1)
  let height = gb.bits(14)
  gb.skip(1)
  if width != 0 && height != 0 {
    if self.width != 0 && (self.width != width || self.height != height) {
      self.last_pic = None
      self.next_pic = None
    }
    self.width = width
    self.height = height
    self.mb_width = (width + 15) / 16
    self.mb_height = (height + 15) / 16
  }
  let aspect = gb.bits(4)
  if aspect == 15 {
    gb.skip(16)
  }
  gb.skip(4)
  gb.skip(15)
  gb.skip(1)
  gb.skip(15)
  gb.skip(1)
  gb.skip(15)
  gb.skip(1)
  gb.skip(3)
  gb.skip(11)
  gb.skip(1)
  gb.skip(15)
  gb.skip(1)
  self.low_delay = gb.bit() != 0
  self.mpeg_quant = gb.bit() != 0
  self.quant_precision = 5
  self.progressive_sequence = true
  self.load_default_matrices()
  m4_next_start_code_studio(gb)
  self.extension_and_user_data_studio(2)
  self.vol_valid = gb.left() >= 0
  self.vol_valid
}

///|
/// `decode_smpte_tc` (`mpeg4videodec.c:3348`): 72 bits total.
fn m4_skip_smpte_tc(gb : M4Bits) -> Unit {
  for _ in 0..<4 {
    gb.skip(16)
    gb.skip(1)
  }
  gb.skip(4)
}

///|
/// `decode_studio_vop_header` (`mpeg4videodec.c:3367`).
fn Mpeg4Decoder::decode_studio_vop_header(self : Mpeg4Decoder) -> Int {
  let gb = self.gb
  if !self.vol_valid || gb.left() <= 32 {
    return -1
  }
  m4_skip_smpte_tc(gb)
  gb.skip(10)
  gb.skip(2)
  self.pict_type = gb.bits(2) + 1
  let vop_coded = gb.bit()
  if vop_coded != 0 {
    gb.skip(3)
  }
  self.skipped_last_frame = vop_coded == 0
  if self.pict_type == 1 && gb.bit() != 0 {
    self.reset_studio_dc_predictors()
  }
  self.studio_alternate_scan = gb.bit() != 0
  ignore(gb.bit())
  self.dct_precision = gb.bits(2)
  self.intra_dc_precision = gb.bits(2)
  self.q_scale_type = gb.bit() != 0
  self.load_default_matrices()
  let period = if self.fixed_vop_time_increment > 0 {
    self.fixed_vop_time_increment.to_int64()
  } else {
    1L
  }
  self.time = self.picture_number.to_int64() * period
  self.picture_number += 1
  m4_next_start_code_studio(gb)
  self.extension_and_user_data_studio(4)
  1
}

///|
/// `mpeg_get_qscale` (`mpeg4videodec.c:334` MPEG2-style quantiser scale).
fn Mpeg4Decoder::mpeg_get_qscale(self : Mpeg4Decoder) -> Int {
  let qs = self.gb.bits(5)
  if self.q_scale_type {
    m4_mpeg2_non_linear_qscale[qs]
  } else {
    qs << 1
  }
}

///|
/// `ff_mpeg4_decode_studio_slice_header` (`mpeg4videodec.c:808`).
fn Mpeg4Decoder::decode_studio_slice_header(self : Mpeg4Decoder) -> Bool {
  let gb = self.gb
  if !(gb.left() >= 32 && gb.peek(32) == 0x1B7) {
    return false
  }
  gb.skip(32)
  let n_mb = self.mb_width * self.mb_height
  if n_mb <= 0 {
    return false
  }
  let mut vlc_len = 0
  let mut v = n_mb
  while v > 0 {
    vlc_len += 1
    v = v >> 1
  }
  let mb_num = gb.bits(vlc_len)
  if mb_num >= n_mb || gb.left() < 0 {
    return false
  }
  self.mb_x = mb_num % self.mb_width
  self.mb_y = mb_num / self.mb_width
  if self.shape != 2 {
    self.qscale = self.mpeg_get_qscale()
  }
  if gb.bit() != 0 {
    gb.skip(8)
    while gb.bit() != 0 {
      if gb.left() < 0 {
        return false
      }
      gb.skip(8)
    }
  }
  self.reset_studio_dc_predictors()
  gb.left() >= 0
}

///|
/// `decode_studio_block` (`mpeg4videodec.c:2156`).
fn Mpeg4Decoder::decode_studio_block(
  self : Mpeg4Decoder,
  blk : Array[Int],
  n : Int,
) -> Bool {
  let gb = self.gb
  for i in 0..<64 {
    blk[i] = 0
  }
  let min_val = -65536
  let max_val = 65535
  let shift = 3 - self.dct_precision
  let mut mismatch = 1
  let mut qmat = self.intra_matrix
  let dc_vlc = if n < 4 {
    self.studio_dc_luma
  } else {
    qmat = self.studio_chroma_intra_matrix
    if self.rgb {
      self.studio_dc_luma
    } else {
      self.studio_dc_chroma
    }
  }
  let cc = if n < 4 {
    0
  } else {
    (n & 1) + 1
  }
  let dct_dc_size = dc_vlc.decode(gb)
  if dct_dc_size < 0 || gb.left() < 0 {
    return false
  }
  let mut dct_diff = 0
  if dct_dc_size > 0 {
    dct_diff = m4_get_xbits(gb, dct_dc_size)
    if dct_dc_size > 8 {
      if gb.bit() != 1 {
        return false
      }
    }
  }
  self.last_dc[cc] += dct_diff
  let dc_val = if self.mpeg_quant {
    self.last_dc[cc] * (8 >> self.intra_dc_precision)
  } else {
    self.last_dc[cc] * (8 >> self.intra_dc_precision) * (8 >> self.dct_precision)
  }
  blk[0] = m4_clamp_int(dc_val, min_val, max_val)
  mismatch = mismatch ^ blk[0]
  let scan = if self.studio_alternate_scan {
    m4_alternate_vertical_scan
  } else {
    m4_zigzag
  }
  let mut idx = 1
  let mut vlc_idx = 0
  while true {
    if gb.left() <= 0 {
      return false
    }
    let group = self.studio_ac[vlc_idx].decode(gb)
    if group < 0 || group >= m4_studio_ac_state.length() {
      return false
    }
    let acl = m4_studio_ac_state[group][0]
    vlc_idx = m4_studio_ac_state[group][1]
    if group == 0 {
      break
    } else if group < 7 {
      let run = (1 << acl) + (if acl != 0 { gb.bits(acl) } else { 0 })
      idx += run
      continue
    }
    let j = if group < 13 {
      let code = gb.bits(acl)
      let sign = code & 1
      let c2 = code >> 1
      let run = (1 << (acl - 1)) + c2
      idx += run
      if idx > 63 || gb.left() < 0 {
        return false
      }
      let pos = scan[idx]
      idx += 1
      blk[pos] = if sign != 0 {
        1
      } else {
        -1
      }
      pos
    } else if group < 21 {
      if idx > 63 || gb.left() < 0 {
        return false
      }
      let pos = scan[idx]
      idx += 1
      blk[pos] = m4_get_xbits(gb, acl)
      pos
    } else {
      if idx > 63 || gb.left() < 0 {
        return false
      }
      let pos = scan[idx]
      idx += 1
      let len = 10 + self.dct_precision + 4
      let flc = gb.bits(len)
      blk[pos] = if (flc >> (len - 1)) != 0 {
        let mask = (1 << len) - 1
        -((flc ^ mask) + 1)
      } else {
        flc
      }
      pos
    }
    let qv = (blk[j].to_int64() * qmat[j].to_int64() * self.qscale.to_int64() *
      (1L << shift)) / 16L
    let qi = if qv > 65535L {
      65535
    } else if qv < -65536L {
      -65536
    } else {
      qv.to_int()
    }
    blk[j] = qi
    mismatch = mismatch ^ qi
  }
  blk[63] = blk[63] ^ (mismatch & 1)
  true
}

///|
/// `get_bitsz` helper.
fn m4_get_bitsz(gb : M4Bits, n : Int) -> Int {
  if n == 0 {
    0
  } else {
    gb.bits(n)
  }
}

///|
/// `mpeg4_decode_dpcm_macroblock` (`mpeg4videodec.c:2285`).
fn Mpeg4Decoder::decode_dpcm_macroblock(
  self : Mpeg4Decoder,
  mb : Array[Int],
  n : Int,
) -> Bool {
  let gb = self.gb
  let vsub = if n != 0 {
    self.chroma_y_shift
  } else {
    0
  }
  let hsub = if n != 0 {
    self.chroma_x_shift
  } else {
    0
  }
  let height = 16 >> vsub
  let w = 16 >> hsub
  let block_mean = gb.bits(10)
  if block_mean == 0 {
    return false
  }
  self.last_dc[n] = block_mean * (1 << (self.dct_precision + self.intra_dc_precision))
  let mut rice_parameter = gb.bits(4)
  if rice_parameter == 0 {
    return false
  }
  if rice_parameter == 15 {
    rice_parameter = 0
  }
  if rice_parameter > 11 {
    return false
  }
  let mut idx = 0
  for i in 0..<height {
    let mut output = 512
    let mut top = 512
    for j in 0..<w {
      let left = output
      let topleft = top
      let mut rice_prefix = 0
      while rice_prefix < 12 {
        if gb.left() <= 0 {
          return false
        }
        let b = gb.bit()
        if b == 1 {
          break
        }
        rice_prefix += 1
      }
      let mut residual : Int = if rice_prefix == 11 {
        gb.bits(10)
      } else {
        if rice_prefix == 12 {
          return false
        }
        (rice_prefix << rice_parameter) + m4_get_bitsz(gb, rice_parameter)
      }
      residual = if (residual & 1) != 0 {
        (-residual) >> 1
      } else {
        residual >> 1
      }
      if i != 0 {
        top = mb[idx - w]
      }
      let mut p = left + top - topleft
      p = p.max(left.min(top)).min(left.max(top))
      let mut p2 = (left.min(top).min(topleft) + left.max(top).max(topleft)) >> 1
      if p2 == p {
        p2 = block_mean
      }
      if p2 > p {
        residual = -residual
      }
      output = (residual + p) & 1023
      mb[idx] = output
      idx += 1
    }
  }
  true
}

///|
/// `decode_studio_mb` (`mpeg4videodec.c:2360`).
/// Returns 0 (continue slice), 1 (end of slice), or -1 (decode error).
fn Mpeg4Decoder::decode_studio_mb(self : Mpeg4Decoder) -> Int {
  let gb = self.gb
  self.dpcm_direction = 0
  self.mb_intra = true
  if gb.bit() != 0 {
    if gb.bit() == 0 {
      gb.skip(1)
      self.qscale = self.mpeg_get_qscale()
    }
    for i in 0..<m4_studio_block_count[self.chroma_format] {
      self.block32[i] = Array::make(64, 0)
      if !self.decode_studio_block(self.block32[i], i) {
        return -1
      }
    }
  } else {
    ignore(gb.bit())
    self.dpcm_direction = if gb.bit() != 0 {
      -1
    } else {
      1
    }
    for n in 0..<3 {
      self.dpcm_mb[n] = Array::make(256, 0)
      if !self.decode_dpcm_macroblock(self.dpcm_mb[n], n) {
        return -1
      }
    }
  }
  if gb.left() < 0 {
    return -1
  }
  if gb.left() >= 24 && gb.peek(23) == 0 {
    m4_next_start_code_studio(gb)
    return 1
  }
  if gb.left() == 0 {
    return 1
  }
  if gb.left() < 8 && gb.peek(gb.left()) == 0 {
    return 1
  }
  0
}

///|
/// 10-bit IDCT (`ff_simple_idct_put_int32_10bit`,
/// `libavcodec/simple_idct_template.c` with `IN_IDCT_DEPTH == 32`).
fn m4_studio_idct_put(
  dest : Array[Int32],
  dst_off : Int,
  stride : Int,
  block : Array[Int],
) -> Unit {
  let col = Array::make(64, 0)
  for r in 0..<8 {
    let o = r * 8
    let r0 = block[o]
    let r1 = block[o + 1]
    let r2 = block[o + 2]
    let r3 = block[o + 3]
    let mut a0 = 16384 * r0 + 4096
    let mut a1 = a0
    let mut a2 = a0
    let mut a3 = a0
    a0 += 21407 * r2
    a1 += 8867 * r2
    a2 -= 8867 * r2
    a3 -= 21407 * r2
    let mut b0 = 22725 * r1 + 19265 * r3
    let mut b1 = 19265 * r1 - 4520 * r3
    let mut b2 = 12873 * r1 - 22725 * r3
    let mut b3 = 4520 * r1 - 12873 * r3
    if (block[o + 4] | block[o + 5] | block[o + 6] | block[o + 7]) != 0 {
      let r4 = block[o + 4]
      let r5 = block[o + 5]
      let r6 = block[o + 6]
      let r7 = block[o + 7]
      a0 += 16384 * r4 + 8867 * r6
      a1 += -16384 * r4 - 21407 * r6
      a2 += -16384 * r4 + 21407 * r6
      a3 += 16384 * r4 - 8867 * r6
      b0 += 12873 * r5 + 4520 * r7
      b1 += -22725 * r5 - 12873 * r7
      b2 += 4520 * r5 + 19265 * r7
      b3 += 19265 * r5 - 22725 * r7
    }
    col[o] = (a0 + b0) >> 13
    col[o + 1] = (a1 + b1) >> 13
    col[o + 2] = (a2 + b2) >> 13
    col[o + 3] = (a3 + b3) >> 13
    col[o + 4] = (a3 - b3) >> 13
    col[o + 5] = (a2 - b2) >> 13
    col[o + 6] = (a1 - b1) >> 13
    col[o + 7] = (a0 - b0) >> 13
  }
  for c in 0..<8 {
    let c0 = col[c]
    let c1 = col[8 + c]
    let c2 = col[16 + c]
    let c3 = col[24 + c]
    let c4 = col[32 + c]
    let c5 = col[40 + c]
    let c6 = col[48 + c]
    let c7 = col[56 + c]
    let mut a0 = 16384 * (c0 + 64)
    let mut a1 = a0
    let mut a2 = a0
    let mut a3 = a0
    a0 += 21407 * c2
    a1 += 8867 * c2
    a2 -= 8867 * c2
    a3 -= 21407 * c2
    let mut b0 = 22725 * c1 + 19265 * c3
    let mut b1 = 19265 * c1 - 4520 * c3
    let mut b2 = 12873 * c1 - 22725 * c3
    let mut b3 = 4520 * c1 - 12873 * c3
    if c4 != 0 {
      a0 += 16384 * c4
      a1 -= 16384 * c4
      a2 -= 16384 * c4
      a3 += 16384 * c4
    }
    if c5 != 0 {
      b0 += 12873 * c5
      b1 -= 22725 * c5
      b2 += 4520 * c5
      b3 += 19265 * c5
    }
    if c6 != 0 {
      a0 += 8867 * c6
      a1 -= 21407 * c6
      a2 += 21407 * c6
      a3 -= 8867 * c6
    }
    if c7 != 0 {
      b0 += 4520 * c7
      b1 -= 12873 * c7
      b2 += 19265 * c7
      b3 -= 22725 * c7
    }
    let vals = [
      (a0 + b0) >> 21,
      (a1 + b1) >> 21,
      (a2 + b2) >> 21,
      (a3 + b3) >> 21,
      (a3 - b3) >> 21,
      (a2 - b2) >> 21,
      (a1 - b1) >> 21,
      (a0 - b0) >> 21,
    ]
    for r in 0..<8 {
      dest[dst_off + r * stride + c] = m4_clamp_int(vals[r], 0, 1023)
    }
  }
}

///|
/// `ff_mpeg4_decode_studio` (`mpeg4videodec.c:260`): write one decoded
/// studio macroblock into `pic`.
fn Mpeg4Decoder::reconstruct_studio_mb(
  self : Mpeg4Decoder,
  pic : M4Pic,
) -> Unit {
  let ys = pic.y_stride
  let cs = pic.c_stride
  let yoff = self.mb_y * 16 * ys + self.mb_x * 16
  let ch = 16 >> self.chroma_y_shift
  let cw = 16 >> self.chroma_x_shift
  let coff = self.mb_y * ch * cs + self.mb_x * cw
  if self.dpcm_direction == 0 {
    let b = self.block32
    m4_studio_idct_put(pic.y, yoff, ys, b[0])
    m4_studio_idct_put(pic.y, yoff + 8, ys, b[1])
    m4_studio_idct_put(pic.y, yoff + 8 * ys, ys, b[2])
    m4_studio_idct_put(pic.y, yoff + 8 * ys + 8, ys, b[3])
    m4_studio_idct_put(pic.u, coff, cs, b[4])
    m4_studio_idct_put(pic.v, coff, cs, b[5])
    m4_studio_idct_put(pic.u, coff + 8 * cs, cs, b[6])
    m4_studio_idct_put(pic.v, coff + 8 * cs, cs, b[7])
    if self.chroma_x_shift == 0 {
      m4_studio_idct_put(pic.u, coff + 8, cs, b[8])
      m4_studio_idct_put(pic.v, coff + 8, cs, b[9])
      m4_studio_idct_put(pic.u, coff + 8 * cs + 8, cs, b[10])
      m4_studio_idct_put(pic.v, coff + 8 * cs + 8, cs, b[11])
    }
  } else if self.dpcm_direction == 1 {
    for i in 0..<3 {
      let src = self.dpcm_mb[i]
      let ls = if i == 0 {
        ys
      } else {
        cs
      }
      let base = if i == 0 {
        yoff
      } else {
        coff
      }
      let dest = if i == 0 {
        pic.y
      } else if i == 1 {
        pic.u
      } else {
        pic.v
      }
      let hh = if i == 0 {
        16
      } else {
        ch
      }
      let ww = if i == 0 {
        16
      } else {
        cw
      }
      for h in 0..<hh {
        for w in 0..<ww {
          dest[base + h * ls + w] = src[h * ww + w]
        }
      }
    }
  } else {
    for i in 0..<3 {
      let src = self.dpcm_mb[i]
      let ls = if i == 0 {
        ys
      } else {
        cs
      }
      let base = if i == 0 {
        yoff
      } else {
        coff
      }
      let dest = if i == 0 {
        pic.y
      } else if i == 1 {
        pic.u
      } else {
        pic.v
      }
      let hh = if i == 0 {
        16
      } else {
        ch
      }
      let ww = if i == 0 {
        16
      } else {
        cw
      }
      for r in 0..<hh {
        let rr = hh - 1 - r
        for w in 0..<ww {
          dest[base + rr * ls + (ww - 1 - w)] = src[r * ww + w]
        }
      }
    }
  }
}

///|
/// Decode one slice starting at the current slice start code.
/// Mirrors `decode_slice` in `libavcodec/h263dec.c`.
fn Mpeg4Decoder::decode_studio_one_slice(
  self : Mpeg4Decoder,
  pic : M4Pic,
) -> Bool {
  if !self.decode_studio_slice_header() {
    self.mb_y = self.mb_height
    return false
  }
  let mut mb_y = self.mb_y
  while mb_y < self.mb_height {
    self.mb_y = mb_y
    let mut mb_x = self.mb_x
    self.mb_x = mb_x
    while mb_x < self.mb_width {
      self.mb_x = mb_x
      self.mb_y = mb_y
      let r = self.decode_studio_mb()
      if r < 0 {
        return false
      }
      self.reconstruct_studio_mb(pic)
      if r == 1 {
        mb_x += 1
        if mb_x >= self.mb_width {
          mb_x = 0
          mb_y += 1
        }
        self.mb_x = mb_x
        self.mb_y = mb_y
        return true
      }
      mb_x += 1
    }
    mb_x = 0
    self.mb_x = 0
    mb_y += 1
    self.mb_y = mb_y
  }
  true
}

///|
/// Decode a full studio VOP (`decode_studio_vop`, called from `decode_vop`).
fn Mpeg4Decoder::decode_studio_vop(self : Mpeg4Decoder) -> Array[Mpeg4Frame] {
  let out : Array[Mpeg4Frame] = []
  let status = self.decode_studio_vop_header()
  if status < 0 {
    self.errors += 1
    return out
  }
  if self.skipped_last_frame && self.low_delay {
    return out
  }
  if self.last_pic is Some(p) &&
    (p.width != self.width || p.height != self.height || p.pix_fmt != self.studio_pix_fmt) {
    self.last_pic = None
  }
  if self.next_pic is Some(p) &&
    (p.width != self.width || p.height != self.height || p.pix_fmt != self.studio_pix_fmt) {
    self.next_pic = None
  }
  let old_last = self.last_pic
  let old_next = self.next_pic
  let pic = M4Pic::new_studio(
    self.width,
    self.height,
    self.pict_type,
    self.chroma_x_shift,
    self.chroma_y_shift,
    self.studio_pix_fmt,
  )
  if self.pict_type != 3 {
    self.last_pic = self.next_pic
    self.next_pic = Some(pic)
  }
  self.mb_x = 0
  self.mb_y = 0
  let mut slice_ok = self.decode_studio_one_slice(pic)
  let max_iters = self.mb_width * self.mb_height + 4
  let mut iters = 0
  while self.mb_y < self.mb_height && iters < max_iters {
    iters += 1
    let gb = self.gb
    // Studio `ff_h263_resync` (`ituh263dec.c:220`).
    let r = gb.pos & 7
    if r != 0 {
      gb.skip(8 - r)
    }
    while gb.left() >= 32 && gb.peek(32) != 0x1B7 {
      gb.skip(8)
    }
    if !(gb.left() >= 32 && gb.peek(32) == 0x1B7) {
      break
    }
    let prev_x = self.mb_x
    let prev_y = self.mb_y
    let prev_pos = gb.pos
    let ok = self.decode_studio_one_slice(pic)
    if ok {
      slice_ok = true
    }
    if !ok {
      break
    }
    if gb.pos == prev_pos && self.mb_x == prev_x && self.mb_y == prev_y {
      break
    }
  }
  let complete = slice_ok && self.mb_y >= self.mb_height
  if !complete {
    self.last_pic = old_last
    self.next_pic = old_next
    self.errors += 1
    return out
  }
  if self.pict_type == 3 || self.low_delay {
    out.push(pic.to_frame())
  } else if self.last_pic is Some(last) {
    out.push(last.to_frame())
  }
  out
}
