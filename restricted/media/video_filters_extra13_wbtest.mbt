///|
let vf_extra13_yuva444p10 : VideoLayout = PlanarYuv(
  sample_bytes=2,
  chroma_w_shift=0,
  chroma_h_shift=0,
  alpha=true,
)

///|
let vf_extra13_input_rgba_8x6 : String = "0b30557a9fc4e90e33587da2c7ec11365b80a5caef14395e83a8cdf2173c6186abd0f51a3f6489aed3f81d42678cb1d6" +
  "fb20456a8fb4d9fe23486d92b7dc01264b7095badf04294e7398bde2072c51769bc0e50a2f54799ec3e80d32577ca1c6" +
  "eb10355a7fa4c9ee13385d82a7ccf1163b6085aacff4193e6388add2f71c41668bb0d5fa1f44698eb3d8fd22476c91b6" +
  "db00254a6f94b9de03284d7297bce1062b50759abfe4092e53789dc2e70c31567ba0c5ea0f34597ea3c8ed12375c81a6"

///|
let vf_extra13_input_yuva420_8x6 : String = "073c71a6db10457aafe4194e83b8ed22578cc1f62b6095caff34699ed3083d72a7dc11467bb0e51a4f84b9ee23588dc2" +
  "f72c6196cb00356a9fd4093e73a8dd12477cb1e61b5085baef24598ec3f82d6297cc01366ba0d50a3f74a9de13487db2" +
  "e71c5186bbf0255a8fc4f92e6398cd02376ca1d60b4075aa"

///|
let vf_extra13_input_yuva444p10_4x3 : String = "03001400250036004700580069007a008b009c00ad00be00cf00e000f100020113012401350146015701680179018a01" +
  "9b01ac01bd01ce01df01f0010102120223023402450256026702780289029a02ab02bc02cd02de02ef02000311032203"

///|
let vf_extra13_dp_abgr : String = "0b30557a9f58ff4033587da2c75d40785b80a5caef14395e83a8cdf2173c6186ab64ff4c3f6489aed3694c84678cb1d6" +
  "fb20456a8fb4d9fe23486d92b74d30684b7095badf04294e7398bde2072c51769b54ff3b2f54799ec3593c74577ca1c6" +
  "eb10355a7fa4c9ee13385d82a760ff483b6085aacf6548806388add2f71c41668bb0d5fa1f44698eb36cff54476c91b6" +
  "db00254a6f94b9de03284d729750ff372b50759abf55387053789dc2e70c31567ba0c5ea0f34597ea35cff44375c81a6"

///|
let vf_extra13_dp_argb_alpha : String = "e529397da2ac871be1505ea6ffec1136de7782cee70e2061da9ea6f7e435448aa1b89228e05c69b2fff81d42dc838ddb" +
  "e6192b6dd9aab1ffe3414f96ffdc0126df6873bee9001251db8f98e7e5253679a2a88317e14c5aa2ffe80d32de737eca" +
  "e80a1c5dda9aa2f3e4314185a1b48e24e05865aefff4193edd7f89d7e7162769d9a6adffe33d4c92a0c09930df6470ba" +
  "e9000e4ddc8b94e3e5213275a2a48013e248569effe4092ede6f7bc6e8061959db979fefe42d3d81a1b08b1fe15461aa"

///|
let vf_extra13_dp_bgra_blue : String = "0b3055ff9fc4e9ff33587dffbfcc20b05b80a5ffda00623083a8cdff173c61ffabd0f5ff3f6489ffcad72dae678cb1ff" +
  "e6006e2e8fb4d9ff23486dffafbd10b14b7095ffca0051327398bdff072c51ff9bc0e5ff2f5479ffbbc81cb0577ca1ff" +
  "d6005e307fa4c9ff13385dffa7ccf1ff3b6085ffc7d428af6388adffe2006a2f8bb0d5ff1f4469ffb3d8fdff476c91ff" +
  "c6004d326f94b9ff03284dff97bce1ff2b5075ffb7c418b153789dffd2005a317ba0c5ff0f3459ffa3c8edff375c81ff"

