///|
/// JPEG 2000, part 1, the second half of the decoder: the packet headers
/// (tier-2), the code-blocks (tier-1), the dequantization, the multiple
/// component transform and the writing of the picture, as in
/// `jpeg2000dec.c` and `jpeg2000dsp.c` of libavcodec.
///
/// Copyright (c) 2007 Kamil Nowosad
/// Copyright (c) 2013 Nicolas Bertrand <nicoinattendu@gmail.com>
/// Ported to MoonBit on 2026-12-06. Licensed under LGPL-2.1-or-later.
/// See COPYING.LGPLv2.1. The code is distributed without warranty.
/// Moved to the restricted decoder package on 2026-12-08.

///|
let vsc_mask : Int = (t1_sig_s | t1_sig_sw | t1_sig_se | t1_sgn_s) ^ -1

///|
fn j2k_new_component() -> J2kComponent {
  J2kComponent::{
    reslevel: [],
    dwt: j2k_dwt_init(0, 0, 0, 0, 0),
    f_data: [],
    i_data: [],
    coord: [0, 0, 0, 0],
    coord_o: [0, 0, 0, 0],
    roi_shift: 0,
  }
}

///|
/// `init_band_stepsize`: the quantization step of a subband, as a single
/// precision value and as a 15-bit fixed point number.
fn j2k_init_band_stepsize(
  bandno : Int,
  gbandno : Int,
  reslevelno : Int,
  cbps : Int,
  codsty : J2kCodingStyle,
  qntsty : J2kQuantStyle,
) -> (Double, Int) {
  let mut f = 1.0
  if qntsty.quantsty == 1 || qntsty.quantsty == 2 {
    // delta_b = 2 ^ (R_b - expn_b) * (1 + mant_b / 2 ^ 11)
    f = j2k_exp2fi(cbps - qntsty.expn[gbandno])
    f = j2k_f32(f * (qntsty.mant[gbandno].to_double() / 2048.0 + 1.0))
  } else if qntsty.quantsty != 0 {
    f = 0.0
  }
  if codsty.transform != dwt53 {
    // the scaling of the 9/7 synthesis
    let n = bandno + (if reslevelno > 0 { 1 } else { 0 })
    let lband = if n == 1 || n == 2 {
      f = f32_mul(f, f32_mul(f_lftg_x, 2.0))
      1
    } else if n == 3 {
      f = f32_mul(f, f32_mul(f32_mul(f_lftg_x, f_lftg_x), 4.0))
      0
    } else {
      0
    }
    f = j2k_f32(
      f * @math.pow(
        f_lftg_k,
        (2 * (codsty.nreslevels2decode - reslevelno) + lband - 2).to_double(),
      ),
    )
  }
  if f > 65535.0 {
    f = 0.0
  }
  (f, @math.floor(f32_mul(f, 32768.0)).to_int())
}

///|
/// `init_prec`: one precinct of a subband with its code-blocks and their two
/// tag trees. `prev` is the coordinate of the resolution level below.
fn j2k_init_prec(
  band_coord : Array[Int],
  log2_cblk_width : Int,
  log2_cblk_height : Int,
  rl_coord : Array[Int],
  num_px : Int,
  log2_prec_width : Int,
  log2_prec_height : Int,
  precno : Int,
  log2_band_prec_width : Int,
  log2_band_prec_height : Int,
  bandno : Int,
  reslevelno : Int,
  prev : Array[Int],
) -> J2kPrec {
  let coord = [0, 0, 0, 0]
  coord[0] = ((rl_coord[0] >> log2_prec_width) + precno % num_px) <<
    log2_band_prec_width
  coord[2] = ((rl_coord[2] >> log2_prec_height) + precno / num_px) <<
    log2_band_prec_height
  coord[1] = coord[0] + (1 << log2_band_prec_width)
  coord[0] = j2k_max(coord[0], band_coord[0])
  coord[1] = j2k_min(coord[1], band_coord[1])
  coord[3] = coord[2] + (1 << log2_band_prec_height)
  coord[2] = j2k_max(coord[2], band_coord[2])
  coord[3] = j2k_min(coord[3], band_coord[3])
  let nbw = j2k_ceildivpow2(coord[1], log2_cblk_width) -
    (coord[0] >> log2_cblk_width)
  let nbh = j2k_ceildivpow2(coord[3], log2_cblk_height) -
    (coord[2] >> log2_cblk_height)

  // the position of the subband moves the code-blocks into the component
  let shift = bandno + (if reslevelno > 0 { 1 } else { 0 })
  let cblk : Array[J2kCblk] = []
  for cblkno in 0..<(nbw * nbh) {
    let cx0 = (((coord[0] >> log2_cblk_width) << log2_cblk_width) +
      ((cblkno % nbw) << log2_cblk_width))
    let cy0 = (((coord[2] >> log2_cblk_height) << log2_cblk_height) +
      ((cblkno / nbw) << log2_cblk_height))
    let cc = [
      j2k_max(cx0, coord[0]),
      j2k_min(cx0 + (1 << log2_cblk_width), coord[1]),
      j2k_max(cy0, coord[2]),
      j2k_min(cy0 + (1 << log2_cblk_height), coord[3]),
    ]
    if (shift & 1) != 0 {
      cc[0] = cc[0] + prev[1] - prev[0]
      cc[1] = cc[1] + prev[1] - prev[0]
    }
    if (shift & 2) != 0 {
      cc[2] = cc[2] + prev[3] - prev[2]
      cc[3] = cc[3] + prev[3] - prev[2]
    }
    cblk.push(j2k_new_cblk(cc))
  }
  J2kPrec::{
    nb_codeblocks_width: nbw,
    nb_codeblocks_height: nbh,
    zerobits: j2k_tag_tree_init(nbw, nbh),
    cblkincl: j2k_tag_tree_init(nbw, nbh),
    cblk,
    decoded_layers: 0,
  }
}

///|
fn j2k_min(a : Int, b : Int) -> Int {
  if a < b {
    a
  } else {
    b
  }
}

