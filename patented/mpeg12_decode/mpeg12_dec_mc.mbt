///|
/// Macroblock reconstruction and motion compensation of the MPEG-1/2
/// decoder: `ff_mpv_reconstruct_mb` of `libavcodec/mpegvideo_dec.c` and
/// `mpeg_motion_internal` / `mpv_motion_internal` of
/// `libavcodec/mpegvideo_motion.c`, with the rounding half-pel pixel
/// operations of `libavcodec/hpeldsp.c`. See `mpeg12_dec.mbt` for the scope
/// and the license notice.
/// Copyright (c) 2000, 2001 Fabrice Bellard
/// Copyright (c) 2002-2004 Michael Niedermayer <michaelni@gmx.at>
/// Copyright (c) 2000,2001 Fabrice Bellard

///|
/// One half-pel block: `dxy` bit 0 interpolates horizontally, bit 1
/// vertically; `avg` averages onto the destination instead of overwriting
/// (the second prediction of a B macroblock, and of a dual-prime one).
pub fn m12_pix(
  dst : Array[Int32],
  di : Int,
  src : Array[Int32],
  si : Int,
  stride : Int,
  w : Int,
  h : Int,
  dxy : Int,
  avg : Bool,
) -> Unit {
  let hx = dxy & 1
  let hy = dxy >> 1
  for r in 0..<h {
    let d = di + r * stride
    let s = si + r * stride
    for x in 0..<w {
      let a = src[s + x].to_int()
      let v = if hx == 0 && hy == 0 {
        a
      } else if hy == 0 {
        (a + src[s + x + 1].to_int() + 1) >> 1
      } else if hx == 0 {
        (a + src[s + x + stride].to_int() + 1) >> 1
      } else {
        (a +
        src[s + x + 1].to_int() +
        src[s + x + stride].to_int() +
        src[s + x + stride + 1].to_int() +
        2) >>
        2
      }
      dst[d + x] = if avg {
        ((dst[d + x].to_int() + v + 1) >> 1)
      } else {
        v
      }
    }
  }
}

///|
/// `ff_simple_idct_put_int16_8bit` at an offset: the IDCT writes a whole
/// 8x8 block from offset 0, so it goes through a scratch block first.
pub fn M12Ctx::idct_put_at(
  self : M12Ctx,
  plane : Array[Int32],
  off : Int,
  stride : Int,
  blk : Array[Int32],
) -> Unit {
  let tmp = self.idct_tmp
  @shared.ff_simple_idct_put_int16_8bit(tmp, 8, blk)
  for r in 0..<8 {
    for x in 0..<8 {
      plane[off + r * stride + x] = tmp[r * 8 + x]
    }
  }
}

///|
/// `ff_simple_idct_add_int16_8bit` at an offset.
pub fn M12Ctx::idct_add_at(
  self : M12Ctx,
  plane : Array[Int32],
  off : Int,
  stride : Int,
  blk : Array[Int32],
) -> Unit {
  let tmp = self.idct_tmp
  for r in 0..<8 {
    for x in 0..<8 {
      tmp[r * 8 + x] = plane[off + r * stride + x]
    }
  }
  @shared.ff_simple_idct_add_int16_8bit(tmp, 8, blk)
  for r in 0..<8 {
    for x in 0..<8 {
      plane[off + r * stride + x] = tmp[r * 8 + x]
    }
  }
}

