///|
/// MoonBit port of the MPEG-1/2 video decoder of FFmpeg 9.0.3:
/// `libavcodec/mpeg12dec.c` (sequence, picture and slice syntax, the three
/// block decoders) together with the MPEG-1/2 paths of
/// `libavcodec/mpegvideo_motion.c` (`mpeg_motion_internal`,
/// `mpv_motion_internal`) and `libavcodec/mpegvideo_dec.c`
/// (`ff_mpv_frame_start`, `ff_mpv_reconstruct_mb`).
///
/// Original FFmpeg code is LGPL-2.1-or-later, Copyright (c) 2000, 2001
/// Fabrice Bellard and Copyright (c) 2002-2013 Michael Niedermayer
/// <michaelni@gmx.at>. This port keeps the same license.
///
/// Scope: 8-bit 4:2:0, 4:2:2 and 4:4:4, frame and field pictures, I/P/B
/// pictures with frame, field, 16x8 and dual-prime motion. Damaged or
/// missing macroblocks are concealed from decoded boundaries: 8-neighbour
/// and median motion-vector candidates, field-motion reuse, neighbour or
/// reference-picture copying and DC 128 fill; the complete FFmpeg
/// `error_resilience` heuristics (multi-pass MV refinement, DC gradient
/// interpolation) are not ported. `set_lowres` allocates reference pictures
/// at 1/2, 1/4 or 1/8 resolution and reconstructs them with a 4/2/1-point
/// low-frequency IDCT and scaled motion compensation (motion vectors rounded
/// to reduced integer samples; 16x8/field vectors use one vector per block).
/// Slice threading and hardware acceleration are not ported. VCR2, BW10 and SLIF
/// codec tags can be supplied explicitly.
///
/// Implementation notes:
///   * Upstream reads coefficients through an IDCT permutation table and
///     hands the permuted block to the IDCT. Both steps cancel, so this port
///     stores coefficients in natural order and calls the IDCT directly.
///   * Pictures are kept in macroblock-aligned planes, the layout the motion
///     compensation of upstream assumes (`h_edge_pos = 16 * mb_width`). The
///     visible area is cropped when a frame is handed out.
///   * `block[]` is `int16_t` upstream: every stored level is truncated to
///     16 bits, while the mismatch parity uses the untruncated value.

///|
/// One decoded picture: the visible area of the three planes, packed one
/// after the other (luma, then Cb, then Cr), each row by row.
pub struct Mpeg12Frame {
  width : Int32
  height : Int32
  /// `yuv420p`, `yuv422p` or `yuv444p`.
  pix_fmt : String
  /// Container codec tag, or an empty string for ordinary MPEG video.
  codec_tag : String
  log2_chroma_w : Int32
  log2_chroma_h : Int32
  data : Bytes
  /// 1 = I, 2 = P, 3 = B.
  pict_type : Int32
  /// False when the sequence or the picture is progressive.
  interlaced_frame : Bool
  top_field_first : Bool
  /// 0, or the number of extra fields to repeat (FFmpeg's `repeat_pict`).
  repeat_pict : Int32
  temporal_reference : Int32
  /// True when the GOP header that precedes this picture has closed_gop set.
  closed_gop : Bool
  progressive_sequence : Bool
  /// `frame_rate_code` with the MPEG-2 extension applied, already reduced.
  frame_rate_num : Int32
  frame_rate_den : Int32
  profile : Int32
  level : Int32
  /// The 25-bit GOP time code of the latest group header: hours (5 bits),
  /// minutes (6), seconds (6) and the frame number (6). -1 before the first
  /// group header.
  gop_timecode : Int32
  /// The 4-bit aspect_ratio_information code of the sequence header.
  aspect_ratio_info : Int32
  /// Sequence display extension values. A video format of -1 or zero display
  /// dimensions means the extension was absent. Colour value 2 is unspecified.
  video_format : Int32
  color_primaries : Int32
  color_transfer : Int32
  color_matrix : Int32
  display_width : Int32
  display_height : Int32
  /// Picture display offsets in signed sixteenth-pixel units, in field order.
  display_offsets : Array[(Int32, Int32)]
  /// Raw A/53-compatible caption triplets for this picture.
  a53_cc : Bytes
  /// Active-format description, or -1 when absent from this picture.
  afd : Int32
  /// Empty when absent; otherwise 2d, side_by_side, top_bottom or
  /// side_by_side_quincunx.
  stereo_3d : String
  /// True when the picture has damaged or missing macroblocks/slices.
  corrupt : Bool
  /// Number of missing macroblocks filled by the concealment pass.
  concealed_macroblocks : Int32
  /// Picture coding extension `composite_display_flag` and, when set, its
  /// composite display data: `v_axis`, 3-bit `field_sequence`, `sub_carrier`,
  /// 5-bit `burst_amplitude` and 8-bit `sub_carrier_phase`.
  composite_display_flag : Bool
  v_axis : Bool
  field_sequence : Int32
  sub_carrier : Bool
  burst_amplitude : Int32
  sub_carrier_phase : Int32
}

