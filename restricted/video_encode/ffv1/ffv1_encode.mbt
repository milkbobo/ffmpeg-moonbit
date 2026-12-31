/// MoonBit port of FFmpeg 9.0.3 `libavcodec/ffv1enc.c` and
/// `ffv1enc_template.c` (LGPL-2.1-or-later, Copyright (c) 2003-2016 Michael
/// Niedermayer <michaelni@gmx.at>). This port keeps the same license.
/// Distributed without warranty, including implied merchantability or fitness
/// for a particular purpose. See LICENSE.md.
///
/// Supported output subset: FFV1 versions 0, 1, 2, 3 (default), and 4,
/// golomb/rice (default) or range coding (default or custom state table), YUV (colorspace 0, 8..16-bit,
/// with or without alpha) and RGB (colorspace 1, 8..16-bit), built-in quant
/// table sets chosen by sample bit depth, 1..1024 slices via explicit
/// horizontal/vertical slice counts, per-slice CRC, two-pass range coding,
/// and version 4 RGGB Bayer and floating-point remap.

///|
priv suberror Ffv1EncError {
  Ffv1EncInvalid(String)
}

///|
/// One input picture: sample planes matching the pixel format (`yuv*`
/// planar, `0rgb32`/`bgra` one packed `b | g<<8 | r<<16 | a<<24` plane,
/// `gbrp*`/`gbrap*` 3/4 sample planes, `gray8`/`ya8` 1/2 planes).
pub(all) struct Ffv1Picture {
  pix_fmt : String
  width : Int
  height : Int
  planes : Array[FixedArray[Int]]
}

///|
pub(all) struct EncPlane {
  quant_table_index : Int
  context_count : Int
  mut state : FixedArray[Int]
  mut vlc_state : FixedArray[@dec.VlcState]
}

///|
pub(all) struct EncSlice {
  slice_x : Int
  slice_y : Int
  slice_width : Int
  slice_height : Int
  sx : Int
  sy : Int
  mut run_index : Int
  plane : Array[EncPlane]
  mut rac : @dec.RangeCoder
  /// Golomb writer for rice-coded slices (committed after the planes).
  mut golomb : @shared.BitWriter
  mut ac_byte_count : Int
}

///|
pub struct Ffv1Encoder {
  version : Int
  micro_version : Int
  combined_version : Int
  width : Int
  height : Int
  colorspace : Int
  bits_per_raw_sample : Int
  chroma_planes : Bool
  chroma_h_shift : Int
  chroma_v_shift : Int
  transparency : Bool
  use32bit : Bool
  float_samples : Bool
  bayer : Bool
  ac : Int
  ec : Int
  crcref : UInt32
  sar_num : Int
  sar_den : Int
  gop_size : Int
  context_model : Int
  plane_count : Int
  quant_tables : Array[FixedArray[FixedArray[Int]]]
  context_count : FixedArray[Int]
  quant_table_count : Int
  initial_states : Array[FixedArray[FixedArray[Int]]]
  state_transition : FixedArray[Int]
  pass1_stats : Ffv1PassStats?
  num_h_slices : Int
  num_v_slices : Int
  slice_count : Int
  slices : Array[EncSlice]
  mut picture_number : Int
  crc_table : FixedArray[UInt32]
}

///|
fn scaled_table(base : FixedArray[Int], scale : Int) -> FixedArray[Int] {
  FixedArray::makei(256, fn(i) { base[i] * scale })
}

