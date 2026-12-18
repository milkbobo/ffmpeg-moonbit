///|
/// MoonBit port of the DV (DV25/DV50/DV100) video decoder of FFmpeg 9.0.3:
/// `libavcodec/dvdec.c`, `libavcodec/dv.c`, `libavcodec/dv_profile.c`,
/// `libavcodec/dvdata.c` and the DV 2x4x8 path of `libavcodec/simple_idct.c`.
///
/// Original FFmpeg code is LGPL-2.1-or-later:
/// Copyright (c) 2002 Fabrice Bellard
/// Copyright (c) 2003, 2004 Roman Shaposhnik
/// Copyright (c) 2006 Daniel Maas <dmaas@maasdigital.com>
/// Copyright (c) 2001 Michael Niedermayer <michaelni@gmx.at>.
/// This port keeps the same license and notices. Ported on 2026-12-16.
///
/// Scope: one full DV frame per packet (120000/144000 bytes for DV25,
/// twice for DV50, DV100 sizes), all nine profiles of FFmpeg's
/// `dv_profiles[]`, 8-bit yuv411p/yuv420p/yuv422p output. Error concealment
/// retries are not ported: malformed segments are rejected and counted as
/// errors instead of producing a concealed picture.

///|
pub struct DvFrame {
  width : Int32
  height : Int32
  pix_fmt : String
  log2_chroma_w : Int32
  log2_chroma_h : Int32
  data : Bytes
}

///|
priv struct DvWorkChunk {
  buf_offset : Int
  coords : Array[Int]
}

///|
priv struct DvBlockInfo {
  mut pos : Int
  mut scan_sel : Int
  mut idct_sel : Int
  mut factor_off : Int
  mut partial_count : Int
  mut partial_buf : Int
}

///|
fn DvBlockInfo::new() -> DvBlockInfo {
  {
    pos: 0,
    scan_sel: 0,
    idct_sel: 0,
    factor_off: 0,
    partial_count: 0,
    partial_buf: 0,
  }
}

///|
pub struct DvDecoder {
  priv mut errors : Int
  priv mut prev_profile : DvProfile?
  priv scratch : Array[Int32]
}

///|
pub fn DvDecoder::new() -> DvDecoder {
  { errors: 0, prev_profile: None, scratch: Array::make(64, 0) }
}

///|
pub fn DvDecoder::error_count(self : DvDecoder) -> Int {
  self.errors
}

///|
pub fn DvDecoder::reset(self : DvDecoder) -> Unit {
  self.errors = 0
  self.prev_profile = None
}

///|
let dv_coord_off : Array[Int] = [2, 6, 8, 0, 4]

///|
let dv_coord_shuf1 : Array[Int] = [36, 18, 54, 0, 72]

///|
let dv_coord_shuf2 : Array[Int] = [24, 12, 36, 0, 48]

///|
let dv_coord_shuf3 : Array[Int] = [18, 9, 27, 0, 36]

///|
let dv_coord_l_start : Array[Int] = [0, 4, 9, 13, 18, 22, 27, 31, 36, 40]

///|
let dv_coord_l_start_shuffled : Array[Int] = [9, 4, 13, 0, 18]

///|
let dv_coord_serpent1 : Array[Int] = [
  0, 1, 2, 2, 1, 0, 0, 1, 2, 2, 1, 0, 0, 1, 2, 2, 1, 0, 0, 1, 2, 2, 1, 0,
  0, 1, 2,
]

///|
let dv_coord_serpent2 : Array[Int] = [
  0, 1, 2, 3, 4, 5, 5, 4, 3, 2, 1, 0, 0, 1, 2, 3, 4, 5, 5, 4, 3, 2, 1, 0,
  0, 1, 2, 3, 4, 5,
]

///|
let dv_coord_remap : Array[Int] = [
  0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 2, 0, 3, 10, 0,
  10, 1, 10, 2, 10, 3, 20, 0, 20, 1, 20, 2, 20, 3, 30, 0, 30, 1,
  30, 2, 30, 3, 40, 0, 40, 1, 40, 2, 40, 3, 50, 0, 50, 1, 50, 2,
  50, 3, 60, 0, 60, 1, 60, 2, 60, 3, 70, 0, 70, 1, 70, 2, 70, 3,
  0, 64, 0, 65, 0, 66, 10, 64, 10, 65, 10, 66, 20, 64, 20, 65, 20, 66,
  30, 64, 30, 65, 30, 66, 40, 64, 40, 65, 40, 66, 50, 64, 50, 65, 50, 66,
  60, 64, 60, 65, 60, 66, 70, 64, 70, 65, 70, 66, 0, 67, 20, 67, 40, 67,
  60, 67,
]

