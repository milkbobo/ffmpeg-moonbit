// Moved to patented/h264 on 2026-12-08.
///|
/// Pure-MoonBit H.264 B-frame encoder (`§393`): bidirectionally predicted
/// pictures between the I/P reference chain, with frame reordering carried
/// by POC (type 0) so decoders reorder to display order.
///
/// Porting discipline (the same mirroring as the P slices): the encoder
/// keeps a real `H264DecCtx` mirror per B picture whose reference lists
/// hold the actual past/future reconstructions, and every decision the
/// syntax depends on runs through the DECODER'S OWN functions —
/// `h264_b_direct` (spatial direct, the colocated history is the future
/// P's motion state), `h264_pred_motion`, `h264_write_back_ref`,
/// `h264_write_back_part` and `h264_b_compensate` (MC with the (a+b+1)>>1
/// average) — so the local reconstruction is, by construction, what the
/// decoder produces.
///
/// Scope (v1): B macroblock kinds 0..3 — B_Direct_16x16, B_L1_16x16,
/// B_Bi_16x16, B_L0_16x16 — plus the B skip run (skip = direct with no
/// residual). 16x8/8x16/8x8 sub-partitioning, intra-in-B, weighted
/// prediction and B under VBV/ABR stay outside. Both entropy coders write
/// the same decisions; the mode decision prices candidates with the CAVLC
/// dry-run writer by default, or the live CABAC writer with full rollback
/// when `cabac_rd` is enabled.

///|
/// The decided B macroblock plan (kinds 0..3 of Table 7-11, plus the
/// sub-partitioned kinds 4..22 under the `b_parts` opt-in).
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
priv enum H264BPlan {
  /// B_Skip: direct macroblock, no residual, extends `mb_skip_run`.
  BSkip
  /// B_Direct_16x16 (kind 0): residual-coding direct macroblock.
  BDirect16
  /// B_L1_16x16 (kind 1): single future MV (list 1 keeps its single
  /// future reference, so no ref_idx is ever coded for it).
  BL1x16(Int32, Int32)
  /// B_Bi_16x16 (kind 2): one past and one future MV; `ref0` is the list 0
  /// reference index the forward partitions code.
  BBi16(Int32, Int32, Int32, Int32, Int32)
  /// B_L0_16x16 (kind 3): single past MV and its list 0 reference index.
  BL0x16(Int32, Int32, Int32)
  /// Intra16x16 inside the B slice (the `intra_in_b` opt-in, kinds
  /// 24..47): the signalled luma mode (encoder numbering DC/H/V/Plane),
  /// the availability-checked effective mode the prediction runs on, and
  /// the signalled chroma prediction mode.
  BI16(Int32, Int32, Int32)
  /// Intra_NxN (4x4) inside the B slice (the `intra4x4_in_b` opt-in,
  /// kind 23): the sixteen signalled `pred4x4` modes on the 4x4 grid
  /// (grid-indexed) and the signalled chroma prediction mode.
  BI4(Array[Int32], Int32)
  /// Intra 8x8 inside the B slice (the `dct8x8` opt-in, kind 23 with
  /// `transform_size_8x8_flag = 1`): the four signalled `pred8x8l` modes
  /// in block order and the signalled chroma prediction mode.
  BI8(Array[Int32], Int32)
  /// Sub-partitioned kinds 4..21 (the B_L0_16x8 .. B_Bi_8x16 two-partition
  /// kinds) and 22 (B_8x8): the kind, the four sub-macroblock types (kind
  /// 22 only, 0 elsewhere) and the quarter-pel MV of every (partition,
  /// list) pair whose mask bit is set, in the decode walk order — list 0's
  /// partitions first, then list 1's, partitions in `h264_b_partitions`
  /// order, plus each entry's list 0 reference index (list 1 entries carry
  /// 0; list 1 never codes a ref_idx). The commit walk may adjust entries
  /// (clipping an mvd into the syntax's reachable square), so the arrays
  /// are the single source of truth for every writer.
  BParts(Int32, Array[Int32], Array[(Int32, Int32)], Array[Int32])
}

///|
/// Access-unit delimiter for pictures that may contain B slices:
/// primary_pic_type 2 (I/P/B), nal_ref_idc 0 (H.264 7.4.1).
fn h264_enc_aud_b() -> Bytes {
  b"\x00\x00\x00\x01\x09\x50"
}

///|
/// B-capable SPS RBSP (Main profile, profile_idc 77; High profile 100
/// under `dct8x8` for the 8x8DCT signalling): identical to the Main SPS
/// except `pic_order_cnt_type = 0` (every slice carries
/// `pic_order_cnt_lsb`, 4 bits — the display order travels in the stream)
/// and `max_num_ref_frames = 2` (one past and one future reference). The
/// High variant inserts the chroma_format_idc block (as
/// `h264_enc_sps_body_high`) and drops the constraint flags.
fn h264_enc_sps_rbsp_b(
  p : H264EncParams,
  dct8x8~ : Bool = false,
  vbv~ : H264Vbv? = None,
  chroma_format~ : Int32 = 1,
) -> Bytes {
  let r = H264Rbsp::new()
  let high = dct8x8 || p.bit_depth > 8 || chroma_format > 1
  if high {
    r.put(h264_enc_profile_idc(p.bit_depth, 100, chroma=chroma_format), 8) // High / 422 / 10
    r.put(0, 8) // constraint_set0..5 + reserved_zero_2bits
  } else {
    r.put(77, 8) // profile_idc: Main
    r.put(0x40, 8) // constraint_set1 (A.2.2)
  }
  r.put(p.level_idc, 8)
  r.put_ue(0) // seq_parameter_set_id
  if high {
    r.put_ue(chroma_format) // chroma_format_idc: 4:2:0 / 4:2:2
    if chroma_format == 3 {
      r.put_bit(0)
    }
    r.put_ue(p.bit_depth - 8) // bit_depth_luma_minus8
    r.put_ue(p.bit_depth - 8) // bit_depth_chroma_minus8
    r.put_bit(0) // qpprime_y_zero_transform_bypass_flag
    r.put_bit(0) // seq_scaling_matrix_present_flag
  }
  r.put_ue(0) // log2_max_frame_num_minus4 -> 4-bit frame_num
  r.put_ue(0) // pic_order_cnt_type = 0
  r.put_ue(0) // log2_max_pic_order_cnt_lsb_minus4 -> 4-bit POC LSB
  // `§418`: the B schedule's DPB holds the past references plus the B's
  // future P — `nrefs` past slots plus one (2 for the single-reference
  // streams, unchanged), capped by the 16-frame syntax limit.
  r.put_ue((p.nrefs + 1).min(16)) // max_num_ref_frames
  r.put_bit(0) // gaps_in_frame_num_value_allowed_flag
  r.put_ue(p.mb_width() - 1)
  r.put_ue(p.mb_height() - 1)
  r.put_bit(1) // frame_mbs_only_flag
  r.put_bit(1) // direct_8x8_inference_flag (required for spatial direct)
  let crop = p.width % 16 != 0 || p.height % 16 != 0
  r.put_bit(if crop { 1 } else { 0 })
  if crop {
    r.put_ue(0)
    r.put_ue(
      (p.mb_width() * 16 - p.width) / (if chroma_format == 3 { 1 } else { 2 }),
    )
    r.put_ue(0)
    r.put_ue(
      (p.mb_height() * 16 - p.height) / (if chroma_format == 1 { 2 } else { 1 }),
    )
  }
  match vbv {
    None =>
      if p.sar.0 > 0 && p.sar.1 > 0 {
        r.put_bit(1) // vui_parameters_present_flag
        h264_enc_vui_aspect_ratio(r, p.sar)
        r.put_bit(0) // overscan_info_present_flag
        r.put_bit(0) // video_signal_type_present_flag
        r.put_bit(0) // chroma_loc_info_present_flag
        r.put_bit(0) // timing_info_present_flag
        r.put_bit(0) // nal_hrd_parameters_present_flag
        r.put_bit(0) // vcl_hrd_parameters_present_flag
        r.put_bit(0) // pic_struct_present_flag
        r.put_bit(0) // bitstream_restriction_flag
      } else {
        r.put_bit(0) // vui_parameters_present_flag
      }
    Some(v) => h264_enc_sps_vui(r, v, b_frames=true, sar=p.sar)
  }
  r.trailing_bits()
  r.finish_raw_of()
}

///|
/// The B SPS as a NAL unit (nal_unit_type 7, ref_idc 3).
fn h264_enc_write_sps_b(
  p : H264EncParams,
  dct8x8~ : Bool = false,
  vbv~ : H264Vbv? = None,
  chroma_format~ : Int32 = 1,
) -> Bytes {
  let body = h264_enc_escape(
    h264_enc_sps_rbsp_b(p, dct8x8~, vbv~, chroma_format~),
  )
  let out : Array[Byte] = [
    b'\x00',
    b'\x00',
    b'\x00',
    b'\x01',
    ((3 << 5) | 7).to_byte(),
  ]
  for i = 0; i < body.length(); i = i + 1 {
    out.push(body[i])
  }
  Bytes::from_array(out[:])
}

///|
/// Colocated motion history of a coded P (or I) picture, in the decoder's
/// `H264MbInfo` form: the per-4x4 MVs and reference indexes the spatial
/// direct mode of the NEXT B picture samples (`h264_colocated_sample`).
/// Only the fields the colocated reads are filled (luma MV/ref, the intra
/// bit); list-1 slots stay at their fresh defaults (a P picture has none).
fn h264_b_colocated_from_states(
  states : Array[H264PMbState],
) -> Array[H264MbInfo] {
  let infos : Array[H264MbInfo] = []
  for st in states {
    let info = h264_new_mb_info()
    for i = 0; i < 32; i = i + 1 {
      info.mv[i] = st.mv[i]
    }
    for i = 0; i < 16; i = i + 1 {
      info.ref_idx[i] = st.ref_idx[i]
    }
    if st.intra {
      info.mb_type_bits = h264_mb_type_intra16x16
    } else if st.has_data || st.intra {
      info.mb_type_bits = h264_mb_type_16x16
    } else {
      info.mb_type_bits = h264_mb_type_skip
    }
    infos.push(info)
  }
  infos
}

///|
/// A reference-picture wrapper around coded reconstruction planes.
fn h264_b_refpic(
  y : Array[Int32],
  u : Array[Int32],
  v : Array[Int32],
  ystride : Int32,
  cstride : Int32,
  pheight : Int32,
  poc : Int32,
  identity : Int32,
  chroma_h~ : Int32 = pheight / 2,
) -> H264RefPic {
  {
    identity,
    y,
    u,
    v,
    ystride,
    cstride,
    width: ystride,
    height: pheight,
    cwidth: cstride,
    cheight: chroma_h,
    poc,
    field_poc_top: poc,
    field_poc_bottom: poc,
    base_y: 0,
    base_u: 0,
    base_v: 0,
    parity: 0,
  }
}

///|
/// The B picture's decoder-context mirror: fresh `H264MbInfo` entries,
/// `slice_type_nos = 1`, list 0 = the past references (newest first, as
/// many as the reference history holds — one entry keeps the previous
/// single-reference streams), list 1 = the future reference, the colocated
/// history = the future picture's motion state, and the reconstruction
/// planes SHARED with the encoder (`h264_b_compensate` motion-compensates
/// straight into them). Spatial direct with 8x8 inference; list 1 stays a
/// single active reference.
fn h264_b_mirror_new(
  mb_width : Int32,
  mb_height : Int32,
  pps : H264Pps,
  /// Slice QP in extended units (`§412`): the mirror's `qscale` indexes
  /// the chroma/deblock tables, which live in the extended range.
  qp : Int32,
  ystride : Int32,
  cstride : Int32,
  pasts : Array[H264RefPic],
  future : H264RefPic,
  colocated : Array[H264MbInfo],
  rec_y : Array[Int32],
  rec_u : Array[Int32],
  rec_v : Array[Int32],
  cur_poc : Int32,
  bit_depth~ : Int32 = 8,
  /// `§420`: the B picture's chroma format (drives the mirror's
  /// prediction/MC geometry and the direct/colocated paths).
  chroma_format~ : Int32 = 1,
) -> H264DecCtx {
  let infos : Array[H264MbInfo] = []
  for _k = 0; _k < mb_width * mb_height; _k = _k + 1 {
    infos.push(h264_new_mb_info())
  }
  {
    bit_depth,
    chroma_format,
    chroma_hshift: if chroma_format == 3 {
      0
    } else {
      1
    },
    chroma_vshift: if chroma_format != 1 {
      0
    } else {
      1
    },
    si_slice: false,
    slice_num: 0,
    active_list: 0,
    ref_list1: [future],
    ref_count1: 1,
    direct_spatial: true,
    direct_8x8: true,
    colocated,
    reference_buffers: Map([]),
    colocated_mbaff: false,
    colocated_field_picture: false,
    poc: cur_poc,
    poc_top: cur_poc,
    poc_bottom: cur_poc,
    long_pocs: [],
    pps,
    mb_width,
    mb_height,
    field_picture: false,
    bottom_field: false,
    mb_aff: false,
    mb_field: false,
    prev_mb_skipped: false,
    next_mb_skipped: false,
    y: rec_y,
    u: rec_u,
    v: rec_v,
    ystride,
    cstride,
    infos,
    failed_mb: -1,
    qscale: qp,
    last_qscale_diff: 0,
    slice_type_nos: 1,
    cur_mb_is_intra: false,
    ref_count0: pasts.length(),
    ref_list0: pasts.copy(),
    mb_skip_run: -1,
    pwt: new_h264_pred_weight(),
  }
}

///|
/// Snapshot of the mirror fields one B macroblock's trial mutates: the
/// per-4x4 motion slots of both lists (direct writes them before the
/// winner is known). Restored when a non-direct plan wins.
priv struct H264BMbSnapshot {
  mv : Array[Int32]
  mv1 : Array[Int32]
  ref_idx : Array[Int32]
  ref_idx1 : Array[Int32]
  mvd : Array[Int32]
  mvd1 : Array[Int32]
  direct : Array[Bool]
}

///|
fn h264_b_mb_snapshot(info : H264MbInfo) -> H264BMbSnapshot {
  let mv = Array::make(32, 0)
  let mv1 = Array::make(32, 0)
  let ref_idx = Array::make(16, 0)
  let ref_idx1 = Array::make(16, 0)
  let mvd = Array::make(32, 0)
  let mvd1 = Array::make(32, 0)
  let direct = Array::make(16, false)
  for i = 0; i < 32; i = i + 1 {
    mv[i] = info.mv[i]
    mv1[i] = info.mv1[i]
    mvd[i] = info.mvd[i]
    mvd1[i] = info.mvd1[i]
  }
  for i = 0; i < 16; i = i + 1 {
    ref_idx[i] = info.ref_idx[i]
    ref_idx1[i] = info.ref_idx1[i]
    direct[i] = info.direct[i]
  }
  { mv, mv1, ref_idx, ref_idx1, mvd, mvd1, direct, }
}

///|
fn h264_b_mb_restore(info : H264MbInfo, snap : H264BMbSnapshot) -> Unit {
  for i = 0; i < 32; i = i + 1 {
    info.mv[i] = snap.mv[i]
    info.mv1[i] = snap.mv1[i]
    info.mvd[i] = snap.mvd[i]
    info.mvd1[i] = snap.mvd1[i]
  }
  for i = 0; i < 16; i = i + 1 {
    info.ref_idx[i] = snap.ref_idx[i]
    info.ref_idx1[i] = snap.ref_idx1[i]
    info.direct[i] = snap.direct[i]
  }
}

///|
/// Motion-compensate one whole 16x16 macroblock from a single list's MV
/// into the reconstruction planes (the unidirectional candidates).
fn H264PEncoder::mc_b_uni_into_rec(
  self : H264PEncoder,
  mirror : H264DecCtx,
  list : Int32,
  refi : Int32,
  mb_x : Int32,
  mb_y : Int32,
  mvx : Int32,
  mvy : Int32,
) -> Unit {
  let pred = h264_b_prediction(
    mirror, list, refi, mb_x, mb_y, 0, 0, 16, 16, mvx, mvy,
  )
  let weighted = self.pps.weighted_bipred_idc == 1
  let (wy, oy, dy) = h264_enc_b_weight_params(
    self.pwt,
    list,
    refi,
    0,
    bit_depth=self.p.bit_depth,
  )
  let (wu, ou, du) = h264_enc_b_weight_params(
    self.pwt,
    list,
    refi,
    1,
    bit_depth=self.p.bit_depth,
  )
  let (wv, ov, dv) = h264_enc_b_weight_params(
    self.pwt,
    list,
    refi,
    2,
    bit_depth=self.p.bit_depth,
  )
  let ybase = mb_y * 16 * self.ystride + mb_x * 16
  for row = 0; row < 16; row = row + 1 {
    for col = 0; col < 16; col = col + 1 {
      let v = pred[0][row * 16 + col]
      let val = if weighted {
        ((v * wy + (1 << (dy - 1))) >> dy) + oy
      } else {
        v
      }
      self.rec_y[ybase + row * self.ystride + col] = h264_clip8(
        val,
        bit_depth=self.p.bit_depth,
      )
    }
  }
  let cols = if self.pps.chroma_format == 3 { 16 } else { 8 }
  let rows = if self.pps.chroma_format != 1 { 16 } else { 8 }
  let cbase = mb_y * rows * self.cstride + mb_x * cols
  for c = 0; c < 2; c = c + 1 {
    let plane = if c == 0 { self.rec_u } else { self.rec_v }
    let src = pred[c + 1]
    let (wc, oc, dc) = if c == 0 { (wu, ou, du) } else { (wv, ov, dv) }
    for row = 0; row < rows; row = row + 1 {
      for col = 0; col < cols; col = col + 1 {
        let v = src[row * cols + col]
        let val = if weighted {
          ((v * wc + (1 << (dc - 1))) >> dc) + oc
        } else {
          v
        }
        plane[cbase + row * self.cstride + col] = h264_clip8(
          val,
          bit_depth=self.p.bit_depth,
        )
      }
    }
  }
}

///|
/// Motion-compensate the bidirectional candidate: both lists' predictors
/// averaged with the decoder's `(a + b + 1) >> 1` round.
fn H264PEncoder::mc_b_bi_into_rec(
  self : H264PEncoder,
  mirror : H264DecCtx,
  mb_x : Int32,
  mb_y : Int32,
  ref0 : Int32,
  mv0x : Int32,
  mv0y : Int32,
  mv1x : Int32,
  mv1y : Int32,
) -> Unit {
  let a = h264_b_prediction(
    mirror, 0, ref0, mb_x, mb_y, 0, 0, 16, 16, mv0x, mv0y,
  )
  let b = h264_b_prediction(mirror, 1, 0, mb_x, mb_y, 0, 0, 16, 16, mv1x, mv1y)
  let weighted = self.pps.weighted_bipred_idc == 1
  let bd = self.p.bit_depth
  let (wy0, oy0, dy0) = h264_enc_b_weight_params(
    self.pwt,
    0,
    ref0,
    0,
    bit_depth=bd,
  )
  let (wy1, oy1, _dy1) = h264_enc_b_weight_params(
    self.pwt,
    1,
    0,
    0,
    bit_depth=bd,
  )
  let (wu0, ou0, du0) = h264_enc_b_weight_params(
    self.pwt,
    0,
    ref0,
    1,
    bit_depth=bd,
  )
  let (wu1, ou1, _du1) = h264_enc_b_weight_params(
    self.pwt,
    1,
    0,
    1,
    bit_depth=bd,
  )
  let (wv0, ov0, dv0) = h264_enc_b_weight_params(
    self.pwt,
    0,
    ref0,
    2,
    bit_depth=bd,
  )
  let (wv1, ov1, _dv1) = h264_enc_b_weight_params(
    self.pwt,
    1,
    0,
    2,
    bit_depth=bd,
  )
  fn bi_avg(
    av : Int32,
    bv : Int32,
    w0 : Int32,
    w1 : Int32,
    o0 : Int32,
    o1 : Int32,
    denom : Int32,
  ) -> Int32 {
    ((av * w0 + bv * w1 + (1 << denom)) >> (denom + 1)) + ((o0 + o1 + 1) >> 1)
  }
  let ybase = mb_y * 16 * self.ystride + mb_x * 16
  for row = 0; row < 16; row = row + 1 {
    for col = 0; col < 16; col = col + 1 {
      let i = row * 16 + col
      let val = if weighted {
        bi_avg(a[0][i], b[0][i], wy0, wy1, oy0, oy1, dy0)
      } else {
        (a[0][i] + b[0][i] + 1) >> 1
      }
      self.rec_y[ybase + row * self.ystride + col] = h264_clip8(
        val,
        bit_depth=bd,
      )
    }
  }
  let cols = if self.pps.chroma_format == 3 { 16 } else { 8 }
  let rows = if self.pps.chroma_format != 1 { 16 } else { 8 }
  let cbase = mb_y * rows * self.cstride + mb_x * cols
  for c = 0; c < 2; c = c + 1 {
    let plane = if c == 0 { self.rec_u } else { self.rec_v }
    let sa = a[c + 1]
    let sb = b[c + 1]
    let (wc0, oc0, dc0) = if c == 0 { (wu0, ou0, du0) } else { (wv0, ov0, dv0) }
    let (wc1, oc1) = if c == 0 { (wu1, ou1) } else { (wv1, ov1) }
    for row = 0; row < rows; row = row + 1 {
      for col = 0; col < cols; col = col + 1 {
        let i = row * cols + col
        let val = if weighted {
          bi_avg(sa[i], sb[i], wc0, wc1, oc0, oc1, dc0)
        } else {
          (sa[i] + sb[i] + 1) >> 1
        }
        plane[cbase + row * self.cstride + col] = h264_clip8(val, bit_depth=bd)
      }
    }
  }
}

///|
/// Integer +-16 then 3x3 subpel motion search of a `w` x `h` block at MB
/// offset (`ox`, `oy`) against an explicit reference plane (the B lists'
/// planes), seeded at the zero MV and the prediction. Returns the
/// quarter-pel MV and its SAD.
fn H264PEncoder::me_b_part(
  self : H264PEncoder,
  ref_plane : Array[Int32],
  mb_x : Int32,
  mb_y : Int32,
  ox : Int32,
  oy : Int32,
  w : Int32,
  h : Int32,
  pmvx : Int32,
  pmvy : Int32,
) -> (Int32, Int32, Int32) {
  let src_row = mb_y * 16 + oy
  let src_col = mb_x * 16 + ox
  let mcbuf : Array[Int32] = Array::make(256, 0)
  fn sad_at(
    self : H264PEncoder,
    mcbuf : Array[Int32],
    ref_plane : Array[Int32],
    qx : Int32,
    qy : Int32,
    src_row : Int32,
    src_col : Int32,
  ) -> Int32 {
    h264_mc_luma(
      mcbuf,
      0,
      16,
      ref_plane,
      src_col + (qx >> 2),
      src_row + (qy >> 2),
      self.ystride,
      w,
      h,
      qx & 3,
      qy & 3,
      self.pwidth,
      self.pheight,
      bit_depth=self.p.bit_depth,
    )
    h264_p_sad_mc(
      self.src_y,
      mcbuf,
      src_row,
      src_col,
      self.ystride,
      self.pheight,
      self.pwidth,
      w~,
      h~,
    )
  }
  // Integer search seeded at zero and the predictor (first seed wins ties).
  let mut best_x = 0
  let mut best_y = 0
  let mut best_sad = sad_at(self, mcbuf, ref_plane, 0, 0, src_row, src_col)
  let seeds = [(pmvx >> 2, pmvy >> 2)]
  for s in seeds {
    let sx = if s.0 < -16 { -16 } else if s.0 > 16 { 16 } else { s.0 }
    let sy = if s.1 < -16 { -16 } else if s.1 > 16 { 16 } else { s.1 }
    let sad = sad_at(self, mcbuf, ref_plane, sx * 4, sy * 4, src_row, src_col)
    if sad < best_sad {
      best_sad = sad
      best_x = sx
      best_y = sy
    }
  }
  for dy = -16; dy <= 16; dy = dy + 1 {
    for dx = -16; dx <= 16; dx = dx + 1 {
      if dx == 0 && dy == 0 {
        continue
      }
      let sad = sad_at(self, mcbuf, ref_plane, dx * 4, dy * 4, src_row, src_col)
      if sad < best_sad {
        best_sad = sad
        best_x = dx
        best_y = dy
      }
    }
  }
  // Subpel refinement over the 3x3 quarter-pel neighbourhood.
  let mut best_qx = best_x * 4
  let mut best_qy = best_y * 4
  let mut best_qsad = best_sad
  for sy = -1; sy <= 1; sy = sy + 1 {
    for sx = -1; sx <= 1; sx = sx + 1 {
      if sx == 0 && sy == 0 {
        continue
      }
      let qx = best_x * 4 + sx
      let qy = best_y * 4 + sy
      if qx >= 0 && qy >= 0 {
        let sad = sad_at(self, mcbuf, ref_plane, qx, qy, src_row, src_col)
        if sad < best_qsad {
          best_qsad = sad
          best_qx = qx
          best_qy = qy
        }
      }
    }
  }
  // The mvd syntax clips its magnitude at 70 (both entropy coders), so the
  // decoder cannot represent an MV further than 70 quarter-pels from the
  // prediction; clamp the search result onto that reachable square.
  let lim = 70
  if best_qx - pmvx > lim {
    best_qx = pmvx + lim
  }
  if pmvx - best_qx > lim {
    best_qx = pmvx - lim
  }
  if best_qy - pmvy > lim {
    best_qy = pmvy + lim
  }
  if pmvy - best_qy > lim {
    best_qy = pmvy - lim
  }
  (best_qx, best_qy, best_qsad)
}

