///|
/// JPEG 2000 image decoder, part 1 of the standard: `jpeg2000dec.c` of
/// libavcodec. A codestream (`SOC` up to `EOC`) or a JP2 file holding one
/// decodes to one picture of at most four components, in every pixel format
/// the FFmpeg decoder picks. The HT block coder (part 15) is refused.
///
/// Copyright (c) 2007 Kamil Nowosad
/// Copyright (c) 2013 Nicolas Bertrand <nicoinattendu@gmail.com>
/// Ported to MoonBit on 2026-12-06. Licensed under LGPL-2.1-or-later.
/// See COPYING.LGPLv2.1. The code is distributed without warranty.
/// Moved to the restricted decoder package on 2026-12-08.

///|
/// A JPEG 2000 picture. `data` holds the pixels in the native layout of
/// `pix_fmt` (an FFmpeg pixel-format name): packed samples, or the planes one
/// after the other, every line `width` (or its subsampled size) samples long.
/// `palette` is the 256 BGRA entries of a `pal8` picture, empty otherwise.
pub(all) struct Jpeg2000Image {
  width : Int32
  height : Int32
  pix_fmt : String
  bit_depth : Int32
  log2_chroma_w : Int32
  log2_chroma_h : Int32
  has_chroma : Bool
  palette : Bytes
  data : Bytes
}

///|
pub fn Jpeg2000Image::width(self : Jpeg2000Image) -> Int32 {
  self.width
}

///|
pub fn Jpeg2000Image::height(self : Jpeg2000Image) -> Int32 {
  self.height
}

///|
pub fn Jpeg2000Image::pix_fmt(self : Jpeg2000Image) -> String {
  self.pix_fmt
}

///|
pub fn Jpeg2000Image::palette(self : Jpeg2000Image) -> Bytes {
  self.palette
}

///|
pub fn Jpeg2000Image::data(self : Jpeg2000Image) -> Bytes {
  self.data
}

///|
priv suberror Jpeg2000Failure {
  Jpeg2000Failure(String)
}

///|
/// A byte stream over `data` from `pos` up to `size`, as `GetByteContext`:
/// reading behind the end gives zero.
priv struct J2kStream {
  data : Bytes
  mut pos : Int32
  size : Int32
}

///|
fn j2k_empty_stream() -> J2kStream {
  { data: b"", pos: 0, size: 0, }
}

///|
fn J2kStream::left(self : J2kStream) -> Int32 {
  self.size - self.pos
}

///|
fn J2kStream::byte(self : J2kStream) -> Byte {
  if self.pos < self.size {
    let b = self.data[self.pos]
    self.pos = self.pos + 1
    b
  } else {
    b'\x00'
  }
}

///|
fn J2kStream::peek(self : J2kStream) -> Byte {
  if self.pos < self.size {
    self.data[self.pos]
  } else {
    b'\x00'
  }
}

///|
fn J2kStream::skip(self : J2kStream, n : Int32) -> Unit {
  self.pos = self.pos + j2k_clip(n, 0, self.left())
}

///|
fn J2kStream::seek(self : J2kStream, to : Int32) -> Unit {
  let to = if to < 0 { 0 } else if to > self.size { self.size } else { to }
  self.pos = to
}

///|
fn J2kStream::copy(self : J2kStream) -> J2kStream {
  { data: self.data, pos: self.pos, size: self.size, }
}

///|
fn J2kStream::be16(self : J2kStream) -> Int32 {
  (self.byte().to_int() << 8) | self.byte().to_int()
}

///|
fn J2kStream::be32(self : J2kStream) -> Int32 {
  (self.byte().to_int() << 24) |
  (self.byte().to_int() << 16) |
  (self.byte().to_int() << 8) |
  self.byte().to_int()
}

///|
fn J2kStream::data_or_zero(self : J2kStream, at : Int32) -> Byte {
  if at < self.size {
    self.data[at]
  } else {
    b'\x00'
  }
}

///|
fn J2kStream::peek_be16(self : J2kStream) -> Int32 {
  (self.peek().to_int() << 8) | self.data_or_zero(self.pos + 1).to_int()
}

///|
fn J2kStream::peek_be32(self : J2kStream) -> Int32 {
  (self.peek().to_int() << 24) |
  (self.data_or_zero(self.pos + 1).to_int() << 16) |
  (self.data_or_zero(self.pos + 2).to_int() << 8) |
  self.data_or_zero(self.pos + 3).to_int()
}

///|
let j2k_poc_max = 32

///|
/// The largest picture decoded, in pixels (FFmpeg itself has no limit).
let j2k_max_pixels = 0x10000000

// the markers

///|
let m_soc = 0xff4f

///|
let m_cap = 0xff50

///|
let m_siz = 0xff51

///|
let m_cod = 0xff52

///|
let m_coc = 0xff53

///|
let m_tlm = 0xff55

///|
let m_plm = 0xff57

///|
let m_plt = 0xff58

///|
let m_cpf = 0xff59

///|
let m_qcd = 0xff5c

///|
let m_qcc = 0xff5d

///|
let m_rgn = 0xff5e

///|
let m_poc = 0xff5f

///|
let m_ppm = 0xff60

///|
let m_ppt = 0xff61

///|
let m_crg = 0xff63

///|
let m_com = 0xff64

///|
let m_sot = 0xff90

///|
let m_eph = 0xff92

///|
let m_sod = 0xff93

///|
let m_eoc = 0xffd9

///|
let j2k_sop_fixed_bytes = 0xff910004

///|
let had_coc = 0x01

///|
let had_qcc = 0x02

///|
/// One entry of a progression order change: layers `0` up to `lye`,
/// components `cs` up to `ce`, resolution levels `rs` up to `re`, in the
/// progression order `p`.
priv struct J2kPocEntry {
  lye : Int32
  cs : Int32
  ce : Int32
  rs : Int32
  re : Int32
  p : Int32
}

///|
priv struct J2kPoc {
  mut poc : Array[J2kPocEntry]
  mut is_default : Bool
}

///|
fn j2k_new_poc() -> J2kPoc {
  { poc: [], is_default: false, }
}

///|
/// The coding style of a component (`COD`/`COC`).
priv struct J2kCodingStyle {
  mut nreslevels : Int32
  mut nreslevels2decode : Int32
  mut log2_cblk_width : Int32
  mut log2_cblk_height : Int32
  mut transform : Int32
  mut csty : Int32
  mut nlayers : Int32
  mut mct : Int32
  mut cblk_style : Int32
  mut prog_order : Int32
  log2_prec_widths : Array[Int32]
  log2_prec_heights : Array[Int32]
  mut init : Bool
}

///|
fn j2k_new_codsty() -> J2kCodingStyle {
  J2kCodingStyle::{
    nreslevels: 0,
    nreslevels2decode: 0,
    log2_cblk_width: 0,
    log2_cblk_height: 0,
    transform: 0,
    csty: 0,
    nlayers: 0,
    mct: 0,
    cblk_style: 0,
    prog_order: 0,
    log2_prec_widths: Array::make(max_reslevels, 0),
    log2_prec_heights: Array::make(max_reslevels, 0),
    init: false,
  }
}

///|
/// A copy, with copies of the precinct arrays.
fn j2k_copy_codsty(c : J2kCodingStyle) -> J2kCodingStyle {
  J2kCodingStyle::{
    nreslevels: c.nreslevels,
    nreslevels2decode: c.nreslevels2decode,
    log2_cblk_width: c.log2_cblk_width,
    log2_cblk_height: c.log2_cblk_height,
    transform: c.transform,
    csty: c.csty,
    nlayers: c.nlayers,
    mct: c.mct,
    cblk_style: c.cblk_style,
    prog_order: c.prog_order,
    log2_prec_widths: c.log2_prec_widths.copy(),
    log2_prec_heights: c.log2_prec_heights.copy(),
    init: c.init,
  }
}

///|
/// The quantization style of a component (`QCD`/`QCC`).
priv struct J2kQuantStyle {
  expn : Array[Int32]
  mant : Array[Int32]
  mut quantsty : Int32
  mut nguardbits : Int32
}

