///|
/// Global motion compensation (GMC) and sprite trajectory decoding for the
/// MPEG-4 Part 2 Visual decoder, ported from FFmpeg 9.0.3
/// `libavcodec/mpeg4videodec.c` (`gmc1_motion`, `gmc_motion`, `get_amv`,
/// `mpeg4_decode_sprite_trajectory`) and `libavcodec/mpeg4videodsp.c`
/// (`ff_gmc_c`, `ff_gmc1_c`).
/// Copyright (c) 2000,2001 Fabrice Bellard
/// Copyright (c) 2002-2010 Michael Niedermayer <michaelni@gmx.at>
///
/// Original FFmpeg code is LGPL-2.1-or-later. Ported on 2026-12-24.

///|
fn m4_rounded_div64(a : Int64, b : Int64) -> Int64 {
  if a >= 0L {
    (a + b / 2L) / b
  } else {
    (a - b / 2L) / b
  }
}

///|
/// `mpeg4_decode_sprite_trajectory` from FFmpeg `mpeg4videodec.c:437`.
/// Returns false on overflow or invalid parameters.
fn Mpeg4Decoder::decode_sprite_trajectory(self : Mpeg4Decoder) -> Bool {
  let gb = self.gb
  let a = 2 << self.sprite_warping_accuracy
  let rho = 3 - self.sprite_warping_accuracy
  let r = 16L / a.to_int64()
  let mut alpha = 1
  let mut beta = 0
  let w = self.width
  let h = self.height
  if w <= 0 || h <= 0 {
    return false
  }
  let w64 = w.to_int64()
  let h64 = h.to_int64()
  let vr0x = 0L
  let vr0y = 0L
  let vr1x = w64
  let vr1y = 0L
  let vr2x = 0L
  let vr2y = h64
  let dx = Array::make(4, 0)
  let dy = Array::make(4, 0)
  for i in 0..<self.num_sprite_warping_points {
    let length = self.sprite_traj_vlc.decode(gb)
    if length < 0 {
      return false
    }
    let x = if length > 0 { m4_get_xbits(gb, length) } else { 0 }
    ignore(gb.bit()) // marker before y (C check_marker only logs)
    let length_y = self.sprite_traj_vlc.decode(gb)
    if length_y < 0 {
      return false
    }
    let y = if length_y > 0 { m4_get_xbits(gb, length_y) } else { 0 }
    ignore(gb.bit()) // marker after sprite_trajectory
    dx[i] = x
    dy[i] = y
  }
  while (1 << alpha) < w {
    alpha += 1
  }
  while (1 << beta) < h {
    beta += 1
  }
  let w2l = 1L << alpha
  let h2l = 1L << beta
  let a64 = a.to_int64()
  // sprite_ref (`mpeg4videodec.c:499-504`, vop_ref = {(0,0),(w,0),(0,h)}).
  let sref00 = (a64 >> 1) * (2L * vr0x + dx[0].to_int64())
  let sref01 = (a64 >> 1) * (2L * vr0y + dy[0].to_int64())
  let sref10 = (a64 >> 1) * (2L * vr1x + dx[0].to_int64() + dx[1].to_int64())
  let sref11 = (a64 >> 1) * (2L * vr1y + dy[0].to_int64() + dy[1].to_int64())
  let sref20 = (a64 >> 1) * (2L * vr2x + dx[0].to_int64() + dx[2].to_int64())
  let sref21 = (a64 >> 1) * (2L * vr2y + dy[0].to_int64() + dy[2].to_int64())
  // virtual_ref (`mpeg4videodec.c:514-527`).
  let v00 = 16L * (vr0x + w2l) +
    m4_rounded_div64(
      (w64 - w2l) * (r * sref00 - 16L * vr0x) +
      w2l * (r * sref10 - 16L * vr1x),
      w64,
    )
  let v01 = 16L * vr0y +
    m4_rounded_div64(
      (w64 - w2l) * (r * sref01 - 16L * vr0y) +
      w2l * (r * sref11 - 16L * vr1y),
      w64,
    )
  let v10 = 16L * vr0x +
    m4_rounded_div64(
      (h64 - h2l) * (r * sref00 - 16L * vr0x) +
      h2l * (r * sref20 - 16L * vr2x),
      h64,
    )
  let v11 = 16L * (vr0y + h2l) +
    m4_rounded_div64(
      (h64 - h2l) * (r * sref01 - 16L * vr0y) +
      h2l * (r * sref21 - 16L * vr2y),
      h64,
    )
  // Local arrays indexed like C [2][2] flattened (r * 2 + c).
  let so = Array::make(4, 0L)
  let sd = Array::make(4, 0L)
  let mut shift0 = 0
  let mut shift1 = 0
  let mut real_pts = 0
  match self.num_sprite_warping_points {
    0 => {
      sd[0] = a64
      sd[3] = a64
    }
    1 => {
      so[0] = sref00 - a64 * vr0x
      so[1] = sref01 - a64 * vr0y
      so[2] = ((sref00 >> 1) | (sref00 & 1L)) - a64 * (vr0x / 2L)
      so[3] = ((sref01 >> 1) | (sref01 & 1L)) - a64 * (vr0y / 2L)
      sd[0] = a64
      sd[3] = a64
    }
    2 => {
      so[0] = sref00 * (1L << (alpha + rho)) +
        (-r * sref00 + v00) * (-vr0x) +
        (r * sref01 - v01) * (-vr0y) + (1L << (alpha + rho - 1))
      so[1] = sref01 * (1L << (alpha + rho)) +
        (-r * sref01 + v01) * (-vr0x) +
        (-r * sref00 + v00) * (-vr0y) + (1L << (alpha + rho - 1))
      so[2] = (-r * sref00 + v00) * (-2L * vr0x + 1L) +
        (r * sref01 - v01) * (-2L * vr0y + 1L) +
        2L * w2l * r * sref00 - 16L * w2l + (1L << (alpha + rho + 1))
      so[3] = (-r * sref01 + v01) * (-2L * vr0x + 1L) +
        (-r * sref00 + v00) * (-2L * vr0y + 1L) +
        2L * w2l * r * sref01 - 16L * w2l + (1L << (alpha + rho + 1))
      sd[0] = -r * sref00 + v00
      sd[1] = r * sref01 - v01
      sd[2] = -r * sref01 + v01
      sd[3] = -r * sref00 + v00
      shift0 = alpha + rho
      shift1 = alpha + rho + 2
    }
    3 => {
      let min_ab = alpha.min(beta)
      let w3 = w2l >> min_ab
      let h3 = h2l >> min_ab
      so[0] = sref00 * (1L << (alpha + beta + rho - min_ab)) +
        (-r * sref00 + v00) * h3 * (-vr0x) +
        (-r * sref00 + v10) * w3 * (-vr0y) +
        (1L << (alpha + beta + rho - min_ab - 1))
      so[1] = sref01 * (1L << (alpha + beta + rho - min_ab)) +
        (-r * sref01 + v01) * h3 * (-vr0x) +
        (-r * sref01 + v11) * w3 * (-vr0y) +
        (1L << (alpha + beta + rho - min_ab - 1))
      so[2] = (-r * sref00 + v00) * h3 * (-2L * vr0x + 1L) +
        (-r * sref00 + v10) * w3 * (-2L * vr0y + 1L) +
        2L * w2l * h3 * r * sref00 - 16L * w2l * h3 +
        (1L << (alpha + beta + rho - min_ab + 1))
      so[3] = (-r * sref01 + v01) * h3 * (-2L * vr0x + 1L) +
        (-r * sref01 + v11) * w3 * (-2L * vr0y + 1L) +
        2L * w2l * h3 * r * sref01 - 16L * w2l * h3 +
        (1L << (alpha + beta + rho - min_ab + 1))
      sd[0] = (-r * sref00 + v00) * h3
      sd[1] = (-r * sref00 + v10) * w3
      sd[2] = (-r * sref01 + v01) * h3
      sd[3] = (-r * sref01 + v11) * w3
      shift0 = alpha + beta + rho - min_ab
      shift1 = alpha + beta + rho - min_ab + 2
    }
    _ => return false
  }
  let int_max64 = 2147483647L
  let mut ok = true
  if sd[0] == (a64 << shift0) && sd[1] == 0L &&
    sd[2] == 0L && sd[3] == (a64 << shift0) {
    so[0] = so[0] >> shift0
    so[1] = so[1] >> shift0
    so[2] = so[2] >> shift1
    so[3] = so[3] >> shift1
    sd[0] = a64
    sd[1] = 0L
    sd[2] = 0L
    sd[3] = a64
    shift0 = 0
    shift1 = 0
    real_pts = 1
  } else {
    let shift_y = 16 - shift0
    let shift_c = 16 - shift1
    // C lines 637-643 (`so[i]` = row 0 col i, `so[2+i]` = row 1 col i).
    for i in 0..<2 {
      if shift_c < 0 || shift_y < 0 ||
        so[i].abs() >= (int_max64 >> shift_y) ||
        so[2 + i].abs() >= (int_max64 >> shift_c) ||
        sd[i].abs() >= (int_max64 >> shift_y) ||
        sd[2 + i].abs() >= (int_max64 >> shift_y) {
        ok = false
      }
    }
    if ok {
      // C lines 649-655.
      for i in 0..<2 {
        so[i] = so[i] * (1L << shift_y)
        so[2 + i] = so[2 + i] * (1L << shift_c)
        sd[i] = sd[i] * (1L << shift_y)
        sd[2 + i] = sd[2 + i] * (1L << shift_y)
      }
      shift0 = 16
      shift1 = 16
      // C lines 657-676 (`sd[i*2]` = row i col 0, `sd[i*2+1]` = row i col 1,
      // `so[i]` = row 0 col i).
      let w16 = (w + 16).to_int64()
      let h16 = (h + 16).to_int64()
      for i in 0..<2 {
        let d0 = sd[i * 2] - a64 * (1L << 16)
        let d1 = sd[i * 2 + 1] - a64 * (1L << 16)
        if (so[i] + sd[i * 2] * w16).abs() >= int_max64 ||
          (so[i] + sd[i * 2 + 1] * h16).abs() >= int_max64 ||
          (so[i] + sd[i * 2] * w16 + sd[i * 2 + 1] * h16).abs() >= int_max64 ||
          (sd[i * 2] * w16).abs() >= int_max64 ||
          (sd[i * 2 + 1] * h16).abs() >= int_max64 ||
          d0.abs() >= int_max64 || d1.abs() >= int_max64 ||
          (so[i] + d0 * w16).abs() >= int_max64 ||
          (so[i] + d1 * h16).abs() >= int_max64 ||
          (so[i] + d0 * w16 + d1 * h16).abs() >= int_max64 {
          ok = false
        }
      }
      real_pts = self.num_sprite_warping_points
    }
  }
  if !ok {
    // C `goto overflow` zeroes context sprite_offset/sprite_delta.
    for i in 0..<4 {
      self.sprite_offset[i] = 0
      self.sprite_delta[i] = 0
    }
    self.real_sprite_warping_points = 0
    return false
  }
  for i in 0..<4 {
    self.sprite_offset[i] = so[i].to_int()
    self.sprite_delta[i] = sd[i].to_int()
  }
  self.sprite_shift[0] = shift0
  self.sprite_shift[1] = shift1
  self.real_sprite_warping_points = real_pts
  true
}

