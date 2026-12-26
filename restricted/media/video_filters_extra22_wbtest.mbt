///|
let vf_extra22_input_greyedge_6x4 : String = "ff00577ca1c6eb10355a7fa4c9ee13385d82a7ccf1163b60ff00b4e4144474a4d404346494c4f4245484b4e4144474a4" +
  "ff00114c87c2fd3873aee9245f9ad5104b86c1fc3772ade8"

///|
let vf_extra22_input_greyedge_5x3 : String = "ff00abd0f51a3f6489aed3f81d4267ff0008386898c8f8285888b8e81848ff0065a0db16518cc7023d78b3ee29"

///|
let vf_extra22_greyedge_default : String = "fa00557a9ec2e71034587da1c5ea13375b80a4c8ec163a5eff00ccff174d83b9f0053b71a7deff295f95ccff174d83b9" +
  "eb0010467cb3e9346aa0d721578ec40f457bb2e833699fd6"

///|
let vf_extra22_greyedge_diff0_min1_sigma02 : String = "ea009dbfe1183a5c7ea0c1e31b3d5eff00083b6ea1d4ff2a5d90c3f5194cff006aa7e5175592d002407dbbf92b"

///|
let vf_extra22_greyedge_diff0_min2_sigma05 : String = "ff00587da3c8ee10365b80a6cbf113395e84a9cef4163c61ff00b9ea154677a9da04356798c9fb255688b9ea154677a9" +
  "f600104982bbf4366fa8e1235c94cd0f4881baf3356ea7e0"

///|
let vf_extra22_greyedge_diff0_sigma0 : String = "ff00597fa5cbf110365c82a8cef413395f85abd1f7173c62ff00baeb154678a9db04366799cafc255788baeb154678a9" +
  "f200104880b8f1356da5de225a92ca0f477fb7f0346ca4dd"

///|
let vf_extra22_greyedge_diff0_sigma0_min0 : String = "ff00597fa4caf010365c82a7cdf313395f85abd0f6163c62ff00b6e6144575a5d604346595c6f6245585b6e6144575a5" +
  "f800114a83bdf63670a9e3235c96cf104982bcf5356fa8e2"

///|
let vf_extra22_greyedge_diff1_min0 : String = "ff00618ab3ddff123b648db7e0ff153e6891bae3ff19426bff00d3ff175088c0f8053d75ade5ff2a629ad3ff175088c0" +
  "d3000e3f70a0d12e5f90c11e4f7fb00d3e6fa0d02d5e8fc0"

///|
let vf_extra22_greyedge_diff1_min2_sigma05 : String = "ff005a80a6ccf311375d83a9cff6143a6086acd3f9173d63ff00b7e8144576a7d804356696c7f8255586b7e8144576a7" +
  "f400104981baf2366ea6df225b93cc0f4880b9f1356da5de"

///|
let vf_extra22_greyedge_diff2_min2 : String = "ff005d84acd3fb11396087afd6fe143c638bb2daff173f66ff00b4e4144474a4d404346494c4f4245484b4e4144474a4" +
  "f10010487fb7ef356da4dc225a91c90f477fb6ee346ca3db"

///|
let vf_extra22_greyedge_diff2_min3_sigma15 : String = "ff00bde6ff1d466f98c1eaff204972ff00094076ade4ff2e649bd2ff1b52d7005587b8134476a702336597c822"