///|
/// Build the two built-in quant table sets for the sample bit depth.
fn builtin_quant_tables(bits : Int) -> (Array[FixedArray[FixedArray[Int]]], FixedArray[Int]) {
  let tables : Array[FixedArray[FixedArray[Int]]] = []
  let counts : FixedArray[Int] = FixedArray::make(2, 0)
  if bits <= 8 {
    let q11 = quant_base(0)
    let q5 = quant_base(1)
    tables.push([
      scaled_table(q11, 1),
      scaled_table(q11, 11),
      scaled_table(q11, 11 * 11),
      // Rows 3 and 4 stay zero like the C's table set 0, so the 5-input
      // context terms are disabled.
      scaled_table(q11, 0),
      scaled_table(q11, 0),
    ])
    tables.push([
      scaled_table(q11, 1),
      scaled_table(q11, 11),
      scaled_table(q5, 11 * 11),
      scaled_table(q5, 5 * 11 * 11),
      scaled_table(q5, 5 * 5 * 11 * 11),
    ])
    counts[0] = (11 * 11 * 11 + 1) / 2
    counts[1] = (11 * 11 * 5 * 5 * 5 + 1) / 2
  } else {
    let q9 = quant_base(2)
    let q5 = quant_base(3)
    tables.push([
      scaled_table(q9, 1),
      scaled_table(q9, 9),
      scaled_table(q9, 9 * 9),
      scaled_table(q9, 0),
      scaled_table(q9, 0),
    ])
    tables.push([
      scaled_table(q9, 1),
      scaled_table(q9, 9),
      scaled_table(q5, 9 * 9),
      scaled_table(q5, 5 * 9 * 9),
      scaled_table(q5, 5 * 5 * 9 * 9),
    ])
    counts[0] = (9 * 9 * 9 + 1) / 2
    counts[1] = (9 * 9 * 5 * 5 * 5 + 1) / 2
  }
  (tables, counts)
}

///|
/// Pixel-format setup mirroring `ff_ffv1_encode_setup_plane_info`.
fn setup_pix_fmt(fmt : String) -> (Int, Int, Bool, Int, Int, Bool, Bool, Bool) raise {
  if fmt == "bayer_rggb16le" {
    return (2, 16, true, 0, 0, false, true, true)
  }
  if fmt == "grayf16le" || fmt == "yaf16le" {
    return (0, 16, false, 0, 0, fmt == "yaf16le", true, false)
  }
  // (colorspace, bits, chroma_planes, chroma_h_shift, chroma_v_shift,
  //  transparency, packed_at_lsb, use32bit)
  let subsample = fn(fmt : String) -> (Int, Int) raise {
    match fmt {
      "yuv444p" | "yuva444p" | "yuv444p9le" | "yuv444p10le" | "yuv444p12le" |
      "yuv444p14le" | "yuv444p16le" | "yuva444p9le" | "yuva444p10le" |
      "yuva444p12le" | "yuva444p16le" => (0, 0)
      "yuv440p" | "yuv440p10le" | "yuv440p12le" => (0, 1)
      "yuv422p" | "yuva422p" | "yuv422p9le" | "yuv422p10le" | "yuv422p12le" |
      "yuv422p14le" | "yuv422p16le" | "yuva422p9le" | "yuva422p10le" |
      "yuva422p12le" | "yuva422p16le" => (1, 0)
      "yuv420p" | "yuva420p" | "yuv420p9le" | "yuv420p10le" | "yuv420p12le" |
      "yuv420p14le" | "yuv420p16le" | "yuva420p9le" | "yuva420p10le" |
      "yuva420p12le" | "yuva420p16le" => (1, 1)
      "yuv411p" => (2, 0)
      "yuv410p" => (2, 2)
      _ => raise Ffv1EncInvalid("ffv1: unsupported pixel format {fmt}")
    }
  }
  if fmt == "gray8" ||
    fmt == "gray9le" ||
    fmt == "gray10le" ||
    fmt == "gray12le" ||
    fmt == "gray14le" ||
    fmt == "gray16le" {
    let bits = match fmt {
      "gray8" => 8
      "gray9le" => 9
      "gray10le" => 10
      "gray12le" => 12
      "gray14le" => 14
      _ => 16
    }
    return (0, bits, false, 0, 0, false, bits > 8, false)
  }
  if fmt == "ya8" {
    return (0, 8, false, 0, 0, true, false, false)
  }
  if fmt == "0rgb32" || fmt == "bgra" {
    return (1, 8, true, 0, 0, fmt == "bgra", false, false)
  }
  if fmt.has_prefix("gbr") {
    let bits = match fmt {
      "gbrp" => 8
      "gbrp9le" => 9
      "gbrp10le" | "gbrap10le" => 10
      "gbrp12le" | "gbrap12le" => 12
      "gbrp14le" | "gbrap14le" => 14
      "gbrp16le" | "gbrap16le" | "gbrpf16le" | "gbrapf16le" => 16
      "gbrpf32le" | "gbrapf32le" => 32
      _ => raise Ffv1EncInvalid("ffv1: unsupported pixel format {fmt}")
    }
    let transparency = fmt.has_prefix("gbrap")
    return (1, bits, true, 0, 0, transparency, bits > 8, bits >= 16)
  }
  let (hs, vs) = subsample(fmt)
  let bits = match fmt {
    "yuv420p" | "yuv422p" | "yuv444p" | "yuv440p" | "yuv411p" | "yuv410p" |
    "yuva420p" | "yuva422p" | "yuva444p" => 8
    "yuv420p9le" | "yuv422p9le" | "yuv444p9le" | "yuva420p9le" |
    "yuva422p9le" | "yuva444p9le" => 9
    "yuv420p10le" | "yuv422p10le" | "yuv444p10le" | "yuv440p10le" |
    "yuva420p10le" | "yuva422p10le" | "yuva444p10le" => 10
    "yuv420p12le" | "yuv422p12le" | "yuv444p12le" | "yuv440p12le" |
    "yuva420p12le" | "yuva422p12le" | "yuva444p12le" => 12
    "yuv420p14le" | "yuv422p14le" | "yuv444p14le" => 14
    "yuv420p16le" | "yuv422p16le" | "yuv444p16le" | "yuva420p16le" |
    "yuva422p16le" | "yuva444p16le" => 16
    _ => raise Ffv1EncInvalid("ffv1: unsupported pixel format {fmt}")
  }
  let transparency = fmt.has_prefix("yuva")
  (0, bits, true, hs, vs, transparency, bits > 8, false)
}

