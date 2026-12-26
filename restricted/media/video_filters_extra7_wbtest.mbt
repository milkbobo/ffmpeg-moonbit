///|
let vf_extra7_cs_yuv420_smear : String = "00254a6f94b9de0311365b80a5caef1422476c91b6db002533587da2c7ec113644698eb3d8fd2247557a9fc4e90e33583a3a3a516363637a6363637a" +
  "758282827582828294a1a1a1"

///|
let vf_extra7_cs_yuv444p10_wrap : String = "0d00320057007c00a100c600eb00100135015a017f01a4018202a702cc025d0216033b036003f102ee0113023802c9011c01ad00d200f700f4038503" +
  "aa03cf03880019003e006300"

///|
let vf_extra7_cs_yuva420_wrap : String = "3e6388ad4f7499bed6bfdacd0000000000000000"

///|
let vf_extra7_db_gbrp10_noblur : String = "1d00ca0077012402d1027e032b00d80085018c01df028c0339008c0193014002ed02f4024700f400a101f402fb02a803"

///|
let vf_extra7_db_gbrp_coupled : String = "0755457b83a236557493b2d16584a3c2e1009484d2f17817449282b8c0df7392b1d0ef0ea2c1e0ff1e3dd1c10f2e355481cfbf75fd1cb0cfee0d2c4b" +
  "dffe1d3c5b7a0e7e4c6b7291"

///|
let vf_extra7_db_yuv420_blur : String = "00254a6f94b9de0311485b80a5caef1422476c91b6db0025336a7da2c7ec113644698eb3d8fd2234557a9fc4e90e336a11283f4a3a5c687f637a91a8" +
  "5b68757b7a8d94a199a6b3c0"

///|
let vf_extra7_db_yuv420_noblur : String = "00254a6f94b9de0311365b80a5caef1422476c91b6db002533587da2c7ec113644698eb3d8fd2247557a9fc4e90e335811283f4a3a51687f637a91a8" +
  "5b68757b7a8794a199a6b3c0"

///|
let vf_extra7_input_gbrap_4x2 : String = "0726456483a2c1e0ff1e3d5c7b9ab9d8f71635547392b1d0ef0e2d4c6b8aa9c8"

///|
let vf_extra7_mc_yuv420 : String = "001f405f85a7d2030e2c4e6d94b8e3131f3f6385acd100232e4e7395bde21034406286a9cdf220424f7296bade0d2f51808080808080808080808080" +
  "808080808080808080808080"

///|
let vf_extra7_mc_yuv444p10 : String = "0d0031005400740074008b00a300ba00d000e700fd001101000200020002000200020002000200020002000200020002000200020002000200020002" +
  "000200020002000200020002"

///|
let vf_extra7_mc_yuva420 : String = "3a5d78994a6d87a880808080113c6792bde8133e"

///|
let vf_extra7_rs_gbrap_wrap_alpha : String = "83a2c1e0072645643d5cff1eb9d87b9ad07392b154f71635c8ef8a2dc8ef8a2d"

///|
let vf_extra7_rs_gbrp_smear : String = "26456483a2a226456483a2a2557493b2d1d184a3c2e10000446382a1c0df7392b1d0ef0ea2c1e0ff1e3dd1f00f2e4d6cb0b0b0cfee0ddfdfdffe1d3c" +
  "0e0e0e2d4c6b0e0e0e2d4c6b"

///|
let vf_extra7_rs_gbrp_wrap : String = "e1006584a3c2102f94b3d2f183a207264564b2d136557493df446382a1c00e7392b1d0ef3da2c1e0ff1e6cd1f00f2e4d2d4c6b8aa90ea0bfdefd1c81" +
  "cfee0d2c4bb0fe1d3c5b7adf"


///|
let vf_extra7_gbrap : VideoLayout = PlanarRgb(sample_bytes=1, alpha=true)