///|
let vf_extra13_dp_rgba_default : String = "0b30557a9fc4e90e33587da2c76c11365b80a5caef14395e83a8cdf2173c6186abd0f51a3f6489aed3781d42678cb1d6" +
  "fb20456a8fb4d9fe23486d92b75c01264b7095badf04294e7398bde2072c51769bc0e50a2f54799ec3680d32577ca1c6" +
  "eb10355a7fa4c9ee13385d82a7ccf1163b6085aacf74193e6388add2f71c41668bb0d5fa1f44698eb3d8fd22476c91b6" +
  "db00254a6f94b9de03284d7297bce1062b50759abf64092e53789dc2e70c31567ba0c5ea0f34597ea3c8ed12375c81a6"

///|
let vf_extra13_hs_hold_default : String = "00254a6f94b9de0311365b80a5caef1422476c91b6db002533587da2c7ec113644698eb3d8fd2247557a9fc4e90e3358" +
  "118080808080807f808080805b808080808080a180808080"

///|
let vf_extra13_hs_hold_neg : String = "00254a6f94b9de0311365b80a5caef1422476c91b6db002533587da2c7ec113644698eb3d8fd2247557a9fc4e90e3358" +
  "11283f563a51687f637a91a85b6875827a8794a199a6b3c0"

///|
let vf_extra13_hs_hold_yuv420 : String = "00254a6f94b9de0311365b80a5caef1422476c91b6db002533587da2c7ec113644698eb3d8fd2247557a9fc4e90e3358" +
  "804a3f7b7e537280737a8280807175807f868b808aa68881"

///|
let vf_extra13_hs_hold_yuv444p10 : String = "0d00320057007c00a100c600eb00100135015a017f01a401ff01ff01ff01ff01ff01ff01ff01ff01ff01ff01ff01ff01" +
  "ff01ff01ff01ff01ff01ff01ff01ff01ff01ff01ff01ff01"

///|
let vf_extra13_hs_hold_yuva420 : String = "073c71a6db10457aafe4194e83b8ed22578cc1f62b6095caff34699ed3083d72a7dc11467bb0e51a4f84b9ee23588dc2" +
  "805a808ebe806d7b9d8957807f91803750808b96207a8180ef24598ec3f82d6297cc01366ba0d50a3f74a9de13487db2" +
  "e71c5186bbf0255a8fc4f92e6398cd02376ca1d60b4075aa"

///|
let vf_extra13_hs_key_hue120 : String = "073c71a6db10457aafe4194e83b8ed22578cc1f62b6095caff34699ed3083d72a7dc11467bb0e51a4f84b9ee23588dc2" +
  "f72c6196cb00356a9fd4093e73a8dd12477cb1e61b5085baffff81dcffffa283ffffff9cffffffffc2ecfffff392ffff" +
  "ffef62cdfffffbffebffffdc70fcffff9697fffff96fc1ff"

///|
let vf_extra13_hs_key_neg : String = "073c71a6db10457aafe4194e83b8ed22578cc1f62b6095caff34699ed3083d72a7dc11467bb0e51a4f84b9ee23588dc2" +
  "f72c6196cb00356a9fd4093e73a8dd12477cb1e61b5085baffb500ffffff8034ffffff4c69ffffff179dffffff00d2ff" +
  "ffe300ffffffaf06ffffff7a3affffff466fffffff11a3ff"

///|
let vf_extra13_hs_key_yuva420_default : String = "073c71a6db10457aafe4194e83b8ed22578cc1f62b6095caff34699ed3083d72a7dc11467bb0e51a4f84b9ee23588dc2" +
  "f72c6196cb00356a9fd4093e73a8dd12477cb1e61b5085baffffffffffffffffffffffffffffffffffffffffffffffff" +
  "ffffffffffffffffffffffffffffffffffffffffffffffff"

///|
let vf_extra13_hs_key_yuva444p10 : String = "03001400250036004700580069007a008b009c00ad00be00cf00e000f100020113012401350146015701680179018a01" +
  "9b01ac01bd01ce01df01f001010212022302340245025602ff03ff03ff03ff03ff03ff03ff03ff03ff03ff03ff03ff03"

///|
let vf_extra13_yb_gbrap : String = "15487aa9e41f5282baec28598fc1f52f6598ca063f6e9fd30d4072a1dc174a7ab2e4205187b9ed2a5d90c3f637669bcd"

///|
let vf_extra13_yb_gbrp : String = "0b28466483a137567492b1cf6583a1c0de0293b1cfee1230486582a0bfdd7492b0ceed10a1bfdefc1f3ecfee112f4d6c" +
  "829fbedcfa1dafcdec0f2d4bddfb1e3d5b790f2e4c6b88a4"