///|
/// Create an FFV1 encoder.
///
/// `version` is 3 (default, global header + slice CRCs), 4 (experimental
/// remap/float/Bayer), 2 (global header + multi-slice without CRC), 1 (inline
/// header), or 0 (inline header without a bit-depth field). `ac` selects
/// golomb/rice coding (0, default), default-table range coding (1), or
/// custom-table range coding (2). `gop_size` 1 forces all-intra; `ec` is the
/// slice error protection (0/1/2; version 4 defaults to 2, version 3 to 1,
/// older versions to 0). `num_h_slices`/`num_v_slices` must be 1 for versions
/// 0/1; versions 2/3/4 support multiple slices.
pub fn Ffv1Encoder::new(
  pix_fmt : String,
  width : Int,
  height : Int,
  version? : Int = 3,
  ac? : Int = 0,
  gop_size? : Int = 12,
  ec? : Int = -1,
  slices? : Int = 0,
  num_h_slices? : Int = -1,
  num_v_slices? : Int = -1,
  /// The sample aspect ratio written into version 3+ slice headers (the C
  /// copies it from the input frame; raw video defaults to 0/0).
  sar_num? : Int = 0,
  sar_den? : Int = 0,
  pass1? : Bool = false,
  stats_in? : Ffv1PassStats,
) -> Ffv1Encoder raise {
  if width <= 0 || height <= 0 {
    raise Ffv1EncInvalid("ffv1: invalid dimensions")
  }
  if version < 0 || version > 4 {
    raise Ffv1EncInvalid("ffv1: unsupported version \{version}")
  }
  if ac < 0 || ac > 2 {
    raise Ffv1EncInvalid("ffv1: unsupported coder type \{ac}")
  }
  if (pass1 || stats_in is Some(_)) && (version < 3 || ac == 0) {
    raise Ffv1EncInvalid("ffv1: two-pass encoding requires version 3 or 4 and a range coder")
  }
  let (colorspace, bits, chroma_planes, hs, vs, transparency, _packed, use32) =
    setup_pix_fmt(pix_fmt)
  let float_samples = pix_fmt.has_prefix("gbrpf") || pix_fmt.has_prefix("gbrapf") ||
    pix_fmt == "grayf16le" || pix_fmt == "yaf16le"
  let bayer = colorspace == 2
  if float_samples && version != 4 {
    raise Ffv1EncInvalid("ffv1: floating-point samples require version 4")
  }
  if bayer && (version != 4 || width % 2 != 0 || height % 2 != 0) {
    raise Ffv1EncInvalid("ffv1: Bayer requires version 4 and even dimensions")
  }
  // Mirror the C: bit depths above 8 force range coding with the custom
  // state transition table.
  let mut ac = ac
  if bits > 8 && ac == 0 {
    ac = 2
  }
  let mut version = version
  if bits > 8 {
    version = if version > 1 { version } else { 1 }
    if ac == 0 {
      // golomb coding cannot address >8-bit planes; FFmpeg switches to the
      // range coder with the custom table, the port uses the default table.
    }
  }
  let mut ec = ec
  if ec < 0 {
    ec = if version >= 4 {
      2
    } else if version >= 3 {
      1
    } else {
      0
    }
  }
  if ec == 1 && version < 3 {
    version = 3
  }
  if ec > 2 || (ec == 2 && version < 4) {
    raise Ffv1EncInvalid("ffv1: slice CRC mode 2 needs version 4 support")
  }
  // `ff_ffv1_encode_determine_slices`: pick the slice layout automatically
  // unless both explicit counts are given. Version 1 keeps 1x1.
  let mut eff_h = num_h_slices
  let mut eff_v = num_v_slices
  if version <= 1 {
    eff_h = 1
    eff_v = 1
  } else if eff_h == -1 && eff_v == -1 {
    let plane_count_auto = 1 + 2 * (if chroma_planes { 1 } else { 0 }) +
      (if transparency { 1 } else { 0 })
    let max_h_slices = ceil_rshift_enc(width, if bayer { 1 } else { hs })
    let max_v_slices = ceil_rshift_enc(height, if bayer { 1 } else { vs })
    let mut nv = if width > 352 || height > 288 || slices == 0 { 2 } else { 1 }
    nv = if nv < max_v_slices { nv } else { max_v_slices }
    let mut found = false
    while nv <= 32 && !found {
      let mut nh = nv
      while nh <= 2 * nv {
        let maxw = (width + nh - 1) / nh
        let maxh = (height + nv - 1) / nv
        let mut ok = nh <= max_h_slices && nv <= max_v_slices
        if ok && maxw * maxh * (bits + 1) * plane_count_auto > (8 << 24) {
          ok = false
        }
        if ok &&
          version < 4 &&
          (need_new_slices(width, nh, hs) || need_new_slices(height, nv, vs)) {
          ok = false
        }
        if ok && maxw * maxh > 360 * 288 && slices != nh * nv {
          ok = false
        }
        if ok && (slices == nh * nv || slices == 0) {
          eff_h = nh
          eff_v = nv
          found = true
          break
        }
        nh = nh + 1
      }
      nv = nv + 1
    }
    if !found {
      raise Ffv1EncInvalid("ffv1: no supported slice layout")
    }
  } else if eff_h == -1 || eff_v == -1 {
    raise Ffv1EncInvalid("ffv1: both slice counts are required")
  }
  let num_h_slices = eff_h
  let num_v_slices = eff_v
  let crc_table = match @shared.av_crc_init(false, 32, 0x04C11DB7U) {
    Ok(t) => t
    Err(_) => FixedArray::make(257, 0U)
  }
  let (tables, counts) = builtin_quant_tables(bits)
  let micro_version = match version {
    4 => 10
    3 => 4
    _ => 0
  }
  let combined = if version > 2 { (version << 16) + micro_version } else { version }
  let state_transition = FixedArray::makei(256, fn(i) { ver2_state[i] })
  let self = {
    version,
    micro_version,
    combined_version: combined,
    width,
    height,
    colorspace,
    bits_per_raw_sample: bits,
    chroma_planes,
    chroma_h_shift: hs,
    chroma_v_shift: vs,
    transparency,
    use32bit: use32,
    float_samples,
    bayer,
    ac,
    ec,
    crcref: if ec == 2 { 0x7a8c4079U } else { 0U },
    sar_num,
    sar_den,
    gop_size,
    context_model: 0,
    plane_count: 1 + (if chroma_planes || version < 4 { 1 } else { 0 }) +
      (if transparency || bayer { 1 } else { 0 }),
    quant_tables: tables,
    context_count: counts,
    quant_table_count: if version > 1 { 2 } else { 1 },
    initial_states: [],
    state_transition,
    pass1_stats: if pass1 { Some(new_pass_stats(bits, ac, counts)) } else { None },
    num_h_slices,
    num_v_slices,
    slice_count: num_h_slices * num_v_slices,
    slices: [],
    picture_number: 0,
    crc_table,
  }
  if self.slice_count > @dec.MAX_SLICES {
    raise Ffv1EncInvalid("ffv1: too many slices")
  }
  if num_h_slices > width || num_v_slices > height {
    raise Ffv1EncInvalid("ffv1: slice count exceeds frame size")
  }
  if bayer && (num_h_slices > width / 2 || num_v_slices > height / 2) {
    raise Ffv1EncInvalid("ffv1: Bayer slices must each contain at least one 2x2 cell")
  }
  // ff_ffv1_allocate_initial_states (all 128).
  for t = 0; t < self.quant_table_count; t = t + 1 {
    let cc = self.context_count[t]
    let table : FixedArray[FixedArray[Int]] = FixedArray::makei(
      cc,
      fn(_) { FixedArray::make(@dec.CONTEXT_SIZE, 128) },
    )
    self.initial_states.push(table)
  }
  if stats_in is Some(stats) {
    self.load_pass_stats(stats)
  }
  self.init_slice_contexts()
  self
}

