/// MoonBit port of FFmpeg 9.0.3 `libavcodec/ffv1dec.c`, `ffv1dec_template.c`
/// and the decoder side of `ffv1_parse.c` (LGPL-2.1-or-later, Copyright (c)
/// 2003-2016 Michael Niedermayer <michaelni@gmx.at>). This port keeps the same
/// license. Distributed without warranty, including implied merchantability or
/// fitness for a particular purpose. See LICENSE.md.
///
/// Supported subset: FFV1 versions 0/1 (inline headers), 2 and 3 (global
/// header), and version 4; YUV (colorspace 0, 8..16-bit,
/// with or without alpha) and RGB (colorspace 1, 8..16-bit); golomb/rice and
/// range coding with default or custom state transitions; up to 1024 slices;
/// per-slice CRC error resilience. Version 4 also handles RGGB Bayer and
/// floating-point samples with either remap mode.

///|
pub struct Ffv1Frame {
  width : Int32
  height : Int32
  pix_fmt : String
  bit_depth : Int32
  log2_chroma_w : Int32
  log2_chroma_h : Int32
  has_chroma : Bool
  data : Bytes
}

///|
/// Per-frame plane snapshot kept to serve damaged-slice copies from the
/// previous picture.
struct FrameSnapshot {
  planes : Array[FixedArray[Int]]
}

///|
pub struct Ffv1Decoder {
  mut version : Int
  mut micro_version : Int
  mut combined_version : Int
  width : Int
  height : Int
  mut chroma_planes : Bool
  mut chroma_h_shift : Int
  mut chroma_v_shift : Int
  mut transparency : Bool
  mut bayer : Bool
  mut float_samples : Bool
  mut key_frame_ok : Bool
  mut crcref : UInt32
  /// Empty until the pixel format is known (`ENOSYS` paths leave it empty).
  mut pix_fmt : String
  mut plane_count : Int
  mut ac : Int
  quant_tables : Array[FixedArray[FixedArray[Int]]]
  context_count : FixedArray[Int]
  state_transition : FixedArray[Int]
  initial_states : Array[FixedArray[FixedArray[Int]]]
  mut colorspace : Int
  mut ec : Int
  mut intra : Int
  mut bits_per_raw_sample : Int
  mut packed_at_lsb : Bool
  mut use32bit : Bool
  mut slice_count : Int
  mut max_slice_count : Int
  mut num_v_slices : Int
  mut num_h_slices : Int
  slices : Array[Ffv1Slice]
  mut errors : Int
  /// False once the global header failed to parse (the C fails `decode_init`).
  mut init_ok : Bool
  /// Current picture: one `FixedArray[Int]` per sample plane (packed RGB32
  /// keeps one packed-pixel plane).
  mut cur : Array[FixedArray[Int]]
  mut last : Option[FrameSnapshot]
  crc_table : FixedArray[UInt32]
}

///|
/// Create the decoder for a stream of the given size. `extradata` carries the
/// FFV1 global header (versions 2+) when the container provides one; version
/// 0/1 streams pass none and parse their headers from the first keyframe.
pub fn Ffv1Decoder::new(
  width : Int32,
  height : Int32,
  extradata? : Bytes,
) -> Ffv1Decoder {
  let crc_table = match @shared.av_crc_init(false, 32, 0x04C11DB7U) {
    Ok(t) => t
    Err(_) => FixedArray::make(257, 0U)
  }
  let self = {
    version: 0,
    micro_version: 0,
    combined_version: 0,
    width: width.to_int(),
    height: height.to_int(),
    chroma_planes: false,
    chroma_h_shift: 0,
    chroma_v_shift: 0,
    transparency: false,
    bayer: false,
    float_samples: false,
    key_frame_ok: false,
    crcref: 0U,
    pix_fmt: "",
    plane_count: 0,
    ac: AC_GOLOMB_RICE,
    quant_tables: [],
    context_count: FixedArray::make(MAX_QUANT_TABLES, 0),
    state_transition: FixedArray::make(256, 0),
    initial_states: [],
    colorspace: 0,
    ec: 0,
    intra: 0,
    bits_per_raw_sample: 0,
    packed_at_lsb: false,
    use32bit: false,
    slice_count: 0,
    max_slice_count: 0,
    num_v_slices: 1,
    num_h_slices: 1,
    slices: [],
    errors: 0,
    init_ok: true,
    cur: [],
    last: None,
    crc_table,
  }
  if self.width <= 0 || self.height <= 0 {
    self.init_ok = false
    return self
  }
  match extradata {
    Some(ed) =>
      if ed.length() > 0 {
        if self.read_extra_header(ed) is Err(_) {
          self.init_ok = false
          self.errors = self.errors + 1
        }
      }
    None => ()
  }
  self.init_slice_contexts()
  self
}

