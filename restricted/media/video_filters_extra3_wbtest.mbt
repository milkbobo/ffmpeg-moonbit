///|
let vf_extra_gray8 : VideoLayout = Packed(1)

///|
let vf_extra_rgb24 : VideoLayout = Packed(3)

///|
let vf_extra_rgba : VideoLayout = Packed(4)

///|
let vf_extra_rgb48 : VideoLayout = Packed(6)

///|
let vf_extra_yuv444p10 : VideoLayout = PlanarYuv(
  sample_bytes=2,
  chroma_w_shift=0,
  chroma_h_shift=0,
  alpha=false,
)

///|
let vf_extra_yuv420p10 : VideoLayout = PlanarYuv(
  sample_bytes=2,
  chroma_w_shift=1,
  chroma_h_shift=1,
  alpha=false,
)

///|
let vf_extra_input_gray8 : String = "214a739cc5ee3e6790b9e20b5b84add6ff2878a1caf31c45"

///|
let vf_extra_input_rgba : String = "276fc11d3a82d4304d95e74360a8fa56529aec4865adff5b78c0126e8bd32581"

///|
let vf_extra_input_gray16 : String = "d204c123b0429f618e807d9f6cbe5bdd"

///|
let vf_extra_input_rgb48 : String = "6500f0137b27063b914e1c62a7753289bd9c48b0d3c35ed7e9ea74feff118a251539a04c2b60b6734187cc9a57aee2c1"

///|
let vf_extra_input_444p10 : String = "0d00320057007c00a100c600eb00100135015a017f01a401c901ee01130238025d028202a702cc02f10216033b0360038503aa03cf03f40319003e0063008800ad00d200f7001c01"

///|
let vf_extra_input_420p10 : String = "07003c007100a600db00100145017a013701540101023002"

///|
let vf_extra_input_yuvj420 : String = "092e53781a3f6489a2b9bac7"

///|
fn vf_extra_parse_fails(filter : String) -> Bool {
  let parsed = extract_parse_filters(filter) catch { _ => return true }
  ignore(parsed)
  false
}

///|
fn vf_extra_filter_rejects(
  width : Int32,
  height : Int32,
  layout : VideoLayout,
  format : String,
  filter : String,
  input_hex : String,
) -> Bool {
  let operations = extract_parse_filters(filter) catch { _ => return true }
  match
    video_filter(vf_extra_hex(input_hex), width, height, layout, format, operations) {
    Ok(_) => false
    Err(_) => true
  }
}

///|
test "gblur matches FFmpeg 9.0.2 references" {
  vf_extra_check(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "gblur=sigma=1:steps=2",
    vf_extra_input_8x6,
    "122d507496ad9f421f3a5d80a0b193452e4a6c8ea9a85a363f5a7d9eb6aa503c4f6a8cacbea152475b7697b2b46b464c25364a5a415266765c6c809069727e877e87939c929ba7b0",
  )
  vf_extra_check(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "gblur=sigma=1.5:steps=2:planes=1:sigmaV=0.5",
    vf_extra_input_8x6,
    "172e4d6e8a9b8f5c263d5c7c98a59665374e6b87978c563e485e7c97a6985d48586f8ca6b2a06956677c95a49a654e4f11283f563a51687f637a91a85b6875827a8794a199a6b3c0",
  )
  vf_extra_check(
    6,
    4,
    vf_extra_gbrp,
    "gbrp",
    "gblur=sigma=0.8:steps=2",
    vf_extra_input_gbrp_6x4,
    "1932506e8a9e3f587592a4a46a839fb29b4b8fa7bfbe5736566f8ca8bbb97c93aabdaa5ba6b7b3b1624ac5bf5e57515d92a8bab8b14caebda95b5850b0b0624f61723f5151637e95",
  )
  vf_extra_check(
    6,
    4,
    vf_extra_gray8,
    "gray",
    "gblur=sigma=1.2:steps=3",
    vf_extra_input_gray8,
    "415c7fa0b3b0536e8ea7a57f6a83a1b19a6b7b93acae7e5b",
  )
  vf_extra_check(
    4,
    2,
    Packed(2),
    "gray16le",
    "gblur=sigma=0.7:steps=2",
    vf_extra_input_gray16,
    "d01e8938ed552d6f3a70f28956a796c0",
  )
  vf_extra_check(
    4,
    3,
    vf_extra_yuv444p10,
    "yuv444p10le",
    "gblur=sigma=1:steps=1",
    vf_extra_input_444p10,
    "3e005b007b009600a900c500e50000010d012a014a016401fa0117023702520265028102a102bc02c902e60206032003df02fc021c033603fd001a013a015401cf00eb000b012601",
  )
  let unchanged = video_filter(
    vf_extra_hex(vf_extra_input_8x6),
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    extract_parse_filters("gblur=sigma=0"),
  ).unwrap()
  assert_eq(
    vf_extra_values(unchanged.data),
    vf_extra_values(vf_extra_hex(vf_extra_input_8x6)),
  )
}