///|
pub(all) struct M12Pic {
  y : Array[Int32]
  u : Array[Int32]
  v : Array[Int32]
  /// Frame strides: one luma row, one chroma row.
  stride : Int32
  cstride : Int32
  /// A stand-in for a missing reference picture.
  dummy : Bool
  mut meta : Mpeg12Frame
}

// ---------------------------------------------------------------------------
// MB_TYPE bits of mpegutils.h and the picture / motion constants
// ---------------------------------------------------------------------------

///|
pub const M12_INTRA = 1

///|
pub const M12_T16X16 = 8

///|
pub const M12_T16X8 = 16

///|
pub const M12_INTERLACED = 128

///|
pub const M12_ZERO_MV = 512

///|
pub const M12_CBP = 1024

///|
pub const M12_QUANT = 2048

///|
pub const M12_FOR = 4096

///|
pub const M12_BACK = 8192

///|
pub const M12_SKIP = 131072

///|
pub const M12_PICT_FRAME = 3

///|
pub const M12_MT_FIELD = 1

///|
pub const M12_MT_FRAME = 2

///|
pub const M12_MT_DMV = 3

///|
pub const M12_MV_16X16 = 0

///|
pub const M12_MV_16X8 = 2

///|
pub const M12_MV_FIELD = 3

///|
pub const M12_MV_DMV = 4

///|
/// `ptype2mb_type` of `mpeg12.c`.
pub let m12_ptype2mb_type : Array[Int] = [
  M12_INTRA,
  M12_FOR | M12_CBP | M12_ZERO_MV | M12_T16X16,
  M12_FOR,
  M12_FOR | M12_CBP,
  M12_QUANT | M12_INTRA,
  M12_QUANT | M12_FOR | M12_CBP | M12_ZERO_MV | M12_T16X16,
  M12_QUANT | M12_FOR | M12_CBP,
]

///|
/// `btype2mb_type` of `mpeg12.c`.
pub let m12_btype2mb_type : Array[Int] = [
  M12_INTRA,
  M12_BACK,
  M12_BACK | M12_CBP,
  M12_FOR,
  M12_FOR | M12_CBP,
  M12_FOR | M12_BACK,
  M12_FOR | M12_BACK | M12_CBP,
  M12_QUANT | M12_INTRA,
  M12_QUANT | M12_BACK | M12_CBP,
  M12_QUANT | M12_FOR | M12_CBP,
  M12_QUANT | M12_FOR | M12_BACK | M12_CBP,
]

