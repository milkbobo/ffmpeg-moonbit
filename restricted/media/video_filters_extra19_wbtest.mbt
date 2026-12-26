///|
let vf_extra19_yuva444 : VideoLayout = PlanarYuv(sample_bytes=1, chroma_w_shift=0, chroma_h_shift=0, alpha=true)

///|
let vf_extra19_yuva444p10 : VideoLayout = PlanarYuv(sample_bytes=2, chroma_w_shift=0, chroma_h_shift=0, alpha=true)

///|
let vf_extra19_gbrap : VideoLayout = PlanarRgb(sample_bytes=1, alpha=true)

///|
let vf_extra19_gbrap16 : VideoLayout = PlanarRgb(sample_bytes=2, alpha=true)

///|
let vf_extra19_gbrapf32 : VideoLayout = PlanarRgb(sample_bytes=4, alpha=true)

///|
let vf_extra19_packed4 : VideoLayout = Packed(4)

///|
let vf_extra19_input_xbr : String = "0000ff000000ff0000ff0000ff0000000000ff008080800000ff0000ff00000000000000ffffff0000ff0000e0204000" +
  "00000000ffffff001432c800e0204000"

///|
let vf_extra19_input_premul_yuva444 : String = "11283f566d849bb2c9e0f70e6483a2c1e0ff1e3d5c7b9ab93c6b9ac9f8275685b4e3124100114080c8ff01fe32dc6fb4"

///|
let vf_extra19_input_premul_gbrap : String = "0b2845627f9cb9d6f3102d4a6784a1bedbf815324f6c89a66589add1f5193d6185a9cdf115395d81a5c9ed1135597da1" +
  "bfea15406b96c1ec17426d98c3ee19446f9ac5f01b46719c00ff8040c001fe0a141e28323c46505a646e78828c96a0aa"

///|
let vf_extra19_input_premul_gbrapf32 : String = "cdcc4cbeb81e05be8fc275bd0ad7233c0ad7a33d9a99193eae47613ee17a943eec51b83ef628dc3e0000003f85eb113f" +
  "cdcccc3d7b142e3e8fc2753e52b89e3e5c8fc23e6666e63eb81e053f3d0a173fc3f5283f48e13a3fcdcc4c3f52b85e3f" +
  "cdcccc3ed7a3f03e713d0a3ff6281c3f7b142e3f0000403f85eb513f0ad7633f8fc2753f0ad7833fcdcc8c3f8fc2953f" +
  "000000000000803e0000003f0000403f0000803f0000a03fcdcccc3d6666663f00000000cdcccc3e9a99193fcdcc4c3f"

///|
let vf_extra19_input_premul_yuva444p10 : String = "11006400b7000a015d01b00103025602a902fc024f03a2032c019b010a027902e8025703c6033500a40013018201f101" +
  "3c006b009a00c900f800270156018501b401e3011202410200000100ff000002ff03400020030a001400840390010903"

///|
let vf_extra19_input_premul_gbrap16 : String = "d204c123b0429f618e807d9f6cbe5bdd9a3789567875679456b345d234f12310626a518940a82fc71ee60d05fc23eb42" +
  "00000100ffff0080004000c0070060ea"

///|
let vf_extra19_input_premul_yuva444p9 : String = "07003c007100a600db00100145017a016400ab00f20039018001c7010e005500c800e50002011f013c01590176019301" +
  "00000100ff0100010300f40180008001"

///|
let vf_extra19_input_premul_gbrap10 : String = "1100940017019a011d02a0022303a6030b018e011102940217039a031d00a000050288020b038e031100940017019a01" +
  "00000100ff0300020500840300010003"

///|
let vf_extra19_premul_dynamic_gbrapf32 : String = "cdcc4cbeb81e05be8fc275bd0ad7233c0ad7a33d9a99193eae47613ee17a943eec51b83ef628dc3e0000003f85eb113f" +
  "cdcccc3d7b142e3e8fc2753e52b89e3e5c8fc23e6666e63eb81e053f3d0a173fc3f5283f48e13a3fcdcc4c3f52b85e3f" +
  "cdcccc3ed7a3f03e713d0a3ff6281c3f7b142e3f0000403f85eb513f0ad7633f8fc2753f0ad7833fcdcc8c3f8fc2953f" +
  "000000000000803e0000003f0000403f0000803f0000a03fcdcccc3d6666663f00000000cdcccc3e9a99193fcdcc4c3f"