///|
fn Ffv1Encoder::init_slice_contexts(self : Ffv1Encoder) -> Unit {
  for i = 0; i < self.slice_count; i = i + 1 {
    let sx = i % self.num_h_slices
    let sy = i / self.num_h_slices
    let sxs = @dec.slice_coord(
      self.combined_version,
      self.width,
      sx,
      self.num_h_slices,
      if self.bayer { 1 } else { self.chroma_h_shift },
    )
    let sxe = @dec.slice_coord(
      self.combined_version,
      self.width,
      sx + 1,
      self.num_h_slices,
      if self.bayer { 1 } else { self.chroma_h_shift },
    )
    let sys = @dec.slice_coord(
      self.combined_version,
      self.height,
      sy,
      self.num_v_slices,
      if self.bayer { 1 } else { self.chroma_v_shift },
    )
    let sye = @dec.slice_coord(
      self.combined_version,
      self.height,
      sy + 1,
      self.num_v_slices,
      if self.bayer { 1 } else { self.chroma_v_shift },
    )
    let planes : Array[EncPlane] = []
    for p = 0; p < self.plane_count; p = p + 1 {
      planes.push({
        quant_table_index: self.context_model,
        context_count: self.context_count[self.context_model],
        state: FixedArray::make(0, 0),
        vlc_state: FixedArray::make(0, @dec.VlcState::fresh()),
      })
    }
    self.slices.push({
      slice_x: sxs,
      slice_y: sys,
      slice_width: sxe - sxs,
      slice_height: sye - sys,
      sx,
      sy,
      run_index: 0,
      plane: planes,
      rac: @dec.RangeCoder::make(),
      golomb: @shared.BitWriter::new(),
      ac_byte_count: 0,
    })
  }
}