///|
let vf_extra13_yb_gray : String = "264b749dc4ec406790b9e00c5d84add5fd28799fc8f11d45"

///|
let vf_extra13_yb_yuv420_aliases : String = "08284b7093b7db0517385b80a4c7ec1526486c91b4d8032637597da1c5e9133747698db1d5f92347587a9dc2e6113458" +
  "182d41583c52667c60768ba0646f79857c88929e95a1abb6"

///|
let vf_extra13_yb_yuv420_clamp : String = "04274b6f93b7dc0514385b7fa4c8ed1525486c90b4d9022635587da1c5e9133746698db1d5fa2347567a9ec2e6103458" +
  "162b40563c51677c62778da2616c78837c87939e97a2aeb9"

///|
let vf_extra13_yb_yuv420_default : String = "04274b6f93b7dc0514385b7fa4c8ed1525486c90b4d9022635587da1c5e9133746698db1d5fa2347567a9ec2e6103458" +
  "11283f563a51687f637a91a85b6875827a8794a199a6b3c0"

///|
let vf_extra13_yb_yuv420_r0 : String = "00254a6f94b9de0311365b80a5caef1422476c91b6db002533587da2c7ec113644698eb3d8fd2247557a9fc4e90e3358" +
  "11283f563a51687f637a91a85b6875827a8794a199a6b3c0"

///|
let vf_extra13_yb_yuv420_r1 : String = "03254a6f94b9dd0312365b80a5c9ee1423476c91b6da002534587da2c7eb113345698eb3d7fc224456799ec3e80e3354" +
  "11283f563a51687f637a91a85b6875827a8794a199a6b3c0"

///|
let vf_extra13_yb_yuv420_r2_all : String = "05274a6f93b7dc0415375b80a4c8ed1524476c91b5d9022635587da1c5ea123646698db2d6fa2347577a9ec2e7103458" +
  "162b40573b51677d61778da2616c78847b87939f96a2aeb9"

///|
let vf_extra13_yb_yuv444p10 : String = "0e00330058007d00a100c600eb000f01330158017d01a101ca01ef01140239025d028202a702cb02ef02140339035d03" +
  "8403a903ce03f30319003e0063008800ab00d000f5001901"

///|
let vf_extra13_yb_yuva420 : String = "3f6388ac4f7398bcc1d3cfd6113c6791bce7133e"

///|
test "despill matches FFmpeg 9.0.2 references" {

  vf_extra_check(
    8,
    6,
    vf_extra_rgba,
    "rgba",
    "despill",
    vf_extra13_input_rgba_8x6,
    vf_extra13_dp_rgba_default,
  )

  vf_extra_check(
    8,
    6,
    vf_extra_rgba,
    "bgra",
    "despill=type=blue:mix=0.4:expand=0.2:red=0.1:green=-0.5:blue=-0.2:brightness=0.1:alpha=1",
    vf_extra13_input_rgba_8x6,
    vf_extra13_dp_bgra_blue,
  )

  vf_extra_check(
    8,
    6,
    vf_extra_rgba,
    "argb",
    "despill=type=green:mix=0.7:expand=0.3:red=-0.2:green=-1:blue=0.2:brightness=-0.05:alpha=1",
    vf_extra13_input_rgba_8x6,
    vf_extra13_dp_argb_alpha,
  )

  vf_extra_check(
    8,
    6,
    vf_extra_rgba,
    "abgr",
    "despill=type=blue:mix=0.8:expand=0.1:red=0.3:green=0.2:blue=-0.8:brightness=0.05:alpha=0",
    vf_extra13_input_rgba_8x6,
    vf_extra13_dp_abgr,
  )

}

