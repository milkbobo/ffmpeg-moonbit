///|
fn video_more2_digit(code : UInt16) -> Int {
  let value = code.to_int()
  if value >= 48 && value <= 57 {
    value - 48
  } else if value >= 97 && value <= 102 {
    value - 87
  } else {
    value - 55
  }
}

///|
fn video_more2_bytes(text : String) -> Bytes {
  let count = text.length() / 2
  let values : Array[Byte] = Array::makei(count, i => {
    let high = video_more2_digit(text[i * 2])
    let low = video_more2_digit(text[i * 2 + 1])
    ((high << 4) | low).to_byte()
  })
  Bytes::from_array(values)
}

///|
fn video_more2_values(data : Bytes) -> Array[Int] {
  Array::makei(data.length(), i => data[i].to_int() & 0xFF)
}

///|
fn video_more2_check(
  width : Int32,
  height : Int32,
  layout : VideoLayout,
  format : String,
  filter : String,
  input_hex : String,
  output_hex : String,
) -> Unit raise {
  let out = video_filter(
    video_more2_bytes(input_hex),
    width,
    height,
    layout,
    format,
    extract_parse_filters(filter),
  ).unwrap()
  assert_eq(
    video_more2_values(out.data),
    video_more2_values(video_more2_bytes(output_hex)),
    msg=filter,
  )
}

///|
test "colorlevels and swapuv match old FFmpeg vectors" {
  let rgb24 = Packed(3)
  let rgba = Packed(4)
  let rgb48 = Packed(6)
  let yuv420 = PlanarYuv(
    sample_bytes=1,
    chroma_w_shift=1,
    chroma_h_shift=1,
    alpha=false,
  )
  let yuv420ten = PlanarYuv(
    sample_bytes=2,
    chroma_w_shift=1,
    chroma_h_shift=1,
    alpha=false,
  )
  let yuva444 = PlanarYuv(
    sample_bytes=1,
    chroma_w_shift=0,
    chroma_h_shift=0,
    alpha=true,
  )
  video_more2_check(
    4,
    4,
    rgb24,
    "rgb24",
    "colorlevels=rimin=0.1:gimin=0.2:bimin=0.05:rimax=0.9:gimax=0.8:bimax=0.95:romin=0.05:gomin=0.1:romax=0.9:gomax=0.85",
    "5a94eacffdae1566a1df5edda661bbcfcee342908af423d45940618038f136b653e6995f709868aab5dd0757dde596c2",
    "5193f6cdffb30759a4de4fe7a153c1cddbee378e8bf406dd502a5d7920fd2abd4de5995b689865a6bce70046e7e495c9",
  )
  video_more2_check(
    4,
    4,
    rgba,
    "rgba",
    "colorlevels=rimin=0.1:aimin=0.2:rimax=0.9:aimax=0.8:romin=0.05:aomin=0.1:romax=0.95:aomax=0.9",
    "5aab99d8a86e845123eed28da055f646f5e68e733b84cfe777b1fa44078fccde4a81ff4b4b6a4ed070c097e678e5fc7f3f7338d3228072c7e6f84d528e93035e",
    "54ab99f5ac6e844117eed291a355f633ffe68e6f3284cfff75b1fa30008fccfd4281ff39446a4eeb6dc097ff76e5fc7f367338ef158072dff2f84d438f930353",
  )
  video_more2_check(
    4,
    4,
    rgba,
    "bgr0",
    "colorlevels=rimin=-1:gimax=-1:romin=0.1:bomax=0.8",
    "5ac349e2522df23ca6fd463c9a4930bd1deada56ec147bf995229409d62d6306411d6537263d34f52ca4267412e4623d8cce69af2f493d31dd899bf734220386",
    "48c45900412df30084fe56007b49420017ebdd00bc14870077229d00ab2d7100341d73001e3d460023a539000ee5700070cf760025494e00b08aa40029221a00",
  )
  video_more2_check(
    4,
    3,
    rgb48,
    "rgb48le",
    "colorlevels=rimin=0.125:gimax=0.75:romax=0.9:gomax=0.8",
    "5adaf8ebfded6126280bbaeb943c6b3544ee27399da4260bb3932dcda5cbf92d37b8ca24020f1a1be788b503ade4c7fbd8299a8b3b11089ad419ea9cd9b103ad266133835c0ee475",
    "adbfb3fbfded8f06e60bbaeb651dfa3844eedf1996af260b0177dadaa5cb5f0e7fc4ca240000e81ce7880000ecf3c7fb200ae8943b11847d8c1bea9c04968bb826610866510fe475",
  )
  video_more2_check(
    4,
    4,
    yuv420,
    "yuv420p",
    "swapuv",
    "5af1a7f5a8accf11aa1a2e9a8e30a5ac6bf2731c4e34d21e",
    "5af1a7f5a8accf11aa1a2e9a8e30a5ac4e34d21e6bf2731c",
  )
  video_more2_check(
    3,
    3,
    yuva444,
    "yuva444p",
    "swapuv",
    "5a0857fe526b3dfb2c29a34a8824df2392f6c0ffffc47d30ef7560564407267d24ee96fc",
    "5a0857fe526b3dfb2cc0ffffc47d30ef756029a34a8824df2392f6564407267d24ee96fc",
  )
  video_more2_check(
    4,
    4,
    yuv420ten,
    "yuv420p10le",
    "swapuv",
    "5a1f0608fd2bace6ae3717f982171a9bb9fa0ce2b05429430de6fa1a13a6bca51b8afce89386cc8b1a3363ae7de4f835",
    "5a1f0608fd2bace6ae3717f982171a9bb9fa0ce2b05429430de6fa1a13a6bca51a3363ae7de4f8351b8afce89386cc8b",
  )
  video_more2_check(
    4,
    4,
    rgb24,
    "rgb24",
    "colorlevels=rimin=0.1:rimax=0.9:romax=0.8,hflip",
    "5bf02f5dfce68d2443bc2c234da828cd1a1dbcdee86531e81ce05e025d34060ac7ff8f3649ece2ddb2356cb1ece18be3",
    "a22c2373244343fce641f02f4b31e8a2dee8b31a1d33a828e58f36000ac7005d3402e05ec78be352b1ecc3b2352fece2",
  )
}