///|
fn Ffv1Encoder::init_slice_state(self : Ffv1Encoder, sc : EncSlice) -> Unit {
  for p in sc.plane {
    if self.ac != @dec.AC_GOLOMB_RICE {
      if p.state.length() < p.context_count * @dec.CONTEXT_SIZE {
        p.state = FixedArray::make(
          p.context_count * @dec.CONTEXT_SIZE,
          0,
        )
      }
    } else if p.vlc_state.length() < p.context_count {
      p.vlc_state = @dec.fresh_vlc_states(p.context_count)
    }
  }
}

///|
fn Ffv1Encoder::clear_slice_state(self : Ffv1Encoder, sc : EncSlice) -> Unit {
  for p in sc.plane {
    if self.ac != @dec.AC_GOLOMB_RICE {
      let table = self.initial_states[p.quant_table_index]
      for context in 0..<p.context_count {
        for bit in 0..<@dec.CONTEXT_SIZE {
          p.state[context * @dec.CONTEXT_SIZE + bit] = table[context][bit]
        }
      }
    } else {
      for j = 0; j < p.vlc_state.length(); j = j + 1 {
        let st = p.vlc_state[j]
        st.drift = 0
        st.error_sum = 4
        st.bias = 0
        st.count = 1
      }
    }
  }
}