///|
test "yaepblur matches FFmpeg 9.0.2 references" {

  vf_extra_check(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "yaepblur=radius=1:sigma=64:planes=1",
    vf_extra_input_8x6,
    vf_extra13_yb_yuv420_r1,
  )

  vf_extra_check(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "yaepblur=radius=2:sigma=128:planes=7",
    vf_extra_input_8x6,
    vf_extra13_yb_yuv420_r2_all,
  )

  vf_extra_check(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "yaepblur",
    vf_extra_input_8x6,
    vf_extra13_yb_yuv420_default,
  )

  vf_extra_check(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "yaepblur=radius=0:planes=7",
    vf_extra_input_8x6,
    vf_extra13_yb_yuv420_r0,
  )

  vf_extra_check(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "yaepblur=r=2:s=200:p=7",
    vf_extra_input_8x6,
    vf_extra13_yb_yuv420_aliases,
  )

  vf_extra_check(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "yaepblur=radius=100:sigma=128:planes=7",
    vf_extra_input_8x6,
    vf_extra13_yb_yuv420_clamp,
  )

  vf_extra_check(
    4,
    3,
    vf_extra_yuv444p10,
    "yuv444p10le",
    "yaepblur=radius=1:sigma=128:planes=7",
    vf_extra_input_444p10,
    vf_extra13_yb_yuv444p10,
  )

  vf_extra_check(
    4,
    2,
    vf_extra_yuva420,
    "yuva420p",
    "yaepblur=radius=1:sigma=32:planes=15",
    vf_extra_input_yuva420,
    vf_extra13_yb_yuva420,
  )

  vf_extra_check(
    6,
    4,
    vf_extra_gbrp,
    "gbrp",
    "yaepblur=radius=2:sigma=128:planes=7",
    vf_extra_input_gbrp_6x4,
    vf_extra13_yb_gbrp,
  )

  vf_extra_check(
    4,
    3,
    vf_extra11_gbrap,
    "gbrap",
    "yaepblur=radius=1:sigma=256:planes=15",
    vf_extra11_input_gbrap,
    vf_extra13_yb_gbrap,
  )

  vf_extra_check(
    6,
    4,
    vf_extra_gray8,
    "gray",
    "yaepblur=radius=1:sigma=128:planes=1",
    vf_extra_input_gray8,
    vf_extra13_yb_gray,
  )

}

///|
test "hsvkey and hsvhold match FFmpeg 9.0.2 references" {

  vf_extra_check(
    8,
    6,
    vf_extra_yuva420,
    "yuva420p",
    "hsvkey",
    vf_extra13_input_yuva420_8x6,
    vf_extra13_hs_key_yuva420_default,
  )

  vf_extra_check(
    8,
    6,
    vf_extra_yuva420,
    "yuva420p",
    "hsvkey=hue=120:sat=0.4:val=0.5:similarity=0.1:blend=0.3",
    vf_extra13_input_yuva420_8x6,
    vf_extra13_hs_key_hue120,
  )

  vf_extra_check(
    8,
    6,
    vf_extra_yuva420,
    "yuva420p",
    "hsvkey=hue=-60:sat=-0.6:val=0.4:similarity=0.05:blend=0.2",
    vf_extra13_input_yuva420_8x6,
    vf_extra13_hs_key_neg,
  )

  vf_extra_check(
    4,
    3,
    vf_extra13_yuva444p10,
    "yuva444p10le",
    "hsvkey=hue=240:sat=0.5:val=0.5:similarity=0.1:blend=0.3",
    vf_extra13_input_yuva444p10_4x3,
    vf_extra13_hs_key_yuva444p10,
  )

  vf_extra_check(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "hsvhold=hue=0:sat=0.4:val=0.5:similarity=0.1:blend=0.3",
    vf_extra_input_8x6,
    vf_extra13_hs_hold_yuv420,
  )

  vf_extra_check(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "hsvhold",
    vf_extra_input_8x6,
    vf_extra13_hs_hold_default,
  )

  vf_extra_check(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "hsvhold=hue=-90:sat=-0.5:val=-0.5:similarity=0.05:blend=0.2",
    vf_extra_input_8x6,
    vf_extra13_hs_hold_neg,
  )

  vf_extra_check(
    8,
    6,
    vf_extra_yuva420,
    "yuva420p",
    "hsvhold=hue=200:sat=0.3:val=0.6:similarity=0.2:blend=0.4",
    vf_extra13_input_yuva420_8x6,
    vf_extra13_hs_hold_yuva420,
  )

  vf_extra_check(
    4,
    3,
    vf_extra_yuv444p10,
    "yuv444p10le",
    "hsvhold=hue=45:sat=0.5:val=0.5:similarity=0.1:blend=0.25",
    vf_extra_input_444p10,
    vf_extra13_hs_hold_yuv444p10,
  )

}