///|
test "deband matches FFmpeg 9.0.2 references" {
  vf_extra_check(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "deband=1thr=0.08:2thr=0.1:3thr=0.06:range=5:direction=0.8:blur=1",
    vf_extra_input_8x6,
    vf_extra7_db_yuv420_blur,
  )
  vf_extra_check(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "deband=1thr=0.08:2thr=0.1:3thr=0.06:range=5:direction=0.8:blur=0",
    vf_extra_input_8x6,
    vf_extra7_db_yuv420_noblur,
  )
  vf_extra_check(
    6,
    4,
    vf_extra_gbrp,
    "gbrp",
    "deband=1thr=0.45:2thr=0.45:3thr=0.45:4thr=0.45:range=4:direction=-1.5:blur=1:coupling=1",
    vf_extra_input_gbrp_6x4,
    vf_extra7_db_gbrp_coupled,
  )
  vf_extra_check(
    4,
    2,
    vf_extra_gbrp10,
    "gbrp10le",
    "deband=1thr=0.49:2thr=0.49:3thr=0.49:range=3:direction=2.0:blur=0:coupling=0",
    vf_extra_input_gbrp10,
    vf_extra7_db_gbrp10_noblur,
  )
}

///|
test "chromashift and rgbashift match FFmpeg 9.0.2 references" {
  vf_extra_check(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "chromashift=cbh=2:cbv=-1:crh=-2:crv=1:edge=smear",
    vf_extra_input_8x6,
    vf_extra7_cs_yuv420_smear,
  )
  vf_extra_check(
    4,
    3,
    vf_extra_yuv444p10,
    "yuv444p10le",
    "chromashift=cbh=-1:cbv=2:crh=1:crv=-2:edge=wrap",
    vf_extra_input_444p10,
    vf_extra7_cs_yuv444p10_wrap,
  )
  vf_extra_check(
    4,
    2,
    vf_extra_yuva420,
    "yuva420p",
    "chromashift=cbh=1:cbv=1:crh=-1:crv=0:edge=wrap",
    vf_extra_input_yuva420,
    vf_extra7_cs_yuva420_wrap,
  )
  vf_extra_check(
    6,
    4,
    vf_extra_gbrp,
    "gbrp",
    "rgbashift=rh=2:rv=-1:gh=-1:gv=1:bh=0:bv=0:edge=smear",
    vf_extra_input_gbrp_6x4,
    vf_extra7_rs_gbrp_smear,
  )
  vf_extra_check(
    6,
    4,
    vf_extra_gbrp,
    "gbrp",
    "rgbashift=rh=-1:rv=1:gh=2:gv=-2:bh=1:bv=0:edge=wrap",
    vf_extra_input_gbrp_6x4,
    vf_extra7_rs_gbrp_wrap,
  )
  vf_extra_check(
    4,
    2,
    vf_extra7_gbrap,
    "gbrap",
    "rgbashift=rh=1:rv=1:gh=0:gv=-1:bh=2:bv=0:ah=1:av=1:edge=wrap",
    vf_extra7_input_gbrap_4x2,
    vf_extra7_rs_gbrap_wrap_alpha,
  )
}

///|
test "monochrome matches FFmpeg 9.0.2 references" {
  vf_extra_check(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "monochrome=cb=0.3:cr=-0.2:size=1.5:high=0.3",
    vf_extra_input_8x6,
    vf_extra7_mc_yuv420,
  )
  vf_extra_check(
    4,
    3,
    vf_extra_yuv444p10,
    "yuv444p10le",
    "monochrome=cb=-0.1:cr=0.4:size=0.7:high=0.8",
    vf_extra_input_444p10,
    vf_extra7_mc_yuv444p10,
  )
  vf_extra_check(
    4,
    2,
    vf_extra_yuva420,
    "yuva420p",
    "monochrome=cb=0.2:cr=0.2:size=1:high=0",
    vf_extra_input_yuva420,
    vf_extra7_mc_yuva420,
  )
}