///|
/// `ff_mpv_reconstruct_mb`: predict the macroblock at `mb_x` / `mb_y` into
/// the current picture and add its residual.
pub fn M12Ctx::reconstruct(self : M12Ctx) -> Unit {
  let cur = self.cur.unwrap()
  let cxs = self.cxs
  let cys = self.cys
  let ls = self.cur_linesize.to_int()
  let uls = self.cur_uvlinesize.to_int()
  let frame = self.picture_structure == M12_PICT_FRAME
  let row = if frame { self.mb_y } else { self.mb_y >> 1 }
  // Index of the macroblock origin: the field's first row plus the row
  // offset of the field inside the frame.
  let base = self.cur_line_off.to_int() * cur.stride.to_int() +
    row * 16 * ls +
    self.mb_x * 16
  let cbase = self.cur_line_off.to_int() * cur.cstride.to_int() +
    row * (16 >> cys) * uls +
    self.mb_x * (16 >> cxs)
  let interlaced = if self.interlaced_dct { 1 } else { 0 }
  let dct_linesize = ls << interlaced
  let dct_offset = if self.interlaced_dct { ls } else { ls * 8 }
  let dy = base
  let dcb = cbase
  if !self.mb_intra {
    // Forward first, then backward on top of it.
    if (self.mv_dir & 1) != 0 {
      self.motion(0, dy, dcb, false)
    }
    if (self.mv_dir & 2) != 0 {
      // Averaging onto the forward prediction only when there is one.
      self.motion(1, dy, dcb, (self.mv_dir & 1) != 0)
    }
    let bli = self.block_last_index
    let blk = self.block
    if bli[0] >= 0 {
      self.idct_add_at(cur.y, dy, dct_linesize, blk[0])
    }
    if bli[1] >= 0 {
      self.idct_add_at(cur.y, dy + 8, dct_linesize, blk[1])
    }
    if bli[2] >= 0 {
      self.idct_add_at(cur.y, dy + dct_offset, dct_linesize, blk[2])
    }
    if bli[3] >= 0 {
      self.idct_add_at(cur.y, dy + dct_offset + 8, dct_linesize, blk[3])
    }
    if cys != 0 {
      if bli[4] >= 0 {
        self.idct_add_at(cur.u, dcb, uls, blk[4])
      }
      if bli[5] >= 0 {
        self.idct_add_at(cur.v, dcb, uls, blk[5])
      }
    } else {
      // 4:2:2 and 4:4:4: the chroma blocks are laid out like the luma ones.
      let cdls = uls << interlaced
      let cdo = if self.interlaced_dct { uls } else { uls * 8 }
      if bli[4] >= 0 {
        self.idct_add_at(cur.u, dcb, cdls, blk[4])
      }
      if bli[5] >= 0 {
        self.idct_add_at(cur.v, dcb, cdls, blk[5])
      }
      if bli[6] >= 0 {
        self.idct_add_at(cur.u, dcb + cdo, cdls, blk[6])
      }
      if bli[7] >= 0 {
        self.idct_add_at(cur.v, dcb + cdo, cdls, blk[7])
      }
      if cxs == 0 {
        if bli[8] >= 0 {
          self.idct_add_at(cur.u, dcb + 8, cdls, blk[8])
        }
        if bli[9] >= 0 {
          self.idct_add_at(cur.v, dcb + 8, cdls, blk[9])
        }
        if bli[10] >= 0 {
          self.idct_add_at(cur.u, dcb + cdo + 8, cdls, blk[10])
        }
        if bli[11] >= 0 {
          self.idct_add_at(cur.v, dcb + cdo + 8, cdls, blk[11])
        }
      }
    }
  } else {
    let blk = self.block
    self.idct_put_at(cur.y, dy, dct_linesize, blk[0])
    self.idct_put_at(cur.y, dy + 8, dct_linesize, blk[1])
    self.idct_put_at(cur.y, dy + dct_offset, dct_linesize, blk[2])
    self.idct_put_at(cur.y, dy + dct_offset + 8, dct_linesize, blk[3])
    if cys != 0 {
      self.idct_put_at(cur.u, dcb, uls, blk[4])
      self.idct_put_at(cur.v, dcb, uls, blk[5])
    } else {
      let cdls = uls << interlaced
      let cdo = if self.interlaced_dct { uls } else { uls * 8 }
      self.idct_put_at(cur.u, dcb, cdls, blk[4])
      self.idct_put_at(cur.v, dcb, cdls, blk[5])
      self.idct_put_at(cur.u, dcb + cdo, cdls, blk[6])
      self.idct_put_at(cur.v, dcb + cdo, cdls, blk[7])
      if cxs == 0 {
        self.idct_put_at(cur.u, dcb + 8, cdls, blk[8])
        self.idct_put_at(cur.v, dcb + 8, cdls, blk[9])
        self.idct_put_at(cur.u, dcb + cdo + 8, cdls, blk[10])
        self.idct_put_at(cur.v, dcb + cdo + 8, cdls, blk[11])
      }
    }
  }
}

