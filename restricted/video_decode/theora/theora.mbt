///|
/// MoonBit port of the VP3/Theora video decoder of FFmpeg 9.0.3:
/// `libavcodec/vp3.c` (frame/header/setup decoding), `libavcodec/vp3dsp.c`
/// (IDCT and loop filter), `libavcodec/vp3data.h` (fixed VP3 tables),
/// `libavcodec/xiph.c` (`avpriv_split_xiph_headers`), the 8x8 half-pel
/// paths of `libavcodec/hpeldsp.c` and the 8-bit edge emulation of
/// `libavcodec/videodsp_template.c`.
///
/// Original FFmpeg code is LGPL-2.1-or-later:
/// Copyright (C) 2003-2004 The FFmpeg project
/// Copyright (c) 2019 Peter Ross
/// Copyright (C) 2007 The FFmpeg Project
/// Copyright (C) 2004 The FFmpeg project
/// Copyright (c) 2000, 2001 Fabrice Bellard
/// Copyright (c) 2002-2004 Michael Niedermayer <michaelni@gmx.at>
/// Copyright (c) 2001-2003 BERO <bero@geocities.co.jp>
/// Copyright (c) 2011 Oskar Arvidsson
/// Copyright (c) 2002-2012 Michael Niedermayer
/// Copyright (C) 2012 Ronald S. Bultje
/// This port keeps the same license and notices. Ported on 2026-12-16.
///
/// Scope: 8-bit Theora (yuv420p, yuv422p, yuv444p) and On2 VP3 (versions
/// 0/1, yuv420p), using the decoder's own Huffman/quant/loop-filter setup
/// from Theora headers (or the fixed VP3 tables). VP4 (`version >= 2`),
/// 10-bit Theora and old Theora with the unsupported picture layout are
/// rejected and counted as errors. One picture per packet; header packets
/// embedded in the packet stream reconfigure the decoder like FFmpeg.

///|
/// One decoded Theora/VP3 picture. `width`/`height` are the visible
/// (cropped) dimensions and `data` packs the visible planes Y, Cb, Cr;
/// `coded_width`/`coded_height` and the offsets describe the uncropped
/// Theora frame. `offset_y` is measured from the top of the coded frame.
pub struct TheoraFrame {
  width : Int32
  height : Int32
  coded_width : Int32
  coded_height : Int32
  pix_fmt : String
  log2_chroma_w : Int32
  log2_chroma_h : Int32
  offset_x : Int32
  offset_y : Int32
  keyframe : Bool
  data : Bytes
}

///|
/// A decoded reference/current frame buffer: three tightly packed coded
/// planes with the FFmpeg output polarity applied by the render stride.
priv struct Vp3FrameBuf {
  planes : Array[Array[Byte]]
  pw : Array[Int]
  ph : Array[Int]
}

///|
fn vp3_frame_alloc(
  width : Int,
  height : Int,
  sx : Int,
  sy : Int,
) -> Vp3FrameBuf {
  let w0 = width
  let h0 = height
  let w1 = width >> sx
  let h1 = height >> sy
  let planes : Array[Array[Byte]] = [
    Array::make(w0 * h0, b'\x00'),
    Array::make(w1 * h1, b'\x00'),
    Array::make(w1 * h1, b'\x00'),
  ]
  { planes, pw: [w0, w1, w1], ph: [h0, h1, h1] }
}

///|
/// The VP3/Theora decoder state, mirroring `Vp3DecodeContext` for the
/// features this port implements.
pub struct TheoraDecoder {
  priv is_theora : Bool
  priv mut initialized : Bool
  priv mut errors : Int
  /// `s->theora`: Theora bitstream version (0 for standalone VP3).
  priv mut theora_version : Int
  priv mut theora_tables : Bool
  priv mut theora_header : Bool
  /// `s->version`: VP3 coding version (0/1); 1 for Theora.
  priv mut version : Int
  priv mut width : Int
  priv mut height : Int
  priv mut visible_width : Int
  priv mut visible_height : Int
  priv mut offset_x : Int
  priv mut offset_y : Int
  priv mut pix_fmt : String
  priv mut chroma_x_shift : Int
  priv mut chroma_y_shift : Int
  priv mut flipped_image : Bool
  priv mut keyframe : Bool
  priv mut skip_loop_filter : Bool
  priv mut nqps : Int
  priv qps : Array[Int]
  priv mut last : Vp3FrameBuf?
  priv mut golden : Vp3FrameBuf?