///|
let vf_extra19_premul_gbrap : String = "002823195f01b8081302070e18243243566b0a192b3f566e00885734b8003d040a14202f05101d2d40566f091d344e6b" +
  "00e90b105001bf090208111e2e4108182b425c7a0f29476800ff8040c001fe0a141e28323c46505a646e78828c96a0aa"

///|
let vf_extra19_premul_gbrap10 : String = "000000001701cd0003004f02c900bd020000000010024a0104002a0307007800000001000a03c7010000820046003401" +
  "00000100ff0300020500840300010003"

///|
let vf_extra19_premul_gbrap16 : String = "00000000b042d03024209e770500a8ca000000007875344ad62cb49d0700c60e000001003fa898638839ca030100443d" +
  "00000100ffff0080004000c0070060ea"

///|
let vf_extra19_premul_gbrap_planes : String = "002823195f01b8081302070e18243243566b0a192b3f566e6589add1f5193d6185a9cdf115395d81a5c9ed1135597da1" +
  "00e90b105001bf090208111e2e4108182b425c7a0f29476800ff8040c001fe0a141e28323c46505a646e78828c96a0aa"

///|
let vf_extra19_premul_gbrapf32 : String = "00000080b81e05bd8fc2f5bc8fc2f53b0ad7a33d0000403e5839b43ccaa1853e00000000c520303e9a99993ed578e93e" +
  "000000007b142e3d8fc2f53d7b146e3e5c8fc23e0000103ff3fd543d9def073f000000000781953e90c2f53e0f2d323f" +
  "00000000d7a3f03d713d8a3e713dea3e7b142e3f0000703f9eefa73d550e4d3f00000000aaf1d23ec3f5283fb29d6f3f" +
  "000000000000803e0000003f0000403f0000803f0000a03fcdcccc3d6666663f00000000cdcccc3e9a99193fcdcc4c3f"

///|
let vf_extra19_premul_yuva444 : String = "10121c33598411b134c3740f808088a0cbfe7f3d787b8ba8807e86a4dd277f848ad5505300114080c8ff01fe32dc6fb4"

///|
let vf_extra19_premul_yuva444_planes : String = "10121c33598411b134c3740f808088a0cbfe7f3d787b8ba83c6b9ac9f8275685b4e3124100114080c8ff01fe32dc6fb4"

///|
let vf_extra19_premul_yuva444p10 : String = "400040005e00a5005d015700a00145004c00a7027201d1020002ff0102023c02e70215026203fb01f9012f01ce01f401" +
  "0002ff01a6016401f800f2017b01fe01fe01e6010702310200000100ff000002ff03400020030a001400840390010903"

///|
let vf_extra19_premul_yuva444p9 : String = "200020007100630021000a01690024010001ff00f2001c010001c201c3007f000001ff0001010f01000156011d016e01" +
  "00000100ff0100010300f40180008001"

///|
let vf_extra19_unpremul_gbrap : String = "0b2889ffa8ffb9ffff88ffffffffffffffff2c628fb7daf96589ffffffff3dffffffffff59cfffffffffff216097c7f1" +
  "bfea29ff8effc1ffffffffffffff4fc0ffffffff3177b4ea00ff8040c001fe0a141e28323c46505a646e78828c96a0aa"

///|
let vf_extra19_unpremul_gbrap10 : String = "1100ff0317013303ff03fb02ff03ff030b01ff031102ff03ff03ff037300d5000502ff030b03ff03ff03a800ff032202" +
  "00000100ff0300020500840300010003"

///|
let vf_extra19_unpremul_gbrap16 : String = "d204ffffb0423dc3ffffa5d4ffffc6f19a37ffff7875ffffffffffffffffa011626affff40a8ffffffffbb06ffff1749" +
  "00000100ffff0080004000c0070060ea"

///|
let vf_extra19_unpremul_gbrapf32 : String = "cdcc4cbeb81e05bf8fc2f5bd0d745a3c0ad7a33d90c2f53dcdcc0c4050faa43eec51b83e9a99893f5555553f6666363f" +
  "cdcccc3d7b142e3f8fc2f53e6da0d33e5c8fc23eeb51b83e6666a6407dd2273fc3f5283f9a99e93faaaaaa3f33338b3f" +
  "cdcccc3ed7a3f03f713d8a3f9d36503f7b142e3f9a99193f33330341d3277d3f8fc2753fcccc2440aaaaea3f3333bb3f" +
  "000000000000803e0000003f0000403f0000803f0000a03fcdcccc3d6666663f00000000cdcccc3e9a99193fcdcc4c3f"