///|
test "chromakey and convolution match old FFmpeg vectors" {
  let yuva420 = PlanarYuv(
    sample_bytes=1,
    chroma_w_shift=1,
    chroma_h_shift=1,
    alpha=true,
  )
  let yuva422 = PlanarYuv(
    sample_bytes=1,
    chroma_w_shift=1,
    chroma_h_shift=0,
    alpha=true,
  )
  let yuva444 = PlanarYuv(
    sample_bytes=1,
    chroma_w_shift=0,
    chroma_h_shift=0,
    alpha=true,
  )
  let yuv420 = PlanarYuv(
    sample_bytes=1,
    chroma_w_shift=1,
    chroma_h_shift=1,
    alpha=false,
  )
  let gbrap = PlanarRgb(sample_bytes=1, alpha=true)
  let gray = Packed(1)
  video_more2_check(
    4,
    4,
    yuva420,
    "yuva420p",
    "chromakey=color=#00ff00:similarity=0.1:blend=0.3",
    "5a37b511a7ea1ad031468ba87c0b5412e1fe59c561e4d4552b5793dfe34453cc122561d46f59b2b1",
    "5a37b511a7ea1ad031468ba87c0b5412e1fe59c561e4d455cdffffffffffffffffffffffffffffff",
  )
  video_more2_check(
    4,
    4,
    yuva444,
    "yuva444p",
    "chromakey=color=red:similarity=0.25:blend=0.5",
    "5b4e641b52aa88bbb355ff5876ff8f890802a5a81274806749c82ca3b2e2e9f408c0c7c14a2b98d691fb81cbb2e3c3b155ee90d87cf9ffa8a8ec71d6167c0374",
    "5b4e641b52aa88bbb355ff5876ff8f890802a5a81274806749c82ca3b2e2e9f408c0c7c14a2b98d691fb81cbb2e3c3b12b5a16008ca9623893a1896695a0a9ac",
  )
  video_more2_check(
    4,
    4,
    yuva422,
    "yuva422p",
    "chromakey=color=0x006496:yuv=1:similarity=0.2:blend=0.2",
    "5b651424fd69f7a53564730770f2c9012f06f18bc3042c7a673ac6678180801cff5b2dad25fe7efc4cde115a4de3296f",
    "5b651424fd69f7a53564730770f2c9012f06f18bc3042c7a673ac6678180801c00605142ccfff4e6f7f2e6d9d7faffff",
  )
  video_more2_check(
    6,
    4,
    yuv420,
    "yuv420p",
    "convolution=0m=0 -1 0 -1 5 -1 0 -1 0",
    "5b7cc32ea7286590b772e7b66ae6047856093e6e7394d78c85ab5f2c511e1643f6f79399",
    "052eff00ff001452ff00ffff00ff00f800000000ffaafffc85ab5f2c511e1643f6f79399",
  )
  video_more2_check(
    4,
    4,
    gbrap,
    "gbrap",
    "convolution=0m=1 1 1 1 1 1 1 1 1:0rdiv=9:3m=1 2 1 2 4 2 1 2 1:3rdiv=16",
    "5b94723752e8d37a3a815b6665da3eef7d0d8a512424839ea31cf9f020bcac6bec92f885dca34a47c4a62f7782e2f4eb3afe246ca3515fe48d9e5bc5062902ec",
    "ffffffffffffffffffffffffffffffff7d0d8a512424839ea31cf9f020bcac6bec92f885dca34a47c4a62f7782e2f4ebffffffffffffffffffffffffffffffff",
  )
  video_more2_check(
    6,
    4,
    gray,
    "gray8",
    "convolution=0m=1 2 3 2 1 2 4 5 4 2 3 5 6 5 3 2 4 5 4 2 1 2 3 2 1:0rdiv=64:0bias=1.5",
    "5bab2241fca74265bc90d0155fcd7967a511d735d5b52eb1",
    "ffffffffffffffffffffffffffffffffffffffffffffffff",
  )
  video_more2_check(
    6,
    4,
    yuv420,
    "yuv420p",
    "swapuv,convolution=0m=0 -1 0 -1 5 -1 0 -1 0",
    "5bc2d14aa767b04f3e9e44c459c1b3decc1523188645dac3e0fe2c79bff8d9bbd9c8c45e",
    "00ffff00ff00ff0000ff00ff00ffffffff000000db00ffffd9bbd9c8c45ee0fe2c79bff8",
  )
  video_more2_check(
    4,
    4,
    yuva420,
    "yuva420p",
    "chromakey=color=green:similarity=0.1:blend=0.2,swapuv",
    "5bd9805352261e3ac0adb87453b5ed55f31970fb37d586d5fe6fc53d8e9670e2d063294a6e1afcb7",
    "5bd9805352261e3ac0adb87453b5ed5537d586d5f31970fbdfffffffffffffffffffffffffffffff",
  )
  assert_true(
    video_filter(
      video_more2_bytes("000000000000"),
      4,
      2,
      yuv420,
      "yuv420p",
      extract_parse_filters("chromakey"),
    )
    is Err(_),
  )
  assert_true(
    video_filter(
      video_more2_bytes("000000000000"),
      4,
      2,
      yuv420,
      "yuv420p",
      extract_parse_filters("colorlevels"),
    )
    is Err(_),
  )
  assert_true(
    video_filter(
      video_more2_bytes("000000000000"),
      4,
      2,
      gbrap,
      "gbrap",
      extract_parse_filters("swapuv"),
    )
    is Err(_),
  )
  assert_true(
    video_filter(
      video_more2_bytes("000000000000000000000000"),
      4,
      2,
      Packed(3),
      "rgb24",
      extract_parse_filters("convolution"),
    )
    is Err(_),
  )
}