  // geometry
  priv mut y_superblock_width : Int
  priv mut y_superblock_height : Int
  priv mut y_superblock_count : Int
  priv mut c_superblock_width : Int
  priv mut c_superblock_height : Int
  priv mut c_superblock_count : Int
  priv mut u_superblock_start : Int
  priv mut v_superblock_start : Int
  priv mut superblock_count : Int
  priv mut macroblock_width : Int
  priv mut macroblock_height : Int
  priv mut macroblock_count : Int
  priv mut fw0 : Int
  priv mut fh0 : Int
  priv mut fw1 : Int
  priv mut fh1 : Int
  priv mut fragment_count : Int
  priv fragment_start : Array[Int]
  priv fragment_width : Array[Int]
  priv fragment_height : Array[Int]

  // per-frame arrays
  priv mut frag_dc : Array[Int]
  priv mut frag_mode : Array[Int]
  priv mut frag_qpi : Array[Int]
  priv mut motion_val0 : Array[Int]
  priv mut motion_val1 : Array[Int]
  priv mut superblock_coding : Array[Int]
  priv mut superblock_fragments : Array[Int]
  priv mut macroblock_coding : Array[Int]
  priv mut kf_coded : Array[Int]
  priv mut nkf_coded : Array[Int]
  priv num_kf_coded_fragment : Array[Int]
  priv coded_plane_start : Array[Int]
  priv mut num_coded_frags : Array[Int]
  priv mut total_num_coded_frags : Int
  priv mut dct_tokens : Array[Int]
  priv mut token_pos : Array[Int]
  priv mut token_write : Int
  priv mut block : Array[Int]

  // tables
  priv coded_dc_scale : Array[Int]
  priv coded_ac_scale : Array[Int]
  priv base_matrix : Array[Int]
  priv qr_count : Array[Int]
  priv qr_size : Array[Int]
  priv qr_base : Array[Int]
  priv filter_limit_values : Array[Int]
  priv bounding_values : Array[Int]
  priv qmat : Array[Int]
  priv idct_permutation : Array[Int]
  priv idct_scantable : Array[Int]
  priv huffman_tables : Array[HuffTable]
  priv mut coeff_vlcs : Array[Vlc]
  priv sb_run_vlc : Vlc
  priv frag_run_vlc : Vlc
  priv mode_code_vlc : Vlc
  priv mv_vlc : Vlc
}

///|
/// Build the fixed (non-setup) VLC tables shared by VP3 and Theora.
fn build_static_vlcs() -> (Vlc, Vlc, Vlc, Vlc, Int) {
  let mut bad = 0
  let sb = match
    vlc_init_simple(vp3_superblock_run_length_vlc_lens, 34, 1, 6) {
    Some(v) => v
    None => {
      bad += 1
      Vlc::new()
    }
  }
  let fr = match vlc_init_simple(vp3_fragment_run_length_vlc_len, 30, 0, 5) {
    Some(v) => v
    None => {
      bad += 1
      Vlc::new()
    }
  }
  let mc = match vlc_init_simple(vp3_mode_code_vlc_len, 8, 0, 4) {
    Some(v) => v
    None => {
      bad += 1
      Vlc::new()
    }
  }
  let mv_lens = Array::make(63, 0)
  let mv_syms = Array::make(63, 0)
  for i in 0..<63 {
    mv_syms[i] = vp3_motion_vector_vlc_table[2 * i]
    mv_lens[i] = vp3_motion_vector_vlc_table[2 * i + 1]
  }
  let mv = match
    vlc_init_from_lens(mv_lens, 0, 1, mv_syms, 0, 1, 63, -31, 6) {
    Some(v) => v
    None => {
      bad += 1
      Vlc::new()
    }
  }
  (sb, fr, mc, mv, bad)
}

