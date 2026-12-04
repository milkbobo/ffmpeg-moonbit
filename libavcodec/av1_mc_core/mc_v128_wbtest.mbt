///|
test "av1_mc_core v128: put/prep 8-tap interior and avg/w_avg bit-exact" {
  let stride = 32
  let h_img = 32
  for bd in [8, 10, 12] {
    let mx_px = (1 << bd) - 1
    let src : FixedArray[Int32] = FixedArray::makei(stride * h_img, i => (i * 137 + 29) % (mx_px + 1))
    for (mx, my) in [(0, 0), (5, 0), (0, 9), (7, 11)] {
      for ft in [0, 4, 8] {
        let hf = if ft < 3 { 0 } else if ft < 6 { 2 } else { 1 }
        let vf = ft % 3
        let got_put = av1_mc_put_8tap_interior_v128(src, stride, 6, 6, 8, 8, mx, my, hf, vf, bd)
        let ref_put = av1_mc_put_unscaled_scalar(src, stride, stride, h_img, 6, 6, 8, 8, mx, my, ft, bd)
        assert_eq(got_put, ref_put)

        let got_prep = av1_mc_prep_8tap_interior_v128(src, stride, 6, 6, 8, 8, mx, my, hf, vf, bd)
        let ref_prep = av1_mc_prep_unscaled_scalar(src, stride, stride, h_img, 6, 6, 8, 8, mx, my, ft, bd)
        assert_eq(got_prep, ref_prep)
      }
    }
    let a = av1_mc_prep_8tap_interior_v128(src, stride, 6, 6, 8, 8, 3, 5, 0, 0, bd)
    let b = av1_mc_prep_8tap_interior_v128(src, stride, 8, 7, 8, 8, 11, 2, 1, 2, bd)
    assert_eq(av1_mc_avg_v128(a, b, bd), av1_mc_avg_scalar(a, b, bd))
    assert_eq(av1_mc_w_avg_v128(a, b, 5, bd), av1_mc_w_avg_scalar(a, b, 5, bd))

    // Warp 8x8 & 8x8t (both interior and edge-clamped)
    let abcd : FixedArray[Int32] = [256, -192, 128, -320]
    for (ox, oy) in [(8, 8), (1, 1), (25, 25)] {
      assert_eq(
        av1_mc_warp_affine_8x8_v128(src, stride, stride, h_img, ox, oy, abcd, 300, -400, bd),
        av1_mc_warp_affine_8x8_scalar(src, stride, stride, h_img, ox, oy, abcd, 300, -400, bd),
      )
      assert_eq(
        av1_mc_warp_affine_8x8t_v128(src, stride, stride, h_img, ox, oy, abcd, 300, -400, bd),
        av1_mc_warp_affine_8x8t_scalar(src, stride, stride, h_img, ox, oy, abcd, 300, -400, bd),
      )
    }

    // Mask, blend, diffwtd_mask (444 / 422 / 420), OBMC H & V
    let m : FixedArray[Int32] = FixedArray::makei(64, i => (i * 11) % 65)
    assert_eq(av1_mc_mask_v128(a, b, m, bd), av1_mc_mask_scalar(a, b, m, bd))
    let px_a = av1_mc_put_8tap_interior_v128(src, stride, 6, 6, 8, 8, 3, 5, 0, 0, bd)
    let px_b = av1_mc_put_8tap_interior_v128(src, stride, 8, 7, 8, 8, 11, 2, 1, 2, bd)
    assert_eq(av1_mc_blend_pixels_v128(px_a, px_b, m), av1_mc_blend_pixels_scalar(px_a, px_b, m))
    for (sh, sv) in [(0, 0), (1, 0), (1, 1)] {
      for sign in [0, 1] {
        assert_eq(
          av1_mc_diffwtd_mask_v128(a, b, 8, 8, sign, sh, sv, bd),
          av1_mc_diffwtd_mask_scalar(a, b, 8, 8, sign, sh, sv, bd),
        )
      }
    }
    for sz in [4, 8, 16] {
      let pa : FixedArray[Int32] = FixedArray::makei(sz * 8, i => (i * 19 + 5) % (mx_px + 1))
      let pb : FixedArray[Int32] = FixedArray::makei(sz * 8, i => (i * 31 + 17) % (mx_px + 1))
      assert_eq(av1_mc_obmc_vertical_v128(pa, pb, sz, 8), av1_mc_obmc_vertical_scalar(pa, pb, sz, 8))
      assert_eq(av1_mc_obmc_horizontal_v128(pa, pb, 8, sz), av1_mc_obmc_horizontal_scalar(pa, pb, 8, sz))
    }
  }
}