///|
fn j2k_new_qntsty() -> J2kQuantStyle {
  J2kQuantStyle::{
    expn: Array::make(max_declevels * 3, 0),
    mant: Array::make(max_declevels * 3, 0),
    quantsty: 0,
    nguardbits: 0,
  }
}

///|
fn j2k_copy_qntsty(q : J2kQuantStyle) -> J2kQuantStyle {
  J2kQuantStyle::{
    expn: q.expn.copy(),
    mant: q.mant.copy(),
    quantsty: q.quantsty,
    nguardbits: q.nguardbits,
  }
}

///|
/// A code-block. `data` holds the coded passes followed by two `ff` and two
/// zero bytes (the end marker of the MQ decoder); `data_start[k]` is where
/// the `k`-th terminated segment starts.
priv struct J2kCblk {
  mut npasses : Int32
  mut nonzerobits : Int32
  mut incl : Bool
  mut lblock : Int32
  mut length : Int32
  mut lengthinc : Array[Int32]
  data : Array[Byte]
  mut nb_terminations : Int32
  mut nb_terminationsinc : Int32
  mut nb_lengthinc : Int32
  mut data_start : Array[Int32]
  coord : Array[Int32]
  mut modes : Int32
}

///|
fn j2k_new_cblk(coord : Array[Int32]) -> J2kCblk {
  J2kCblk::{
    npasses: 0,
    nonzerobits: 0,
    incl: false,
    lblock: 3,
    length: 0,
    lengthinc: [],
    data: [],
    nb_terminations: 0,
    nb_terminationsinc: 0,
    nb_lengthinc: 0,
    data_start: [0],
    coord,
    modes: 0,
  }
}

///|
priv struct J2kPrec {
  nb_codeblocks_width : Int32
  nb_codeblocks_height : Int32
  zerobits : Array[J2kTgtNode]
  cblkincl : Array[J2kTgtNode]
  cblk : Array[J2kCblk]
  mut decoded_layers : Int32
}

///|
priv struct J2kBand {
  coord : Array[Int32]
  i_stepsize : Int32
  f_stepsize : Double
  prec : Array[J2kPrec]
}

///|
priv struct J2kResLevel {
  nbands : Int32
  coord : Array[Int32]
  num_precincts_x : Int32
  num_precincts_y : Int32
  log2_prec_width : Int32
  log2_prec_height : Int32
  band : Array[J2kBand]
}

///|
/// A tile component: `coord` is `x0, x1, y0, y1` of the samples, `coord_o`
/// the same before the `cdx`/`cdy` division, the coefficients in `f_data`
/// (9/7) or `i_data` (5/3).
priv struct J2kComponent {
  reslevel : Array[J2kResLevel]
  dwt : J2kDwt
  f_data : Array[Double]
  i_data : Array[Int32]
  coord : Array[Int32]
  coord_o : Array[Int32]
  mut roi_shift : Int32
}

///|
priv struct J2kTilePart {
  mut tp_end : Int32
  mut header_tpg : J2kStream
  mut tpg : J2kStream
}

///|
priv struct J2kTile {
  comp : Array[J2kComponent]
  properties : Array[Int32]
  codsty : Array[J2kCodingStyle]
  qntsty : Array[J2kQuantStyle]
  poc : J2kPoc
  tile_part : Array[J2kTilePart]
  mut has_ppt : Bool
  packed_headers : Array[Byte]
  mut packed_headers_stream : J2kStream
  mut tp_idx : Int32
  coord : Array[Int32]
}

///|
fn j2k_new_tile(ncomponents : Int32) -> J2kTile {
  let comp : Array[J2kComponent] = []
  let codsty : Array[J2kCodingStyle] = []
  let qntsty : Array[J2kQuantStyle] = []
  let tile_part : Array[J2kTilePart] = []
  for _i in 0..<ncomponents {
    comp.push(j2k_new_component())
  }
  for _i in 0..<4 {
    codsty.push(j2k_new_codsty())
    qntsty.push(j2k_new_qntsty())
  }
  for _i in 0..<32 {
    tile_part.push({
      tp_end: 0,
      header_tpg: j2k_empty_stream(),
      tpg: j2k_empty_stream(),
    })
  }
  J2kTile::{
    comp,
    properties: Array::make(4, 0),
    codsty,
    qntsty,
    poc: j2k_new_poc(),
    tile_part,
    has_ppt: false,
    packed_headers: [],
    packed_headers_stream: j2k_empty_stream(),
    tp_idx: 0,
    coord: [0, 0, 0, 0],
  }
}

///|
/// A pixel format FFmpeg picks: its name, the number of components, the depth
/// of each, the chroma subsampling, whether the samples of a pixel lie in
/// separate planes (`planar`), whether it is a palette (`pal`), and the
/// number of bits every sample is written with (`written`; it is the depth
/// except for the formats FFmpeg widens to 16).
priv struct J2kPixFmt {
  name : String
  comps : Int32
  depth : Int32
  lw : Int32
  lh : Int32
  planar : Bool
  pal : Bool
  written : Int32
}

///|
let j2k_rgb_pix_fmts : Array[J2kPixFmt] = [
  {
    name: "pal8",
    comps: 1,
    depth: 8,
    lw: 0,
    lh: 0,
    planar: false,
    pal: true,
    written: 8,
  },
  {
    name: "rgb24",
    comps: 3,
    depth: 8,
    lw: 0,
    lh: 0,
    planar: false,
    pal: false,
    written: 8,
  },
  {
    name: "rgba",
    comps: 4,
    depth: 8,
    lw: 0,
    lh: 0,
    planar: false,
    pal: false,
    written: 8,
  },
  {
    name: "rgb48le",
    comps: 3,
    depth: 16,
    lw: 0,
    lh: 0,
    planar: false,
    pal: false,
    written: 16,
  },
  {
    name: "rgba64le",
    comps: 4,
    depth: 16,
    lw: 0,
    lh: 0,
    planar: false,
    pal: false,
    written: 16,
  },
]

///|
let j2k_gray_pix_fmts : Array[J2kPixFmt] = [
  {
    name: "gray",
    comps: 1,
    depth: 8,
    lw: 0,
    lh: 0,
    planar: false,
    pal: false,
    written: 8,
  },
  {
    name: "ya8",
    comps: 2,
    depth: 8,
    lw: 0,
    lh: 0,
    planar: false,
    pal: false,
    written: 8,
  },
  {
    name: "gray16le",
    comps: 1,
    depth: 16,
    lw: 0,
    lh: 0,
    planar: false,
    pal: false,
    written: 16,
  },
  {
    name: "ya16le",
    comps: 2,
    depth: 16,
    lw: 0,
    lh: 0,
    planar: false,
    pal: false,
    written: 0,
  },
]

