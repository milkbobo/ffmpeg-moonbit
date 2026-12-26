///|
let vf_extra18_gbrapf32 : VideoLayout = PlanarRgb(sample_bytes=4, alpha=true)

///|
let vf_extra18_gbrp16 : VideoLayout = PlanarRgb(sample_bytes=2, alpha=false)

///|
let vf_extra18_gbrap : VideoLayout = PlanarRgb(sample_bytes=1, alpha=true)

///|
let vf_extra18_yuv440 : VideoLayout = PlanarYuv(sample_bytes=1, chroma_w_shift=0, chroma_h_shift=1, alpha=false)

///|
let vf_extra18_yuv410 : VideoLayout = PlanarYuv(sample_bytes=1, chroma_w_shift=2, chroma_h_shift=2, alpha=false)

///|
let vf_extra18_yuv411 : VideoLayout = PlanarYuv(sample_bytes=1, chroma_w_shift=2, chroma_h_shift=0, alpha=false)

///|
let vf_extra18_input_tone_gbrpf32 : String = "000000bfcdcc4c3e0000803f0ad7233c8fc2f53c0ad7a33c0000003f000000400000804000000000cdccccbdcdcc4c3f" +
  "0000c03fcdcc4c3d0000803ecdcc4c40cdcc8c3f9a99193fcdcc4cbe00002040cdcccc3e6666663f3333333f6666e63f" +
  "0ad7233d0ad7a33c8fc2753dcdcc0c409a99993e6666a63f9a99193f3333f33fcdcccc3d0000803f0000004000004040"

///|
let vf_extra18_input_tone_gbrapf32 : String = "000000bfcdcc4c3e0000803fcdcccc3d0ad7233c8fc2f53c0ad7a33cd7a3f03e0000003f00000040000080403d0a573f" +
  "00000000cdccccbdcdcc4c3f52b89e3e0000c03fcdcc4c3d0000803e7b142e3fcdcc4c40cdcc8c3f9a99193f9a99193e" +
  "cdcc4cbe00002040cdcccc3eb81e053f6666663f3333333f6666e63f0ad7633f0ad7233d0ad7a33c8fc2753dec51b83e" +
  "cdcc0c409a99993e6666a63f48e13a3f9a99193f3333f33fcdcccc3dcdcc4c3e0000803f000000400000404085eb113f"

///|
let vf_extra18_input_norm_rgb24 : String = "0b170730723c55cd717a28a69f83dbc4de10e939450e947a33efaf584ae47da519a2004e"

///|
let vf_extra18_input_norm_rgba : String = "0b17073230723c4655cd715a7a28a66e9f83db82c4de1096e93945aa0e947abe33efafd2584ae4e67da519faa2004e0e"

///|
let vf_extra18_input_norm_gbrp16 : String = "d2042a20823bda5632728a8de2a83ac49a37f2524a6ea289faa452c0aadb02f7626aba8512a16abcc2d71af3720eca29"

///|
let vf_extra18_input_norm_rgb48 : String = "b004fc08bc023818242c740ec02b4c4f2c1a483f7472e425d0529c959c315866c4b8543de079ecdb0c49688d14ffc454"

///|
let vf_extra18_input_norm_rgba64 : String = "b004fc08bc02f4013818242c740e9411c02b4c4f2c1a3421483f7472e425d430d0529c959c3174405866c4b8543d1450" +
  "e079ecdb0c49b45f688d14ffc454546f"

///|
let vf_extra18_input_gbrp : String = "0726456483a236557493b2d16584a3c2e10094b3d2f1102f446382a1c0df7392b1d0ef0ea2c1e0ff1e3dd1f00f2e4d6c" +
  "81a0bfdefd1cb0cfee0d2c4bdffe1d3c5b7a0e2d4c6b8aa9"

///|
let vf_extra18_input_gbrap : String = "0724415e7b98b5d2ef0c294663809dbad7f4112e4b6885a2bfdcf91633506d8aa7c4e1fe1b3855728facc9e603203d5a" +
  "7794b1ceeb0825425f7c99b6d3f00d2a4764819ebbd8f5122f4c6986a3c0ddfa1734516e8ba8c5e2ff1c39567390adca"

