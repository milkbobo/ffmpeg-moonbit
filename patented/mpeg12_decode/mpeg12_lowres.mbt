// Part of the FFmpeg MPEG-1/2 decoder port (libavcodec/mpeg12dec.c):
// Copyright (c) 2000, 2001 Fabrice Bellard
// Copyright (c) 2002-2013 Michael Niedermayer <michaelni@gmx.at>
///|
/// Reduced-resolution decode path for `Mpeg12Decoder::set_lowres`.
///
/// With `lowres` = L (1..3) the bitstream is parsed at full macroblock level
/// but all reference pictures are allocated at 1/2, 1/4 or 1/8 resolution,
/// macroblocks are reconstructed with a 4/2/1-point low-frequency IDCT
/// (only the low-frequency coefficients are used, high frequencies are
/// dropped) and motion compensation reads the reduced reference planes with
/// scaled motion vectors. No full-size IDCT or full-size motion copy runs in
/// this path.
/// Low-frequency cosine bases (Q12 fixed point), averaged over the group of
/// source pixels that each reduced sample covers; row = reduced sample,
/// column = DCT coefficient index.
let m12_lr_basis1 : Array[Array[Int]] = [[2896]]

let m12_lr_basis2 : Array[Array[Int]] = [
  [2896, 2624],
  [2896, -2624],
]

let m12_lr_basis4 : Array[Array[Int]] = [
  [2896, 3711, 2676, 1303],
  [2896, 1537, -2676, -3146],
  [2896, -1537, -2676, 3146],
  [2896, -3711, 2676, -1303],
]

fn m12_lr_basis(n : Int) -> Array[Array[Int]] {
  if n == 4 {
    m12_lr_basis4
  } else if n == 2 {
    m12_lr_basis2
  } else {
    m12_lr_basis1
  }
}

///|
/// n-point reduced IDCT of the low-frequency n x n sub-block of `blk`.
/// `h` and `res` are caller-provided scratch buffers of length n * n.
/// Result is the signed residual sample (Q0), denominator 2^26.
fn m12_lr_idct(
  blk : Array[Int32],
  n : Int,
  basis : Array[Array[Int]],
  h : Array[Int64],
  res : Array[Int64],
) -> Unit {
  for v in 0..<n {
    for x in 0..<n {
      let mut s = 0L
      for u in 0..<n {
        s += blk[v * 8 + u].to_int64() * basis[x][u].to_int64()
      }
      h[v * n + x] = s
    }
  }
  for y in 0..<n {
    for x in 0..<n {
      let mut s = 0L
      for v in 0..<n {
        s += basis[y][v].to_int64() * h[v * n + x]
      }
      res[y * n + x] = (s + 33554432L) >> 26
    }
  }
}

fn m12_lr_clamp(v : Int64) -> Int {
  if v < 0L {
    0
  } else if v > 255L {
    255
  } else {
    v.to_int()
  }
}

fn m12_lr_apply(
  dst : Array[Int32],
  off : Int,
  stride : Int,
  blk : Array[Int32],
  n : Int,
  basis : Array[Array[Int]],
  h : Array[Int64],
  res : Array[Int64],
  add : Bool,
) -> Unit {
  m12_lr_idct(blk, n, basis, h, res)
  for y in 0..<n {
    for x in 0..<n {
      let d = off + y * stride + x
      let r = res[y * n + x]
      if add {
        dst[d] = m12_lr_clamp(dst[d].to_int64() + r)
      } else {
        // Intra DC is absolute pixel level in MPEG-1/2 (no +128 bias).
        dst[d] = m12_lr_clamp(r)
      }
    }
  }
}

///|
/// Copy (or average into) a w x h block from `src` at reduced coordinates.
fn m12_lr_blit(
  dst : Array[Int32],
  di : Int,
  dstride : Int,
  src : Array[Int32],
  si : Int,
  sstride : Int,
  w : Int,
  h : Int,
  avg : Bool,
) -> Unit {
  for y in 0..<h {
    for x in 0..<w {
      let v = src[si + y * sstride + x].to_int()
      let d = di + y * dstride + x
      dst[d] = if avg {
        (dst[d].to_int() + v + 1) >> 1
      } else {
        v
      }
    }
  }
}