///|
fn TheoraDecoder::new_common(is_theora : Bool) -> TheoraDecoder {
  let (sb_run_vlc, frag_run_vlc, mode_code_vlc, mv_vlc, bad) =
    build_static_vlcs()
  let huffman_tables : Array[HuffTable] = []
  for _ in 0..<80 {
    huffman_tables.push(HuffTable::new())
  }
  let dec : TheoraDecoder = {
    is_theora,
    initialized: false,
    errors: bad,
    theora_version: if is_theora { 1 } else { 0 },
    theora_tables: false,
    theora_header: false,
    version: 1,
    width: 0,
    height: 0,
    visible_width: 0,
    visible_height: 0,
    offset_x: 0,
    offset_y: 0,
    pix_fmt: "yuv420p",
    chroma_x_shift: 1,
    chroma_y_shift: 1,
    flipped_image: false,
    keyframe: false,
    skip_loop_filter: false,
    nqps: 0,
    qps: [-1, -1, -1],
    last: None,
    golden: None,
    y_superblock_width: 0,
    y_superblock_height: 0,
    y_superblock_count: 0,
    c_superblock_width: 0,
    c_superblock_height: 0,
    c_superblock_count: 0,
    u_superblock_start: 0,
    v_superblock_start: 0,
    superblock_count: 0,
    macroblock_width: 0,
    macroblock_height: 0,
    macroblock_count: 0,
    fw0: 0,
    fh0: 0,
    fw1: 0,
    fh1: 0,
    fragment_count: 0,
    fragment_start: [0, 0, 0],
    fragment_width: [0, 0],
    fragment_height: [0, 0],
    frag_dc: [],
    frag_mode: [],
    frag_qpi: [],
    motion_val0: [],
    motion_val1: [],
    superblock_coding: [],
    superblock_fragments: [],
    macroblock_coding: [],
    kf_coded: [],
    nkf_coded: [],
    num_kf_coded_fragment: [-1, -1, -1],
    coded_plane_start: [0, 0, 0],
    num_coded_frags: Array::make(192, 0),
    total_num_coded_frags: 0,
    dct_tokens: [],
    token_pos: Array::make(192, 0),
    token_write: 0,
    block: Array::make(64, 0),
    coded_dc_scale: Array::make(128, 0),
    coded_ac_scale: Array::make(64, 0),
    base_matrix: Array::make(384 * 64, 0),
    qr_count: Array::make(6, 0),
    qr_size: Array::make(2 * 3 * 64, 0),
    qr_base: Array::make(2 * 3 * 64, 0),
    filter_limit_values: Array::make(64, 0),
    bounding_values: Array::make(260, 0),
    qmat: Array::make(3 * 2 * 3 * 64, 0),
    idct_permutation: Array::make(64, 0),
    idct_scantable: Array::make(64, 0),
    huffman_tables,
    coeff_vlcs: [],
    sb_run_vlc,
    frag_run_vlc,
    mode_code_vlc,
    mv_vlc,
  }
  dec
}

///|
/// A Theora decoder; call `parse_extradata` with the Xiph-packed three
/// header packets before decoding frames.
pub fn TheoraDecoder::new() -> TheoraDecoder {
  TheoraDecoder::new_common(true)
}

///|
/// A standalone VP3 decoder for `width` x `height` frames (dimensions from
/// the container, as FFmpeg's `avctx->coded_width/height`).
pub fn TheoraDecoder::new_vp3(
  width : Int32,
  height : Int32,
) -> TheoraDecoder {
  let dec = TheoraDecoder::new_common(false)
  dec.visible_width = width.to_int()
  dec.visible_height = height.to_int()
  dec.width = ((width.to_int() + 15) / 16) * 16
  dec.height = ((height.to_int() + 15) / 16) * 16
  dec.pix_fmt = "yuv420p"
  dec.chroma_x_shift = 1
  dec.chroma_y_shift = 1
  if !dec.vp3_decode_init() {
    dec.errors += 1
  }
  dec
}

///|
pub fn TheoraDecoder::error_count(self : TheoraDecoder) -> Int {
  self.errors
}

///|
pub fn TheoraDecoder::reset(self : TheoraDecoder) -> Unit {
  self.errors = 0
  self.last = None
  self.golden = None
}

///|
/// The coded frame dimensions after header initialisation (0 before).
pub fn TheoraDecoder::coded_width(self : TheoraDecoder) -> Int32 {
  self.width
}

///|
pub fn TheoraDecoder::coded_height(self : TheoraDecoder) -> Int32 {
  self.height
}

///|
/// The pixel format selected by the Theora identification header.
pub fn TheoraDecoder::pix_fmt(self : TheoraDecoder) -> String {
  self.pix_fmt
}

///|
/// Whether an identification/setup header and `vp3_decode_init` succeeded.
pub fn TheoraDecoder::is_initialized(self : TheoraDecoder) -> Bool {
  self.initialized
}

///|
/// Port of `vp3_decode_end`: drop the reference frames and reset the
/// Theora-tables flag, as FFmpeg does before a mid-stream header packet.
fn TheoraDecoder::vp3_decode_end(self : TheoraDecoder) -> Unit {
  self.last = None
  self.golden = None
  self.theora_tables = false
  self.initialized = false
}