///|
/// Residual coding of one B macroblock: the reconstruction planes must
/// already hold the plan's prediction (direct compensation, unidirectional
/// or bidirectional MC). The transform/quantise/reconstruct chain and the
/// `cur_nz` mirror semantics are the inter ones of `code_mb_residuals`
/// (4x4 for subsampled formats; eligible 4:4:4 plans may use 8x8).
fn H264PEncoder::code_b_mb_residuals(
  self : H264PEncoder,
  mb_x : Int32,
  mb_y : Int32,
  /// User-space QP (0..51): `mb_qp_delta`-style differences stay in that
  /// space, only the quantiser tables take the extended one (`§412`).
  qp_user : Int32,
  dct8_allowed~ : Bool = true,
) -> H264PMbCode {
  if self.pps.chroma_format == 3 {
    return self.code_b444_residuals(mb_x, mb_y, qp_user, dct8_allowed~)
  }
  let qp = self.p.qp_ext(qp_user)
  let bit_depth = self.p.bit_depth
  let mb_idx = mb_y * self.mb_width + mb_x
  for i = 0; i < 48; i = i + 1 {
    self.cur_nz[i] = self.states[mb_idx].nz[i]
  }
  // §422e: eligible inter macroblocks code the luma as 8x8 transforms
  // (`dct8_allowed` mirrors the decoder gate of `h264_b_mb.mbt`; the
  // 4:2:0/4:2:2 chroma always stays 4x4 + DC — only 4:4:4 promotes its
  // planes). The CAVLC nC mirror of an 8x8DCT macroblock is filled
  // progressively by the syntax layer (`write_luma8_cavlc`), so the
  // seeded luma counts must not survive — the P inter path's rule.
  let dct8 = self.dct8x8 && dct8_allowed
  if dct8 {
    for g = 0; g < 16; g = g + 1 {
      self.cur_nz[g] = 0
    }
  }
  let qmul_y = h264_build_dequant4(self.pps, 3, qp)
  let qmul8 = if dct8 {
    h264_build_dequant8(self.pps, 3, qp)
  } else {
    Array::make(64, 0)
  }
  let luma_store : Array[Int32] = Array::make(256, 0)
  let luma8_store : Array[Int32] = Array::make(256, 0)
  let mut luma_cbp = 0
  let mb : Array[Int32] = Array::make(768, 0)
  let ybase = mb_y * 16 * self.ystride + mb_x * 16
  let cbase = mb_y *
    (if self.pps.chroma_format == 2 { 16 } else { 8 }) *
    self.cstride +
    mb_x * 8
  if dct8 {
    // Inter 8x8DCT luma (§422e): four 8x8 blocks against the inter dequant8
    // matrix 3, cbp bit per block, reconstructed inline (the final 4x4 idct
    // pass below is skipped). Each block's CAVLC residual is written later
    // as four interleaved sub-lists by the syntax layer.
    for i8 = 0; i8 < 4; i8 = i8 + 1 {
      let bx8 = i8 % 2
      let by8 = i8 / 2
      let off = ybase + by8 * 8 * self.ystride + bx8 * 8
      let res : Array[Int32] = Array::make(64, 0)
      for row = 0; row < 8; row = row + 1 {
        for col = 0; col < 8; col = col + 1 {
          res[row * 8 + col] = self.src_y[off + row * self.ystride + col] -
            self.rec_y[off + row * self.ystride + col]
        }
      }
      let levels = h264_enc_fdct8_quant_res(res, 0, qp)
      let mut total = 0
      for s = 0; s < 64; s = s + 1 {
        luma8_store[64 * i8 + s] = levels[s]
        if levels[s] != 0 {
          total = total + 1
          mb[64 * i8 + s] = h264_enc_dequant_level(
            levels[s],
            qmul8[s],
            bit_depth~,
          )
        }
      }
      if total != 0 {
        luma_cbp = luma_cbp | (1 << i8)
        if total == 1 && mb[64 * i8] != 0 {
          h264_idct8_dc_add(
            self.rec_y,
            off,
            self.ystride,
            mb,
            64 * i8,
            bit_depth~,
          )
        } else {
          h264_idct8_add(self.rec_y, off, self.ystride, mb, 64 * i8, bit_depth~)
        }
      }
    }
  } else {
    for i = 0; i < 16; i = i + 1 {
      let gx = h264_luma_block_x[i]
      let gy = h264_luma_block_y[i]
      let g = gy * 4 + gx
      let off = ybase + gy * 4 * self.ystride + gx * 4
      let res : Array[Int32] = Array::make(16, 0)
      for row = 0; row < 4; row = row + 1 {
        for col = 0; col < 4; col = col + 1 {
          res[row * 4 + col] = self.src_y[off + row * self.ystride + col] -
            self.rec_y[off + row * self.ystride + col]
        }
      }
      let levels = h264_enc_fdct_quant_res(res, 0, qp)
      let mut total = 0
      for s = 0; s < 16; s = s + 1 {
        luma_store[16 * i + s] = levels[s]
        if levels[s] != 0 {
          total = total + 1
          mb[16 * i + s] = h264_enc_dequant_level(
            levels[s],
            qmul_y[s],
            bit_depth~,
          )
        }
      }
      self.cur_nz[g] = total
      if total != 0 {
        luma_cbp = luma_cbp | (1 << (i / 4))
      }
    }
  }
  let qmul_c = [
    h264_build_dequant4(self.pps, 4, self.chroma_qp),
    h264_build_dequant4(self.pps, 5, self.chroma_qp),
  ]
  let cf = self.pps.chroma_format
  let nblk = 4 * cf
  let chroma_dc_store : Array[Array[Int32]] = [
    Array::make(16, 0),
    Array::make(16, 0),
  ]
  let chroma_ac_store : Array[Array[Int32]] = [
    Array::make(16 * nblk, 0),
    Array::make(16 * nblk, 0),
  ]
  let chroma_dc_nz : Array[Bool] = [false, false]
  let chroma_ac_nz_mirror : Array[Int32] = Array::make(48, 0)
  for c = 0; c < 2; c = c + 1 {
    let src = if c == 0 { self.src_u } else { self.src_v }
    let rec = if c == 0 { self.rec_u } else { self.rec_v }
    let sums : Array[Int32] = Array::make(nblk, 0)
    for i = 0; i < nblk; i = i + 1 {
      let bx = i % 2 * 4
      let by = i / 2 * 4
      let mut sum = 0
      for row = 0; row < 4; row = row + 1 {
        for col = 0; col < 4; col = col + 1 {
          sum = sum +
            src[cbase + (by + row) * self.cstride + bx + col] -
            rec[cbase + (by + row) * self.cstride + bx + col]
        }
      }
      sums[i] = sum
    }
    let dc_store : Array[Int32] = Array::make(16, 0)
    let dc_n = if cf == 2 {
      h264_enc_chroma422_dc_hadamard_quant(sums, dc_store, self.chroma_qp)
      8
    } else {
      ignore(
        h264_enc_chroma_dc_hadamard_quant(sums, dc_store, 0, self.chroma_qp),
      )
      4
    }
    chroma_dc_store[c] = dc_store
    let mut any_dc = false
    for s2 = 0; s2 < dc_n; s2 = s2 + 1 {
      if dc_store[s2] != 0 {
        any_dc = true
        break
      }
    }
    chroma_dc_nz[c] = any_dc
    if cf == 2 {
      for k = 0; k < 8; k = k + 1 {
        let lv = dc_store[k]
        if lv != 0 {
          mb[256 + 256 * c + h264_chroma422_dc_scan[k]] = lv
        }
      }
    } else {
      for s = 0; s < 4; s = s + 1 {
        if dc_store[s] != 0 {
          mb[256 + 256 * c + 16 * s] = dc_store[s]
        }
      }
    }
    for i = 0; i < nblk; i = i + 1 {
      let bx = i % 2 * 4
      let by = i / 2 * 4
      let res : Array[Int32] = Array::make(16, 0)
      for row = 0; row < 4; row = row + 1 {
        for col = 0; col < 4; col = col + 1 {
          res[row * 4 + col] = src[cbase + (by + row) * self.cstride + bx + col] -
            rec[cbase + (by + row) * self.cstride + bx + col]
        }
      }
      let levels = h264_enc_fdct_quant_res(res, 0, self.chroma_qp)
      levels[0] = 0
      let mut total = 0
      for s = 0; s < 16; s = s + 1 {
        chroma_ac_store[c][16 * i + s] = levels[s]
        if levels[s] != 0 {
          total = total + 1
          mb[256 + 256 * c + 16 * i + s] = h264_enc_dequant_level(
            levels[s],
            qmul_c[c][s],
            bit_depth~,
          )
        }
      }
      chroma_ac_nz_mirror[16 + 16 * c + i] = total
    }
  }
  let chroma_c_cbp = if chroma_dc_nz[0] || chroma_dc_nz[1] {
    let any_ac = chroma_ac_nz_count(chroma_ac_store)
    if any_ac {
      2
    } else {
      1
    }
  } else {
    0
  }
  // Inter nC semantics: the AC counts follow the syntax (zero when the
  // cbp does not code AC), the DC flags ride `cbp_all`.
  for c = 0; c < 2; c = c + 1 {
    for i = 0; i < nblk; i = i + 1 {
      self.cur_nz[16 + 16 * c + i] = if chroma_c_cbp == 2 {
        chroma_ac_nz_mirror[16 + 16 * c + i]
      } else {
        0
      }
    }
  }
  for c = 0; c < 2; c = c + 1 {
    let plane = if c == 0 { self.rec_u } else { self.rec_v }
    if chroma_dc_nz[c] {
      if cf == 2 {
        h264_chroma422_dc_dequant_idct(
          mb,
          256 + 256 * c,
          h264_build_dequant4(self.pps, 4 + c, self.chroma_qp + 3)[0],
          bit_depth=self.p.bit_depth,
        )
      } else {
        h264_chroma_dc_dequant_idct(
          mb,
          256 + 256 * c,
          qmul_c[c][0],
          bit_depth=self.p.bit_depth,
        )
      }
    }
    for i = 0; i < nblk; i = i + 1 {
      let bx = i % 2 * 4
      let by = i / 2 * 4
      let off = cbase + by * self.cstride + bx
      let bo = 256 + 256 * c + 16 * i
      let nzv = if chroma_c_cbp == 2 {
        chroma_block_nz(chroma_ac_store[c], i)
      } else {
        0
      }
      if nzv != 0 {
        h264_idct_add(
          plane,
          off,
          self.cstride,
          mb,
          bo,
          bit_depth=self.p.bit_depth,
        )
      } else if mb[bo] != 0 {
        h264_idct_dc_add(
          plane,
          off,
          self.cstride,
          mb,
          bo,
          bit_depth=self.p.bit_depth,
        )
      }
    }
  }
  // The 8x8 arm reconstructed the luma inline; this pass is 4x4-only.
  if !dct8 {
    for i = 0; i < 16; i = i + 1 {
      let gx = h264_luma_block_x[i]
      let gy = h264_luma_block_y[i]
      let off = ybase + gy * 4 * self.ystride + gx * 4
      if self.cur_nz[gy * 4 + gx] != 0 {
        h264_idct_add(
          self.rec_y,
          off,
          self.ystride,
          mb,
          16 * i,
          bit_depth=self.p.bit_depth,
        )
      } else if mb[16 * i] != 0 {
        h264_idct_dc_add(
          self.rec_y,
          off,
          self.ystride,
          mb,
          16 * i,
          bit_depth=self.p.bit_depth,
        )
      }
    }
  }
  {
    luma_cbp,
    chroma_c_cbp,
    luma_store,
    luma_dc_store: Array::make(16, 0),
    chroma_dc_store,
    chroma_ac_store,
    dct8,
    luma8_store,
    planes_444: Array::make(768, 0),
  }
}

///|
/// Residual coding of one Intra16x16 B macroblock (the `intra_in_b`
/// opt-in): lays the luma prediction of `eff` and the chroma prediction of
/// `chroma_sig` into the reconstruction planes, then codes the I16x16
/// residual — the Hadamard luma DC block (matrix 0), the cbp-gated 4x4 AC
/// blocks with their DC slot forced empty, and the chroma residual with
/// the intra matrices 1/2. The nC mirror follows the intra syntax (fresh
/// zero counts; the luma AC counts are written only when the cbp signals
/// AC, chroma's only when `cbp&0x20`).
fn H264PEncoder::code_b_mb_i16_residuals(
  self : H264PEncoder,
  mb_x : Int32,
  mb_y : Int32,
  eff : Int32,
  chroma_sig : Int32,
  /// User-space QP (0..51); the quantiser tables take the extended one.
  qp_user : Int32,
) -> H264PMbCode {
  if self.pps.chroma_format == 3 {
    return self.code_bi16444_residuals(mb_x, mb_y, eff, qp_user)
  }
  let qp = self.p.qp_ext(qp_user)
  let bit_depth = self.p.bit_depth
  self.predict_i16_planes(mb_x, mb_y, eff, chroma_sig)
  for i = 0; i < 48; i = i + 1 {
    self.cur_nz[i] = 0
  }
  let qmul_y = h264_build_dequant4(self.pps, 0, qp)
  let luma_store : Array[Int32] = Array::make(256, 0)
  let luma_dc_store : Array[Int32] = Array::make(16, 0)
  let i16_ac_nz : Array[Int32] = Array::make(16, 0)
  let mut luma_cbp = 0
  let mb : Array[Int32] = Array::make(768, 0)
  let ybase = mb_y * 16 * self.ystride + mb_x * 16
  // Luma DC: the residual DC of every 4x4 block through the Hadamard.
  let sums : Array[Int32] = Array::make(16, 0)
  for g = 0; g < 16; g = g + 1 {
    let bx = h264_luma_block_x[g]
    let by = h264_luma_block_y[g]
    let off = ybase + by * 4 * self.ystride + bx * 4
    let mut sum = 0
    for row = 0; row < 4; row = row + 1 {
      for col = 0; col < 4; col = col + 1 {
        sum = sum +
          self.src_y[off + row * self.ystride + col] -
          self.rec_y[off + row * self.ystride + col]
      }
    }
    sums[by * 4 + bx] = sum
  }
  ignore(h264_enc_luma_dc_hadamard_quant(sums, 0, 4, luma_dc_store, 0, qp))
  let mut any_ac = false
  for i = 0; i < 16; i = i + 1 {
    let gx = h264_luma_block_x[i]
    let gy = h264_luma_block_y[i]
    let g = gy * 4 + gx
    let off = ybase + gy * 4 * self.ystride + gx * 4
    let res : Array[Int32] = Array::make(16, 0)
    for row = 0; row < 4; row = row + 1 {
      for col = 0; col < 4; col = col + 1 {
        res[row * 4 + col] = self.src_y[off + row * self.ystride + col] -
          self.rec_y[off + row * self.ystride + col]
      }
    }
    let levels = h264_enc_fdct_quant_res(res, 0, qp)
    let mut total = 0
    for s = 0; s < 16; s = s + 1 {
      let lv = if s == 0 { 0 } else { levels[s] }
      luma_store[16 * i + s] = lv
      if lv != 0 {
        total = total + 1
        mb[16 * i + s] = h264_enc_dequant_level(lv, qmul_y[s], bit_depth~)
      }
    }
    i16_ac_nz[g] = total
    if total != 0 {
      any_ac = true
    }
  }
  if any_ac {
    luma_cbp = 15
    for g = 0; g < 16; g = g + 1 {
      self.cur_nz[g] = i16_ac_nz[g]
    }
  }
  let (chroma_dc_store, chroma_ac_store, chroma_c_cbp) = self.code_b_mb_chroma_intra(
    mb_x, mb_y, chroma_sig, mb,
  )
  // `h264_recon_mb`'s I16 order: scatter the Hadamard DC first, then the
  // per-block IDCT (or the DC-only add for blocks with no AC levels).
  let mut dc_total = 0
  for s = 0; s < 16; s = s + 1 {
    if luma_dc_store[s] != 0 {
      dc_total = dc_total + 1
    }
  }
  if dc_total > 0 {
    let dc_raw : Array[Int32] = Array::make(16, 0)
    for s = 0; s < 16; s = s + 1 {
      dc_raw[s] = luma_dc_store[s]
    }
    h264_luma_dc_dequant_idct(
      mb,
      0,
      dc_raw,
      0,
      qmul_y[0],
      bit_depth=self.p.bit_depth,
    )
  }
  for i = 0; i < 16; i = i + 1 {
    let gx = h264_luma_block_x[i]
    let gy = h264_luma_block_y[i]
    let g = gy * 4 + gx
    let off = ybase + gy * 4 * self.ystride + gx * 4
    if i16_ac_nz[g] != 0 {
      h264_idct_add(
        self.rec_y,
        off,
        self.ystride,
        mb,
        16 * i,
        bit_depth=self.p.bit_depth,
      )
    } else if mb[16 * i] != 0 {
      h264_idct_dc_add(
        self.rec_y,
        off,
        self.ystride,
        mb,
        16 * i,
        bit_depth=self.p.bit_depth,
      )
    }
  }
  {
    luma_cbp,
    chroma_c_cbp,
    luma_store,
    luma_dc_store,
    chroma_dc_store,
    chroma_ac_store,
    dct8: false,
    luma8_store: Array::make(256, 0),
    planes_444: Array::make(768, 0),
  }
}

///|
/// The intra chroma chain shared by the B slice's I16x16 and Intra_NxN
/// candidates: lay `chroma_sig`'s prediction into the chroma
/// reconstruction planes, code the Hadamard DC and the AC residuals with
/// the intra matrices 1/2, follow the intra nC semantics (counts written
/// only when cbp&0x20) and reconstruct into the planes. Fills the chroma
/// sections of the shared `mb` dequant buffer.
fn H264PEncoder::code_b_mb_chroma_intra(
  self : H264PEncoder,
  mb_x : Int32,
  mb_y : Int32,
  chroma_sig : Int32,
  mb : Array[Int32],
) -> (Array[Array[Int32]], Array[Array[Int32]], Int32) {
  let bit_depth = self.p.bit_depth
  self.predict_intra_chroma(mb_x, mb_y, chroma_sig)
  let cbase = mb_y *
    (if self.pps.chroma_format == 2 { 16 } else { 8 }) *
    self.cstride +
    mb_x * 8
  let qmul_c = [
    h264_build_dequant4(self.pps, 1, self.chroma_qp),
    h264_build_dequant4(self.pps, 2, self.chroma_qp),
  ]
  let cf = self.pps.chroma_format
  let nblk = 4 * cf
  let chroma_dc_store : Array[Array[Int32]] = [
    Array::make(16, 0),
    Array::make(16, 0),
  ]
  let chroma_ac_store : Array[Array[Int32]] = [
    Array::make(16 * nblk, 0),
    Array::make(16 * nblk, 0),
  ]
  let chroma_dc_nz : Array[Bool] = [false, false]
  let chroma_ac_nz_mirror : Array[Int32] = Array::make(48, 0)
  for c = 0; c < 2; c = c + 1 {
    let src = if c == 0 { self.src_u } else { self.src_v }
    let rec = if c == 0 { self.rec_u } else { self.rec_v }
    let sums : Array[Int32] = Array::make(nblk, 0)
    for i = 0; i < nblk; i = i + 1 {
      let bx = i % 2 * 4
      let by = i / 2 * 4
      let mut sum = 0
      for row = 0; row < 4; row = row + 1 {
        for col = 0; col < 4; col = col + 1 {
          sum = sum +
            src[cbase + (by + row) * self.cstride + bx + col] -
            rec[cbase + (by + row) * self.cstride + bx + col]
        }
      }
      sums[i] = sum
    }
    let dc_store : Array[Int32] = Array::make(16, 0)
    let dc_n = if cf == 2 {
      h264_enc_chroma422_dc_hadamard_quant(sums, dc_store, self.chroma_qp)
      8
    } else {
      ignore(
        h264_enc_chroma_dc_hadamard_quant(sums, dc_store, 0, self.chroma_qp),
      )
      4
    }
    chroma_dc_store[c] = dc_store
    let mut any_dc = false
    for s2 = 0; s2 < dc_n; s2 = s2 + 1 {
      if dc_store[s2] != 0 {
        any_dc = true
        break
      }
    }
    chroma_dc_nz[c] = any_dc
    if cf == 2 {
      for k = 0; k < 8; k = k + 1 {
        let lv = dc_store[k]
        if lv != 0 {
          mb[256 + 256 * c + h264_chroma422_dc_scan[k]] = lv
        }
      }
    } else {
      for s = 0; s < 4; s = s + 1 {
        if dc_store[s] != 0 {
          mb[256 + 256 * c + 16 * s] = dc_store[s]
        }
      }
    }
    for i = 0; i < nblk; i = i + 1 {
      let bx = i % 2 * 4
      let by = i / 2 * 4
      let res : Array[Int32] = Array::make(16, 0)
      for row = 0; row < 4; row = row + 1 {
        for col = 0; col < 4; col = col + 1 {
          res[row * 4 + col] = src[cbase + (by + row) * self.cstride + bx + col] -
            rec[cbase + (by + row) * self.cstride + bx + col]
        }
      }
      let levels = h264_enc_fdct_quant_res(res, 0, self.chroma_qp)
      levels[0] = 0
      let mut total = 0
      for s = 0; s < 16; s = s + 1 {
        chroma_ac_store[c][16 * i + s] = levels[s]
        if levels[s] != 0 {
          total = total + 1
          mb[256 + 256 * c + 16 * i + s] = h264_enc_dequant_level(
            levels[s],
            qmul_c[c][s],
            bit_depth~,
          )
        }
      }
      chroma_ac_nz_mirror[16 + 16 * c + i] = total
    }
  }
  let chroma_c_cbp = if chroma_dc_nz[0] || chroma_dc_nz[1] {
    let any_ac = chroma_ac_nz_count(chroma_ac_store)
    if any_ac {
      2
    } else {
      1
    }
  } else {
    0
  }
  // Intra chroma nC: the counts are only touched when cbp&0x20 (ccb == 2);
  // the zero seed survives otherwise.
  if chroma_c_cbp == 2 {
    for c = 0; c < 2; c = c + 1 {
      for i = 0; i < nblk; i = i + 1 {
        self.cur_nz[16 + 16 * c + i] = chroma_ac_nz_mirror[16 + 16 * c + i]
      }
    }
  }
  for c = 0; c < 2; c = c + 1 {
    let plane = if c == 0 { self.rec_u } else { self.rec_v }
    if chroma_dc_nz[c] {
      if cf == 2 {
        h264_chroma422_dc_dequant_idct(
          mb,
          256 + 256 * c,
          h264_build_dequant4(self.pps, 1 + c, self.chroma_qp + 3)[0],
          bit_depth=self.p.bit_depth,
        )
      } else {
        h264_chroma_dc_dequant_idct(
          mb,
          256 + 256 * c,
          qmul_c[c][0],
          bit_depth=self.p.bit_depth,
        )
      }
    }
    for i = 0; i < nblk; i = i + 1 {
      let bx = i % 2 * 4
      let by = i / 2 * 4
      let off = cbase + by * self.cstride + bx
      let bo = 256 + 256 * c + 16 * i
      let nzv = if chroma_c_cbp == 2 {
        chroma_block_nz(chroma_ac_store[c], i)
      } else {
        0
      }
      if nzv != 0 {
        h264_idct_add(
          plane,
          off,
          self.cstride,
          mb,
          bo,
          bit_depth=self.p.bit_depth,
        )
      } else if mb[bo] != 0 {
        h264_idct_dc_add(
          plane,
          off,
          self.cstride,
          mb,
          bo,
          bit_depth=self.p.bit_depth,
        )
      }
    }
  }
  (chroma_dc_store, chroma_ac_store, chroma_c_cbp)
}

///|
/// Residual coding of one Intra_NxN (4x4) B macroblock (the
/// `intra4x4_in_b` opt-in): the shared sequential pass replays the plan's
/// sixteen signalled modes — each block predicted from the reconstruction
/// built so far, quantised with the intra matrix 0 and reconstructed in
/// place — then the shared intra chroma chain. The nC mirror carries every
/// block's count (the decoder's intra seed is zero, so uncoded blocks read
/// fresh zeros).
fn H264PEncoder::code_b_mb_i4_residuals(
  self : H264PEncoder,
  mb_x : Int32,
  mb_y : Int32,
  raw_modes : Array[Int32],
  chroma_sig : Int32,
  qp : Int32,
) -> H264PMbCode {
  if self.pps.chroma_format == 3 {
    return self.code_bi444_residuals(mb_x, mb_y, raw_modes, qp)
  }
  for i = 0; i < 48; i = i + 1 {
    self.cur_nz[i] = 0
  }
  let luma_store : Array[Int32] = Array::make(256, 0)
  let mb : Array[Int32] = Array::make(768, 0)
  let scratch_modes : Array[Int32] = Array::make(16, 0)
  let mut luma_cbp = 0
  match
    h264_enc_luma_i4_pass(
      self.src_y,
      self.rec_y,
      self.ystride,
      mb_x,
      mb_y,
      self.pps,
      self.p.qp_ext(qp),
      luma_store,
      scratch_modes,
      mb,
      h264_enc_i4_avail(mb_x, mb_y, self.mb_width),
      fixed_modes=raw_modes,
      bit_depth=self.p.bit_depth,
    ) {
    Ok((_, cbp)) => luma_cbp = cbp
    Err(e) => abort("h264 enc b: I4 replay failed: \{e}")
  }
  for i = 0; i < 16; i = i + 1 {
    let g = h264_luma_block_y[i] * 4 + h264_luma_block_x[i]
    let mut total = 0
    for s = 0; s < 16; s = s + 1 {
      if luma_store[16 * i + s] != 0 {
        total = total + 1
      }
    }
    self.cur_nz[g] = total
  }
  let (chroma_dc_store, chroma_ac_store, chroma_c_cbp) = self.code_b_mb_chroma_intra(
    mb_x, mb_y, chroma_sig, mb,
  )
  {
    luma_cbp,
    chroma_c_cbp,
    luma_store,
    luma_dc_store: Array::make(16, 0),
    chroma_dc_store,
    chroma_ac_store,
    dct8: false,
    luma8_store: Array::make(256, 0),
    planes_444: Array::make(768, 0),
  }
}

///|
/// Residual coding of one Intra 8x8 B macroblock (the `dct8x8` opt-in,
/// kind 23 with `transform_size_8x8_flag = 1`): the shared sequential pass
/// replays the plan's four `pred8x8l` modes — each 8x8 block predicted
/// from the reconstruction built so far, transformed with the 8x8 DCT,
/// quantised with the intra matrix 0 and reconstructed in place — then
/// the shared intra chroma chain. The luma nC mirror stays at the intra
/// zero seed; the syntax layer fills it progressively.
fn H264PEncoder::code_b_mb_i8_residuals(
  self : H264PEncoder,
  mb_x : Int32,
  mb_y : Int32,
  raw_modes : Array[Int32],
  chroma_sig : Int32,
  qp : Int32,
) -> H264PMbCode {
  if self.pps.chroma_format == 3 {
    return self.code_mb_residuals(mb_x, mb_y, I8(raw_modes, 0), qp)
  }
  for i = 0; i < 48; i = i + 1 {
    self.cur_nz[i] = 0
  }
  let luma_store : Array[Int32] = Array::make(256, 0)
  let luma8_store : Array[Int32] = Array::make(256, 0)
  let mb : Array[Int32] = Array::make(768, 0)
  let scratch_modes : Array[Int32] = Array::make(16, 0)
  let mut luma_cbp = 0
  match
    h264_enc_luma_i8_pass(
      self.src_y,
      self.rec_y,
      self.ystride,
      mb_x,
      mb_y,
      self.pps,
      self.p.qp_ext(qp),
      luma8_store,
      scratch_modes,
      mb,
      h264_enc_i8_avail(mb_x, mb_y, self.mb_width),
      fixed_modes=raw_modes,
      bit_depth=self.p.bit_depth,
    ) {
    Ok((_, cbp)) => luma_cbp = cbp
    Err(e) => abort("h264 enc b: I8 replay failed: \{e}")
  }
  let (chroma_dc_store, chroma_ac_store, chroma_c_cbp) = self.code_b_mb_chroma_intra(
    mb_x, mb_y, chroma_sig, mb,
  )
  {
    luma_cbp,
    chroma_c_cbp,
    luma_store,
    luma_dc_store: Array::make(16, 0),
    chroma_dc_store,
    chroma_ac_store,
    dct8: true,
    luma8_store,
    planes_444: Array::make(768, 0),
  }
}

///|
/// The encoder-numbered kind of a B plan. The partition list masks in
/// `h264_b_partitions` are the kind VALUE (`mask: kind`, bit 0 = list 0):
/// kind 1 carries list 0 only (B_L0_16x16), kind 2 list 1 only
/// (B_L1_16x16) and kind 3 both (B_Bi_16x16).
fn h264_b_plan_kind(plan : H264BPlan) -> Int32 {
  match plan {
    BDirect16 => 0
    BL0x16(_, _, _) => 1
    BL1x16(_, _) => 2
    BBi16(_, _, _, _, _) => 3
    BParts(kind, _, _, _) => kind
    BI16(_, _, _) => 23
    BI4(_, _) => 23
    BI8(_, _) => 23
    BSkip => 0
  }
}

///|
/// Reset the mirror's current-macroblock motion slot to the state
/// `h264_decode_b_mb`'s macroblock entry sees on the per-picture fresh
/// infos: zero MVs and mvds, `LIST_NOT_USED` (-1) references on both
/// lists (the decoder's own entry reset), no direct flags. The
/// sub-partition write paths replay the decoder's refs-then-mvds order on
/// top of exactly this state, so every mvd prediction sees the same
/// neighbours the decoder reads — including the not-yet-written cells of
/// later partitions, whose stale (zero MV, -1 ref) values participate in
/// the median through `mv_fetch`'s same-macroblock path.
fn h264_b_slot_reset(mirror : H264DecCtx, mb_idx : Int32) -> Unit {
  let info = mirror.infos[mb_idx]
  for i = 0; i < 32; i = i + 1 {
    info.mv[i] = 0
    info.mv1[i] = 0
    info.mvd[i] = 0
    info.mvd1[i] = 0
  }
  for i = 0; i < 16; i = i + 1 {
    info.ref_idx[i] = -1
    info.ref_idx1[i] = -1
    info.direct[i] = false
  }
}

///|
/// Write the B slice's `num_ref_idx_active_override_flag`: unlike the P
/// writer (`put_active_refs`), a B-slice override carries BOTH lists'
/// active counts (`h264_slice`'s `is_b` second `read_ue`) — list 1 keeps
/// its single future reference either way, so only list 0's actual count
/// against the PPS capacity drives the flag.
fn H264PEncoder::put_active_refs_b(
  self : H264PEncoder,
  r : H264Rbsp,
  active : Int32,
) -> Unit {
  let override_count = active != self.pps.ref_count_l0
  r.put_bit(if override_count { 1 } else { 0 })
  if override_count {
    r.put_ue(active - 1)
    r.put_ue(0) // num_ref_idx_l1_active_minus1: one future reference
  }
}

