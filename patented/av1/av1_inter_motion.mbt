// Moved to patented/av1 on 2026-12-08.
///|
/// Inputs available after skip-mode and segmentation syntax in decode_b.
/// References use dav1d's 0..6 indices. Segment REF/GLOBALMV/SKIP features
/// (when `seg_present`) force the reference and inter mode.
/// Copyright © 2018-2021, VideoLAN and dav1d authors
/// Copyright © 2018, Two Orioles, LLC
/// dav1d is BSD-2-Clause; this port keeps the same algorithm with LGPL-2.1-or-later packaging. See LICENSE.md.
pub(all) struct Av1InterMotionParams {
  bs : Int32
  bx4 : Int32
  by4 : Int32
  tile_col_start4 : Int32
  tile_col_end4 : Int32
  tile_row_start4 : Int32
  tile_row_end4 : Int32
  top_has_right : Bool
  switchable_comp_refs : Bool
  skip_mode : Bool
  skip_ref0 : Int32
  skip_ref1 : Int32
  seg_present : Bool
  seg_ref : Int32 // -1 = no REF feature
  seg_globalmv : Bool
  seg_skip : Bool
}

///|
/// Motion syntax output before compound masking, interpolation filters,
/// transform decoding, and pixel reconstruction.
pub(all) struct Av1InterMotion {
  ref0 : Int32
  find_ctx : Int32
  ref1 : Int32
  mode : Int32
  drl_idx : Int32
  mv0 : (Int32, Int32)
  mv1 : (Int32, Int32)
  has_subpel_filter : Bool
  skip_mode : Bool
}

///|
/// Reference selection and MV coding from dav1d's inter `decode_b` branch.
/// The caller publishes the block to refmvs after reading the remaining
/// inter syntax, because inter-intra prediction changes its second ref.
pub fn av1_inter_read_block_motion(
  msac : Av1Msac,
  cdf : Av1CdfCtx,
  state : Av1RefmvsFrameState,
  top : Av1InterNeighbor?,
  left : Av1InterNeighbor?,
  params : Av1InterMotionParams,
) -> Av1InterMotion {
  let bw4 = av1_block_dimensions[params.bs * 4].to_int()
  let bh4 = av1_block_dimensions[params.bs * 4 + 1].to_int()
  let seg_ref_forced = params.seg_present && params.seg_ref > 0
  let seg_gmv = params.seg_present && (params.seg_globalmv || params.seg_skip)
  let seg_comp_ok = !params.seg_present ||
    (params.seg_ref == -1 && !params.seg_globalmv && !params.seg_skip)
  let is_comp = if params.skip_mode {
    true
  } else if params.switchable_comp_refs && seg_comp_ok && bw4 > 1 && bh4 > 1 {
    msac.decode_bool_adapt(cdf.comp, av1_inter_comp_ctx(top, left) * 2) != 0
  } else {
    false
  }
  let (ref0, ref1) = if params.skip_mode {
    (params.skip_ref0, params.skip_ref1)
  } else if is_comp {
    av1_inter_read_refs(msac, cdf, top, left, true)
  } else if seg_ref_forced {
    (params.seg_ref - 1, -1)
  } else if seg_gmv {
    (0, -1)
  } else {
    av1_inter_read_refs(msac, cdf, top, left, false)
  }
  let stack = state.find(
    params.tile_col_start4,
    params.tile_col_end4,
    params.tile_row_start4,
    params.tile_row_end4,
    ref0 + 1,
    if is_comp {
      ref1 + 1
    } else {
      -1
    },
    params.bs,
    params.top_has_right,
    params.by4,
    params.bx4,
  )
  if params.skip_mode {
    return {
      ref0,
      ref1,
      find_ctx: stack.ctx,
      mode: 0,
      drl_idx: 0,
      mv0: av1_rmv_fix_precision(
        stack.cands[0].mv0,
        state.rf.force_integer_mv,
        state.rf.hp,
      ),
      mv1: av1_rmv_fix_precision(
        stack.cands[0].mv1,
        state.rf.force_integer_mv,
        state.rf.hp,
      ),
      has_subpel_filter: false,
      skip_mode: true,
    }
  }
  if is_comp {
    let mv = av1_inter_read_compound_mv(
      msac,
      cdf,
      state.rf,
      stack,
      ref0,
      ref1,
      params.bs,
      params.by4,
      params.bx4,
    )
    return {
      ref0,
      ref1,
      find_ctx: stack.ctx,
      mode: mv.mode,
      drl_idx: mv.drl_idx,
      mv0: mv.mv0,
      mv1: mv.mv1,
      has_subpel_filter: mv.has_subpel_filter,
      skip_mode: false,
    }
  }
  let mv = av1_inter_read_single_mv(
    msac,
    cdf,
    state.rf,
    stack,
    ref0,
    params.bs,
    params.by4,
    params.bx4,
    seg_gmv,
  )
  {
    ref0,
    ref1: -1,
    find_ctx: stack.ctx,
    mode: mv.mode,
    drl_idx: mv.drl_idx,
    mv0: mv.mv,
    mv1: (0, 0),
    has_subpel_filter: mv.has_subpel_filter,
    skip_mode: false,
  }
}