///|
let vf_extra18_input_yuv420 : String = "00254a6f94b9de0311365b80a5caef1422476c91b6db002533587da2c7ec113644698eb3d8fd2247557a9fc4e90e3358" +
  "11283f563a51687f637a91a85b6875827a8794a199a6b3c0"

///|
let vf_extra18_input_nlmeans_gray : String = "65605b6b66615c6c67625d6d68635e6e69645f5a6a65605b"

///|
let vf_extra18_input_nlmeans_440 : String = "65605b6b66615c6c67625d6d68635e6e60626466686a5d5f80888189827b837c"

///|
let vf_extra18_input_nlmeans_410 : String = "65605b6b66615c6c67625d6d68635e6e788c"

///|
let vf_extra18_input_nlmeans_411 : String = "65605b6b66615c6c67625d6d68635e6e655e646a7d7e7f80"

///|
let vf_extra18_input_norm_f0 : String = "0b170730723c55cd717a28a69f83dbc4de10e939450e947a33efaf584ae47da519a2004e"

///|
let vf_extra18_input_norm_f1 : String = "0582284e9f9997bc0ae0d97b29f6ec72135dbb30ce044d3f4d6ab0968721dfa49228c103"

///|
let vf_extra18_input_norm_f2 : String = "5a14b4855715b09a76dbddd70620383163995ca6fa87e95bb22cbcdd6f1d08b27e33f5df"

///|
let vf_extra18_nlmeans_410_default : String = "64625c6c65635c6c65635d6d66645d6d788c"

///|
let vf_extra18_nlmeans_411_default : String = "64625c6c65635c6c65635d6d66645d6d646065697e7e7f7f"

///|
let vf_extra18_nlmeans_440_default : String = "64625c6c65635c6c65635d6d66645d6d626363646667606181848187827f827e"

///|
let vf_extra18_nlmeans_gbrp_s1 : String = "0726456483a236557493b2d16584a3c2e10094b3d2f1102f446382a1c0df7392b1d0ef0ea2c1e0ff1e3dd1f00f2e4d6c" +
  "81a0bfdefd1cb0cfee0d2c4bdffe1d3c5b7a0e2d4c6b8aa9"

///|
let vf_extra18_nlmeans_gray_default : String = "65605b6b66615c6c67625d6d68635e6e69645f5a6a65605b"

///|
let vf_extra18_nlmeans_gray_even : String = "646261666563626665636267656362666664626165646261"

///|
let vf_extra18_nlmeans_yuv420_custom : String = "00254a6f94b9de0311365a7fa4caef1422476b90b5db002533597ea3c7ec1136446a8fb4d8fd2247557a9fc4e90e3358" +
  "162c43573951688062768da3626c79837a8794a198a2afb9"

///|
let vf_extra18_nlmeans_yuv420_default : String = "00254a6f94b9de0311365b80a5caef1422476c91b6db002533587da2c7ec113644698eb3d8fd2247557a9fc4e90e3358" +
  "11283f563a51687f637a91a85b6875827a8794a199a6b3c0"

///|
let vf_extra18_norm_smooth_f0 : String = "08180530783f58d978802ab1a88aebd0eb0ff83c480b9c8233fdbb5b4ef483ae19ab0052"

///|
let vf_extra18_norm_smooth_f1 : String = "0086264fa5a19ec406ede38027fffb761060c52fda004e3f4e6dba9d8c1fecab9925c900"

///|
let vf_extra18_norm_smooth_f2 : String = "5d0cbb8c5411ba9c79e9e4e002193731619e5fa9ff8ef05cbc26c3eb6e1a04b68133fde8"

///|
let vf_extra18_norm_gbrap_pts : String = "20374e657c93aac1d8243b52698097aec5dc283f566d849badc1d6374c6074889db1c5d93b4f63788ca0b4c82a3e5367" +
  "7892acc6e0142e48627c96b0cae419334d67819bb5cfe91d2f4c6986a3c0ddfa1734516e8ba8c5e2ff1c39567390adca"