///|
/// Port of `avpriv_split_xiph_headers` for Theora (first header size 42).
/// Returns (header starts, header lengths) relative to `data`.
fn split_xiph_headers(data : Bytes) -> (Array[Int], Array[Int])? {
  let size = data.length()
  let starts = [0, 0, 0]
  let lens = [0, 0, 0]
  if size >= 6 &&
    ((data[0].to_int() << 8) | data[1].to_int()) == 42 {
    let mut overall = 6
    let mut cur = 0
    for i in 0..<3 {
      if cur + 2 > size {
        return None
      }
      let len = (data[cur].to_int() << 8) | data[cur + 1].to_int()
      cur += 2
      if overall > size - len {
        return None
      }
      lens[i] = len
      starts[i] = cur
      cur += len
      overall += len
    }
    Some((starts, lens))
  } else if size >= 3 && data[0].to_int() == 2 {
    let mut overall = 3
    let mut p = 1
    for i in 0..<2 {
      let mut len = 0
      while overall < size && p < size && data[p].to_int() == 0xff {
        len += 0xff
        overall += 256
        p += 1
      }
      if p >= size {
        return None
      }
      let b = data[p].to_int()
      len += b
      overall += b
      p += 1
      if overall > size {
        return None
      }
      lens[i] = len
    }
    lens[2] = size - overall
    starts[0] = p
    starts[1] = p + lens[0]
    starts[2] = p + lens[0] + lens[1]
    Some((starts, lens))
  } else {
    None
  }
}

///|
/// Port of `theora_decode_init`'s extradata handling: split the Xiph
/// headers and feed identification (`0x80`), comment (`0x81`) and setup
/// (`0x82`) packets to the header parsers, then initialise.
pub fn TheoraDecoder::parse_extradata(
  self : TheoraDecoder,
  data : Bytes,
) -> Unit {
  if !self.is_theora || data.length() == 0 {
    self.errors += 1
    return
  }
  let split = split_xiph_headers(data)
  guard split is Some((starts, lens)) else {
    self.errors += 1
    return
  }
  let mut i = 0
  while i < 3 {
    if lens[i] > 0 {
      let gb = TheoraBits::slice(data, starts[i], lens[i])
      let ptype = gb.bits(8)
      // FFmpeg logs a warning when !(ptype & 0x80) but continues.
      gb.skip(48)
      if ptype == 0x80 {
        if !self.theora_decode_header(gb) {
          self.errors += 1
          return
        }
      } else if ptype == 0x81 {
        ()
      } else if ptype == 0x82 {
        if !self.theora_decode_tables(gb) {
          self.errors += 1
          return
        }
      } else {
        ()
      }
      if self.theora_version < 0x030200 {
        break
      }
    }
    i += 1
  }
  if !self.vp3_decode_init() {
    self.errors += 1
  }
}

///|
fn theora_log2(n : Int) -> Int {
  let mut v = n
  let mut r = 0
  while v > 1 {
    v = v >> 1
    r += 1
  }
  r
}

///|
/// Port of `theora_decode_header`.
fn TheoraDecoder::theora_decode_header(
  self : TheoraDecoder,
  gb : TheoraBits,
) -> Bool {
  if gb.left() < 206 {
    return false
  }
  self.theora_header = false
  let mut ver = gb.bits(24)
  if ver == 0 {
    ver = 1
  }
  self.theora_version = ver
  if ver < 0x030200 {
    self.flipped_image = true
  }
  self.width = gb.bits(16) << 4
  self.height = gb.bits(16) << 4
  let mut visible_width = self.width
  let mut visible_height = self.height
  let mut ox = 0
  let mut oy = 0
  if ver >= 0x030200 {
    visible_width = gb.bits(24)
    visible_height = gb.bits(24)
    ox = gb.bits(8)
    oy = gb.bits(8)
  }
  // Approximates av_image_check_size's positivity/pixel guard, then the
  // explicit dimension checks of theora_decode_header.
  if visible_width <= 0 || visible_height <= 0 {
    return false
  }
  let pixels = (visible_width.to_int64() + 128L) *
    (visible_height.to_int64() + 128L)
  if pixels >= 2147483647L / 8L {
    return false
  }
  if visible_width + ox > self.width ||
    visible_height + oy > self.height ||
    visible_width + 512 < self.width ||
    visible_height + 512 < self.height || visible_width < 18 {
    return false
  }
  let fps_num = gb.bits(32)
  let fps_den = gb.bits(32)
  if fps_num != 0 && fps_den != 0 {
    if fps_num < 0 || fps_den < 0 {
      return false
    }
  }
  ignore(gb.bits(24))
  ignore(gb.bits(24))
  if ver < 0x030200 {
    gb.skip(5)
  }
  ignore(gb.bits(8))
  gb.skip(24)
  gb.skip(6)
  if ver >= 0x030200 {
    gb.skip(5)
    let fmt_code = gb.bits(2)
    if fmt_code == 0 {
      self.pix_fmt = "yuv420p"
      self.chroma_x_shift = 1
      self.chroma_y_shift = 1
    } else if fmt_code == 2 {
      self.pix_fmt = "yuv422p"
      self.chroma_x_shift = 1
      self.chroma_y_shift = 0
    } else if fmt_code == 3 {
      self.pix_fmt = "yuv444p"
      self.chroma_x_shift = 0
      self.chroma_y_shift = 0
    } else {
      return false
    }
    gb.skip(3)
  } else {
    self.pix_fmt = "yuv420p"
    self.chroma_x_shift = 1
    self.chroma_y_shift = 1
  }
  if self.width < 18 {
    return false
  }
  self.visible_width = visible_width
  self.visible_height = visible_height
  self.offset_x = ox
  self.offset_y = self.height - visible_height - oy
  self.theora_header = true
  true
}