///|
/// One sample of a reduced reference plane, clamping coordinates to the
/// plane edges (edge emulation for motion vectors crossing the border).
fn m12_lr_sample(
  src : Array[Int32],
  sstride : Int,
  x : Int,
  y : Int,
  w : Int,
  h : Int,
) -> Int {
  let cx = if x < 0 { 0 } else if x >= w { w - 1 } else { x }
  let cy = if y < 0 { 0 } else if y >= h { h - 1 } else { y }
  src[cy * sstride + cx].to_int()
}

///|
/// Blit a reduced block with bilinear sub-sample interpolation: `fx / xden`
/// and `fy / yden` are the fractional offsets inside a reduced sample
/// (derived from the low bits of the full-resolution half-pel motion
/// vector). With both fractions zero this is a plain copy.
fn m12_lr_blit_frac(
  dst : Array[Int32],
  di : Int,
  dstride : Int,
  src : Array[Int32],
  sstride : Int,
  sx : Int,
  sy : Int,
  w : Int,
  h : Int,
  fx : Int,
  fy : Int,
  xden : Int,
  yden : Int,
  avg : Bool,
  src_w : Int,
  src_h : Int,
) -> Unit {
  if w <= 0 || h <= 0 {
    return
  }
  let den = xden * yden
  for y in 0..<h {
    for x in 0..<w {
      let v = if fx == 0 && fy == 0 {
        m12_lr_sample(src, sstride, sx + x, sy + y, src_w, src_h)
      } else {
        let p00 = m12_lr_sample(src, sstride, sx + x, sy + y, src_w, src_h)
        let p10 = m12_lr_sample(src, sstride, sx + x + 1, sy + y, src_w, src_h)
        let p01 = m12_lr_sample(src, sstride, sx + x, sy + y + 1, src_w, src_h)
        let p11 = m12_lr_sample(
          src, sstride, sx + x + 1, sy + y + 1, src_w, src_h,
        )
        let top = p00 * (xden - fx) + p10 * fx
        let bot = p01 * (xden - fx) + p11 * fx
        (top * (yden - fy) + bot * fy + den / 2) / den
      }
      let d = di + y * dstride + x
      dst[d] = if avg { (dst[d].to_int() + v + 1) >> 1 } else { v }
    }
  }
}