///|
/// The decoder state: the `Mpeg1Context` / `MPVContext` fields the MPEG-1/2
/// decoder reads, plus the bit reader of the slice being decoded.
pub struct M12Ctx {
  // lookup tables
  v_dc_lum : M12Vlc
  v_dc_chroma : M12Vlc
  v_mv : M12Vlc
  v_mbincr : M12Vlc
  v_mbpat : M12Vlc
  v_ptype : M12Vlc
  v_btype : M12Vlc
  v_rl1 : M12Vlc
  v_rl2 : M12Vlc
  // bit reader
  mut gbuf : Bytes
  mut gpos : Int
  mut gsize : Int
  // sequence and picture headers
  mut width : Int
  mut height : Int
  mut mb_width : Int
  mut mb_height : Int
  mut chroma_format : Int
  mut cxs : Int
  mut cys : Int
  mut is_mpeg2 : Bool
  codec_tag : String
  mut inited : Bool
  mut save_progressive_seq : Int
  mut save_chroma_format : Int
  mut mb_coded_width : Int
  mut mb_coded_height : Int
  mut progressive_sequence : Bool
  mut progressive_frame : Bool
  mut picture_structure : Int
  mut top_field_first : Bool
  mut frame_pred_frame_dct : Bool
  mut concealment_motion_vectors : Bool
  mut q_scale_type : Bool
  mut intra_vlc_format : Bool
  mut alternate_scan : Bool
  mut repeat_first_field : Bool
  mut composite_display_flag : Bool
  mut v_axis : Bool
  mut field_sequence : Int
  mut sub_carrier : Bool
  mut burst_amplitude : Int
  mut sub_carrier_phase : Int
  mut intra_dc_precision : Int
  mut pict_type : Int
  mpeg_f_code : Array[Int]
  full_pel : Array[Int]
  mut low_delay : Bool
  /// Output downscale factor: 0 = full, 1 = half, 2 = quarter, 3 = eighth.
  /// Set with `Mpeg12Decoder::set_lowres`.
  mut lowres : Int
  mut first_field : Bool
  mut first_slice : Bool
  mut v_edge_pos : Int
  intra_matrix : Array[Int]
  chroma_intra_matrix : Array[Int]
  inter_matrix : Array[Int]
  chroma_inter_matrix : Array[Int]
  mut scan : Array[Int]
  // GOP and picture bookkeeping
  mut sync : Bool
  mut closed_gop : Bool
  mut timecode_frame_start : Int64
  mut temporal_reference : Int
  mut aspect_ratio_info : Int
  mut frame_rate_index : Int
  mut frame_rate_ext_num : Int
  mut frame_rate_ext_den : Int
  mut profile : Int
  mut level : Int
  mut video_format : Int
  mut color_primaries : Int
  mut color_transfer : Int
  mut color_matrix : Int
  mut display_width : Int
  mut display_height : Int
  mut display_offsets : Array[(Int32, Int32)]
  pending_cc : Array[Byte]
  mut cc_format : Int
  mut pending_afd : Int
  mut pending_stereo_3d : String
  // reference pictures
  mut cur : M12Pic?
  mut last : M12Pic?
  mut next : M12Pic?
  /// The stride and first row of the field being decoded (`cur_pic.data`
  /// after `mpeg_field_start`).
  mut cur_linesize : Int32
  mut cur_uvlinesize : Int32
  mut cur_line_off : Int32
  // per-slice state
  mut mb_x : Int
  mut mb_y : Int
  mut qscale : Int
  mut skip_run : Int
  mut interlaced_dct : Bool
  mut mb_intra : Bool
  mut mv_dir : Int
  mut mv_type : Int
  /// `mv[dir][vector][axis]`, `last_mv[dir][vector][axis]`,
  /// `field_select[dir][vector]`.
  mv : Array[Array[Array[Int]]]
  last_mv : Array[Array[Array[Int]]]
  field_select : Array[Array[Int]]
  last_dc : Array[Int]
  block : Array[Array[Int32]]
  block_last_index : Array[Int]
  mut mb_type_buf : Array[Int]
  /// Scratch for the IDCT, which writes a whole 8x8 block at offset 0.
  idct_tmp : Array[Int32]
  /// Slices dropped by the packet being decoded.
  mut pending_errors : Int
  mut decoded_mb : Array[Bool]
  mut handled_missing_mb : Array[Bool]
  mut decoded_motion : Array[M12ConcealMotion?]
  mut decoded_field_motion : Array[M12FieldConcealMotion?]
  mut picture_had_error : Bool
  mut conceal_errors : Bool
}

///|
/// MPEG-1/2 video decoder session. Feed one packet at a time with `decode`;
/// each call returns the pictures that became complete, in output order. I
/// and P pictures come out one picture late unless the sequence sets
/// low_delay, so call `flush` after the last packet.
///
/// Damaged slices are dropped and missing macroblocks are concealed using
/// reference pictures or neighboring intra blocks. This is a basic concealment
/// strategy, not a port of all upstream error-resilience heuristics.
pub struct Mpeg12Decoder {
  priv c : M12Ctx
  priv mut errors : Int
}