///|
/// Port of `theora_decode_tables` (setup header).
fn TheoraDecoder::theora_decode_tables(
  self : TheoraDecoder,
  gb : TheoraBits,
) -> Bool {
  if !self.theora_header {
    return false
  }
  if self.theora_version >= 0x030200 {
    let n = gb.bits(3)
    if n != 0 {
      for i in 0..<64 {
        self.filter_limit_values[i] = gb.bits(n)
      }
    }
  }
  let ac_n = if self.theora_version >= 0x030200 {
    gb.bits(4) + 1
  } else {
    16
  }
  for i in 0..<64 {
    self.coded_ac_scale[i] = gb.bits(ac_n)
  }
  let dc_n = if self.theora_version >= 0x030200 {
    gb.bits(4) + 1
  } else {
    16
  }
  for i in 0..<64 {
    let v = gb.bits(dc_n)
    self.coded_dc_scale[i] = v
    self.coded_dc_scale[64 + i] = v
  }
  let matrices = if self.theora_version >= 0x030200 {
    gb.bits(9) + 1
  } else {
    3
  }
  if matrices > 384 {
    return false
  }
  for j in 0..<matrices {
    for i in 0..<64 {
      self.base_matrix[j * 64 + i] = gb.bits(8)
    }
  }
  for inter in 0..<2 {
    for plane in 0..<3 {
      let mut newqr = 1
      if inter != 0 || plane > 0 {
        newqr = gb.bit()
      }
      if newqr == 0 {
        let mut qtj = 0
        let mut plj = 0
        if inter != 0 && gb.bit() != 0 {
          qtj = 0
          plj = plane
        } else {
          qtj = (3 * inter + plane - 1) / 3
          plj = (plane + 2) % 3
        }
        let dst = (inter * 3 + plane) * 64
        let src = (qtj * 3 + plj) * 64
        self.qr_count[inter * 3 + plane] = self.qr_count[qtj * 3 + plj]
        for i in 0..<64 {
          self.qr_size[dst + i] = self.qr_size[src + i]
          self.qr_base[dst + i] = self.qr_base[src + i]
        }
      } else {
        let dst = (inter * 3 + plane) * 64
        let mut qri = 0
        let mut qi = 0
        let mut done = false
        while !done {
          let idx_bits = theora_log2(matrices - 1) + 1
          let idx = gb.bits(idx_bits)
          if idx >= matrices {
            return false
          }
          self.qr_base[dst + qri] = idx
          if qi >= 63 {
            done = true
          } else {
            let sz_bits = theora_log2(63 - qi) + 1
            let sz = gb.bits(sz_bits) + 1
            self.qr_size[dst + qri] = sz
            qri += 1
            qi += sz
          }
        }
        if qi > 63 {
          return false
        }
        self.qr_count[inter * 3 + plane] = qri
      }
    }
  }
  for i in 0..<80 {
    self.huffman_tables[i].nb_entries = 0
    if !read_huffman_tree(self.huffman_tables[i], gb, 0) {
      return false
    }
  }
  self.theora_tables = true
  true
}