///|
/// The decoder's sub-partition mvd pass (`h264_decode_b_mb`'s per-list
/// loop), replayed on `mirror` whose current-macroblock slot already
/// holds the plan's reference state: per B_8x8 group the reference
/// preamble (direct groups restore their hidden top-left cell from the
/// sibling the way the decoder does, inter groups write their 2x2
/// reference), then per partition the prediction — `pred_16x8` /
/// `pred_8x16` for the two-partition kinds 4..21 (the decoder skips
/// `pred_motion` for exactly those kinds), `pred_motion` per part for
/// B_8x8 — handed to `visit` with the walk index of the (partition,

///|
/// list) pair. The walk index enumerates list 0's masked partitions
/// first, then list 1's, matching `H264BPlan::BParts`' mvs order.
fn h264_b_mvd_walk(
  mirror : H264DecCtx,
  mb_idx : Int32,
  mb_x : Int32,
  mb_y : Int32,
  kind : Int32,
  parts : Array[H264BPart],
  direct : Array[Bool],
  /// Per-entry list 0 reference index, walk-ordered like the MV array
  /// (list 1 entries carry 0).
  refs : Array[Int32],
  /// Kind 22 only: each group's list 0 reference (the per-group preamble's
  /// write-back), ignored otherwise.
  group_refs : Array[Int32],
  visit : (H264BPart, Int32, Int32, Int32, Int32) -> Unit,
) -> Unit {
  let info = mirror.infos[mb_idx]
  let mut mi = 0
  for list in 0..<2 {
    mirror.active_list = list
    for group in 0..<(if kind == 22 { 4 } else { 1 }) {
      let gx = (group & 1) * 2
      let gy = (group >> 1) * 2
      if kind == 22 {
        let cache = if list == 0 { info.ref_idx } else { info.ref_idx1 }
        if direct[group] {
          cache[gy * 4 + gx] = cache[gy * 4 + gx + 1]
        } else {
          // The group's reference in THIS list, mirroring the decoder's
          // `refs[list][group]`: a group with no partition in the list
          // carries -1 (not "reference 0") — `h264_b_compensate` would
          // otherwise bidirectionally predict blocks the decoder codes
          // from the other list only.
          let in_list = parts.any(p => {
            p.group == group && (p.mask & (1 << list)) != 0
          })
          let group_ref = if !in_list {
            -1
          } else if list == 0 {
            group_refs[group]
          } else {
            0
          }
          h264_write_back_ref(mirror, mb_idx, gx, gy, 2, 2, group_ref)
        }
      }
      for part in parts {
        if kind == 22 && part.group != group {
          continue
        }
        if (part.mask & (1 << list)) == 0 {
          continue
        }
        let refi = if list == 0 { refs[mi] } else { 0 }
        let (pmvx, pmvy) = if kind < 22 {
          if (kind & 1) == 0 {
            h264_pred_16x8_motion(mirror, mb_idx, mb_x, mb_y, part.group, refi)
          } else {
            h264_pred_8x16_motion(mirror, mb_idx, mb_x, mb_y, part.group, refi)
          }
        } else {
          h264_pred_motion(
            mirror,
            mb_idx,
            mb_x,
            mb_y,
            part.x,
            part.y,
            part.w,
            refi,
          )
        }
        visit(part, mi, pmvx, pmvy, refi)
        mi = mi + 1
      }
    }
  }
  mirror.active_list = 0
}

///|
/// Commit a sub-partitioned B plan (kinds 4..22) into the mirror in the
/// decoder's `h264_decode_b_mb` order: a fresh slot, the direct groups'
/// spatial motion (`h264_b_direct` on the plan's own direct flags), the
/// B_8x8 right-hand groups' hidden top-left references, the per-list
/// reference write-backs of the two-partition kinds, then the per-list
/// mvds against the decoder's own predictors. Every mvd is clipped into
/// the syntax's reachable square and the plan's MV entry adjusted with
/// the clip, so the mirror, the emitted bitstream and the reconstruction
/// stay one consistent decision.
fn h264_b_commit_parts(
  mirror : H264DecCtx,
  mb_idx : Int32,
  mb_x : Int32,
  mb_y : Int32,
  plan : H264BPlan,
  skip : Bool,
) -> Unit {
  let (kind, subs, mvs, refs) = match plan {
    BParts(k, s, m, rf) => (k, s, m, rf)
    _ => abort("h264 enc b: commit_parts on a 16x16 plan")
  }
  let info = mirror.infos[mb_idx]
  h264_b_slot_reset(mirror, mb_idx)
  let (groups, parts, direct, mb_bits) = h264_b_partitions(kind, subs)
  info.mb_type_bits = mb_bits | (if skip { h264_mb_type_skip } else { 0 })
  if direct.any(fn(value) { value }) {
    match h264_b_direct(mirror, mb_idx, direct) {
      Ok(_) => ()
      Err(e) => abort("h264 enc b: parts direct failed: \{e}")
    }
  }
  if kind == 22 {
    // The decoder hides the right-hand groups' top-left reference until
    // that group's motion pass; predictions that would read it fall back
    // to the above-left cell instead.
    for block in [2, 10] {
      info.ref_idx[block] = -2
      info.ref_idx1[block] = -2
    }
  }
  // Kind 22's per-group list 0 reference: the first walk-ordered list 0
  // entry of each group (a group's partitions share one reference).
  let group_refs : Array[Int32] = [0, 0, 0, 0]
  if kind == 22 {
    let mut mi = 0
    for part in parts {
      if (part.mask & 1) != 0 {
        group_refs[part.group] = refs[mi]
      }
      if (part.mask & 3) != 0 {
        mi = mi + 1
      }
    }
  }
  if kind < 22 {
    // References first, list by list, partition by partition (the
    // decoder's ref loop for the two-partition kinds; B_8x8's references
    // are written by the per-group preamble of the mvd pass below, which
    // is where the decoder's own kind-22 cache mutations happen). The
    // walk-ordered refs array indexes list 0's entries from zero; list 1
    // carries the single future reference (index 0 by syntax).
    let mut mi = 0
    for list in 0..<2 {
      mirror.active_list = list
      for part in groups {
        if (part.mask & (1 << list)) == 0 {
          continue
        }
        h264_write_back_ref(
          mirror,
          mb_idx,
          part.x,
          part.y,
          part.w,
          part.h,
          if list == 0 {
            refs[mi]
          } else {
            0
          },
        )
        if list == 0 {
          mi = mi + 1
        }
      }
    }
  }
  h264_b_mvd_walk(
    mirror,
    mb_idx,
    mb_x,
    mb_y,
    kind,
    parts,
    direct,
    refs,
    group_refs,
    (part, mi, pmvx, pmvy, refi) => {
      let (mvx, mvy) = mvs[mi]
      let dx = (mvx - pmvx).max(-70).min(70)
      let dy = (mvy - pmvy).max(-70).min(70)
      if dx != mvx - pmvx || dy != mvy - pmvy {
        mvs[mi] = (pmvx + dx, pmvy + dy)
      }
      h264_write_back_part(
        mirror,
        mb_idx,
        part.x,
        part.y,
        part.w,
        part.h,
        pmvx + dx,
        pmvy + dy,
        refi,
        dx.abs(),
        dy.abs(),
      )
    },
  )
}

///|
/// Commit the winning plan's motion to the mirror in the decoder's
/// `h264_decode_b_mb` order: the reference write-backs first (per list,
/// per partition), then the per-list mvd write-backs with the prediction
/// computed from the committed state. Direct plans wrote their state via
/// `h264_b_direct` already; the mb_type bits come from the decoder's own
/// `h264_b_partitions` so every neighbour context sees identical values.
fn h264_b_commit_mb(
  mirror : H264DecCtx,
  mb_idx : Int32,
  mb_x : Int32,
  mb_y : Int32,
  plan : H264BPlan,
  skip : Bool,
) -> Unit {
  let info = mirror.infos[mb_idx]
  match plan {
    BI16(_, _, _) => {
      // The decoder's intra branch leaves the motion cells untouched (the
      // per-picture fresh values) and marks the macroblock intra; the
      // residual tail's own state (cbp_all/chroma_mode) is written by the
      // syntax writer.
      h264_b_slot_reset(mirror, mb_idx)
      info.mb_type_bits = h264_mb_type_intra16x16
      info.intra4x4 = false
      return
    }
    BI4(_, _) => {
      h264_b_slot_reset(mirror, mb_idx)
      info.mb_type_bits = h264_mb_type_intra4x4
      info.intra4x4 = true
      return
    }
    BI8(_, _) => {
      h264_b_slot_reset(mirror, mb_idx)
      info.mb_type_bits = h264_mb_type_intra4x4
      info.intra4x4 = true
      info.transform_8x8 = true
      return
    }
    _ => ()
  }
  let kind = h264_b_plan_kind(plan)
  if kind >= 4 {
    h264_b_commit_parts(mirror, mb_idx, mb_x, mb_y, plan, skip)
    return
  }
  let (groups, _parts, _direct, mb_bits) = h264_b_partitions(kind, [])
  info.mb_type_bits = mb_bits | (if skip { h264_mb_type_skip } else { 0 })
  if plan is BDirect16 || plan is BSkip {
    // The direct trial already wrote the per-block motion; skip adds the
    // decoder's skip bookkeeping.
    if skip {
      info.cbp_all = 0
      mirror.last_qscale_diff = 0
      info.qp = mirror.qscale
    }
    return
  }
  // The plan's list 0 reference (list 1 keeps its single future reference,
  // index 0 by syntax).
  let ref0 = match plan {
    BBi16(_, _, r, _, _) => r
    BL0x16(_, _, r) => r
    _ => 0
  }
  for list in 0..<2 {
    mirror.active_list = list
    let refi = if list == 0 { ref0 } else { 0 }
    for part in groups {
      if (part.mask & (1 << list)) == 0 {
        continue
      }
      h264_write_back_ref(mirror, mb_idx, part.x, part.y, part.w, part.h, refi)
    }
  }
  for list in 0..<2 {
    mirror.active_list = list
    let refi = if list == 0 { ref0 } else { 0 }
    for part in groups {
      if (part.mask & (1 << list)) == 0 {
        continue
      }
      let (pmvx, pmvy) = h264_pred_motion(
        mirror,
        mb_idx,
        mb_x,
        mb_y,
        part.x,
        part.y,
        part.w,
        refi,
      )
      let (mvx, mvy) = match plan {
        BBi16(a, b, _, c, d) => if list == 0 { (a, b) } else { (c, d) }
        BL0x16(a, b, _) => (a, b)
        BL1x16(a, b) => (a, b)
        _ => (0, 0)
      }
      let dx = (mvx - pmvx).abs().min(70)
      let dy = (mvy - pmvy).abs().min(70)
      h264_write_back_part(
        mirror,
        mb_idx,
        part.x,
        part.y,
        part.w,
        part.h,
        mvx,
        mvy,
        refi,
        dx,
        dy,
      )
    }
  }
  mirror.active_list = 0
}

///|
/// Write one coded B macroblock's CAVLC syntax: the mb_type codeword, the
/// per-list partition mvds against the mirror's prediction, then the inter
/// residual tail shared with the P writer (cbp codeword, `mb_qp_delta`,
/// cbp-gated 4x4 luma and the chroma residual). The dry-run mode prices a
/// candidate into a throwaway buffer.
fn H264PEncoder::write_b_mb_syntax(
  self : H264PEncoder,
  mirror : H264DecCtx,
  mb_x : Int32,
  mb_y : Int32,
  plan : H264BPlan,
  coded : H264PMbCode,
  r : H264Rbsp,
) -> Unit {
  let mb_idx = mb_y * self.mb_width + mb_x
  let kind = h264_b_plan_kind(plan)
  match plan {
    BI16(_, _, _) => {
      self.write_b_mb_i16_syntax(mirror, mb_x, mb_y, plan, coded, r)
      return
    }
    BI4(_, _) => {
      self.write_b_mb_i4_syntax(mirror, mb_x, mb_y, plan, coded, r)
      return
    }
    BI8(_, _) => {
      self.write_b_mb_i8_syntax(mirror, mb_x, mb_y, plan, coded, r)
      return
    }
    _ => ()
  }
  if kind >= 4 {
    self.write_b_mb_parts_syntax(mirror, mb_x, mb_y, plan, coded, r)
    return
  }
  let (groups, _parts, _direct, _mb_bits) = h264_b_partitions(kind, [])
  r.put_ue(kind)
  // The plan's list 0 reference (list 1 keeps its single future reference,
  // index 0 by syntax, so list 1 never codes a ref_idx).
  let ref0 = match plan {
    BBi16(_, _, rf, _, _) => rf
    BL0x16(_, _, rf) => rf
    _ => 0
  }
  // Reference indices first, list 0's partitions then list 1's (the
  // decoder's ref loop; list 1's active count is one, so nothing there).
  if mirror.ref_count0 > 1 {
    mirror.active_list = 0
    for part in groups {
      if (part.mask & 1) == 0 {
        continue
      }
      h264_enc_put_ref_idx(r, ref0, mirror.ref_count0)
    }
  }
  // Motion vector differences, list 0's partitions then list 1's, each
  // against the mirror's prediction (the committed reference state).
  for list in 0..<2 {
    mirror.active_list = list
    let refi = if list == 0 { ref0 } else { 0 }
    for part in groups {
      if (part.mask & (1 << list)) == 0 {
        continue
      }
      let (pmvx, pmvy) = h264_pred_motion(
        mirror,
        mb_idx,
        mb_x,
        mb_y,
        part.x,
        part.y,
        part.w,
        refi,
      )
      let (mvx, mvy) = match plan {
        BBi16(a, b, _, c, d) => if list == 0 { (a, b) } else { (c, d) }
        BL0x16(a, b, _) => (a, b)
        BL1x16(a, b) => (a, b)
        _ => (0, 0)
      }
      r.put_se(mvx - pmvx)
      r.put_se(mvy - pmvy)
    }
  }
  mirror.active_list = 0
  // Inter residual tail, with the B partition-specific transform gate.
  // Mirror the decoder's `dct8x8_allowed` (`h264_b_mb.mbt`): a direct
  // macroblock only codes transform_size_8x8_flag under
  // direct_8x8_inference (the B SPS sets it, but keep the read condition
  // derived, not assumed).
  self.write_b_residual_tail_cavlc(
    mirror,
    mb_idx,
    mb_x,
    mb_y,
    coded,
    r,
    mirror.direct_8x8 || kind != 0,
  )
}

///|
/// The CAVLC inter residual tail shared by every B macroblock kind: the
/// cbp codeword, `mb_qp_delta`, cbp-gated 4x4 luma and the chroma
/// residual (4x4 or eligible three-plane 8x8 for 4:4:4).
fn H264PEncoder::write_b_residual_tail_cavlc(
  self : H264PEncoder,
  mirror : H264DecCtx,
  mb_idx : Int32,
  mb_x : Int32,
  mb_y : Int32,
  coded : H264PMbCode,
  r : H264Rbsp,
  dct8_allowed : Bool,
) -> Unit {
  let nblk = 4 * self.pps.chroma_format
  let cbp = coded.luma_cbp | (coded.chroma_c_cbp << 4)
  r.put_ue(
    if self.pps.chroma_format == 3 {
      h264_enc_inter_cbp_golomb_gray(cbp)
    } else {
      h264_enc_inter_cbp_golomb(cbp)
    },
  )
  if self.dct8x8 && dct8_allowed && (cbp & 15) != 0 {
    // Emit the selected transform only when the partition allows it.
    r.put_bit(if coded.dct8 { 1 } else { 0 })
  }
  // `§423`: the decoder records the luma-8x8 transform on the MB (absent
  // flag or zero luma CBP reads as 0); the deblock skips odd internal
  // edges of an 8x8 macroblock.
  mirror.infos[mb_idx].transform_8x8 = self.dct8x8 &&
    dct8_allowed &&
    (cbp & 15) != 0 &&
    coded.dct8
  if cbp != 0 {
    r.put_se(self.mb_dqp) // mb_qp_delta
    self.prev_qp = self.mb_qp
    if self.mb_dqp != 0 {
      self.stats.dqp_mbs += 1
    }
  }
  if coded.dct8 {
    // §422e: 4:2:0/4:2:2 code one luma plane as four interleaved
    // sub-lists and continue into the chroma tail; 4:4:4 codes its three
    // luma-shaped planes and has no chroma tail after them.
    if self.pps.chroma_format == 3 {
      for p in 0..<3 {
        self.write_luma8_cavlc(r, mb_idx, mb_x, mb_y, coded, plane=p)
      }
      return
    }
    self.write_luma8_cavlc(r, mb_idx, mb_x, mb_y, coded, plane=0)
  } else {
    for p in 0..<(if self.pps.chroma_format == 3 { 3 } else { 1 }) {
      for i8 = 0; i8 < 4; i8 = i8 + 1 {
        if (coded.luma_cbp & (1 << i8)) != 0 {
          for i4 = 0; i4 < 4; i4 = i4 + 1 {
            let i = i8 * 4 + i4
            let gx = h264_luma_block_x[i]
            let gy = h264_luma_block_y[i]
            let store = if self.pps.chroma_format == 3 {
              coded.planes_444
            } else {
              coded.luma_store
            }
            let view = scan_view_at(
              store,
              16 * p + i,
              h264_zigzag_scan_t,
              0,
              16,
            )
            let nc = self.nc_luma(mb_idx, mb_x, mb_y, gx, gy, base=16 * p)
            ignore(h264_enc_write_residual(r, view, 16, nc))
          }
        }
      }
    }
  }
  if coded.chroma_c_cbp != 0 {
    for c = 0; c < 2; c = c + 1 {
      if nblk == 8 {
        let dc8 : Array[Int32] = Array::make(8, 0)
        for k = 0; k < 8; k = k + 1 {
          dc8[k] = coded.chroma_dc_store[c][k]
        }
        ignore(h264_enc_write_residual(r, dc8, 8, 0))
      } else {
        let dc4 : Array[Int32] = [
          coded.chroma_dc_store[c][0],
          coded.chroma_dc_store[c][1],
          coded.chroma_dc_store[c][2],
          coded.chroma_dc_store[c][3],
        ]
        ignore(h264_enc_write_residual(r, dc4, 4, 0))
      }
    }
  }
  if coded.chroma_c_cbp == 2 {
    for c = 0; c < 2; c = c + 1 {
      for i = 0; i < nblk; i = i + 1 {
        let view = scan_view_at(
          coded.chroma_ac_store[c],
          i,
          h264_zigzag_scan_t,
          1,
          15,
        )
        let nc = self.nc_chroma(mb_idx, mb_x, mb_y, c, i)
        ignore(h264_enc_write_residual(r, view, 15, nc))
      }
    }
  }
}

///|
/// Write one Intra_NxN (4x4) B macroblock's CAVLC syntax
/// (`intra4x4_in_b`): the mb_type codeword 23 (the I-slice intra table's
/// I_NxN shifted by 23 — the decoder's `kind - 23` feeds the shared intra
/// path), the sixteen differentially-coded prediction modes, the chroma
/// prediction mode, the INTRA cbp codeword, the cbp-gated `mb_qp_delta`,
/// the sixteen cbp-gated 4x4 luma residuals and the chroma residual. The
/// I_NxN branch codes `transform_size_8x8_flag = 0` whenever the PPS
/// enables 8x8DCT (`h264_decode.mbt` reads that bit unconditionally then).
fn H264PEncoder::write_b_mb_i4_syntax(
  self : H264PEncoder,
  mirror : H264DecCtx,
  mb_x : Int32,
  mb_y : Int32,
  plan : H264BPlan,
  coded : H264PMbCode,
  r : H264Rbsp,
) -> Unit {
  let mb_idx = mb_y * self.mb_width + mb_x
  let nblk = 4 * self.pps.chroma_format
  let (raw_modes, chroma_mode) = match plan {
    BI4(m, c) => (m, c)
    _ => abort("h264 enc b: i4 syntax on a non-I4 plan")
  }
  let info = mirror.infos[mb_idx]
  info.mb_type_bits = h264_mb_type_intra4x4
  info.intra4x4 = true
  info.transform_8x8 = false
  info.chroma_mode = chroma_mode
  info.cbp_all = coded.luma_cbp | (coded.chroma_c_cbp << 4)
  r.put_ue(23)
  // transform_size_8x8_flag: the I4x4 form signals 0, the I8x8 writer
  // (:1641) signals 1. Mirrors h264_encode_p.mbt's I4x4-in-P branch.
  if self.dct8x8 {
    r.put_bit(0)
  }
  for i = 0; i < 16; i = i + 1 {
    let gx = h264_luma_block_x[i]
    let gy = h264_luma_block_y[i]
    let g = gy * 4 + gx
    let predicted = self.pred_nxn_mode(mb_idx, mb_x, mb_y, gx, gy, raw_modes)
    let mode = raw_modes[g]
    if mode == predicted {
      r.put_bit(1)
    } else {
      r.put_bit(0)
      r.put(if mode > predicted { mode - 1 } else { mode }, 3)
    }
  }
  if self.pps.chroma_format != 3 {
    r.put_ue(chroma_mode)
  }
  let cbp = coded.luma_cbp | (coded.chroma_c_cbp << 4)
  r.put_ue(
    if self.pps.chroma_format == 3 {
      h264_enc_cbp_golomb_gray(cbp)
    } else {
      h264_enc_cbp_golomb(cbp)
    },
  )
  if cbp != 0 {
    r.put_se(self.mb_dqp)
    self.prev_qp = self.mb_qp
    if self.mb_dqp != 0 {
      self.stats.dqp_mbs += 1
    }
  }
  for p in 0..<(if self.pps.chroma_format == 3 { 3 } else { 1 }) {
    for i8 = 0; i8 < 4; i8 = i8 + 1 {
      if (coded.luma_cbp & (1 << i8)) != 0 {
        for i4 = 0; i4 < 4; i4 = i4 + 1 {
          let i = i8 * 4 + i4
          let gx = h264_luma_block_x[i]
          let gy = h264_luma_block_y[i]
          let store = if self.pps.chroma_format == 3 {
            coded.planes_444
          } else {
            coded.luma_store
          }
          let view = scan_view_at(store, 16 * p + i, h264_zigzag_scan_t, 0, 16)
          let nc = self.nc_luma(mb_idx, mb_x, mb_y, gx, gy, base=16 * p)
          ignore(h264_enc_write_residual(r, view, 16, nc))
        }
      }
    }
  }
  if coded.chroma_c_cbp != 0 {
    for c = 0; c < 2; c = c + 1 {
      if nblk == 8 {
        let dc8 : Array[Int32] = Array::make(8, 0)
        for k = 0; k < 8; k = k + 1 {
          dc8[k] = coded.chroma_dc_store[c][k]
        }
        ignore(h264_enc_write_residual(r, dc8, 8, 0))
      } else {
        let dc4 : Array[Int32] = [
          coded.chroma_dc_store[c][0],
          coded.chroma_dc_store[c][1],
          coded.chroma_dc_store[c][2],
          coded.chroma_dc_store[c][3],
        ]
        ignore(h264_enc_write_residual(r, dc4, 4, 0))
      }
    }
  }
  if coded.chroma_c_cbp == 2 {
    for c = 0; c < 2; c = c + 1 {
      for i = 0; i < nblk; i = i + 1 {
        let view = scan_view_at(
          coded.chroma_ac_store[c],
          i,
          h264_zigzag_scan_t,
          1,
          15,
        )
        let nc = self.nc_chroma(mb_idx, mb_x, mb_y, c, i)
        ignore(h264_enc_write_residual(r, view, 15, nc))
      }
    }
  }
}

///|
/// Write one Intra 8x8 B macroblock's CAVLC syntax (the `dct8x8` opt-in):
/// the mb_type codeword 23 (I_NxN), `transform_size_8x8_flag = 1` (the
/// decoder reads the flag unconditionally on the I_NxN branch once the
/// PPS enables the mode), the four differentially-coded `pred8x8l` modes
/// on the 2x2-replicated grid, the chroma prediction mode, the INTRA cbp
/// codeword, the cbp-gated `mb_qp_delta`, the cbp-gated 8x8 luma
/// residuals (four interleaved 16-coefficient sub-lists per quadrant) and
/// the chroma residual.
fn H264PEncoder::write_b_mb_i8_syntax(
  self : H264PEncoder,
  mirror : H264DecCtx,
  mb_x : Int32,
  mb_y : Int32,
  plan : H264BPlan,
  coded : H264PMbCode,
  r : H264Rbsp,
) -> Unit {
  let mb_idx = mb_y * self.mb_width + mb_x
  let nblk = 4 * self.pps.chroma_format
  let (raw_modes, chroma_mode) = match plan {
    BI8(m, c) => (m, c)
    _ => abort("h264 enc b: i8 syntax on a non-I8 plan")
  }
  let info = mirror.infos[mb_idx]
  info.mb_type_bits = h264_mb_type_intra4x4
  info.intra4x4 = true
  info.transform_8x8 = true
  info.chroma_mode = chroma_mode
  info.cbp_all = coded.luma_cbp | (coded.chroma_c_cbp << 4)
  r.put_ue(23)
  r.put_bit(1) // transform_size_8x8_flag
  let cur : Array[Int32] = Array::make(16, 0)
  for k = 0; k < 4; k = k + 1 {
    for dy in 0..<2 {
      for dx in 0..<2 {
        cur[(k / 2 * 2 + dy) * 4 + k % 2 * 2 + dx] = raw_modes[k]
      }
    }
  }
  for k = 0; k < 4; k = k + 1 {
    let predicted = self.pred_nxn_mode(
      mb_idx,
      mb_x,
      mb_y,
      k % 2 * 2,
      k / 2 * 2,
      cur,
    )
    let mode = raw_modes[k]
    if mode == predicted {
      r.put_bit(1)
    } else {
      r.put_bit(0)
      r.put(if mode > predicted { mode - 1 } else { mode }, 3)
    }
  }
  if self.pps.chroma_format != 3 {
    r.put_ue(chroma_mode)
  }
  let cbp = coded.luma_cbp | (coded.chroma_c_cbp << 4)
  r.put_ue(
    if self.pps.chroma_format == 3 {
      h264_enc_cbp_golomb_gray(cbp)
    } else {
      h264_enc_cbp_golomb(cbp)
    },
  )
  if cbp != 0 {
    r.put_se(self.mb_dqp)
    self.prev_qp = self.mb_qp
    if self.mb_dqp != 0 {
      self.stats.dqp_mbs += 1
    }
  }
  for p in 0..<(if self.pps.chroma_format == 3 { 3 } else { 1 }) {
    self.write_luma8_cavlc(r, mb_idx, mb_x, mb_y, coded, plane=p)
  }
  if coded.chroma_c_cbp != 0 {
    for c = 0; c < 2; c = c + 1 {
      if nblk == 8 {
        let dc8 : Array[Int32] = Array::make(8, 0)
        for k = 0; k < 8; k = k + 1 {
          dc8[k] = coded.chroma_dc_store[c][k]
        }
        ignore(h264_enc_write_residual(r, dc8, 8, 0))
      } else {
        let dc4 : Array[Int32] = [
          coded.chroma_dc_store[c][0],
          coded.chroma_dc_store[c][1],
          coded.chroma_dc_store[c][2],
          coded.chroma_dc_store[c][3],
        ]
        ignore(h264_enc_write_residual(r, dc4, 4, 0))
      }
    }
  }
  if coded.chroma_c_cbp == 2 {
    for c = 0; c < 2; c = c + 1 {
      for i = 0; i < nblk; i = i + 1 {
        let view = scan_view_at(
          coded.chroma_ac_store[c],
          i,
          h264_zigzag_scan_t,
          1,
          15,
        )
        let nc = self.nc_chroma(mb_idx, mb_x, mb_y, c, i)
        ignore(h264_enc_write_residual(r, view, 15, nc))
      }
    }
  }
}