///|
/// `init_band`: one subband of a resolution level with its precincts.
fn j2k_init_band(
  bandno : Int,
  gbandno : Int,
  reslevelno : Int,
  coord_o : Array[Int],
  rl_coord : Array[Int],
  num_px : Int,
  num_py : Int,
  log2_prec_width : Int,
  log2_prec_height : Int,
  codsty : J2kCodingStyle,
  qntsty : J2kQuantStyle,
  cbps : Int,
  prev : Array[Int],
) -> J2kBand {
  let declvl = codsty.nreslevels - reslevelno
  let coord = [0, 0, 0, 0]
  let mut log2_band_prec_width = 0
  let mut log2_band_prec_height = 0
  let mut log2_cblk_width = 0
  let mut log2_cblk_height = 0
  if reslevelno == 0 {
    // only one band, x0_b = y0_b = 0
    for i in 0..<(2) {
      for j in 0..<(2) {
        coord[2 * i + j] = j2k_ceildivpow2(coord_o[2 * i + j], declvl - 1)
      }
    }
    log2_band_prec_width = log2_prec_width
    log2_band_prec_height = log2_prec_height
    log2_cblk_width = j2k_min(codsty.log2_cblk_width, log2_prec_width)
    log2_cblk_height = j2k_min(codsty.log2_cblk_height, log2_prec_height)
  } else {
    // three bands, x0_b = 1 y0_b = 0; x0_b = 0 y0_b = 1; x0_b = y0_b = 1
    for i in 0..<(2) {
      for j in 0..<(2) {
        coord[2 * i + j] = j2k_ceildivpow2(
          coord_o[2 * i + j] - (((bandno + 1) >> i) & 1) * (1 << (declvl - 1)),
          declvl,
        )
      }
    }
    log2_cblk_width = j2k_min(codsty.log2_cblk_width, log2_prec_width - 1)
    log2_cblk_height = j2k_min(codsty.log2_cblk_height, log2_prec_height - 1)
    log2_band_prec_width = log2_prec_width - 1
    log2_band_prec_height = log2_prec_height - 1
  }
  let (f_stepsize, i_stepsize) = j2k_init_band_stepsize(
    bandno, gbandno, reslevelno, cbps, codsty, qntsty,
  )
  let band_coord = coord.copy()
  let prec : Array[J2kPrec] = []
  for precno in 0..<(num_px * num_py) {
    prec.push(
      j2k_init_prec(
        band_coord, log2_cblk_width, log2_cblk_height, rl_coord, num_px,
        log2_prec_width, log2_prec_height, precno, log2_band_prec_width,
        log2_band_prec_height, bandno, reslevelno, prev,
      ),
    )
  }
  J2kBand::{
    coord: band_coord,
    i_stepsize,
    f_stepsize,
    prec,
  }
}

///|
/// `ff_jpeg2000_init_component`: the resolution levels, subbands, precincts
/// and code-blocks of a tile component, and its coefficient buffer.
fn j2k_init_component(
  tile_coord : Array[Int],
  codsty : J2kCodingStyle,
  qntsty : J2kQuantStyle,
  cbps : Int,
  cdx : Int,
  cdy : Int,
  roi_shift : Int,
) -> J2kComponent raise {
  if codsty.nreslevels2decode <= 0 {
    raise Jpeg2000Failure("nreslevels2decode invalid or uninitialized")
  }
  let coord_o = [
    j2k_ceildiv(tile_coord[0], cdx),
    j2k_ceildiv(tile_coord[1], cdx),
    j2k_ceildiv(tile_coord[2], cdy),
    j2k_ceildiv(tile_coord[3], cdy),
  ]
  let coord = coord_o.copy()
  let dwt = j2k_dwt_init(
    coord_o[0],
    coord_o[2],
    coord_o[1],
    coord_o[3],
    codsty.nreslevels2decode - 1,
  )
  let w = coord[1] - coord[0]
  let h = coord[3] - coord[2]
  if w <= 0 || h <= 0 || w.to_int64() * h.to_int64() > 0x7fffffffL {
    raise Jpeg2000Failure("Invalid data")
  }
  if w > 32768 || h > 32768 {
    raise Jpeg2000Failure("PATCHWELCOME: component size too large")
  }
  let csize = w * h
  let f_data = if codsty.transform == dwt97 {
    Array::make(csize + 16, 0.0)
  } else {
    []
  }
  let i_data = if codsty.transform != dwt97 {
    Array::make(csize + 16, 0)
  } else {
    []
  }
  let reslevel : Array[J2kResLevel] = []
  let mut gbandno = 0
  for reslevelno in 0..<(codsty.nreslevels) {
    let declvl = codsty.nreslevels - reslevelno
    let rl_coord = [
      j2k_ceildivpow2(coord_o[0], declvl - 1),
      j2k_ceildivpow2(coord_o[1], declvl - 1),
      j2k_ceildivpow2(coord_o[2], declvl - 1),
      j2k_ceildivpow2(coord_o[3], declvl - 1),
    ]
    let log2_prec_width = codsty.log2_prec_widths[reslevelno]
    let log2_prec_height = codsty.log2_prec_heights[reslevelno]
    let nbands = if reslevelno == 0 { 1 } else { 3 }
    let num_px = if rl_coord[1] == rl_coord[0] {
      0
    } else {
      j2k_ceildivpow2(rl_coord[1], log2_prec_width) -
      (rl_coord[0] >> log2_prec_width)
    }
    let num_py = if rl_coord[3] == rl_coord[2] {
      0
    } else {
      j2k_ceildivpow2(rl_coord[3], log2_prec_height) -
      (rl_coord[2] >> log2_prec_height)
    }

    // the code-blocks of the higher subbands move by the size of the
    // resolution level below
    let prev = if reslevelno > 0 {
      reslevel[reslevelno - 1].coord
    } else {
      [0, 0, 0, 0]
    }
    let band : Array[J2kBand] = []
    for bandno in 0..<(nbands) {
      band.push(
        j2k_init_band(
          bandno, gbandno, reslevelno, coord_o, rl_coord, num_px, num_py,
          log2_prec_width, log2_prec_height, codsty, qntsty, cbps, prev,
        ),
      )
      gbandno = gbandno + 1
    }
    reslevel.push(
      J2kResLevel::{
        nbands,
        coord: rl_coord,
        num_precincts_x: num_px,
        num_precincts_y: num_py,
        log2_prec_width,
        log2_prec_height,
        band,
      },
    )
  }
  J2kComponent::{
    reslevel,
    dwt,
    f_data,
    i_data,
    coord,
    coord_o,
    roi_shift,
  }
}

///|
/// `getnpasses`: the number of coding passes a code-block gets in a packet.
fn J2kDec::getnpasses(self : J2kDec) -> Int {
  if self.get_bits(1) == 0 {
    return 1
  }
  if self.get_bits(1) == 0 {
    return 2
  }
  let num = self.get_bits(2)
  if num != 3 {
    return 3 + num
  }
  let num = self.get_bits(5)
  if num != 31 {
    return 6 + num
  }
  37 + self.get_bits(7)
}

///|
/// `getlblockinc`: the number of ones before the first zero.
fn J2kDec::getlblockinc(self : J2kDec) -> Int {
  let mut res = 0
  while self.get_bits(1) != 0 {
    res = res + 1
  }
  res
}

///|
/// `select_header`: the packet header of a tile-part with packed headers
/// (`PPM`) is read from its own stream. The (maybe next) tile-part index.
fn J2kDec::select_header(self : J2kDec, tile : J2kTile, tp_index : Int) -> Int {
  let mut tp_index = tp_index
  self.g = tile.tile_part[tp_index].header_tpg.copy()
  if self.g.left() == 0 && self.bit_index == 8 {
    if tp_index < 31 {
      tp_index = tp_index + 1
      self.g = tile.tile_part[tp_index].tpg.copy()
    }
  }
  tp_index
}

///|
/// `select_stream`: the packet bodies are read from the tile-part `tp_index`,
/// or the next one holding anything; a `SOP` marker is skipped.
fn J2kDec::select_stream(
  self : J2kDec,
  tile : J2kTile,
  tp_index : Int,
  codsty : J2kCodingStyle,
) -> Int {
  let mut tp_index = tp_index
  self.g = tile.tile_part[tp_index].tpg.copy()
  // a tile-part may hold only a SOD marker, neither packet headers nor data
  let mut is_end = self.g.left() == 0 && self.bit_index == 8
  while is_end {
    if tp_index < 31 {
      tp_index = tp_index + 1
      self.g = tile.tile_part[tp_index].tpg.copy()
      is_end = self.g.left() == 0 && self.bit_index == 8
    } else {
      is_end = false
    }
  }
  if (codsty.csty & csty_sop) != 0 {
    if self.g.peek_be32() == j2k_sop_fixed_bytes {
      self.g.skip(6)
    }
  }
  tp_index
}