///|
/// Port of `vp3_decode_init` for the 8-bit VP3/Theora subset.
fn TheoraDecoder::vp3_decode_init(self : TheoraDecoder) -> Bool {
  self.initialized = false
  if self.is_theora {
    self.version = 1
    match self.pix_fmt {
      "yuv420p" => {
        self.chroma_x_shift = 1
        self.chroma_y_shift = 1
      }
      "yuv422p" => {
        self.chroma_x_shift = 1
        self.chroma_y_shift = 0
      }
      "yuv444p" => {
        self.chroma_x_shift = 0
        self.chroma_y_shift = 0
      }
      _ => return false
    }
  } else {
    self.pix_fmt = "yuv420p"
    self.chroma_x_shift = 1
    self.chroma_y_shift = 1
  }
  self.width = ((self.width + 15) / 16) * 16
  self.height = ((self.height + 15) / 16) * 16
  if self.width < 18 {
    return false
  }
  for i in 0..<3 {
    self.qps[i] = -1
  }
  for i in 0..<64 {
    let t = (i >> 3) | ((i & 7) << 3)
    self.idct_permutation[i] = t
    let z = theora_zigzag_direct[i]
    self.idct_scantable[i] = (z >> 3) | ((z & 7) << 3)
  }
  let width = self.width
  let height = self.height
  self.y_superblock_width = (width + 31) / 32
  self.y_superblock_height = (height + 31) / 32
  self.y_superblock_count = self.y_superblock_width *
    self.y_superblock_height
  let c_width = width >> self.chroma_x_shift
  let c_height = height >> self.chroma_y_shift
  self.c_superblock_width = (c_width + 31) / 32
  self.c_superblock_height = (c_height + 31) / 32
  self.c_superblock_count = self.c_superblock_width *
    self.c_superblock_height
  self.superblock_count = self.y_superblock_count +
    2 * self.c_superblock_count
  self.u_superblock_start = self.y_superblock_count
  self.v_superblock_start = self.u_superblock_start + self.c_superblock_count
  self.macroblock_width = (width + 15) / 16
  self.macroblock_height = (height + 15) / 16
  self.macroblock_count = self.macroblock_width * self.macroblock_height
  self.fw0 = width / 8
  self.fh0 = height / 8
  self.fw1 = self.fw0 >> self.chroma_x_shift
  self.fh1 = self.fh0 >> self.chroma_y_shift
  let y_frag_count = self.fw0 * self.fh0
  let c_frag_count = self.fw1 * self.fh1
  self.fragment_count = y_frag_count + 2 * c_frag_count
  self.fragment_start[0] = 0
  self.fragment_start[1] = y_frag_count
  self.fragment_start[2] = y_frag_count + c_frag_count
  self.fragment_width[0] = self.fw0
  self.fragment_width[1] = self.fw1
  self.fragment_height[0] = self.fh0
  self.fragment_height[1] = self.fh1

  self.superblock_coding = Array::make(self.superblock_count, 0)
  self.superblock_fragments = Array::make(self.superblock_count * 16, -1)
  self.frag_dc = Array::make(self.fragment_count, 0)
  self.frag_mode = Array::make(self.fragment_count, 0)
  self.frag_qpi = Array::make(self.fragment_count, 0)
  self.kf_coded = Array::make(self.fragment_count, 0)
  self.nkf_coded = Array::make(self.fragment_count, 0)
  self.num_kf_coded_fragment[0] = -1
  self.num_kf_coded_fragment[1] = -1
  self.num_kf_coded_fragment[2] = -1
  self.motion_val0 = Array::make(y_frag_count * 2, 0)
  self.motion_val1 = Array::make(c_frag_count * 2, 0)
  self.macroblock_coding = Array::make(self.macroblock_count, 0)
  self.num_coded_frags = Array::make(192, 0)
  self.token_pos = Array::make(192, 0)
  self.dct_tokens = []
  self.token_write = 0
  self.block = Array::make(64, 0)

  // init_block_mapping
  let mut j = 0
  for plane in 0..<3 {
    let sb_w = if plane != 0 {
      self.c_superblock_width
    } else {
      self.y_superblock_width
    }
    let sb_h = if plane != 0 {
      self.c_superblock_height
    } else {
      self.y_superblock_height
    }
    let fw = if plane != 0 { self.fw1 } else { self.fw0 }
    let fh = if plane != 0 { self.fh1 } else { self.fh0 }
    for sb_y in 0..<sb_h {
      for sb_x in 0..<sb_w {
        for i in 0..<16 {
          let x = 4 * sb_x + theora_hilbert_offset[2 * i]
          let y = 4 * sb_y + theora_hilbert_offset[2 * i + 1]
          if x < fw && y < fh {
            self.superblock_fragments[j] = self.fragment_start[plane] +
              y * fw + x
          } else {
            self.superblock_fragments[j] = -1
          }
          j += 1
        }
      }
    }
  }

  if !self.theora_tables {
    for i in 0..<64 {
      self.coded_dc_scale[i] = vp31_dc_scale_factor[i]
      self.coded_dc_scale[64 + i] = vp31_dc_scale_factor[i]
      self.coded_ac_scale[i] = vp31_ac_scale_factor[i]
      self.base_matrix[i] = vp31_intra_y_dequant[i]
      self.base_matrix[64 + i] = vp3_mjpeg_chrominance_quant_tbl[i]
      self.base_matrix[128 + i] = vp31_inter_dequant[i]
      self.filter_limit_values[i] = vp31_filter_limit_values[i]
    }
    for inter in 0..<2 {
      for plane in 0..<3 {
        let m = inter * 3 + plane
        self.qr_count[m] = 1
        let base = m * 64
        self.qr_size[base] = 63
        let bidx = 2 * inter +
          (if plane != 0 && inter == 0 { 1 } else { 0 })
        self.qr_base[base] = bidx
        self.qr_base[base + 1] = bidx
      }
    }
  }

  let vlcs : Array[Vlc] = []
  for i in 0..<80 {
    let built : Vlc? = if !self.theora_tables {
      vlc_init_from_lens(
        vp3_bias_len,
        i * 32,
        1,
        vp3_bias_sym,
        i * 32,
        1,
        32,
        0,
        11,
      )
    } else {
      let h = self.huffman_tables[i]
      vlc_init_from_lens(h.lens, 0, 1, h.syms, 0, 1, h.nb_entries, 0, 11)
    }
    match built {
      Some(v) => vlcs.push(v)
      None => return false
    }
  }
  self.coeff_vlcs = vlcs
  self.initialized = true
  true
}