///|
fn dv_calc_mb_coordinates(
  d : DvProfile,
  chan : Int,
  seq : Int,
  slot : Int,
) -> Array[Int] {
  let tbl = Array::make(5, 0)
  for m in 0..<5 {
    match d.width {
      1440 => {
        let blk = (chan * 11 + seq) * 27 + slot
        let mut x = 0
        let mut y = 0
        if chan == 0 && seq == 11 {
          x = m * 27 + slot
          if x < 90 {
            y = 0
          } else {
            x = (x - 90) * 2
            y = 67
          }
        } else {
          let i = (4 * chan + blk + dv_coord_off[m]) % 11
          let k = (blk / 11) % 27
          x = dv_coord_shuf1[m] + (chan & 1) * 9 + k % 9
          y = (i * 3 + k / 9) * 2 + (chan >> 1) + 1
        }
        tbl[m] = ((x << 1) | (y << 9)) & 0xffff
      }
      1280 => {
        let blk = (chan * 10 + seq) * 27 + slot
        let i = (4 * chan + seq / 5 + 2 * blk + dv_coord_off[m]) % 10
        let k = (blk / 5) % 27
        let mut x = dv_coord_shuf1[m] + (chan & 1) * 9 + k % 9
        let mut y = (i * 3 + k / 9) * 2 + (chan >> 1) + 4
        if x >= 80 {
          let shift = if y > 59 {
            1
          } else {
            0
          }
          x = dv_coord_remap[y * 2] + ((x - 80) << shift)
          y = dv_coord_remap[y * 2 + 1]
        }
        tbl[m] = ((x << 1) | (y << 9)) & 0xffff
      }
      960 => {
        let blk = (chan * 10 + seq) * 27 + slot
        let i = (4 * chan + seq / 5 + 2 * blk + dv_coord_off[m]) % 10
        let k = (blk / 5) % 27 + (i & 1) * 3
        let x = dv_coord_shuf2[m] + k % 6 + 6 * (chan & 1)
        let y = dv_coord_l_start[i] + k / 6 + 45 * (chan >> 1)
        tbl[m] = ((x << 1) | (y << 9)) & 0xffff
      }
      720 => {
        match d.pix_fmt {
          "yuv422p" => {
            let x = dv_coord_shuf3[m] + slot / 3
            let y = dv_coord_serpent1[slot] +
              ((((seq + dv_coord_off[m]) % d.difseg_size) << 1) + chan) * 3
            tbl[m] = ((x << 1) | (y << 8)) & 0xffff
          }
          "yuv420p" => {
            let x = dv_coord_shuf3[m] + slot / 3
            let y = dv_coord_serpent1[slot] +
              ((seq + dv_coord_off[m]) % d.difseg_size) * 3
            tbl[m] = ((x << 1) | (y << 9)) & 0xffff
          }
          _ => {
            let i = (seq + dv_coord_off[m]) % d.difseg_size
            let k = slot + (if m == 1 || m == 2 {
              3
            } else {
              0
            })
            let x = dv_coord_l_start_shuffled[m] + k / 6
            let mut y = dv_coord_serpent2[k] + i * 6
            if x > 21 {
              y = y * 2 - i * 6
            }
            tbl[m] = ((x << 2) | (y << 8)) & 0xffff
          }
        }
      }
      _ => ()
    }
  }
  tbl
}

///|
fn dv_init_work_chunks(d : DvProfile) -> Array[DvWorkChunk] {
  let chunks : Array[DvWorkChunk] = []
  let mut p = 0
  for c in 0..<d.n_difchan {
    for s in 0..<d.difseg_size {
      p += 6
      for j in 0..<27 {
        if j % 3 == 0 {
          p += 1
        }
        if !(d.is_1080i50() && c != 0 && s == 11) &&
          !(d.is_720p50() && s > 9) {
          let coords = dv_calc_mb_coordinates(d, c, s, j)
          chunks.push({ buf_offset: p, coords })
        }
        p += 5
      }
    }
  }
  chunks
}