///|
let vf_extra18_norm_gbrp16 : String = "3519ef37aa5664751f94d9b294d14ef0e731ea4eee6bf288f5a5f9c2fddf01fdab6ef18a36a77cc3c1df06fc9d0fe22b"

///|
let vf_extra18_norm_gbrp_default : String = "0728496a8bac395a7b9cbdde6b8cadceef009dbedfff1132395a7b9cbdde6b8cadceef009dbedfff1132cff001224364" +
  "7b9cbddeff10adceef002142dfff113253740122436485a6"

///|
let vf_extra18_norm_rgb24_default : String = "0019002b7a3d55dc7b802bb8ab8cf6d5ee0aff3d48039f852effc3594fff83b115ae0052"

///|
let vf_extra18_norm_rgb24_smooth2 : String = "08180530783f58d978802ab1a88aebd0eb0ff83c480b9c8233fdbb5b4ef483ae19ab0052"

///|
let vf_extra18_norm_rgb48le : String = "04101604131dfc26ee27b72bf53dc74b5c3aed54a06f0049e56b7893a557dd8251b74a66d59929dbee74cdb002ff9383"

///|
let vf_extra18_norm_rgba64le : String = "1d036f051801f401a5133c13e60994112c240821b4123421b334d52e821bd4303b45a23c50247440c2556f4a1f2d1450" +
  "49663b58ed35b45fd1760866bb3e546f"

///|
let vf_extra18_norm_rgba_pts : String = "fa000432d1003f46a8007a5a7f00b56e5600f0822c000e96030049aaf70084becd00bfd2a400fae67b0018fa5200530e"

///|
let vf_extra18_tone_clip : String = "8daaaabea5c2753e0000803ff9443e3fe96cdf3cef127c3ca199193fa447783f0000803fb93786358b797a3e20f1543f" +
  "0000803f96c3753d1900803e0000803f0000803fd64eec3e2cc275be0000803fd63f203f6866663faa49083f8583683f" +
  "6a75da3cfb9dc43c8bc3753d11656b3f01a38b3e0000803ff251383f5fbc763f2845183f0000803f0000803f0000803f"

///|
let vf_extra18_tone_gamma : String = "0adc2ebeab432b3e8563d13eb980353fadae403cb487ee3bcb60833e893d7d3f3cbf6a3f588fdb3491411c3ef10c4d3f" +
  "1e25033f53442b3dae63d13d7434743f51c6dc3e769c5f3e1934d2bdb08e823f0ff2123f2d73bc3e1f0baa3ea8e55f3f" +
  "84d35f3c8304893c2f04c93c8f8c603f81d8f03dc43ef23e58a79d3e5daa7b3ff6a00b3f8763d13ef6b31f3f5383763f"

///|
let vf_extra18_tone_gbrap : String = "efee6ebe09a8803eec48bd3ed888083d83c70e3e61d8233cbae9f33c32ef2a3ee24b2b3f9df94c3fa7bdba3f2d5c8f3e" +
  "efee6ebe268b323e2a419e3e8ba0d33df3350d3f2f89883c96aed43d7835713ea340933f89be1b3ffef5783f1dcd4c3d" +
  "efee6ebe744d573f4e63403e557e313e3671c53ef0ee6e3e0f611a3fdfbd9b3e294e163faf55c13e202f653fb0c2f53d" +
  "cdcc0c409a99993e6666a63f48e13a3f9a99193f3333f33fcdcccc3dcdcc4c3e0000803f000000400000404085eb113f"

///|
let vf_extra18_tone_hable : String = "558c43beeb19d53d6c71da3eb2e7493fcaed4c3c45a5023c66b7703ec7338a3f33d2833fd90de534d752343e2b8a633f" +
  "59a9123fbd1ad53c9771da3de1d3873f85ceea3edbf2743e6192c0bde57f8e3f7d08253f4c99c43e093cc43e0a74783f" +
  "f44e7a3c197d2a3c68b5d13c3eca793fa413003e2dae043f086e903ec157893fd5d01c3f7071da3e254d383f59c6883f"