///|
let vf_extra19_unpremul_yuva444 : String = "11ffcb9b8684ffb2ffffff1064adfffffaffe23dc97bbbd03c45e7ffff27aa85fff2842700114080c8ff01fe32dc6fb4"

///|
let vf_extra19_unpremul_yuva444p10 : String = "1100ff031d02d3015d01ff038002ff03ff035b03ff03ff032c0100002802f102e802ff03ff0300000000f300be00ed01" +
  "3c00000000000000f8000000270100000000e0012e02550200000100ff000002ff03400020030a001400840390010903"

///|
let vf_extra19_unpremul_yuva444p9 : String = "0700ff0171002b01ff011501ff01ec0164000000f2007101ff01cb0100001d00c800000002013d01ff015a01ff01c301" +
  "00000100ff0100010300f40180008001"

///|
let vf_extra19_xbr2 : String = "0000ff000000ff000000ff000000ff0000ff000000ff0000ff000000ff0000000000ff000000ff000000ff004040bf00" +
  "00ff000000ff0000ff000000ff0000000000ff000000ff004040bf008080800000ff000000ff0000ff000000ff000000" +
  "0000ff004040bf00808080008080800000ff000000ff0000ef102000ff00000000000000000000009f9f9f00bfbfbf00" +
  "00ff000000ff0000e0204000e02040000000000000000000dfdfdf00ffffff000a9864000a986400e0204000e0204000" +
  "0000000000000000ffffff00ffffff001432c8001432c800e0204000e02040000000000000000000ffffff00ffffff00" +
  "1432c8001432c800e0204000e0204000"

///|
let vf_extra19_xbr3 : String = "0000ff000000ff000000ff000000ff000000ff000000ff0000ff000000ff000000ff0000ff000000ff000000ff000000" +
  "0000ff000000ff000000ff000000ff000000ff001010ef0000ff000000ff000000ff0000ff000000ff000000ff000000" +
  "0000ff000000ff000000ff000000ff001010ef0070708f0000ff000000ff000000ff0000ff000000ff000000ff000000" +
  "0000ff000000ff000000ff001010ef0070708f008080800000ff000000ff000000ff0000ff000000ff000000ff000000" +
  "0000ff000000ff001010ef0070708f00808080008080800000ff000000ff000000ff0000fb040800ff000000ff000000" +
  "0000ff001010ef0070708f0080808000808080008080800000ff000000ff000000ff0000e31c3800fb040800ff000000" +
  "00000000000000000000000080808000c7c7c7008080800000ff000000ff000000ff0000e0204000e0204000e0204000" +
  "0000000000000000000000009f9f9f00ffffff009f9f9f0002e5190000ff000002e51900e0204000e0204000e0204000" +
  "000000000000000000000000dfdfdf00ffffff00dfdfdf00114baf0004ce2e00114baf00e0204000e0204000e0204000" +
  "000000000000000000000000ffffff00ffffff00ffffff001432c8001432c8001432c800e0204000e0204000e0204000" +
  "000000000000000000000000ffffff00ffffff00ffffff001432c8001432c8001432c800e0204000e0204000e0204000" +
  "000000000000000000000000ffffff00ffffff00ffffff001432c8001432c8001432c800e0204000e0204000e0204000"