///|
let j2k_yuv_pix_fmts : Array[J2kPixFmt] = [
  {
    name: "yuv410p",
    comps: 3,
    depth: 8,
    lw: 2,
    lh: 2,
    planar: true,
    pal: false,
    written: 8,
  },
  {
    name: "yuv411p",
    comps: 3,
    depth: 8,
    lw: 2,
    lh: 0,
    planar: true,
    pal: false,
    written: 8,
  },
  {
    name: "yuva420p",
    comps: 4,
    depth: 8,
    lw: 1,
    lh: 1,
    planar: true,
    pal: false,
    written: 8,
  },
  {
    name: "yuv420p",
    comps: 3,
    depth: 8,
    lw: 1,
    lh: 1,
    planar: true,
    pal: false,
    written: 8,
  },
  {
    name: "yuv422p",
    comps: 3,
    depth: 8,
    lw: 1,
    lh: 0,
    planar: true,
    pal: false,
    written: 8,
  },
  {
    name: "yuva422p",
    comps: 4,
    depth: 8,
    lw: 1,
    lh: 0,
    planar: true,
    pal: false,
    written: 8,
  },
  {
    name: "yuv440p",
    comps: 3,
    depth: 8,
    lw: 0,
    lh: 1,
    planar: true,
    pal: false,
    written: 8,
  },
  {
    name: "yuv444p",
    comps: 3,
    depth: 8,
    lw: 0,
    lh: 0,
    planar: true,
    pal: false,
    written: 8,
  },
  {
    name: "yuva444p",
    comps: 4,
    depth: 8,
    lw: 0,
    lh: 0,
    planar: true,
    pal: false,
    written: 8,
  },
  {
    name: "yuv420p9le",
    comps: 3,
    depth: 9,
    lw: 1,
    lh: 1,
    planar: true,
    pal: false,
    written: 0,
  },
  {
    name: "yuv422p9le",
    comps: 3,
    depth: 9,
    lw: 1,
    lh: 0,
    planar: true,
    pal: false,
    written: 0,
  },
  {
    name: "yuv444p9le",
    comps: 3,
    depth: 9,
    lw: 0,
    lh: 0,
    planar: true,
    pal: false,
    written: 0,
  },
  {
    name: "yuva420p9le",
    comps: 4,
    depth: 9,
    lw: 1,
    lh: 1,
    planar: true,
    pal: false,
    written: 0,
  },
  {
    name: "yuva422p9le",
    comps: 4,
    depth: 9,
    lw: 1,
    lh: 0,
    planar: true,
    pal: false,
    written: 0,
  },
  {
    name: "yuva444p9le",
    comps: 4,
    depth: 9,
    lw: 0,
    lh: 0,
    planar: true,
    pal: false,
    written: 0,
  },
  {
    name: "yuv420p10le",
    comps: 3,
    depth: 10,
    lw: 1,
    lh: 1,
    planar: true,
    pal: false,
    written: 0,
  },
  {
    name: "yuv422p10le",
    comps: 3,
    depth: 10,
    lw: 1,
    lh: 0,
    planar: true,
    pal: false,
    written: 0,
  },
  {
    name: "yuv444p10le",
    comps: 3,
    depth: 10,
    lw: 0,
    lh: 0,
    planar: true,
    pal: false,
    written: 0,
  },
  {
    name: "yuva420p10le",
    comps: 4,
    depth: 10,
    lw: 1,
    lh: 1,
    planar: true,
    pal: false,
    written: 0,
  },
  {
    name: "yuva422p10le",
    comps: 4,
    depth: 10,
    lw: 1,
    lh: 0,
    planar: true,
    pal: false,
    written: 0,
  },
  {
    name: "yuva444p10le",
    comps: 4,
    depth: 10,
    lw: 0,
    lh: 0,
    planar: true,
    pal: false,
    written: 0,
  },
  {
    name: "yuv420p12le",
    comps: 3,
    depth: 12,
    lw: 1,
    lh: 1,
    planar: true,
    pal: false,
    written: 0,
  },
  {
    name: "yuv422p12le",
    comps: 3,
    depth: 12,
    lw: 1,
    lh: 0,
    planar: true,
    pal: false,
    written: 0,
  },
  {
    name: "yuv444p12le",
    comps: 3,
    depth: 12,
    lw: 0,
    lh: 0,
    planar: true,
    pal: false,
    written: 0,
  },
  {
    name: "yuv420p14le",
    comps: 3,
    depth: 14,
    lw: 1,
    lh: 1,
    planar: true,
    pal: false,
    written: 0,
  },
  {
    name: "yuv422p14le",
    comps: 3,
    depth: 14,
    lw: 1,
    lh: 0,
    planar: true,
    pal: false,
    written: 0,
  },
  {
    name: "yuv444p14le",
    comps: 3,
    depth: 14,
    lw: 0,
    lh: 0,
    planar: true,
    pal: false,
    written: 0,
  },
  {
    name: "yuv420p16le",
    comps: 3,
    depth: 16,
    lw: 1,
    lh: 1,
    planar: true,
    pal: false,
    written: 0,
  },
  {
    name: "yuv422p16le",
    comps: 3,
    depth: 16,
    lw: 1,
    lh: 0,
    planar: true,
    pal: false,
    written: 0,
  },
  {
    name: "yuv444p16le",
    comps: 3,
    depth: 16,
    lw: 0,
    lh: 0,
    planar: true,
    pal: false,
    written: 0,
  },
  {
    name: "yuva420p16le",
    comps: 4,
    depth: 16,
    lw: 1,
    lh: 1,
    planar: true,
    pal: false,
    written: 0,
  },
  {
    name: "yuva422p16le",
    comps: 4,
    depth: 16,
    lw: 1,
    lh: 0,
    planar: true,
    pal: false,
    written: 0,
  },
  {
    name: "yuva444p16le",
    comps: 4,
    depth: 16,
    lw: 0,
    lh: 0,
    planar: true,
    pal: false,
    written: 0,
  },
]

///|
/// `xyz_pix_fmts`: XYZ and YUV.
fn j2k_xyz_pix_fmts() -> Array[J2kPixFmt] {
  let fmts : Array[J2kPixFmt] = [
    {
      name: "xyz12le",
      comps: 3,
      depth: 12,
      lw: 0,
      lh: 0,
      planar: false,
      pal: false,
      written: 16,
    },
  ]
  for f in j2k_yuv_pix_fmts {
    fmts.push(f)
  }
  fmts
}

///|
/// `all_pix_fmts`: RGB, gray, YUV and XYZ.
fn j2k_all_pix_fmts() -> Array[J2kPixFmt] {
  let fmts : Array[J2kPixFmt] = []
  for f in j2k_rgb_pix_fmts {
    fmts.push(f)
  }
  for f in j2k_gray_pix_fmts {
    fmts.push(f)
  }
  for f in j2k_yuv_pix_fmts {
    fmts.push(f)
  }
  for f in j2k_xyz_pix_fmts() {
    fmts.push(f)
  }
  fmts
}

///|
/// The formats of the last resort of `get_siz`, looked up by name; their
/// samples are written with `precision` bits.
let j2k_fallback_fmts : Array[J2kPixFmt] = [
  {
    name: "yuva420p",
    comps: 4,
    depth: 8,
    lw: 1,
    lh: 1,
    planar: true,
    pal: false,
    written: 8,
  },
  {
    name: "rgb24",
    comps: 3,
    depth: 8,
    lw: 0,
    lh: 0,
    planar: false,
    pal: false,
    written: 8,
  },
  {
    name: "ya8",
    comps: 2,
    depth: 8,
    lw: 0,
    lh: 0,
    planar: false,
    pal: false,
    written: 8,
  },
  {
    name: "ya16le",
    comps: 2,
    depth: 16,
    lw: 0,
    lh: 0,
    planar: false,
    pal: false,
    written: 0,
  },
  {
    name: "gray",
    comps: 1,
    depth: 8,
    lw: 0,
    lh: 0,
    planar: false,
    pal: false,
    written: 8,
  },
  {
    name: "gray16le",
    comps: 1,
    depth: 16,
    lw: 0,
    lh: 0,
    planar: false,
    pal: false,
    written: 0,
  },
]

///|
fn j2k_fallback_fmt(name : String) -> J2kPixFmt {
  for f in j2k_fallback_fmts {
    if f.name == name {
      return f
    }
  }
  j2k_fallback_fmts[4]
}

///|
/// `pix_fmt_match`: whether every component fits the pixel format
fn j2k_pix_fmt_match(
  fmt : J2kPixFmt,
  components : Int32,
  bpc : Int32,
  log2_chroma_wh : Int32,
  pal8 : Int32,
) -> Bool {
  if fmt.comps != components {
    return false
  }
  // the chroma shift of component k lies in bits 4k+2 (width) and 4k
  // (height) of log2_chroma_wh
  let lw = fn(k : Int32) { (log2_chroma_wh >> (4 * k + 2)) & 3 }
  let lh = fn(k : Int32) { (log2_chroma_wh >> (4 * k)) & 3 }
  let mut match_ = fmt.depth >= bpc &&
    lw(0) == 0 &&
    lh(0) == 0 &&
    (if fmt.pal { 1 } else { 0 }) == pal8
  if components >= 2 {
    match_ = match_ && fmt.depth >= bpc && lw(1) == fmt.lw && lh(1) == fmt.lh
  }
  if components >= 3 {
    match_ = match_ && fmt.depth >= bpc && lw(2) == fmt.lw && lh(2) == fmt.lh
  }
  if components >= 4 {
    match_ = match_ && fmt.depth >= bpc && lw(3) == 0 && lh(3) == 0
  }
  match_
}