///|
let vf_extra18_tone_linear : String = "daff3fbea699993d0300c03e82dba33f7553383cacc5f53b0a00403e3433f13f5555cd3f9c53c9348cdc483ea883ba3f" +
  "fdff0f3f3c9a993c2800c03db876dc3f3533d33e7966663e5c9999bd34b3f83f8888803fd3ccac3ea895da3e3aa8cb3f" +
  "12c4753c77c5f53bab52b83c04b8ca3f9066e63d9c99f93e7066663e34b3ef3f4544743f0600c03ed54a4d3f843ae03f"

///|
let vf_extra18_tone_linear_default : String = "a4cc4cbd18d7a33cd0cccc3d03c8ae3e4a9d443b1714033bd8cc4c3dd7a3003fb005db3e95bfd6339540563dd6f2c63e" +
  "9699193eb9d7a33bf8cccc3c4d29eb3eb047e13da3c2753dc9d6a3bcd7a3043f2b1a893ef351b83d2b28e93dfa3bd93e" +
  "3c13833bfc13033b739cc43bc03bd83ebbc2f53cba1e053e9ac2753d14aeff3e8b46823ed3cccc3d7dfa5a3e5a2def3e"

///|
let vf_extra18_tone_mobius : String = "32e488bedecc4c3edfc22f3fe8d7413ffacc9f3c3c6a403cd5fdde3e2e4f803f1933813f874c383581495e3e2767593f" +
  "6f564d3fa7cd4c3d01c32f3e8167823f5919373f5f61b43e5a6432be8c4c843f4ec0213f652f1e3f96e6f13e84626d3f" +
  "c839af3cfbd8a33cc0bb283dfed06f3fb2be473e6e69433f7ecb053fd0057f3f7cb2193fe0c22f3fc930633f7aae823f"

///|
let vf_extra18_tone_none : String = "ceffffbedecc4c3e0200803f037a5a409cc4f53c1dd9a33c0700003fcdcca0408ee38840bd3786355de8053f8baf7840" +
  "fcffbf3fa7cd4c3d1b00803ed0f99240cecc8c3fa699193f7bcc4cbecdcca540b6602b406f66663f1bb9913f7cc58740" +
  "0cd8233dfbd8a33c8fc3753d58258740b599993e6866a63fa099193fcdcc9f402ed822400400803f8edc0840587c9540"

///|
let vf_extra18_tone_reinhard : String = "d0ff7fbe6455553e0100203f0f50433f5d4a923c8318323c0800c83e1e12823f28af813fa9c527355355553e8b3e5b3f" +
  "fdff3f3f3556553d2100203e8e64833f7b9e273fecf4a63ebeff1fbe821d863f9f5b223f0300103f2728e83e3b656f3f" +
  "0dd8a33cadacaa3c389a193d5ba2713f8edb363e9dde343f0600f03e0b43813f10461a3f0200203f0a0a5a3fd5c9833f"

