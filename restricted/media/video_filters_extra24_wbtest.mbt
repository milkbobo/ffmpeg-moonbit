///|
let vf_extra24_yuv422 : VideoLayout = PlanarYuv(
  sample_bytes=1,
  chroma_w_shift=1,
  chroma_h_shift=0,
  alpha=false,
)

///|
let vf_extra24_yuva444 : VideoLayout = PlanarYuv(
  sample_bytes=1,
  chroma_w_shift=0,
  chroma_h_shift=0,
  alpha=true,
)

///|
let vf_extra24_yuv420p16 : VideoLayout = PlanarYuv(
  sample_bytes=2,
  chroma_w_shift=1,
  chroma_h_shift=1,
  alpha=false,
)

///|
let vf_extra24_input_yuv420 : String = "0d32577ca1c6eb10355a7fa4c9ee13385d82a7ccf1163b60477cb1e61b508da0b3c6d9ec"

///|
let vf_extra24_input_yuv422 : String = "0d32577ca1c6eb10355a7fa4c9ee13385d82a7ccf1163b60477cb1e61b5085baef24598e8da0b3c6d9ecff1225384b5e"

///|
let vf_extra24_input_yuva444 : String = "0724415e7b98b5d2ef0c294663809dbad7f4112e4b6885a2bfdcf91633506d8aa7c4e1fe1b3855728facc9e603203d5a"

///|
let vf_extra24_input_gbrp : String = "17406992bbe40d365f88b1da032c557ea7d0f9224b749dc6ef18416a93bce50e376089b2db042d567fa8d1fa234c759e" +
  "c7f019426b94bde60f38618ab3dc052e5780a9d2fb244d76"

///|
let vf_extra24_input_gray8 : String = "113c6792bde8133e6994bfea15406b96c1ec17426d98c3ee"

///|
let vf_extra24_input_yuv444p10 : String = "0d00320057007c00a100c600eb00100135015a017f01a401ab00e00015014a017f01b401e9011e0253028802bd02f202" +
  "550168017b018e01a101b401c701da01ed01000213022602"

///|
let vf_extra24_input_yuv420p16 : String = "7b007e108120843087408a508d609070bd01c40a15035017"

///|
let vf_extra24_pseudo_gbrp_cool : String = "1c4a6e8db0dd10406685a7d103355e7e9ec6f729557695bb5fc7b056349037b9c06b316e0da3ca833653e586cd994240" +
  "00003eb5ffff00002498fdff00000e7aeaffff00005dd3ff"

///|
let vf_extra24_pseudo_gbrp_magma : String = "0c1429447fcd0911243b6dbb000e1f355da8f30d1a2f5094337a816b60901b7083715f7e07608477616fb54d817c6565" +
  "115092d4fafd054081c5f5fe013071b5edfefc2161a4e2fd"

///|
let vf_extra24_pseudo_gbrp_range2 : String = "17406992bbff00365f88b1da002c557ea7d000224b749dc6ef18416a93007f0e376089b27f042d567fa800fa234c759e" +
  "c7f019426bff7fe60f38618a7fdc052e5780ffd2fb244d76"

///|
let vf_extra24_pseudo_gray_expr : String = "7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f"

///|
let vf_extra24_pseudo_yuv420_cool : String = "0d32577ca1c6eb10355a7fa4c9ee13385d82a7ccf1163b6093b550419caf6b49aebd624f"

///|
let vf_extra24_pseudo_yuv420_default : String = "0d32577ca1c6eb10355a7fa4c9ee13385d82a7ccf1163b600d57a1c9135d0d57a1c9135d"

///|
let vf_extra24_pseudo_yuv420_index1 : String = "272747477575272747477575b8b80f0f2d2db8b80f0f2d2da6906b6093a498b4bb95819c"

///|
let vf_extra24_pseudo_yuv420_magma : String = "081b3147648fbd0a1c33496793c10c1e354b6a97c40d203687a2775f8ca07da0bfad7ea3"

///|
let vf_extra24_pseudo_yuv420_range1 : String = "1f32577ca1c6eb10355a7fa4c92e13385d82a7cc2e163b60aa7cb1e61b50b2a0b3c6d9ec"

///|
let vf_extra24_pseudo_yuv420_solar : String = "4e4a17bc522d7b766d12a96f1d579c9018908d1838b4ad27b5a5c9b651cacc76ab75a295"

///|
let vf_extra24_pseudo_yuv420p16_nominal : String = "4e1f7e108120843087408a508d60907055abc40a0fb35017"

///|
let vf_extra24_pseudo_yuv422_magma : String = "081b3147648fbd0a1c33496793c10c1e354b6a97c40d203687a27761a48f5f8ca07263a57da0bf9190b5ad7ea3be8c93"

///|
let vf_extra24_pseudo_yuv444p10_magma : String = "030021003600470058006b0080009600ad00c400db00f1000c021e023d025d0279028d0298029b0297028e0280027002" +
  "0102f501fe01100225023a024d025e02700281029402a802"

///|
let vf_extra24_pseudo_yuva444_heat : String = "0724415e7b98b5d2ef0c29468ab0bfae865b41466792b5be8096c1eafef3cfa284829dc9ffffffffffffffffffffffff"

