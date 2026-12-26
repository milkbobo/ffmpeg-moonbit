///|
let vf_extra8_ex_gbrap_f32 : String = "7866debefa2b7e3c3849ee3ef72bfebddacca63e5b0787befaa03e3eb883cebefaa03e3df82bfe3ef9a0bebd9aafb63e38496ebe78665e3ef9a0bebe" +
  "7bdb9e3d5b07073ff82b7ebd5992c63eba834ebef72b7e3e3bbeaebe7866de3dbbf80e3f295c8fbeae47613f0ad723bfb81e053f000080bf0ad7233e" +
  "c3f5a83fcdcc4cbe"

///|
let vf_extra8_ex_gbrp_f32 : String = "99c92dc0ea705f3f99c92dbf07c10ec099c9ad3f429d46beea70dfbfbddaeb3ff2f5943ec65fa1bff1f51440429d463f429d46bff2f514c0c55fa13f" +
  "f2f594bebfdaebbfe970df3f429d463e9ac9adbf07c10e4099c92d3fe9705fbfdb2a1bc0"

///|
let vf_extra8_gq_gbrap_alpha : String = "0726456483a2c1e0ff1e3d5c7b9ab9d8f71635547392b1d07707162635455464"

///|
let vf_extra8_gq_gbrp_channels : String = "446382a1c0df7392b1d0ef0ea2c1e0ff1e3dd1f00f2e4d6c81a0bfdefd1cb0cfee0d2c4bdffe1d3c5b7a0e2d4c6b8aa9f8d9ba9b7c5dc9aa8b6c4d2e" +
  "9a7b5c3d1eff6b4c2d0eefd0"

///|
let vf_extra8_gq_gray_f32 : String = "9a9999becdcc0c3f0000803ed0cc4cbdcdcc4c3f0000003fcdcc4c3eccccccbd"

///|
let vf_extra8_gq_yuv420_bilinear : String = "405265778a9caf41485b6d8092a5b74a516376889bad4052596c7e91a3b6485b62748799acbe51636a7d8fa2b447596c1111283f3a3a516863637a91" +
  "5b6875826a7784918996a3b0"

///|
let vf_extra8_gq_yuv420_nearest : String = "254a6f94b9de0303365b80a5caef1414476c91b6db002525587da2c7ec113636698eb3d8fd2247477a9fc4e90e335858283f565651687f7f7a91a8a8" +
  "687582828794a1a1a6b3c0c0"

///|
let vf_extra8_gq_yuv420_sums : String = "00000204070b10100002050a1119222301040a121c29323302070f1b293b4447030a1625384f595d050f1d31485f6b7101040a1106101e300e223c5c" +
  "07101a2411253b541e40658d"

///|
let vf_extra8_gq_yuv444p10 : String = "4d0072009700bc00e10006012b01500175019a01bf01e40109022e02530278029d02c202e7020c03310356037b03a003c503ea030f04340459007e00" +
  "a300c800ed00120137015c01"

///|
let vf_extra8_input_gbrap_f32_4x2 : String = "c3f5a8bf0ad723be0000803fb81e05bf0ad7233fae4761bf295c8f3e52b89ebf0ad7a3bd713d8a3fae47e1beec51383fcdcc4cbfec51b83ee17a94bf" +
  "00000000e17a943fec51b8becdcc4c3fec5138bfae47e13e713d8abf0ad7a33d52b89e3f295c8fbeae47613f0ad723bfb81e053f000080bf0ad7233e" +
  "c3f5a83fcdcc4cbe"

///|
let vf_extra8_input_gbrp_f32_4x2 : String = "6666a6bfcdcc0c3f000080be666686bfcdcc4c3f00000000cdcc4cbf6666863f0000803ecdcc0cbf6666a63f0000003f9a9999becdcc8cbf0000403f" +
  "cdcc4cbd9a9959bf0000803fcdcc4c3e9a9919bf0000a03f6666e63e3333b3be333393bf"

///|
let vf_extra8_input_gray_f32_4x2 : String = "cdcc8cbf9a99193f000000009a9919bfcdcc8c3f0000003fcdccccbd333333bf"

///|
let vf_extra8_px_gbrp10_max : String = "7e037e037e0324027e037e037e032402df02df02df028c03df02df02df028c039a039a039a03a8039a039a039a03a803"