///|
/// Write one sub-partitioned B macroblock's CAVLC syntax (kinds 4..22):
/// the mb_type codeword, B_8x8's four sub-macroblock types, then the
/// per-list partition mvds emitted while REPLAYING the decoder's read
/// order on a fresh mirror slot — direct groups' spatial motion, the
/// reference write-backs, per-group reference preambles for B_8x8, and
/// each mvd against the decoder's own predictor (`pred_16x8` /
/// `pred_8x16` for the two-partition kinds, `pred_motion` per part for
/// B_8x8) with the write-back the decoder performs after reading it. The
/// replay makes every prediction see exactly the neighbours the decoder
/// sees, including the not-yet-written cells of later partitions.
fn H264PEncoder::write_b_mb_parts_syntax(
  self : H264PEncoder,
  mirror : H264DecCtx,
  mb_x : Int32,
  mb_y : Int32,
  plan : H264BPlan,
  coded : H264PMbCode,
  r : H264Rbsp,
) -> Unit {
  let mb_idx = mb_y * self.mb_width + mb_x
  let (kind, subs, mvs, refs) = match plan {
    BParts(k, s, m, rf) => (k, s, m, rf)
    _ => abort("h264 enc b: parts syntax on a 16x16 plan")
  }
  let info = mirror.infos[mb_idx]
  h264_b_slot_reset(mirror, mb_idx)
  let (groups, parts, direct, mb_bits) = h264_b_partitions(kind, subs)
  info.mb_type_bits = mb_bits
  if direct.any(fn(value) { value }) {
    match h264_b_direct(mirror, mb_idx, direct) {
      Ok(_) => ()
      Err(e) => abort("h264 enc b: parts syntax direct failed: \{e}")
    }
  }
  if kind == 22 {
    for block in [2, 10] {
      info.ref_idx[block] = -2
      info.ref_idx1[block] = -2
    }
  }
  // Kind 22's per-group list 0 reference (the first walk-ordered list 0
  // entry of each group).
  let group_refs : Array[Int32] = [0, 0, 0, 0]
  if kind == 22 {
    let mut mi = 0
    for part in parts {
      if (part.mask & 1) != 0 {
        group_refs[part.group] = refs[mi]
      }
      if (part.mask & 3) != 0 {
        mi = mi + 1
      }
    }
  }
  r.put_ue(kind)
  if kind == 22 {
    for s in subs {
      r.put_ue(s)
    }
  }
  // References, list 0's partitions then list 1's (the decoder's ref
  // loop). List 1 keeps its single future reference, so only list 0 ever
  // codes a ref_idx; the walk-ordered refs array indexes list 0's entries
  // from zero, groups order for kind 22 via the group map.
  if kind < 22 {
    let mut mi = 0
    for list in 0..<2 {
      mirror.active_list = list
      for part in groups {
        if (part.mask & (1 << list)) == 0 {
          continue
        }
        let refi = if list == 0 { refs[mi] } else { 0 }
        if list == 0 && mirror.ref_count0 > 1 {
          h264_enc_put_ref_idx(r, refi, mirror.ref_count0)
        }
        h264_write_back_ref(
          mirror,
          mb_idx,
          part.x,
          part.y,
          part.w,
          part.h,
          refi,
        )
        if list == 0 {
          mi = mi + 1
        }
      }
    }
  } else if mirror.ref_count0 > 1 {
    mirror.active_list = 0
    for part in groups {
      if (part.mask & 1) == 0 {
        continue
      }
      h264_enc_put_ref_idx(r, group_refs[part.group], mirror.ref_count0)
    }
  }
  h264_b_mvd_walk(
    mirror,
    mb_idx,
    mb_x,
    mb_y,
    kind,
    parts,
    direct,
    refs,
    group_refs,
    (part, mi, pmvx, pmvy, refi) => {
      let (mvx, mvy) = mvs[mi]
      r.put_se(mvx - pmvx)
      r.put_se(mvy - pmvy)
      h264_write_back_part(
        mirror,
        mb_idx,
        part.x,
        part.y,
        part.w,
        part.h,
        mvx,
        mvy,
        refi,
        (mvx - pmvx).abs().min(70),
        (mvy - pmvy).abs().min(70),
      )
    },
  )
  // The residual tail runs against the committed mirror (the walk ends in
  // the decoder's post-macroblock state). The 8x8 transform is only
  // signalled for partitions of at least 8x8.
  self.write_b_residual_tail_cavlc(
    mirror,
    mb_idx,
    mb_x,
    mb_y,
    coded,
    r,
    parts.all(fn(part) { part.w >= 2 && part.h >= 2 }) &&
    (mirror.direct_8x8 || !direct.any(fn(value) { value })),
  )
}

///|
/// Write one Intra16x16 B macroblock's CAVLC syntax (`intra_in_b`): the
/// mb_type codeword 24..47 (the I-slice intra table 1..24 shifted by 23 —
/// the decoder's `kind - 23` feeds the shared intra path), the chroma
/// prediction mode, the unconditional `mb_qp_delta`, the Hadamard luma DC
/// block, the cbp-gated 4x4 luma AC blocks and the chroma residual. No cbp
/// codeword exists for I16x16 — the decoder derives the group from
/// mb_type.
fn H264PEncoder::write_b_mb_i16_syntax(
  self : H264PEncoder,
  mirror : H264DecCtx,
  mb_x : Int32,
  mb_y : Int32,
  plan : H264BPlan,
  coded : H264PMbCode,
  r : H264Rbsp,
) -> Unit {
  let mb_idx = mb_y * self.mb_width + mb_x
  let nblk = 4 * self.pps.chroma_format
  let (sig, chroma_mode) = match plan {
    BI16(s, _, c) => (s, c)
    _ => abort("h264 enc b: i16 syntax on a non-I16 plan")
  }
  let info = mirror.infos[mb_idx]
  info.mb_type_bits = h264_mb_type_intra16x16
  info.intra4x4 = false
  // I16 codes no transform-size flag. Clear any 8x8 candidate left in the
  // mirror, matching the decoder's per-MB reset before the shared filter.
  info.transform_8x8 = false
  info.chroma_mode = chroma_mode
  info.cbp_all = coded.luma_cbp | (coded.chroma_c_cbp << 4)
  let group = if coded.luma_cbp != 0 {
    3 + coded.chroma_c_cbp
  } else {
    coded.chroma_c_cbp
  }
  // Encoder pred16 numbering DC/H/V/Plane -> spec Table 7-11 V/H/DC/Plane.
  let spec_mode = match sig {
    0 => 2
    1 => 1
    2 => 0
    _ => 3
  }
  r.put_ue(23 + 1 + spec_mode + 4 * group)
  if self.pps.chroma_format != 3 {
    r.put_ue(chroma_mode)
  }
  r.put_se(self.mb_dqp)
  self.prev_qp = self.mb_qp
  if self.mb_dqp != 0 {
    self.stats.dqp_mbs += 1
  }
  for p in 0..<(if self.pps.chroma_format == 3 { 3 } else { 1 }) {
    let dc_scan : Array[Int32] = scan_view_at(
      coded.luma_dc_store,
      p,
      h264_zigzag_scan_t,
      0,
      16,
    )
    ignore(
      h264_enc_write_residual(
        r,
        dc_scan,
        16,
        self.nc_block0(mb_idx, mb_x, mb_y, base=16 * p),
      ),
    )
    if coded.luma_cbp != 0 {
      for i = 0; i < 16; i = i + 1 {
        let gx = h264_luma_block_x[i]
        let gy = h264_luma_block_y[i]
        let store = if self.pps.chroma_format == 3 {
          coded.planes_444
        } else {
          coded.luma_store
        }
        let view = scan_view_at(store, 16 * p + i, h264_zigzag_scan_t, 1, 15)
        let nc = self.nc_luma(mb_idx, mb_x, mb_y, gx, gy, base=16 * p)
        let n = h264_enc_write_residual(r, view, 15, nc)
        self.cur_nz[16 * p + gy * 4 + gx] = n
      }
    }
  }
  if coded.chroma_c_cbp != 0 {
    for c = 0; c < 2; c = c + 1 {
      if nblk == 8 {
        let dc8 : Array[Int32] = Array::make(8, 0)
        for k = 0; k < 8; k = k + 1 {
          dc8[k] = coded.chroma_dc_store[c][k]
        }
        ignore(h264_enc_write_residual(r, dc8, 8, 0))
      } else {
        let dc4 : Array[Int32] = [
          coded.chroma_dc_store[c][0],
          coded.chroma_dc_store[c][1],
          coded.chroma_dc_store[c][2],
          coded.chroma_dc_store[c][3],
        ]
        ignore(h264_enc_write_residual(r, dc4, 4, 0))
      }
    }
  }
  if coded.chroma_c_cbp == 2 {
    for c = 0; c < 2; c = c + 1 {
      for i = 0; i < nblk; i = i + 1 {
        let view = scan_view_at(
          coded.chroma_ac_store[c],
          i,
          h264_zigzag_scan_t,
          1,
          15,
        )
        let nc = self.nc_chroma(mb_idx, mb_x, mb_y, c, i)
        ignore(h264_enc_write_residual(r, view, 15, nc))
      }
    }
  }
}

///|
/// SSD of the source against the reconstruction over the macroblock luma.
fn H264PEncoder::b_mb_ssd(
  self : H264PEncoder,
  mb_x : Int32,
  mb_y : Int32,
) -> Int64 {
  if self.pps.chroma_format == 3 {
    return self.reconstruction_ssd(mb_x, mb_y)
  }
  let ybase = mb_y * 16 * self.ystride + mb_x * 16
  h264_enc_plane_ssd(self.src_y, self.rec_y, ybase, self.ystride, 16, 16)
}

///|
/// SAD of the source against the reconstruction over the macroblock luma
/// (the B_Skip predicate: a direct macroblock that already reconstructs
/// the source exactly has nothing to code).
fn H264PEncoder::b_mb_sad(
  self : H264PEncoder,
  mb_x : Int32,
  mb_y : Int32,
) -> Int64 {
  if self.pps.chroma_format == 3 {
    return self.reconstruction_ssd(mb_x, mb_y)
  }
  let ybase = mb_y * 16 * self.ystride + mb_x * 16
  let mut sad = 0
  for row = 0; row < 16; row = row + 1 {
    for col = 0; col < 16; col = col + 1 {
      let d = self.src_y[ybase + row * self.ystride + col] -
        self.rec_y[ybase + row * self.ystride + col]
      sad = sad + (if d < 0 { -d } else { d })
    }
  }
  sad.to_int64()
}

///|
/// SAD of a sub-rectangle of the macroblock luma (the per-group direct
/// cost of the B_8x8 candidate).
fn H264PEncoder::b_region_sad(
  self : H264PEncoder,
  mb_x : Int32,
  mb_y : Int32,
  ox : Int32,
  oy : Int32,
  w : Int32,
  h : Int32,
) -> Int32 {
  let ybase = mb_y * 16 * self.ystride + mb_x * 16
  let mut sad = 0
  for row = 0; row < h; row = row + 1 {
    for col = 0; col < w; col = col + 1 {
      let d = self.src_y[ybase + (oy + row) * self.ystride + ox + col] -
        self.rec_y[ybase + (oy + row) * self.ystride + ox + col]
      sad = sad + (if d < 0 { -d } else { d })
    }
  }
  sad
}

///|
/// SAD of a sub-rectangle against the bidirectional average of two fixed
/// MVs (the per-group Bi cost of the B_8x8 candidate; the decoder's
/// `(a + b + 1) >> 1` round).
fn H264PEncoder::b_bi_part_sad(
  self : H264PEncoder,
  mirror : H264DecCtx,
  mb_x : Int32,
  mb_y : Int32,
  ox : Int32,
  oy : Int32,
  w : Int32,
  h : Int32,
  ref0 : Int32,
  mv0x : Int32,
  mv0y : Int32,
  mv1x : Int32,
  mv1y : Int32,
) -> Int32 {
  let a = h264_b_prediction(
    mirror, 0, ref0, mb_x, mb_y, ox, oy, w, h, mv0x, mv0y,
  )
  let b = h264_b_prediction(mirror, 1, 0, mb_x, mb_y, ox, oy, w, h, mv1x, mv1y)
  let ybase = mb_y * 16 * self.ystride + mb_x * 16
  let mut sad = 0
  for row = 0; row < h; row = row + 1 {
    for col = 0; col < w; col = col + 1 {
      let i = row * 16 + col
      let p = (a[0][i] + b[0][i] + 1) >> 1
      let d = self.src_y[ybase + (oy + row) * self.ystride + ox + col] - p
      sad = sad + (if d < 0 { -d } else { d })
    }
  }
  sad
}

///|
/// Cb/Cr SAD of the true motion-compensated prediction from one B-list
/// reference at the (`ox`, `oy`, `w`, `h`) rectangle of macroblock
/// (`mb_x`, `mb_y`) under quarter-pel MV (`mvx`, `mvy`) — the B-side
/// reference-choice tiebreak of `§417`'s chroma-aware P selection: luma
/// alone cannot see a reference whose luma matches but colours drifted.
fn H264PEncoder::b_ref_chroma_sad(
  self : H264PEncoder,
  mirror : H264DecCtx,
  list : Int32,
  refi : Int32,
  mb_x : Int32,
  mb_y : Int32,
  ox : Int32,
  oy : Int32,
  w : Int32,
  h : Int32,
  mvx : Int32,
  mvy : Int32,
) -> Int32 {
  let pred = h264_b_prediction(
    mirror, list, refi, mb_x, mb_y, ox, oy, w, h, mvx, mvy,
  )
  let cw = w >> mirror.chroma_hshift
  let ch = h >> mirror.chroma_vshift
  let cbase_y = mb_y * (16 >> mirror.chroma_vshift) * self.cstride +
    mb_x * (16 >> mirror.chroma_hshift)
  let mut sad = 0
  for c in 0..<2 {
    let src = if c == 0 { self.src_u } else { self.src_v }
    for row in 0..<ch {
      for col in 0..<cw {
        let got = pred[c + 1][row *
          (if mirror.chroma_format == 3 { 16 } else { 8 }) +
          col]
        let want = src[cbase_y +
          ((oy >> mirror.chroma_vshift) + row) * self.cstride +
          (ox >> mirror.chroma_hshift) +
          col]
        let d = want - got
        sad = sad + (if d < 0 { -d } else { d })
      }
    }
  }
  sad
}

///|
/// Multi-reference list 0 search of one rectangle: per reference, search
/// its plane (`me_b_part`) seeded at the caller's hint (the historical
/// single-reference seed, so a single-reference list reproduces the
/// previous single-plane search bit for bit), add the motion-compensated
/// Cb/Cr SAD of the best MV, and keep the luma+chroma champion (the first
/// reference wins ties). Returns the reference index, quarter-pel MV and
/// the combined SAD.
fn H264PEncoder::me_b_l0_multi(
  self : H264PEncoder,
  mirror : H264DecCtx,
  mb_x : Int32,
  mb_y : Int32,
  ox : Int32,
  oy : Int32,
  w : Int32,
  h : Int32,
  seed_x : Int32,
  seed_y : Int32,
) -> (Int32, Int32, Int32, Int32) {
  mirror.active_list = 0
  let count = if mirror.ref_count0 < self.nrefs {
    mirror.ref_count0
  } else {
    self.nrefs
  }
  let mut best_ref = 0
  let mut best_x = 0
  let mut best_y = 0
  let mut best_sad = 0x7FFFFFFF
  for refi = 0; refi < count; refi = refi + 1 {
    let (mvx, mvy, sad) = self.me_b_part(
      self.refs_y[refi],
      mb_x,
      mb_y,
      ox,
      oy,
      w,
      h,
      seed_x,
      seed_y,
    )
    let total = sad +
      self.b_ref_chroma_sad(mirror, 0, refi, mb_x, mb_y, ox, oy, w, h, mvx, mvy)
    if total < best_sad {
      best_sad = total
      best_ref = refi
      best_x = mvx
      best_y = mvy
    }
  }
  mirror.active_list = 0
  (best_ref, best_x, best_y, best_sad)
}

///|
/// Price one non-skip B candidate through the live CABAC writer. Restore
/// arithmetic state, contexts, motion, residual neighbour state and counters
/// so neither the next candidate nor the final write observes the trial.
/// The CAVLC estimate remains the fallback when CABAC pricing is disabled.
/// The 16x16 kinds commit their motion into the mirror first (and roll it
/// back after); the sub-partitioned kinds' write path replays the decoder's
/// read order on a fresh slot by itself, so only the residual-mirror and
/// counter state needs the rollback.
fn H264PEncoder::price_b_bits(
  self : H264PEncoder,
  mirror : H264DecCtx,
  mb_x : Int32,
  mb_y : Int32,
  plan : H264BPlan,
  coded : H264PMbCode,
  fallback : Int64,
) -> Int64 {
  let (enc, states) = match (self.price_enc, self.price_states) {
    (Some(e), Some(s)) => (e, s)
    _ => return fallback
  }
  let mb_idx = mb_y * self.mb_width + mb_x
  let info = mirror.infos[mb_idx]
  let kind = h264_b_plan_kind(plan)
  let motion = h264_b_mb_snapshot(info)
  let snap_motion = kind < 4
  let nz = info.nz.copy()
  let cbp = info.cbp_all
  let mb_type = info.mb_type_bits
  let chroma_mode = info.chroma_mode
  let was_intra = mirror.cur_mb_is_intra
  let was_intra4x4 = info.intra4x4
  let was_tf8 = info.transform_8x8
  let modes = info.modes.copy()
  let qp = info.qp
  let qscale = mirror.qscale
  let qdiff = mirror.last_qscale_diff
  let active = mirror.active_list
  let dqp_mbs = self.stats.dqp_mbs
  let low = enc.low
  let range = enc.range
  let outstanding = enc.outstanding
  let nbits = enc.bits.length()
  let saved_states = states.copy()
  if snap_motion {
    h264_b_commit_mb(mirror, mb_idx, mb_x, mb_y, plan, false)
  }
  for i in 0..<48 {
    info.nz[i] = 0
  }
  enc.decision(
    states,
    h264_cabacw_b_skip_ctx(mirror, mb_y * self.mb_width + mb_x),
    0,
  )
  self.write_b_mb_syntax_cabac(mirror, enc, states, mb_x, mb_y, plan, coded)
  let bits = enc.bits.length() - nbits
  enc.low = low
  enc.range = range
  enc.outstanding = outstanding
  enc.bits.truncate(nbits)
  for i in 0..<states.length() {
    states[i] = saved_states[i]
  }
  if snap_motion {
    h264_b_mb_restore(info, motion)
  }
  for i in 0..<48 {
    info.nz[i] = nz[i]
  }
  info.cbp_all = cbp
  info.mb_type_bits = mb_type
  info.chroma_mode = chroma_mode
  mirror.cur_mb_is_intra = was_intra
  info.intra4x4 = was_intra4x4
  info.transform_8x8 = was_tf8
  for i in 0..<16 {
    info.modes[i] = modes[i]
  }
  info.qp = qp
  mirror.qscale = qscale
  mirror.last_qscale_diff = qdiff
  mirror.active_list = active
  self.stats.dqp_mbs = dqp_mbs
  bits.to_int64()
}

///|
/// Sub-partitioned candidate evaluation (kinds 4..22): commit the plan
/// through the decoder's own mutation order (the walk also clips every
/// mvd into the syntax's reachable square, adjusting the plan's MVs),
/// compensate with the decoder's own per-4x4 MC, code the residuals and
/// price the exact syntax (SSD plus the lambda-weighted bit count, the
/// live CABAC writer's bits when `cabac_rd` is on). Returns the cost and
/// the coded residuals of this candidate.
fn H264PEncoder::eval_b_parts(
  self : H264PEncoder,
  mirror : H264DecCtx,
  mb_x : Int32,
  mb_y : Int32,
  plan : H264BPlan,
  qp : Int32,
  lam : Int64,
) -> Result[(Int64, H264PMbCode), String] {
  let mb_idx = mb_y * self.mb_width + mb_x
  h264_b_commit_mb(mirror, mb_idx, mb_x, mb_y, plan, false)
  match h264_b_compensate(mirror, mb_idx) {
    Ok(_) => ()
    Err(e) => return Err("h264 enc b: parts MC failed: \{e}")
  }
  let coded = self.code_b_mb_residuals(
    mb_x,
    mb_y,
    qp,
    dct8_allowed=h264_b_transform8_allowed(plan, mirror.direct_8x8),
  )
  let ssd = self.b_mb_ssd(mb_x, mb_y)
  let cw = H264Rbsp::new()
  self.write_b_mb_syntax(mirror, mb_x, mb_y, plan, coded, cw)
  let bits = (cw.bw.buf.length() * 8 + cw.bw.nbits).to_int64()
  let cost = ssd * 1024L +
    lam * self.price_b_bits(mirror, mb_x, mb_y, plan, coded, bits)
  Ok((cost, coded))
}