///|
/// `exp2fi`: 2^x as a single-precision value for an integer `x`, by the
/// bits of the float.
fn j2k_exp2fi(x : Int32) -> Double {
  ((x.to_int64() + 1023L) << 52).reinterpret_as_double()
}

///|
/// The decoder state of one picture (`Jpeg2000DecoderContext`).
priv struct J2kDec {
  mut g : J2kStream
  mut width : Int32
  mut height : Int32
  mut image_offset_x : Int32
  mut image_offset_y : Int32
  mut tile_offset_x : Int32
  mut tile_offset_y : Int32
  cbps : Array[Int32]
  mut has_ppm : Bool
  packed_headers : Array[Byte]
  mut packed_headers_stream : J2kStream
  cdx : Array[Int32]
  cdy : Array[Int32]
  mut precision : Int32
  mut ncomponents : Int32
  mut colour_space : Int32
  palette : Array[Int32]
  mut pal8 : Int32
  cdef : Array[Int32]
  mut tile_width : Int32
  mut tile_height : Int32
  mut numXtiles : Int32
  mut numYtiles : Int32
  mut dimx : Int32
  mut dimy : Int32
  codsty : Array[J2kCodingStyle]
  qntsty : Array[J2kQuantStyle]
  poc : J2kPoc
  roi_shift : Array[Int32]
  properties : Array[Int32]
  mut bit_index : Int32
  mut curtileno : Int32
  mut tile : Array[J2kTile]
  mut pix_fmt : J2kPixFmt
}

///|
fn j2k_new_dec(data : Bytes) -> J2kDec {
  J2kDec::{
    g: { data, pos: 0, size: data.length(), },
    width: 0,
    height: 0,
    image_offset_x: 0,
    image_offset_y: 0,
    tile_offset_x: 0,
    tile_offset_y: 0,
    cbps: Array::make(4, 0),
    has_ppm: false,
    packed_headers: [],
    packed_headers_stream: j2k_empty_stream(),
    cdx: Array::make(4, 0),
    cdy: Array::make(4, 0),
    precision: 0,
    ncomponents: 0,
    colour_space: 0,
    palette: Array::make(256, 0),
    pal8: 0,
    cdef: [-1, -1, -1, -1],
    tile_width: 0,
    tile_height: 0,
    numXtiles: 0,
    numYtiles: 0,
    dimx: 0,
    dimy: 0,
    codsty: [
      j2k_new_codsty(),
      j2k_new_codsty(),
      j2k_new_codsty(),
      j2k_new_codsty(),
    ],
    qntsty: [
      j2k_new_qntsty(),
      j2k_new_qntsty(),
      j2k_new_qntsty(),
      j2k_new_qntsty(),
    ],
    poc: j2k_new_poc(),
    roi_shift: Array::make(4, 0),
    properties: Array::make(4, 0),
    bit_index: 8,
    curtileno: -1,
    tile: [],
    pix_fmt: j2k_fallback_fmts[4],
  }
}

///|
/// Decode one JPEG 2000 picture (`jpeg2000_decode_frame`).
fn j2k_decode_frame(data : Bytes) -> Jpeg2000Image raise {
  if data.length() < 2 {
    raise Jpeg2000Failure("Invalid data")
  }
  let s = j2k_new_dec(data)

  // check if the image is in jp2 format
  let jp2 = data.length() >= 12 &&
    s.g.be32() == 12 &&
    s.g.be32() == 0x6a502020 &&
    s.g.be32() == 0x0d0a870a
  if jp2 {
    if !s.jp2_find_codestream() {
      raise Jpeg2000Failure("Could not find Jpeg2000 codestream atom.")
    }
  } else {
    s.g.seek(0)
  }
  while s.g.left() >= 3 && s.g.peek_be16() != m_soc {
    s.g.skip(1)
  }
  if s.g.be16() != m_soc {
    raise Jpeg2000Failure("SOC marker not present")
  }
  s.read_main_headers()
  if s.ncomponents == 0 {
    raise Jpeg2000Failure("Missing SIZ")
  }
  s.read_bitstream_packets()
  s.write_tiles()
}

///|
/// Decode a JPEG 2000 picture: a raw codestream or a JP2 file.
///
/// ```text
/// test {
///   assert_true(@libavcodec.av_jpeg2000_decode(b"") is Err(_))
/// }
/// ```
pub fn av_jpeg2000_decode(data : Bytes) -> Result[Jpeg2000Image, String] {
  Ok(j2k_decode_frame(data)) catch {
    Jpeg2000Failure(msg) => Err(msg)
    _ => Err("Invalid data")
  }
}

///|
/// `jpeg2000_read_bitstream_packets`: set up every tile and read its packets.
fn J2kDec::read_bitstream_packets(self : J2kDec) -> Unit raise {
  for tileno in 0..<(self.numXtiles * self.numYtiles) {
    let tile = self.tile[tileno]
    self.init_tile(tileno)
    self.decode_packets(tile)
  }
}

///|
/// `jp2_find_codestream`: walk the boxes of a JP2 file up to the codestream,
/// taking the colour space, the palette and the channel definition from the
/// header box. False when there is none in the first ten boxes.
fn J2kDec::jp2_find_codestream(self : J2kDec) -> Bool {
  let mut search_range = 10
  while search_range > 0 && self.g.left() >= 8 {
    let start = self.g.pos
    let size32 = self.g.be32().reinterpret_as_uint().to_int64()
    let atom = self.g.be32()
    let atom_size = if size32 == 1L {
      if self.g.left() < 8 || self.g.be32() != 0 {
        return false
      }
      self.g.be32().reinterpret_as_uint().to_int64()
    } else if size32 == 0L {
      (self.g.size - start).to_int64()
    } else {
      size32
    }
    let end = start.to_int64() + atom_size
    if end < self.g.pos.to_int64() || end > self.g.size.to_int64() {
      return false
    }
    let atom_end = end.to_int()
    if atom == 0x6a703263 {
      // jp2c
      self.g = { data: self.g.data, pos: self.g.pos, size: atom_end, }
      return true
    }
    if atom == 0x6a703268 {
      // jp2h
      while atom_end - self.g.pos >= 8 {
        let child_start = self.g.pos
        let child_size = self.g.be32()
        let child_type = self.g.be32()
        if child_size < 8 || child_size > atom_end - child_start {
          return false
        }
        let child_end = child_start + child_size
        self.read_jp2_header_box(child_type, child_size - 8, child_end)
        self.g.seek(child_end)
      }
    } else {
      search_range = search_range - 1
    }
    self.g.seek(atom_end)
  }
  false
}

///|
/// One box of the `jp2h` header box, `colr`, `pclr` or `cdef`.
fn J2kDec::read_jp2_header_box(
  self : J2kDec,
  atom2 : Int32,
  size : Int32,
  atom2_end : Int32,
) -> Unit {
  if atom2 == 0x636f6c72 && size >= 7 {
    // colr
    let colour_method = self.g.byte()
    self.g.skip(2)
    if colour_method == 1 {
      self.colour_space = self.g.be32()
    }
  } else if atom2 == 0x70636c72 && size >= 6 {
    // pclr
    let colour_count = self.g.be16()
    let colour_channels = self.g.byte().to_int()
    let d0 = (self.g.byte().to_int() & 0x7f) + 1
    let d1 = (self.g.byte().to_int() & 0x7f) + 1
    let d2 = (self.g.byte().to_int() & 0x7f) + 1
    let needed = ((d0 + 7) >> 3) * colour_count +
      ((d1 + 7) >> 3) * colour_count +
      ((d2 + 7) >> 3) * colour_count
    if colour_count > 256 ||
      colour_channels != 3 ||
      d0 > 16 ||
      d1 > 16 ||
      d2 > 16 ||
      size - 6 < needed {
      self.g.seek(atom2_end)
    } else {
      self.pal8 = 1
      for i in 0..<colour_count {
        let r = self.jp2_palette_entry(d0)
        let g = self.jp2_palette_entry(d1)
        let b = self.jp2_palette_entry(d2)
        self.palette[i] = 0xff000000 | (r << 16) | (g << 8) | b
      }
    }
  } else if atom2 == 0x63646566 && size >= 2 {
    // cdef
    let mut n = j2k_min(self.g.be16(), (size - 2) / 6)
    while n > 0 {
      let cn = self.g.be16()
      ignore(self.g.be16())
      let asoc = self.g.be16()
      if cn < 4 && asoc < 4 {
        self.cdef[cn] = asoc
      }
      n = n - 1
    }
  }
}