///|
test "deband, chromashift, rgbashift and monochrome reject invalid options and formats" {
  assert_true(vf_extra_parse_fails("deband=1thr=0.00001"))
  assert_true(vf_extra_parse_fails("deband=1thr=0.6"))
  assert_true(vf_extra_parse_fails("deband=2thr=0.6"))
  assert_true(vf_extra_parse_fails("deband=3thr=0"))
  assert_true(vf_extra_parse_fails("deband=4thr=-0.1"))
  assert_true(vf_extra_parse_fails("deband=direction=7"))
  assert_true(vf_extra_parse_fails("deband=direction=-7"))
  assert_true(vf_extra_parse_fails("deband=range=abc"))
  assert_true(vf_extra_parse_fails("deband=blur=2"))
  assert_true(vf_extra_parse_fails("deband=coupling=2"))
  assert_true(vf_extra_parse_fails("deband=unknown=1"))
  assert_true(vf_extra_parse_fails("deband=0.02:0.02:0.02:0.02:16:1:1:0:1"))
  assert_true(vf_extra_parse_fails("chromashift=cbh=256"))
  assert_true(vf_extra_parse_fails("chromashift=cbv=-256"))
  assert_true(vf_extra_parse_fails("chromashift=crh=abc"))
  assert_true(vf_extra_parse_fails("chromashift=crv=300"))
  assert_true(vf_extra_parse_fails("chromashift=edge=foo"))
  assert_true(vf_extra_parse_fails("chromashift=edge=2"))
  assert_true(vf_extra_parse_fails("chromashift=unknown=1"))
  assert_true(vf_extra_parse_fails("chromashift=1:1:1:1:0:1"))
  assert_true(vf_extra_parse_fails("rgbashift=rh=256"))
  assert_true(vf_extra_parse_fails("rgbashift=rv=-256"))
  assert_true(vf_extra_parse_fails("rgbashift=gh=abc"))
  assert_true(vf_extra_parse_fails("rgbashift=gv=300"))
  assert_true(vf_extra_parse_fails("rgbashift=bh=1000"))
  assert_true(vf_extra_parse_fails("rgbashift=bv=-1000"))
  assert_true(vf_extra_parse_fails("rgbashift=ah=256"))
  assert_true(vf_extra_parse_fails("rgbashift=av=-256"))
  assert_true(vf_extra_parse_fails("rgbashift=edge=foo"))
  assert_true(vf_extra_parse_fails("rgbashift=unknown=1"))
  assert_true(vf_extra_parse_fails("rgbashift=1:1:1:1:1:1:1:1:0:1"))
  assert_true(vf_extra_parse_fails("monochrome=cb=-1.1"))
  assert_true(vf_extra_parse_fails("monochrome=cr=1.1"))
  assert_true(vf_extra_parse_fails("monochrome=size=0.09"))
  assert_true(vf_extra_parse_fails("monochrome=size=10.1"))
  assert_true(vf_extra_parse_fails("monochrome=high=-0.1"))
  assert_true(vf_extra_parse_fails("monochrome=high=1.1"))
  assert_true(vf_extra_parse_fails("monochrome=unknown=1"))
  assert_true(vf_extra_parse_fails("monochrome=0:0:1:0:1"))
  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra_yuv420,
      "yuv420p",
      "deband=coupling=1",
      vf_extra_input_8x6,
    ),
  )
  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra_rgb24,
      "rgb24",
      "deband",
      vf_extra_input_rgb_8x6,
    ),
  )
  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra6_yuv410,
      "yuvj410p",
      "deband",
      vf_extra6_yuv410_input,
    ),
  )
  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra_rgb24,
      "rgb24",
      "chromashift=cbh=1",
      vf_extra_input_rgb_8x6,
    ),
  )
  assert_true(
    vf_extra_filter_rejects(
      6,
      4,
      vf_extra_gray8,
      "gray",
      "chromashift=cbh=1",
      vf_extra_input_gray8,
    ),
  )
  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra_yuv420,
      "yuv420p",
      "rgbashift=rh=1",
      vf_extra_input_8x6,
    ),
  )
  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra_rgb24,
      "rgb24",
      "rgbashift=rh=1",
      vf_extra_input_rgb_8x6,
    ),
  )
  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra_rgb24,
      "rgb24",
      "monochrome=cb=0.2",
      vf_extra_input_rgb_8x6,
    ),
  )
  assert_true(
    vf_extra_filter_rejects(
      6,
      4,
      vf_extra_gray8,
      "gray",
      "monochrome=cb=0.2",
      vf_extra_input_gray8,
    ),
  )
  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra6_yuv410,
      "yuvj410p",
      "monochrome=cb=0.2",
      vf_extra6_yuv410_input,
    ),
  )
}