///|
fn dv_scale_coeff(level : Int, factor : Int) -> Int32 {
  let p = level.to_int64() * factor.to_int64() + 8192L
  let v = (p >> 14) & 0xffffL
  if v >= 32768L {
    (v - 65536L).to_int()
  } else {
    v.to_int()
  }
}

///|
fn dv_decode_ac(
  gb : DvBits,
  info : DvBlockInfo,
  block : Array[Int32],
  factors : Array[Int],
) -> Bool {
  if info.partial_count > 0 {
    gb.pcount = info.partial_count
    gb.pval = info.partial_buf
    info.partial_count = 0
    info.partial_buf = 0
  }
  let mut pos = info.pos
  let width = dv_rl_table.width
  while true {
    let avail = gb.left()
    if avail <= 0 {
      // The block's fixed bit budget is exhausted mid-code. FFmpeg saves
      // zero pending bits and leaves `pos < 64`; the caller continues from
      // the macroblock/video-segment bit reservoir.
      info.partial_count = 0
      info.partial_buf = 0
      info.pos = pos
      return true
    }
    let e = dv_rl_table.lut[gb.peek(width)]
    let vlen = e & 31
    if vlen == 0 {
      info.pos = pos
      return false
    }
    if vlen > avail {
      info.partial_count = avail
      info.partial_buf = gb.peek(avail)
      gb.consume(avail)
      break
    }
    let run = (e >> 5) & 255
    let level = (e >> 13) - 256
    gb.consume(vlen)
    pos += run
    if pos >= 64 {
      break
    }
    let factor = factors[info.factor_off + pos]
    let scaled = dv_scale_coeff(level, factor)
    let scan = if info.scan_sel == 0 {
      dv_zigzag_direct
    } else {
      dv_zigzag248_direct
    }
    block[scan[pos]] = scaled
  }
  info.pos = pos
  true
}

///|
fn dv_idct_to_scratch(
  dec : DvDecoder,
  block : Array[Int32],
  idct_sel : Int,
) -> Unit {
  if idct_sel == 0 {
    @shared.ff_simple_idct_put_int16_8bit(dec.scratch, 8, block)
  } else {
    @shared.ff_simple_idct248_put_int16_8bit(dec.scratch, 8, block)
  }
}

///|
fn dv_blit_8x8(
  dec : DvDecoder,
  plane : Array[Int32],
  off : Int,
  stride : Int,
) -> Unit {
  for r in 0..<8 {
    for c in 0..<8 {
      plane[off + r * stride + c] = dec.scratch[r * 8 + c]
    }
  }
}

///|
fn dv_idct_put_plane(
  dec : DvDecoder,
  plane : Array[Int32],
  off : Int,
  stride : Int,
  block : Array[Int32],
  idct_sel : Int,
) -> Unit {
  dv_idct_to_scratch(dec, block, idct_sel)
  dv_blit_8x8(dec, plane, off, stride)
}

///|
fn dv_put_block_8x4(
  block : Array[Int32],
  src_off : Int,
  plane : Array[Int32],
  dst_off : Int,
  row_step : Int,
) -> Unit {
  for r in 0..<4 {
    for c in 0..<8 {
      plane[dst_off + r * row_step + c] = @shared.clip_uint8(
        block[src_off + r * 8 + c],
      )
    }
  }
}

///|
fn dv_put_last_row_field_luma(
  blocks : Array[Array[Int32]],
  base : Int,
  plane : Array[Int32],
  y_off : Int,
  stride : Int,
) -> Unit {
  for k in 0..<4 {
    @shared.ff_simple_idct_int16_8bit(blocks[base + k])
  }
  let row_step = stride * 2
  dv_put_block_8x4(blocks[base + 0], 0, plane, y_off, row_step)
  dv_put_block_8x4(blocks[base + 0], 32, plane, y_off + 16, row_step)
  dv_put_block_8x4(blocks[base + 1], 0, plane, y_off + 8, row_step)
  dv_put_block_8x4(blocks[base + 1], 32, plane, y_off + 24, row_step)
  dv_put_block_8x4(blocks[base + 2], 0, plane, y_off + stride, row_step)
  dv_put_block_8x4(blocks[base + 2], 32, plane, y_off + 16 + stride, row_step)
  dv_put_block_8x4(blocks[base + 3], 0, plane, y_off + 8 + stride, row_step)
  dv_put_block_8x4(blocks[base + 3], 32, plane, y_off + 24 + stride, row_step)
}