///|
/// `needs_termination`: whether the coding pass `passno` ends a terminated
/// segment, 2 when the segment behind it is coded in raw mode.
fn j2k_needs_termination(style : Int, passno : Int) -> Int {
  if (style & cblk_bypass) != 0 {
    let ty = passno % 3
    let p = passno / 3
    if ty == 0 && p > 2 {
      return 2
    }
    if ty == 2 && p > 2 {
      return 1
    }
    if (style & cblk_termall) != 0 {
      return if p > 2 { 2 } else { 1 }
    }
  }
  if (style & cblk_termall) != 0 {
    return 1
  }
  0
}

///|
/// `jpeg2000_decode_packet`: the packet of layer `layno` of precinct
/// `precno` of a resolution level: its header, then the bodies of its
/// code-blocks. `expn_off` is where the exponents of the resolution level
/// start in `qntsty.expn`. The tile-part index the reading stopped at.
fn J2kDec::decode_packet(
  self : J2kDec,
  tile : J2kTile,
  tp_index : Int,
  codsty : J2kCodingStyle,
  rlevel : J2kResLevel,
  precno : Int,
  layno : Int,
  qntsty : J2kQuantStyle,
  expn_off : Int,
) -> Int raise {
  if layno < rlevel.band[0].prec[precno].decoded_layers {
    return tp_index
  }
  rlevel.band[0].prec[precno].decoded_layers = layno + 1
  let numgbits = qntsty.nguardbits
  let mut tp_index = tp_index


  // select stream to read from
  if self.has_ppm {
    tp_index = self.select_header(tile, tp_index)
  } else if tile.has_ppt {
    self.g = tile.packed_headers_stream.copy()
  } else {
    tp_index = self.select_stream(tile, tp_index, codsty)
  }
  if self.get_bits(1) == 0 {
    // the packet is empty
    self.flush()
    if (codsty.csty & csty_eph) != 0 && self.g.peek_be16() == m_eph {
      self.g.skip(2)
    }
    if self.has_ppm {
      tile.tile_part[tp_index].header_tpg = self.g.copy()
      tp_index = self.select_stream(tile, tp_index, codsty)
    } else if tile.has_ppt {
      tile.packed_headers_stream = self.g.copy()
      tp_index = self.select_stream(tile, tp_index, codsty)
    }
    tile.tile_part[tp_index].tpg = self.g.copy()
    return tp_index
  }
  let tile_roi_shift = tile.comp[0].roi_shift
  for bandno in 0..<(rlevel.nbands) {
    let band = rlevel.band[bandno]
    let prec = band.prec[precno]
    if band.coord[0] == band.coord[1] || band.coord[2] == band.coord[3] {
      continue
    }
    let nb_code_blocks = prec.nb_codeblocks_height * prec.nb_codeblocks_width
    for cblkno in 0..<(nb_code_blocks) {
      let cblk = prec.cblk[cblkno]
      let mut incl = false
      if !cblk.incl {
        cblk.modes = codsty.cblk_style
        let mut inc = false
        if layno > 0 {
          inc = self.tag_tree_decode(prec.cblkincl, cblkno, 1) == 0
        }
        inc = self.tag_tree_decode(prec.cblkincl, cblkno, layno + 1) == layno
        if inc {
          let zbp = self.tag_tree_decode(prec.zerobits, cblkno, 100)
          let v = qntsty.expn[expn_off + bandno] +
            numgbits -
            1 -
            (zbp - tile_roi_shift)
          if v < 0 || v > 30 {
            raise Jpeg2000Failure("nonzerobits invalid or unsupported")
          }
          cblk.incl = true
          cblk.nonzerobits = v
          cblk.lblock = 3
        }
        incl = inc
      } else {
        incl = self.get_bits(1) != 0
      }
      if !incl {
        // this code-block has no contribution to the current packet
        continue
      }
      let mut newpasses = self.getnpasses()
      if cblk.npasses + newpasses >= max_passes {
        raise Jpeg2000Failure("PATCHWELCOME: Too many passes")
      }
      let llen = self.getlblockinc()
      if cblk.lblock + llen + j2k_log2(newpasses) > 16 {
        raise Jpeg2000Failure("PATCHWELCOME: Block with length beyond 16 bits")
      }
      let lengthinc = Array::make(newpasses, 0)
      let mut nb_lengthinc = 0
      let data_start = Array::make(cblk.nb_terminations + newpasses + 1, 0)
      for i in 0..<(cblk.nb_terminations + 1) {
        data_start[i] = cblk.data_start[i]
      }
      cblk.data_start = data_start
      cblk.lblock = cblk.lblock + llen

      // count the terminations of the new passes
      let mut nb_terminationsinc = 0
      let mut newpasses_copy = newpasses
      let mut npasses_copy = cblk.npasses
      while newpasses_copy > 0 {
        let mut newpasses1 = 0
        while newpasses1 < newpasses_copy {
          newpasses1 = newpasses1 + 1
          if j2k_needs_termination(codsty.cblk_style, npasses_copy + newpasses1 - 1) !=
            0 {
            nb_terminationsinc = nb_terminationsinc + 1
            break
          }
        }
        npasses_copy = npasses_copy + newpasses1
        newpasses_copy = newpasses_copy - newpasses1
      }
      cblk.nb_terminationsinc = nb_terminationsinc

      let mut bits_to_read = 0
      let mut segment_passes = 0
      let mut next_segment_passes = 0
      let mut segment_bytes = 0
      let mut bypass_term_threshold = 0
      let modes = cblk.modes
      if (modes & (cblk_termall | cblk_bypass)) == 0 {
        // common case: only one segment
        bits_to_read = cblk.lblock + j2k_log2(newpasses)
        segment_bytes = self.get_bits(bits_to_read)
        segment_passes = newpasses
      } else if (modes & cblk_termall) != 0 {
        // restart mode
        bits_to_read = cblk.lblock
        segment_bytes = self.get_bits(bits_to_read)
        segment_passes = 1
        next_segment_passes = 1
      } else {
        // bypass mode
        bypass_term_threshold = 10
        if cblk.npasses < bypass_term_threshold {
          // 1 to 10 uninterrupted passes before the first raw SigProp
          segment_passes = j2k_min(bypass_term_threshold - cblk.npasses, newpasses)
          while (2 << bits_to_read) <= segment_passes {
            bits_to_read = bits_to_read + 1
          }
          next_segment_passes = 2
        } else if (cblk.npasses - bypass_term_threshold) % 3 < 2 {
          // a raw SigProp or a raw MagRef pass
          segment_passes = if newpasses > 1 {
            2 - (cblk.npasses - bypass_term_threshold) % 3
          } else {
            1
          }
          bits_to_read = j2k_log2(segment_passes)
          next_segment_passes = 1
        } else {
          // an isolated Cleanup pass before a raw SigProp pass
          segment_passes = 1
          next_segment_passes = 2
        }
        bits_to_read = bits_to_read + cblk.lblock
        segment_bytes = self.get_bits(bits_to_read)
      }

      // update npasses and write length information
      cblk.npasses = cblk.npasses + segment_passes
      lengthinc[nb_lengthinc] = segment_bytes & 0xffff
      nb_lengthinc = nb_lengthinc + 1
      newpasses = newpasses - segment_passes
      while newpasses > 0 {
        if bypass_term_threshold != 0 {
          segment_passes = if newpasses > 1 { next_segment_passes } else { 1 }
          next_segment_passes = 3 - next_segment_passes
          bits_to_read = cblk.lblock + j2k_log2(segment_passes)
        } else {
          segment_passes = 1
          bits_to_read = cblk.lblock
        }
        segment_bytes = self.get_bits(bits_to_read)
        newpasses = newpasses - segment_passes
        cblk.npasses = cblk.npasses + segment_passes
        lengthinc[nb_lengthinc] = segment_bytes & 0xffff
        nb_lengthinc = nb_lengthinc + 1
      }
      cblk.lengthinc = lengthinc.copy()
      cblk.nb_lengthinc = nb_lengthinc
    }
  }
  self.flush()
  if (codsty.csty & csty_eph) != 0 && self.g.peek_be16() == m_eph {
    self.g.skip(2)
  }

  // save the state of the header stream
  if self.has_ppm {
    tile.tile_part[tp_index].header_tpg = self.g.copy()
    tp_index = self.select_stream(tile, tp_index, codsty)
  } else if tile.has_ppt {
    tile.packed_headers_stream = self.g.copy()
    tp_index = self.select_stream(tile, tp_index, codsty)
  }
  for bandno in 0..<(rlevel.nbands) {
    let prec = rlevel.band[bandno].prec[precno]
    let nb_code_blocks = prec.nb_codeblocks_height * prec.nb_codeblocks_width
    for cblkno in 0..<(nb_code_blocks) {
      let cblk = prec.cblk[cblkno]
      if cblk.nb_lengthinc == 0 {
        continue
      }
      for cwsno in 0..<(cblk.nb_lengthinc) {
        let inc = cblk.lengthinc[cwsno]
        if self.g.left() < inc {
          raise Jpeg2000Failure("Block length too large")
        }

        // the four zero bytes behind the data give way to the new segment
        for _k in 0..<(4) {
          ignore(cblk.data.pop())
        }
        for _k in 0..<(inc) {
          cblk.data.push(self.g.byte())
        }
        cblk.length = cblk.length + inc
        for _k in 0..<(4) {
          cblk.data.push(b'\x00')
        }
        cblk.lengthinc[cwsno] = 0
        if cblk.nb_terminationsinc > 0 {
          cblk.nb_terminationsinc = cblk.nb_terminationsinc - 1
          cblk.nb_terminations = cblk.nb_terminations + 1
          cblk.data[cblk.length] = 0xff
          cblk.data[cblk.length + 1] = 0xff
          cblk.length = cblk.length + 2
          cblk.data_start[cblk.nb_terminations] = cblk.length
        }
      }
      cblk.lengthinc = []
      cblk.nb_lengthinc = 0
    }
  }

  // save the state of the stream
  tile.tile_part[tp_index].tpg = self.g.copy()
  tp_index
}