///|
/// Start a session for a new elementary stream.
pub fn Mpeg12Decoder::new() -> Mpeg12Decoder {
  { c: m12_ctx_new(), errors: 0 }
}

///|
/// Create a decoder for an MPEG video stream with a special container codec
/// tag. VCR2 and BW10 may omit sequence headers, so their coded dimensions
/// must be supplied by the container. SLIF reads dimensions from its headers.
pub fn Mpeg12Decoder::new_tagged(tag : String, width : Int, height : Int) -> Mpeg12Decoder raise {
  if tag != "VCR2" && tag != "BW10" && tag != "SLIF" {
    fail("Mpeg12Decoder: unsupported codec tag")
  }
  if tag != "SLIF" && (width <= 0 || height <= 0 || width > 8192 || height > 8192 || ((width + 15) / 16) * ((height + 15) / 16) > 32768) {
    fail("Mpeg12Decoder: VCR2/BW10 require valid coded dimensions")
  }
  let c = m12_ctx_new(tag~)
  if tag != "SLIF" {
    c.width = width
    c.height = height
    c.low_delay = true
    c.is_mpeg2 = tag == "VCR2"
    c.progressive_sequence = true
    c.progressive_frame = true
    c.picture_structure = M12_PICT_FRAME
    c.frame_pred_frame_dct = true
    c.chroma_format = 1
    for i in 0..<64 {
      c.intra_matrix[i] = m12_default_intra_matrix[i]
      c.chroma_intra_matrix[i] = m12_default_intra_matrix[i]
      c.inter_matrix[i] = m12_default_non_intra_matrix[i]
      c.chroma_inter_matrix[i] = m12_default_non_intra_matrix[i]
    }
  }
  { c, errors: 0 }
}

///|
/// The number of slices dropped so far because their data was invalid.
pub fn Mpeg12Decoder::error_count(self : Mpeg12Decoder) -> Int {
  self.errors
}

///|
/// Enable or disable basic concealment of missing macroblocks (default on).
/// Corrupt-picture metadata is still reported when concealment is disabled.
pub fn Mpeg12Decoder::set_error_concealment(self : Mpeg12Decoder, enabled : Bool) -> Unit {
  self.c.conceal_errors = enabled
}

///|
/// Decode at a reduced output resolution: `level` 0 is full size, 1 half,
/// 2 quarter and 3 one eighth in both dimensions. The factor must be set
/// before the first `decode` call; it applies to every frame handed out
/// afterwards. With `level > 0` reference pictures are allocated at reduced
/// resolution, macroblocks are reconstructed with a 4/2/1-point low-frequency
/// IDCT and motion compensation reads the reduced reference planes with
/// scaled motion vectors (a reduced fast path; it approximates, not matches
/// bit-exactly, FFmpeg's lowres IDCT/MC).
pub fn Mpeg12Decoder::set_lowres(self : Mpeg12Decoder, level : Int) -> Unit raise {
  if level < 0 || level > 3 {
    fail("Mpeg12Decoder::set_lowres: level must be 0..=3")
  }
  self.c.lowres = level
}

///|
/// The output resolution factor chosen with `set_lowres` (0 by default).
pub fn Mpeg12Decoder::lowres(self : Mpeg12Decoder) -> Int {
  self.c.lowres
}

///|
/// Decode one packet. A packet should hold start-code-aligned data: whole
/// pictures, as MPEG program and transport stream demuxers deliver them.
/// Output is appended in decode order of the upstream decoder.
pub fn Mpeg12Decoder::decode(
  self : Mpeg12Decoder,
  data : Bytes,
) -> Array[Mpeg12Frame] {
  let out : Array[Mpeg12Frame] = []
  if data.length() == 0 ||
    (data.length() == 4 &&
      data[0].to_int() == 0 &&
      data[1].to_int() == 0 &&
      data[2].to_int() == 1 &&
      data[3].to_int() == 0xB7) {
    self.flush_into(out)
    return out
  }
  let r = self.c.decode_chunks(data, out)
  self.errors = self.errors + self.c.pending_errors
  self.c.pending_errors = 0
  if r < 0 {
    self.errors = self.errors + 1
  }
  if r != 0 {
    self.c.cur = None
  }
  out
}