///|
/// `ff_ffv1_write_extradata` (version 3): the global header with both quant
/// table sets and the trailing IEEE CRC32.
pub fn Ffv1Encoder::extradata(self : Ffv1Encoder) -> Bytes raise {
  if self.version < 2 {
    raise Ffv1EncInvalid("ffv1: versions 0 and 1 have no global header")
  }
  let size = 10000 + 4 + (11 * 11 * 5 * 5 * 5 + 11 * 11 * 11) * 32
  let buf : Array[Byte] = Array::make(size, b'\x00')
  let c : @dec.RangeCoder = @dec.RangeCoder::make()
  c.init_encoder(buf, 0, size)
  c.build_rac_states(214748364, 256 - 8)
  let state : FixedArray[Int] = FixedArray::make(@dec.CONTEXT_SIZE, 128)
  @dec.put_symbol(c, state, 0, self.version, false)
  if self.version > 2 {
    @dec.put_symbol(c, state, 0, self.micro_version, false)
  }
  @dec.put_symbol(c, state, 0, self.ac, false)
  if self.ac == @dec.AC_RANGE_CUSTOM_TAB {
    for i = 1; i < 256; i = i + 1 {
      @dec.put_symbol(c, state, 0, self.state_transition[i] - c.one_state[i], true)
    }
  }
  @dec.put_symbol(c, state, 0, self.colorspace, false)
  @dec.put_symbol(c, state, 0, self.bits_per_raw_sample, false)
  c.put_rac(state, 0, if self.chroma_planes { 1 } else { 0 })
  @dec.put_symbol(c, state, 0, self.chroma_h_shift, false)
  @dec.put_symbol(c, state, 0, self.chroma_v_shift, false)
  c.put_rac(state, 0, if self.transparency { 1 } else { 0 })
  if self.bayer {
    @dec.put_symbol(c, state, 0, 0, false) // RGGB
  }
  @dec.put_symbol(c, state, 0, self.num_h_slices - 1, false)
  @dec.put_symbol(c, state, 0, self.num_v_slices - 1, false)
  @dec.put_symbol(c, state, 0, self.quant_table_count, false)
  for i = 0; i < self.quant_table_count; i = i + 1 {
    @dec.write_quant_tables(c, self.quant_tables[i])
  }
  self.write_initial_states(c, state)
  if self.version > 2 {
    @dec.put_symbol(c, state, 0, self.ec, false)
    @dec.put_symbol(c, state, 0, if self.gop_size < 2 { 1 } else { 0 }, false)
    if self.combined_version >= 0x40004 {
      @dec.put_symbol(c, state, 0, if self.float_samples { 1 } else { 0 }, false)
    }
  }
  let bytes = c.rac_terminate(0)
  let crc = @dec.crc32_range(self.crc_table, buf, 0, bytes, self.crcref)
  let out : Array[Byte] = Array::make(bytes + 4, b'\x00')
  for i = 0; i < bytes; i = i + 1 {
    out[i] = buf[i]
  }
  let v = crc ^ (if self.crcref != 0U { 0x8CD88196U } else { 0U })
  out[bytes] = (v.reinterpret_as_int() & 0xFF).to_byte()
  out[bytes + 1] = ((v >> 8).reinterpret_as_int() & 0xFF).to_byte()
  out[bytes + 2] = ((v >> 16).reinterpret_as_int() & 0xFF).to_byte()
  out[bytes + 3] = ((v >> 24).reinterpret_as_int() & 0xFF).to_byte()
  Bytes::from_array(out)
}

