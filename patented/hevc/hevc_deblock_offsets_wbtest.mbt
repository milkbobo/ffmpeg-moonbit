// Moved to patented/hevc on 2026-12-08.
///|
/// White-box tests for the per-CTB deblocking offsets in
/// `hevc_deblock_picture`. `slice_tc_offset_div2` is taken from the CTB that
/// holds the edge's q0,0 sample: the current CTB for a vertical edge and the
/// CTB holding the sample group for a horizontal one (FFmpeg 9.0.3; 9.0.2
/// reused whatever the previous loop had left in `tc_offset` and mixed the
/// two neighbours' offsets along horizontal chroma edges).
///
/// Both tests are relational: the CTB that owns an edge keeps its offset
/// while the neighbouring CTB's offset is changed, so the owned edge must
/// come out identical.

///|
/// SPS/PPS of the 64x48 intra sample: four 32x32 CTBs, 8-bit 4:2:0.
fn hevc_deblock_test_params() -> (HevcSps, HevcPps) {
  let bytes = @libavutil.av_base64_decode(hevc_intra_multi_b64, 100000).unwrap()
  let ps = new_hevc_param_sets()
  let pkt = ff_h2645_packet_split(bytes, 0, Hevc, false).unwrap()
  hevc_decode_extradata_nals(pkt, ps, true).unwrap()
  let pps = ps.pps_list[0].unwrap()
  let sps = ps.sps_list[pps.sps_id].unwrap()
  (sps, pps)
}

///|
/// Deblock a checkerboard picture (8x8 luma and 4x4 chroma blocks, so every
/// block edge is a strong step). Boundary strength 2 is put on the vertical
/// edges of luma column `vertical_x` (none when negative) and on the
/// horizontal edges of luma rows 16 and 20 for columns below
/// `horizontal_x_end` (none when zero). `tc_offsets` holds the tc offset of
/// each CTB in raster order: top-left, top-right, bottom-left, bottom-right.
fn hevc_deblock_test_run(
  sps : HevcSps,
  pps : HevcPps,
  tc_offsets : Array[Int32],
  vertical_x~ : Int32 = -1,
  horizontal_x_end~ : Int32 = 0,
) -> HevcPicture {
  let w = sps.width
  let h = sps.height
  let cw = w >> 1
  let ch = h >> 1
  let pic = hevc_picture_new(w, h, cw, ch)
  for y in 0..<h {
    for x in 0..<w {
      pic.y[y * w + x] = if ((x >> 3) + (y >> 3)) % 2 == 0 { 60 } else { 180 }
    }
  }
  for cy in 0..<ch {
    for cx in 0..<cw {
      let v = if ((cx >> 2) + (cy >> 2)) % 2 == 0 { 40 } else { 100 }
      pic.cb[cy * cw + cx] = v
      pic.cr[cy * cw + cx] = v + 2
    }
  }
  let bs_width = (w >> 2) + 1
  let bs_count = bs_width * ((h >> 2) + 1)
  let vertical_bs = Array::make(bs_count, 0)
  let horizontal_bs = Array::make(bs_count, 0)
  if vertical_x >= 0 {
    let mut y = 0
    while y < h {
      vertical_bs[(vertical_x + y * bs_width) >> 2] = 2
      y = y + 4
    }
  }
  if horizontal_x_end > 0 {
    let mut hy = 16
    while hy <= 20 {
      let mut x = 0
      while x < horizontal_x_end {
        horizontal_bs[(x + hy * bs_width) >> 2] = 2
        x = x + 4
      }
      hy = hy + 4
    }
  }
  let qp = Array::make(sps.min_cb_width * sps.min_cb_height, 30)
  hevc_deblock_picture(
    pic,
    sps,
    pps,
    tc_offsets,
    Array::make(tc_offsets.length(), 0),
    qp,
    vertical_bs,
    horizontal_bs,
    bs_width,
  )
  pic
}

///|
test "hevc deblock: a vertical chroma edge takes its own CTB's tc offset" {
  let (sps, pps) = hevc_deblock_test_params()
  assert_eq(sps.log2_ctb_size, 5)
  assert_eq(sps.ctb_width, 2)
  assert_eq(sps.ctb_size, 4)
  // The top-right CTB keeps offset -6 in both runs; only its left
  // neighbours change. Horizontal edges exist in the left half only, so
  // after the luma pass the stale offset is the left CTB's.
  let a = hevc_deblock_test_run(
    sps,
    pps,
    [6, -6, 6, -6],
    vertical_x=32,
    horizontal_x_end=32,
  )
  let b = hevc_deblock_test_run(
    sps,
    pps,
    [-2, -6, -2, -6],
    vertical_x=32,
    horizontal_x_end=32,
  )
  // Luma columns 31 and 32 flank the edge; chroma columns 15 and 16 are the
  // samples it modifies. Chroma rows 6 to 10 are left out: the horizontal
  // groups of the left CTB reach column 15 there.
  let cw = sps.width >> 1
  let ch = sps.height >> 1
  for cy in 0..<ch {
    if cy >= 6 && cy <= 10 {
      continue
    }
    for cx in [15, 16] {
      let idx = cy * cw + cx
      let ca = a.cb[idx]
      let cb = b.cb[idx]
      let ra = a.cr[idx]
      let rb = b.cr[idx]
      assert_eq(ca, cb, msg="cb(\{cx},\{cy}): \{ca} vs \{cb}")
      assert_eq(ra, rb, msg="cr(\{cx},\{cy}): \{ra} vs \{rb}")
    }
  }
}

///|
test "hevc deblock: horizontal chroma groups take their own CTB's tc offset" {
  let (sps, pps) = hevc_deblock_test_params()
  // Horizontal edges across the whole width. With every CTB at -6 the
  // result is the reference for what the top-right CTB owns.
  let mixed = hevc_deblock_test_run(
    sps,
    pps,
    [6, -6, 6, -6],
    horizontal_x_end=64,
  )
  let uniform = hevc_deblock_test_run(
    sps,
    pps,
    [-6, -6, -6, -6],
    horizontal_x_end=64,
  )
  // Chroma columns 16 to 31 are the groups filtered by the top-right CTB at
  // luma x = 32 and 48: both halves of each group follow that CTB's offset.
  let cw = sps.width >> 1
  let ch = sps.height >> 1
  assert_eq(cw, 32)
  for cy in 0..<ch {
    for cx in 16..<cw {
      let idx = cy * cw + cx
      let cm = mixed.cb[idx]
      let cu = uniform.cb[idx]
      let rm = mixed.cr[idx]
      let ru = uniform.cr[idx]
      assert_eq(cm, cu, msg="cb(\{cx},\{cy}): \{cm} vs \{cu}")
      assert_eq(rm, ru, msg="cr(\{cx},\{cy}): \{rm} vs \{ru}")
    }
  }
}