///|
fn dv_put_last_row_field_chroma(
  blocks : Array[Array[Int32]],
  base : Int,
  plane : Array[Int32],
  dst_off : Int,
  stride : Int,
) -> Unit {
  @shared.ff_simple_idct_int16_8bit(blocks[base + 0])
  @shared.ff_simple_idct_int16_8bit(blocks[base + 1])
  let row_step = stride * 2
  dv_put_block_8x4(blocks[base + 0], 0, plane, dst_off, row_step)
  dv_put_block_8x4(blocks[base + 0], 32, plane, dst_off + 8, row_step)
  dv_put_block_8x4(blocks[base + 1], 0, plane, dst_off + stride, row_step)
  dv_put_block_8x4(
    blocks[base + 1],
    32,
    plane,
    dst_off + 8 + stride,
    row_step,
  )
}

///|
fn dv_calc_mb_xy(
  profile : DvProfile,
  buf : Bytes,
  coord : Int,
) -> (Int, Int) {
  let mb_x = coord & 0xff
  let mut mb_y = coord >> 8
  if profile.height == 720 && (buf[1].to_int() & 0x0c) == 0 {
    mb_y = mb_y - (if mb_y > 17 {
      18
    } else {
      -72
    })
  }
  (mb_x, mb_y)
}