///|
/// Port of `init_dequantizer`: fill `qmat[qpi][inter][plane]` for one
/// quantization index slot.
fn TheoraDecoder::init_dequantizer(self : TheoraDecoder, qpi : Int) -> Unit {
  let ac_scale = self.coded_ac_scale[self.qps[qpi]]
  for inter in 0..<2 {
    for plane in 0..<3 {
      let dc_scale = self.coded_dc_scale[
        (if plane != 0 { 1 } else { 0 }) * 64 + self.qps[qpi]
      ]
      let margin = (inter * 3 + plane) * 64
      let mut sum = 0
      let mut qri = 0
      let count = self.qr_count[inter * 3 + plane]
      let mut found = false
      while qri < count && !found {
        sum += self.qr_size[margin + qri]
        if self.qps[qpi] <= sum {
          found = true
        } else {
          qri += 1
        }
      }
      if !found && qri >= count {
        qri = count - 1
      }
      let qistart = sum - self.qr_size[margin + qri]
      let bmi = self.qr_base[margin + qri]
      let bmj = self.qr_base[margin + qri + 1]
      let qsz = self.qr_size[margin + qri]
      for i in 0..<64 {
        let num = 2 * (sum - self.qps[qpi]) * self.base_matrix[bmi * 64 + i] -
          2 * (qistart - self.qps[qpi]) * self.base_matrix[bmj * 64 + i] + qsz
        let coeff = num / (2 * qsz)
        let qmin = 8 << (inter + (if i == 0 { 1 } else { 0 }))
        let qscale = if i != 0 { ac_scale } else { dc_scale }
        let qbias = (1 + inter) * 3
        let val = if i == 0 || self.version < 2 {
          let v = (qscale * coeff) / 100 * 4
          if v < qmin {
            qmin
          } else if v > 4096 {
            4096
          } else {
            v
          }
        } else {
          (qscale * (coeff - qbias) / 100 + qbias) * 4
        }
        let qindex = (qpi * 2 + inter) * 3 + plane
        self.qmat[qindex * 64 + self.idct_permutation[i]] = val
      }
      let qindex0 = (qpi * 2 + inter) * 3 + plane
      let src0 = (0 * 2 + inter) * 3 + plane
      self.qmat[qindex0 * 64] = self.qmat[src0 * 64]
    }
  }
}

///|
/// Crop the decoded current frame to the visible Theora window and pack
/// the visible planes as Y, Cb, Cr (chroma dimensions ceil-shifted).
fn TheoraDecoder::output_frame(
  self : TheoraDecoder,
  cur : Vp3FrameBuf,
) -> TheoraFrame {
  let vw = self.visible_width
  let vh = self.visible_height
  let ox = self.offset_x
  let oy = self.offset_y
  let sx = self.chroma_x_shift
  let sy = self.chroma_y_shift
  let cw = (vw + (1 << sx) - 1) >> sx
  let ch = (vh + (1 << sy) - 1) >> sy
  let out = Array::make(vw * vh + 2 * cw * ch, b'\x00')
  let luma = cur.planes[0]
  for y in 0..<vh {
    let src = (oy + y) * self.width + ox
    let dst = y * vw
    for x in 0..<vw {
      out[dst + x] = luma[src + x]
    }
  }
  let cox = ox >> sx
  let coy = oy >> sy
  let cpw = cur.pw[1]
  let off_c = vw * vh
  for plane in 1..<3 {
    let src_plane = cur.planes[plane]
    let plane_off = off_c + (plane - 1) * cw * ch
    for y in 0..<ch {
      let src = (coy + y) * cpw + cox
      let dst = plane_off + y * cw
      for x in 0..<cw {
        out[dst + x] = src_plane[src + x]
      }
    }
  }
  {
    width: vw,
    height: vh,
    coded_width: self.width,
    coded_height: self.height,
    pix_fmt: self.pix_fmt,
    log2_chroma_w: sx,
    log2_chroma_h: sy,
    offset_x: ox,
    offset_y: oy,
    keyframe: self.keyframe,
    data: Bytes::from_array(out),
  }
}