///|
/// Select direct, L0, L1 or bidirectional prediction and commit the winner.
fn H264PEncoder::decide_b_mb(
  self : H264PEncoder,
  mirror : H264DecCtx,
  fut_y : Array[Int32],
  mb_x : Int32,
  mb_y : Int32,
  qp : Int32,
) -> Result[(H264BPlan, H264PMbCode?), String] {
  // The candidate pricing below dry-runs the syntax writers, and the
  // residual tails count `mb_qp_delta` macroblocks into `stats.dqp_mbs`
  // AND advance the running-QP state (`prev_qp` for CAVLC, the mirror's
  // `qscale`/`last_qscale_diff` for CABAC). Only the caller's REAL write
  // (after this decide returns) may do either, so restore all of them
  // before handing the plan back — otherwise the first cbp!=0 trial
  // (e.g. an L0 candidate on a B_Direct macroblock) shifts every later
  // `mb_qp_delta` and the decoder's dequantiser diverges.
  let dqp_before = self.stats.dqp_mbs
  let prev_qp_before = self.prev_qp
  let qscale_before = mirror.qscale
  let lqd_before = mirror.last_qscale_diff
  let mb_idx = mb_y * self.mb_width + mb_x
  let info = mirror.infos[mb_idx]
  for i = 0; i < 48; i = i + 1 {
    info.nz[i] = 0
  }
  info.transform_8x8 = false
  // The decoder's per-MB list reset for non-intra B kinds.
  for i = 0; i < 16; i = i + 1 {
    info.ref_idx[i] = -1
    info.ref_idx1[i] = -1
  }
  // Direct trial: mirror state first (a losing trial is rolled back).
  let snap = h264_b_mb_snapshot(info)
  match h264_b_direct(mirror, mb_idx, [true, true, true, true]) {
    Ok(_) => ()
    Err(e) => return Err("h264 enc b: direct failed: \{e}")
  }
  match h264_b_compensate(mirror, mb_idx) {
    Ok(_) => ()
    Err(e) => return Err("h264 enc b: direct MC failed: \{e}")
  }
  let direct_sad = self.b_mb_sad(mb_x, mb_y)
  // `§430`: x264 trusts the mb_info hint unconditionally — a constant
  // macroblock is forced to B_Skip. The direct trial above already ran the
  // decoder's skip prediction/reconstruction, so committing here mirrors the
  // natural B_Skip path exactly.
  if h264_hint_is_constant(self.hint_const, mb_idx) || direct_sad == 0 {
    // B_Skip: the direct macroblock reconstructs exactly; the mirror state
    // IS the skip state (the decoder's skip branch runs the same direct).
    self.stats.b_mbs += 1
    h264_b_commit_mb(mirror, mb_idx, mb_x, mb_y, BSkip, true)
    self.commit_b_mb_state(mb_idx, BSkip, mirror)
    return Ok((BSkip, None))
  }
  // Per-group SADs of the direct trial's reconstruction — the B_8x8
  // candidate's per-group direct cost, captured before any other
  // candidate overwrites the reconstruction.
  let direct_group_sads : Array[Int32] = if self.b_parts {
    [
      self.b_region_sad(mb_x, mb_y, 0, 0, 8, 8),
      self.b_region_sad(mb_x, mb_y, 8, 0, 8, 8),
      self.b_region_sad(mb_x, mb_y, 0, 8, 8, 8),
      self.b_region_sad(mb_x, mb_y, 8, 8, 8, 8),
    ]
  } else {
    [0, 0, 0, 0]
  }
  // Candidates: direct-with-residual, L0, L1, Bi. The predictors of the
  // single-partition kinds never read the current macroblock, so the
  // direct trial's state may stay while they are priced. The forward
  // search runs over every active list 0 reference (`me_b_l0_multi`); the
  // backward one keeps the single future reference.
  mirror.active_list = 0
  let (p0x, p0y) = h264_pred_motion(mirror, mb_idx, mb_x, mb_y, 0, 0, 4, 0)
  mirror.active_list = 1
  let (p1x, p1y) = h264_pred_motion(mirror, mb_idx, mb_x, mb_y, 0, 0, 4, 0)
  mirror.active_list = 0
  let (ref0, mv0x, mv0y, _sad0) = self.me_b_l0_multi(
    mirror, mb_x, mb_y, 0, 0, 16, 16, p0x, p0y,
  )
  let (mv1x, mv1y, _sad1) = self.me_b_part(
    fut_y, mb_x, mb_y, 0, 0, 16, 16, p1x, p1y,
  )
  let lam = h264_rd_lambda(qp).to_int64()
  fn bits_of(cw : H264Rbsp) -> Int64 {
    (cw.bw.buf.length() * 8 + cw.bw.nbits).to_int64()
  }
  // Direct candidate (reconstruction already in place from the trial).
  let ssd_d = self.b_mb_ssd(mb_x, mb_y)
  let coded_d = self.code_b_mb_residuals(mb_x, mb_y, qp)
  let cw_d = H264Rbsp::new()
  self.write_b_mb_syntax(mirror, mb_x, mb_y, BDirect16, coded_d, cw_d)
  let cost_d = ssd_d * 1024L +
    lam *
    self.price_b_bits(mirror, mb_x, mb_y, BDirect16, coded_d, bits_of(cw_d))
  // L0 candidate.
  self.mc_b_uni_into_rec(mirror, 0, ref0, mb_x, mb_y, mv0x, mv0y)
  let ssd_0 = self.b_mb_ssd(mb_x, mb_y)
  let coded_0 = self.code_b_mb_residuals(mb_x, mb_y, qp)
  let cw_0 = H264Rbsp::new()
  self.write_b_mb_syntax(
    mirror,
    mb_x,
    mb_y,
    BL0x16(mv0x, mv0y, ref0),
    coded_0,
    cw_0,
  )
  let cost_0 = ssd_0 * 1024L +
    lam *
    self.price_b_bits(
      mirror,
      mb_x,
      mb_y,
      BL0x16(mv0x, mv0y, ref0),
      coded_0,
      bits_of(cw_0),
    )
  // L1 candidate.
  self.mc_b_uni_into_rec(mirror, 1, 0, mb_x, mb_y, mv1x, mv1y)
  let ssd_1 = self.b_mb_ssd(mb_x, mb_y)
  let coded_1 = self.code_b_mb_residuals(mb_x, mb_y, qp)
  let cw_1 = H264Rbsp::new()
  self.write_b_mb_syntax(mirror, mb_x, mb_y, BL1x16(mv1x, mv1y), coded_1, cw_1)
  let cost_1 = ssd_1 * 1024L +
    lam *
    self.price_b_bits(
      mirror,
      mb_x,
      mb_y,
      BL1x16(mv1x, mv1y),
      coded_1,
      bits_of(cw_1),
    )
  // Bidirectional candidate.
  self.mc_b_bi_into_rec(mirror, mb_x, mb_y, ref0, mv0x, mv0y, mv1x, mv1y)
  let ssd_b = self.b_mb_ssd(mb_x, mb_y)
  let coded_b = self.code_b_mb_residuals(mb_x, mb_y, qp)
  let cw_b = H264Rbsp::new()
  self.write_b_mb_syntax(
    mirror,
    mb_x,
    mb_y,
    BBi16(mv0x, mv0y, ref0, mv1x, mv1y),
    coded_b,
    cw_b,
  )
  let cost_b = ssd_b * 1024L +
    lam *
    self.price_b_bits(
      mirror,
      mb_x,
      mb_y,
      BBi16(mv0x, mv0y, ref0, mv1x, mv1y),
      coded_b,
      bits_of(cw_b),
    )
  // Select (direct wins ties: it is the cheapest syntax).
  let mut plan = BDirect16
  let mut cost = cost_d
  let mut coded = coded_d
  if cost_0 < cost {
    plan = BL0x16(mv0x, mv0y, ref0)
    cost = cost_0
    coded = coded_0
  }
  if cost_1 < cost {
    plan = BL1x16(mv1x, mv1y)
    cost = cost_1
    coded = coded_1
  }
  if cost_b < cost {
    plan = BBi16(mv0x, mv0y, ref0, mv1x, mv1y)
    cost = cost_b
    coded = coded_b
  }
  // ---- Sub-partitioned candidates (opt-in `b_parts`) ----
  if self.b_parts {
    // Per-partition ME for the two-partition kinds: top/bottom 16x8 and
    // left/right 8x16, both lists. Each forward partition searches every
    // active list 0 reference on its own (`me_b_l0_multi`, seeded at the
    // mirror's whole-macroblock prediction like the single-reference
    // search before it); the backward partitions keep the future
    // reference. The commit walk clips every mvd into the syntax's
    // reachable square against the real per-partition predictor.
    mirror.active_list = 0
    let (t0r, t0x, t0y, ts0) = self.me_b_l0_multi(
      mirror, mb_x, mb_y, 0, 0, 16, 8, p0x, p0y,
    )
    let (b0r, b0x, b0y, bs0) = self.me_b_l0_multi(
      mirror, mb_x, mb_y, 0, 8, 16, 8, p0x, p0y,
    )
    let (l0r, l0x, l0y, ls0) = self.me_b_l0_multi(
      mirror, mb_x, mb_y, 0, 0, 8, 16, p0x, p0y,
    )
    let (r0r, r0x, r0y, rs0) = self.me_b_l0_multi(
      mirror, mb_x, mb_y, 8, 0, 8, 16, p0x, p0y,
    )
    mirror.active_list = 1
    let (t1x, t1y, ts1) = self.me_b_part(
      fut_y, mb_x, mb_y, 0, 0, 16, 8, p1x, p1y,
    )
    let (b1x, b1y, bs1) = self.me_b_part(
      fut_y, mb_x, mb_y, 0, 8, 16, 8, p1x, p1y,
    )
    let (l1x, l1y, ls1) = self.me_b_part(
      fut_y, mb_x, mb_y, 0, 0, 8, 16, p1x, p1y,
    )
    let (r1x, r1y, rs1) = self.me_b_part(
      fut_y, mb_x, mb_y, 8, 0, 8, 16, p1x, p1y,
    )
    mirror.active_list = 0
    // The nine per-partition list combinations per orientation
    // (`h264_b_partitions`' mask table; bit 0 = list 0, bit 1 = list 1).
    // The full RD evaluation costs a commit + compensate + residual pass
    // per combination, so the combinations are first ranked by a cheap
    // SAD + lambda*bits estimate and only the best three of each
    // orientation go through `eval_b_parts`.
    let mask_table : Array[(Int32, Int32)] = [
      (1, 1),
      (2, 2),
      (1, 2),
      (2, 1),
      (1, 3),
      (2, 3),
      (3, 1),
      (3, 2),
      (3, 3),
    ]
    // Per-partition SADs by list option: [L0, L1, Bi] (the Bi predictor
    // averages the two ME results, the decoder's (a + b + 1) >> 1 round).
    let t_sads = [
      ts0,
      ts1,
      self.b_bi_part_sad(
        mirror, mb_x, mb_y, 0, 0, 16, 8, t0r, t0x, t0y, t1x, t1y,
      ),
    ]
    let b_sads = [
      bs0,
      bs1,
      self.b_bi_part_sad(
        mirror, mb_x, mb_y, 0, 8, 16, 8, b0r, b0x, b0y, b1x, b1y,
      ),
    ]
    let l_sads = [
      ls0,
      ls1,
      self.b_bi_part_sad(
        mirror, mb_x, mb_y, 0, 0, 8, 16, l0r, l0x, l0y, l1x, l1y,
      ),
    ]
    let r_sads = [
      rs0,
      rs1,
      self.b_bi_part_sad(
        mirror, mb_x, mb_y, 8, 0, 8, 16, r0r, r0x, r0y, r1x, r1y,
      ),
    ]
    fn mask_sad(sads : Array[Int32], mask : Int32) -> Int32 {
      if mask == 3 {
        sads[2]
      } else if mask == 2 {
        sads[1]
      } else {
        sads[0]
      }
    }
    fn mask_pairs(mask : Int32) -> Int32 {
      (if (mask & 1) != 0 { 1 } else { 0 }) +
      (if (mask & 2) != 0 { 1 } else { 0 })
    }
    // Rough per-combination costs, stably ordered by (cost, kind) so the
    // ranking is deterministic. The composite key keeps both within Int64.
    fn rank(rough : Array[(Int64, Int32)]) -> Array[Int32] {
      let order : Array[Int32] = []
      for c in 0..<9 {
        order.push(c)
      }
      for a in 0..<9 {
        for b2 = a + 1; b2 < 9; b2 = b2 + 1 {
          let ka = rough[order[a]].0 * 16L + rough[order[a]].1.to_int64()
          let kb = rough[order[b2]].0 * 16L + rough[order[b2]].1.to_int64()
          if kb < ka {
            let t = order[a]
            order[a] = order[b2]
            order[b2] = t
          }
        }
      }
      order
    }
    let rough_h : Array[(Int64, Int32)] = []
    let rough_v : Array[(Int64, Int32)] = []
    for c in 0..<9 {
      let (m0, m1) = mask_table[c]
      let pairs = (mask_pairs(m0) + mask_pairs(m1)) * 20
      rough_h.push(
        (
          (mask_sad(t_sads, m0) + mask_sad(b_sads, m1)).to_int64() +
          lam * pairs.to_int64(),
          c,
        ),
      )
      rough_v.push(
        (
          (mask_sad(l_sads, m0) + mask_sad(r_sads, m1)).to_int64() +
          lam * pairs.to_int64(),
          c,
        ),
      )
    }
    let order_h = rank(rough_h)
    let order_v = rank(rough_v)
    for k in 0..<3 {
      let c = order_h[k]
      let (m0, m1) = mask_table[c]
      // 16x8 (even kinds): top, bottom.
      let mvs_h : Array[(Int32, Int32)] = []
      let refs_h : Array[Int32] = []
      if (m0 & 1) != 0 {
        mvs_h.push((t0x, t0y))
        refs_h.push(t0r)
      }
      if (m1 & 1) != 0 {
        mvs_h.push((b0x, b0y))
        refs_h.push(b0r)
      }
      if (m0 & 2) != 0 {
        mvs_h.push((t1x, t1y))
        refs_h.push(0)
      }
      if (m1 & 2) != 0 {
        mvs_h.push((b1x, b1y))
        refs_h.push(0)
      }
      let plan_h = BParts(4 + 2 * c, [], mvs_h, refs_h)
      match self.eval_b_parts(mirror, mb_x, mb_y, plan_h, qp, lam) {
        Ok((cost_h, coded_h)) =>
          if cost_h < cost {
            plan = plan_h
            cost = cost_h
            coded = coded_h
          }
        Err(e) => return Err(e)
      }
      let cv = order_v[k]
      let (v0, v1) = mask_table[cv]
      // 8x16 (odd kinds): left, right.
      let mvs_v : Array[(Int32, Int32)] = []
      let refs_v : Array[Int32] = []
      if (v0 & 1) != 0 {
        mvs_v.push((l0x, l0y))
        refs_v.push(l0r)
      }
      if (v1 & 1) != 0 {
        mvs_v.push((r0x, r0y))
        refs_v.push(r0r)
      }
      if (v0 & 2) != 0 {
        mvs_v.push((l1x, l1y))
        refs_v.push(0)
      }
      if (v1 & 2) != 0 {
        mvs_v.push((r1x, r1y))
        refs_v.push(0)
      }
      let plan_v = BParts(5 + 2 * cv, [], mvs_v, refs_v)
      match self.eval_b_parts(mirror, mb_x, mb_y, plan_v, qp, lam) {
        Ok((cost_v, coded_v)) =>
          if cost_v < cost {
            plan = plan_v
            cost = cost_v
            coded = coded_v
          }
        Err(e) => return Err(e)
      }
    }
    // ---- B_8x8: per-group sub-macroblock decision ----
    // Each 8x8 group picks among direct and L0/L1/Bi at 8x8, 8x4, 4x8 and
    // 4x4 by summed partition SAD plus a lambda-weighted motion-bit
    // estimate (the assembled plan is priced exactly afterwards).
    let subs : Array[Int32] = [0, 0, 0, 0]
    let g_mvs0 : Array[Array[(Int32, Int32)]] = [[], [], [], []]
    let g_refs0 : Array[Array[Int32]] = [[], [], [], []]
    let g_mvs1 : Array[Array[(Int32, Int32)]] = [[], [], [], []]
    for g in 0..<4 {
      let gx8 = (g & 1) * 8
      let gy8 = (g >> 1) * 8
      let shape_rects : Array[(Int32, Array[(Int32, Int32, Int32, Int32)])] = [
        // Sub-macroblock shapes in `h264_b_partitions`' expansion order
        // (rows outer, columns inner).
        (0, [(gx8, gy8, 8, 8)]),
        (1, [(gx8, gy8, 8, 4), (gx8, gy8 + 4, 8, 4)]),
        (2, [(gx8, gy8, 4, 8), (gx8 + 4, gy8, 4, 8)]),
        (
          3,
          [
            (gx8, gy8, 4, 4),
            (gx8 + 4, gy8, 4, 4),
            (gx8, gy8 + 4, 4, 4),
            (gx8 + 4, gy8 + 4, 4, 4),
          ],
        ),
      ]
      let mut best_sub = 0
      let mut best_cost = direct_group_sads[g].to_int64()
      let mut best_r0 : Array[(Int32, Int32)] = []
      let mut best_rf0 : Array[Int32] = []
      let mut best_r1 : Array[(Int32, Int32)] = []
      for entry in shape_rects {
        let (shape, rects) = entry
        let m0 : Array[(Int32, Int32)] = []
        let rf0 : Array[Int32] = []
        let m1 : Array[(Int32, Int32)] = []
        let mut sad_l0 = 0
        let mut sad_l1 = 0
        for rect in rects {
          let (ox, oy, w, h) = rect
          mirror.active_list = 0
          let (pm0x, pm0y) = h264_pred_motion(
            mirror,
            mb_idx,
            mb_x,
            mb_y,
            (gx8 + ox) / 4,
            (gy8 + oy) / 4,
            w / 4,
            0,
          )
          let (mr, mx, my, ms) = self.me_b_l0_multi(
            mirror, mb_x, mb_y, ox, oy, w, h, pm0x, pm0y,
          )
          m0.push((mx, my))
          rf0.push(mr)
          sad_l0 = sad_l0 + ms
          mirror.active_list = 1
          let (pm1x, pm1y) = h264_pred_motion(
            mirror,
            mb_idx,
            mb_x,
            mb_y,
            (gx8 + ox) / 4,
            (gy8 + oy) / 4,
            w / 4,
            0,
          )
          let (nx, ny, ns) = self.me_b_part(
            fut_y, mb_x, mb_y, ox, oy, w, h, pm1x, pm1y,
          )
          m1.push((nx, ny))
          sad_l1 = sad_l1 + ns
        }
        mirror.active_list = 0
        let mut sad_bi = 0
        for i in 0..<rects.length() {
          let (ox, oy, w, h) = rects[i]
          sad_bi = sad_bi +
            self.b_bi_part_sad(
              mirror,
              mb_x,
              mb_y,
              ox,
              oy,
              w,
              h,
              rf0[i],
              m0[i].0,
              m0[i].1,
              m1[i].0,
              m1[i].1,
            )
        }
        let (s_l0, s_l1, s_bi) = match shape {
          0 => (1, 2, 3)
          1 => (4, 6, 8)
          2 => (5, 7, 9)
          _ => (10, 11, 12)
        }
        let pairs = rects.length()
        // ~20 bits per mvd pair (two components), lambda-weighted.
        let bit_cost = lam * (20 * pairs).to_int64()
        let cost_l0 = sad_l0.to_int64() + bit_cost
        let cost_l1 = sad_l1.to_int64() + bit_cost
        let cost_bi = sad_bi.to_int64() + lam * (40 * pairs).to_int64()
        if cost_l0 < best_cost {
          best_cost = cost_l0
          best_sub = s_l0
          best_r0 = m0
          best_rf0 = rf0
          best_r1 = []
        }
        if cost_l1 < best_cost {
          best_cost = cost_l1
          best_sub = s_l1
          best_r0 = []
          best_rf0 = []
          best_r1 = m1
        }
        if cost_bi < best_cost {
          best_cost = cost_bi
          best_sub = s_bi
          best_r0 = m0
          best_rf0 = rf0
          best_r1 = m1
        }
      }
      subs[g] = best_sub
      g_mvs0[g] = best_r0
      g_mvs1[g] = best_r1
      g_refs0[g] = best_rf0
    }
    // Assemble the plan's mvs array in the decode walk order (list 0's
    // masked partitions first, then list 1's), with each entry's list 0
    // reference alongside it.
    let (_, parts22, _direct22, _) = h264_b_partitions(22, subs)
    let mvs88 : Array[(Int32, Int32)] = []
    let refs88 : Array[Int32] = []
    let idx : Array[Int32] = [0, 0, 0, 0]
    for list in 0..<2 {
      for part in parts22 {
        if (part.mask & (1 << list)) == 0 {
          continue
        }
        let g = part.group
        let i = idx[g]
        idx[g] = i + 1
        if list == 0 {
          mvs88.push(g_mvs0[g][i])
          refs88.push(g_refs0[g][i])
        } else {
          mvs88.push(g_mvs1[g][i])
          refs88.push(0)
        }
      }
    }
    let plan_88 = BParts(22, subs, mvs88, refs88)
    match self.eval_b_parts(mirror, mb_x, mb_y, plan_88, qp, lam) {
      Ok((cost_88, coded_88)) =>
        if cost_88 < cost {
          plan = plan_88
          cost = cost_88
          coded = coded_88
        }
      Err(e) => return Err(e)
    }
  }
  // ---- Intra16x16 candidate (opt-in `intra_in_b`) ----
  // A scene change inside the B picture can leave every inter/direct
  // candidate with a large residual; coding the macroblock against its own
  // current-frame neighbours then wins the same SSD + lambda*bits race.
  // Added last, so ties stay with the inter candidates.
  if self.intra_in_b {
    match self.pick_i16(mb_x, mb_y) {
      Some((sig, eff)) => {
        let cbase = mb_y *
          (if self.pps.chroma_format == 2 { 16 } else { 8 }) *
          self.cstride +
          mb_x * 8
        let chroma_mode = if self.pps.chroma_format == 3 {
          0
        } else {
          self.pick_chroma(cbase, mb_y > 0, mb_x > 0)
        }
        let coded_i = self.code_b_mb_i16_residuals(
          mb_x, mb_y, eff, chroma_mode, qp,
        )
        let ssd_i = self.b_mb_ssd(mb_x, mb_y)
        let cw_i = H264Rbsp::new()
        self.write_b_mb_syntax(
          mirror,
          mb_x,
          mb_y,
          BI16(sig, eff, chroma_mode),
          coded_i,
          cw_i,
        )
        let bits_i = (cw_i.bw.buf.length() * 8 + cw_i.bw.nbits).to_int64()
        let cost_i = ssd_i * 1024L +
          lam *
          self.price_b_bits(
            mirror,
            mb_x,
            mb_y,
            BI16(sig, eff, chroma_mode),
            coded_i,
            bits_i,
          )
        if cost_i < cost {
          plan = BI16(sig, eff, chroma_mode)
          cost = cost_i
          coded = coded_i
        }
      }
      None => ()
    }
  }
  // ---- Intra_NxN (4x4) candidate (opt-in `intra4x4_in_b`) ----
  // The shared sequential pass picks the sixteen pred4x4 modes on its own
  // reconstruction; the finest intra granularity for detailed textures
  // neither the 16x16 predictors nor the inter candidates can follow.
  if self.intra4x4_in_b {
    let scratch_store : Array[Int32] = Array::make(256, 0)
    let scratch_modes : Array[Int32] = Array::make(16, 0)
    let scratch_mb : Array[Int32] = Array::make(768, 0)
    if h264_enc_luma_i4_pass(
        self.src_y,
        self.rec_y,
        self.ystride,
        mb_x,
        mb_y,
        self.pps,
        self.p.qp_ext(qp),
        scratch_store,
        scratch_modes,
        scratch_mb,
        h264_enc_i4_avail(mb_x, mb_y, self.mb_width),
        bit_depth=self.p.bit_depth,
      )
      is Ok(_) {
      let raw_modes : Array[Int32] = Array::make(16, 0)
      for g in 0..<16 {
        raw_modes[g] = scratch_modes[g]
      }
      let cbase = mb_y *
        (if self.pps.chroma_format == 2 { 16 } else { 8 }) *
        self.cstride +
        mb_x * 8
      let chroma_mode = if self.pps.chroma_format == 3 {
        0
      } else {
        self.pick_chroma(cbase, mb_y > 0, mb_x > 0)
      }
      let coded_i = self.code_b_mb_i4_residuals(
        mb_x, mb_y, raw_modes, chroma_mode, qp,
      )
      let ssd_i = self.b_mb_ssd(mb_x, mb_y)
      let cw_i = H264Rbsp::new()
      self.write_b_mb_syntax(
        mirror,
        mb_x,
        mb_y,
        BI4(raw_modes, chroma_mode),
        coded_i,
        cw_i,
      )
      let bits_i = (cw_i.bw.buf.length() * 8 + cw_i.bw.nbits).to_int64()
      let cost_i = ssd_i * 1024L +
        lam *
        self.price_b_bits(
          mirror,
          mb_x,
          mb_y,
          BI4(raw_modes, chroma_mode),
          coded_i,
          bits_i,
        )
      if cost_i < cost {
        plan = BI4(raw_modes, chroma_mode)
        cost = cost_i
        coded = coded_i
      }
    }
  }
  // ---- Intra 8x8 candidate (opt-in `dct8x8`) ----
  // The shared sequential pass picks the four pred8x8l modes on its own
  // reconstruction; the 8x8DCT form for textured content the 16x16 and
  // 4x4 predictors cannot follow. Added after the 4x4 form, so ties stay
  // with the cheaper-to-signal finer partitioning.
  if self.dct8x8 {
    let scratch_store : Array[Int32] = Array::make(256, 0)
    let scratch_modes : Array[Int32] = Array::make(16, 0)
    let scratch_mb : Array[Int32] = Array::make(768, 0)
    if h264_enc_luma_i8_pass(
        self.src_y,
        self.rec_y,
        self.ystride,
        mb_x,
        mb_y,
        self.pps,
        self.p.qp_ext(qp),
        scratch_store,
        scratch_modes,
        scratch_mb,
        h264_enc_i8_avail(mb_x, mb_y, self.mb_width),
        bit_depth=self.p.bit_depth,
      )
      is Ok(_) {
      let raw_modes : Array[Int32] = [
        scratch_modes[0],
        scratch_modes[2],
        scratch_modes[8],
        scratch_modes[10],
      ]
      let cbase = mb_y *
        (if self.pps.chroma_format == 2 { 16 } else { 8 }) *
        self.cstride +
        mb_x * 8
      let chroma_mode = if self.pps.chroma_format == 3 {
        0
      } else {
        self.pick_chroma(cbase, mb_y > 0, mb_x > 0)
      }
      let coded_i = self.code_b_mb_i8_residuals(
        mb_x, mb_y, raw_modes, chroma_mode, qp,
      )
      let ssd_i = self.b_mb_ssd(mb_x, mb_y)
      let cw_i = H264Rbsp::new()
      self.write_b_mb_syntax(
        mirror,
        mb_x,
        mb_y,
        BI8(raw_modes, chroma_mode),
        coded_i,
        cw_i,
      )
      let bits_i = (cw_i.bw.buf.length() * 8 + cw_i.bw.nbits).to_int64()
      let cost_i = ssd_i * 1024L +
        lam *
        self.price_b_bits(
          mirror,
          mb_x,
          mb_y,
          BI8(raw_modes, chroma_mode),
          coded_i,
          bits_i,
        )
      if cost_i < cost {
        plan = BI8(raw_modes, chroma_mode)
        cost = cost_i
        coded = coded_i
      }
    }
  }
  ignore(cost)
  self.stats.b_mbs += 1
  match plan {
    BL1x16(_, _) => self.stats.bl1_mbs += 1
    BBi16(_, _, _, _, _) => self.stats.bi_mbs += 1
    BDirect16 => self.stats.bdirect_mbs += 1
    BI16(_, _, _) => self.stats.bi16_mbs += 1
    BI4(_, _) => self.stats.bi4_mbs += 1
    BI8(_, _) => self.stats.bi8_mbs += 1
    BParts(kind, _, _, _) => {
      self.stats.bpart_mbs += 1
      if kind == 22 {
        self.stats.b8x8_mbs += 1
      }
    }
    _ => ()
  }
  if !(plan is BDirect16) &&
    !(plan is BParts(_, _, _, _)) &&
    !(plan is BI16(_, _, _)) &&
    !(plan is BI4(_, _)) &&
    !(plan is BI8(_, _)) {
    h264_b_mb_restore(info, snap)
  }
  // Re-establish the winner's prediction.
  match plan {
    BDirect16 => {
      // Re-derive every quadrant's direct motion first: a LATER candidate
      // trial (the sub-partition kinds run after direct) overwrote the
      // per-block cells with its own motion, while the decoder re-derives
      // direct from the syntax at parse — compensating from the stale
      // cells would predict some quadrants from the trial's MVs.
      match h264_b_direct(mirror, mb_idx, [true, true, true, true]) {
        Ok(_) => ()
        Err(e) => return Err("h264 enc b: direct re-derive failed: \{e}")
      }
      match h264_b_compensate(mirror, mb_idx) {
        Ok(_) => ()
        Err(e) => return Err("h264 enc b: direct re-MC failed: \{e}")
      }
    }
    BL0x16(x, y, rf) => self.mc_b_uni_into_rec(mirror, 0, rf, mb_x, mb_y, x, y)
    BL1x16(x, y) => self.mc_b_uni_into_rec(mirror, 1, 0, mb_x, mb_y, x, y)
    BBi16(a, b, rf, c, d) =>
      self.mc_b_bi_into_rec(mirror, mb_x, mb_y, rf, a, b, c, d)
    BSkip => ()
    BParts(_, _, _, _) => {
      // The sub-partition commit replays the decoder's mutations on a
      // fresh slot; the decoder's own compensate re-establishes the
      // winning prediction from the committed per-4x4 motion.
      h264_b_commit_mb(mirror, mb_idx, mb_x, mb_y, plan, false)
      match h264_b_compensate(mirror, mb_idx) {
        Ok(_) => ()
        Err(e) => return Err("h264 enc b: parts re-MC failed: \{e}")
      }
    }
    BI16(_, _, _) => ()
    BI4(_, _) => ()
    BI8(_, _) => ()
  }
  if !(plan is BParts(_, _, _, _)) {
    h264_b_commit_mb(mirror, mb_idx, mb_x, mb_y, plan, false)
  }
  let coded_final = match plan {
    BI16(_, eff, cm) => self.code_b_mb_i16_residuals(mb_x, mb_y, eff, cm, qp)
    BI4(raw_modes, cm) =>
      self.code_b_mb_i4_residuals(mb_x, mb_y, raw_modes, cm, qp)
    BI8(raw_modes, cm) =>
      self.code_b_mb_i8_residuals(mb_x, mb_y, raw_modes, cm, qp)
    _ => {
      let gate = h264_b_transform8_allowed(plan, mirror.direct_8x8)
      if self.dct8x8 && gate {
        // §422e: price both transforms on the winner's prediction and
        // keep the cheaper one. B residuals sit on already-good
        // predictions where the 8x8 sub-list overhead can lose to plain
        // 4x4 (the flat-gradient fixture pays ~13% gate-through), while
        // textured blocks take the 8x8 win. `code_b_mb_residuals` reads
        // its prediction from `rec` and is NOT idempotent — every
        // variant needs the winner's prediction re-established first,
        // or the second pass would subtract the first one's
        // reconstruction. The dry writes' `dqp_mbs`/running-QP drift is
        // undone by the restores below, like every other candidate
        // trial.
        fn restore_prediction() -> Result[Unit, String] {
          match plan {
            BDirect16 => {
              match h264_b_direct(mirror, mb_idx, [true, true, true, true]) {
                Ok(_) => ()
                Err(e) =>
                  return Err("h264 enc b: direct re-derive failed: \{e}")
              }
              h264_b_compensate(mirror, mb_idx)
            }
            BL0x16(x, y, rf) => {
              self.mc_b_uni_into_rec(mirror, 0, rf, mb_x, mb_y, x, y)
              Ok(())
            }
            BL1x16(x, y) => {
              self.mc_b_uni_into_rec(mirror, 1, 0, mb_x, mb_y, x, y)
              Ok(())
            }
            BBi16(a, b, rf, c, d) => {
              self.mc_b_bi_into_rec(mirror, mb_x, mb_y, rf, a, b, c, d)
              Ok(())
            }
            BSkip | BI16(_, _, _) | BI4(_, _) | BI8(_, _) => Ok(())
            BParts(_, _, _, _) => {
              h264_b_commit_mb(mirror, mb_idx, mb_x, mb_y, plan, false)
              h264_b_compensate(mirror, mb_idx)
            }
          }
        }
        fn price_of(coded : H264PMbCode) -> Int64 {
          let ssd = self.b_mb_ssd(mb_x, mb_y)
          let cw = H264Rbsp::new()
          self.write_b_mb_syntax(mirror, mb_x, mb_y, plan, coded, cw)
          let bits = (cw.bw.buf.length() * 8 + cw.bw.nbits).to_int64()
          ssd * 1024L +
          lam * self.price_b_bits(mirror, mb_x, mb_y, plan, coded, bits)
        }
        let coded8 = self.code_b_mb_residuals(mb_x, mb_y, qp, dct8_allowed=true)
        let cost8 = price_of(coded8)
        match restore_prediction() {
          Ok(_) => ()
          Err(e) => return Err(e)
        }
        let coded4 = self.code_b_mb_residuals(
          mb_x,
          mb_y,
          qp,
          dct8_allowed=false,
        )
        let cost4 = price_of(coded4)
        if cost4 < cost8 {
          coded4 // `rec` already carries the 4x4 reconstruction
        } else {
          // Restore the winner's prediction, then its reconstruction.
          match restore_prediction() {
            Ok(_) => ()
            Err(e) => return Err(e)
          }
          self.code_b_mb_residuals(mb_x, mb_y, qp, dct8_allowed=true)
        }
      } else {
        self.code_b_mb_residuals(mb_x, mb_y, qp, dct8_allowed=gate)
      }
    }
  }
  ignore(coded)
  self.commit_b_mb_state(mb_idx, plan, mirror)
  // Undo the pricing trials' `dqp_mbs` / running-QP contributions (see
  // the snapshot at the top); the caller's real write re-applies this
  // macroblock's delta against the restored state.
  self.stats.dqp_mbs = dqp_before
  self.prev_qp = prev_qp_before
  mirror.qscale = qscale_before
  mirror.last_qscale_diff = lqd_before
  Ok((plan, Some(coded_final)))
}

///|
/// Persist a coded B macroblock into the encoder-side per-MB mirror: the
/// motion state the next picture's colocated/nC machinery reads (nz from
/// the mirror's residual writer fills).
fn H264PEncoder::commit_b_mb_state(
  self : H264PEncoder,
  mb_idx : Int32,
  plan : H264BPlan,
  mirror : H264DecCtx,
) -> Unit {
  let st = self.states[mb_idx]
  let info = mirror.infos[mb_idx]
  for i = 0; i < 32; i = i + 1 {
    st.mv[i] = info.mv[i]
  }
  for i = 0; i < 16; i = i + 1 {
    st.ref_idx[i] = info.ref_idx[i]
  }
  st.intra = plan is BI16(_, _, _) || plan is BI4(_, _) || plan is BI8(_, _)
  match plan {
    BI4(raw_modes, _) => {
      st.intra_nxn = true
      for g in 0..<16 {
        st.modes[g] = raw_modes[g]
      }
    }
    BI8(raw_modes, _) => {
      st.intra_nxn = true
      for k in 0..<4 {
        for dy in 0..<2 {
          for dx in 0..<2 {
            st.modes[(k / 2 * 2 + dy) * 4 + k % 2 * 2 + dx] = raw_modes[k]
          }
        }
      }
    }
    _ => st.intra_nxn = false
  }
  st.has_data = !(plan is BSkip)
  // The nz mirror the NEXT macroblock's nC reads is the syntax-level one
  // (, filled by  / the skip zeroing) — the
  // decoder-mirror nz is only maintained by the CABAC residual writer.
  if plan is BSkip {
    for i = 0; i < 48; i = i + 1 {
      st.nz[i] = 0
    }
  } else {
    for i = 0; i < 48; i = i + 1 {
      st.nz[i] = self.cur_nz[i]
    }
  }
}