///|
/// Reduced-size motion compensation for direction `dir` (0 forward, 1
/// backward). Motion vectors stay in full-resolution half-pel units; their
/// low bits select a bilinear sub-sample position between the reduced
/// reference samples and the high bits give the reduced integer offset
/// (chroma vectors are halved first when the plane is subsampled). 16x8
/// motion compensates its two halves with their own vectors; field and
/// dual-prime motion use the first vector for whole macroblock.
pub fn M12Ctx::lowres_motion(
  self : M12Ctx,
  dir : Int,
  dy : Int,
  dcb : Int,
  avg : Bool,
) -> Unit {
  let cur = self.cur.unwrap()
  let rf = if dir == 0 {
    match self.last {
      Some(r) => r
      None => return
    }
  } else {
    match self.next {
      Some(r) => r
      None => return
    }
  }
  if rf.dummy {
    return
  }
  let l = self.lowres
  let mb_size = 16 >> l
  let bw = self.mb_width * mb_size
  let bh = self.mb_height * mb_size
  let frame = self.picture_structure == M12_PICT_FRAME
  let row = if frame { self.mb_y } else { self.mb_y >> 1 }
  let shift = 1 + l
  let den = 1 << shift
  let frac_mask = den - 1
  let mv = self.mv
  let split = self.mv_type == M12_MV_16X8
  let nparts = if split { 2 } else { 1 }
  let cxs = self.cxs
  let cys = self.cys
  let cw_mb = mb_size >> cxs
  let ch_full = mb_size >> cys
  let cbw = bw >> cxs
  let cbh = bh >> cys
  let cshift_x = shift + (if cxs != 0 { 1 } else { 0 })
  let cshift_y = shift + (if cys != 0 { 1 } else { 0 })
  let cdenx = 1 << cshift_x
  let cdeny = 1 << cshift_y
  for part in 0..<nparts {
    let mvx = if split { mv[dir][part][0] } else { mv[dir][0][0] }
    let mvy = if split { mv[dir][part][1] } else { mv[dir][0][1] }
    let bhs = if split { mb_size / 2 } else { mb_size }
    let ly = self.cur_linesize.to_int()
    let uly = self.cur_uvlinesize.to_int()
    let ddy = dy + (if split { part * bhs * ly } else { 0 })
    let sx = self.mb_x * mb_size + (mvx >> shift)
    let sy = row * mb_size +
      (if split { part * bhs } else { 0 }) +
      (mvy >> shift)
    let fx = mvx & frac_mask
    let fy = mvy & frac_mask
    m12_lr_blit_frac(
      cur.y, ddy, cur.stride.to_int(), rf.y, rf.stride.to_int(), sx, sy,
      mb_size, bhs, fx, fy, den, den, avg, bw, bh,
    )
    let chs = if split { ch_full / 2 } else { ch_full }
    if chs > 0 {
      let cmvx = if cxs != 0 { mvx >> 1 } else { mvx }
      let cmvy = if cys != 0 { mvy >> 1 } else { mvy }
      let csx = self.mb_x * cw_mb + (cmvx >> cshift_x)
      let csy = row * ch_full +
        (if split { part * chs } else { 0 }) +
        (cmvy >> cshift_y)
      let dcb2 = dcb + (if split { part * chs * uly } else { 0 })
      let cfx = cmvx & (cdenx - 1)
      let cfy = cmvy & (cdeny - 1)
      m12_lr_blit_frac(
        cur.u, dcb2, cur.cstride.to_int(), rf.u, rf.cstride.to_int(), csx, csy,
        cw_mb, chs, cfx, cfy, cdenx, cdeny, avg, cbw, cbh,
      )
      m12_lr_blit_frac(
        cur.v, dcb2, cur.cstride.to_int(), rf.v, rf.cstride.to_int(), csx, csy,
        cw_mb, chs, cfx, cfy, cdenx, cdeny, avg, cbw, cbh,
      )
    }
  }
}