///|
/// One entry of a `pclr` box of `depth` bits, scaled to eight bits.
fn J2kDec::jp2_palette_entry(self : J2kDec, depth : Int32) -> Int32 {
  if depth <= 8 {
    let v = self.g.byte().to_int() << (8 - depth)
    v | (v >> depth)
  } else {
    self.g.be16() >> (depth - 8)
  }
}

///|
/// One bit of a packet header at a time, with the bit stuffing of B.10.1:
/// the byte behind an `ff` starts with a zero bit that is skipped.
fn J2kDec::get_bits(self : J2kDec, n : Int32) -> Int32 {
  let mut res = 0
  for _ in 0..<n {
    res = res << 1
    if self.bit_index == 0 {
      self.bit_index = 7 + (if self.g.byte() != 0xff { 1 } else { 0 })
    }
    self.bit_index = self.bit_index - 1
    res = res | ((self.g.peek().to_int() >> self.bit_index) & 1)
  }
  res
}

///|
/// `jpeg2000_flush`: go to the first byte behind the packet header.
fn J2kDec::flush(self : J2kDec) -> Unit {
  if self.g.byte() == 0xff {
    self.g.skip(1)
  }
  self.bit_index = 8
}

///|
/// `tag_tree_decode`: the value of the leaf `node` of a tag tree, decoded up
/// to `threshold`.
fn J2kDec::tag_tree_decode(
  self : J2kDec,
  nodes : Array[J2kTgtNode],
  node : Int32,
  threshold : Int32,
) -> Int32 {
  let stack : Array[Int32] = []
  let mut cur = node
  while cur >= 0 && nodes[cur].vis == 0 {
    stack.push(cur)
    cur = nodes[cur].parent
  }
  let mut curval = if cur >= 0 {
    nodes[cur].val
  } else {
    nodes[stack[stack.length() - 1]].val
  }
  let mut sp = stack.length() - 1
  while curval < threshold && sp >= 0 {
    if curval < nodes[stack[sp]].val {
      curval = nodes[stack[sp]].val
    }
    while curval < threshold {
      if self.get_bits(1) > 0 {
        nodes[stack[sp]].vis = nodes[stack[sp]].vis + 1
        break
      } else {
        curval = curval + 1
      }
    }
    nodes[stack[sp]].val = curval
    sp = sp - 1
  }
  curval
}

///|
/// `get_siz`: the size of the image, its tiles and its components, and the
/// pixel format they give.
fn J2kDec::get_siz(self : J2kDec) -> Unit raise {
  if self.g.left() < 36 {
    raise Jpeg2000Failure("Insufficient space for SIZ")
  }
  let profile = self.g.be16() // Rsiz
  self.width = self.g.be32()
  self.height = self.g.be32()
  self.image_offset_x = self.g.be32()
  self.image_offset_y = self.g.be32()
  self.tile_width = self.g.be32()
  self.tile_height = self.g.be32()
  self.tile_offset_x = self.g.be32()
  self.tile_offset_y = self.g.be32()
  let ncomponents = self.g.be16()
  if self.width <= 0 ||
    self.height <= 0 ||
    self.width.to_int64() * self.height.to_int64() >= j2k_max_pixels.to_int64() {
    raise Jpeg2000Failure("PATCHWELCOME: Large Dimensions")
  }
  if ncomponents <= 0 {
    raise Jpeg2000Failure("Invalid number of components")
  }
  if ncomponents > 4 {
    raise Jpeg2000Failure("PATCHWELCOME: Support for \{ncomponents} components")
  }
  if self.tile_offset_x < 0 ||
    self.tile_offset_y < 0 ||
    self.image_offset_x < self.tile_offset_x ||
    self.image_offset_y < self.tile_offset_y ||
    self.tile_width.to_int64() + self.tile_offset_x.to_int64() <=
    self.image_offset_x.to_int64() ||
    self.tile_height.to_int64() + self.tile_offset_y.to_int64() <=
    self.image_offset_y.to_int64() {
    raise Jpeg2000Failure("Tile offsets are invalid")
  }
  if self.image_offset_x >= self.width || self.image_offset_y >= self.height {
    raise Jpeg2000Failure("image offsets outside image")
  }
  self.ncomponents = ncomponents
  if self.tile_width <= 0 || self.tile_height <= 0 {
    raise Jpeg2000Failure("Invalid tile dimension")
  }
  if self.g.left() < 3 * ncomponents {
    raise Jpeg2000Failure("Insufficient space for components in SIZ")
  }

  // without a channel definition every component but the last is its own
  // channel
  for i in 0..<ncomponents {
    if self.cdef[i] < 0 {
      for j in 0..<ncomponents {
        self.cdef[j] = j + 1
      }
      if (ncomponents & 1) == 0 {
        self.cdef[ncomponents - 1] = 0
      }
      break
    }
  }
  let mut cdef_used = 0
  for i in 0..<ncomponents {
    cdef_used = cdef_used | (1 << self.cdef[i])
  }
  if cdef_used != [0, 2, 3, 14, 15][ncomponents] {
    raise Jpeg2000Failure("Invalid channel definition")
  }
  let mut log2_chroma_wh = 0
  for i in 0..<ncomponents {
    let x = self.g.byte().to_int()
    self.cbps[i] = (x & 0x7f) + 1
    if self.cbps[i] > 16 {
      raise Jpeg2000Failure("JPEG 2000 component precision exceeds 16 bits")
    }
    if self.cbps[i] > self.precision {
      self.precision = self.cbps[i]
    }
    self.cdx[i] = self.g.byte().to_int()
    self.cdy[i] = self.g.byte().to_int()
    if self.cdx[i] == 0 ||
      self.cdx[i] == 3 ||
      self.cdx[i] > 4 ||
      self.cdy[i] == 0 ||
      self.cdy[i] == 3 ||
      self.cdy[i] > 4 {
      raise Jpeg2000Failure("Invalid sample separation")
    }
    let remapped = if self.cdef[i] > 0 {
      self.cdef[i] - 1
    } else {
      ncomponents - 1
    }
    log2_chroma_wh = log2_chroma_wh |
      (self.cdy[i] >> 1 << (remapped * 4)) |
      (self.cdx[i] >> 1 << (remapped * 4 + 2))
  }
  self.numXtiles = j2k_ceildiv(self.width - self.tile_offset_x, self.tile_width)
  self.numYtiles = j2k_ceildiv(
    self.height - self.tile_offset_y,
    self.tile_height,
  )
  let ntiles = self.numXtiles.to_int64() * self.numYtiles.to_int64()

  // every tile needs at least a SOT and a SOD (14 bytes), and its state
  // takes about 3200 bytes in FFmpeg
  if ntiles * 3200 > 0x7fffffffL || ntiles * 14 > self.g.size.to_int64() {
    self.numXtiles = 0
    self.numYtiles = 0
    raise Jpeg2000Failure("EINVAL: too many tiles")
  }
  let tiles : Array[J2kTile] = []
  for _i in 0..<(self.numXtiles * self.numYtiles) {
    tiles.push(j2k_new_tile(ncomponents))
  }
  self.tile = tiles

  // the size of the picture is the largest component
  let o_dimx = self.width - self.image_offset_x
  let o_dimy = self.height - self.image_offset_y
  let mut dimx = j2k_ceildiv(o_dimx, self.cdx[0])
  let mut dimy = j2k_ceildiv(o_dimy, self.cdy[0])
  for i in 1..<ncomponents {
    dimx = j2k_max(dimx, j2k_ceildiv(o_dimx, self.cdx[i]))
    dimy = j2k_max(dimy, j2k_ceildiv(o_dimy, self.cdy[i]))
  }
  self.dimx = dimx
  self.dimy = dimy
  let possible_fmts = if profile == 3 || profile == 4 {
    j2k_xyz_pix_fmts()
  } else if self.colour_space == 16 {
    j2k_rgb_pix_fmts
  } else if self.colour_space == 17 {
    j2k_gray_pix_fmts
  } else if self.colour_space == 18 {
    j2k_yuv_pix_fmts
  } else {
    j2k_all_pix_fmts()
  }
  let mut found = false
  for fmt in possible_fmts {
    if j2k_pix_fmt_match(
        fmt,
        ncomponents,
        self.precision,
        log2_chroma_wh,
        self.pal8,
      ) {
      self.pix_fmt = fmt
      found = true
      break
    }
  }
  if !found {
    // the last resort of get_siz
    if ncomponents == 4 &&
      self.cdx[0] == 1 &&
      self.cdy[0] == 1 &&
      self.cdx[1] == 1 &&
      self.cdy[1] == 1 &&
      self.cdx[2] == self.cdx[3] &&
      self.cdy[2] == self.cdy[3] &&
      self.precision == 8 &&
      self.cdx[2] == 2 &&
      self.cdy[2] == 2 &&
      self.pal8 == 0 {
      self.pix_fmt = j2k_fallback_fmt("yuva420p")
      self.cdef[0] = 0
      self.cdef[1] = 1
      self.cdef[2] = 2
      self.cdef[3] = 3
      found = true
    } else if ncomponents == 3 &&
      self.precision == 8 &&
      self.cdx[0] == self.cdx[1] &&
      self.cdx[0] == self.cdx[2] &&
      self.cdy[0] == self.cdy[1] &&
      self.cdy[0] == self.cdy[2] {
      self.pix_fmt = j2k_fallback_fmt("rgb24")
      found = true
    } else if ncomponents == 2 &&
      self.precision == 8 &&
      self.cdx[0] == self.cdx[1] &&
      self.cdy[0] == self.cdy[1] {
      self.pix_fmt = j2k_fallback_fmt("ya8")
      found = true
    } else if ncomponents == 2 &&
      self.precision == 16 &&
      self.cdx[0] == self.cdx[1] &&
      self.cdy[0] == self.cdy[1] {
      self.pix_fmt = j2k_fallback_fmt("ya16le")
      found = true
    } else if ncomponents == 1 && self.precision == 8 {
      self.pix_fmt = j2k_fallback_fmt("gray")
      found = true
    } else if ncomponents == 1 && self.precision == 12 {
      self.pix_fmt = j2k_fallback_fmt("gray16le")
      found = true
    }
  }
  if !found {
    raise Jpeg2000Failure(
      "PATCHWELCOME: Unknown pix_fmt, colour_space: \{self.colour_space}, components: \{ncomponents}, precision: \{self.precision}",
    )
  }
}