fn m4_rshift(v : Int, b : Int) -> Int {
  if b <= 0 {
    v << -b
  } else if v > 0 {
    (v + ((1 << b) >> 1)) >> b
  } else {
    (v + ((1 << b) >> 1) - 1) >> b
  }
}

///|
/// `get_amv` from FFmpeg `mpeg4videodec.c:850`.
fn Mpeg4Decoder::get_amv(self : Mpeg4Decoder, n : Int) -> Int {
  let len = 1 << (self.f_code + 4)
  let a = self.sprite_warping_accuracy
  let qs = if self.quarter_sample { 1 } else { 0 }
  let mut sum = 0
  if self.real_sprite_warping_points == 1 {
    sum = m4_rshift(self.sprite_offset[n] * (1 << qs), a)
  } else {
    let mut dx = self.sprite_delta[n * 2]
    let mut dy = self.sprite_delta[n * 2 + 1]
    let shift = self.sprite_shift[0]
    if n != 0 {
      dy -= (1 << (shift + a + 1))
    } else {
      dx -= (1 << (shift + a + 1))
    }
    let mb_v = self.sprite_offset[n] + dx * self.mb_x * 16 + dy * self.mb_y * 16
    for y in 0..<16 {
      let mut v = mb_v + dy * y
      for _x in 0..<16 {
        sum += v >> shift
        v += dx
      }
    }
    sum = m4_rshift(sum, a + 8 - qs)
  }
  if sum < -len {
    sum = -len
  } else if sum >= len {
    sum = len - 1
  }
  sum
}