///|
/// `§434`: fit the B picture's two weight lists against its actual source
/// and reference planes, then install the table into BOTH the encoder's
/// `pwt` (slice-header writer + private MC paths) and the decoder mirror's
/// `pwt` (used by `h264_b_compensate`, which already applies explicit
/// weights when `weighted_bipred_idc == 1`). L0 is the newest past
/// reference, L1 the single future reference. Values are identical objects
/// so the two sides cannot drift.
fn H264PEncoder::fit_b_weights(
  self : H264PEncoder,
  mirror : H264DecCtx,
) -> Unit {
  let l0 = mirror.ref_list0[0]
  let l1 = mirror.ref_list1[0]
  let chroma_h = l0.cheight
  h264_enc_fit_b_weight(
    self.pwt,
    self.src_y,
    l0.y,
    l1.y,
    self.src_u,
    l0.u,
    l1.u,
    self.src_v,
    l0.v,
    l1.v,
    self.ystride,
    self.cstride,
    self.p.width,
    self.p.height,
    bit_depth=self.p.bit_depth,
    chroma_h~,
  )
  mirror.pwt = self.pwt
  // Keep every non-fitted reference entry neutral so the syntax writer can
  // flag them 0 and `h264_b_compensate` reads a true identity transform.
  for i = 1; i < 32; i = i + 1 {
    self.pwt.luma_weight_l0[i] = 1 << self.pwt.luma_log2_weight_denom
    self.pwt.luma_offset_l0[i] = 0
    self.pwt.luma_weight_l1[i] = 1 << self.pwt.luma_log2_weight_denom
    self.pwt.luma_offset_l1[i] = 0
    for j = 0; j < 2; j = j + 1 {
      self.pwt.chroma_weight_l0[i][j] = 1 << self.pwt.chroma_log2_weight_denom
      self.pwt.chroma_offset_l0[i][j] = 0
      self.pwt.chroma_weight_l1[i][j] = 1 << self.pwt.chroma_log2_weight_denom
      self.pwt.chroma_offset_l1[i][j] = 0
    }
  }
}

///|
/// Encode one B picture with CAVLC entropy: slice header (B, both lists
/// unmodified, spatial direct, non-reference), the macroblock loop with
/// `mb_skip_run`, and the trailing run of the last picture (spec 7.4.4).
fn H264PEncoder::encode_b_frame(
  self : H264PEncoder,
  mirror : H264DecCtx,
  fut_y : Array[Int32],
  frame_num : Int32,
  poc_lsb : Int32,
  aq : Bool,
) -> Result[Bytes, String] {
  // `§434`: fit and install the B weight table before any slice byte is
  // written (the table rides the header and the MC paths read it).
  if self.p.weightp_b {
    self.fit_b_weights(mirror)
  }
  for k = 0; k < self.states.length(); k = k + 1 {
    let st = self.states[k]
    for i = 0; i < 32; i = i + 1 {
      st.mv[i] = 0
    }
    for i = 0; i < 16; i = i + 1 {
      st.ref_idx[i] = -2
    }
    st.intra = false
    st.has_data = false
  }
  let r = H264Rbsp::new()
  r.put_ue(0) // first_mb_in_slice
  r.put_ue(6) // slice_type: B (all slices)
  r.put_ue(0) // pic_parameter_set_id
  r.put(frame_num & 15, 4) // frame_num
  r.put(poc_lsb & 15, 4) // pic_order_cnt_lsb
  r.put_bit(1) // direct_spatial_mv_pred_flag
  self.put_active_refs_b(r, mirror.ref_count0)
  r.put_bit(0) // ref_pic_list_modification_flag_l0
  r.put_bit(0) // ref_pic_list_modification_flag_l1
  // `§434`: explicit B weights — both lists' `pred_weight_table()`.
  if self.pps.weighted_bipred_idc == 1 {
    h264_enc_put_bwt(r, self.pwt, nrefs0=mirror.ref_count0)
  }
  // nal_ref_idc == 0: no dec_ref_pic_marking.
  r.put_se(self.p.qp - self.base_qp) // slice_qp_delta
  // `§433`: slice-level deblocking syntax when the PPS opted in.
  if self.pps.deblocking_filter_parameters_present != 0 {
    r.put_ue(0) // disable_deblocking_filter_idc
    r.put_se(self.p.deblock_alpha) // slice_alpha_c0_offset_div2
    r.put_se(self.p.deblock_beta) // slice_beta_offset_div2
  }
  let mut skip_run = 0
  for mb_y = 0; mb_y < self.mb_height; mb_y = mb_y + 1 {
    for mb_x = 0; mb_x < self.mb_width; mb_x = mb_x + 1 {
      let mb_idx = mb_y * self.mb_width + mb_x
      self.mb_qp = self.p.qp
      self.mb_dqp = 0
      if aq {
        let adj = h264_aq_adj(
          self.aq_act[mb_idx],
          self.aq_avg,
          self.aq_strength,
        )
        let mut mq = self.p.qp + adj + h264_roi_off_at(self.roi_off, mb_idx)
        if mq < 0 {
          mq = 0
        }
        if mq > 51 {
          mq = 51
        }
        self.mb_qp = mq
        self.mb_dqp = mq - self.prev_qp
        self.chroma_qp = h264_get_chroma_qp(
          self.pps,
          0,
          self.p.qp_ext(mq),
          bit_depth=self.p.bit_depth,
        )
      }
      match self.decide_b_mb(mirror, fut_y, mb_x, mb_y, self.mb_qp) {
        Ok((BSkip, _)) => skip_run = skip_run + 1
        Ok((plan, coded)) => {
          r.put_ue(skip_run)
          skip_run = 0
          match coded {
            Some(c) => {
              self.write_b_mb_syntax(mirror, mb_x, mb_y, plan, c, r)
              // The syntax layer's nC mirror is the authoritative one
              // (Intra 8x8 fills it progressively): re-seed the persistent
              // state for the next macroblock's nC reads. `§423`: the
              // deblock reads the same counts, so keep the decoder-context
              // mirror in step with it.
              for i in 0..<48 {
                self.states[mb_idx].nz[i] = self.cur_nz[i]
                mirror.infos[mb_idx].nz[i] = self.cur_nz[i]
              }
            }
            None => ()
          }
        }
        Err(e) => return Err(e)
      }
      // Skip and zero-CBP coded MBs carry no QP delta: both retain the
      // running CAVLC QP rather than an untransmitted AQ candidate.
      mirror.infos[mb_idx].qp = self.p.qp_ext(self.prev_qp)
    }
  }
  if skip_run > 0 {
    r.put_ue(skip_run)
  }
  r.trailing_bits()
  // `§423`: filter the B picture too — it is output (and deblocked) even
  // though it is not a reference. The decoder-context mirror already holds
  // the deblock-facing MB info.
  if self.deblock {
    h264_enc_deblock_picture(
      self.rec_y,
      self.rec_u,
      self.rec_v,
      self.ystride,
      self.cstride,
      self.mb_width,
      self.mb_height,
      mirror.infos,
      self.pps,
      self.p.bit_depth,
      alpha=self.p.deblock_alpha,
      beta=self.p.deblock_beta,
    )
  }
  Ok(h264_enc_nal(r, 0, 1)) // non-reference slice: nal_ref_idc 0, type 1
}

///|
/// The B-slice skip-flag context: `24 + (left coded non-skip) + (top coded
/// non-skip)` — the encoder-side twin of `h264_cabac_mb_skip`'s B base
/// (`ctx_off = 24` for `slice_type_nos == 1`), with the same
/// "decoded and not skip" neighbour test.
fn h264_cabacw_b_skip_ctx(ctx : H264DecCtx, mb_idx : Int32) -> Int32 {
  let mut c = 0
  if h264_has_left(ctx, mb_idx) {
    let l = ctx.infos[mb_idx - 1]
    if l.mb_type_bits != 0 && (l.mb_type_bits & h264_mb_type_skip) == 0 {
      c = c + 1
    }
  }
  if h264_has_top(ctx, mb_idx) {
    let t = ctx.infos[h264_top_index(ctx, mb_idx)]
    if t.mb_type_bits != 0 && (t.mb_type_bits & h264_mb_type_skip) == 0 {
      c = c + 1
    }
  }
  24 + c
}

///|
/// The B-slice mb_type first-bin context: `27 + (left non-direct) + (top
/// non-direct)`, the mirror of `h264_b_cabac_type`'s neighbour count (an
/// existing neighbour whose mb_type lacks `MB_TYPE_DIRECT` adds one).
fn h264_cabacw_b_type_ctx(ctx : H264DecCtx, mb_idx : Int32) -> Int32 {
  let mut context = 0
  for
    n in [
      if h264_has_left(ctx, mb_idx) {
        mb_idx - 1
      } else {
        -1
      },
      if h264_has_top(ctx, mb_idx) {
        h264_top_index(ctx, mb_idx)
      } else {
        -1
      },
    ] {
    if n >= 0 && (ctx.infos[n].mb_type_bits & h264_mb_type_direct) == 0 {
      context += 1
    }
  }
  27 + context
}

///|
/// Write one coded B macroblock's CABAC bins: the mb_type tree (kinds
/// 0..3 of `h264_b_cabac_type`), the per-list mvd bins (contexts 40/47
/// shared by both lists), then the inter residual tail through the same
/// cbp/dqp/residual writers as the P path. The mirror state was committed
/// by the decision; the 16x16-shape predictors never read the current
/// macroblock, so the re-derived predictions match the decoder's
/// refs-then-mvds order exactly.
fn H264PEncoder::write_b_mb_syntax_cabac(
  self : H264PEncoder,
  mirror : H264DecCtx,
  enc : H264CabacEnc,
  states : Array[Int32],
  mb_x : Int32,
  mb_y : Int32,
  plan : H264BPlan,
  coded : H264PMbCode,
) -> Unit {
  let mb_idx = mb_y * self.mb_width + mb_x
  let kind = h264_b_plan_kind(plan)
  match plan {
    BI16(_, _, _) => {
      self.write_b_mb_i16_syntax_cabac(
        mirror, enc, states, mb_x, mb_y, plan, coded,
      )
      return
    }
    BI4(_, _) => {
      self.write_b_mb_i4_syntax_cabac(
        mirror, enc, states, mb_x, mb_y, plan, coded,
      )
      return
    }
    BI8(_, _) => {
      self.write_b_mb_i8_syntax_cabac(
        mirror, enc, states, mb_x, mb_y, plan, coded,
      )
      return
    }
    _ => ()
  }
  // The decoder's non-intra B kinds reset the intra flag each macroblock
  // (`cur_mb_is_intra` drives the CABAC residual contexts).
  mirror.cur_mb_is_intra = false
  if kind >= 4 {
    self.write_b_mb_parts_syntax_cabac(
      mirror, enc, states, mb_x, mb_y, plan, coded,
    )
    return
  }
  let tctx = h264_cabacw_b_type_ctx(mirror, mb_idx)
  match kind {
    0 => enc.decision(states, tctx, 0)
    1 => {
      enc.decision(states, tctx, 1)
      enc.decision(states, 30, 0)
      enc.decision(states, 32, 0)
    }
    2 => {
      enc.decision(states, tctx, 1)
      enc.decision(states, 30, 0)
      enc.decision(states, 32, 1)
    }
    _ => {
      // kind 3: 27=1, 30=1, then the 4-bin suffix
      // `bits = (b31<<3) + (b32<<2) + (b32<<1) + b32` with
      // `bits < 8 -> bits + 3`: kind 3 is the all-zero suffix. No
      // continuation bin (that only follows bits >= 8 outside 13..15).
      enc.decision(states, tctx, 1)
      enc.decision(states, 30, 1)
      enc.decision(states, 31, 0)
      enc.decision(states, 32, 0)
      enc.decision(states, 32, 0)
      enc.decision(states, 32, 0)
    }
  }
  let (groups, _parts, _direct, _mb_bits) = h264_b_partitions(kind, [])
  // The plan's list 0 reference (list 1 keeps its single future reference,
  // index 0 by syntax, so list 1 never codes a ref_idx).
  let ref0 = match plan {
    BBi16(_, _, rf, _, _) => rf
    BL0x16(_, _, rf) => rf
    _ => 0
  }
  // Reference indices first, list 0's partitions then list 1's (the
  // decoder's ref loop; list 1's active count is one, so nothing there).
  // The mirror already carries the committed references — the context
  // derivation reads exactly the neighbours the decoder sees.
  if mirror.ref_count0 > 1 {
    mirror.active_list = 0
    for part in groups {
      if (part.mask & 1) == 0 {
        continue
      }
      h264_cabac_put_ref(
        self,
        enc,
        states,
        mirror,
        mb_idx,
        mb_x,
        mb_y,
        part.x,
        part.y,
        ref0,
        mirror.ref_count0,
      )
    }
  }
  for list in 0..<2 {
    mirror.active_list = list
    let refi = if list == 0 { ref0 } else { 0 }
    for part in groups {
      if (part.mask & (1 << list)) == 0 {
        continue
      }
      let (pmvx, pmvy) = h264_pred_motion(
        mirror,
        mb_idx,
        mb_x,
        mb_y,
        part.x,
        part.y,
        part.w,
        refi,
      )
      let (mvx, mvy) = match plan {
        BBi16(a, b, _, c, d) => if list == 0 { (a, b) } else { (c, d) }
        BL0x16(a, b, _) => (a, b)
        BL1x16(a, b) => (a, b)
        _ => (0, 0)
      }
      let (lamvd0, lamvd1) = h264_mvd_fetch(
        mirror,
        mb_idx,
        mb_x,
        mb_y,
        part.x - 1,
        part.y,
      )
      let (tamvd0, tamvd1) = h264_mvd_fetch(
        mirror,
        mb_idx,
        mb_x,
        mb_y,
        part.x,
        part.y - 1,
      )
      // The mvd contexts are per-COMPONENT (x 40.., y 47..) shared by both
      // lists; `h264_mvd_fetch` reads the active list's mvd mirror.
      let _ = h264_cabacw_mvd_one(enc, states, 40, lamvd0 + tamvd0, mvx - pmvx)
      let _ = h264_cabacw_mvd_one(enc, states, 47, lamvd1 + tamvd1, mvy - pmvy)
    }
  }
  mirror.active_list = 0
  // `dct8x8_allowed` mirrors the decoder (`h264_b_mb.mbt`): direct
  // macroblocks only read the flag under direct_8x8_inference.
  self.write_b_residual_tail_cabac(
    mirror,
    enc,
    states,
    mb_idx,
    mb_x,
    mb_y,
    coded,
    mirror.direct_8x8 || kind != 0,
  )
}

///|
/// The CABAC inter residual tail shared by every B macroblock kind: the
/// cbp bins, `mb_qp_delta`, cbp-gated 4x4 luma and the chroma residual.
fn H264PEncoder::write_b_residual_tail_cabac(
  self : H264PEncoder,
  mirror : H264DecCtx,
  enc : H264CabacEnc,
  states : Array[Int32],
  mb_idx : Int32,
  mb_x : Int32,
  mb_y : Int32,
  coded : H264PMbCode,
  dct8_allowed : Bool,
) -> Unit {
  let info = mirror.infos[mb_idx]
  let cbp = coded.luma_cbp | (coded.chroma_c_cbp << 4)
  h264_cabacw_cbp(
    enc,
    states,
    mirror,
    mb_idx,
    mb_x,
    mb_y,
    cbp,
    self.pps.chroma_format != 3,
  )
  info.cbp_all = cbp
  if self.dct8x8 && dct8_allowed && (cbp & 15) != 0 {
    // Emit the selected transform only when the partition allows it.
    enc.decision(
      states,
      399 + h264_neighbor_transform_size(mirror, mb_idx, mb_x, mb_y),
      if coded.dct8 {
        1
      } else {
        0
      },
    )
  }
  // An absent flag (zero CBP) contributes zero to ctx-399 neighbours.
  info.transform_8x8 = coded.dct8 && (cbp & 15) != 0
  if cbp != 0 {
    h264_cabacw_dqp(enc, states, mirror, self.mb_dqp)
    if self.mb_dqp != 0 {
      self.stats.dqp_mbs += 1
    }
  } else {
    mirror.last_qscale_diff = 0
  }
  for p in 0..<(if self.pps.chroma_format == 3 { 3 } else { 1 }) {
    for i8 = 0; i8 < 4; i8 = i8 + 1 {
      if (coded.luma_cbp & (1 << i8)) != 0 {
        if coded.dct8 {
          // §422e: 4:2:0/4:2:2 keep the 8x8 levels in `luma8_store` (one
          // luma plane, cat 5); 4:4:4 in `planes_444` (cats 5/9/13).
          let store = if self.pps.chroma_format == 3 {
            coded.planes_444
          } else {
            coded.luma8_store
          }
          let view = scan8_view_at(store, 4 * p + i8, h264_zigzag_scan8x8)
          h264_cabacw_residual(
            enc,
            states,
            mirror,
            mb_idx,
            mb_x,
            mb_y,
            if p == 0 {
              5
            } else if p == 1 {
              9
            } else {
              13
            },
            16 * p + 4 * i8,
            view,
            64,
            false,
          )
          continue
        }
        for i4 = 0; i4 < 4; i4 = i4 + 1 {
          let i = i8 * 4 + i4
          let store = if self.pps.chroma_format == 3 {
            coded.planes_444
          } else {
            coded.luma_store
          }
          let view = scan_view_at(store, 16 * p + i, h264_zigzag_scan_t, 0, 16)
          h264_cabacw_residual(
            enc,
            states,
            mirror,
            mb_idx,
            mb_x,
            mb_y,
            if p == 0 {
              2
            } else if p == 1 {
              8
            } else {
              12
            },
            16 * p + i,
            view,
            16,
            false,
          )
        }
      }
    }
  }
  if coded.chroma_c_cbp != 0 {
    for c = 0; c < 2; c = c + 1 {
      let dc_n = mirror.chroma_format * 4
      if dc_n == 8 {
        let dc8 : Array[Int32] = Array::make(8, 0)
        for k = 0; k < 8; k = k + 1 {
          dc8[k] = coded.chroma_dc_store[c][k]
        }
        h264_cabacw_residual(
          enc,
          states,
          mirror,
          mb_idx,
          mb_x,
          mb_y,
          3,
          49 + c,
          dc8,
          8,
          true,
        )
      } else {
        let dc4 : Array[Int32] = [
          coded.chroma_dc_store[c][0],
          coded.chroma_dc_store[c][1],
          coded.chroma_dc_store[c][2],
          coded.chroma_dc_store[c][3],
        ]
        h264_cabacw_residual(
          enc,
          states,
          mirror,
          mb_idx,
          mb_x,
          mb_y,
          3,
          49 + c,
          dc4,
          4,
          true,
        )
      }
    }
  }
  if coded.chroma_c_cbp == 2 {
    for c = 0; c < 2; c = c + 1 {
      for i = 0; i < 4 * mirror.chroma_format; i = i + 1 {
        let view = scan_view_at(
          coded.chroma_ac_store[c],
          i,
          h264_zigzag_scan_t,
          1,
          15,
        )
        h264_cabacw_residual(
          enc,
          states,
          mirror,
          mb_idx,
          mb_x,
          mb_y,
          4,
          16 + 16 * c + i,
          view,
          15,
          false,
        )
      }
    }
  }
}

///|
/// The CABAC mb_type bins of a sub-partitioned B macroblock: through the
/// `30 = 1` branch, the four suffix bins (31, 32, 32, 32) carry
/// `kind - 3` for kinds 3..10, 14 for kind 11 (B_L0_8x16's (L1, L0)), 15
/// for kind 22 (B_8x8) and `(kind + 4) >> 1` plus a fifth continuation
/// bin for kinds 12..21 — the decoder's `(bits << 1) + bin - 4` escape.
fn h264_cabacw_b_parts_type(
  enc : H264CabacEnc,
  states : Array[Int32],
  tctx : Int32,
  kind : Int32,
) -> Unit {
  enc.decision(states, tctx, 1)
  enc.decision(states, 30, 1)
  let (bits, extra) = if kind <= 10 {
    (kind - 3, -1)
  } else if kind == 11 {
    (14, -1)
  } else if kind == 22 {
    (15, -1)
  } else {
    ((kind + 4) >> 1, (kind + 4) & 1)
  }
  enc.decision(states, 31, (bits >> 3) & 1)
  enc.decision(states, 32, (bits >> 2) & 1)
  enc.decision(states, 32, (bits >> 1) & 1)
  enc.decision(states, 32, bits & 1)
  if extra >= 0 {
    enc.decision(states, 32, extra)
  }
}

///|
/// The CABAC sub-macroblock-type bins of a B_8x8 partition, the encoder
/// twin of `h264_b_sub_type`'s read tree (contexts 36/37/38/39).
fn h264_cabacw_b_sub_type(
  enc : H264CabacEnc,
  states : Array[Int32],
  s : Int32,
) -> Unit {
  if s == 0 {
    enc.decision(states, 36, 0)
    return
  }
  enc.decision(states, 36, 1)
  if s <= 2 {
    enc.decision(states, 37, 0)
    enc.decision(states, 39, s - 1)
    return
  }
  enc.decision(states, 37, 1)
  if s <= 6 {
    // kind 3, then `3 + 2 * b1 + b2` over two further 39 bins.
    enc.decision(states, 38, 0)
    let v = s - 3
    enc.decision(states, 39, (v >> 1) & 1)
    enc.decision(states, 39, v & 1)
    return
  }
  enc.decision(states, 38, 1)
  if s <= 10 {
    // kind 7, then `7 + 2 * b1 + b2` over two further 39 bins.
    enc.decision(states, 39, 0)
    let v = s - 7
    enc.decision(states, 39, (v >> 1) & 1)
    enc.decision(states, 39, v & 1)
    return
  }
  // `11 + b` over the second 39 bin.
  enc.decision(states, 39, 1)
  enc.decision(states, 39, s - 11)
}

///|
/// Write one sub-partitioned B macroblock's CABAC syntax (kinds 4..22):
/// the mb_type and sub-macroblock-type bins, then the per-list partition
/// mvds emitted while REPLAYING the decoder's CABAC read order on a fresh
/// mirror slot (direct groups' spatial motion, the two-partition kinds'
/// reference write-backs, per-group reference preambles for B_8x8, each
/// mvd against the decoder's predictor and its `amvd` context from the
/// mirror's mvd cells) with the write-back the decoder performs after
/// reading it.
fn H264PEncoder::write_b_mb_parts_syntax_cabac(
  self : H264PEncoder,
  mirror : H264DecCtx,
  enc : H264CabacEnc,
  states : Array[Int32],
  mb_x : Int32,
  mb_y : Int32,
  plan : H264BPlan,
  coded : H264PMbCode,
) -> Unit {
  let mb_idx = mb_y * self.mb_width + mb_x
  let (kind, subs, mvs, refs) = match plan {
    BParts(k, s, m, rf) => (k, s, m, rf)
    _ => abort("h264 enc b: parts cabac on a 16x16 plan")
  }
  let info = mirror.infos[mb_idx]
  h264_b_slot_reset(mirror, mb_idx)
  let (groups, parts, direct, mb_bits) = h264_b_partitions(kind, subs)
  info.mb_type_bits = mb_bits
  if direct.any(fn(value) { value }) {
    match h264_b_direct(mirror, mb_idx, direct) {
      Ok(_) => ()
      Err(e) => abort("h264 enc b: parts cabac direct failed: \{e}")
    }
  }
  if kind == 22 {
    for block in [2, 10] {
      info.ref_idx[block] = -2
      info.ref_idx1[block] = -2
    }
  }
  // Kind 22's per-group list 0 reference (the first walk-ordered list 0
  // entry of each group).
  let group_refs : Array[Int32] = [0, 0, 0, 0]
  if kind == 22 {
    let mut mi = 0
    for part in parts {
      if (part.mask & 1) != 0 {
        group_refs[part.group] = refs[mi]
      }
      if (part.mask & 3) != 0 {
        mi = mi + 1
      }
    }
  }
  h264_cabacw_b_parts_type(
    enc,
    states,
    h264_cabacw_b_type_ctx(mirror, mb_idx),
    kind,
  )
  if kind == 22 {
    for s in subs {
      h264_cabacw_b_sub_type(enc, states, s)
    }
  }
  // References, list 0's partitions then list 1's (the decoder's ref
  // loop): list 0 codes a ref_idx per partition when more than one
  // reference is active; list 1 keeps its single future reference. For
  // B_8x8 the CABAC decoder's per-group cache dance writes the read
  // reference into three of the group's four cells (the top-left stays
  // hidden until the group's motion pass) — replicated for exactness.
  if kind < 22 {
    let mut mi = 0
    for list in 0..<2 {
      mirror.active_list = list
      for part in groups {
        if (part.mask & (1 << list)) == 0 {
          continue
        }
        let refi = if list == 0 { refs[mi] } else { 0 }
        if list == 0 && mirror.ref_count0 > 1 {
          h264_cabac_put_ref(
            self,
            enc,
            states,
            mirror,
            mb_idx,
            mb_x,
            mb_y,
            part.x,
            part.y,
            refi,
            mirror.ref_count0,
          )
        }
        h264_write_back_ref(
          mirror,
          mb_idx,
          part.x,
          part.y,
          part.w,
          part.h,
          refi,
        )
        if list == 0 {
          mi = mi + 1
        }
      }
    }
  } else {
    mirror.active_list = 0
    for part in groups {
      if (part.mask & 1) == 0 {
        continue
      }
      let refi = group_refs[part.group]
      if mirror.ref_count0 > 1 {
        h264_cabac_put_ref(
          self,
          enc,
          states,
          mirror,
          mb_idx,
          mb_x,
          mb_y,
          part.x,
          part.y,
          refi,
          mirror.ref_count0,
        )
      }
      h264_write_back_ref(mirror, mb_idx, part.x + 1, part.y, 1, 1, refi)
      h264_write_back_ref(mirror, mb_idx, part.x, part.y + 1, 2, 1, refi)
    }
    for part in groups {
      if (part.mask & 2) == 0 {
        continue
      }
      h264_write_back_ref(mirror, mb_idx, part.x + 1, part.y, 1, 1, 0)
      h264_write_back_ref(mirror, mb_idx, part.x, part.y + 1, 2, 1, 0)
    }
  }
  h264_b_mvd_walk(
    mirror,
    mb_idx,
    mb_x,
    mb_y,
    kind,
    parts,
    direct,
    refs,
    group_refs,
    (part, mi, pmvx, pmvy, refi) => {
      let (mvx, mvy) = mvs[mi]
      let (lamvd0, lamvd1) = h264_mvd_fetch(
        mirror,
        mb_idx,
        mb_x,
        mb_y,
        part.x - 1,
        part.y,
      )
      let (tamvd0, tamvd1) = h264_mvd_fetch(
        mirror,
        mb_idx,
        mb_x,
        mb_y,
        part.x,
        part.y - 1,
      )
      // The mvd contexts are per-COMPONENT (x 40.., y 47..) shared by both
      // lists; `h264_mvd_fetch` reads the active list's mvd mirror.
      let _ = h264_cabacw_mvd_one(enc, states, 40, lamvd0 + tamvd0, mvx - pmvx)
      let _ = h264_cabacw_mvd_one(enc, states, 47, lamvd1 + tamvd1, mvy - pmvy)
      h264_write_back_part(
        mirror,
        mb_idx,
        part.x,
        part.y,
        part.w,
        part.h,
        mvx,
        mvy,
        refi,
        (mvx - pmvx).abs().min(70),
        (mvy - pmvy).abs().min(70),
      )
    },
  )
  self.write_b_residual_tail_cabac(
    mirror,
    enc,
    states,
    mb_idx,
    mb_x,
    mb_y,
    coded,
    parts.all(fn(part) { part.w >= 2 && part.h >= 2 }) &&
    (mirror.direct_8x8 || !direct.any(fn(value) { value })),
  )
}