///|
fn DvDecoder::decode_video_segment(
  self : DvDecoder,
  profile : DvProfile,
  chunk : DvWorkChunk,
  buf : Bytes,
  y_plane : Array[Int32],
  u_plane : Array[Int32],
  v_plane : Array[Int32],
  y_stride : Int,
  c_stride : Int,
) -> Bool {
  let bpm = profile.bpm
  let total_blocks = 5 * bpm
  let blocks : Array[Array[Int32]] = Array::makei(
    total_blocks,
    fn(_i : Int) -> Array[Int32] { Array::make(64, 0) },
  )
  let infos : Array[DvBlockInfo] = Array::makei(total_blocks, fn(_i : Int) {
    DvBlockInfo::new()
  })
  let factors = Array::make(total_blocks * 64, 0)
  let is_field_mode = Array::make(5, 0)
  let base_byte = chunk.buf_offset * 80

  // Pass 1: decode each block inside its fixed bit budget and collect the
  // leftover bits of completed blocks into the macroblock reservoir.
  let vs_pb = DvBitWriter::new()
  for mb_index in 0..<5 {
    let mb_byte = base_byte + mb_index * 80
    let quant = buf[mb_byte + 3].to_int() & 0x0f
    let pb = DvBitWriter::new()
    let base_block = mb_index * bpm
    let mut slot_byte = mb_byte + 4
    for j in 0..<bpm {
      let last_index = profile.block_sizes[j]
      let block_idx = base_block + j
      let info = infos[block_idx]
      let block = blocks[block_idx]
      let gb = DvBits::new(buf, slot_byte * 8, last_index)
      let dc = gb.get_sbits(9)
      let dct_mode = gb.get_bits(1)
      let class1 = gb.get_bits(2)
      info.factor_off = block_idx * 64
      info.pos = 0
      info.partial_count = 0
      info.partial_buf = 0
      if profile.is_hd() {
        info.idct_sel = 0
        info.scan_sel = 0
        if j == 0 && dct_mode != 0 {
          is_field_mode[mb_index] = 1
        }
        let iw = if j >= 4 {
          if profile.height == 720 {
            dv_iweight_720_c
          } else {
            dv_iweight_1080_c
          }
        } else if profile.height == 720 {
          dv_iweight_720_y
        } else {
          dv_iweight_1080_y
        }
        let qmul = dv100_qstep[quant] << (class1 + 9)
        for pos in 0..<64 {
          factors[info.factor_off + pos] = qmul * iw[pos]
        }
      } else {
        info.idct_sel = if dct_mode != 0 {
          1
        } else {
          0
        }
        info.scan_sel = dct_mode
        let qindex = quant + dv_quant_offset[class1]
        let iw = if dct_mode != 0 {
          dv_iweight_248
        } else {
          dv_iweight_88
        }
        let extra = if class1 == 3 {
          1
        } else {
          0
        }
        for pos in 0..<64 {
          let area = if pos < dv_quant_areas[0] {
            0
          } else if pos < dv_quant_areas[1] {
            1
          } else if pos < dv_quant_areas[2] {
            2
          } else {
            3
          }
          let shift = dv_quant_shifts[qindex * 4 + area] + 1 + extra
          factors[info.factor_off + pos] = iw[pos] << shift
        }
      }
      block[0] = dc * 4 + 1024
      slot_byte += last_index / 8
      if !dv_decode_ac(gb, info, block, factors) {
        return false
      }
      if info.pos >= 64 {
        gb.copy_remaining_to(pb)
      }
      if info.pos >= 64 && info.pos < 127 {
        return false
      }
    }

    // Pass 2: resume incomplete blocks from the macroblock reservoir.
    let gb2 = pb.to_bits()
    let mut j = 0
    while j < bpm {
      let block_idx = base_block + j
      let info = infos[block_idx]
      if info.pos < 64 && gb2.left() > 0 {
        if !dv_decode_ac(gb2, info, blocks[block_idx], factors) {
          return false
        }
        if info.pos < 64 {
          break
        }
        if info.pos < 127 {
          return false
        }
      }
      j += 1
    }
    if j >= bpm {
      gb2.copy_remaining_to(vs_pb)
    }
  }

  // Pass 3: complete the remaining blocks from the video-segment reservoir.
  let gb3 = vs_pb.to_bits()
  for mb_index in 0..<5 {
    let base_block = mb_index * bpm
    for j in 0..<bpm {
      let block_idx = base_block + j
      let info = infos[block_idx]
      if info.pos < 64 && gb3.left() > 0 {
        if !dv_decode_ac(gb3, info, blocks[block_idx], factors) {
          return false
        }
      }
      if info.pos >= 64 && info.pos < 127 {
        return false
      }
      if info.pos < 64 {
        return false
      }
    }
  }

  // Compute IDCTs and place the blocks into the output picture.
  for mb_index in 0..<5 {
    let base_block = mb_index * bpm
    let (mb_x, mb_y) = dv_calc_mb_xy(
      profile,
      buf,
      chunk.coords[mb_index],
    )
    let field_mode = is_field_mode[mb_index]
    let y_stride_mb = if profile.pix_fmt == "yuv420p" ||
      (profile.pix_fmt == "yuv411p" && mb_x >= 88) ||
      (profile.height >= 720 && mb_y != 134) {
      if field_mode == 0 {
        y_stride << 3
      } else {
        y_stride
      }
    } else {
      16
    }
    let y_off = (mb_y * y_stride + mb_x) << 3
    if mb_y == 134 && field_mode != 0 {
      dv_put_last_row_field_luma(
        blocks,
        base_block,
        y_plane,
        y_off,
        y_stride,
      )
    } else {
      let linesize = if field_mode == 0 {
        y_stride
      } else {
        y_stride * 2
      }
      dv_idct_put_plane(
        self,
        y_plane,
        y_off,
        linesize,
        blocks[base_block + 0],
        infos[base_block + 0].idct_sel,
      )
      if profile.video_stype == 4 {
        dv_idct_put_plane(
          self,
          y_plane,
          y_off + 8,
          linesize,
          blocks[base_block + 2],
          infos[base_block + 2].idct_sel,
        )
      } else {
        dv_idct_put_plane(
          self,
          y_plane,
          y_off + 8,
          linesize,
          blocks[base_block + 1],
          infos[base_block + 1].idct_sel,
        )
        dv_idct_put_plane(
          self,
          y_plane,
          y_off + y_stride_mb,
          linesize,
          blocks[base_block + 2],
          infos[base_block + 2].idct_sel,
        )
        dv_idct_put_plane(
          self,
          y_plane,
          y_off + 8 + y_stride_mb,
          linesize,
          blocks[base_block + 3],
          infos[base_block + 3].idct_sel,
        )
      }
    }

    let cvb_shift = if profile.pix_fmt == "yuv420p" {
      1
    } else {
      0
    }
    let c_h_shift = if profile.pix_fmt == "yuv411p" {
      2
    } else {
      1
    }
    let c_offset = (((mb_y >> cvb_shift) * c_stride + (mb_x >> c_h_shift)) <<
      3)
    let mut cblock = base_block + 4
    for plane_sel in 0..<2 {
      let plane = if plane_sel == 0 {
        v_plane
      } else {
        u_plane
      }
      if profile.pix_fmt == "yuv411p" && mb_x >= 88 {
        dv_idct_to_scratch(
          self,
          blocks[cblock],
          infos[cblock].idct_sel,
        )
        for y in 0..<8 {
          let top = c_offset + y * c_stride
          let bottom = top + (c_stride << 3)
          for x in 0..<4 {
            plane[top + x] = self.scratch[y * 8 + x]
            plane[bottom + x] = self.scratch[y * 8 + 4 + x]
          }
        }
        cblock += 1
      } else {
        let y_stride_c = if mb_y == 134 {
          8
        } else if field_mode == 0 {
          c_stride << 3
        } else {
          c_stride
        }
        if mb_y == 134 && field_mode != 0 {
          dv_put_last_row_field_chroma(
            blocks,
            cblock,
            plane,
            c_offset,
            c_stride,
          )
          cblock += 2
        } else {
          let linesize = if field_mode == 0 {
            c_stride
          } else {
            c_stride * 2
          }
          dv_idct_put_plane(
            self,
            plane,
            c_offset,
            linesize,
            blocks[cblock],
            infos[cblock].idct_sel,
          )
          cblock += 1
          if bpm == 8 {
            dv_idct_put_plane(
              self,
              plane,
              c_offset + y_stride_c,
              linesize,
              blocks[cblock],
              infos[cblock].idct_sel,
            )
            cblock += 1
          }
        }
      }
    }
  }
  true
}