///|
/// Hand out the last reference picture (the one still held for reordering)
/// and forget all reference pictures. Call after the last packet.
pub fn Mpeg12Decoder::flush(self : Mpeg12Decoder) -> Array[Mpeg12Frame] {
  let out : Array[Mpeg12Frame] = []
  self.flush_into(out)
  out
}

///|
pub fn Mpeg12Decoder::flush_into(self : Mpeg12Decoder, out : Array[Mpeg12Frame]) -> Unit {
  let c = self.c
  if !c.low_delay {
    match c.next {
      Some(p) => {
        out.push(m12_crop(p, lowres=c.lowres))
        c.next = None
      }
      None => ()
    }
  }
}

///|
/// Forget the sequence headers and reference pictures, as FFmpeg's `flush`
/// does on a seek. The quantizer matrices stay.
pub fn Mpeg12Decoder::reset(self : Mpeg12Decoder) -> Unit {
  let c = self.c
  c.sync = false
  c.closed_gop = false
  c.cur = None
  c.last = None
  c.next = None
  c.first_field = false
  c.pict_type = 0
  c.display_offsets = []
  c.pending_cc.clear()
  c.cc_format = 0
  c.pending_afd = -1
  c.pending_stereo_3d = ""
  c.decoded_mb = []
  c.handled_missing_mb = []
  c.decoded_motion = []
  c.decoded_field_motion = []
  c.picture_had_error = false
}

///|
/// Two directions, each with `vectors` motion vectors of two components.
pub fn m12_mv_table(vectors : Int) -> Array[Array[Array[Int]]] {
  Array::makei(2, fn(_d : Int) -> Array[Array[Int]] {
    Array::makei(vectors, fn(_v : Int) -> Array[Int] { [0, 0] })
  })
}

///|
pub fn m12_ctx_new(tag~ : String = "") -> M12Ctx {
  {
    v_dc_lum: m12_vlc_build(m12_dc_lum_code, m12_dc_lum_bits),
    v_dc_chroma: m12_vlc_build(m12_dc_chroma_code, m12_dc_chroma_bits),
    v_mv: m12_vlc_build(m12_mv_code, m12_mv_bits),
    v_mbincr: m12_vlc_build(m12_mbincr_code, m12_mbincr_bits),
    v_mbpat: m12_vlc_build(m12_mbpat_code, m12_mbpat_bits),
    v_ptype: m12_vlc_build(m12_ptype_code, m12_ptype_bits),
    v_btype: m12_vlc_build(m12_btype_code, m12_btype_bits),
    v_rl1: m12_vlc_build(m12_mpeg1_rl_code, m12_mpeg1_rl_bits),
    v_rl2: m12_vlc_build(m12_mpeg2_rl_code, m12_mpeg2_rl_bits),
    gbuf: b"",
    gpos: 0,
    gsize: 0,
    width: 0,
    height: 0,
    mb_width: 0,
    mb_height: 0,
    chroma_format: 1,
    cxs: 1,
    cys: 1,
    is_mpeg2: false,
    codec_tag: tag,
    inited: false,
    save_progressive_seq: -1,
    save_chroma_format: -1,
    mb_coded_width: -1,
    mb_coded_height: -1,
    progressive_sequence: false,
    progressive_frame: false,
    picture_structure: M12_PICT_FRAME,
    top_field_first: false,
    frame_pred_frame_dct: true,
    concealment_motion_vectors: false,
    q_scale_type: false,
    intra_vlc_format: false,
    alternate_scan: false,
    repeat_first_field: false,
    composite_display_flag: false,
    v_axis: false,
    field_sequence: 0,
    sub_carrier: false,
    burst_amplitude: 0,
    sub_carrier_phase: 0,
    intra_dc_precision: 0,
    pict_type: 0,
    mpeg_f_code: [1, 1, 1, 1],
    full_pel: [0, 0],
    low_delay: false,
    lowres: 0,
    first_field: false,
    first_slice: false,
    v_edge_pos: 0,
    intra_matrix: Array::make(64, 0),
    chroma_intra_matrix: Array::make(64, 0),
    inter_matrix: Array::make(64, 0),
    chroma_inter_matrix: Array::make(64, 0),
    scan: m12_zigzag_scan,
    sync: false,
    closed_gop: false,
    timecode_frame_start: -1,
    temporal_reference: 0,
    aspect_ratio_info: 1,
    frame_rate_index: 1,
    frame_rate_ext_num: 1,
    frame_rate_ext_den: 1,
    profile: 0,
    level: 0,
    video_format: -1,
    color_primaries: 2,
    color_transfer: 2,
    color_matrix: 2,
    display_width: 0,
    display_height: 0,
    display_offsets: [],
    pending_cc: [],
    cc_format: 0,
    pending_afd: -1,
    pending_stereo_3d: "",
    cur: None,
    last: None,
    next: None,
    cur_linesize: 0,
    cur_uvlinesize: 0,
    cur_line_off: 0,
    mb_x: 0,
    mb_y: 0,
    qscale: 1,
    skip_run: 0,
    interlaced_dct: false,
    mb_intra: false,
    mv_dir: 0,
    mv_type: 0,
    mv: m12_mv_table(4),
    last_mv: m12_mv_table(2),
    field_select: Array::makei(2, fn(_d : Int) -> Array[Int] { [0, 0] }),
    last_dc: [0, 0, 0],
    block: Array::makei(12, fn(_i : Int) -> Array[Int32] {
      Array::makei(64, fn(_k : Int) { 0 })
    }),
    block_last_index: Array::make(12, -1),
    mb_type_buf: [],
    idct_tmp: Array::makei(64, fn(_k : Int) { 0 }),
    pending_errors: 0,
    decoded_mb: [],
    handled_missing_mb: [],
    decoded_motion: [],
    decoded_field_motion: [],
    picture_had_error: false,
    conceal_errors: true,
  }
}