///|
test "despill, yaepblur, hsvkey and hsvhold reject invalid options and formats" {

  assert_true(vf_extra_parse_fails("despill=type=foo"))

  assert_true(vf_extra_parse_fails("despill=mix=-0.1"))

  assert_true(vf_extra_parse_fails("despill=mix=1.1"))

  assert_true(vf_extra_parse_fails("despill=expand=-0.1"))

  assert_true(vf_extra_parse_fails("despill=expand=1.1"))

  assert_true(vf_extra_parse_fails("despill=red=-101"))

  assert_true(vf_extra_parse_fails("despill=red=101"))

  assert_true(vf_extra_parse_fails("despill=green=101"))

  assert_true(vf_extra_parse_fails("despill=blue=-101"))

  assert_true(vf_extra_parse_fails("despill=brightness=-11"))

  assert_true(vf_extra_parse_fails("despill=brightness=11"))

  assert_true(vf_extra_parse_fails("despill=alpha=maybe"))

  assert_true(vf_extra_parse_fails("despill=unknown=1"))

  assert_true(vf_extra_parse_fails("despill=green:0.5:0:0:-1:0:0:0:0:0"))

  assert_true(vf_extra_parse_fails("yaepblur=radius=-1"))

  assert_true(vf_extra_parse_fails("yaepblur=sigma=0"))

  assert_true(vf_extra_parse_fails("yaepblur=planes=-1"))

  assert_true(vf_extra_parse_fails("yaepblur=planes=16"))

  assert_true(vf_extra_parse_fails("yaepblur=unknown=1"))

  assert_true(vf_extra_parse_fails("yaepblur=1:1:1:1"))

  assert_true(vf_extra_parse_fails("hsvkey=hue=-361"))

  assert_true(vf_extra_parse_fails("hsvkey=hue=361"))

  assert_true(vf_extra_parse_fails("hsvkey=sat=-1.1"))

  assert_true(vf_extra_parse_fails("hsvkey=sat=1.1"))

  assert_true(vf_extra_parse_fails("hsvkey=val=-1.1"))

  assert_true(vf_extra_parse_fails("hsvkey=val=1.1"))

  assert_true(vf_extra_parse_fails("hsvkey=similarity=0.000001"))

  assert_true(vf_extra_parse_fails("hsvkey=similarity=1.1"))

  assert_true(vf_extra_parse_fails("hsvkey=blend=-0.1"))

  assert_true(vf_extra_parse_fails("hsvkey=blend=1.1"))

  assert_true(vf_extra_parse_fails("hsvkey=unknown=1"))

  assert_true(vf_extra_parse_fails("hsvkey=0:0:0:0:0:0"))

  assert_true(vf_extra_parse_fails("hsvhold=sat=-1.1"))

  assert_true(vf_extra_parse_fails("hsvhold=blend=1.1"))

  assert_true(vf_extra_parse_fails("hsvhold=unknown=1"))

  assert_true(vf_extra_parse_fails("hsvhold=0:0:0:0:0:0"))

  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra_rgb24,
      "rgb24",
      "despill",
      vf_extra_input_rgb_8x6,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra_yuv420,
      "yuv420p",
      "despill",
      vf_extra_input_8x6,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra_rgb24,
      "rgb24",
      "yaepblur=radius=1",
      vf_extra_input_rgb_8x6,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      4,
      2,
      vf_extra8_gbrpf32,
      "gbrpf32le",
      "yaepblur=radius=1",
      vf_extra8_input_gbrp_f32_4x2,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra6_yuv410,
      "yuvj410p",
      "yaepblur=radius=1",
      vf_extra6_yuv410_input,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra_yuv420,
      "yuv420p",
      "hsvkey=hue=10",
      vf_extra_input_8x6,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra_rgb24,
      "rgb24",
      "hsvkey=hue=10",
      vf_extra_input_rgb_8x6,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra_rgb24,
      "rgb24",
      "hsvhold=hue=10",
      vf_extra_input_rgb_8x6,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      6,
      4,
      vf_extra_gray8,
      "gray",
      "hsvhold=hue=10",
      vf_extra_input_gray8,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra6_yuv410,
      "yuvj410p",
      "hsvhold=hue=10",
      vf_extra6_yuv410_input,
    ),
  )

}
