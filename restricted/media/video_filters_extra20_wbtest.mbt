///|
let vf_extra20_yuv422 : VideoLayout = PlanarYuv(sample_bytes=1, chroma_w_shift=1, chroma_h_shift=0, alpha=false)

///|
let vf_extra20_yuv420p10 : VideoLayout = PlanarYuv(sample_bytes=2, chroma_w_shift=1, chroma_h_shift=1, alpha=false)

///|
let vf_extra20_gbrap : VideoLayout = PlanarRgb(sample_bytes=1, alpha=true)

///|
let vf_extra20_yuva444 : VideoLayout = PlanarYuv(sample_bytes=1, chroma_w_shift=0, chroma_h_shift=0, alpha=true)

///|
let vf_extra20_input_yuv420 : String = "00254a6f94b9de0311365b80a5caef1422476c91b6db002533587da2c7ec113644698eb3d8fd2247557a9fc4e90e3358" +
  "11283f563a51687f637a91a85b6875827a8794a199a6b3c0"

///|
let vf_extra20_input_gbrp : String = "0726456483a236557493b2d16584a3c2e10094b3d2f1102f446382a1c0df7392b1d0ef0ea2c1e0ff1e3dd1f00f2e4d6c" +
  "81a0bfdefd1cb0cfee0d2c4bdffe1d3c5b7a0e2d4c6b8aa9"

///|
let vf_extra20_input_gbrap : String = "0724415e7b98b5d2ef0c294663809dbad7f4112e4b6885a2bfdcf91633506d8aa7c4e1fe1b3855728facc9e603203d5a" +
  "7794b1ceeb0825425f7c99b6d3f00d2a4764819ebbd8f5122f4c6986a3c0ddfa1734516e8ba8c5e2ff1c39567390adca"

///|
let vf_extra20_input_yuva444 : String = "11283f566d849bb2c9e0f70e6483a2c1e0ff1e3d5c7b9ab93c6b9ac9f8275685b4e3124100114080c8ff01fe32dc6fb4"

///|
let vf_extra20_input_yuv422 : String = "0d32577ca1c6eb10355a7fa4c9ee13385d82a7ccf1163b60477cb1e61b5085baef24598e8da0b3c6d9ecff1225384b5e"

///|
let vf_extra20_input_yuv420p10 : String = "0d00320057007c00a100c600eb00100135015a017f01a401c901ee01130238025d028202a702cc02f10216033b036003" +
  "ab00e00015014a017f01b401550168017b018e01a101b401"

///|
let vf_extra20_input_gray16 : String = "5704fc12a1214630eb3e904d355cda6a"

///|
let vf_extra20_kirsch_gbrp : String = "dcffffffffffffffffffffffffffffffffffffffffffffffdcffffffffffffffffffffffffffffffffffffffffffffff" +
  "dcffffffffffffffffffffffffffffffffffffffffffffff"

///|
let vf_extra20_kirsch_gbrp_planes : String = "a5d3d3d3d3ffffffffffffffffffffffffffffffffffffff446382a1c0df7392b1d0ef0ea2c1e0ff1e3dd1f00f2e4d6c" +
  "a5d3ffffffffffffffffffffffffffffffffffffffffffd5"

///|
let vf_extra20_kirsch_yuv420 : String = "347e7e7e7e7effffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff6c" +
  "c8f6f6ffffffffffffffffffa0babad4ffffffffffffffe8"

///|
let vf_extra20_prewitt_gray16 : String = "0000de57de5700000000de57de570000"

///|
let vf_extra20_prewitt_yuv420 : String = "00dededededeff0066f4f4f4f49dffff66f4f4f4f4ffffff66f4f4f4f4ffff6666f4f4f49dffff6600dedede22ffff00" +
  "008a8a00f6fffff6008a8a00004e4e00bac9c9ba004e4e00"

///|
let vf_extra20_prewitt_yuv420_opts : String = "0a7979797979ff0a3d8484848458ffd73d84848484aeffd73d84848484ffff3d3d84848458ffae3d0a7979791bff9b0a" +
  "11283f563a51687f637a91a85b6875827a8794a199a6b3c0"

///|
let vf_extra20_roberts_yuv420 : String = "34343434343434ff34343434343434ff343434343434dede343434343434ff34343434343434ff343434343434dede34" +
  "202020202020202020202020121212121212121212121212"

///|
let vf_extra20_roberts_yuva444 : String = "2020202020202020202020ea2b2be32b2b2be32b2b2be32bd6d64242d6d64242d6d6d6423939ffff3939ffffb2b2ffff"

///|
let vf_extra20_scharr_yuv420 : String = "004a4a4a4a4ab60022515151511dde3c225151515187de3c2251515151b9b922225151511dde8722004a4a4a58b61400" +
  "002e2e00525e5e52002e2e00001a1a003e43433e001a1a00"

///|
let vf_extra20_scharr_yuv420p10 : String = "050017001700170017000500740075007500750075007400740075007500750075007400050017001700170017000500" +
  "05001f00050005001f00050005000e00050005000e000500"

///|
let vf_extra20_sobel_gbrap : String = "00e8ffffe800ffffffffffffffffff72ffff00e8e8e8e80000e8ffffe800ffffff72ffffff72ffffffff00ffffe8e800" +
  "00e8e8e8ff00ff72ffffff90ffffffff729000ffffe8ff0000ffffe8e800ffffffff7290ffff72ffffff00e8e8e8ff00"