///|
/// `ff_gmc_c` (`libavcodec/mpeg4videodsp.c:46`) writing an 8-wide by `h`-tall
/// block into `dst` at `dst_off` with row stride `stride`.
fn m4_ff_gmc_c(
  dst : Array[Int32],
  dst_off : Int,
  stride : Int,
  h : Int,
  src : Array[Int32],
  src_off : Int,
  ox_init : Int,
  oy_init : Int,
  dxx : Int,
  dxy : Int,
  dyx : Int,
  dyy : Int,
  shift : Int,
  r : Int,
  width_in : Int,
  height_in : Int,
) -> Unit {
  let s = 1 << shift
  let width = width_in - 1
  let height = height_in - 1
  let mut ox = ox_init
  let mut oy = oy_init
  for y in 0..<h {
    let mut vx = ox
    let mut vy = oy
    for x in 0..<8 {
      let raw_x = vx >> 16
      let raw_y = vy >> 16
      let fx = raw_x & (s - 1)
      let fy = raw_y & (s - 1)
      let mut sx = raw_x >> shift
      let mut sy = raw_y >> shift
      let val : Int = if sx >= 0 && sx < width {
        if sy >= 0 && sy < height {
          let i0 = src_off + sy * stride + sx
          let i1 = i0 + stride
          (
            (src[i0].to_int() * (s - fx) + src[i0 + 1].to_int() * fx) * (s - fy) +
            (src[i1].to_int() * (s - fx) + src[i1 + 1].to_int() * fx) * fy + r
          ) >> (2 * shift)
        } else {
          if sy < 0 {
            sy = 0
          } else if sy > height {
            sy = height
          }
          let i0 = src_off + sy * stride + sx
          ((src[i0].to_int() * (s - fx) + src[i0 + 1].to_int() * fx) * s + r) >> (2 * shift)
        }
      } else {
        if sx < 0 {
          sx = 0
        } else if sx > width {
          sx = width
        }
        if sy >= 0 && sy < height {
          let i0 = src_off + sy * stride + sx
          let i1 = i0 + stride
          ((src[i0].to_int() * (s - fy) + src[i1].to_int() * fy) * s + r) >> (2 * shift)
        } else {
          if sy < 0 {
            sy = 0
          } else if sy > height {
            sy = height
          }
          src[src_off + sy * stride + sx].to_int()
        }
      }
      dst[dst_off + y * stride + x] = val
      vx += dxx
      vy += dyx
    }
    ox += dxy
    oy += dyy
  }
}