///|
pub fn Ffv1Decoder::error_count(self : Ffv1Decoder) -> Int {
  self.errors
}

///|
/// Store the quant table set `idx` (extended on demand).
fn Ffv1Decoder::set_quant_table(
  self : Ffv1Decoder,
  idx : Int,
  table : FixedArray[FixedArray[Int]],
  count : Int,
) -> Unit {
  if idx < self.quant_tables.length() {
    self.quant_tables[idx] = table
  } else {
    self.quant_tables.push(table)
  }
  self.context_count[idx] = count
}

///|
fn Ffv1Decoder::default_state_transitions(self : Ffv1Decoder) -> Unit {
  let rc : RangeCoder = RangeCoder::make()
  rc.init_decoder(Array::make(2, b'\x00'), 0, 2)
  rc.build_rac_states(214748364, 256 - 8)
  for i = 1; i < 256; i = i + 1 {
    self.state_transition[i] = rc.one_state[i]
  }
}

///|
/// `ff_ffv1_read_extra_header`.
fn Ffv1Decoder::read_extra_header(self : Ffv1Decoder, ed : Bytes) -> Result[Unit, Unit] {
  let arr = bytes_to_byte_array(ed)
  let c : RangeCoder = RangeCoder::make()
  c.init_decoder(arr, 0, arr.length())
  c.build_rac_states(214748364, 256 - 8)
  let state : FixedArray[Int] = FixedArray::make(CONTEXT_SIZE, 128)
  let state2 : FixedArray[FixedArray[Int]] = rows_of(
    CONTEXT_SIZE,
    CONTEXT_SIZE,
    128,
  )
  self.version = get_symbol(c, state, 0, false)
  if self.version < 2 {
    return Err(())
  }
  if self.version > 4 {
    return Err(())
  }
  self.combined_version = self.version << 16
  if self.version > 2 {
    c.end = c.end - 4
    self.micro_version = get_symbol(c, state, 0, false)
    if self.micro_version < 0 || self.micro_version > 65535 {
      return Err(())
    }
    self.combined_version = self.combined_version + self.micro_version
  }
  self.ac = get_symbol(c, state, 0, false)
  if self.ac == AC_RANGE_CUSTOM_TAB {
    for i = 1; i < 256; i = i + 1 {
      self.state_transition[i] =
        (get_symbol(c, state, 0, true) + c.one_state[i]) & 0xFF
    }
  } else {
    self.default_state_transitions()
  }
  self.colorspace = get_symbol(c, state, 0, false)
  self.bits_per_raw_sample = get_symbol(c, state, 0, false)
  self.chroma_planes = c.get_rac(state, 0) == 1
  self.chroma_h_shift = get_symbol(c, state, 0, false)
  self.chroma_v_shift = get_symbol(c, state, 0, false)
  self.transparency = c.get_rac(state, 0) == 1
  self.bayer = self.colorspace == 2
  if self.bayer {
    if self.version < 4 || self.width % 2 != 0 || self.height % 2 != 0 ||
      get_symbol(c, state, 0, false) != 0 {
      return Err(())
    }
  }
  self.plane_count = 1 + (if self.chroma_planes || self.version < 4 { 1 } else { 0 }) +
    (if self.transparency { 1 } else { 0 }) + (if self.bayer { 1 } else { 0 })
  self.num_h_slices = 1 + get_symbol(c, state, 0, false)
  self.num_v_slices = 1 + get_symbol(c, state, 0, false)
  if self.chroma_h_shift > 4 || self.chroma_v_shift > 4 {
    return Err(())
  }
  if self.num_h_slices > self.width ||
    self.num_v_slices > self.height ||
    self.num_h_slices * self.num_v_slices > MAX_SLICES {
    return Err(())
  }
  let quant_table_count = get_symbol(c, state, 0, false)
  if quant_table_count > MAX_QUANT_TABLES || quant_table_count == 0 {
    return Err(())
  }
  for i = 0; i < quant_table_count; i = i + 1 {
    match read_quant_tables(c) {
      Ok((table, count)) => self.set_quant_table(i, table, count)
      Err(_) => return Err(())
    }
  }
  // ff_ffv1_allocate_initial_states
  for i = 0; i < self.quant_tables.length(); i = i + 1 {
    let cc = self.context_count[i]
    let table : FixedArray[FixedArray[Int]] = rows_of(cc, CONTEXT_SIZE, 128)
    self.initial_states.push(table)
  }
  for i = 0; i < self.quant_tables.length(); i = i + 1 {
    if c.get_rac(state, 0) == 1 {
      let cc = self.context_count[i]
      let table = self.initial_states[i]
      for j = 0; j < cc; j = j + 1 {
        for k = 0; k < CONTEXT_SIZE; k = k + 1 {
          let pred = if j > 0 { table[j - 1][k] } else { 128 }
          table[j][k] =
            (pred + get_symbol(c, state2[k], 0, true)) & 0xFF
        }
      }
    }
  }
  if self.version > 2 {
    self.ec = get_symbol(c, state, 0, false)
    if self.ec >= 2 {
      self.crcref = 0x7a8c4079U
    }
    if self.combined_version >= 0x30003 {
      self.intra = get_symbol(c, state, 0, false)
    }
    if self.combined_version >= 0x40004 {
      self.float_samples = get_symbol(c, state, 0, false) != 0
    }
  }
  if self.version > 2 {
    let v = crc32_range(self.crc_table, arr, 0, arr.length(), self.crcref)
    if v != self.crcref || ed.length() < 4 {
      return Err(())
    }
  }
  self.select_pix_fmt()
  if self.pix_fmt == "" {
    return Err(())
  }
  Ok(())
}