///|
test "tonemap matches FFmpeg 9.0.2 references" {

  vf_extra_check(
    4,
    3,
    vf_extra8_gbrpf32,
    "gbrpf32le",
    "tonemap",
    vf_extra18_input_tone_gbrpf32,
    vf_extra18_tone_none,
  )

  vf_extra_check(
    4,
    3,
    vf_extra8_gbrpf32,
    "gbrpf32le",
    "tonemap=tonemap=linear",
    vf_extra18_input_tone_gbrpf32,
    vf_extra18_tone_linear_default,
  )

  vf_extra_check(
    4,
    3,
    vf_extra8_gbrpf32,
    "gbrpf32le",
    "tonemap=tonemap=linear:param=1.5:peak=4",
    vf_extra18_input_tone_gbrpf32,
    vf_extra18_tone_linear,
  )

  vf_extra_check(
    4,
    3,
    vf_extra8_gbrpf32,
    "gbrpf32le",
    "tonemap=tonemap=gamma:peak=5",
    vf_extra18_input_tone_gbrpf32,
    vf_extra18_tone_gamma,
  )

  vf_extra_check(
    4,
    3,
    vf_extra8_gbrpf32,
    "gbrpf32le",
    "tonemap=tonemap=clip:param=1.2:peak=4",
    vf_extra18_input_tone_gbrpf32,
    vf_extra18_tone_clip,
  )

  vf_extra_check(
    4,
    3,
    vf_extra8_gbrpf32,
    "gbrpf32le",
    "tonemap=tonemap=reinhard:param=0.5:peak=4",
    vf_extra18_input_tone_gbrpf32,
    vf_extra18_tone_reinhard,
  )

  vf_extra_check(
    4,
    3,
    vf_extra8_gbrpf32,
    "gbrpf32le",
    "tonemap=tonemap=hable:peak=4",
    vf_extra18_input_tone_gbrpf32,
    vf_extra18_tone_hable,
  )

  vf_extra_check(
    4,
    3,
    vf_extra8_gbrpf32,
    "gbrpf32le",
    "tonemap=tonemap=mobius:param=0.3:peak=4",
    vf_extra18_input_tone_gbrpf32,
    vf_extra18_tone_mobius,
  )

  vf_extra_check(
    4,
    3,
    vf_extra18_gbrapf32,
    "gbrapf32le",
    "tonemap=tonemap=linear:peak=3",
    vf_extra18_input_tone_gbrapf32,
    vf_extra18_tone_gbrap,
  )

}

///|
fn vf_extra18_new_state(n : Int32) -> VideoFrameFilterState {

  {

    dither: Array::makei(n, _ => 0UL),

    fade_state: Array::make(n, 0),

    fade_factor: Array::make(n, 0),

    fade_start_frame: Array::make(n, -1),

    fade_start_time: Array::make(n, -1L),

    noise_states: Array::makei(n, _ => video_noise_runtime_new()),

    scroll_h_pos: Array::make(n, 0.0F),

    scroll_v_pos: Array::make(n, 0.0F),

    scroll_init: Array::make(n, false),

    backgrounds: Array::make(n, (None : Bytes?)),

    lag_old: Array::make(n, ([] : Array[FixedArray[Float]])),

    shuffle_maps: Array::make(n, (None : Option[FixedArray[Int32]])),

    normalize_states: Array::make(n, (None : Option[VideoNormalizeRuntime])),

    tmix_states: Array::make(n, (None : Option[VideoTmixRuntime])),

    frame_index: 0,

    frame_time: 0.0,

    fps_num: 25,

    fps_den: 1,

  }

}

///|
test "normalize matches FFmpeg 9.0.2 references" {

  vf_extra_check(
    4,
    3,
    vf_extra_rgb24,
    "rgb24",
    "normalize",
    vf_extra18_input_norm_rgb24,
    vf_extra18_norm_rgb24_default,
  )

  vf_extra_check(
    4,
    3,
    vf_extra_rgb24,
    "rgb24",
    "normalize=smoothing=2:independence=0.5:strength=0.8",
    vf_extra18_input_norm_rgb24,
    vf_extra18_norm_rgb24_smooth2,
  )

  vf_extra_check(
    6,
    4,
    vf_extra_gbrp,
    "gbrp",
    "normalize",
    vf_extra18_input_gbrp,
    vf_extra18_norm_gbrp_default,
  )

  vf_extra_check(
    6,
    4,
    vf_extra18_gbrap,
    "gbrap",
    "normalize=blackpt=0x112233:whitept=#F0E0D0:independence=0:strength=0.8",
    vf_extra18_input_gbrap,
    vf_extra18_norm_gbrap_pts,
  )

  vf_extra_check(
    4,
    3,
    vf_extra_rgba,
    "rgba",
    "normalize=blackpt=red:whitept=blue:independence=0.5:strength=1",
    vf_extra18_input_norm_rgba,
    vf_extra18_norm_rgba_pts,
  )

  vf_extra_check(
    4,
    2,
    vf_extra18_gbrp16,
    "gbrp16le",
    "normalize=blackpt=0x102030:whitept=white:independence=1:strength=0.75",
    vf_extra18_input_norm_gbrp16,
    vf_extra18_norm_gbrp16,
  )

  vf_extra_check(
    4,
    2,
    vf_extra_rgb48,
    "rgb48le",
    "normalize=blackpt=0x10002000:whitept=white:independence=0.5:strength=0.9",
    vf_extra18_input_norm_rgb48,
    vf_extra18_norm_rgb48le,
  )

  vf_extra_check(
    4,
    2,
    Packed(8),
    "rgba64le",
    "normalize=blackpt=black:whitept=0xE000D000:independence=0.25:strength=0.6",
    vf_extra18_input_norm_rgba64,
    vf_extra18_norm_rgba64le,
  )

  let ops = extract_parse_filters("normalize=smoothing=1:independence=0.5:strength=0.8")

  let state = vf_extra18_new_state(1)

  let frames : Array[String] = [

    vf_extra18_input_norm_f0,

    vf_extra18_input_norm_f1,

    vf_extra18_input_norm_f2,

  ]

  let expects : Array[String] = [

    vf_extra18_norm_smooth_f0,

    vf_extra18_norm_smooth_f1,

    vf_extra18_norm_smooth_f2,

  ]

  for i in 0..<3 {

    let out = video_filter_stateful(

      vf_extra_hex(frames[i]),

      4,

      3,

      vf_extra_rgb24,

      "rgb24",

      ops,

      state,

    ).unwrap()

    assert_eq(

      vf_extra_values(out.data),

      vf_extra_values(vf_extra_hex(expects[i])),

      msg="normalize smoothing frame \{i}",

    )

  }

}