///|
fn m4_clamp_int(x : Int, lo : Int, hi : Int) -> Int {
  if x < lo {
    lo
  } else if x > hi {
    hi
  } else {
    x
  }
}

///|
/// `gmc1_c` over a block starting at absolute source `(src_x0, src_y0)` with
/// border replication equivalent to `emulated_edge_mc`.
fn m4_gmc1_part(
  dst : Array[Int32],
  dst_off : Int,
  stride : Int,
  src : Array[Int32],
  src_x0 : Int,
  src_y0 : Int,
  bw : Int,
  bh : Int,
  x16 : Int,
  y16 : Int,
  rounder : Int,
  plane_w : Int,
  plane_h : Int,
) -> Unit {
  let a = (16 - x16) * (16 - y16)
  let b = x16 * (16 - y16)
  let c = (16 - x16) * y16
  let d = x16 * y16
  for r in 0..<bh {
    let ry0 = m4_clamp_int(src_y0 + r, 0, plane_h - 1) * stride
    let ry1 = m4_clamp_int(src_y0 + r + 1, 0, plane_h - 1) * stride
    for col in 0..<bw {
      let cx0 = m4_clamp_int(src_x0 + col, 0, plane_w - 1)
      let cx1 = m4_clamp_int(src_x0 + col + 1, 0, plane_w - 1)
      let v0 = src[ry0 + cx0].to_int()
      let v1 = src[ry0 + cx1].to_int()
      let v2 = src[ry1 + cx0].to_int()
      let v3 = src[ry1 + cx1].to_int()
      dst[dst_off + r * stride + col] = (a * v0 + b * v1 + c * v2 + d * v3 + rounder) >> 8
    }
  }
}

