///|
let vf_extra9_ab_gbrp : String = "2d4261808e91495e7d8b887a657a999682638296b5a17c4c6a7f9eaca99b868a98959284a295927e7b6dbfa08c676456a7aba8a47f619094918d796c" +
  "797d7a7673776266635f6d82"

///|
let vf_extra9_ab_yuv420_clamp : String = "1b324f74998b7558273d5b8093857053384e6c9193857053495f7da2938570535a708ea193856f52657b999c8e7f6a4d11283f563a51687f637a91a8" +
  "5b6875827a8794a199a6b3c0"

///|
let vf_extra9_ab_yuv420_rect : String = "1b324f74998b7558273d5b8093857053384e6c9193857053495f7da2938570535a708ea193856f52657b999c8e7f6a4d2c3a48554755637163707e8c" +
  "6d747c8481899199969ea6ad"

///|
let vf_extra9_ab_yuv444p10 : String = "4a0063008800a100ad00c600eb000301100128014d01660106021f0244025d0269028202a702bf02cc02e402090322036d028602ab02c3027a019301" +
  "b801d1018800a000c500de00"

///|
let vf_extra9_cas_gbrp : String = "02233f5d7da034557493b2d16183a3c1e10096b7d3fd022f365c7c9dbde86e92b1d0fe009fc1e1ff1a3ed1fc012c5077779cbce1ff17aecffe00284d" +
  "e1ff173c5b7d042a4f7091b6"

///|
let vf_extra9_cas_yuv420_half : String = "0025486d92b8e00011355b80a5caef121f476c91b6db002530587da2c7ee113740688eb3d8ff1f49527ba0c4ef08335d0d253b5438516881647d95ae" +
  "55647180788793a19aa8b5c3"

///|
let vf_extra9_cas_yuv420_luma : String = "002544658eb6e50011355b80a5caef0f1a476c91b5db002525587da2c7f3113a31688eb2d8ff1a514683a4c5fc00347611283f563a51687f637a91a8" +
  "5b6875827a8794a199a6b3c0"

///|
let vf_extra9_cas_yuv444p10 : String = "08002e0051007600a000c600ea0011013c0163018901b201b901e301090230025b028202a702cd02f6021c03400367039003b903d603fb030a003000" +
  "54007f00b000d700fe002701"

///|
let vf_extra9_db_gray_f32 : String = "d4e519bfcfdec83e2840c1bd890c15bf936d2f3f90da81beae3d893e647501bf"

///|
let vf_extra9_db_yuv420_neg : String = "05274a6e92b9ce3c17395b7fa3d29528294a6d8fbfc6582c3a5b7ba8cba445234b6891bdc1901845587babbfc82d335311283f563a51687f637a91a8" +
  "5b6875827a8794a199a6b3c0"

///|
let vf_extra9_db_yuv420_pos : String = "274b627c94b59c00353e5c69787eaab14751597877734f755462706e8f7e614357687d8f72957066585f718aa85a756e30434a574f4c595369646371" +
  "6f7a7c8288848a839d98959c"

///|
let vf_extra9_db_yuv444p10 : String = "5300780083007c00cd00ba00df00c6003501100117013c010f0234023f023802890276029b028202f102cc02d302f802ad02d2020503f40345006b01" +
  "9001d901ad00880034015901"


///|
test "avgblur matches FFmpeg 9.0.2 references" {
  vf_extra_check(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "avgblur=sizeX=2:sizeY=1:planes=15",
    vf_extra_input_8x6,
    vf_extra9_ab_yuv420_rect,
  )
  vf_extra_check(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "avgblur=sizeX=10:sizeY=0:planes=1",
    vf_extra_input_8x6,
    vf_extra9_ab_yuv420_clamp,
  )
  vf_extra_check(
    4,
    3,
    vf_extra_yuv444p10,
    "yuv444p10le",
    "avgblur=sizeX=1:sizeY=1",
    vf_extra_input_444p10,
    vf_extra9_ab_yuv444p10,
  )
  vf_extra_check(
    6,
    4,
    vf_extra_gbrp,
    "gbrp",
    "avgblur=sizeX=1:sizeY=2:planes=15",
    vf_extra_input_gbrp_6x4,
    vf_extra9_ab_gbrp,
  )
}

///|
test "cas matches FFmpeg 9.0.2 references" {
  vf_extra_check(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "cas=strength=0.5:planes=7",
    vf_extra_input_8x6,
    vf_extra9_cas_yuv420_half,
  )
  vf_extra_check(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "cas=strength=1:planes=1",
    vf_extra_input_8x6,
    vf_extra9_cas_yuv420_luma,
  )
  vf_extra_check(
    4,
    3,
    vf_extra_yuv444p10,
    "yuv444p10le",
    "cas=strength=0.25:planes=15",
    vf_extra_input_444p10,
    vf_extra9_cas_yuv444p10,
  )
  vf_extra_check(
    6,
    4,
    vf_extra_gbrp,
    "gbrp",
    "cas=strength=0.75:planes=7",
    vf_extra_input_gbrp_6x4,
    vf_extra9_cas_gbrp,
  )
}