///|
fn j2k_max(a : Int32, b : Int32) -> Int32 {
  if a > b {
    a
  } else {
    b
  }
}

///|
/// `av_clip`
fn j2k_clip(x : Int32, lo : Int32, hi : Int32) -> Int32 {
  if x < lo {
    lo
  } else if x > hi {
    hi
  } else {
    x
  }
}

///|
/// `get_cap`: the extended capabilities (`CAP`). Only the HT block coder of
/// part 15 is noted, and it is not supported.
fn J2kDec::get_cap(self : J2kDec) -> Unit raise {
  if self.g.left() < 6 {
    raise Jpeg2000Failure("Underflow while parsing the CAP marker")
  }
  let pcap = self.g.be32()
  let is_ht = (pcap >> (31 - 14)) & 1
  for i in 0..<32 {
    if ((pcap >> (31 - i)) & 1) != 0 {
      ignore(self.g.be16())
    }
  }
  if is_ht == 1 {
    raise Jpeg2000Failure("PATCHWELCOME: HT block coder")
  }
}

///|
/// `get_cox`: the common part of `COD` and `COC`.
fn J2kDec::get_cox(self : J2kDec, c : J2kCodingStyle) -> Unit raise {
  if self.g.left() < 5 {
    raise Jpeg2000Failure("Insufficient space for COX")
  }

  // nreslevels is the number of decomposition levels plus one
  c.nreslevels = self.g.byte().to_int() + 1
  if c.nreslevels >= max_reslevels {
    raise Jpeg2000Failure("nreslevels is invalid")
  }
  c.nreslevels2decode = c.nreslevels
  c.log2_cblk_width = (self.g.byte().to_int() & 15) + 2
  c.log2_cblk_height = (self.g.byte().to_int() & 15) + 2
  if c.log2_cblk_width > 10 ||
    c.log2_cblk_height > 10 ||
    c.log2_cblk_width + c.log2_cblk_height > 12 {
    raise Jpeg2000Failure("cblk size invalid")
  }
  c.cblk_style = self.g.byte().to_int()
  if (c.cblk_style & 0xc0) != 0 {
    raise Jpeg2000Failure("PATCHWELCOME: HT block coder")
  }
  c.transform = self.g.byte().to_int()
  if c.transform != dwt53 && c.transform != dwt97 {
    raise Jpeg2000Failure("Invalid wavelet transform")
  }
  if (c.csty & csty_prec) != 0 {
    for i in 0..<c.nreslevels {
      let byte = self.g.byte().to_int()
      c.log2_prec_widths[i] = byte & 0x0f
      c.log2_prec_heights[i] = (byte >> 4) & 0x0f
      if i > 0 && (c.log2_prec_widths[i] == 0 || c.log2_prec_heights[i] == 0) {
        raise Jpeg2000Failure("PPx or PPy invalid")
      }
    }
  } else {
    for i in 0..<max_reslevels {
      c.log2_prec_widths[i] = 15
      c.log2_prec_heights[i] = 15
    }
  }
}

///|
/// `get_cod`: the default coding style of every component without a `COC`.
fn J2kDec::get_cod(
  self : J2kDec,
  codsty : Array[J2kCodingStyle],
  properties : Array[Int32],
) -> Unit raise {
  if self.g.left() < 5 {
    raise Jpeg2000Failure("Insufficient space for COD")
  }
  let tmp = j2k_new_codsty()
  tmp.csty = self.g.byte().to_int()
  tmp.prog_order = self.g.byte().to_int()
  tmp.nlayers = self.g.be16()
  if tmp.prog_order > pgod_cprl || tmp.nlayers == 0 {
    raise Jpeg2000Failure("Invalid COD progression order or layer count")
  }
  tmp.mct = self.g.byte().to_int()
  if tmp.mct != 0 && self.ncomponents < 3 {
    raise Jpeg2000Failure("MCT with too few components")
  }
  self.get_cox(tmp)
  tmp.init = true
  for compno in 0..<self.ncomponents {
    if (properties[compno] & had_coc) == 0 {
      codsty[compno] = j2k_copy_codsty(tmp)
    }
  }
}

///|
/// `get_coc`: the coding style of one component; the SOP and EPH bits of the
/// `COD` stay.
fn J2kDec::get_coc(
  self : J2kDec,
  codsty : Array[J2kCodingStyle],
  properties : Array[Int32],
) -> Unit raise {
  if self.g.left() < 2 {
    raise Jpeg2000Failure("Insufficient space for COC")
  }
  let compno = self.g.byte().to_int()
  if compno >= self.ncomponents {
    raise Jpeg2000Failure("Invalid compno")
  }
  let c = codsty[compno]
  let keep = c.csty & (csty_eph | csty_sop)
  c.csty = self.g.byte().to_int() | keep
  self.get_cox(c)
  properties[compno] = properties[compno] | had_coc
  c.init = true
}