///|
/// Global motion compensation for an S-VOP macroblock: `gmc1_motion` when
/// `real_sprite_warping_points == 1` (translational 1-point warp) and
/// `gmc_motion` for 3-point affine warps (`sprite_warping_accuracy > 0`).
fn Mpeg4Decoder::mcsel_motion(
  self : Mpeg4Decoder,
  ref_pic : M4Pic,
  out_pic : M4Pic,
) -> Unit {
  let ys = ref_pic.y_stride
  let cs = ref_pic.c_stride
  let yoff = self.mb_y * 16 * ys + self.mb_x * 16
  let cw = 16 >> self.chroma_x_shift
  let ch = 16 >> self.chroma_y_shift
  let coff = self.mb_y * ch * cs + self.mb_x * cw
  let rounder = 128 - (if self.no_rounding { 1 } else { 0 })
  let a = self.sprite_warping_accuracy
  if self.real_sprite_warping_points == 1 {
    // `gmc1_motion` (`mpeg4videodec.c:90-185`).
    let mut mx = self.sprite_offset[0]
    let mut my = self.sprite_offset[1]
    let mut sx = self.mb_x * 16 + (mx >> (a + 1))
    mx = mx * (1 << (3 - a))
    sx = m4_clamp_int(sx, -16, self.width)
    if sx == self.width {
      mx = 0
    }
    let mut sy = self.mb_y * 16 + (my >> (a + 1))
    my = my * (1 << (3 - a))
    sy = m4_clamp_int(sy, -16, self.height)
    if sy == self.height {
      my = 0
    }
    m4_gmc1_part(out_pic.y, yoff, ys, ref_pic.y, sx, sy, 16, 16, mx & 15, my & 15, rounder, self.width, self.height)
    let cw2 = self.width >> 1
    let ch2 = self.height >> 1
    let mut cmx = self.sprite_offset[2]
    let mut cmy = self.sprite_offset[3]
    let mut csx = self.mb_x * 8 + (cmx >> (a + 1))
    cmx = cmx * (1 << (3 - a))
    csx = m4_clamp_int(csx, -8, cw2)
    if csx == cw2 {
      cmx = 0
    }
    let mut csy = self.mb_y * 8 + (cmy >> (a + 1))
    cmy = cmy * (1 << (3 - a))
    csy = m4_clamp_int(csy, -8, ch2)
    if csy == ch2 {
      cmy = 0
    }
    m4_gmc1_part(out_pic.u, coff, cs, ref_pic.u, csx, csy, 8, 8, cmx & 15, cmy & 15, rounder, cw2, ch2)
    m4_gmc1_part(out_pic.v, coff, cs, ref_pic.v, csx, csy, 8, 8, cmx & 15, cmy & 15, rounder, cw2, ch2)
    return
  }
  // `gmc_motion` (`mpeg4videodec.c:187-243`).
  let sd = self.sprite_delta
  let so = self.sprite_offset
  let round = (1 << (2 * a + 1)) - (if self.no_rounding { 1 } else { 0 })
  let ox = so[0] + sd[0] * self.mb_x * 16 + sd[1] * self.mb_y * 16
  let oy = so[1] + sd[2] * self.mb_x * 16 + sd[3] * self.mb_y * 16
  m4_ff_gmc_c(out_pic.y, yoff, ys, 16, ref_pic.y, 0, ox, oy, sd[0], sd[1], sd[2], sd[3], a + 1, round, self.width, self.height)
  m4_ff_gmc_c(out_pic.y, yoff + 8, ys, 16, ref_pic.y, 0, ox + sd[0] * 8, oy + sd[2] * 8, sd[0], sd[1], sd[2], sd[3], a + 1, round, self.width, self.height)
  let cox = so[2] + sd[0] * self.mb_x * 8 + sd[1] * self.mb_y * 8
  let coy = so[3] + sd[2] * self.mb_x * 8 + sd[3] * self.mb_y * 8
  m4_ff_gmc_c(out_pic.u, coff, cs, 8, ref_pic.u, 0, cox, coy, sd[0], sd[1], sd[2], sd[3], a + 1, round, (self.width + 1) >> 1, (self.height + 1) >> 1)
  m4_ff_gmc_c(out_pic.v, coff, cs, 8, ref_pic.v, 0, cox, coy, sd[0], sd[1], sd[2], sd[3], a + 1, round, (self.width + 1) >> 1, (self.height + 1) >> 1)
}