///|
/// `jpeg2000_decode_packets_po_iteration`: every packet of a run of the
/// progression order `prog`, from resolution level `rs` to `re`, component
/// `cs` to `ce`, up to layer `lye`. The tile-part index the reading stopped
/// at.
fn J2kDec::packets_po_iteration(
  self : J2kDec,
  tile : J2kTile,
  rs : Int,
  cs : Int,
  lye : Int,
  re : Int,
  ce : Int,
  prog : Int,
  tp_index : Int,
) -> Int raise {
  let mut tp_index = tp_index
  match prog {
    _ if prog == pgod_rlcp =>
      // resolution level, layer, component, position
      {
      for reslevelno in rs..<(re) {
        for layno in 0..<(lye) {
          for compno in cs..<(ce) {
            let codsty = tile.codsty[compno]
            if reslevelno < codsty.nreslevels {
              let rlevel = tile.comp[compno].reslevel[reslevelno]
              for precno in 0..<(rlevel.num_precincts_x * rlevel.num_precincts_y) {
                tp_index = self.decode_packet(
                  tile, tp_index, codsty, rlevel, precno, layno,
                  tile.qntsty[compno],
                  if reslevelno > 0 { 3 * (reslevelno - 1) + 1 } else { 0 },
                )
              }
            }
          }
        }
      }
      }
    _ if prog == pgod_lrcp =>
      // layer, resolution level, component, position
      {
      for layno in 0..<(lye) {
        for reslevelno in rs..<(re) {
          for compno in cs..<(ce) {
            let codsty = tile.codsty[compno]
            if reslevelno < codsty.nreslevels {
              let rlevel = tile.comp[compno].reslevel[reslevelno]
              for precno in 0..<(rlevel.num_precincts_x * rlevel.num_precincts_y) {
                tp_index = self.decode_packet(
                  tile, tp_index, codsty, rlevel, precno, layno,
                  tile.qntsty[compno],
                  if reslevelno > 0 { 3 * (reslevelno - 1) + 1 } else { 0 },
                )
              }
            }
          }
        }
      }
      }
    _ if prog == pgod_cprl =>
      // component, position, resolution level, layer
      {
      for compno in cs..<(ce) {
        let comp = tile.comp[compno]
        let codsty = tile.codsty[compno]
        let qntsty = tile.qntsty[compno]
        let mut step_x = 32
        let mut step_y = 32
        if rs >= j2k_min(codsty.nreslevels, re) {
          continue
        }
        for reslevelno in rs..<(j2k_min(codsty.nreslevels, re)) {
          let reducedresno = codsty.nreslevels - 1 - reslevelno
          let rlevel = comp.reslevel[reslevelno]
          step_x = j2k_min(step_x, rlevel.log2_prec_width + reducedresno)
          step_y = j2k_min(step_y, rlevel.log2_prec_height + reducedresno)
        }
        if step_x >= 31 || step_y >= 31 {
          raise Jpeg2000Failure("PATCHWELCOME: CPRL with large step")
        }
        step_x = 1 << step_x
        step_y = 1 << step_y
        let mut y = tile.coord[2]
        while y < tile.coord[3] {
          let mut x = tile.coord[0]
          while x < tile.coord[1] {
            for reslevelno in rs..<(j2k_min(codsty.nreslevels, re)) {
              let reducedresno = codsty.nreslevels - 1 - reslevelno
              let rlevel = comp.reslevel[reslevelno]
              let xc = x / self.cdx[compno]
              let yc = y / self.cdy[compno]
              if (yc.to_int64() % (1L << (rlevel.log2_prec_height + reducedresno))) !=
                0 &&
                y != tile.coord[2] {
                continue
              }
              if (xc.to_int64() % (1L << (rlevel.log2_prec_width + reducedresno))) !=
                0 &&
                x != tile.coord[0] {
                continue
              }

              // check if a precinct exists
              let prcx = (j2k_ceildivpow2(xc, reducedresno) >>
                rlevel.log2_prec_width) -
                (j2k_ceildivpow2(comp.coord_o[0], reducedresno) >>
                rlevel.log2_prec_width)
              let prcy = (j2k_ceildivpow2(yc, reducedresno) >>
                rlevel.log2_prec_height) -
                (j2k_ceildivpow2(comp.coord_o[2], reducedresno) >>
                rlevel.log2_prec_height)
              let precno = prcx + rlevel.num_precincts_x * prcy
              if prcx < 0 ||
                prcy < 0 ||
                prcx >= rlevel.num_precincts_x ||
                prcy >= rlevel.num_precincts_y {
                continue
              }
              for layno in 0..<(lye) {
                tp_index = self.decode_packet(
                  tile, tp_index, codsty, rlevel, precno, layno, qntsty,
                  if reslevelno > 0 { 3 * (reslevelno - 1) + 1 } else { 0 },
                )
              }
            }
            x = (x / step_x + 1) * step_x
          }
          y = (y / step_y + 1) * step_y
        }
      }
      }
    _ if prog == pgod_rpcl =>
      // resolution level, position, component, layer
      {
        for reslevelno in rs..<(re) {
          let mut step_x = 30
          let mut step_y = 30
          for compno in cs..<(ce) {
            let codsty = tile.codsty[compno]
            if reslevelno < codsty.nreslevels {
              let reducedresno = codsty.nreslevels - 1 - reslevelno
              let rlevel = tile.comp[compno].reslevel[reslevelno]
              step_x = j2k_min(step_x, rlevel.log2_prec_width + reducedresno)
              step_y = j2k_min(step_y, rlevel.log2_prec_height + reducedresno)
            }
          }
          let step_x = 1 << step_x
          let step_y = 1 << step_y
          let mut y = tile.coord[2]
          while y < tile.coord[3] {
            let mut x = tile.coord[0]
            while x < tile.coord[1] {
              for compno in cs..<(ce) {
                if reslevelno >= tile.codsty[compno].nreslevels {
                  continue
                }
                let precno = self.position_precinct(
                  tile, compno, reslevelno, x, y,
                )
                if precno < 0 {
                  continue
                }
                let codsty = tile.codsty[compno]
                let rlevel = tile.comp[compno].reslevel[reslevelno]
                for layno in 0..<(lye) {
                  tp_index = self.decode_packet(
                    tile, tp_index, codsty, rlevel, precno, layno,
                    tile.qntsty[compno],
                    if reslevelno > 0 { 3 * (reslevelno - 1) + 1 } else { 0 },
                  )
                }
              }
              x = (x / step_x + 1) * step_x
            }
            y = (y / step_y + 1) * step_y
          }
        }
      }
    _ if prog == pgod_pcrl =>
      // position, component, resolution level, layer
      {
        let mut step_x = 32
        let mut step_y = 32
        for compno in cs..<(ce) {
          let codsty = tile.codsty[compno]
          for reslevelno in rs..<(j2k_min(codsty.nreslevels, re)) {
            let reducedresno = codsty.nreslevels - 1 - reslevelno
            let rlevel = tile.comp[compno].reslevel[reslevelno]
            step_x = j2k_min(step_x, rlevel.log2_prec_width + reducedresno)
            step_y = j2k_min(step_y, rlevel.log2_prec_height + reducedresno)
          }
        }
        if step_x >= 31 || step_y >= 31 {
          raise Jpeg2000Failure("PATCHWELCOME: PCRL with large step")
        }
        let step_x = 1 << step_x
        let step_y = 1 << step_y
        let mut y = tile.coord[2]
        while y < tile.coord[3] {
          let mut x = tile.coord[0]
          while x < tile.coord[1] {
            for compno in cs..<(ce) {
              let top = j2k_min(tile.codsty[compno].nreslevels, re)
              for reslevelno in (rs)..<(top) {
                let precno = self.position_precinct(
                  tile, compno, reslevelno, x, y,
                )
                if precno < 0 {
                  continue
                }
                let codsty = tile.codsty[compno]
                let rlevel = tile.comp[compno].reslevel[reslevelno]
                for layno in 0..<(lye) {
                  tp_index = self.decode_packet(
                    tile, tp_index, codsty, rlevel, precno, layno,
                    tile.qntsty[compno],
                    if reslevelno > 0 { 3 * (reslevelno - 1) + 1 } else { 0 },
                  )
                }
              }
            }
            x = (x / step_x + 1) * step_x
          }
          y = (y / step_y + 1) * step_y
        }
      }
    _ => ()
  }
  tp_index
}