///|
/// The pixel-format selection of `ff_ffv1_parse_header`. Leaves `pix_fmt`
/// empty on the C's `ENOSYS`/`AV_PIX_FMT_NONE` paths.
fn Ffv1Decoder::select_pix_fmt(self : Ffv1Decoder) -> Unit {
  let bits = self.bits_per_raw_sample
  if self.float_samples {
    if self.colorspace == 0 && bits == 16 && !self.chroma_planes {
      self.pix_fmt = if self.transparency { "yaf16le" } else { "grayf16le" }
    } else if self.colorspace == 1 && (bits == 16 || bits == 32) &&
      self.chroma_h_shift == 0 && self.chroma_v_shift == 0 {
      self.use32bit = true
      let prefix = if self.transparency { "gbrapf" } else { "gbrpf" }
      self.pix_fmt = "\{prefix}\{bits}le"
    }
    return
  }
  if self.colorspace == 0 {
    if !self.transparency && !self.chroma_planes {
      if bits <= 8 {
        self.pix_fmt = "gray8"
      } else if bits == 9 {
        self.packed_at_lsb = true
        self.pix_fmt = "gray9le"
      } else if bits == 10 {
        self.packed_at_lsb = true
        self.pix_fmt = "gray10le"
      } else if bits == 12 {
        self.packed_at_lsb = true
        self.pix_fmt = "gray12le"
      } else if bits == 14 {
        self.packed_at_lsb = true
        self.pix_fmt = "gray14le"
      } else if bits == 16 {
        self.packed_at_lsb = true
        self.pix_fmt = "gray16le"
      } else if bits < 16 {
        self.pix_fmt = "gray16le"
      } else {
        self.pix_fmt = ""
      }
    } else if self.transparency && !self.chroma_planes {
      if bits <= 8 {
        self.pix_fmt = "ya8"
      } else {
        self.pix_fmt = ""
      }
    } else if bits <= 8 && !self.transparency {
      match 16 * self.chroma_h_shift + self.chroma_v_shift {
        0x00 => self.pix_fmt = "yuv444p"
        0x01 => self.pix_fmt = "yuv440p"
        0x10 => self.pix_fmt = "yuv422p"
        0x11 => self.pix_fmt = "yuv420p"
        0x20 => self.pix_fmt = "yuv411p"
        0x22 => self.pix_fmt = "yuv410p"
        _ => self.pix_fmt = ""
      }
    } else if bits <= 8 && self.transparency {
      match 16 * self.chroma_h_shift + self.chroma_v_shift {
        0x00 => self.pix_fmt = "yuva444p"
        0x10 => self.pix_fmt = "yuva422p"
        0x11 => self.pix_fmt = "yuva420p"
        _ => self.pix_fmt = ""
      }
    } else if bits == 9 && !self.transparency {
      self.packed_at_lsb = true
      match 16 * self.chroma_h_shift + self.chroma_v_shift {
        0x00 => self.pix_fmt = "yuv444p9le"
        0x10 => self.pix_fmt = "yuv422p9le"
        0x11 => self.pix_fmt = "yuv420p9le"
        _ => self.pix_fmt = ""
      }
    } else if bits == 9 && self.transparency {
      self.packed_at_lsb = true
      match 16 * self.chroma_h_shift + self.chroma_v_shift {
        0x00 => self.pix_fmt = "yuva444p9le"
        0x10 => self.pix_fmt = "yuva422p9le"
        0x11 => self.pix_fmt = "yuva420p9le"
        _ => self.pix_fmt = ""
      }
    } else if bits == 10 && !self.transparency {
      self.packed_at_lsb = true
      match 16 * self.chroma_h_shift + self.chroma_v_shift {
        0x00 => self.pix_fmt = "yuv444p10le"
        0x01 => self.pix_fmt = "yuv440p10le"
        0x10 => self.pix_fmt = "yuv422p10le"
        0x11 => self.pix_fmt = "yuv420p10le"
        _ => self.pix_fmt = ""
      }
    } else if bits == 10 && self.transparency {
      self.packed_at_lsb = true
      match 16 * self.chroma_h_shift + self.chroma_v_shift {
        0x00 => self.pix_fmt = "yuva444p10le"
        0x10 => self.pix_fmt = "yuva422p10le"
        0x11 => self.pix_fmt = "yuva420p10le"
        _ => self.pix_fmt = ""
      }
    } else if bits == 12 && !self.transparency {
      self.packed_at_lsb = true
      match 16 * self.chroma_h_shift + self.chroma_v_shift {
        0x00 => self.pix_fmt = "yuv444p12le"
        0x01 => self.pix_fmt = "yuv440p12le"
        0x10 => self.pix_fmt = "yuv422p12le"
        0x11 => self.pix_fmt = "yuv420p12le"
        _ => self.pix_fmt = ""
      }
    } else if bits == 12 && self.transparency {
      self.packed_at_lsb = true
      match 16 * self.chroma_h_shift + self.chroma_v_shift {
        0x00 => self.pix_fmt = "yuva444p12le"
        0x10 => self.pix_fmt = "yuva422p12le"
        _ => self.pix_fmt = ""
      }
    } else if bits == 14 && !self.transparency {
      self.packed_at_lsb = true
      match 16 * self.chroma_h_shift + self.chroma_v_shift {
        0x00 => self.pix_fmt = "yuv444p14le"
        0x10 => self.pix_fmt = "yuv422p14le"
        0x11 => self.pix_fmt = "yuv420p14le"
        _ => self.pix_fmt = ""
      }
    } else if bits == 16 && !self.transparency {
      self.packed_at_lsb = true
      match 16 * self.chroma_h_shift + self.chroma_v_shift {
        0x00 => self.pix_fmt = "yuv444p16le"
        0x10 => self.pix_fmt = "yuv422p16le"
        0x11 => self.pix_fmt = "yuv420p16le"
        _ => self.pix_fmt = ""
      }
    } else if bits == 16 && self.transparency {
      self.packed_at_lsb = true
      match 16 * self.chroma_h_shift + self.chroma_v_shift {
        0x00 => self.pix_fmt = "yuva444p16le"
        0x10 => self.pix_fmt = "yuva422p16le"
        0x11 => self.pix_fmt = "yuva420p16le"
        _ => self.pix_fmt = ""
      }
    } else {
      self.pix_fmt = ""
    }
  } else if self.colorspace == 1 {
    if self.chroma_h_shift != 0 || self.chroma_v_shift != 0 {
      self.pix_fmt = ""
      return
    }
    if bits <= 8 && !self.transparency {
      self.pix_fmt = "0rgb32"
    } else if bits <= 8 && self.transparency {
      self.pix_fmt = "bgra"
    } else if bits == 9 && !self.transparency {
      self.pix_fmt = "gbrp9le"
    } else if bits == 10 && !self.transparency {
      self.pix_fmt = "gbrp10le"
    } else if bits == 10 && self.transparency {
      self.pix_fmt = "gbrap10le"
    } else if bits == 12 && !self.transparency {
      self.pix_fmt = "gbrp12le"
    } else if bits == 12 && self.transparency {
      self.pix_fmt = "gbrap12le"
    } else if bits == 14 && !self.transparency {
      self.pix_fmt = "gbrp14le"
    } else if bits == 14 && self.transparency {
      self.pix_fmt = "gbrap14le"
    } else if bits == 16 && !self.transparency {
      self.pix_fmt = "gbrp16le"
      self.use32bit = true
    } else if bits == 16 && self.transparency {
      self.pix_fmt = "gbrap16le"
      self.use32bit = true
    } else {
      self.pix_fmt = ""
    }
  } else if self.bayer && bits == 16 {
    self.pix_fmt = "bayer_rggb16le"
    self.use32bit = true
  } else {
    self.pix_fmt = ""
  }
}