///|
/// `get_rgn`: the region of interest shift of a component.
fn J2kDec::get_rgn(self : J2kDec, n : Int32) -> Unit raise {
  ignore(n)
  let compno = self.g.byte().to_int()
  if self.g.byte() != 0 {
    raise Jpeg2000Failure("Invalid RGN header")
  }
  if compno < self.ncomponents {
    if self.curtileno < 0 {
      let v = self.g.byte().to_int()
      if v > 30 {
        raise Jpeg2000Failure("PATCHWELCOME: ROI shift")
      }
      self.roi_shift[compno] = v
    } else {
      let tile = self.tile[self.curtileno]
      if tile.tp_idx != 0 {
        raise Jpeg2000Failure("RGN in a tile part other than the first")
      }
      let v = self.g.byte().to_int()
      if v > 30 {
        raise Jpeg2000Failure("PATCHWELCOME: ROI shift")
      }
      tile.comp[compno].roi_shift = v
    }
  } else {
    raise Jpeg2000Failure("Invalid RGN component")
  }
}

///|
/// `get_qcx`: the common part of `QCD` and `QCC`. `n` is the length of the
/// marker segment the exponents still take.
fn J2kDec::get_qcx(self : J2kDec, n : Int32, q : J2kQuantStyle) -> Unit raise {
  if self.g.left() < 1 {
    raise Jpeg2000Failure("Invalid data")
  }
  let x = self.g.byte().to_int() // Sqcd
  q.nguardbits = x >> 5
  q.quantsty = x & 0x1f
  if q.quantsty == 0 {
    // no quantization
    let n = n - 3
    if self.g.left() < n || n > max_declevels * 3 {
      raise Jpeg2000Failure("Invalid data")
    }
    for i in 0..<n {
      q.expn[i] = self.g.byte().to_int() >> 3
    }
  } else if q.quantsty == 1 {
    // scalar derived
    if self.g.left() < 2 {
      raise Jpeg2000Failure("Invalid data")
    }
    let x = self.g.be16()
    q.expn[0] = x >> 11
    q.mant[0] = x & 0x7ff
    for i in 1..<(max_declevels * 3) {
      q.expn[i] = j2k_max(0, q.expn[0] - (i - 1) / 3)
      q.mant[i] = q.mant[0]
    }
  } else {
    // scalar expounded
    let n = (n - 3) >> 1
    if self.g.left() < 2 * n || n > max_declevels * 3 {
      raise Jpeg2000Failure("Invalid data")
    }
    for i in 0..<n {
      let x = self.g.be16()
      q.expn[i] = x >> 11
      q.mant[i] = x & 0x7ff
    }
  }
}

///|
/// `get_qcd`: the default quantization of every component without a `QCC`.
fn J2kDec::get_qcd(
  self : J2kDec,
  n : Int32,
  qntsty : Array[J2kQuantStyle],
  properties : Array[Int32],
) -> Unit raise {
  let tmp = j2k_new_qntsty()
  self.get_qcx(n, tmp)
  for compno in 0..<self.ncomponents {
    if (properties[compno] & had_qcc) == 0 {
      qntsty[compno] = j2k_copy_qntsty(tmp)
    }
  }
}

///|
/// `get_qcc`: the quantization of one component.
fn J2kDec::get_qcc(
  self : J2kDec,
  n : Int32,
  qntsty : Array[J2kQuantStyle],
  properties : Array[Int32],
) -> Unit raise {
  if self.g.left() < 1 {
    raise Jpeg2000Failure("Invalid data")
  }
  let compno = self.g.byte().to_int()
  if compno >= self.ncomponents {
    raise Jpeg2000Failure("Invalid compno")
  }
  properties[compno] = properties[compno] | had_qcc
  self.get_qcx(n - 1, qntsty[compno])
}

///|
/// `get_poc`: the progression order changes of a marker segment, added to
/// the ones known already.
fn J2kDec::get_poc(self : J2kDec, size : Int32, p : J2kPoc) -> Unit raise {
  if self.g.left() < 5 || size < 9 {
    raise Jpeg2000Failure("Insufficient space for POC")
  }
  let nb = (size - 2) / 7
  if nb > j2k_poc_max {
    raise Jpeg2000Failure("PATCHWELCOME: Too many POCs")
  }
  let tmp : Array[J2kPocEntry] = []
  for _i in 0..<nb {
    let rs = self.g.byte().to_int()
    let cs = self.g.byte().to_int()
    let lye = self.g.be16()
    let re = self.g.byte().to_int()
    let mut ce = self.g.byte().to_int()
    let prog = self.g.byte().to_int()
    if ce == 0 {
      ce = 256
    }
    if ce > self.ncomponents {
      ce = self.ncomponents
    }
    if rs >= re || re > 33 || cs >= ce || ce > self.ncomponents || lye == 0 {
      raise Jpeg2000Failure("POC Entry is invalid")
    }
    tmp.push({ lye, cs, ce, rs, re, p: prog, })
  }
  if p.poc.length() == 0 || p.is_default {
    p.poc = tmp
  } else {
    if p.poc.length() + nb > j2k_poc_max {
      raise Jpeg2000Failure("Insufficient space for POC")
    }
    for e in tmp {
      p.poc.push(e)
    }
  }
  p.is_default = false
}

///|
/// `get_sot`: the start of a tile-part; the first tile-part of a tile takes
/// the coding styles of the main header.
fn J2kDec::get_sot(self : J2kDec, n : Int32) -> Unit raise {
  if self.g.left() < 8 {
    raise Jpeg2000Failure("Invalid data")
  }
  self.curtileno = 0
  let isot = self.g.be16()
  if isot >= self.numXtiles * self.numYtiles {
    raise Jpeg2000Failure("Invalid data")
  }
  self.curtileno = isot
  let mut psot = self.g.be32().to_int64() & 0xffffffffL
  let tpsot = self.g.byte().to_int()
  ignore(self.g.byte().to_int()) // TNsot
  let room = self.g.left().to_int64() + n.to_int64()
  if psot == 0 {
    psot = room
  }
  if psot > room {
    raise Jpeg2000Failure("Psot too big")
  }
  if tpsot >= 32 {
    raise Jpeg2000Failure("PATCHWELCOME: Too many tile parts")
  }
  let tile = self.tile[isot]
  tile.tp_idx = tpsot
  let tp = tile.tile_part[tpsot]
  tp.tp_end = self.g.pos + psot.to_int() - n - 2
  if tpsot == 0 {
    // copy defaults
    for i in 0..<self.ncomponents {
      tile.codsty[i] = j2k_copy_codsty(self.codsty[i])
      tile.qntsty[i] = j2k_copy_qntsty(self.qntsty[i])
    }
    tile.poc.poc = self.poc.poc.copy()
    tile.poc.is_default = true
  }
}

///|
/// `get_tlm`: the tile-part lengths, skipped.
fn J2kDec::get_tlm(self : J2kDec, n : Int32) -> Unit raise {
  ignore(self.g.byte()) // Ztlm
  let stlm = self.g.byte().to_int()
  let st = (stlm >> 4) & 0x03
  if st == 0x03 {
    raise Jpeg2000Failure("TLM marker contains invalid ST value")
  }
  let sp = (stlm >> 6) & 0x01
  let tile_tlm = ((n - 4) / ((sp + 1) * 2 + st)) & 0xff
  for _i in 0..<tile_tlm {
    if st == 1 {
      ignore(self.g.byte())
    } else if st == 2 {
      ignore(self.g.be16())
    }
    if sp == 0 {
      ignore(self.g.be16())
    } else {
      ignore(self.g.be32())
    }
  }
}