///|
let vf_extra8_px_gray_avg : String = "7b7b7b7ba1a17b7b7b7ba1a17b7b7b7ba1a1b5b5b5b53030"

///|
let vf_extra8_px_yuv420_avg : String = "1b1b6565afaf79791b1b6565afaf79793d3d8787d1d11b1b3d3d8787d1d11b1b5f5fa9a9b3b33d3d5f5fa9a9b3b33d3d11283f563a51687f637a91a8" +
  "5b6875827a8794a199a6b3c0"

///|
let vf_extra8_px_yuv420_min_p1 : String = "00004a4a9494000000004a4a9494000000004a4a9494000000004a4a9494000044448e8e0e0e222244448e8e0e0e222211283f563a51687f637a91a8" +
  "5b6875827a8794a199a6b3c0"


///|
let vf_extra8_gbrpf32 : VideoLayout = PlanarRgb(sample_bytes=4, alpha=false)

///|
let vf_extra8_gbrapf32 : VideoLayout = PlanarRgb(sample_bytes=4, alpha=true)

///|
let vf_extra8_grayf32 : VideoLayout = Packed(4)

///|
test "pixelize matches FFmpeg 9.0.2 references" {
  vf_extra_check(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "pixelize=width=3:height=2:mode=avg:planes=15",
    vf_extra_input_8x6,
    vf_extra8_px_yuv420_avg,
  )
  vf_extra_check(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "pixelize=w=3:h=4:m=min:p=1",
    vf_extra_input_8x6,
    vf_extra8_px_yuv420_min_p1,
  )
  vf_extra_check(
    4,
    2,
    vf_extra_gbrp10,
    "gbrp10le",
    "pixelize=w=3:h=2:mode=max",
    vf_extra_input_gbrp10,
    vf_extra8_px_gbrp10_max,
  )
  vf_extra_check(
    6,
    4,
    vf_extra_gray8,
    "gray",
    "pixelize=w=4:h=3:mode=avg",
    vf_extra_input_gray8,
    vf_extra8_px_gray_avg,
  )
}

///|
test "exposure matches FFmpeg 9.0.2 references" {
  vf_extra_check(
    4,
    2,
    vf_extra8_gbrpf32,
    "gbrpf32le",
    "exposure=exposure=0.7:black=0.1",
    vf_extra8_input_gbrp_f32_4x2,
    vf_extra8_ex_gbrp_f32,
  )
  vf_extra_check(
    4,
    2,
    vf_extra8_gbrapf32,
    "gbrapf32le",
    "exposure=exposure=-1.25:black=-0.2",
    vf_extra8_input_gbrap_f32_4x2,
    vf_extra8_ex_gbrap_f32,
  )
}

///|
test "geq matches FFmpeg 9.0.2 references" {
  vf_extra_check(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "geq=lum=p(X\\,Y)*0.5+64:cb=p(X-1\\,Y):cr=p(X\\,Y-0.5):interpolation=bilinear",
    vf_extra_input_8x6,
    vf_extra8_gq_yuv420_bilinear,
  )
  vf_extra_check(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "geq=lum=p(X+1\\,Y):interpolation=nearest",
    vf_extra_input_8x6,
    vf_extra8_gq_yuv420_nearest,
  )
  vf_extra_check(
    6,
    4,
    vf_extra_gbrp,
    "gbrp",
    "geq=r=255-g(X\\,Y):g=b(X\\,Y):b=r(X\\,Y)",
    vf_extra_input_gbrp_6x4,
    vf_extra8_gq_gbrp_channels,
  )
  vf_extra_check(
    4,
    2,
    vf_extra7_gbrap,
    "gbrap",
    "geq=r=p(X\\,Y):g=g(X\\,Y):b=b(X\\,Y):a=alpha(X\\,Y)/2",
    vf_extra7_input_gbrap_4x2,
    vf_extra8_gq_gbrap_alpha,
  )
  vf_extra_check(
    4,
    2,
    vf_extra8_grayf32,
    "grayf32le",
    "geq=lum=p(X\\,Y)*0.5+0.25",
    vf_extra8_input_gray_f32_4x2,
    vf_extra8_gq_gray_f32,
  )
  vf_extra_check(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "geq=lum=lumsum(X\\,Y)/(W*H):cb=cbsum(X\\,Y)/(W*H):cr=psum(X\\,Y)/(W*H):interpolation=nearest",
    vf_extra_input_8x6,
    vf_extra8_gq_yuv420_sums,
  )
  vf_extra_check(
    4,
    3,
    vf_extra_yuv444p10,
    "yuv444p10le",
    "geq=lum=p(X\\,Y)+64:interpolation=nearest",
    vf_extra_input_444p10,
    vf_extra8_gq_yuv444p10,
  )
}