///|
fn dv_pack_frame(
  profile : DvProfile,
  y_plane : Array[Int32],
  u_plane : Array[Int32],
  v_plane : Array[Int32],
  y_stride : Int,
  c_stride : Int,
) -> Bytes {
  let w = profile.width
  let h = profile.height
  let cw = w >> profile.log2_chroma_w
  let ch = h >> profile.log2_chroma_h
  let y_len = w * h
  let c_len = cw * ch
  let out = Array::make(y_len + 2 * c_len, b'\x00')
  for y in 0..<h {
    for x in 0..<w {
      out[y * w + x] = y_plane[y * y_stride + x].to_byte()
    }
  }
  let u_off = y_len
  let v_off = y_len + c_len
  for y in 0..<ch {
    for x in 0..<cw {
      out[u_off + y * cw + x] = u_plane[y * c_stride + x].to_byte()
      out[v_off + y * cw + x] = v_plane[y * c_stride + x].to_byte()
    }
  }
  Bytes::from_array(out)
}

///|
pub fn DvDecoder::decode(self : DvDecoder, data : Bytes) -> Array[DvFrame] {
  let out : Array[DvFrame] = []
  let profile = match dv_frame_profile(self.prev_profile, data, data.length()) {
    Some(p) => p
    None => {
      self.errors += 1
      return out
    }
  }
  if data.length() < profile.frame_size {
    self.errors += 1
    return out
  }
  self.prev_profile = Some(profile)
  let chunks = dv_init_work_chunks(profile)
  let w = profile.width
  let h = profile.height
  let cw = w >> profile.log2_chroma_w
  let ch = h >> profile.log2_chroma_h
  let pad_rows = 32
  let y_plane = Array::make(w * (h + pad_rows), 0)
  let u_plane = Array::make(cw * (ch + pad_rows), 0)
  let v_plane = Array::make(cw * (ch + pad_rows), 0)
  for chunk in chunks {
    if !self.decode_video_segment(
      profile,
      chunk,
      data,
      y_plane,
      u_plane,
      v_plane,
      w,
      cw,
    ) {
      self.errors += 1
      return out
    }
  }
  let bytes = dv_pack_frame(profile, y_plane, u_plane, v_plane, w, cw)
  out.push({
    width: w,
    height: h,
    pix_fmt: profile.pix_fmt,
    log2_chroma_w: profile.log2_chroma_w,
    log2_chroma_h: profile.log2_chroma_h,
    data: bytes,
  })
  out
}