///|
/// `mpv_motion_internal` for MPEG-1/2: apply the motion vectors of the
/// macroblock from direction `dir` (`last` = 0 forward, `next` = 1
/// backward). `avg` selects the averaging pixel operations.
pub fn M12Ctx::motion(
  self : M12Ctx,
  dir : Int,
  dy : Int,
  dcb : Int,
  avg : Bool,
) -> Unit {
  let cur = self.cur.unwrap()
  let refs = if dir == 0 { self.last } else { self.next }
  let rf = refs.unwrap()
  let mb_y = self.mb_y
  let frame = self.picture_structure == M12_PICT_FRAME
  let mv = self.mv
  let fs = self.field_select
  match self.mv_type {
    M12_MV_16X16 =>
      self.mpeg_motion(
        dy, dcb, 0, rf, mv[dir][0][0], mv[dir][0][1], 16, 0, mb_y, avg,
      )
    M12_MV_16X8 => {
      let mut y = dy
      let mut cb = dcb
      for i in 0..<2 {
        // A field of the other parity is taken from the frame being decoded
        // unless this is its first field.
        let ref2 = if (!frame && self.picture_structure == fs[dir][i] + 1) ||
          self.pict_type == 3 ||
          self.first_field {
          rf
        } else {
          cur
        }
        self.mpeg_motion(
          y, cb, fs[dir][i], ref2, mv[dir][i][0], mv[dir][i][1], 8, 1,
          (mb_y & -2) + i, avg,
        )
        y += 16 * cur.stride.to_int()
        cb += (16 >> self.cys) * cur.cstride.to_int()
      }
    }
    M12_MV_FIELD =>
      if frame {
        // top field, then bottom field
        for i in 0..<2 {
          self.mpeg_motion_field(
            dy, dcb, i, fs[dir][i], rf, mv[dir][i][0], mv[dir][i][1], mb_y, avg,
          )
        }
      } else {
        let ref2 = if self.picture_structure != fs[dir][0] + 1 &&
          self.pict_type != 3 &&
          !self.first_field {
          cur
        } else {
          rf
        }
        self.mpeg_motion(
          dy, dcb, fs[dir][0], ref2, mv[dir][0][0], mv[dir][0][1], 16, 0,
          mb_y >> 1, avg,
        )
      }
    _ => {
      // M12_MV_DMV: dual prime
      let mut a = avg
      if frame {
        for i in 0..<2 {
          for j in 0..<2 {
            self.mpeg_motion_field(
              dy, dcb, j, j ^ i, rf, mv[dir][2 * i + j][0],
              mv[dir][2 * i + j][1], mb_y, a,
            )
          }
          a = true
        }
      } else {
        // The opposite parity is in the same frame for the second field.
        let mut ref2 = rf
        for i in 0..<2 {
          self.mpeg_motion(
            dy, dcb, if self.picture_structure != i + 1 { 1 } else { 0 }, ref2,
            mv[dir][2 * i][0], mv[dir][2 * i][1], 16, 0, mb_y >> 1, a,
          )
          a = true
          if !self.first_field {
            ref2 = cur
          }
        }
      }
    }
  }
}

///|
/// `mpeg_motion`: a 16-line (or two 8-line) prediction from one frame.
pub fn M12Ctx::mpeg_motion(
  self : M12Ctx,
  dy : Int,
  dcb : Int,
  field_select : Int,
  rf : M12Pic,
  motion_x : Int,
  motion_y : Int,
  h : Int,
  is_16x8 : Int,
  mb_y : Int,
  avg : Bool,
) -> Unit {
  self.mpeg_motion_internal(
    dy, dcb, 0, 0, field_select, rf, motion_x, motion_y, h, is_16x8, mb_y, avg,
  )
}