///|
/// `write_header` (frame-level, versions < 3 only).
fn Ffv1Encoder::write_header(self : Ffv1Encoder, c : @dec.RangeCoder) -> Unit {
  let state : FixedArray[Int] = FixedArray::make(@dec.CONTEXT_SIZE, 128)
  if self.version < 2 {
    @dec.put_symbol(c, state, 0, self.version, false)
    @dec.put_symbol(c, state, 0, self.ac, false)
    if self.ac == @dec.AC_RANGE_CUSTOM_TAB {
      for i = 1; i < 256; i = i + 1 {
        @dec.put_symbol(
          c,
          state,
          0,
          self.state_transition[i] - c.one_state[i],
          true,
        )
      }
    }
    @dec.put_symbol(c, state, 0, self.colorspace, false)
    if self.version > 0 {
      @dec.put_symbol(c, state, 0, self.bits_per_raw_sample, false)
    }
    c.put_rac(state, 0, if self.chroma_planes { 1 } else { 0 })
    @dec.put_symbol(c, state, 0, self.chroma_h_shift, false)
    @dec.put_symbol(c, state, 0, self.chroma_v_shift, false)
    c.put_rac(state, 0, if self.transparency { 1 } else { 0 })
    @dec.write_quant_tables(c, self.quant_tables[self.context_model])
  } else if self.version < 3 {
    @dec.put_symbol(c, state, 0, self.slice_count, false)
    for i = 0; i < self.slice_count; i = i + 1 {
      let fs = self.slices[i]
      @dec.put_symbol(
        c,
        state,
        0,
        (fs.slice_x + 1) * self.num_h_slices / self.width,
        false,
      )
      @dec.put_symbol(
        c,
        state,
        0,
        (fs.slice_y + 1) * self.num_v_slices / self.height,
        false,
      )
      @dec.put_symbol(
        c,
        state,
        0,
        (fs.slice_width + 1) * self.num_h_slices / self.width - 1,
        false,
      )
      @dec.put_symbol(
        c,
        state,
        0,
        (fs.slice_height + 1) * self.num_v_slices / self.height - 1,
        false,
      )
      for j = 0; j < self.plane_count; j = j + 1 {
        @dec.put_symbol(c, state, 0, fs.plane[j].quant_table_index, false)
      }
    }
  }
}

///|
/// `encode_slice_header` (versions 3+).
fn Ffv1Encoder::encode_slice_header(self : Ffv1Encoder, sc : EncSlice) -> Unit {
  let c = sc.rac
  let state : FixedArray[Int] = FixedArray::make(@dec.CONTEXT_SIZE, 128)
  @dec.put_symbol(c, state, 0, sc.sx, false)
  @dec.put_symbol(c, state, 0, sc.sy, false)
  @dec.put_symbol(c, state, 0, 0, false)
  @dec.put_symbol(c, state, 0, 0, false)
  for j = 0; j < self.plane_count; j = j + 1 {
    @dec.put_symbol(c, state, 0, sc.plane[j].quant_table_index, false)
  }
  @dec.put_symbol(c, state, 0, 3, false)
  @dec.put_symbol(c, state, 0, self.sar_num, false)
  @dec.put_symbol(c, state, 0, self.sar_den, false)
  if self.version == 4 {
    c.put_rac(state, 0, 0) // keep contexts between non-keyframes
    @dec.put_symbol(c, state, 0, 0, false) // predictive coding
    if self.colorspace != 0 {
      @dec.put_symbol(c, state, 0, 1, false) // RCT coefficients used by encode_rgb_frame
      @dec.put_symbol(c, state, 0, 1, false)
    }
    @dec.put_symbol(c, state, 0, if self.float_samples { 1 } else { 0 }, false)
  }
}