///|
/// Write one Intra16x16 B macroblock's CABAC syntax (`intra_in_b`): the
/// B mb_type tree lands on the suffix `bits = 13` (bins 31/32/32/32 =
/// 1/1/0/1), which the decoder routes into
/// `h264_cabac_intra_mb_type(ctx_base 32, intra_slice 0)` and adds 23 —
/// so the I16 mode field follows as the intra tree's b0..b4 at contexts
/// 33/34/34/35/35 with a terminate bin rejecting Intra_PCM. The chroma
/// tree, the unconditional `mb_qp_delta` bin and the residual categories
/// are the I-slice ones.
fn H264PEncoder::write_b_mb_i16_syntax_cabac(
  self : H264PEncoder,
  mirror : H264DecCtx,
  enc : H264CabacEnc,
  states : Array[Int32],
  mb_x : Int32,
  mb_y : Int32,
  plan : H264BPlan,
  coded : H264PMbCode,
) -> Unit {
  let mb_idx = mb_y * self.mb_width + mb_x
  let (sig, chroma_mode) = match plan {
    BI16(s, _, c) => (s, c)
    _ => abort("h264 enc b: i16 cabac on a non-I16 plan")
  }
  let info = mirror.infos[mb_idx]
  info.mb_type_bits = h264_mb_type_intra16x16
  info.intra4x4 = false
  // I16 codes no transform-size flag. Clear any 8x8 candidate left in the
  // mirror, matching the decoder's per-MB reset before the shared filter.
  info.transform_8x8 = false
  info.chroma_mode = chroma_mode
  info.cbp_all = coded.luma_cbp | (coded.chroma_c_cbp << 4)
  let tctx = h264_cabacw_b_type_ctx(mirror, mb_idx)
  // bits = 13 selects the intra branch of the B mb_type tree.
  enc.decision(states, tctx, 1)
  enc.decision(states, 30, 1)
  enc.decision(states, 31, 1)
  enc.decision(states, 32, 1)
  enc.decision(states, 32, 0)
  enc.decision(states, 32, 1)
  // The intra tree at ctx_base 32: I_NxN bin, the PCM terminate, then the
  // I16x16 mode field.
  enc.decision(states, 32, 1)
  enc.terminate(0)
  let spec_mode = match sig {
    0 => 2 // DC
    1 => 1 // H
    2 => 0 // V
    _ => 3 // Plane
  }
  let group = if coded.luma_cbp != 0 {
    3 + coded.chroma_c_cbp
  } else {
    coded.chroma_c_cbp
  }
  let v = group * 4 + spec_mode // intra mb_type - 1
  let b0 = if v >= 12 { 1 } else { 0 }
  let rem = v / 4 - 3 * b0
  let b1 = if rem >= 1 { 1 } else { 0 }
  let b2 = if rem == 2 { 1 } else { 0 }
  let b3 = (spec_mode >> 1) & 1
  let b4 = spec_mode & 1
  enc.decision(states, 33, b0)
  enc.decision(states, 34, b1)
  if b1 == 1 {
    enc.decision(states, 34, b2)
  }
  enc.decision(states, 35, b3)
  enc.decision(states, 35, b4)
  mirror.cur_mb_is_intra = true
  // Chroma prediction mode tree (identical to the I-slice writer).
  if self.pps.chroma_format != 3 {
    let mut cc = 0
    if h264_has_left(mirror, mb_idx) &&
      mirror.infos[mb_idx - 1].chroma_mode != 0 {
      cc = cc + 1
    }
    if h264_has_top(mirror, mb_idx) &&
      mirror.infos[h264_top_index(mirror, mb_idx)].chroma_mode != 0 {
      cc = cc + 1
    }
    if chroma_mode == 0 {
      enc.decision(states, 64 + cc, 0)
    } else {
      enc.decision(states, 64 + cc, 1)
      if chroma_mode == 1 {
        enc.decision(states, 67, 0)
      } else {
        enc.decision(states, 67, 1)
        enc.decision(states, 67, if chroma_mode == 2 { 0 } else { 1 })
      }
    }
  }
  // I16x16 derives cbp from the mb_type group (no cbp bins); the dqp
  // bin is unconditional on the read side (`cbp != 0 || is_i16x16`).
  h264_cabacw_dqp(enc, states, mirror, self.mb_dqp)
  if self.mb_dqp != 0 {
    self.stats.dqp_mbs += 1
  }
  for p in 0..<(if self.pps.chroma_format == 3 { 3 } else { 1 }) {
    let dc_view = scan_view_at(
      coded.luma_dc_store,
      p,
      h264_zigzag_scan_t,
      0,
      16,
    )
    h264_cabacw_residual(
      enc,
      states,
      mirror,
      mb_idx,
      mb_x,
      mb_y,
      if p == 0 {
        0
      } else if p == 1 {
        6
      } else {
        10
      },
      48 + p,
      dc_view,
      16,
      true,
    )
    if coded.luma_cbp != 0 {
      for i = 0; i < 16; i = i + 1 {
        let store = if self.pps.chroma_format == 3 {
          coded.planes_444
        } else {
          coded.luma_store
        }
        let view = scan_view_at(store, 16 * p + i, h264_zigzag_scan_t, 1, 15)
        h264_cabacw_residual(
          enc,
          states,
          mirror,
          mb_idx,
          mb_x,
          mb_y,
          if p == 0 {
            1
          } else if p == 1 {
            7
          } else {
            11
          },
          16 * p + i,
          view,
          15,
          false,
        )
      }
    }
  }
  if coded.chroma_c_cbp != 0 {
    for c = 0; c < 2; c = c + 1 {
      let dc_n = mirror.chroma_format * 4
      if dc_n == 8 {
        let dc8 : Array[Int32] = Array::make(8, 0)
        for k = 0; k < 8; k = k + 1 {
          dc8[k] = coded.chroma_dc_store[c][k]
        }
        h264_cabacw_residual(
          enc,
          states,
          mirror,
          mb_idx,
          mb_x,
          mb_y,
          3,
          49 + c,
          dc8,
          8,
          true,
        )
      } else {
        let dc4 : Array[Int32] = [
          coded.chroma_dc_store[c][0],
          coded.chroma_dc_store[c][1],
          coded.chroma_dc_store[c][2],
          coded.chroma_dc_store[c][3],
        ]
        h264_cabacw_residual(
          enc,
          states,
          mirror,
          mb_idx,
          mb_x,
          mb_y,
          3,
          49 + c,
          dc4,
          4,
          true,
        )
      }
    }
  }
  if coded.chroma_c_cbp == 2 {
    for c = 0; c < 2; c = c + 1 {
      for i = 0; i < 4 * mirror.chroma_format; i = i + 1 {
        let view = scan_view_at(
          coded.chroma_ac_store[c],
          i,
          h264_zigzag_scan_t,
          1,
          15,
        )
        h264_cabacw_residual(
          enc,
          states,
          mirror,
          mb_idx,
          mb_x,
          mb_y,
          4,
          16 + 16 * c + i,
          view,
          15,
          false,
        )
      }
    }
  }
}

///|
/// Write one Intra 8x8 B macroblock's CABAC syntax (the `dct8x8` opt-in):
/// the B mb_type tree lands on the suffix `bits = 13` and the intra tree's
/// FIRST bin selects I_NxN — then `transform_size_8x8_flag = 1` (the
/// decoder reads the flag unconditionally on the I_NxN branch once the
/// PPS enables the mode, ctx 399 + the 8x8DCT neighbour count), the four
/// differentially-coded `pred8x8l` modes (ctx 68/69 through the decoder's
/// own `h264_pred_intra_mode`), the chroma tree, the intra cbp bins, the
/// cbp-gated `mb_qp_delta` and the I-slice residual categories (luma
/// cat 5, shared chroma writer).
fn H264PEncoder::write_b_mb_i8_syntax_cabac(
  self : H264PEncoder,
  mirror : H264DecCtx,
  enc : H264CabacEnc,
  states : Array[Int32],
  mb_x : Int32,
  mb_y : Int32,
  plan : H264BPlan,
  coded : H264PMbCode,
) -> Unit {
  let mb_idx = mb_y * self.mb_width + mb_x
  let (raw_modes, chroma_mode) = match plan {
    BI8(m, c) => (m, c)
    _ => abort("h264 enc b: i8 cabac on a non-I8 plan")
  }
  let info = mirror.infos[mb_idx]
  info.mb_type_bits = h264_mb_type_intra4x4
  info.intra4x4 = true
  // The mirror bit is set only AFTER the ctx-399 derivation below, so the
  // neighbour count matches the decoder's per-MB bit lifecycle.
  info.chroma_mode = chroma_mode
  info.cbp_all = coded.luma_cbp | (coded.chroma_c_cbp << 4)
  let tctx = h264_cabacw_b_type_ctx(mirror, mb_idx)
  // bits = 13 selects the intra branch of the B mb_type tree.
  enc.decision(states, tctx, 1)
  enc.decision(states, 30, 1)
  enc.decision(states, 31, 1)
  enc.decision(states, 32, 1)
  enc.decision(states, 32, 0)
  enc.decision(states, 32, 1)
  // The intra tree's first bin: 0 is I_NxN (kind 23).
  enc.decision(states, 32, 0)
  mirror.cur_mb_is_intra = true
  // transform_size_8x8_flag: read unconditionally on the I_NxN branch
  // once the PPS enables the mode. The decoder gates the bin on
  // pps.transform_8x8_mode, so the writer must use the same gate.
  if self.dct8x8 {
    enc.decision(
      states,
      399 + h264_neighbor_transform_size(mirror, mb_idx, mb_x, mb_y),
      1,
    )
  }
  info.transform_8x8 = true
  // One prediction mode per 8x8 block on the 2x2-replicated grid.
  let cur : Array[Int32] = Array::make(16, 0)
  for k = 0; k < 4; k = k + 1 {
    for dy in 0..<2 {
      for dx in 0..<2 {
        cur[(k / 2 * 2 + dy) * 4 + k % 2 * 2 + dx] = raw_modes[k]
      }
    }
  }
  for k = 0; k < 4; k = k + 1 {
    let predicted = h264_pred_intra_mode(
      mirror,
      mb_idx,
      mb_x,
      mb_y,
      k % 2 * 2,
      k / 2 * 2,
      cur,
    )
    let mode = raw_modes[k]
    if mode == predicted {
      enc.decision(states, 68, 1)
    } else {
      enc.decision(states, 68, 0)
      let rem = if mode > predicted { mode - 1 } else { mode }
      enc.decision(states, 69, rem & 1)
      enc.decision(states, 69, (rem >> 1) & 1)
      enc.decision(states, 69, (rem >> 2) & 1)
    }
  }
  if self.pps.chroma_format != 3 {
    let mut cc = 0
    if h264_has_left(mirror, mb_idx) &&
      mirror.infos[mb_idx - 1].chroma_mode != 0 {
      cc = cc + 1
    }
    if h264_has_top(mirror, mb_idx) &&
      mirror.infos[h264_top_index(mirror, mb_idx)].chroma_mode != 0 {
      cc = cc + 1
    }
    if chroma_mode == 0 {
      enc.decision(states, 64 + cc, 0)
    } else {
      enc.decision(states, 64 + cc, 1)
      if chroma_mode == 1 {
        enc.decision(states, 67, 0)
      } else {
        enc.decision(states, 67, 1)
        enc.decision(states, 67, if chroma_mode == 2 { 0 } else { 1 })
      }
    }
  }
  let cbp = coded.luma_cbp | (coded.chroma_c_cbp << 4)
  h264_cabacw_cbp(
    enc,
    states,
    mirror,
    mb_idx,
    mb_x,
    mb_y,
    cbp,
    self.pps.chroma_format != 3,
  )
  if cbp != 0 {
    h264_cabacw_dqp(enc, states, mirror, self.mb_dqp)
    if self.mb_dqp != 0 {
      self.stats.dqp_mbs += 1
    }
  } else {
    mirror.last_qscale_diff = 0
  }
  for p in 0..<(if self.pps.chroma_format == 3 { 3 } else { 1 }) {
    for i8 = 0; i8 < 4; i8 = i8 + 1 {
      if (coded.luma_cbp & (1 << i8)) != 0 {
        let store = if self.pps.chroma_format == 3 {
          coded.planes_444
        } else {
          coded.luma8_store
        }
        let view = scan8_view_at(store, 4 * p + i8, h264_zigzag_scan8x8)
        h264_cabacw_residual(
          enc,
          states,
          mirror,
          mb_idx,
          mb_x,
          mb_y,
          if p == 0 {
            5
          } else if p == 1 {
            9
          } else {
            13
          },
          16 * p + 4 * i8,
          view,
          64,
          false,
        )
      }
    }
  }
  h264_cabacw_chroma(enc, states, mirror, mb_idx, mb_x, mb_y, coded)
  for g = 0; g < 16; g = g + 1 {
    info.modes[g] = cur[g]
  }
}

///|
/// Write one Intra_NxN (4x4) B macroblock's CABAC syntax
/// (`intra4x4_in_b`): the B mb_type tree lands on the suffix `bits = 13`
/// and the intra tree's FIRST bin selects I_NxN (mb_type 0, the +23
/// offset applied by the decoder) — no terminate or mode field follows.
/// Then the sixteen differentially-coded prediction modes (ctx 68/69 via
/// the decoder's own `h264_pred_intra_mode`), the chroma tree, the intra
/// cbp bins, the cbp-gated `mb_qp_delta` and the residual categories of
/// the I slices (luma cat 2, shared chroma writer).
fn H264PEncoder::write_b_mb_i4_syntax_cabac(
  self : H264PEncoder,
  mirror : H264DecCtx,
  enc : H264CabacEnc,
  states : Array[Int32],
  mb_x : Int32,
  mb_y : Int32,
  plan : H264BPlan,
  coded : H264PMbCode,
) -> Unit {
  let mb_idx = mb_y * self.mb_width + mb_x
  let (raw_modes, chroma_mode) = match plan {
    BI4(m, c) => (m, c)
    _ => abort("h264 enc b: i4 cabac on a non-I4 plan")
  }
  let info = mirror.infos[mb_idx]
  info.mb_type_bits = h264_mb_type_intra4x4
  info.intra4x4 = true
  info.chroma_mode = chroma_mode
  info.cbp_all = coded.luma_cbp | (coded.chroma_c_cbp << 4)
  let tctx = h264_cabacw_b_type_ctx(mirror, mb_idx)
  // bits = 13 selects the intra branch of the B mb_type tree.
  enc.decision(states, tctx, 1)
  enc.decision(states, 30, 1)
  enc.decision(states, 31, 1)
  enc.decision(states, 32, 1)
  enc.decision(states, 32, 0)
  enc.decision(states, 32, 1)
  // The intra tree's first bin: 0 is I_NxN (kind 23).
  enc.decision(states, 32, 0)
  mirror.cur_mb_is_intra = true
  // transform_size_8x8_flag: the I_NxN branch reads this bin
  // unconditionally once the PPS enables 8x8DCT (ctx 399 + the 8x8DCT
  // neighbour count). The I4x4 form signals 0.
  if self.dct8x8 {
    enc.decision(
      states,
      399 + h264_neighbor_transform_size(mirror, mb_idx, mb_x, mb_y),
      0,
    )
  }
  info.transform_8x8 = false
  for i = 0; i < 16; i = i + 1 {
    let gx = h264_luma_block_x[i]
    let gy = h264_luma_block_y[i]
    let g = gy * 4 + gx
    let predicted = h264_pred_intra_mode(
      mirror, mb_idx, mb_x, mb_y, gx, gy, raw_modes,
    )
    let mode = raw_modes[g]
    if mode == predicted {
      enc.decision(states, 68, 1)
    } else {
      enc.decision(states, 68, 0)
      let rem = if mode > predicted { mode - 1 } else { mode }
      enc.decision(states, 69, rem & 1)
      enc.decision(states, 69, (rem >> 1) & 1)
      enc.decision(states, 69, (rem >> 2) & 1)
    }
  }
  if self.pps.chroma_format != 3 {
    let mut cc = 0
    if h264_has_left(mirror, mb_idx) &&
      mirror.infos[mb_idx - 1].chroma_mode != 0 {
      cc = cc + 1
    }
    if h264_has_top(mirror, mb_idx) &&
      mirror.infos[h264_top_index(mirror, mb_idx)].chroma_mode != 0 {
      cc = cc + 1
    }
    if chroma_mode == 0 {
      enc.decision(states, 64 + cc, 0)
    } else {
      enc.decision(states, 64 + cc, 1)
      if chroma_mode == 1 {
        enc.decision(states, 67, 0)
      } else {
        enc.decision(states, 67, 1)
        enc.decision(states, 67, if chroma_mode == 2 { 0 } else { 1 })
      }
    }
  }
  let cbp = coded.luma_cbp | (coded.chroma_c_cbp << 4)
  h264_cabacw_cbp(
    enc,
    states,
    mirror,
    mb_idx,
    mb_x,
    mb_y,
    cbp,
    self.pps.chroma_format != 3,
  )
  if cbp != 0 {
    h264_cabacw_dqp(enc, states, mirror, self.mb_dqp)
    if self.mb_dqp != 0 {
      self.stats.dqp_mbs += 1
    }
  } else {
    mirror.last_qscale_diff = 0
  }
  for p in 0..<(if self.pps.chroma_format == 3 { 3 } else { 1 }) {
    for i8 = 0; i8 < 4; i8 = i8 + 1 {
      if (coded.luma_cbp & (1 << i8)) != 0 {
        for i4 = 0; i4 < 4; i4 = i4 + 1 {
          let i = i8 * 4 + i4
          let store = if self.pps.chroma_format == 3 {
            coded.planes_444
          } else {
            coded.luma_store
          }
          let view = scan_view_at(store, 16 * p + i, h264_zigzag_scan_t, 0, 16)
          h264_cabacw_residual(
            enc,
            states,
            mirror,
            mb_idx,
            mb_x,
            mb_y,
            if p == 0 {
              2
            } else if p == 1 {
              8
            } else {
              12
            },
            16 * p + i,
            view,
            16,
            false,
          )
        }
      }
    }
  }
  h264_cabacw_chroma(enc, states, mirror, mb_idx, mb_x, mb_y, coded)
  for g = 0; g < 16; g = g + 1 {
    info.modes[g] = raw_modes[g]
  }
}

///|
/// Encode one B picture with CABAC entropy: the B-slice header (spatial
/// direct, both lists unmodified, cabac_init_idc 0, non-reference), the
/// same mode decisions as the CAVLC encoder (`decide_b_mb`), and every
/// syntax bin driven from the decoder-context mirror.
fn H264PEncoder::encode_b_frame_cabac(
  self : H264PEncoder,
  mirror : H264DecCtx,
  fut_y : Array[Int32],
  frame_num : Int32,
  poc_lsb : Int32,
  aq : Bool,
) -> Result[Bytes, String] {
  // `§434`: fit/install the B weights before writing the header.
  if self.p.weightp_b {
    self.fit_b_weights(mirror)
  }
  for k = 0; k < self.states.length(); k = k + 1 {
    let st = self.states[k]
    for i = 0; i < 32; i = i + 1 {
      st.mv[i] = 0
    }
    for i = 0; i < 16; i = i + 1 {
      st.ref_idx[i] = -2
    }
    st.intra = false
    st.has_data = false
  }
  let enc = h264_cabac_enc_new()
  let states = ff_h264_init_cabac_states(self.p.qp, 8, 1, 0)
  if self.cabac_rd {
    self.price_enc = Some(enc)
    self.price_states = Some(states)
  }
  // Slice header.
  let r = H264Rbsp::new()
  r.put_ue(0) // first_mb_in_slice
  r.put_ue(6) // slice_type: B (all slices)
  r.put_ue(0) // pic_parameter_set_id
  r.put(frame_num & 15, 4) // frame_num
  r.put(poc_lsb & 15, 4) // pic_order_cnt_lsb
  r.put_bit(1) // direct_spatial_mv_pred_flag
  self.put_active_refs_b(r, mirror.ref_count0)
  r.put_bit(0) // ref_pic_list_modification_flag_l0
  r.put_bit(0) // ref_pic_list_modification_flag_l1
  // `§434`: explicit B weights — both lists' `pred_weight_table()`.
  if self.pps.weighted_bipred_idc == 1 {
    h264_enc_put_bwt(r, self.pwt, nrefs0=mirror.ref_count0)
  }
  // nal_ref_idc == 0: no dec_ref_pic_marking.
  r.put_ue(0) // cabac_init_idc
  r.put_se(self.p.qp - self.base_qp) // slice_qp_delta
  // `§433`: slice-level deblocking syntax when the PPS opted in.
  if self.pps.deblocking_filter_parameters_present != 0 {
    r.put_ue(0) // disable_deblocking_filter_idc
    r.put_se(self.p.deblock_alpha) // slice_alpha_c0_offset_div2
    r.put_se(self.p.deblock_beta) // slice_beta_offset_div2
  }
  while r.bw.nbits != 0 {
    r.put_bit(1) // cabac_alignment_one_bit
  }
  let header = r.finish_raw_of()
  let n_mbs = self.mb_width * self.mb_height
  let mut mb = 0
  for mb_y = 0; mb_y < self.mb_height; mb_y = mb_y + 1 {
    for mb_x = 0; mb_x < self.mb_width; mb_x = mb_x + 1 {
      let mb_idx = mb_y * self.mb_width + mb_x
      self.mb_qp = self.p.qp
      self.mb_dqp = 0
      if aq {
        let adj = h264_aq_adj(
          self.aq_act[mb_idx],
          self.aq_avg,
          self.aq_strength,
        )
        let mut mq = self.p.qp + adj + h264_roi_off_at(self.roi_off, mb_idx)
        if mq < 0 {
          mq = 0
        }
        if mq > 51 {
          mq = 51
        }
        self.mb_qp = mq
        // `§412`: `mirror.qscale` is the extended slice QP.
        self.mb_dqp = self.p.qp_ext(mq) - mirror.qscale
        self.chroma_qp = h264_get_chroma_qp(
          self.pps,
          0,
          self.p.qp_ext(mq),
          bit_depth=self.p.bit_depth,
        )
      }
      // `h264_decode_mb` clears the per-MB transform flag before parsing
      // every macroblock; the mirror reuses the infos across the P and B
      // pictures of the sequence, so a P-picture 8x8DCT macroblock would
      // otherwise leak into this slice's ctx-399 neighbour derivation.
      // Same lifecycle for `chroma_mode`: the decoder builds fresh infos
      // per picture (inter macroblocks read as chroma DC), while this
      // mirror would carry the previous picture's intra chroma mode into
      // the next intra macroblock's ctx-64 neighbour derivation.
      mirror.infos[mb_idx].transform_8x8 = false
      mirror.infos[mb_idx].chroma_mode = 0
      match self.decide_b_mb(mirror, fut_y, mb_x, mb_y, self.mb_qp) {
        Ok((BSkip, _)) => {
          // CABAC has no skip RUN: one mb_skip_flag bin per macroblock.
          let sctx = h264_cabacw_b_skip_ctx(mirror, mb_idx)
          enc.decision(states, sctx, 1)
        }
        Ok((plan, coded)) => {
          let sctx = h264_cabacw_b_skip_ctx(mirror, mb_idx)
          enc.decision(states, sctx, 0)
          match coded {
            Some(c) => {
              // The decide-phase candidate trials (dry-run writes and the
              // RD pricing) can leave intra trial state on this MB's info
              // even when an inter plan won; re-clear right before the
              // real write so the intra writers' own values stay
              // authoritative and the ctx-64/ctx-399 neighbour
              // derivations match the decoder's fresh-info lifecycle.
              mirror.infos[mb_idx].chroma_mode = 0
              mirror.infos[mb_idx].transform_8x8 = false
              // `intra4x4` too: the decoder's most-probable-mode lookup
              // reads a neighbour's modes only when its `intra4x4` flag
              // is set (inter neighbours contribute DC); a leftover trial
              // flag makes the writer code rem-bits against a different
              // predicted mode than the decoder derives — the bins still
              // parse, but the decoded absolute modes (and therefore the
              // reconstruction) diverge.
              mirror.infos[mb_idx].intra4x4 = false
              self.write_b_mb_syntax_cabac(
                mirror, enc, states, mb_x, mb_y, plan, c,
              )
              // The CABAC writer maintains the decoder-context nz; re-seed
              // the persistent state for the next macroblock's nC reads.
              let info = mirror.infos[mb_idx]
              for i in 0..<48 {
                self.states[mb_idx].nz[i] = info.nz[i]
              }
            }
            None => ()
          }
        }
        Err(e) => return Err(e)
      }
      // h264_cabacw_dqp updates mirror.qscale only when syntax carries
      // mb_qp_delta, matching the decoder's effective per-MB QP.
      mirror.infos[mb_idx].qp = mirror.qscale
      mb = mb + 1
      enc.terminate(if mb == n_mbs { 1 } else { 0 })
    }
  }
  // `§423`: same as the CAVLC B path — the CABAC mirror is the deblock
  // source of truth.
  if self.deblock {
    h264_enc_deblock_picture(
      self.rec_y,
      self.rec_u,
      self.rec_v,
      self.ystride,
      self.cstride,
      self.mb_width,
      self.mb_height,
      mirror.infos,
      self.pps,
      self.p.bit_depth,
      alpha=self.p.deblock_alpha,
      beta=self.p.deblock_beta,
    )
  }
  Ok(h264_cabac_nal(header, enc.to_bytes(), 0, 1))
}

///|
/// Deep-copy a full plane (the reference hand-off between pictures).
fn h264_b_copy_plane(src : Array[Int32]) -> Array[Int32] {
  let out = Array::make(src.length(), 0)
  for i = 0; i < src.length(); i = i + 1 {
    out[i] = src[i]
  }
  out
}

///|
/// Decode-order AU index -> global display position. A zero GOP size is
/// one complete sequence; an unmatched odd position becomes a tail P.
fn h264_b_coding_order(n : Int32, gop_size~ : Int32 = 0) -> Array[Int32] {
  let order : Array[Int32] = []
  let mut start = 0
  while start < n {
    let end = if gop_size > 0 { start + (n - start).min(gop_size) } else { n }
    order.push(start)
    let mut pos = start + 1
    while pos < end {
      if pos + 1 < end {
        order.push(pos + 1)
      }
      order.push(pos)
      pos += 2
    }
    start = end
  }
  order
}