///|
/// Port of `vp3_decode_frame`: decode one frame packet (or handle an
/// embedded Theora identification/setup header packet).
pub fn TheoraDecoder::decode(
  self : TheoraDecoder,
  data : Bytes,
) -> Array[TheoraFrame] {
  let out : Array[TheoraFrame] = []
  if data.length() == 0 {
    self.errors += 1
    return out
  }
  let gb = TheoraBits::new(data)
  if self.is_theora {
    let first = gb.bit()
    if first != 0 {
      let packet_type = gb.bits(7)
      gb.skip(48)
      if packet_type == 0 {
        self.vp3_decode_end()
        let ok = self.theora_decode_header(gb) && self.vp3_decode_init()
        if !ok {
          self.errors += 1
          self.vp3_decode_end()
        }
        return out
      } else if packet_type == 2 {
        self.vp3_decode_end()
        let ok = self.theora_decode_tables(gb) && self.vp3_decode_init()
        if !ok {
          self.errors += 1
          self.vp3_decode_end()
        }
        return out
      } else {
        self.errors += 1
        return out
      }
    }
  }
  self.keyframe = gb.bit() == 0
  if !self.initialized {
    self.errors += 1
    return out
  }
  if !self.is_theora {
    gb.skip(1)
  }
  let last0 = self.qps[0]
  let last1 = self.qps[1]
  let last2 = self.qps[2]
  self.nqps = 0
  let mut more = true
  while more {
    self.qps[self.nqps] = gb.bits(6)
    self.nqps += 1
    if !(self.theora_version >= 0x030200 && self.nqps < 3) {
      more = false
    } else if gb.bit() == 0 {
      more = false
    }
  }
  for i in self.nqps..<3 {
    self.qps[i] = -1
  }
  self.skip_loop_filter = self.filter_limit_values[self.qps[0]] == 0
  if self.qps[0] != last0 {
    vp3_set_bounding_values(
      self.bounding_values,
      self.filter_limit_values[self.qps[0]],
    )
  }
  let last_qps = [last0, last1, last2]
  for i in 0..<self.nqps {
    if self.qps[i] != last_qps[i] || self.qps[0] != last_qps[0] {
      self.init_dequantizer(i)
    }
  }
  if self.keyframe {
    if !self.is_theora {
      gb.skip(4)
      gb.skip(4)
      if self.version != 0 {
        let ver = gb.bits(5)
        if ver >= 2 {
          self.errors += 1
          return out
        }
        self.version = ver
      }
    }
    if self.version != 0 || self.is_theora {
      ignore(gb.bit())
      gb.skip(2)
    }
  } else {
    if self.golden is None {
      let zero = vp3_frame_alloc(
        self.width,
        self.height,
        self.chroma_x_shift,
        self.chroma_y_shift,
      )
      self.golden = Some(zero)
      self.last = Some(zero)
    }
  }
  let cur = vp3_frame_alloc(
    self.width,
    self.height,
    self.chroma_x_shift,
    self.chroma_y_shift,
  )
  for i in 0..<self.fragment_count {
    self.frag_dc[i] = 0
    self.frag_mode[i] = 0
    self.frag_qpi[i] = 0
  }
  if !self.unpack_superblocks(gb) {
    self.errors += 1
    return out
  }
  if !self.unpack_modes(gb) {
    self.errors += 1
    return out
  }
  if !self.unpack_vectors(gb) {
    self.errors += 1
    return out
  }
  if !self.unpack_block_qpis(gb) {
    self.errors += 1
    return out
  }
  if !self.unpack_dct_coeffs(gb) {
    self.errors += 1
    return out
  }
  let last_buf = match self.last {
    Some(f) => f
    None => cur
  }
  let golden_buf = match self.golden {
    Some(f) => f
    None => cur
  }
  for slice in 0..<self.c_superblock_height {
    self.render_slice(cur, last_buf, golden_buf, slice)
  }
  if self.version < 2 {
    for plane in 0..<3 {
      let shift_extra = if plane != 0 && self.chroma_y_shift != 0 {
        1
      } else {
        0
      }
      let row = (self.height >> (3 + shift_extra)) - 1
      self.apply_loop_filter(cur, plane, row, row + 1)
    }
  }
  let frame = self.output_frame(cur)
  self.last = Some(cur)
  if self.keyframe {
    self.golden = Some(cur)
  }
  out.push(frame)
  out
}