///|
/// `ff_ffv1_init_slice_contexts`: allocate the slice array once with the
/// slice geometry that follows from the (possibly still default) slice count.
fn Ffv1Decoder::init_slice_contexts(self : Ffv1Decoder) -> Unit {
  let max_slice_count = self.num_h_slices * self.num_v_slices
  self.max_slice_count = max_slice_count
  let rowbuf = self.width + 6
  for i = 0; i < max_slice_count; i = i + 1 {
    let sx = i % self.num_h_slices
    let sy = i / self.num_h_slices
    let sxs = slice_coord(
      self.combined_version,
      self.width,
      sx,
      self.num_h_slices,
      self.chroma_h_shift,
    )
    let sxe = slice_coord(
      self.combined_version,
      self.width,
      sx + 1,
      self.num_h_slices,
      self.chroma_h_shift,
    )
    let sys = slice_coord(
      self.combined_version,
      self.height,
      sy,
      self.num_v_slices,
      self.chroma_v_shift,
    )
    let sye = slice_coord(
      self.combined_version,
      self.height,
      sy + 1,
      self.num_v_slices,
      self.chroma_v_shift,
    )
    self.slices.push({
      sample_buffer: FixedArray::make(rowbuf * 12, 0),
      sample_buffer32: FixedArray::make(rowbuf * 12, 0),
      remap: 0,
      slice_width: sxe - sxs,
      slice_height: sye - sys,
      slice_x: sxs,
      slice_y: sys,
      sx,
      sy,
      run_index: 0,
      slice_coding_mode: 0,
      slice_rct_by_coef: 0,
      slice_rct_ry_coef: 0,
      slice_reset_contexts: false,
      slice_damaged: false,
      plane: planes_alloc(),
      rac: RangeCoder::make(),
      ac_byte_count: 0,
    })
  }
}