///|
/// The precinct of the position `x`, `y` of a component at a resolution
/// level, for the position driven progression orders (`RPCL`, `PCRL`); -1
/// when the position has no packet there.
fn J2kDec::position_precinct(
  self : J2kDec,
  tile : J2kTile,
  compno : Int,
  reslevelno : Int,
  x : Int,
  y : Int,
) -> Int raise {
  let codsty = tile.codsty[compno]
  let comp = tile.comp[compno]
  let reducedresno = codsty.nreslevels - 1 - reslevelno // N_L - r
  let rlevel = comp.reslevel[reslevelno]
  let lpw = rlevel.log2_prec_width
  let lph = rlevel.log2_prec_height
  if self.cdx[compno] == 0 || self.cdy[compno] == 0 {
    raise Jpeg2000Failure("Invalid data")
  }
  let cdx = self.cdx[compno].to_int64()
  let cdy = self.cdy[compno].to_int64()
  let trx0 = j2k_ceildiv64(tile.coord[0], cdx << reducedresno)
  let try0 = j2k_ceildiv64(tile.coord[2], cdy << reducedresno)
  let ky = cdy << ((lph + reducedresno))
  let kx = cdx << ((lpw + reducedresno))
  let my = 1L << ((reducedresno + lph))
  let mx = 1L << ((reducedresno + lpw))
  let in_y = y.to_int64() % ky == 0 ||
    (y == tile.coord[2] && ((try0.to_int64() << reducedresno) % my) != 0L)
  let in_x = x.to_int64() % kx == 0 ||
    (x == tile.coord[0] && ((trx0.to_int64() << reducedresno) % mx) != 0L)
  if !in_y || !in_x {
    return -1
  }

  // check if a precinct exists
  let prcx = (j2k_ceildiv64(x, cdx << reducedresno) >> lpw) -
    (j2k_ceildivpow2(comp.coord_o[0], reducedresno) >> lpw)
  let prcy = (j2k_ceildiv64(y, cdy << reducedresno) >> lph) -
    (j2k_ceildivpow2(comp.coord_o[2], reducedresno) >> lph)
  if prcx < 0 ||
    prcy < 0 ||
    prcx >= rlevel.num_precincts_x ||
    prcy >= rlevel.num_precincts_y {
    return -1
  }
  prcx + rlevel.num_precincts_x * prcy
}

///|
/// `jpeg2000_decode_packets`: every packet of a tile, in the progression
/// order of the `COD` or as the `POC` markers say.
fn J2kDec::decode_packets(self : J2kDec, tile : J2kTile) -> Unit raise {
  self.bit_index = 8
  let mut tp_index = 0
  if tile.poc.poc.length() > 0 {
    for e in tile.poc.poc {
      tp_index = self.packets_po_iteration(
        tile, e.rs, e.cs, j2k_min(e.lye, tile.codsty[0].nlayers), e.re,
        j2k_min(e.ce, self.ncomponents), e.p, tp_index,
      )
    }
  } else {
    tp_index = self.packets_po_iteration(
      tile, 0, 0, tile.codsty[0].nlayers, 33, self.ncomponents,
      tile.codsty[0].prog_order, tp_index,
    )
  }
  ignore(tp_index)
}