///|
/// `encode_line` for one row (both sample widths; the C's int16 template is
/// the plane path, the int32 one the 16-bit RGB path).
fn Ffv1Encoder::encode_line(
  self : Ffv1Encoder,
  sc : EncSlice,
  sb : FixedArray[Int],
  off0 : Int,
  off1 : Int,
  w : Int,
  plane_index : Int,
  bits : Int,
  ac : Int,
  use32 : Bool,
) -> Unit {
  let p = sc.plane[plane_index]
  let quant = self.quant_tables[p.quant_table_index]
  if bits == 0 {
    return
  }
  let c = sc.rac
  let mut run_index = sc.run_index
  let mut run_count = 0
  let mut run_mode = 0
  let mut x = 0
  while x < w {
    let mut context = @dec.get_context(quant, sb, off1 + x, off0 + x, off1 + x)
    let mut diff = sb[off1 + x] - @dec.predict(sb, off1 + x, off0 + x)
    if context < 0 {
      context = -context
      diff = -diff
    }
    diff = @dec.fold(diff, bits)
    if ac != @dec.AC_GOLOMB_RICE {
      let base = context * @dec.CONTEXT_SIZE
      match self.pass1_stats {
        None => @dec.put_symbol(c, p.state, base, diff, true)
        Some(stats) =>
          @dec.put_symbol_bits(base, diff, true, fn(index, bit) {
            let previous = p.state[index]
            let state_index = previous * 2 + bit
            let slot = index * 2 + bit
            let counts = stats.contexts[p.quant_table_index]
            stats.transitions[state_index] += 1L
            counts[slot] += 1L
            c.put_rac(p.state, index, bit)
          })
      }
    } else {
      if context == 0 {
        run_mode = 1
      }
      if run_mode != 0 {
        if diff != 0 {
          while run_count >= 1 << ff_log2_run_enc[run_index] {
            run_count = run_count - (1 << ff_log2_run_enc[run_index])
            run_index = run_index + 1
            sc.golomb.put_bit(1)
          }
          sc.golomb.put(
            run_count.reinterpret_as_uint(),
            1 + ff_log2_run_enc[run_index],
          )
          if run_index != 0 {
            run_index = run_index - 1
          }
          run_count = 0
          run_mode = 0
          if diff > 0 {
            diff = diff - 1
          }
        } else {
          run_count = run_count + 1
        }
      }
      if run_mode == 0 {
        @dec.put_vlc_symbol(sc.golomb, p.vlc_state[context], diff, bits)
      }
    }
    x = x + 1
  }
  if run_mode != 0 {
    while run_count >= 1 << ff_log2_run_enc[run_index] {
      run_count = run_count - (1 << ff_log2_run_enc[run_index])
      run_index = run_index + 1
      sc.golomb.put_bit(1)
    }
    if run_count != 0 {
      sc.golomb.put_bit(1)
    }
  }
  sc.run_index = run_index
  ignore(use32)
}

///|
let ff_log2_run_enc : FixedArray[Int] = FixedArray::makei(
  41,
  fn(i : Int) -> Int {
    [
      0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7,
      8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24,
    ][i]
  },
)

///|
fn ceil_rshift_enc(v : Int, shift : Int) -> Int {
  (v + (1 << shift) - 1) >> shift
}

///|
/// `ff_need_new_slices`: slice borders must not split a subsample unit.
fn need_new_slices(width : Int, num_h_slices : Int, chroma_shift : Int) -> Bool {
  let mpw = 1 << chroma_shift
  let i = width * (num_h_slices - 1) / num_h_slices
  width % mpw != 0 && (width - i) % mpw == 0
}