///|
test "pseudocolor matches FFmpeg 9.0.2 references" {

  vf_extra_check(
    6,
    4,
    vf_extra_yuv420,
    "yuv420p",
    "pseudocolor",
    vf_extra24_input_yuv420,
    vf_extra24_pseudo_yuv420_default,
  )

  vf_extra_check(
    6,
    4,
    vf_extra_yuv420,
    "yuv420p",
    "pseudocolor=preset=magma",
    vf_extra24_input_yuv420,
    vf_extra24_pseudo_yuv420_magma,
  )

  vf_extra_check(
    6,
    4,
    vf_extra_yuv420,
    "yuv420p",
    "pseudocolor=preset=range1",
    vf_extra24_input_yuv420,
    vf_extra24_pseudo_yuv420_range1,
  )

  vf_extra_check(
    6,
    4,
    vf_extra_yuv420,
    "yuv420p",
    "pseudocolor=preset=solar",
    vf_extra24_input_yuv420,
    vf_extra24_pseudo_yuv420_solar,
  )

  vf_extra_check(
    6,
    4,
    vf_extra_yuv420,
    "yuv420p",
    "pseudocolor=preset=cool",
    vf_extra24_input_yuv420,
    vf_extra24_pseudo_yuv420_cool,
  )

  vf_extra_check(
    6,
    4,
    vf_extra_yuv420,
    "yuv420p",
    "pseudocolor=preset=magma:index=1",
    vf_extra24_input_yuv420,
    vf_extra24_pseudo_yuv420_index1,
  )

  vf_extra_check(
    6,
    4,
    vf_extra24_yuv422,
    "yuv422p",
    "pseudocolor=preset=magma",
    vf_extra24_input_yuv422,
    vf_extra24_pseudo_yuv422_magma,
  )

  vf_extra_check(
    4,
    3,
    vf_extra24_yuva444,
    "yuva444p",
    "pseudocolor=preset=heat",
    vf_extra24_input_yuva444,
    vf_extra24_pseudo_yuva444_heat,
  )

  vf_extra_check(
    6,
    4,
    vf_extra_gbrp,
    "gbrp",
    "pseudocolor=preset=magma",
    vf_extra24_input_gbrp,
    vf_extra24_pseudo_gbrp_magma,
  )

  vf_extra_check(
    6,
    4,
    vf_extra_gbrp,
    "gbrp",
    "pseudocolor=preset=cool",
    vf_extra24_input_gbrp,
    vf_extra24_pseudo_gbrp_cool,
  )

  vf_extra_check(
    6,
    4,
    vf_extra_gbrp,
    "gbrp",
    "pseudocolor=preset=range2",
    vf_extra24_input_gbrp,
    vf_extra24_pseudo_gbrp_range2,
  )

  vf_extra_check(
    6,
    4,
    vf_extra_gray8,
    "gray8",
    "pseudocolor=c0=255-val:opacity=0.5",
    vf_extra24_input_gray8,
    vf_extra24_pseudo_gray_expr,
  )

  vf_extra_check(
    4,
    3,
    vf_extra_yuv444p10,
    "yuv444p10le",
    "pseudocolor=preset=magma",
    vf_extra24_input_yuv444p10,
    vf_extra24_pseudo_yuv444p10_magma,
  )

  vf_extra_check(
    4,
    2,
    vf_extra24_yuv420p16,
    "yuv420p16le",
    "pseudocolor=preset=nominal",
    vf_extra24_input_yuv420p16,
    vf_extra24_pseudo_yuv420p16_nominal,
  )

}

///|
test "pseudocolor rejects invalid options and formats" {
  for filter in [
    "pseudocolor=index=-1",
    "pseudocolor=index=4",
    "pseudocolor=preset=-2",
    "pseudocolor=preset=21",
    "pseudocolor=preset=foo",
    "pseudocolor=opacity=-0.1",
    "pseudocolor=opacity=1.1",
    "pseudocolor=opacity=foo",
    "pseudocolor=unknown=1",
    "pseudocolor=1:2:3:4:5:6:7:8",
  ] {
    assert_true(vf_extra_parse_fails(filter), msg=filter)
  }

  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra_rgb24,
      "rgb24",
      "pseudocolor",
      vf_extra_input_rgb_8x6,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      6,
      4,
      vf_extra_yuv420,
      "yuvj420p",
      "pseudocolor",
      vf_extra24_input_yuv420,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      4,
      4,
      Packed(2),
      "gray16be",
      "pseudocolor",
      vf_extra21_field_input_gray16_4x4,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      6,
      4,
      vf_extra_gray8,
      "gray8",
      "pseudocolor=index=1",
      vf_extra24_input_gray8,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      6,
      4,
      vf_extra_yuv420,
      "yuv420p",
      "pseudocolor=c0=foo",
      vf_extra24_input_yuv420,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      6,
      4,
      vf_extra_yuv420,
      "yuv420p",
      "pseudocolor=c0=(",
      vf_extra24_input_yuv420,
    ),
  )
}