///|
/// The tier-1 decoder of one code-block (`Jpeg2000T1Context`): the
/// coefficients with the sign in bit 31, the flags of their neighbors, and
/// the MQ decoder.
priv struct J2kT1 {
  data : Array[Int32]
  flags : Array[Int]
  mqc : J2kMqc
  stride : Int
}

///|
/// `decode_sigpass`: the significance propagation pass.
fn J2kT1::sigpass(
  self : J2kT1,
  width : Int,
  height : Int,
  bpno : Int,
  bandno : Int,
  vsc : Bool,
) -> Unit {
  let mask = (3 << bpno) >> 1
  let stride = self.stride
  let mut y0 = 0
  while y0 < height {
    for x in 0..<(width) {
      let mut y = y0
      while y < height && y < y0 + 4 {
        let at = (y + 1) * stride + x + 1
        let mut flags_mask = -1
        if vsc && y == y0 + 3 {
          flags_mask = flags_mask & vsc_mask
        }
        let f = self.flags[at]
        if (f & t1_sig_nb & flags_mask) != 0 && (f & (t1_sig | t1_vis)) == 0 {
          if self.mqc.decode(j2k_getsigctxno(f & flags_mask, bandno)) != 0 {
            let (ctxno, xorbit) = j2k_getsgnctxno(f & flags_mask)
            let sign = if self.mqc.raw {
              self.mqc.decode(ctxno)
            } else {
              self.mqc.decode(ctxno) ^ xorbit
            }
            self.data[y * stride + x] = self.data[y * stride + x] |
              ((sign << 31) | mask)
            j2k_set_significance(
              self.flags, stride, x, y, self.data[y * stride + x] < 0,
            )
          }
          self.flags[at] = self.flags[at] | t1_vis
        }
        y = y + 1
      }
    }
    y0 = y0 + 4
  }
}

///|
/// `decode_refpass`: the magnitude refinement pass.
fn J2kT1::refpass(
  self : J2kT1,
  width : Int,
  height : Int,
  bpno : Int,
  vsc : Bool,
) -> Unit {
  let phalf = 1 << bpno
  let stride = self.stride
  let mut y0 = 0
  while y0 < height {
    for x in 0..<(width) {
      let mut y = y0
      while y < height && y < y0 + 4 {
        let at = (y + 1) * stride + x + 1
        if (self.flags[at] & (t1_sig | t1_vis)) == t1_sig {
          let flags_mask = if vsc && y == y0 + 3 { vsc_mask } else { -1 }
          let ctxno = j2k_getrefctxno(self.flags[at] & flags_mask)
          self.data[y * stride + x] = self.data[y * stride + x] | (phalf >> 1)
          if self.mqc.decode(ctxno) != 0 {
            self.data[y * stride + x] = self.data[y * stride + x] | phalf
          } else {
            self.data[y * stride + x] = self.data[y * stride + x] & (phalf ^ -1)
          }
          self.flags[at] = self.flags[at] | t1_ref
        }
        y = y + 1
      }
    }
    y0 = y0 + 4
  }
}

///|
/// `decode_clnpass`: the cleanup pass.
fn J2kT1::clnpass(
  self : J2kT1,
  width : Int,
  height : Int,
  bpno : Int,
  bandno : Int,
  seg_symbols : Bool,
  vsc : Bool,
) -> Unit {
  let mask = (3 << bpno) >> 1
  let stride = self.stride
  let mut y0 = 0
  while y0 < height {
    for x in 0..<(width) {
      let mut flags_mask = -1
      if vsc {
        flags_mask = flags_mask & vsc_mask
      }
      let at = (y0 + 1) * stride + x + 1
      let mut runlen = 0
      let mut dec = false
      let no_sig = (self.flags[at] & (t1_sig_nb | t1_vis | t1_sig)) == 0 &&
        (self.flags[at + stride] & (t1_sig_nb | t1_vis | t1_sig)) == 0 &&
        (self.flags[at + 2 * stride] & (t1_sig_nb | t1_vis | t1_sig)) == 0 &&
        (self.flags[at + 3 * stride] & (t1_sig_nb | t1_sig | t1_vis) &
          flags_mask) ==
        0
      if y0 + 3 < height && no_sig {
        if self.mqc.decode(mqc_cx_rl) == 0 {
          continue
        }
        runlen = self.mqc.decode(mqc_cx_uni)
        runlen = (runlen << 1) | self.mqc.decode(mqc_cx_uni)
        dec = true
      }
      let mut y = y0 + runlen
      while y < y0 + 4 && y < height {
        let at = (y + 1) * stride + x + 1
        let mut fm = -1
        if vsc && y == y0 + 3 {
          fm = fm & vsc_mask
        }
        if !dec {
          if (self.flags[at] & (t1_sig | t1_vis)) == 0 {
            dec = self.mqc.decode(
              j2k_getsigctxno(self.flags[at] & fm, bandno),
            ) !=
            0
          }
        }
        if dec {
          let (ctxno, xorbit) = j2k_getsgnctxno(self.flags[at] & fm)
          self.data[y * stride + x] = self.data[y * stride + x] |
            (((self.mqc.decode(ctxno) ^ xorbit) << 31) | mask)
          j2k_set_significance(
            self.flags, stride, x, y, self.data[y * stride + x] < 0,
          )
        }
        dec = false
        self.flags[at] = self.flags[at] & (t1_vis ^ -1)
        y = y + 1
      }
    }
    y0 = y0 + 4
  }
  if seg_symbols {
    let mut val = self.mqc.decode(mqc_cx_uni)
    val = (val << 1) + self.mqc.decode(mqc_cx_uni)
    val = (val << 1) + self.mqc.decode(mqc_cx_uni)
    val = (val << 1) + self.mqc.decode(mqc_cx_uni)
    ignore(val)
  }
}