///|
test "nlmeans matches FFmpeg 9.0.2 references" {

  vf_extra_check(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "nlmeans",
    vf_extra18_input_yuv420,
    vf_extra18_nlmeans_yuv420_default,
  )

  vf_extra_check(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "nlmeans=s=2:p=3:pc=1:r=5:rc=3",
    vf_extra18_input_yuv420,
    vf_extra18_nlmeans_yuv420_custom,
  )

  vf_extra_check(
    6,
    4,
    vf_extra_gbrp,
    "gbrp",
    "nlmeans=s=1.5:p=3:r=5",
    vf_extra18_input_gbrp,
    vf_extra18_nlmeans_gbrp_s1,
  )

  vf_extra_check(
    6,
    4,
    vf_extra_gray8,
    "gray",
    "nlmeans",
    vf_extra18_input_nlmeans_gray,
    vf_extra18_nlmeans_gray_default,
  )

  vf_extra_check(
    6,
    4,
    vf_extra_gray8,
    "gray",
    "nlmeans=s=3:p=4:r=6",
    vf_extra18_input_nlmeans_gray,
    vf_extra18_nlmeans_gray_even,
  )

  vf_extra_check(
    4,
    4,
    vf_extra18_yuv440,
    "yuv440p",
    "nlmeans=s=1.2:p=3:r=5",
    vf_extra18_input_nlmeans_440,
    vf_extra18_nlmeans_440_default,
  )

  vf_extra_check(
    4,
    4,
    vf_extra18_yuv410,
    "yuv410p",
    "nlmeans=s=1.2:p=3:r=5",
    vf_extra18_input_nlmeans_410,
    vf_extra18_nlmeans_410_default,
  )

  vf_extra_check(
    4,
    4,
    vf_extra18_yuv411,
    "yuv411p",
    "nlmeans=s=1.2:p=3:r=5",
    vf_extra18_input_nlmeans_411,
    vf_extra18_nlmeans_411_default,
  )

}