///|
test "dblur matches FFmpeg 9.0.2 references" {
  vf_extra_check(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "dblur=angle=30:radius=2.5:planes=15",
    vf_extra_input_8x6,
    vf_extra9_db_yuv420_pos,
  )
  vf_extra_check(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "dblur=angle=120:radius=3:planes=1",
    vf_extra_input_8x6,
    vf_extra9_db_yuv420_neg,
  )
  vf_extra_check(
    4,
    3,
    vf_extra_yuv444p10,
    "yuv444p10le",
    "dblur=angle=45:radius=1.5:planes=15",
    vf_extra_input_444p10,
    vf_extra9_db_yuv444p10,
  )
  vf_extra_check(
    4,
    2,
    vf_extra8_grayf32,
    "grayf32le",
    "dblur=angle=60:radius=2:planes=1",
    vf_extra8_input_gray_f32_4x2,
    vf_extra9_db_gray_f32,
  )
}

///|
test "avgblur, cas and dblur reject invalid options and formats" {
  assert_true(vf_extra_parse_fails("avgblur=sizeX=0"))
  assert_true(vf_extra_parse_fails("avgblur=sizeX=1025"))
  assert_true(vf_extra_parse_fails("avgblur=sizeY=-1"))
  assert_true(vf_extra_parse_fails("avgblur=sizeY=1025"))
  assert_true(vf_extra_parse_fails("avgblur=planes=16"))
  assert_true(vf_extra_parse_fails("avgblur=planes=-1"))
  assert_true(vf_extra_parse_fails("avgblur=unknown=1"))
  assert_true(vf_extra_parse_fails("avgblur=1:1:0:1"))
  assert_true(vf_extra_parse_fails("cas=strength=-0.1"))
  assert_true(vf_extra_parse_fails("cas=strength=1.1"))
  assert_true(vf_extra_parse_fails("cas=planes=16"))
  assert_true(vf_extra_parse_fails("cas=planes=-1"))
  assert_true(vf_extra_parse_fails("cas=unknown=1"))
  assert_true(vf_extra_parse_fails("cas=0:1:1"))
  assert_true(vf_extra_parse_fails("dblur=angle=-0.1"))
  assert_true(vf_extra_parse_fails("dblur=angle=360.1"))
  assert_true(vf_extra_parse_fails("dblur=radius=-0.1"))
  assert_true(vf_extra_parse_fails("dblur=radius=8192.1"))
  assert_true(vf_extra_parse_fails("dblur=planes=16"))
  assert_true(vf_extra_parse_fails("dblur=planes=-1"))
  assert_true(vf_extra_parse_fails("dblur=unknown=1"))
  assert_true(vf_extra_parse_fails("dblur=45:5:15:1"))
  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra_rgb24,
      "rgb24",
      "avgblur=sizeX=1",
      vf_extra_input_rgb_8x6,
    ),
  )
  assert_true(
    vf_extra_filter_rejects(
      4,
      2,
      vf_extra8_gbrpf32,
      "gbrpf32le",
      "avgblur=sizeX=1",
      vf_extra8_input_gbrp_f32_4x2,
    ),
  )
  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra6_yuv410,
      "yuvj410p",
      "avgblur=sizeX=1",
      vf_extra6_yuv410_input,
    ),
  )
  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra_rgb24,
      "rgb24",
      "cas=strength=0.5",
      vf_extra_input_rgb_8x6,
    ),
  )
  assert_true(
    vf_extra_filter_rejects(
      4,
      2,
      vf_extra8_gbrpf32,
      "gbrpf32le",
      "cas=strength=0.5",
      vf_extra8_input_gbrp_f32_4x2,
    ),
  )
  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra6_yuv410,
      "yuvj410p",
      "cas=strength=0.5",
      vf_extra6_yuv410_input,
    ),
  )
  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra_rgb24,
      "rgb24",
      "dblur=angle=45:radius=1",
      vf_extra_input_rgb_8x6,
    ),
  )
  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra6_yuv410,
      "yuvj410p",
      "dblur=angle=45:radius=1",
      vf_extra6_yuv410_input,
    ),
  )
  assert_true(
    vf_extra_filter_rejects(
      4,
      2,
      vf_extra8_grayf32,
      "grayf32be",
      "dblur=angle=45:radius=1",
      vf_extra8_input_gray_f32_4x2,
    ),
  )
}