///|
/// `decode_cblk`: the coding passes of one code-block into `t1`, then the
/// reconstruction values (the binary point lies at 31 - M_b). 1 when the
/// block holds coded data, 0 when it is empty, negative when it is damaged
/// (FFmpeg goes on with what was decoded).
fn J2kDec::decode_cblk(
  self : J2kDec,
  codsty : J2kCodingStyle,
  t1 : J2kT1,
  cblk : J2kCblk,
  width : Int,
  height : Int,
  bandpos : Int,
  roi_shift : Int,
  m_b : Int,
) -> Int {
  ignore(self)
  let style = codsty.cblk_style
  let stride = t1.stride
  let mut passno = cblk.npasses
  let mut pass_t = 2
  let mut bpno = cblk.nonzerobits - 1 + 31 - m_b - 1 - roi_shift
  let mut pass_cnt = 0
  let vsc = (style & cblk_vsc) != 0
  let mut term_cnt = 0
  for i in 0..<(stride * height) {
    t1.data[i] = 0
  }

  // a code-block without compressed data: nothing to do
  if cblk.length == 0 {
    return 0
  }
  for i in 0..<(stride * (height + 2)) {
    t1.flags[i] = 0
  }
  t1.mqc.data = cblk.data
  cblk.data[cblk.length] = 0xff
  cblk.data[cblk.length + 1] = 0xff
  t1.mqc.initdec(0, false, true)
  while passno != 0 {
    passno = passno - 1
    if bpno < -1 || bpno > 29 {
      return -1
    }
    match pass_t {
      0 => t1.sigpass(width, height, bpno + 1, bandpos, vsc)
      1 => t1.refpass(width, height, bpno + 1, vsc)
      _ => t1.clnpass(
        width, height, bpno + 1, bandpos, (style & cblk_segsym) != 0, vsc,
      )
    }
    if (style & cblk_reset) != 0 {
      t1.mqc.init_contexts()
    }
    if passno != 0 {
      let coder_type = j2k_needs_termination(style, pass_cnt)
      if coder_type != 0 {
        if term_cnt >= cblk.nb_terminations {
          return -1
        }
        term_cnt = term_cnt + 1
        t1.mqc.initdec(cblk.data_start[term_cnt], coder_type == 2, false)
      }
    }
    pass_t = pass_t + 1
    if pass_t == 3 {
      bpno = bpno - 1
      pass_t = 0
    }
    pass_cnt = pass_cnt + 1
  }

  // reconstruct the sample values
  let mask = (1 << (31 - m_b)) - 1
  for y in 0..<(height) {
    for x in 0..<(width) {
      let n = x + y * stride
      let mut val = t1.data[n]
      let negative = val < 0
      val = val & 0x7fffffff
      // the ROI shift, if necessary
      if roi_shift != 0 && (val & (mask ^ -1)) == 0 {
        val = val << roi_shift
      }
      if negative {
        val = val | (-0x7fffffff - 1)
      }
      t1.data[n] = val
    }
  }
  1
}

///|
/// `dequantization_float`
fn J2kComponent::dequantization_float(
  self : J2kComponent,
  x : Int,
  y : Int,
  cblk : J2kCblk,
  t1 : J2kT1,
  fscale : Double,
  m_b : Int,
) -> Unit {
  let w = cblk.coord[1] - cblk.coord[0]
  let downshift = 31 - m_b
  let fscale = f32_div(fscale, (1L << downshift).to_double())
  let cw = self.coord[1] - self.coord[0]
  for j in 0..<(cblk.coord[3] - cblk.coord[2]) {
    let base = cw * (y + j) + x
    for i in 0..<(w) {
      let val = t1.data[j * t1.stride + i]
      let v = if val < 0 { -(val & 0x7fffffff) } else { val }
      self.f_data[base + i] = f32_mul(v.to_double(), fscale)
    }
  }
}

///|
/// `dequantization_int`
fn J2kComponent::dequantization_int(
  self : J2kComponent,
  x : Int,
  y : Int,
  cblk : J2kCblk,
  t1 : J2kT1,
  i_stepsize : Int,
  m_b : Int,
) -> Unit {
  let w = cblk.coord[1] - cblk.coord[0]
  let downshift = j2k_min(31 - m_b, 31)
  let cw = self.coord[1] - self.coord[0]
  for j in 0..<(cblk.coord[3] - cblk.coord[2]) {
    let base = cw * (y + j) + x
    for i in 0..<(w) {
      let val = t1.data[j * t1.stride + i]
      // sign-magnitude to two's complement
      let v = if val < 0 {
        -((val & 0x7fffffff) >> downshift)
      } else {
        val >> downshift
      }
      self.i_data[base + i] = if i_stepsize == 32768 {
        v
      } else {
        ((v.to_int64() * i_stepsize.to_int64()) / 65536L).to_int()
      }
    }
  }
}

///|
/// `jpeg2000dsp`: the irreversible multiple component transform, in single
/// precision (`ict_float`).
fn j2k_ict_float(
  src0 : Array[Double],
  src1 : Array[Double],
  src2 : Array[Double],
  csize : Int,
) -> Unit {
  let p0 = j2k_f32(1.402)

  let p1 = j2k_f32(0.34413)

  let p2 = j2k_f32(0.71414)

  let p3 = j2k_f32(1.772)
  for i in 0..<(csize) {
    let y = src0[i]
    let u = src1[i]
    let v = src2[i]
    src0[i] = f32_add(y, f32_mul(p0, v))
    src1[i] = f32_sub(f32_sub(y, f32_mul(p1, u)), f32_mul(p2, v))
    src2[i] = f32_add(y, f32_mul(p3, u))
  }
}

///|
/// `rct_int`: the reversible multiple component transform.
fn j2k_rct_int(
  src0 : Array[Int32],
  src1 : Array[Int32],
  src2 : Array[Int32],
  csize : Int,
) -> Unit {
  for i in 0..<(csize) {
    let a0 = src0[i]
    let a1 = src1[i]
    let a2 = src2[i]
    let i1 = a0 - ((a2 + a1) >> 2)
    src0[i] = i1 + a2
    src1[i] = i1
    src2[i] = i1 + a1
  }
}

///|
/// `mct_decode`
fn J2kTile::mct_decode(tile : J2kTile) -> Unit {
  for i in 1..<(3) {
    if tile.codsty[0].transform != tile.codsty[i].transform {
      return
    }
    let a = tile.comp[0].coord
    let b = tile.comp[i].coord
    if a[0] != b[0] || a[1] != b[1] || a[2] != b[2] || a[3] != b[3] {
      return
    }
  }
  let csize = (tile.comp[0].coord[1] - tile.comp[0].coord[0]) *
    (tile.comp[0].coord[3] - tile.comp[0].coord[2])
  if tile.codsty[0].transform == dwt97 {
    j2k_ict_float(tile.comp[0].f_data, tile.comp[1].f_data, tile.comp[2].f_data, csize)
  } else {
    j2k_rct_int(tile.comp[0].i_data, tile.comp[1].i_data, tile.comp[2].i_data, csize)
  }
}