///|
/// `ff_ffv1_init_slice_state`: ensure the per-plane state arrays exist. All
/// four planes are sized: version 0/1 streams decode three planes while
/// `plane_count` only accounts for two, and the C relies on the zeroed
/// allocation for the extra plane.
fn Ffv1Decoder::init_slice_state(self : Ffv1Decoder, sc : Ffv1Slice) -> Unit {
  for j = 0; j < MAX_PLANES; j = j + 1 {
    let p = sc.plane[j]
    if self.ac != AC_GOLOMB_RICE {
      if p.state.length() < p.context_count * CONTEXT_SIZE {
        p.state = FixedArray::make(p.context_count * CONTEXT_SIZE, 0)
      }
    } else if p.vlc_state.length() < p.context_count {
      p.vlc_state = fresh_vlc_states(p.context_count)
    }
  }
  if self.ac == AC_RANGE_CUSTOM_TAB {
    for j = 1; j < 256; j = j + 1 {
      sc.rac.one_state[j] = self.state_transition[j]
      sc.rac.zero_state[256 - j] = 256 - sc.rac.one_state[j]
    }
  }
}

///|
/// `ff_ffv1_clear_slice_state`. The C only touches the first `plane_count`
/// planes; the port clears every allocated plane so that the planes decoded
/// beyond `plane_count` on version 0/1 streams see the same values a fresh
/// allocation would.
fn Ffv1Decoder::clear_slice_state(self : Ffv1Decoder, sc : Ffv1Slice) -> Unit {
  for i = 0; i < MAX_PLANES; i = i + 1 {
    let p = sc.plane[i]
    if self.ac != AC_GOLOMB_RICE {
      if p.state.length() > 0 {
        if i < self.quant_tables.length() &&
          p.quant_table_index < self.quant_tables.length() &&
          p.quant_table_index < self.initial_states.length() {
          let init = self.initial_states[p.quant_table_index]
          let cc = if p.context_count < init.length() {
            p.context_count
          } else {
            init.length()
          }
          for j = 0; j < cc; j = j + 1 {
            for k = 0; k < CONTEXT_SIZE; k = k + 1 {
              p.state[j * CONTEXT_SIZE + k] = init[j][k]
            }
          }
        } else {
          p.state.fill(128)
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
/// `ff_ffv1_compute_bits_per_plane`.
pub fn bits_per_plane(
  combined_version : Int,
  transparency : Bool,
  slice_coding_mode : Int,
  bits_per_raw_sample : Int,
  remap_counts? : FixedArray[Int],
  bayer? : Bool = false,
) -> (FixedArray[Int], Int) {
  let bits : FixedArray[Int] = FixedArray::make(4, 0)
  let cnt = 1 << (if bits_per_raw_sample > 0 { bits_per_raw_sample } else { 8 })
  let counts = remap_counts.unwrap_or(FixedArray::make(4, cnt))
  for p = 0; p < 3 + (if transparency || bayer { 1 } else { 0 }); p = p + 1 {
    bits[p] = ceil_log2_u32(counts[p].reinterpret_as_uint())
  }
  let mut offset = 0
  if slice_coding_mode == 0 {
    offset = counts[0]
    bits[0] = ceil_log2_u32(Int::max(counts[0], Int::max(counts[1], counts[2])).reinterpret_as_uint())
    bits[1] = ceil_log2_u32((counts[0] + counts[1]).reinterpret_as_uint())
    bits[2] = ceil_log2_u32((counts[0] + counts[2]).reinterpret_as_uint())
    if bayer {
      bits[3] = bits[2]
    }
    if combined_version < 0x40008 {
      bits[0] = bits[0] + 1
      if transparency {
        bits[3] = bits[3] + 1
      }
    }
  }
  (bits, offset)
}

///|
/// `decode_slice_header` (versions 3+). Geometry and per-plane quant tables
/// come from the slice's own range coder.
fn Ffv1Decoder::decode_slice_header(self : Ffv1Decoder, sc : Ffv1Slice) -> Bool {
  let state : FixedArray[Int] = FixedArray::make(CONTEXT_SIZE, 128)
  let c = sc.rac
  let sx = get_symbol(c, state, 0, false)
  let sy = get_symbol(c, state, 0, false)
  let sw = get_symbol(c, state, 0, false) + 1
  let sh = get_symbol(c, state, 0, false) + 1
  if sx < 0 || sy < 0 || sw <= 0 || sh <= 0 {
    return false
  }
  if sx > self.num_h_slices - sw || sy > self.num_v_slices - sh {
    return false
  }
  sc.slice_x = slice_coord(
    self.combined_version,
    self.width,
    sx,
    self.num_h_slices,
    if self.bayer { Int::max(1, self.chroma_h_shift) } else { self.chroma_h_shift },
  )
  sc.slice_y = slice_coord(
    self.combined_version,
    self.height,
    sy,
    self.num_v_slices,
    if self.bayer { Int::max(1, self.chroma_v_shift) } else { self.chroma_v_shift },
  )
  sc.slice_width = slice_coord(
    self.combined_version,
    self.width,
    sx + sw,
    self.num_h_slices,
    if self.bayer { Int::max(1, self.chroma_h_shift) } else { self.chroma_h_shift },
  ) - sc.slice_x
  sc.slice_height = slice_coord(
    self.combined_version,
    self.height,
    sy + sh,
    self.num_v_slices,
    if self.bayer { Int::max(1, self.chroma_v_shift) } else { self.chroma_v_shift },
  ) - sc.slice_y
  if sc.slice_width < 0 ||
    sc.slice_height < 0 ||
    sc.slice_x + sc.slice_width > self.width ||
    sc.slice_y + sc.slice_height > self.height {
    return false
  }
  if self.ac == AC_GOLOMB_RICE && sc.slice_width >= (1 << 23) {
    return false
  }
  for i = 0; i < self.plane_count && i < MAX_PLANES; i = i + 1 {
    let p = sc.plane[i]
    let idx = get_symbol(c, state, 0, false)
    if idx < 0 || idx >= self.quant_tables.length() {
      return false
    }
    p.quant_table_index = idx
    let cc = self.context_count[idx]
    if p.context_count < cc {
      if self.ac != AC_GOLOMB_RICE {
        p.state = FixedArray::make(cc * CONTEXT_SIZE, 0)
        p.vlc_state = FixedArray::make(0, VlcState::fresh())
      } else {
        p.vlc_state = fresh_vlc_states(cc)
        p.state = FixedArray::make(0, 0)
      }
    }
    p.context_count = cc
  }
  // Picture structure flags and sample aspect ratio: parsed and ignored.
  let _ps = get_symbol(c, state, 0, false)
  let _sar_num = get_symbol(c, state, 0, false)
  let _sar_den = get_symbol(c, state, 0, false)
  if self.version > 3 {
    sc.slice_reset_contexts = c.get_rac(state, 0) == 1
    sc.slice_coding_mode = get_symbol(c, state, 0, false)
    if sc.slice_coding_mode != 1 && self.colorspace != 0 {
      sc.slice_rct_by_coef = get_symbol(c, state, 0, false)
      sc.slice_rct_ry_coef = get_symbol(c, state, 0, false)
      if sc.slice_rct_by_coef + sc.slice_rct_ry_coef > 4 {
        return false
      }
    }
    if self.combined_version >= 0x40004 {
      sc.remap = get_symbol(c, state, 0, false)
      if sc.remap < 0 || sc.remap > 2 || (sc.remap != 0) != self.float_samples {
        return false
      }
    }
  }
  true
}

///|
/// The frame-level header read on every keyframe (`read_header` +
/// `ff_ffv1_parse_header`).
fn Ffv1Decoder::read_header(self : Ffv1Decoder, c : RangeCoder) -> Bool {
  let state : FixedArray[Int] = FixedArray::make(CONTEXT_SIZE, 128)
  if self.version < 2 {
    let v = get_symbol(c, state, 0, false)
    if v >= 2 {
      return false
    }
    self.version = v
    self.combined_version = self.version
    self.ac = get_symbol(c, state, 0, false)
    if self.ac == AC_RANGE_CUSTOM_TAB {
      for i = 1; i < 256; i = i + 1 {
        let st = get_symbol(c, state, 0, true) + c.one_state[i]
        if st < 1 || st > 255 {
          return false
        }
        self.state_transition[i] = st
      }
    } else {
      self.default_state_transitions()
    }
    let colorspace = get_symbol(c, state, 0, false)
    let bits = if self.version > 0 {
      get_symbol(c, state, 0, false)
    } else {
      self.bits_per_raw_sample
    }
    let chroma_planes = c.get_rac(state, 0) == 1
    let chroma_h_shift = get_symbol(c, state, 0, false)
    let chroma_v_shift = get_symbol(c, state, 0, false)
    let transparency = c.get_rac(state, 0) == 1
    if self.plane_count != 0 {
      if colorspace != self.colorspace ||
        bits != self.bits_per_raw_sample ||
        chroma_planes != self.chroma_planes ||
        chroma_h_shift != self.chroma_h_shift ||
        chroma_v_shift != self.chroma_v_shift ||
        transparency != self.transparency {
        return false
      }
    }
    if chroma_h_shift > 4 || chroma_v_shift > 4 {
      return false
    }
    self.colorspace = colorspace
    self.bits_per_raw_sample = bits
    self.chroma_planes = chroma_planes
    self.chroma_h_shift = chroma_h_shift
    self.chroma_v_shift = chroma_v_shift
    self.transparency = transparency
    self.plane_count = 2 + (if transparency { 1 } else { 0 })
    self.select_pix_fmt()
    if self.pix_fmt == "" {
      return false
    }
  }
  let mut context_count = 0
  if self.version < 2 {
    // Version 0/1 re-read the quant tables on every keyframe; they may
    // change from one keyframe to the next.
    match read_quant_tables(c) {
      Ok((table, count)) => self.set_quant_table(0, table, count)
      Err(_) => return false
    }
    context_count = self.context_count[0]
    self.slice_count = self.max_slice_count
  } else if self.version < 3 {
    let n = get_symbol(c, state, 0, false)
    if n < 0 {
      return false
    }
    self.slice_count = n
  } else {
    // Version 3+: count slice trailers backwards from the packet end.
    let start = c.base
    let mut p = c.end
    self.slice_count = 0
    while self.slice_count < MAX_SLICES &&
      3 + (if self.ec != 0 { 5 } else { 0 }) < p - start {
      let trailer = 3 + (if self.ec != 0 { 5 } else { 0 })
      let size = rb24(c.buf, p - trailer)
      if size + trailer > p - start {
        break
      }
      p = p - size - trailer
      self.slice_count = self.slice_count + 1
    }
  }
  if self.slice_count > MAX_SLICES ||
    self.slice_count <= 0 ||
    self.slice_count > self.max_slice_count {
    return false
  }
  for j = 0; j < self.slice_count; j = j + 1 {
    let sc = self.slices[j]
    if self.version == 2 {
      let sx = get_symbol(c, state, 0, false)
      let sy = get_symbol(c, state, 0, false)
      let sw = get_symbol(c, state, 0, false) + 1
      let sh = get_symbol(c, state, 0, false) + 1
      if sx < 0 || sy < 0 || sw <= 0 || sh <= 0 {
        return false
      }
      if sx > self.num_h_slices - sw || sy > self.num_v_slices - sh {
        return false
      }
      sc.slice_x = sx * self.width / self.num_h_slices
      sc.slice_y = sy * self.height / self.num_v_slices
      sc.slice_width = (sx + sw) * self.width / self.num_h_slices - sc.slice_x
      sc.slice_height = (sy + sh) * self.height / self.num_v_slices - sc.slice_y
    }
    for i = 0; i < self.plane_count && i < MAX_PLANES; i = i + 1 {
      let p = sc.plane[i]
      if self.version == 2 {
        let idx = get_symbol(c, state, 0, false)
        if idx < 0 || idx >= self.quant_tables.length() {
          return false
        }
        p.quant_table_index = idx
        context_count = self.context_count[idx]
      }
      if self.version <= 2 {
        if p.context_count < context_count {
          if self.ac != AC_GOLOMB_RICE {
            p.state = FixedArray::make(context_count * CONTEXT_SIZE, 0)
          } else {
            p.vlc_state = fresh_vlc_states(context_count)
          }
        }
        p.context_count = context_count
      }
    }
  }
  true
}