///|
/// Reduced-resolution reconstruction counterpart of `M12Ctx::reconstruct`.
pub fn M12Ctx::reconstruct_lowres(self : M12Ctx) -> Unit {
  let cur = self.cur.unwrap()
  let l = self.lowres
  let mb_size = 16 >> l
  let n = 8 >> l
  let basis = m12_lr_basis(n)
  let cxs = self.cxs
  let cys = self.cys
  let ls = self.cur_linesize.to_int()
  let uls = self.cur_uvlinesize.to_int()
  let frame = self.picture_structure == M12_PICT_FRAME
  let row = if frame { self.mb_y } else { self.mb_y >> 1 }
  let dy = self.cur_line_off.to_int() * cur.stride.to_int() +
    row * mb_size * ls +
    self.mb_x * mb_size
  let dcb = self.cur_line_off.to_int() * cur.cstride.to_int() +
    row * (mb_size >> cys) * uls +
    self.mb_x * (mb_size >> cxs)
  let interlaced = if self.interlaced_dct { 1 } else { 0 }
  let dct_linesize = ls << interlaced
  let dct_offset = if self.interlaced_dct { ls } else { ls * n }
  let h = Array::make(n * n, 0L)
  let res = Array::make(n * n, 0L)
  let blk = self.block
  if !self.mb_intra {
    if (self.mv_dir & 1) != 0 {
      self.lowres_motion(0, dy, dcb, false)
    }
    if (self.mv_dir & 2) != 0 {
      self.lowres_motion(1, dy, dcb, (self.mv_dir & 1) != 0)
    }
    let bli = self.block_last_index
    if bli[0] >= 0 {
      m12_lr_apply(cur.y, dy, dct_linesize, blk[0], n, basis, h, res, true)
    }
    if bli[1] >= 0 {
      m12_lr_apply(
        cur.y, dy + n, dct_linesize, blk[1], n, basis, h, res, true,
      )
    }
    if bli[2] >= 0 {
      m12_lr_apply(
        cur.y, dy + dct_offset, dct_linesize, blk[2], n, basis, h, res, true,
      )
    }
    if bli[3] >= 0 {
      m12_lr_apply(
        cur.y, dy + dct_offset + n, dct_linesize, blk[3], n, basis, h, res,
        true,
      )
    }
    if cys != 0 {
      if bli[4] >= 0 {
        m12_lr_apply(cur.u, dcb, uls, blk[4], n, basis, h, res, true)
      }
      if bli[5] >= 0 {
        m12_lr_apply(cur.v, dcb, uls, blk[5], n, basis, h, res, true)
      }
    } else {
      let cdls = uls << interlaced
      let cdo = if self.interlaced_dct { uls } else { uls * n }
      if bli[4] >= 0 {
        m12_lr_apply(cur.u, dcb, cdls, blk[4], n, basis, h, res, true)
      }
      if bli[5] >= 0 {
        m12_lr_apply(cur.v, dcb, cdls, blk[5], n, basis, h, res, true)
      }
      if bli[6] >= 0 {
        m12_lr_apply(cur.u, dcb + cdo, cdls, blk[6], n, basis, h, res, true)
      }
      if bli[7] >= 0 {
        m12_lr_apply(cur.v, dcb + cdo, cdls, blk[7], n, basis, h, res, true)
      }
      if cxs == 0 {
        if bli[8] >= 0 {
          m12_lr_apply(
            cur.u, dcb + n, cdls, blk[8], n, basis, h, res, true,
          )
        }
        if bli[9] >= 0 {
          m12_lr_apply(
            cur.v, dcb + n, cdls, blk[9], n, basis, h, res, true,
          )
        }
        if bli[10] >= 0 {
          m12_lr_apply(
            cur.u, dcb + cdo + n, cdls, blk[10], n, basis, h, res, true,
          )
        }
        if bli[11] >= 0 {
          m12_lr_apply(
            cur.v, dcb + cdo + n, cdls, blk[11], n, basis, h, res, true,
          )
        }
      }
    }
  } else {
    let mut y0 = dy
    m12_lr_apply(cur.y, y0, dct_linesize, blk[0], n, basis, h, res, false)
    y0 = dy + n
    m12_lr_apply(cur.y, y0, dct_linesize, blk[1], n, basis, h, res, false)
    y0 = dy + dct_offset
    m12_lr_apply(cur.y, y0, dct_linesize, blk[2], n, basis, h, res, false)
    y0 = dy + dct_offset + n
    m12_lr_apply(cur.y, y0, dct_linesize, blk[3], n, basis, h, res, false)
    if cys != 0 {
      m12_lr_apply(cur.u, dcb, uls, blk[4], n, basis, h, res, false)
      m12_lr_apply(cur.v, dcb, uls, blk[5], n, basis, h, res, false)
    } else {
      let cdls = uls << interlaced
      let cdo = if self.interlaced_dct { uls } else { uls * n }
      m12_lr_apply(cur.u, dcb, cdls, blk[4], n, basis, h, res, false)
      m12_lr_apply(cur.v, dcb, cdls, blk[5], n, basis, h, res, false)
      m12_lr_apply(cur.u, dcb + cdo, cdls, blk[6], n, basis, h, res, false)
      m12_lr_apply(cur.v, dcb + cdo, cdls, blk[7], n, basis, h, res, false)
      if cxs == 0 {
        m12_lr_apply(
          cur.u, dcb + n, cdls, blk[8], n, basis, h, res, false,
        )
        m12_lr_apply(
          cur.v, dcb + n, cdls, blk[9], n, basis, h, res, false,
        )
        m12_lr_apply(
          cur.u, dcb + cdo + n, cdls, blk[10], n, basis, h, res, false,
        )
        m12_lr_apply(
          cur.v, dcb + cdo + n, cdls, blk[11], n, basis, h, res, false,
        )
      }
    }
  }
}