///|
/// `tile_codeblocks`: decode the code-blocks of every component, dequantize
/// and transform them back. False when a subband of a component needs more
/// than 31 guard bits; FFmpeg then gives up the tile but still writes it.
fn J2kDec::tile_codeblocks(self : J2kDec, tile : J2kTile) -> Bool {
  for compno in 0..<(self.ncomponents) {
    let comp = tile.comp[compno]
    let codsty = tile.codsty[compno]
    let quantsty = tile.qntsty[compno]
    let mut coded = false
    let mut subbandno = 0
    let t1 = J2kT1::{
      data: Array::make(6144, 0),
      flags: Array::make(6156, 0),
      mqc: J2kMqc::{
        data: [],
        base: 0,
        bp: 0,
        a: 0,
        c: 0,
        cx_states: Array::make(19, 0),
        raw: false,
      },
      stride: (1 << codsty.log2_cblk_width) + 2,
    }
    for reslevelno in 0..<(codsty.nreslevels2decode) {
      let rlevel = comp.reslevel[reslevelno]
      for bandno in 0..<(rlevel.nbands) {
        let band = rlevel.band[bandno]
        // Rec. ITU-T T.800, equation E-2
        let m_b = quantsty.expn[subbandno] + quantsty.nguardbits - 1
        let bandpos = bandno + (if reslevelno > 0 { 1 } else { 0 })
        subbandno = subbandno + 1
        if band.coord[0] == band.coord[1] || band.coord[2] == band.coord[3] {
          continue
        }
        if m_b > 31 {
          return false
        }
        for precno in 0..<(rlevel.num_precincts_x * rlevel.num_precincts_y) {
          let prec = band.prec[precno]
          for cblkno in 0..<(prec.nb_codeblocks_width * prec.nb_codeblocks_height) {
            let cblk = prec.cblk[cblkno]
            let ret = self.decode_cblk(
              codsty, t1, cblk, cblk.coord[1] - cblk.coord[0],
              cblk.coord[3] - cblk.coord[2], bandpos, comp.roi_shift, m_b,
            )
            if ret == 0 {
              continue
            }
            coded = true
            let x = cblk.coord[0] - band.coord[0]
            let y = cblk.coord[2] - band.coord[2]
            if codsty.transform == dwt97 {
              comp.dequantization_float(x, y, cblk, t1, band.f_stepsize, m_b)
            } else {
              comp.dequantization_int(x, y, cblk, t1, band.i_stepsize, m_b)
            }
          }
        }
      }
    }

    // inverse DWT
    if coded {
      let w = comp.coord[1] - comp.coord[0]
      if codsty.transform == dwt97 {
        j2k_dwt_decode97(comp.dwt, comp.f_data, w)
      } else {
        j2k_dwt_decode53(comp.dwt, comp.i_data, w)
      }
    }
  }
  true
}

///|
/// `lrintf`: the nearest integer of a single-precision value, ties to even.
fn j2k_lrintf(x : Double) -> Int {
  let f = @math.floor(x)
  let d = x - f
  if d > 0.5 {
    (f + 1.0).to_int()
  } else if d < 0.5 {
    f.to_int()
  } else if (f % 2.0).abs() == 0.0 {
    f.to_int()
  } else {
    (f + 1.0).to_int()
  }
}

///|
/// `write_frame`: the samples of a tile into the picture, with the DC level
/// shift and the clipping of G.1.2. `out` holds the whole picture, `plane0`
/// is where the plane of the tile component starts.
fn J2kDec::write_tile(
  self : J2kDec,
  tile : J2kTile,
  out : Array[Byte],
  planes : Array[Int],
) -> Unit {
  let fmt = self.pix_fmt
  let bytes = if self.precision <= 8 { 1 } else { 2 }
  let precision = if self.precision <= 8 {
    8
  } else if fmt.written != 0 {
    fmt.written
  } else {
    self.precision
  }
  let dimx = self.dimx
  for compno in 0..<(self.ncomponents) {
    let comp = tile.comp[compno]
    let codsty = tile.codsty[compno]
    let cbps = self.cbps[compno]
    let off_x = j2k_ceildiv(self.image_offset_x, self.cdx[compno])
    let off_y = j2k_ceildiv(self.image_offset_y, self.cdy[compno])
    let x0 = comp.coord[0] - off_x
    let y0 = comp.coord[2] - off_y
    let w = comp.coord[1] - off_x
    let h = comp.coord[3] - off_y
    let plane = if fmt.planar && self.cdef[compno] > 0 {
      self.cdef[compno] - 1
    } else if fmt.planar {
      self.ncomponents - 1
    } else {
      0
    }
    let dstoffset = if !fmt.planar && self.cdef[compno] > 0 {
      self.cdef[compno] - 1
    } else {
      compno
    }

    // the width of the plane the component goes to
    let cw = if plane == 0 || plane == 3 {
      dimx
    } else {
      (dimx + (1 << fmt.lw) - 1) >> fmt.lw
    }
    let comp_w = comp.coord[1] - comp.coord[0]
    let mut y = y0
    while y < h {
      let mut x = x0
      while x < w {
        let idx = comp_w * (y - y0) + x - x0
        let val = if codsty.transform == dwt97 {
          j2k_lrintf(comp.f_data[idx]) + (1 << (cbps - 1))
        } else {
          comp.i_data[idx].to_int() + (1 << (cbps - 1))
        }

        // DC level shift and clip, ISO 15444-1:2002 G.1.2
        let v = j2k_clip(val, 0, (1 << cbps) - 1) << (precision - cbps)
        let at = if fmt.planar {
          planes[plane] + (y * cw + x) * bytes
        } else {
          ((y * dimx + x) * fmt.comps + dstoffset) * bytes
        }
        put_sample(out, at, v, bytes)
        x = x + 1
      }
      y = y + 1
    }
  }
}

///|
fn put_sample(out : Array[Byte], at : Int, v : Int, bytes : Int) -> Unit {
  if bytes == 2 {
    out[at] = (v & 0xff).to_byte()
    out[at + 1] = ((v >> 8) & 0xff).to_byte()
  } else {
    out[at] = (v & 0xff).to_byte()
  }
}

///|
/// `jpeg2000_decode_tile` over every tile, and the picture they give.
fn J2kDec::write_tiles(self : J2kDec) -> Jpeg2000Image {
  let fmt = self.pix_fmt
  let bytes = if self.precision <= 8 { 1 } else { 2 }
  let planes : Array[Int] = []
  let mut total = 0
  if fmt.planar {
    for k in 0..<(fmt.comps) {
      planes.push(total)
      let cw = if k == 0 || k == 3 {
        self.dimx
      } else {
        (self.dimx + (1 << fmt.lw) - 1) >> fmt.lw
      }
      let ch = if k == 0 || k == 3 {
        self.dimy
      } else {
        (self.dimy + (1 << fmt.lh) - 1) >> fmt.lh
      }
      total = total + cw * ch * bytes
    }
  } else {
    total = self.dimx * self.dimy * fmt.comps * bytes
  }
  let out = Array::make(total, b'\x00')
  for tileno in 0..<(self.numXtiles * self.numYtiles) {
    let tile = self.tile[tileno]
    if self.tile_codeblocks(tile) {
      // inverse MCT transformation
      if tile.codsty[0].mct != 0 {
        tile.mct_decode()
      }
      self.write_tile(tile, out, planes)
    }
  }

  // the palette of a pal8 picture, BGRA
  let palette = if fmt.pal {
    let bytes = Array::make(1024, b'\x00')
    for i in 0..<(256) {
      let e = self.palette[i]
      bytes[i * 4] = (e & 0xff).to_byte()
      bytes[i * 4 + 1] = ((e >> 8) & 0xff).to_byte()
      bytes[i * 4 + 2] = ((e >> 16) & 0xff).to_byte()
      bytes[i * 4 + 3] = b'\xff'
    }
    Bytes::from_array(bytes)
  } else {
    b""
  }
  Jpeg2000Image::{
    width: self.dimx,
    height: self.dimy,
    pix_fmt: fmt.name,
    bit_depth: fmt.depth,
    log2_chroma_w: fmt.lw,
    log2_chroma_h: fmt.lh,
    has_chroma: fmt.planar,
    palette,
    data: Bytes::from_array(out),
  }
}
///|
/// `(a + b - 1) / b` with a 64-bit divisor
fn j2k_ceildiv64(a : Int, b : Int64) -> Int {
  ((a.to_int64() + b - 1) / b).to_int()
}