///|
test "lut matches FFmpeg 9.0.2 references" {
  vf_extra_check(
    8,
    6,
    vf_extra_rgb24,
    "rgb24",
    "lutrgb=r=negval:g=val/2:b=clipval",
    vf_extra_input_rgb_8x6,
    "f42999d737b6ba46d39d54f080630d63712a460047290e64bf43cea252eb856008686f254b7d422e0c5f111a7cf429998a5e036d6c20507b3d33095a161877f92694dc35b1bf43ce5578383807551b1572fe248fe132acc441c9a74fe68a5e0320136d03218ae630a7c93ec4ac4de18f5bfe726a1b557838eb2da2ce3cbfb14adc9459f97767165a76333d045020136d",
  )
  vf_extra_check(
    8,
    6,
    vf_extra_rgb24,
    "rgb24",
    "lutrgb=r=gammaval(0.5):g=gammaval709(2)",
    vf_extra_input_rgb_8x6,
    "348599649fb684b6d39ecaf0b3dd0dc7ef2ad90047e945647fb2ce99c7ebb0da08c4ec25d6fc42e63c5ff6667c348599acd703c0e920d3fa3de4335af360772780945e9bb17fb2ced0f738e12855f159720f7b8f5797ac7aaec995c4e6acd703ee526dfd768a4f92a775aac491c0e1a8d4febde61bd0f738478ea26fa7bf8dbcdca5d0f9bae316cdf433de1b50ee526d",
  )
  vf_extra_check(
    4,
    2,
    vf_extra_rgba,
    "rgba",
    "lutrgb=r=255-val:g=val/4+64:b=clipval:a=128",
    vf_extra_input_rgba,
    "d85bc180c560d480b265e7809f6afa80ad66ec809a6bff808770128074742580",
  )
  vf_extra_check(
    6,
    4,
    vf_extra_gbrp,
    "gbrp",
    "lut=r=negval:g=val/2:b=clipval",
    vf_extra_input_gbrp_6x4,
    "0313223241511b2a3a4959683242516170004a5969780817446382a1c0df7392b1d0ef0ea2c1e0ff1e3dd1f00f2e4d6c7e5f402102e34f3011f2d3b42001e2c3a485f1d2b3947556",
  )
  vf_extra_check(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "lutyuv=y=negval:u=128:v=val/2",
    vf_extra_input_8x6,
    "ebd6b18c67421debeac5a07b563110e7d9b48f6a4520ebd6c8a37e593410eac5b7926d482310d9b4a6815c3712ebc8a38080808080808080808080802d343a413d434a504c535960",
  )
  vf_extra_check(
    4,
    2,
    vf_extra_yuv420p10,
    "yuv420p10le",
    "lutyuv=y=negval:u=val/2:v=clipval",
    vf_extra_input_420p10,
    "ac03ac037b0346031103dc02a70272029b00aa0001023002",
  )
  vf_extra_check(
    4,
    2,
    vf_extra_yuv420,
    "yuvj420p",
    "lutyuv=y=negval:u=negval:v=negval",
    vf_extra_input_yuvj420,
    "f6d1ac87e5c09b765d464538",
  )
  vf_extra_check(
    4,
    2,
    Packed(2),
    "gray16le",
    "lut=c0=maxval-val",
    vf_extra_input_gray16,
    "2efa3fdb50bc619d727e835f9440a521",
  )
  vf_extra_check(
    6,
    4,
    vf_extra_gray8,
    "gray",
    "lut=negval",
    vf_extra_input_gray8,
    "deb58c633a11c1986f461df4a47b522900d7875e350ce3ba",
  )
  vf_extra_check(
    4,
    2,
    vf_extra_rgb48,
    "rgb48le",
    "lutrgb=r=negval:g=val/2:b=clipval",
    vf_extra_input_rgb48,
    "9afff8097b27f9c448271c62588a9944bd9cb74fe9615ed716153a7fff1175da8a1ca04cd49fdb39418733652b57e2c1",
  )
}

///|
test "gblur and lut reject invalid options and formats" {
  assert_true(vf_extra_parse_fails("gblur=steps=0"))
  assert_true(vf_extra_parse_fails("gblur=steps=7"))
  assert_true(vf_extra_parse_fails("gblur=sigma=1025"))
  assert_true(vf_extra_parse_fails("gblur=sigma=-1"))
  assert_true(vf_extra_parse_fails("gblur=planes=16"))
  assert_true(vf_extra_parse_fails("gblur=sigmaV=-2"))
  assert_true(vf_extra_parse_fails("gblur=unknown=1"))
  assert_true(vf_extra_parse_fails("lut=unknown=1"))
  assert_true(vf_extra_parse_fails("lut=val+"))
  assert_true(vf_extra_parse_fails("lutrgb=r=clip(val)"))
  assert_true(vf_extra_parse_fails("lut=r=val:128"))
  assert_true(vf_extra_parse_fails("lutyuv=1:2:3:4:5"))
  assert_true(
    vf_extra_filter_rejects(
      4,
      2,
      vf_extra_rgba,
      "rgba",
      "gblur",
      vf_extra_input_rgba,
    ),
  )
  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra_yuv420,
      "yuv420p",
      "lutrgb=r=negval",
      vf_extra_input_8x6,
    ),
  )
  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra_rgb24,
      "rgb24",
      "lutyuv=y=negval",
      vf_extra_input_rgb_8x6,
    ),
  )
  assert_true(
    vf_extra_filter_rejects(
      6,
      4,
      vf_extra_gray8,
      "gray",
      "lutrgb=r=negval",
      vf_extra_input_gray8,
    ),
  )
  assert_true(
    vf_extra_filter_rejects(
      1,
      1,
      PlanarRgb(sample_bytes=2, alpha=true),
      "gbrap14le",
      "lut=r=negval",
      "0000000000000000",
    ),
  )
}