///|
test "greyedge matches FFmpeg 9.0.2 references" {
  vf_extra_check(
    6,
    4,
    vf_extra_gbrp,
    "gbrp",
    "greyedge",
    vf_extra22_input_greyedge_6x4,
    vf_extra22_greyedge_default,
  )

  vf_extra_check(
    6,
    4,
    vf_extra_gbrp,
    "gbrp",
    "greyedge=difford=0:sigma=0",
    vf_extra22_input_greyedge_6x4,
    vf_extra22_greyedge_diff0_sigma0,
  )

  vf_extra_check(
    6,
    4,
    vf_extra_gbrp,
    "gbrp",
    "greyedge=difford=0:minknorm=0:sigma=0",
    vf_extra22_input_greyedge_6x4,
    vf_extra22_greyedge_diff0_sigma0_min0,
  )

  vf_extra_check(
    6,
    4,
    vf_extra_gbrp,
    "gbrp",
    "greyedge=difford=0:minknorm=2:sigma=0.5",
    vf_extra22_input_greyedge_6x4,
    vf_extra22_greyedge_diff0_min2_sigma05,
  )

  vf_extra_check(
    5,
    3,
    vf_extra_gbrp,
    "gbrp",
    "greyedge=difford=0:minknorm=1:sigma=0.2",
    vf_extra22_input_greyedge_5x3,
    vf_extra22_greyedge_diff0_min1_sigma02,
  )

  vf_extra_check(
    6,
    4,
    vf_extra_gbrp,
    "gbrp",
    "greyedge=difford=1:minknorm=2:sigma=0.5",
    vf_extra22_input_greyedge_6x4,
    vf_extra22_greyedge_diff1_min2_sigma05,
  )

  vf_extra_check(
    6,
    4,
    vf_extra_gbrp,
    "gbrp",
    "greyedge=difford=1:minknorm=0",
    vf_extra22_input_greyedge_6x4,
    vf_extra22_greyedge_diff1_min0,
  )

  vf_extra_check(
    6,
    4,
    vf_extra_gbrp,
    "gbrp",
    "greyedge=difford=2:minknorm=2:sigma=1",
    vf_extra22_input_greyedge_6x4,
    vf_extra22_greyedge_diff2_min2,
  )

  vf_extra_check(
    5,
    3,
    vf_extra_gbrp,
    "gbrp",
    "greyedge=difford=2:minknorm=3:sigma=1.5",
    vf_extra22_input_greyedge_5x3,
    vf_extra22_greyedge_diff2_min3_sigma15,
  )
}

///|
test "copy and null preserve frames" {
  vf_extra_check(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "copy",
    vf_extra_input_8x6,
    vf_extra_input_8x6,
  )

  vf_extra_check(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "null",
    vf_extra_input_8x6,
    vf_extra_input_8x6,
  )

  vf_extra_check(
    6,
    4,
    vf_extra_gbrp,
    "gbrp",
    "copy,null",
    vf_extra_input_gbrp_6x4,
    vf_extra_input_gbrp_6x4,
  )

  let pal = Bytes::from_array(Array::make(1028, (0 : Byte)))
  let tested = video_transform(
    pal,
    2,
    2,
    Indexed,
    [CopyFrame, NullFrame],
  ).unwrap()
  assert_eq(tested.width, 2)
  assert_eq(tested.height, 2)
  assert_eq(tested.data.to_array(), pal.to_array())
}

///|
test "greyedge, copy and null reject invalid options and formats" {
  for filter in [
    "greyedge=difford=3",
    "greyedge=difford=-1",
    "greyedge=minknorm=21",
    "greyedge=minknorm=-1",
    "greyedge=sigma=-1",
    "greyedge=sigma=2000",
    "greyedge=sigma=foo",
    "greyedge=unknown=1",
    "greyedge=1:2:3:4",
    "copy=1",
    "null=foo",
  ] {
    assert_true(vf_extra_parse_fails(filter), msg=filter)
  }

  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra_rgb24,
      "rgb24",
      "greyedge",
      vf_extra_input_rgb_8x6,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra_yuv420,
      "yuv420p",
      "greyedge",
      vf_extra_input_8x6,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      6,
      4,
      vf_extra_gbrp,
      "gbrp",
      "greyedge=difford=1:sigma=0",
      vf_extra22_input_greyedge_6x4,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      6,
      4,
      vf_extra_gbrp,
      "gbrp",
      "greyedge=difford=2:sigma=0.1",
      vf_extra22_input_greyedge_6x4,
    ),
  )
}