// ---------------------------------------------------------------------------
// Bit reader (GetBitContext with UNCHECKED_BITSTREAM_READER)
// ---------------------------------------------------------------------------

///|
/// Up to 32 bits at the current position. Past the end of the buffer the
/// reader sees zeros, and `bits_left` goes negative.
pub fn M12Ctx::peek(self : M12Ctx, n : Int) -> Int {
  if n == 0 {
    return 0
  }
  let p = self.gpos >> 3
  let sh = self.gpos & 7
  let mut v : UInt64 = 0
  for i in 0..<8 {
    let b = if p + i < self.gbuf.length() && (p + i) * 8 < self.gsize {
      self.gbuf[p + i].to_int()
    } else {
      0
    }
    v = (v << 8) | b.to_uint64()
  }
  ((v << sh) >> (64 - n)).to_int()
}

///|
pub fn M12Ctx::skip(self : M12Ctx, n : Int) -> Unit {
  self.gpos = self.gpos + n
}

///|
pub fn M12Ctx::bit(self : M12Ctx) -> Int {
  let v = self.peek(1)
  self.gpos = self.gpos + 1
  v
}

///|
pub fn M12Ctx::bits(self : M12Ctx, n : Int) -> Int {
  let v = self.peek(n)
  self.gpos = self.gpos + n
  v
}

///|
pub fn M12Ctx::sbits(self : M12Ctx, n : Int) -> Int {
  let v = self.bits(n)
  ;(v << (32 - n)) >> (32 - n)
}

///|
pub fn M12Ctx::bits_left(self : M12Ctx) -> Int {
  self.gsize - self.gpos
}

///|
/// Decode one symbol; -1 when no code matches the next bits.
pub fn M12Ctx::vlc(self : M12Ctx, t : M12Vlc) -> Int {
  let e = t.lut[self.peek(t.width)].to_int()
  if e == 0 {
    return -1
  }
  self.gpos = self.gpos + (e >> 8)
  e & 255
}

///|
/// Truncate to the `int16_t` the upstream block arrays hold.
pub fn m12_i16(v : Int) -> Int32 {
  ((v << 16) >> 16)
}

///|
/// Upstream compares `src_x` / `src_y` as unsigned against a non-negative
/// bound: a negative position counts as out of bounds.
pub fn m12_out_of_bounds(pos : Int, limit : Int) -> Bool {
  let l = if limit > 0 { limit } else { 0 }
  pos < 0 || pos >= l
}