///|
test "tonemap, normalize and nlmeans reject invalid options and formats" {

  assert_true(vf_extra_parse_fails("tonemap=tonemap=foo"))

  assert_true(vf_extra_parse_fails("tonemap=tonemap=7"))

  assert_true(vf_extra_parse_fails("tonemap=tonemap=-1"))

  assert_true(vf_extra_parse_fails("tonemap=param=0"))

  assert_true(vf_extra_parse_fails("tonemap=param=-1"))

  assert_true(vf_extra_parse_fails("tonemap=param=foo"))

  assert_true(vf_extra_parse_fails("tonemap=desat=-1"))

  assert_true(vf_extra_parse_fails("tonemap=desat=foo"))

  assert_true(vf_extra_parse_fails("tonemap=peak=-0.5"))

  assert_true(vf_extra_parse_fails("tonemap=peak=foo"))

  assert_true(vf_extra_parse_fails("tonemap=unknown=1"))

  assert_true(vf_extra_parse_fails("tonemap=none:1:2:3:4"))

  assert_true(vf_extra_parse_fails("normalize=blackpt=notacolor"))

  assert_true(vf_extra_parse_fails("normalize=whitept=#12345"))

  assert_true(vf_extra_parse_fails("normalize=smoothing=-1"))

  assert_true(vf_extra_parse_fails("normalize=smoothing=268435456"))

  assert_true(vf_extra_parse_fails("normalize=smoothing=foo"))

  assert_true(vf_extra_parse_fails("normalize=independence=-0.1"))

  assert_true(vf_extra_parse_fails("normalize=independence=1.1"))

  assert_true(vf_extra_parse_fails("normalize=independence=foo"))

  assert_true(vf_extra_parse_fails("normalize=strength=2"))

  assert_true(vf_extra_parse_fails("normalize=strength=foo"))

  assert_true(vf_extra_parse_fails("normalize=unknown=1"))

  assert_true(vf_extra_parse_fails("normalize=red:blue:1:0.5:0.5:extra"))

  assert_true(vf_extra_parse_fails("nlmeans=s=0.5"))

  assert_true(vf_extra_parse_fails("nlmeans=s=31"))

  assert_true(vf_extra_parse_fails("nlmeans=s=foo"))

  assert_true(vf_extra_parse_fails("nlmeans=p=-1"))

  assert_true(vf_extra_parse_fails("nlmeans=p=100"))

  assert_true(vf_extra_parse_fails("nlmeans=pc=-1"))

  assert_true(vf_extra_parse_fails("nlmeans=pc=100"))

  assert_true(vf_extra_parse_fails("nlmeans=r=-1"))

  assert_true(vf_extra_parse_fails("nlmeans=r=100"))

  assert_true(vf_extra_parse_fails("nlmeans=rc=-1"))

  assert_true(vf_extra_parse_fails("nlmeans=rc=100"))

  assert_true(vf_extra_parse_fails("nlmeans=unknown=1"))

  assert_true(vf_extra_parse_fails("nlmeans=1:7:0:15:0:extra"))

  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra_yuv420,
      "yuv420p",
      "tonemap",
      vf_extra_input_8x6,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      6,
      4,
      vf_extra_gbrp,
      "gbrp",
      "tonemap",
      vf_extra18_input_gbrp,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      4,
      3,
      vf_extra8_gbrpf32,
      "gbrpf32be",
      "tonemap",
      vf_extra18_input_tone_gbrpf32,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra_yuv420,
      "yuv420p",
      "normalize",
      vf_extra_input_8x6,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      6,
      4,
      vf_extra_gray8,
      "gray",
      "normalize",
      vf_extra_input_gray8,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      4,
      3,
      vf_extra8_gbrpf32,
      "gbrpf32le",
      "normalize",
      vf_extra18_input_tone_gbrpf32,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      4,
      3,
      vf_extra18_gbrapf32,
      "gbrapf32le",
      "normalize",
      vf_extra18_input_tone_gbrapf32,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra_rgb24,
      "rgb24",
      "nlmeans",
      vf_extra_input_rgb_8x6,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      4,
      3,
      vf_extra_rgba,
      "rgba",
      "nlmeans",
      vf_extra18_input_norm_rgba,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      6,
      4,
      vf_extra18_gbrap,
      "gbrap",
      "nlmeans",
      vf_extra18_input_gbrap,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      4,
      3,
      vf_extra8_gbrpf32,
      "gbrpf32le",
      "nlmeans",
      vf_extra18_input_tone_gbrpf32,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      4,
      3,
      vf_extra_yuv444p10,
      "yuv444p10le",
      "nlmeans",
      vf_extra_input_444p10,
    ),
  )

}