///|
/// The B-slice sequence core (shared by the CAVLC and CABAC public
/// entries; `cabac` selects the entropy of every picture). Coding order:
/// I, P2, B1, P4, B3, ... — every B picture is coded after its future
/// reference, frame reordering is carried by POC type 0 (`poc_lsb =
/// display*2 & 15`; the IDR codes 0), and a non-reference B shares the
/// frame_num of the reference picture that follows it. Returns the stream
/// in CODING order; decoders reorder to display order via the POC.
fn h264_encode_frames_b(
  frames : Array[(Bytes, Bytes, Bytes)],
  width~ : Int32,
  height~ : Int32,
  qp~ : Int32,
  level_idc~ : Int32,
  aq~ : Bool,
  aq_strength~ : Int32,
  aud~ : Bool,
  cabac~ : Bool,
  cabac_rd~ : Bool = false,
  /// Opt-in (`§395`): sub-partitioned B kinds 4..22 (16x8/8x16 and B_8x8
  /// with per-group sub decisions).
  b_parts~ : Bool = false,
  /// Opt-in (`§396`): Intra16x16 macroblocks inside the B slices.
  intra_in_b~ : Bool = false,
  /// Opt-in (`§397`): Intra_NxN (4x4) macroblocks inside the B slices.
  intra4x4_in_b~ : Bool = false,
  /// Opt-in (`§400`): High-profile 8x8DCT signalling — the IDR codes its
  /// Intra 8x8 macroblocks and the B slices gain the Intra 8x8 candidate;
  /// B inter macroblocks stay 4x4 with an explicit `transform_size_8x8_
  /// flag = 0` whenever the PPS enables the mode and the decoder reads it.
  dct8x8~ : Bool = false,
  /// Per-display-position QPs (the rate controls' lever). Empty, every
  /// picture codes at `qp` and the stream is byte-identical to the flat
  /// path; otherwise the IDR codes at `qps[0]` (also the PPS
  /// `pic_init_qp`), the picture at display position `f` at `qps[f]`.
  qps~ : Array[Int32] = [],
  /// VBV state (`§398`): when set, every access unit opens with a
  /// `pic_timing` SEI carrying the CPB removal delay.
  vbv~ : H264Vbv? = None,
  idr_cpb_delay~ : Int32 = 0,
  /// Per-access-unit filler NAL payloads (the VBV solver's schedule).
  fillers~ : Array[Int32] = [],
  recon~ : Array[Bytes],
  stats~ : H264EncStats,
  /// B-slice flags.
  weightp~ : Bool = false,
  /// `§434`: explicit weighted prediction in B slices (`weighted_bipred_idc
  /// = 1`, x264 `--weightp` with B frames). Off keeps B slices byte-identical.
  weightp_b~ : Bool = false,
  /// `§412`/`§419`: 8 (default), 9, 10, 12 or 14 bits (`yuv420p10le` frames above 8).
  bit_depth~ : Int32 = 8,
  /// Reference history depth for the P pictures and list 0 of the B
  /// pictures (`§418`): 1 keeps the single-reference streams bit-identical;
  /// above it the P pictures search the newest `multi_ref` references and
  /// each B picture's list 0 holds the past references (its future P keeps
  /// one history slot, so a B sees `multi_ref` past pictures once the
  /// history is full).
  multi_ref~ : Int32 = 1,
  /// `§420`: chroma format (see `h264_encode_frames`).
  chroma_format~ : Int32 = 1,
  /// `§432`: Cb/Cr chroma QP offset (see `h264_encode_frames`).
  chroma_qp_offset~ : Int32 = 0,
  /// `§423`: in-loop deblocking for every picture (IDR, P and B).
  deblock~ : Bool = false,
  deblock_alpha~ : Int32 = 0,
  deblock_beta~ : Int32 = 0,
  /// `§426`: sample aspect ratio for the SPS VUI (0/0 = unset).
  sar~ : (Int32, Int32) = (0, 0),
  /// `§427`: per-display-position side data (see `h264_encode_frames`).
  a53~ : Array[Bytes?] = [],
  sei_unregistered~ : Array[Bytes?] = [],
  /// §428: stereo frame packing layout written with the IDR
  /// (0 = off; an av_stereo3d_* value).
  stereo3d~ : Int32 = 0,
  /// `§429`: ROI map for every picture (see `h264_encode_frames`).
  roi~ : Array[H264Roi] = [],
  /// `§430`: per-display-position motion hints (see `h264_encode_frames`).
  hints~ : Array[H264VideoHint?] = [],
  /// `§431`: per-display-position type requests (`h264_pict_type_*`); empty
  /// or all-`Auto` reproduces the default schedule byte for byte.
  pict_types~ : Array[Int32] = [],
) -> Result[(Bytes, Array[Int32]), String] {
  if multi_ref < 1 || multi_ref > 16 {
    return Err("h264 enc: multi_ref must be in 1..=16")
  }
  if chroma_format < 1 || chroma_format > 3 {
    return Err("h264 enc: chroma_format must be 1, 2 or 3")
  }
  if chroma_qp_offset < -12 || chroma_qp_offset > 12 {
    return Err("h264 enc: chroma_qp_offset must be in -12..=12")
  }
  match h264_enc_deblock_offsets_ok(deblock, deblock_alpha, deblock_beta) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let n = frames.length()
  if !h264_enc_bit_depth_ok(bit_depth) {
    return Err(
      "h264 enc: unsupported bit depth \{bit_depth} (8, 9, 10, 12 or 14)",
    )
  }
  let qps_arr = if qps.length() == n { qps } else { Array::make(n, qp) }
  let (y0, u0, v0) = frames[0]
  let first = match
    (if cabac {
      h264_encode_intra_frame_cabac(
        y0,
        u0,
        v0,
        width~,
        height~,
        qp=qps_arr[0],
        level_idc~,
        dct8x8~,
        stats~,
        pps_qp=qps_arr[0],
        aq~,
        aq_strength~,
        b_seq=true,
        vbv~,
        idr_cpb_delay~,
        weightp~,
        weightp_b~,
        bit_depth~,
        multi_ref~,
        chroma_format~,
        chroma_qp_offset~,
        deblock~,
        deblock_alpha~,
        deblock_beta~,
        sar~,
        a53=h264_enc_sei_pick(a53, 0),
        sei_unregistered=h264_enc_sei_pick(sei_unregistered, 0),
        stereo3d~,
        roi~,
      )
    } else {
      h264_encode_intra_frame(
        y0,
        u0,
        v0,
        width~,
        height~,
        qp=qps_arr[0],
        level_idc~,
        dct8x8~,
        stats~,
        pps_qp=qps_arr[0],
        aq~,
        aq_strength~,
        b_seq=true,
        vbv~,
        idr_cpb_delay~,
        weightp~,
        weightp_b~,
        bit_depth~,
        multi_ref~,
        chroma_format~,
        chroma_qp_offset~,
        deblock~,
        deblock_alpha~,
        deblock_beta~,
        sar~,
        a53=h264_enc_sei_pick(a53, 0),
        sei_unregistered=h264_enc_sei_pick(sei_unregistered, 0),
        stereo3d~,
        roi~,
      )
    }) {
    Ok(e) => e
    Err(e) => return Err(e)
  }
  let p = {
    width,
    height,
    qp: qps_arr[0],
    level_idc,
    bit_depth,
    nrefs: multi_ref,
    sar,
    deblock_alpha,
    deblock_beta,
    weightp_b,
  }
  let mb_width = p.mb_width()
  let mb_height = p.mb_height()
  let ystride = mb_width * 16
  let cstride = mb_width * (if chroma_format == 3 { 16 } else { 8 })
  let pheight = mb_height * 16
  let chroma_plane_h = if chroma_format != 1 { pheight } else { pheight / 2 }
  let chroma_w = if chroma_format == 3 { width } else { width / 2 }
  let chroma_h = if chroma_format == 1 { height / 2 } else { height }
  // `§429`: one ROI map expands to per-MB QP offsets (empty when AQ is off).
  let roi_off = match
    h264_roi_offsets_for(roi, aq, mb_width, mb_height, bit_depth) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  // Round-trip the B-capable parameter sets: the parsed PPS carries the
  // dequantisation tables the local reconstructions share with the decoder.
  let ps = new_h264_param_sets()
  let sps_rbsp = h264_enc_sps_rbsp_b(p, dct8x8~, vbv~, chroma_format~)
  match ff_h264_decode_seq_parameter_set(BitReader::new(sps_rbsp), ps, false) {
    Ok(_) => ()
    Err(e) => return Err("h264 enc: SPS round-trip failed: \{e}")
  }
  let pps_raw = if cabac {
    h264_enc_pps_rbsp_cabac(
      p,
      dct8x8~,
      weightp~,
      chroma_format~,
      chroma_qp_offset~,
    )
  } else {
    h264_enc_pps_rbsp(p, dct8x8~, weightp~, chroma_format~, chroma_qp_offset~)
  }
  match
    ff_h264_decode_picture_parameter_set(
      BitReader::new(pps_raw),
      ps,
      pps_raw.length() * 8,
    ) {
    Ok(_) => ()
    Err(e) => return Err("h264 enc: PPS round-trip failed: \{e}")
  }
  let pps = match ps.pps_list[0] {
    Some(v) => v
    None => return Err("h264 enc: no PPS after round-trip")
  }
  let stream : Array[Bytes] = []
  let first_au : Array[Bytes] = [first.annexb]
  if fillers.length() > 0 && fillers[0] > 0 {
    first_au.push(h264_enc_filler_nal(fillers[0] - 5))
  }
  stream.push(h264_enc_concat(first_au))
  if aud {
    stream[0] = h264_enc_concat([h264_enc_aud(true), stream[0]])
  }
  // The reference chain (`§418` multi-reference history): every coded
  // reference picture's planes, newest first. The P pictures search the
  // newest `multi_ref` entries; each B's list 0 skips the head (its future
  // P parks there) and takes up to `multi_ref` past pictures. The
  // encoder-side per-MB mirror (nz persistence) is shared across pictures.
  let mut hist_y : Array[Array[Int32]] = [h264_b_copy_plane(first.recon_y)]
  let mut hist_u : Array[Array[Int32]] = [h264_b_copy_plane(first.recon_u)]
  let mut hist_v : Array[Array[Int32]] = [h264_b_copy_plane(first.recon_v)]
  /// `§431`: the POC of every history entry (newest first). The default
  /// schedule's values are exactly the old `(display)*2` arithmetic; with
  /// forced types the actual display positions break the uniform spacing,
  /// and the B pictures' temporal direct mode needs the real POCs.
  let mut hist_poc : Array[Int32] = [0]
  let states : Array[H264PMbState] = []
  for _k = 0; _k < mb_width * mb_height; _k = _k + 1 {
    states.push(new_h264_p_mb_state())
  }
  for k = 0; k < mb_width * mb_height; k = k + 1 {
    for i = 0; i < 48; i = i + 1 {
      states[k].nz[i] = first.mb_nz[k][i]
    }
  }
  // frame_num of reference pictures: the IDR is 0, each following
  // reference picture increments (B pictures are non-reference and share
  // the frame_num of the reference that follows).
  let mut fn_counter = 0
  fn new_p_encoder(
    y : Bytes,
    u : Bytes,
    v : Bytes,
    hist_y : Array[Array[Int32]],
    hist_u : Array[Array[Int32]],
    hist_v : Array[Array[Int32]],
    qp_f : Int32,
    /// `§430`: per-MB constant flags of this P picture.
    hint_const : Array[Bool],
  ) -> H264PEncoder {
    let src_y_p = h264_enc_load_plane(
      y,
      width,
      height,
      ystride,
      pheight,
      bit_depth~,
    )
    let (act, act_avg) = if aq {
      h264_aq_measure(src_y_p, ystride, mb_width, mb_height)
    } else {
      (Array::make(mb_width * mb_height, 0), 0)
    }
    {
      p: {
        width,
        height,
        qp: qp_f,
        level_idc,
        bit_depth,
        nrefs: multi_ref,
        sar,
        deblock_alpha,
        deblock_beta,
        weightp_b,
      },
      stats,
      pps,
      chroma_qp: h264_get_chroma_qp(pps, 0, p.qp_ext(qp_f), bit_depth~),
      src_y: src_y_p,
      src_u: h264_enc_load_plane(
        u,
        chroma_w,
        chroma_h,
        cstride,
        chroma_plane_h,
        bit_depth~,
      ),
      src_v: h264_enc_load_plane(
        v,
        chroma_w,
        chroma_h,
        cstride,
        chroma_plane_h,
        bit_depth~,
      ),
      rec_y: Array::make(ystride * pheight, 0),
      rec_u: Array::make(cstride * chroma_plane_h, 0),
      rec_v: Array::make(cstride * chroma_plane_h, 0),
      ref_y: hist_y[0],
      ref_u: hist_u[0],
      ref_v: hist_v[0],
      // The P search caps at the configured depth even while the history
      // keeps one extra slot for the pending B's future reference.
      refs_y: hist_y,
      refs_u: hist_u,
      refs_v: hist_v,
      nrefs: hist_y.length().min(multi_ref),
      cur_ref_mb: 0,
      ystride,
      cstride,
      pwidth: ystride,
      pheight,
      mb_width,
      mb_height,
      states,
      cur_nz: Array::make(48, 0),
      cur_mv: Array::make(32, 0),
      cur_ref: Array::make(16, -2),
      // The PPS carries transform_8x8_mode for the whole sequence, so the
      // B sequence's P frames must honour it too: the decoder derives
      // dct8x8_allowed from the PPS, not from anything the writer chooses.
      dct8x8,
      intra4x4_in_p: false,
      base_qp: qps_arr[0],
      mb_qp: qp_f,
      mb_dqp: 0,
      prev_qp: qp_f,
      aq_act: act,
      aq_avg: act_avg,
      aq_on: aq,
      aq_strength,
      roi_off,
      hint_const,
      cabac_rd,
      price_mirror: None,
      price_enc: None,
      price_states: None,
      b_parts: false,
      intra_in_b: false,
      intra4x4_in_b: false,
      weightp,
      pwt: new_h264_pred_weight(),
      deblock,
    }
  }
  fn push_au(stream : Array[Bytes], parts : Array[Bytes]) -> Unit {
    stream.push(h264_enc_concat(parts))
  }
  // `§431`: the coding order comes from the per-display-position requests.
  // All-`Auto` reproduces the historical schedule exactly; a unit is one
  // reference picture (P, non-IDR I or a new IDR) plus the B picture at the
  // display position just before it (if any). A B always follows its future
  // P in the plan, so its anchor is `p_display - 1`.
  let requests = if pict_types.length() == n {
    pict_types
  } else {
    Array::make(n, h264_pict_type_auto)
  }
  let plan = match h264_pict_type_plan(requests, true) {
    Ok(p) => p
    Err(e2) => return Err(e2)
  }
  let units : Array[(Int32, Int32, Bool)] = []
  for k = 1; k < plan.length(); k = k + 1 {
    let (d, kind) = plan[k]
    if kind == h264_pict_type_b {
      let (pd, pk, _) = units[units.length() - 1]
      units[units.length() - 1] = (pd, pk, true)
    } else {
      units.push((d, kind, false))
    }
  }
  // Global display position of the current GOP's IDR (`§431`: a mid-stream
  // IDR restarts POC numbering and frame_num).
  let mut gop_start = 0
  for (p_display, kind, with_b) in units {
    let e = p_display - 1
    if kind == h264_pict_type_idr {
      // ---- mid-sequence IDR: repeated parameter sets, new GOP ----
      let d = p_display
      let (y, u, v) = frames[d]
      let intra = match
        (if cabac {
          h264_encode_intra_frame_cabac(
            y,
            u,
            v,
            width~,
            height~,
            qp=qps_arr[d],
            level_idc~,
            dct8x8~,
            stats~,
            pps_qp=qps_arr[0],
            aq~,
            aq_strength~,
            b_seq=true,
            weightp~,
            weightp_b~,
            bit_depth~,
            multi_ref~,
            chroma_format~,
            deblock~,
            deblock_alpha~,
            deblock_beta~,
            sar~,
            a53=h264_enc_sei_pick(a53, d),
            sei_unregistered=h264_enc_sei_pick(sei_unregistered, d),
            stereo3d~,
            roi~,
            idr=true,
          )
        } else {
          h264_encode_intra_frame(
            y,
            u,
            v,
            width~,
            height~,
            qp=qps_arr[d],
            level_idc~,
            dct8x8~,
            stats~,
            pps_qp=qps_arr[0],
            aq~,
            aq_strength~,
            b_seq=true,
            weightp~,
            weightp_b~,
            bit_depth~,
            multi_ref~,
            chroma_format~,
            deblock~,
            deblock_alpha~,
            deblock_beta~,
            sar~,
            a53=h264_enc_sei_pick(a53, d),
            sei_unregistered=h264_enc_sei_pick(sei_unregistered, d),
            stereo3d~,
            roi~,
            idr=true,
          )
        }) {
        Ok(f) => f
        Err(er) => return Err(er)
      }
      let au : Array[Bytes] = [intra.annexb]
      if fillers.length() > stream.length() && fillers[stream.length()] > 0 {
        au.push(h264_enc_filler_nal(fillers[stream.length()] - 5))
      }
      if aud {
        au.insert(0, h264_enc_aud(true))
      }
      push_au(stream, au)
      hist_y = [h264_b_copy_plane(intra.recon_y)]
      hist_u = [h264_b_copy_plane(intra.recon_u)]
      hist_v = [h264_b_copy_plane(intra.recon_v)]
      hist_poc = [0]
      for k = 0; k < mb_width * mb_height; k = k + 1 {
        states[k] = new_h264_p_mb_state()
        for i = 0; i < 48; i = i + 1 {
          states[k].nz[i] = intra.mb_nz[k][i]
        }
      }
      fn_counter = 0
      gop_start = d
    } else if kind == h264_pict_type_keyframe {
      // ---- non-IDR open-GOP I picture: new prediction chain ----
      let d = p_display
      let (y, u, v) = frames[d]
      fn_counter = fn_counter + 1
      let intra = match
        (if cabac {
          h264_encode_intra_frame_cabac(
            y,
            u,
            v,
            width~,
            height~,
            qp=qps_arr[d],
            level_idc~,
            dct8x8~,
            stats~,
            pps_qp=qps_arr[0],
            aq~,
            aq_strength~,
            b_seq=true,
            weightp~,
            weightp_b~,
            bit_depth~,
            multi_ref~,
            chroma_format~,
            deblock~,
            deblock_alpha~,
            deblock_beta~,
            sar~,
            a53=h264_enc_sei_pick(a53, d),
            sei_unregistered=h264_enc_sei_pick(sei_unregistered, d),
            stereo3d~,
            roi~,
            idr=false,
            frame_num=fn_counter,
            poc_lsb=((d - gop_start) * 2) & 15,
          )
        } else {
          h264_encode_intra_frame(
            y,
            u,
            v,
            width~,
            height~,
            qp=qps_arr[d],
            level_idc~,
            dct8x8~,
            stats~,
            pps_qp=qps_arr[0],
            aq~,
            aq_strength~,
            b_seq=true,
            weightp~,
            weightp_b~,
            bit_depth~,
            multi_ref~,
            chroma_format~,
            deblock~,
            deblock_alpha~,
            deblock_beta~,
            sar~,
            a53=h264_enc_sei_pick(a53, d),
            sei_unregistered=h264_enc_sei_pick(sei_unregistered, d),
            stereo3d~,
            roi~,
            idr=false,
            frame_num=fn_counter,
            poc_lsb=((d - gop_start) * 2) & 15,
          )
        }) {
        Ok(f) => f
        Err(er) => return Err(er)
      }
      let au : Array[Bytes] = [intra.annexb]
      if fillers.length() > stream.length() && fillers[stream.length()] > 0 {
        au.push(h264_enc_filler_nal(fillers[stream.length()] - 5))
      }
      if aud {
        au.insert(0, h264_enc_aud(true))
      }
      push_au(stream, au)
      recon.push(
        h264_enc_pack_recon(
          intra.recon_y,
          intra.recon_u,
          intra.recon_v,
          width,
          height,
          ystride,
          cstride,
          bit_depth~,
          chroma_h~,
          chroma_w~,
        ),
      )
      let i_y = h264_b_copy_plane(intra.recon_y)
      let i_u = h264_b_copy_plane(intra.recon_u)
      let i_v = h264_b_copy_plane(intra.recon_v)
      hist_y.insert(0, i_y)
      hist_u.insert(0, i_u)
      hist_v.insert(0, i_v)
      hist_poc.insert(0, (d - gop_start) * 2)
      let hist_cap = (multi_ref + 1).min(16)
      if hist_y.length() > hist_cap {
        hist_y.truncate(hist_cap)
        hist_u.truncate(hist_cap)
        hist_v.truncate(hist_cap)
        hist_poc.truncate(hist_cap)
      }
      for k = 0; k < mb_width * mb_height; k = k + 1 {
        states[k] = new_h264_p_mb_state()
        for i = 0; i < 48; i = i + 1 {
          states[k].nz[i] = intra.mb_nz[k][i]
        }
      }
    } else {
      // ---- P picture at display position e+1 ----
      fn_counter = fn_counter + 1
      let (y, u, v) = frames[e + 1]
      // `§430`: the P picture's own motion hint.
      let p_hint_const = match
        h264_hint_constants(h264_hint_at(hints, e + 1), mb_width, mb_height) {
        Ok(v) => v
        Err(e2) => return Err(e2)
      }
      let enc = new_p_encoder(
        y,
        u,
        v,
        hist_y,
        hist_u,
        hist_v,
        qps_arr[e + 1],
        p_hint_const,
      )
      let p_nal = if cabac {
        match
          enc.encode_p_frame_cabac(
            fn_counter,
            false,
            poc_lsb=((e + 1 - gop_start) * 2) & 15,
          ) {
          Ok(x) => x
          Err(er) => return Err(er)
        }
      } else {
        match
          enc.encode_p_frame(
            fn_counter,
            false,
            poc_lsb=((e + 1 - gop_start) * 2) & 15,
          ) {
          Ok(x) => x
          Err(er) => return Err(er)
        }
      }
      let au : Array[Bytes] = []
      match vbv {
        None => ()
        Some(v) =>
          au.push(
            h264_enc_sei_pic_timing(
              v,
              stream.length() * 2,
              dpb_output_delay=(e + 2 - stream.length()) * 2,
            ),
          )
      }
      match
        h264_enc_sei_side_data_nals(
          h264_enc_sei_pick(a53, e + 1),
          h264_enc_sei_pick(sei_unregistered, e + 1),
        ) {
        Ok(nals) =>
          for sei_nal in nals {
            au.push(sei_nal)
          }
        Err(e2) => return Err(e2)
      }
      au.push(p_nal)
      if fillers.length() > stream.length() && fillers[stream.length()] > 0 {
        au.push(h264_enc_filler_nal(fillers[stream.length()] - 5))
      }
      if aud {
        au.insert(0, h264_enc_aud(false))
      }
      push_au(stream, au)
      recon.push(
        h264_enc_pack_recon(
          enc.rec_y,
          enc.rec_u,
          enc.rec_v,
          width,
          height,
          ystride,
          cstride,
          bit_depth~,
          chroma_h~,
          chroma_w~,
        ),
      )
      let p_y = h264_b_copy_plane(enc.rec_y)
      let p_u = h264_b_copy_plane(enc.rec_u)
      let p_v = h264_b_copy_plane(enc.rec_v)
      let p_infos = h264_b_colocated_from_states(states)
      // The coded P enters the reference history (newest first); the B
      // picture below reads the PAST entries (`hist_[1..]`) as its list 0.
      hist_y.insert(0, p_y)
      hist_u.insert(0, p_u)
      hist_v.insert(0, p_v)
      hist_poc.insert(0, (e + 1 - gop_start) * 2)
      let hist_cap = (multi_ref + 1).min(16)
      if hist_y.length() > hist_cap {
        hist_y.truncate(hist_cap)
        hist_u.truncate(hist_cap)
        hist_v.truncate(hist_cap)
        hist_poc.truncate(hist_cap)
      }
      if with_b {
        // The B picture's list 0: the past entries of the history (its
        // future P parks at the head) — newest first, up to `multi_ref`.
        let past_y : Array[Array[Int32]] = []
        let past_u : Array[Array[Int32]] = []
        let past_v : Array[Array[Int32]] = []
        let pasts : Array[H264RefPic] = []
        for i in 1..<hist_y.length() {
          let j = i - 1
          past_y.push(hist_y[i])
          past_u.push(hist_u[i])
          past_v.push(hist_v[i])
          pasts.push(
            h264_b_refpic(
              hist_y[i],
              hist_u[i],
              hist_v[i],
              ystride,
              cstride,
              pheight,
              hist_poc[i],
              j,
              chroma_h=chroma_plane_h,
            ),
          )
        }
        // ---- B picture at display position e ----
        let (by, bu, bv) = frames[e]
        let b_src_y = h264_enc_load_plane(
          by,
          width,
          height,
          ystride,
          pheight,
          bit_depth~,
        )
        let (b_act, b_act_avg) = if aq {
          h264_aq_measure(b_src_y, ystride, mb_width, mb_height)
        } else {
          (Array::make(mb_width * mb_height, 0), 0)
        }
        // `§430`: the B picture's own motion hint (display position e).
        let b_hint_const = match
          h264_hint_constants(h264_hint_at(hints, e), mb_width, mb_height) {
          Ok(v) => v
          Err(e2) => return Err(e2)
        }
        let b_enc : H264PEncoder = {
          p: {
            width,
            height,
            qp: qps_arr[e],
            level_idc,
            bit_depth,
            nrefs: 1,
            sar,
            deblock_alpha,
            deblock_beta,
            weightp_b,
          },
          stats,
          pps,
          chroma_qp: h264_get_chroma_qp(
            pps,
            0,
            p.qp_ext(qps_arr[e]),
            bit_depth~,
          ),
          src_y: b_src_y,
          src_u: h264_enc_load_plane(
            bu,
            chroma_w,
            chroma_h,
            cstride,
            chroma_plane_h,
            bit_depth~,
          ),
          src_v: h264_enc_load_plane(
            bv,
            chroma_w,
            chroma_h,
            cstride,
            chroma_plane_h,
            bit_depth~,
          ),
          rec_y: Array::make(ystride * pheight, 0),
          rec_u: Array::make(cstride * chroma_plane_h, 0),
          rec_v: Array::make(cstride * chroma_plane_h, 0),
          ref_y: past_y[0],
          ref_u: past_u[0],
          ref_v: past_v[0],
          refs_y: past_y,
          refs_u: past_u,
          refs_v: past_v,
          nrefs: past_y.length(),
          cur_ref_mb: 0,
          ystride,
          cstride,
          pwidth: ystride,
          pheight,
          mb_width,
          mb_height,
          states,
          cur_nz: Array::make(48, 0),
          cur_mv: Array::make(32, 0),
          cur_ref: Array::make(16, -2),
          dct8x8,
          intra4x4_in_p: false,
          base_qp: qps_arr[0],
          mb_qp: qps_arr[e],
          mb_dqp: 0,
          prev_qp: qps_arr[e],
          aq_act: b_act,
          aq_avg: b_act_avg,
          aq_on: aq,
          aq_strength,
          roi_off,
          hint_const: b_hint_const,
          cabac_rd,
          price_mirror: None,
          price_enc: None,
          price_states: None,
          b_parts,
          intra_in_b,
          intra4x4_in_b,
          weightp: false,
          pwt: new_h264_pred_weight(),
          deblock,
        }
        let fut_pic = h264_b_refpic(
          p_y,
          p_u,
          p_v,
          ystride,
          cstride,
          pheight,
          hist_poc[0],
          1,
          chroma_h=chroma_plane_h,
        )
        let mirror = h264_b_mirror_new(
          mb_width,
          mb_height,
          pps,
          // The mirror's running QP must start at THIS picture's slice QP
          // (the decoder's `qscale` initialises from the slice header): the
          // base `qp` is only the PPS/flat-QP anchor, and under the rate
          // controls every picture codes at its own `qps_arr[e]`. `§412`:
          // the mirror indexes the extended-range tables, so the QP is the
          // extended one.
          p.qp_ext(qps_arr[e]),
          ystride,
          cstride,
          pasts,
          fut_pic,
          p_infos,
          b_enc.rec_y,
          b_enc.rec_u,
          b_enc.rec_v,
          (e - gop_start) * 2,
          bit_depth~,
          chroma_format~,
        )

        let b_nal = if cabac {
          match
            b_enc.encode_b_frame_cabac(
              mirror,
              p_y,
              fn_counter,
              ((e - gop_start) * 2) & 15,
              aq,
            ) {
            Ok(x) => x
            Err(er) => return Err(er)
          }
        } else {
          match
            b_enc.encode_b_frame(
              mirror,
              p_y,
              fn_counter,
              ((e - gop_start) * 2) & 15,
              aq,
            ) {
            Ok(x) => x
            Err(er) => return Err(er)
          }
        }
        let b_au : Array[Bytes] = []
        match vbv {
          None => ()
          Some(v) =>
            b_au.push(
              h264_enc_sei_pic_timing(
                v,
                stream.length() * 2,
                dpb_output_delay=(e + 1 - stream.length()) * 2,
              ),
            )
        }
        match
          h264_enc_sei_side_data_nals(
            h264_enc_sei_pick(a53, e),
            h264_enc_sei_pick(sei_unregistered, e),
          ) {
          Ok(nals) =>
            for sei_nal in nals {
              b_au.push(sei_nal)
            }
          Err(e2) => return Err(e2)
        }
        b_au.push(b_nal)
        if fillers.length() > stream.length() && fillers[stream.length()] > 0 {
          b_au.push(h264_enc_filler_nal(fillers[stream.length()] - 5))
        }
        if aud {
          b_au.insert(0, h264_enc_aud_b())
        }
        push_au(stream, b_au)
        recon.push(
          h264_enc_pack_recon(
            b_enc.rec_y,
            b_enc.rec_u,
            b_enc.rec_v,
            width,
            height,
            ystride,
            cstride,
            bit_depth~,
            chroma_h~,
            chroma_w~,
          ),
        )
        // The new reference picture already entered the history above; it
        // becomes the past of everything after the B picture (which read
        // the PREVIOUS references as its list 0: display e's B sits between
        // e-1's and e+1's references).
      }
    }
  }
  for q in qps_arr {
    stats.frame_qps.push(q)
  }
  let out : Array[Byte] = []
  let sizes : Array[Int32] = []
  for part in stream {
    sizes.push(part.length())
    for i = 0; i < part.length(); i = i + 1 {
      out.push(part[i])
    }
  }
  Ok((Bytes::from_array(out[:]), sizes))
}