///|
test "pixelize, exposure and geq reject invalid options and formats" {
  assert_true(vf_extra_parse_fails("pixelize=width=0"))
  assert_true(vf_extra_parse_fails("pixelize=width=1025"))
  assert_true(vf_extra_parse_fails("pixelize=height=0"))
  assert_true(vf_extra_parse_fails("pixelize=height=1025"))
  assert_true(vf_extra_parse_fails("pixelize=mode=foo"))
  assert_true(vf_extra_parse_fails("pixelize=mode=3"))
  assert_true(vf_extra_parse_fails("pixelize=planes=16"))
  assert_true(vf_extra_parse_fails("pixelize=planes=-1"))
  assert_true(vf_extra_parse_fails("pixelize=unknown=1"))
  assert_true(vf_extra_parse_fails("pixelize=16:16:0:15:1"))
  assert_true(vf_extra_parse_fails("exposure=exposure=-3.1"))
  assert_true(vf_extra_parse_fails("exposure=exposure=3.1"))
  assert_true(vf_extra_parse_fails("exposure=black=-1.1"))
  assert_true(vf_extra_parse_fails("exposure=black=1.1"))
  assert_true(vf_extra_parse_fails("exposure=unknown=1"))
  assert_true(vf_extra_parse_fails("exposure=0:0:1"))
  assert_true(vf_extra_parse_fails("geq"))
  assert_true(vf_extra_parse_fails("geq=interpolation=nearest"))
  assert_true(vf_extra_parse_fails("geq=lum=p(X\\,Y):red=g(X\\,Y)"))
  assert_true(vf_extra_parse_fails("geq=red=lum(X\\,Y)"))
  assert_true(vf_extra_parse_fails("geq=lum=g(X\\,Y)"))
  assert_true(vf_extra_parse_fails("geq=lum=p(X\\,Y"))
  assert_true(vf_extra_parse_fails("geq=lum=255:foo=1"))
  assert_true(vf_extra_parse_fails("geq=lum=255:interpolation=foo"))
  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra_rgb24,
      "rgb24",
      "pixelize=width=2:height=2",
      vf_extra_input_rgb_8x6,
    ),
  )
  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra6_yuv410,
      "yuvj410p",
      "pixelize",
      vf_extra6_yuv410_input,
    ),
  )
  assert_true(
    vf_extra_filter_rejects(
      4,
      2,
      vf_extra8_gbrpf32,
      "gbrpf32le",
      "pixelize=width=2:height=2",
      vf_extra8_input_gbrp_f32_4x2,
    ),
  )
  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra_rgb24,
      "rgb24",
      "exposure=exposure=0.5",
      vf_extra_input_rgb_8x6,
    ),
  )
  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra_yuv420,
      "yuv420p",
      "exposure=exposure=0.5",
      vf_extra_input_8x6,
    ),
  )
  assert_true(
    vf_extra_filter_rejects(
      4,
      2,
      vf_extra8_gbrpf32,
      "gbrpf32be",
      "exposure=exposure=0.5",
      vf_extra8_input_gbrp_f32_4x2,
    ),
  )
  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra_rgb24,
      "rgb24",
      "geq=lum=p(X\\,Y)",
      vf_extra_input_rgb_8x6,
    ),
  )
  assert_true(
    vf_extra_filter_rejects(
      4,
      2,
      vf_extra_yuv420,
      "yuvj420p",
      "geq=lum=p(X\\,Y)",
      vf_extra_input_yuvj420,
    ),
  )
  assert_true(
    vf_extra_filter_rejects(
      4,
      2,
      vf_extra8_gbrpf32,
      "gbrpf32be",
      "geq=red=g(X\\,Y)",
      vf_extra8_input_gbrp_f32_4x2,
    ),
  )
}