///|
let vf_extra20_sobel_gbrap_planes : String = "00e5ffffe500ffffffffffffffffff6fffff00e5e5e5e50000e5ffffe500ffffff6fffffff6fffffffff00ffffe5e500" +
  "00e5e5e5ff00ff6fffffff8dffffffff6f8d00ffffe5ff002f4c6986a3c0ddfa1734516e8ba8c5e2ff1c39567390adca"

///|
let vf_extra20_sobel_yuv420 : String = "00ffffffffffff0088ffffffff7effff88ffffffffffffff88ffffffffffff8888ffffff7effff8800ffffffd8ffd800" +
  "00b8b800ffffffff00b8b80000686800f8fffff800686800"

///|
let vf_extra20_sobel_yuv422 : String = "00d8ffffff00ffff2bfffffff0ffff2bffff00d8ffd8ff00005800f8fff8ffa8f800ff0000980038ffffffffff00ff00"

///|
test "prewitt matches FFmpeg 9.0.2 references" {

  vf_extra_check(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "prewitt",
    vf_extra20_input_yuv420,
    vf_extra20_prewitt_yuv420,
  )

  vf_extra_check(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "prewitt=scale=0.5:delta=10:planes=1",
    vf_extra20_input_yuv420,
    vf_extra20_prewitt_yuv420_opts,
  )

  vf_extra_check(
    4,
    2,
    Packed(2),
    "gray16le",
    "prewitt",
    vf_extra20_input_gray16,
    vf_extra20_prewitt_gray16,
  )

}

///|
test "sobel matches FFmpeg 9.0.2 references" {

  vf_extra_check(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "sobel",
    vf_extra20_input_yuv420,
    vf_extra20_sobel_yuv420,
  )

  vf_extra_check(
    6,
    4,
    vf_extra20_yuv422,
    "yuv422p",
    "sobel",
    vf_extra20_input_yuv422,
    vf_extra20_sobel_yuv422,
  )

  vf_extra_check(
    6,
    4,
    vf_extra20_gbrap,
    "gbrap",
    "sobel",
    vf_extra20_input_gbrap,
    vf_extra20_sobel_gbrap,
  )

  vf_extra_check(
    6,
    4,
    vf_extra20_gbrap,
    "gbrap",
    "sobel=planes=7:delta=-3",
    vf_extra20_input_gbrap,
    vf_extra20_sobel_gbrap_planes,
  )

}

///|
test "roberts matches FFmpeg 9.0.2 references" {

  vf_extra_check(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "roberts",
    vf_extra20_input_yuv420,
    vf_extra20_roberts_yuv420,
  )

  vf_extra_check(
    4,
    3,
    vf_extra20_yuva444,
    "yuva444p",
    "roberts",
    vf_extra20_input_yuva444,
    vf_extra20_roberts_yuva444,
  )

}

///|
test "kirsch matches FFmpeg 9.0.2 references" {

  vf_extra_check(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "kirsch",
    vf_extra20_input_yuv420,
    vf_extra20_kirsch_yuv420,
  )

  vf_extra_check(
    6,
    4,
    vf_extra_gbrp,
    "gbrp",
    "kirsch",
    vf_extra20_input_gbrp,
    vf_extra20_kirsch_gbrp,
  )

  vf_extra_check(
    6,
    4,
    vf_extra_gbrp,
    "gbrp",
    "kirsch=planes=5:scale=0.75",
    vf_extra20_input_gbrp,
    vf_extra20_kirsch_gbrp_planes,
  )

}

///|
test "scharr matches FFmpeg 9.0.2 references" {

  vf_extra_check(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "scharr",
    vf_extra20_input_yuv420,
    vf_extra20_scharr_yuv420,
  )

  vf_extra_check(
    6,
    4,
    vf_extra20_yuv420p10,
    "yuv420p10le",
    "scharr=scale=0.25:delta=5",
    vf_extra20_input_yuv420p10,
    vf_extra20_scharr_yuv420p10,
  )

}

///|
test "edge operators reject invalid options and formats" {

  assert_true(vf_extra_parse_fails("prewitt=planes=-1"))

  assert_true(vf_extra_parse_fails("sobel=planes=16"))

  assert_true(vf_extra_parse_fails("roberts=scale=-1"))

  assert_true(vf_extra_parse_fails("kirsch=scale=70000"))

  assert_true(vf_extra_parse_fails("scharr=delta=-70000"))

  assert_true(vf_extra_parse_fails("sobel=delta=70000"))

  assert_true(vf_extra_parse_fails("prewitt=unknown=1"))

  assert_true(vf_extra_parse_fails("prewitt=15:1:0:1"))

  assert_true(vf_extra_parse_fails("sobel=scale=foo"))

  assert_true(vf_extra_parse_fails("kirsch=delta=foo"))

  assert_true(vf_extra_parse_fails("roberts=planes=foo"))

  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra_rgb24,
      "rgb24",
      "sobel",
      vf_extra_input_rgb_8x6,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      4,
      3,
      vf_extra8_gbrpf32,
      "gbrpf32le",
      "sobel",
      vf_extra18_input_tone_gbrpf32,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      4,
      2,
      Packed(2),
      "gray16be",
      "prewitt",
      vf_extra20_input_gray16,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra_rgb24,
      "rgb24",
      "kirsch",
      vf_extra_input_rgb_8x6,
    ),
  )

}