///|
let vf_extra19_xbr4 : String = "0000ff000000ff000000ff000000ff000000ff000000ff000000ff000000ff0000ff000000ff000000ff000000ff0000" +
  "ff000000ff000000ff000000ff0000000000ff000000ff000000ff000000ff000000ff000000ff000000ff000000ff00" +
  "00ff000000ff000000ff000000ff0000ff000000ff000000ff000000ff0000000000ff000000ff000000ff000000ff00" +
  "0000ff000000ff000000ff004040bf0000ff000000ff000000ff000000ff0000ff000000ff000000ff000000ff000000" +
  "0000ff000000ff000000ff000000ff000000ff000000ff004040bf008080800000ff000000ff000000ff000000ff0000" +
  "ff000000ff000000ff000000ff0000000000ff000000ff000000ff000000ff000000ff004040bf008080800080808000" +
  "00ff000000ff000000ff000000ff0000ff000000ff000000ff000000ff0000000000ff000000ff000000ff000000ff00" +
  "4040bf0080808000808080008080800000ff000000ff000000ff000000ff0000ff000000ff000000ff000000ff000000" +
  "0000ff000000ff000000ff004040bf008080800080808000808080008080800000ff000000ff000000ff000000ff0000" +
  "ef102000ff000000ff000000ff0000000000ff000000ff004040bf008080800080808000808080008080800080808000" +
  "00ff000000ff000000ff000000ff0000e0204000ef102000ff000000ff00000000000000000000000000000000000000" +
  "808080009f9f9f00ffffff00bfbfbf0000ff000000ff000000ff000000ff0000e0204000e0204000e0204000e0204000" +
  "0000000000000000000000000000000080808000dfdfdf00ffffff00ffffff0000ff000000ff000000ff000000ff0000" +
  "e0204000e0204000e0204000e0204000000000000000000000000000000000009f9f9f00ffffff00ffffff00ffffff00" +
  "0a98640000ff000000ff00000a986400e0204000e0204000e0204000e020400000000000000000000000000000000000" +
  "dfdfdf00ffffff00ffffff00ffffff001432c8000a9864000a9864001432c800e0204000e0204000e0204000e0204000" +
  "00000000000000000000000000000000ffffff00ffffff00ffffff00ffffff001432c8001432c8001432c8001432c800" +
  "e0204000e0204000e0204000e020400000000000000000000000000000000000ffffff00ffffff00ffffff00ffffff00" +
  "1432c8001432c8001432c8001432c800e0204000e0204000e0204000e020400000000000000000000000000000000000" +
  "ffffff00ffffff00ffffff00ffffff001432c8001432c8001432c8001432c800e0204000e0204000e0204000e0204000" +
  "00000000000000000000000000000000ffffff00ffffff00ffffff00ffffff001432c8001432c8001432c8001432c800" +
  "e0204000e0204000e0204000e0204000"

///|
test "xbr matches FFmpeg 9.0.2 references" {

  vf_extra_check_dims(
    4,
    4,
    vf_extra19_packed4,
    "bgr0",
    "xbr=n=2",
    vf_extra19_input_xbr,
    8,
    8,
    vf_extra19_xbr2,
  )

  vf_extra_check_dims(
    4,
    4,
    vf_extra19_packed4,
    "bgr0",
    "xbr",
    vf_extra19_input_xbr,
    12,
    12,
    vf_extra19_xbr3,
  )

  vf_extra_check_dims(
    4,
    4,
    vf_extra19_packed4,
    "bgr0",
    "xbr=n=4",
    vf_extra19_input_xbr,
    16,
    16,
    vf_extra19_xbr4,
  )

}

///|
test "premultiply matches FFmpeg 9.0.2 references" {

  vf_extra_check(
    4,
    3,
    vf_extra19_yuva444,
    "yuva444p",
    "premultiply=inplace=1",
    vf_extra19_input_premul_yuva444,
    vf_extra19_premul_yuva444,
  )

  vf_extra_check(
    4,
    3,
    vf_extra19_yuva444,
    "yuva444p",
    "premultiply=inplace=1:planes=3",
    vf_extra19_input_premul_yuva444,
    vf_extra19_premul_yuva444_planes,
  )

  vf_extra_check(
    6,
    4,
    vf_extra19_gbrap,
    "gbrap",
    "premultiply=inplace=1",
    vf_extra19_input_premul_gbrap,
    vf_extra19_premul_gbrap,
  )

  vf_extra_check(
    6,
    4,
    vf_extra19_gbrap,
    "gbrap",
    "premultiply=inplace=1:planes=5",
    vf_extra19_input_premul_gbrap,
    vf_extra19_premul_gbrap_planes,
  )

  vf_extra_check(
    4,
    3,
    vf_extra19_gbrapf32,
    "gbrapf32le",
    "premultiply=inplace=1",
    vf_extra19_input_premul_gbrapf32,
    vf_extra19_premul_gbrapf32,
  )

  vf_extra_check(
    4,
    3,
    vf_extra19_gbrapf32,
    "gbrapf32le",
    "premultiply_dynamic",
    vf_extra19_input_premul_gbrapf32,
    vf_extra19_premul_dynamic_gbrapf32,
  )

  vf_extra_check(
    4,
    3,
    vf_extra19_yuva444p10,
    "yuva444p10le",
    "premultiply=inplace=1",
    vf_extra19_input_premul_yuva444p10,
    vf_extra19_premul_yuva444p10,
  )

  vf_extra_check(
    4,
    2,
    vf_extra19_gbrap16,
    "gbrap16le",
    "premultiply=inplace=1",
    vf_extra19_input_premul_gbrap16,
    vf_extra19_premul_gbrap16,
  )

  vf_extra_check(
    4,
    2,
    vf_extra19_yuva444p10,
    "yuva444p9le",
    "premultiply=inplace=1",
    vf_extra19_input_premul_yuva444p9,
    vf_extra19_premul_yuva444p9,
  )

  vf_extra_check(
    4,
    2,
    vf_extra19_gbrap16,
    "gbrap10le",
    "premultiply=inplace=1",
    vf_extra19_input_premul_gbrap10,
    vf_extra19_premul_gbrap10,
  )

}