///|
/// `mpeg_motion_field`: one 8-line field of a 16-line macroblock.
pub fn M12Ctx::mpeg_motion_field(
  self : M12Ctx,
  dy : Int,
  dcb : Int,
  bottom_field : Int,
  field_select : Int,
  rf : M12Pic,
  motion_x : Int,
  motion_y : Int,
  mb_y : Int,
  avg : Bool,
) -> Unit {
  self.mpeg_motion_internal(
    dy, dcb, 1, bottom_field, field_select, rf, motion_x, motion_y, 8, 0, mb_y,
    avg,
  )
}

///|
/// `mpeg_motion_internal` with `is_mpeg12`: one motion vector applied to the
/// three components. For MPEG-1/2 a vector that points outside the
/// macroblock-aligned picture is dropped, upstream logs and returns without
/// writing.
///
/// `dcb` is the index of the macroblock origin in both chroma planes.
pub fn M12Ctx::mpeg_motion_internal(
  self : M12Ctx,
  dy : Int,
  dcb : Int,
  field_based : Int,
  bottom_field : Int,
  field_select : Int,
  rf : M12Pic,
  motion_x : Int,
  motion_y : Int,
  h : Int,
  is_16x8 : Int,
  mb_y : Int,
  avg : Bool,
) -> Unit {
  let cur = self.cur.unwrap()
  let cxs = self.cxs
  let cys = self.cys
  let stride = cur.stride.to_int()
  let cstride = cur.cstride.to_int()
  let v_edge_pos = self.v_edge_pos >> field_based
  // The linesizes are those of the field being decoded: doubled for a field
  // picture. The single-line offsets below use the frame linesize.
  let linesize = self.cur_linesize.to_int() << field_based
  let uvlinesize = self.cur_uvlinesize.to_int() << field_based
  let block_y_half = field_based | is_16x8
  let dxy = ((motion_y & 1) << 1) | (motion_x & 1)
  let src_x = self.mb_x * 16 + (motion_x >> 1)
  let src_y = (mb_y << (4 - block_y_half)) + (motion_y >> 1)
  let mut uvdxy = dxy
  let mut uvsrc_x = src_x
  let mut uvsrc_y = src_y
  if cys != 0 {
    // 4:2:0. The divisions truncate towards zero, as in C.
    let mx = motion_x / 2
    let my = motion_y / 2
    uvdxy = ((my & 1) << 1) | (mx & 1)
    uvsrc_x = self.mb_x * 8 + (mx >> 1)
    uvsrc_y = (mb_y << (3 - block_y_half)) + (my >> 1)
  } else if cxs != 0 {
    // 4:2:2
    let mx = motion_x / 2
    uvdxy = ((motion_y & 1) << 1) | (mx & 1)
    uvsrc_x = self.mb_x * 8 + (mx >> 1)
    uvsrc_y = src_y
  }
  let h_edge_pos = self.mb_width * 16
  if m12_out_of_bounds(src_x, h_edge_pos - (motion_x & 1) - 15) ||
    m12_out_of_bounds(src_y, v_edge_pos - (motion_y & 1) - h + 1) {
    return
  }
  let mut si = src_y * linesize + src_x
  let mut sci = uvsrc_y * uvlinesize + uvsrc_x
  let mut ry = dy
  let mut rcb = dcb
  if bottom_field != 0 {
    ry += stride
    rcb += cstride
  }
  if field_select != 0 {
    si += stride
    sci += cstride
  }
  m12_pix(cur.y, ry, rf.y, si, linesize, 16, h, dxy, avg)
  let cw = 16 >> cxs
  let ch = h >> cys
  m12_pix(cur.u, rcb, rf.u, sci, uvlinesize, cw, ch, uvdxy, avg)
  m12_pix(cur.v, rcb, rf.v, sci, uvlinesize, cw, ch, uvdxy, avg)
}