///|
/// `get_plt`: the packet lengths of a tile-part, skipped; the last length
/// must end there.
fn J2kDec::get_plt(self : J2kDec, n : Int32) -> Unit raise {
  if n < 4 {
    raise Jpeg2000Failure("Invalid data")
  }
  ignore(self.g.byte()) // Zplt
  let mut v = 0
  for _i in 0..<(n - 3) {
    v = self.g.byte().to_int()
  }
  if (v & 0x80) != 0 {
    raise Jpeg2000Failure("Invalid data")
  }
}

///|
/// `get_ppm`: the packed packet headers of the main header.
fn J2kDec::get_ppm(self : J2kDec, n : Int32) -> Unit raise {
  if n < 3 {
    raise Jpeg2000Failure("Invalid length for PPM data")
  }
  ignore(self.g.byte()) // Zppm
  for _i in 0..<(n - 3) {
    self.packed_headers.push(self.g.byte())
  }
  self.has_ppm = true
}

///|
/// `get_ppt`: the packed packet headers of a tile.
fn J2kDec::get_ppt(self : J2kDec, n : Int32) -> Unit raise {
  if n < 3 {
    raise Jpeg2000Failure("Invalid length for PPT data")
  }
  if self.curtileno < 0 {
    raise Jpeg2000Failure("Invalid data")
  }
  let tile = self.tile[self.curtileno]
  if tile.tp_idx != 0 {
    raise Jpeg2000Failure(
      "PPT marker can occur only on first tile part of a tile",
    )
  }
  tile.has_ppt = true
  ignore(self.g.byte()) // Zppt
  for _i in 0..<(n - 3) {
    tile.packed_headers.push(self.g.byte())
  }
}

///|
/// `jpeg2000_read_main_headers`: from behind `SOC` up to `EOC`, the tile-part
/// data included.
fn J2kDec::read_main_headers(self : J2kDec) -> Unit raise {
  let mut in_tile_headers = false
  while true {
    if self.g.left() < 2 {
      // Missing EOC
      return
    }
    let marker = self.g.be16()
    let oldpos = self.g.pos
    if marker >= 0xff30 && marker <= 0xff3f {
      continue
    }
    if marker == m_sod {
      if self.numXtiles * self.numYtiles == 0 {
        raise Jpeg2000Failure("Missing SIZ")
      }
      if self.curtileno < 0 {
        raise Jpeg2000Failure("Missing SOT")
      }
      let tile = self.tile[self.curtileno]
      let tp = tile.tile_part[tile.tp_idx]
      if tp.tp_end < self.g.pos {
        raise Jpeg2000Failure("Invalid tpend")
      }
      if self.has_ppm {
        // the packed headers of this tile-part: a length, then the bytes
        let size = self.packed_headers_stream.be32()
        if size < 0 || self.packed_headers_stream.left() < size {
          raise Jpeg2000Failure("Invalid data")
        }
        let at = self.packed_headers_stream.pos
        tp.header_tpg = J2kStream::{
          data: self.packed_headers_stream.data,
          pos: at,
          size: at + size,
        }
        self.packed_headers_stream.skip(size)
      }
      if tile.has_ppt && tile.tp_idx == 0 {
        tile.packed_headers_stream = J2kStream::{
          data: Bytes::from_array(tile.packed_headers),
          pos: 0,
          size: tile.packed_headers.length(),
        }
      }
      tp.tpg = J2kStream::{
        data: self.g.data,
        pos: self.g.pos,
        size: tp.tp_end,
      }
      self.g.pos = tp.tp_end
      continue
    }
    if marker == m_eoc {
      return
    }
    let len = self.g.be16()
    if len < 2 || self.g.left() < len - 2 {
      // Missing EOC Marker
      return
    }

    // behind the first SOT the coding styles belong to the current tile
    let mut codsty : Array[J2kCodingStyle] = self.codsty
    let mut qntsty : Array[J2kQuantStyle] = self.qntsty
    let mut properties : Array[Int32] = self.properties
    let mut poc : J2kPoc = self.poc
    let in_tile = in_tile_headers && self.curtileno >= 0
    if in_tile {
      let tile = self.tile[self.curtileno]
      codsty = tile.codsty
      qntsty = tile.qntsty
      properties = tile.properties
      poc = tile.poc
    }
    match marker {
      _ if marker == m_siz =>
        if self.ncomponents != 0 {
          raise Jpeg2000Failure("Duplicate SIZ")
        } else {
          self.get_siz()
        }
      _ if marker == m_cap =>
        if self.ncomponents == 0 {
          raise Jpeg2000Failure("CAP marker segment shall come after SIZ")
        } else {
          self.get_cap()
        }
      _ if marker == m_coc => self.get_coc(codsty, properties)
      _ if marker == m_cod => self.get_cod(codsty, properties)
      _ if marker == m_rgn => self.get_rgn(len)
      _ if marker == m_qcc => self.get_qcc(len, qntsty, properties)
      _ if marker == m_qcd => self.get_qcd(len, qntsty, properties)
      _ if marker == m_poc => self.get_poc(len, poc)
      _ if marker == m_sot => {
        if !in_tile_headers {
          in_tile_headers = true
          if self.has_ppm {
            self.packed_headers_stream = J2kStream::{
              data: Bytes::from_array(self.packed_headers),
              pos: 0,
              size: self.packed_headers.length(),
            }
          }
        }
        self.get_sot(len)
      }
      _ if marker == m_plm || marker == m_com => self.g.skip(len - 2)
      _ if marker == m_crg =>
        if self.ncomponents * 4 != len - 2 {
          raise Jpeg2000Failure("Invalid CRG marker")
        } else {
          self.g.skip(len - 2)
        }
      _ if marker == m_tlm => self.get_tlm(len)
      _ if marker == m_plt => self.get_plt(len)
      _ if marker == m_ppm =>
        if in_tile_headers {
          raise Jpeg2000Failure("PPM Marker can only be in Main header")
        } else {
          self.get_ppm(len)
        }
      _ if marker == m_ppt =>
        if self.has_ppm {
          raise Jpeg2000Failure("Cannot have both PPT and PPM marker")
        } else {
          self.get_ppt(len)
        }
      _ if marker == m_cpf =>
        if self.g.left() < len - 2 {
          raise Jpeg2000Failure("Invalid data")
        } else {
          self.g.skip(len - 2)
        }
      _ => self.g.skip(len - 2)
    }
    if self.g.pos - oldpos != len {
      raise Jpeg2000Failure("error during processing marker segment")
    }
  }
}

///|
/// `init_tile`: the coordinates and the subband structure of a tile.
fn J2kDec::init_tile(self : J2kDec, tileno : Int32) -> Unit raise {
  let tilex = tileno % self.numXtiles
  let tiley = tileno / self.numXtiles
  let tile = self.tile[tileno]
  tile.coord[0] = j2k_clip(
    (tilex.to_int64() * self.tile_width.to_int64() +
    self.tile_offset_x.to_int64()).to_int(),
    self.image_offset_x,
    self.width,
  )
  tile.coord[1] = j2k_clip(
    ((tilex + 1).to_int64() * self.tile_width.to_int64() +
    self.tile_offset_x.to_int64()).to_int(),
    self.image_offset_x,
    self.width,
  )
  tile.coord[2] = j2k_clip(
    (tiley.to_int64() * self.tile_height.to_int64() +
    self.tile_offset_y.to_int64()).to_int(),
    self.image_offset_y,
    self.height,
  )
  tile.coord[3] = j2k_clip(
    ((tiley + 1).to_int64() * self.tile_height.to_int64() +
    self.tile_offset_y.to_int64()).to_int(),
    self.image_offset_y,
    self.height,
  )
  for compno in 0..<self.ncomponents {
    let codsty = tile.codsty[compno]
    let qntsty = tile.qntsty[compno]
    let mut roi_shift = tile.comp[compno].roi_shift
    if roi_shift == 0 {
      roi_shift = self.roi_shift[compno]
    }
    if !codsty.init {
      raise Jpeg2000Failure("Invalid data")
    }
    tile.comp[compno] = j2k_init_component(
      tile.coord,
      codsty,
      qntsty,
      self.cbps[compno],
      self.cdx[compno],
      self.cdy[compno],
      roi_shift,
    )
  }
}