///|
test "unpremultiply matches FFmpeg 9.0.2 references" {

  vf_extra_check(
    4,
    3,
    vf_extra19_yuva444,
    "yuva444p",
    "unpremultiply=inplace=1",
    vf_extra19_input_premul_yuva444,
    vf_extra19_unpremul_yuva444,
  )

  vf_extra_check(
    6,
    4,
    vf_extra19_gbrap,
    "gbrap",
    "unpremultiply=inplace=1",
    vf_extra19_input_premul_gbrap,
    vf_extra19_unpremul_gbrap,
  )

  vf_extra_check(
    4,
    3,
    vf_extra19_gbrapf32,
    "gbrapf32le",
    "unpremultiply=inplace=1",
    vf_extra19_input_premul_gbrapf32,
    vf_extra19_unpremul_gbrapf32,
  )

  vf_extra_check(
    4,
    3,
    vf_extra19_yuva444p10,
    "yuva444p10le",
    "unpremultiply=inplace=1",
    vf_extra19_input_premul_yuva444p10,
    vf_extra19_unpremul_yuva444p10,
  )

  vf_extra_check(
    4,
    2,
    vf_extra19_gbrap16,
    "gbrap16le",
    "unpremultiply=inplace=1",
    vf_extra19_input_premul_gbrap16,
    vf_extra19_unpremul_gbrap16,
  )

  vf_extra_check(
    4,
    2,
    vf_extra19_yuva444p10,
    "yuva444p9le",
    "unpremultiply=inplace=1",
    vf_extra19_input_premul_yuva444p9,
    vf_extra19_unpremul_yuva444p9,
  )

  vf_extra_check(
    4,
    2,
    vf_extra19_gbrap16,
    "gbrap10le",
    "unpremultiply=inplace=1",
    vf_extra19_input_premul_gbrap10,
    vf_extra19_unpremul_gbrap10,
  )

}

///|
test "xbr and premultiply reject invalid options and formats" {

  assert_true(vf_extra_parse_fails("xbr=n=1"))

  assert_true(vf_extra_parse_fails("xbr=n=5"))

  assert_true(vf_extra_parse_fails("xbr=n=foo"))

  assert_true(vf_extra_parse_fails("xbr=unknown=1"))

  assert_true(vf_extra_parse_fails("xbr=2:3"))

  assert_true(vf_extra_parse_fails("premultiply=planes=-1"))

  assert_true(vf_extra_parse_fails("premultiply=planes=16"))

  assert_true(vf_extra_parse_fails("premultiply=planes=foo"))

  assert_true(vf_extra_parse_fails("premultiply=inplace=foo"))

  assert_true(vf_extra_parse_fails("premultiply=inplace=2"))

  assert_true(vf_extra_parse_fails("premultiply=unknown=1"))

  assert_true(vf_extra_parse_fails("premultiply=15:1:extra"))

  assert_true(vf_extra_parse_fails("unpremultiply=planes=16"))

  assert_true(vf_extra_parse_fails("premultiply_dynamic=planes=foo"))

  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra_rgb24,
      "rgb24",
      "xbr",
      vf_extra_input_rgb_8x6,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      4,
      4,
      vf_extra19_packed4,
      "0rgb",
      "xbr",
      vf_extra19_input_xbr,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra_yuv420,
      "yuv420p",
      "xbr",
      vf_extra_input_8x6,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      6,
      4,
      vf_extra19_gbrap,
      "gbrap",
      "premultiply",
      vf_extra19_input_premul_gbrap,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      6,
      4,
      vf_extra19_gbrap,
      "gbrap",
      "unpremultiply",
      vf_extra19_input_premul_gbrap,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      6,
      4,
      vf_extra_gbrp,
      "gbrp",
      "premultiply=inplace=1",
      vf_extra_input_gbrp_6x4,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra_yuva420,
      "yuva420p",
      "premultiply=inplace=1",
      vf_extra_input_yuva420,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra_rgb24,
      "rgb24",
      "unpremultiply=inplace=1",
      vf_extra_input_rgb_8x6,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra_rgb24,
      "rgb24",
      "premultiply_dynamic",
      vf_extra_input_rgb_8x6,
    ),
  )

}