///|
/// Low-resolution error concealment: every macroblock not marked decoded in
/// this picture is filled from the collocated block of the previous
/// reference frame (or with 128 when no usable reference exists). It works
/// directly on the reduced planes.
pub fn M12Ctx::conceal_missing_lowres(self : M12Ctx, field_only~ : Int = -1) -> Unit {
  let cur = match self.cur { Some(c) => c; None => return }
  if self.decoded_mb.length() != self.mb_width * self.mb_height {
    return
  }
  let l = self.lowres
  let mb_size = 16 >> l
  let bw = self.mb_width * mb_size
  let bh = self.mb_height * mb_size
  let cxs = self.cxs
  let cys = self.cys
  let cw = mb_size >> cxs
  let ch = mb_size >> cys
  let cbw = bw >> cxs
  let cbh = bh >> cys
  let frame = self.picture_structure == M12_PICT_FRAME
  let ls = self.cur_linesize.to_int()
  let uls = self.cur_uvlinesize.to_int()
  let refpic = match self.last {
    Some(r) =>
      if r.dummy || r.stride != cur.stride || r.cstride != cur.cstride {
        None
      } else {
        Some(r)
      }
    None => None
  }
  let mut missing = 0
  for mb_y in 0..<self.mb_height {
    if field_only >= 0 && (!frame == false || mb_y % 2 != field_only) {
      continue
    }
    for mb_x in 0..<self.mb_width {
      let idx = mb_y * self.mb_width + mb_x
      if self.decoded_mb[idx] || self.handled_missing_mb[idx] {
        continue
      }
      missing += 1
      self.handled_missing_mb[idx] = true
      if !self.conceal_errors {
        continue
      }
      let row = if frame { mb_y } else { mb_y >> 1 }
      let dy = self.cur_line_off.to_int() * cur.stride.to_int() +
        row * mb_size * ls + mb_x * mb_size
      let dcb = self.cur_line_off.to_int() * cur.cstride.to_int() +
        row * ch * uls + mb_x * cw
      match refpic {
        Some(r) => {
          let mut sx = mb_x * mb_size
          let mut sy = row * mb_size
          if sx > bw - mb_size { sx = bw - mb_size }
          if sy > bh - mb_size { sy = bh - mb_size }
          m12_lr_blit(
            cur.y, dy, ls, r.y, sy * r.stride.to_int() + sx,
            r.stride.to_int(), mb_size, mb_size, false,
          )
          let mut csx = mb_x * cw
          let mut csy = row * ch
          if csx > cbw - cw { csx = cbw - cw }
          if csy > cbh - ch { csy = cbh - ch }
          m12_lr_blit(
            cur.u, dcb, uls, r.u, csy * r.cstride.to_int() + csx,
            r.cstride.to_int(), cw, ch, false,
          )
          m12_lr_blit(
            cur.v, dcb, uls, r.v, csy * r.cstride.to_int() + csx,
            r.cstride.to_int(), cw, ch, false,
          )
        }
        None => {
          for y in 0..<mb_size {
            for x in 0..<mb_size {
              cur.y[dy + y * ls + x] = 128
            }
          }
          for y in 0..<ch {
            for x in 0..<cw {
              cur.u[dcb + y * uls + x] = 128
              cur.v[dcb + y * uls + x] = 128
            }
          }
        }
      }
    }
  }
  cur.meta = {
    ..cur.meta,
    corrupt: true,
    concealed_macroblocks: cur.meta.concealed_macroblocks +
      (if self.conceal_errors { missing } else { 0 }),
  }
}