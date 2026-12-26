///|
let vf_extra25_yuv422 : VideoLayout = PlanarYuv(
  sample_bytes=1,
  chroma_w_shift=1,
  chroma_h_shift=0,
  alpha=false,
)

///|
let vf_extra25_yuv444 : VideoLayout = PlanarYuv(
  sample_bytes=1,
  chroma_w_shift=0,
  chroma_h_shift=0,
  alpha=false,
)

///|
let vf_extra25_yuv420p_16bit : VideoLayout = PlanarYuv(
  sample_bytes=2,
  chroma_w_shift=1,
  chroma_h_shift=1,
  alpha=false,
)

///|
let vf_extra25_packed2 : VideoLayout = Packed(2)

///|
let vf_extra25_yuva420 : VideoLayout = PlanarYuv(
  sample_bytes=1,
  chroma_w_shift=1,
  chroma_h_shift=1,
  alpha=true,
)

///|
let vf_extra25_yuv440 : VideoLayout = PlanarYuv(
  sample_bytes=1,
  chroma_w_shift=0,
  chroma_h_shift=1,
  alpha=false,
)

///|
let vf_extra25_grayf32 : VideoLayout = Packed(4)

///|
let vf_extra25_input_gray13 : String = "0b30557a9fc4e90e33587da2c7ec11365b80a5caef14395e83a8cdf2173c6186abd0f51a3f6489aed3f81d42678cb1d6" +
  "fb20456a8fb4d9fe23486d92b7dc01264b7095badf04294e7398bde2072c51769bc0e50a2f54799ec3e80d"

///|
let vf_extra25_input_gray4 : String = "073c71a6db10457aafe4194e83b8ed22"

///|
let vf_extra25_input_gray3 : String = "03203d5a7794b1ceeb"

///|
let vf_extra25_input_gray10 : String = "13005c00a500ee0037018001c90112025b02a402ed0236037f03c80311005a00a300ec0035017e01"

///|
let vf_extra25_input_gray16 : String = "3f08140de911be16931b68203d25122ae72ebc339138663d"

///|
let vf_extra25_input_yuv420 : String = "0724415e7b98b5d2ef0c294663809dbad7f4112e4b6885a2bfdcf91633506d8aa7c4e1fe1b3855728facc9e603203d5a" +
  "7794b1ceeb0825425f7c99b6477cb1e61b5085baef24598ec3f82d8da0b3c6d9ecff1225384b5e718497"

///|
let vf_extra25_input_yuv422 : String = "0524436281a0bfdefd1c3b5a7998b7d6f51433527190afceed0c2b4a6988a7c6e504234261809fbeddfc1b3a597897b6" +
  "d5f4133251708faecdec0b2a436e99c4ef1a45709bc6f11c47729dc8f31e49749fcaf5204b76a1ccf722839ab1c8dff6" +
  "0d243b52698097aec5dcf30a21384f667d94abc2d9f0071e"

///|
let vf_extra25_input_yuv444 : String = "031425364758697a8b9cadbecfe0f102132435465768798a1d466f98c1ea133c658eb7e009325b84add6ff28517aa3cc" +
  "ade8235e99d40f4a85c0fb3671ace7225d98d30e4984bffa"

///|
let vf_extra25_input_yuv420p10 : String = "0d006e00cf0030019101f2015302b40215037603d70338009900fa005b01bc011d027e02df024003a10302006300c400" +
  "25018601e7014802a9020a036b03cc032d008e00ef005001b10112027302d40235039603f7035800b9001a017b01dc01" +
  "3d029e02ff026003c10322008300e4004501a60107026802ab004201d901700207039e033500cc006301fa0191022803" +
  "bf035600ed0055019001cb01060241027c02b702f2022d036803a303de03190054008f00"

///|
let vf_extra25_input_yuv420p16 : String = "7b007e108120843087408a508d6090709380969099a09cb09fc0a2d0a5e0a8f0ab00ae10b120b430b740ba50bd60c070" +
  "c380c690c9a0ccb0cfc0d2d0d5e0d8f0db00de10e120e430e740ea50ed60f070f380f690f9a0fcb0ffc002d105e108f1" +
  "0b010e111121143117411a511d6120712381269129a12cb1bd01c40acb13d21cd925e02ee737ee40f549fc52035c0a65" +
  "116e18771f80150350178b2bc63f01543c68777cb290eda428b963cd9ee1d9f5140a4f1e"

///|
let vf_extra25_multi_input_0 : String = "0724415e7b98b5d2ef0c294663809dbad7f4112e4b6885a2bfdcf91633506d8aa7c4e1fe1b3855728facc9e603203d5a" +
  "7794b1ceeb0825425f7c99b6477cb1e61b5085baef24598ec3f82d8da0b3c6d9ecff1225384b5e718497"

///|
let vf_extra25_multi_input_1 : String = "618ab3dc052e5780a9d2fb244d769fc8f11a436c95bee71039628bb4dd062f5881aad3fc254e77a0c9f21b446d96bfe8" +
  "113a638cb5de07305982abd40d32577ca1c6eb10355a7fa4c9ee13d316599cdf2265a8eb2e71b4f73a7d"

///|
let vf_extra25_zero_yuva420 : String = "000000000000000000000000000000000000000000000000000000000000000000000000000000000000"

///|
let vf_extra25_zero_yuv440 : String = "000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000"

///|
let vf_extra25_zero_grayf32 : String = "00000000000000000000000000000000"

///|
let vf_extra25_fftfilt_gray10_default : String = "1c005300ae00e50040018901c0011b025202ad02f6022d038803bf031a0063009a00f5002c018701"

///|
let vf_extra25_fftfilt_gray16_dc : String = "20058a07f4095f0cca0e34119e1309167418de1a481db31f"

///|
let vf_extra25_fftfilt_gray_3x3 : String = "03203d5a7794b1ceeb"

///|
let vf_extra25_fftfilt_gray_4x4 : String = "073c71a6bb30259acfc4392e83b8ed22"

///|
let vf_extra25_fftfilt_gray_dc : String = "396683b0cdfaff44618eabd8f5ff476491aedbf8ff426f8cb9d6ffff55629face9f6ff407d8ac7dcffff53709dbae7ff" +
  "ff4e7b98cddaffff616eabb8f5ff3f4c899ecbe8ff325f7ca9c6f3ff3d5a7facc9f6ff405d8aa7d4f1ff3b"

///|
let vf_extra25_fftfilt_gray_default : String = "0734517e9bc8e5122f5c79a6c3e815325f7ca9c6f3103d5a87a4d9e623306d7ab7c4ff0e4b5895aad7f4213e6b88b5d2" +
  "ff1c49669ba8e5f22f3c7986c3d00d1a576c99b6e3002d4a7794c1de0b284d7a97c4e10e2b5875a2bfec09"

///|
let vf_extra25_fftfilt_gray_if : String = "f2ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff" +
  "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff"

///|
let vf_extra25_fftfilt_gray_pos : String = "113e5b88a5d2ef1c396683b0cdf21f3c6986b3d0fd1a476491aee3f02d3a7784c1ceff1855629fb4e1fe2b487592bfdc" +
  "ff265370a5b2effc39468390cdda17246176a3c0ed0a3754819ecbe815325784a1ceeb1835627facc9f613"

///|
let vf_extra25_fftfilt_gray_pos_weight : String = "002426495b5e700025283a5d5f86011b26305b659000252f3a545a7d0f224437594c8e0123364867627c07113c46715b" +
  "86101b353b5e708325183a2d6f6204172948435d68001d27523c677100161447496c7e011316484b5d8002"

///|
let vf_extra25_fftfilt_gray_weight_exp : String = "18514a84afa2a147694b74aba3924853526bacacbc4a626c6f9596b2676a81769d87bd6c5d7b6fe3abac65427286d29e" +
  "aa6d406487cab9ad7e486d6bc78b5b5046af88b284475258a17aad8b4447539084a29a595f469a8293965c"

///|
let vf_extra25_fftfilt_multi_2f_0 : String = "000000000000040e4900000000051221184e00000002020300033c00040d00000b003047000000000400192e00000000" +
  "1b0700152900001400140015000000000000000000000404040404000030503050300000000000305030"

///|
let vf_extra25_fftfilt_multi_2f_1 : String = "0310242400000009210444000019173f3800001d00323d00000000373c0000000006375600000006154f000000001551" +
  "00000000003b0003050000090000143314503000001000004c6c003e1300003f00002042003423080035"

///|
let vf_extra25_fftfilt_yuv420p10_dc : String = "4c01cb012d022c024e028d02af02ee0210034f03a003ce0181012f02220290028302f102e4025203f602b501d7011602" +
  "f80177025902d802ba023903aa0358038b01b9012c021a028d027b02ee02dc02c0027f03a103e001c20141022302a202" +
  "84020303340362031503c301b6012402170285027802e6027f0198021603af022d03980371012f01880246023202cb03" +
  "c903e201e0014e0244020902ff014402c202f8027d03b303b803b5032b037001e600ab01"

///|
let vf_extra25_fftfilt_yuv420p10_default : String = "07007400c90036018b01f8014d02ba020f037c0391037e005300400115010202d701c402990286035b0348001d000a01" +
  "df00cc01a1018e0263025003a50392036700540029011601eb01d801ad029a02ef02dc03b1039e007300600135012202" +
  "f701e402b902a6037b0368003d002a01ff00ec01c101ae02be002f01ec015d021a033103a2005f00d0018d0124029503" +
  "5203c30080005c018901d201ff0148028302b002f90226036f03ff035703a00000001601"

///|
let vf_extra25_fftfilt_yuv420p16_dc : String = "0000a0052215a425262da93d2b55ad652f65b2753292b48436a2b9943bbabdac3f0200004422c6144a25cd354f45d155" +
  "535dd66d5885da955c95dfa55fc2e1b46312e604682aea1c6c32ef247152f3447755fa657c75fe85808d039e85b507c6" +
  "89050c168c260e3190361341954e175999561c619e76208126043a09b111c5163b1f0126152b8b339f381641db47ef4c" +
  "6555795af062350496138e22ef21e6301354745b6b72cc89c4a0f08351c348a2a9110000"

///|
let vf_extra25_fftfilt_yuv422_weight : String = "07141633454254819310172d464c557b840003293d4a4c697b000a374946456b740a0339323831677b780a1739264865" +
  "8774031932384167706600152c38576372081c33476e731f1e4a396f631a0e554a76752110364a61751c2c5173788a83" +
  "100017011f44666b7d96630000141237595e706976500000"

///|
let vf_extra25_fftfilt_yuv444_dc : String = "01162338455a677c899eabc0cde2ef0411263348556a778c225574a7c6f9184b6a9dbcef0e416093b2e5e45736a988fb" +
  "d0d9464fbcc5125b88d1fe4774bdea3360a9b63f2cb5a2ff"

///|
let vf_extra25_fftfilt_yuv_dc : String = "698aa3c4ddfeffffff728bacc5e6ffffffff7394adcee7ffffffff7c95b6dfe0ffffffff8d8ec7c8ffffffff7576afb0" +
  "e9eaffffff7e77b8b1f2ebff6289ccf3366b92d5fc3f749bdeff4894a3bac9e0ffe239085f526178879e"

///|
let vf_extra25_fftfilt_yuv_dc_inherit_u : String = "698aa3c4ddfeffffff728bacc5e6ffffffff7394adcee7ffffffff7c95b6dfe0ffffffff8d8ec7c8ffffffff7576afb0" +
  "e9eaffffff7e77b8b1f2ebff6289ccf3366b92d5fc3f749bdeff48a3b2c9d8effff148176e61708796ad"

///|
let vf_extra25_fftfilt_yuv_dc_inherit_v : String = "698aa3c4ddfeffffff728bacc5e6ffffffff7394adcee7ffffffff7c95b6dfe0ffffffff8d8ec7c8ffffffff7576afb0" +
  "e9eaffffff7e77b8b1f2ebff6289ccf3366b92d5fc3f749bdeff48a3b2c9d8effff148176e61708796ad"

///|
let vf_extra25_fftfilt_yuv_default : String = "05263f60799ab3d4ed0e274861829bbcd5f60f30496a83a4bddef71831527b7cb5b6eff0292a63649d9ed7d811124b4c" +
  "85869fe0d91a13544d8e87c84e75b8df22577ec1e82b6087caf1348f9eb5c4dbffdd34035a4d5c738299"

///|
let vf_extra25_fftfilt_yuv_eval_frame_xy : String = "000000000000040e4900000000051221184e00000002020300033c00040d00000b003047000000000400192e00000000" +
  "1b07001529000014001400150000000000000000000004040404048f9eb5c4dbffdd34035a4d5c738299"

///|
let vf_extra25_fftfilt_yuv_func_cross : String = "051522322f3f5c5c890911222e3f5b6c688900162737445451617e002b2b3b3c5859858612231f3051516e6e00002818" +
  "55454d6e6a0b173824553162ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff"

///|
let vf_extra25_fftfilt_yuv_func_frame : String = "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff" +
  "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff"

///|
let vf_extra25_fftfilt_yuv_func_init : String = "0e0e0e0e00000e002e0e060606062626062600060e0e0e0e00000e002e0e060606062626062600060e0e0e0e00000e00" +
  "2e0e060606062626062600060a0a0a0a0a0a0a0a0a0a0a0a0a0a0a00003a5a3a5a3a00000000003a5a3a"

///|
let vf_extra25_fftfilt_yuv_weight : String = "051522322f3f5c5c890911222e3f5b6c688900162737445451617e002b2b3b3c5859858612231f3051516e6e00002818" +
  "55454d6e6a0b1738245531624e75b8df22577ec1e82b6087caf134000030503050300000000000305030"

///|
let vf_extra25_fftfilt_yuv_weight_inherit : String = "040d131b091230205607070f151d3c4432520009151e242c1a23410027181c1c2a2a5151071f00162a2b393900001600" +
  "3c25253533031a2a1038072f131d2e38081620303a0b1822323c0d0003516d5b805b0000000000415c4a"

///|
let vf_extra25_fftfilt_yuvj_dc : String = "23445d7e97b8d1f2ff2c45667fa0b9daf3ff2d4e6788a1c2dbfcff364f70999ad3d4ffff47488182bbbcf5f62f30696a" +
  "a3a4bdfef73831726baca5e66c93d6fd40759cdfff497ea5e8ff52adbcd3e2f9fffb5221786b7a91a0b7"

///|
test "fftfilt matches FFmpeg 9.0.2 references" {

  vf_extra_check(
    13,
    7,
    vf_extra_gray8,
    "gray8",
    "fftfilt",
    vf_extra25_input_gray13,
    vf_extra25_fftfilt_gray_default,
  )

  vf_extra_check(
    13,
    7,
    vf_extra_gray8,
    "gray8",
    "fftfilt=dc_Y=50",
    vf_extra25_input_gray13,
    vf_extra25_fftfilt_gray_dc,
  )

  vf_extra_check(
    13,
    7,
    vf_extra_gray8,
    "gray8",
    "fftfilt=weight_Y=exp(-(X*X+Y*Y)/50)",
    vf_extra25_input_gray13,
    vf_extra25_fftfilt_gray_weight_exp,
  )

  vf_extra_check(
    13,
    7,
    vf_extra_gray8,
    "gray8",
    "fftfilt=dc_Y=200:weight_Y=if(lt(X\\,3)\\,1\\,0.2)",
    vf_extra25_input_gray13,
    vf_extra25_fftfilt_gray_if,
  )

  vf_extra_check(
    13,
    7,
    vf_extra_gray8,
    "gray8",
    "fftfilt=10",
    vf_extra25_input_gray13,
    vf_extra25_fftfilt_gray_pos,
  )

  vf_extra_check(
    13,
    7,
    vf_extra_gray8,
    "gray8",
    "fftfilt=0:0:0:0.5",
    vf_extra25_input_gray13,
    vf_extra25_fftfilt_gray_pos_weight,
  )

  vf_extra_check(
    4,
    4,
    vf_extra_gray8,
    "gray8",
    "fftfilt",
    vf_extra25_input_gray4,
    vf_extra25_fftfilt_gray_4x4,
  )

  vf_extra_check(
    3,
    3,
    vf_extra_gray8,
    "gray8",
    "fftfilt",
    vf_extra25_input_gray3,
    vf_extra25_fftfilt_gray_3x3,
  )

  vf_extra_check(
    5,
    4,
    vf_extra25_packed2,
    "gray10le",
    "fftfilt",
    vf_extra25_input_gray10,
    vf_extra25_fftfilt_gray10_default,
  )

  vf_extra_check(
    4,
    3,
    vf_extra25_packed2,
    "gray16le",
    "fftfilt=dc_Y=1:weight_Y=0.5",
    vf_extra25_input_gray16,
    vf_extra25_fftfilt_gray16_dc,
  )

  vf_extra_check(
    10,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "fftfilt",
    vf_extra25_input_yuv420,
    vf_extra25_fftfilt_yuv_default,
  )

  vf_extra_check(
    10,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "fftfilt=dc_Y=100:dc_U=20:dc_V=5",
    vf_extra25_input_yuv420,
    vf_extra25_fftfilt_yuv_dc,
  )

  vf_extra_check(
    10,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "fftfilt=dc_Y=100:dc_U=20",
    vf_extra25_input_yuv420,
    vf_extra25_fftfilt_yuv_dc_inherit_u,
  )

  vf_extra_check(
    10,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "fftfilt=dc_Y=100:dc_V=20",
    vf_extra25_input_yuv420,
    vf_extra25_fftfilt_yuv_dc_inherit_v,
  )

  vf_extra_check(
    10,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "fftfilt=weight_Y=0.5:weight_U=1:weight_V=0",
    vf_extra25_input_yuv420,
    vf_extra25_fftfilt_yuv_weight,
  )

  vf_extra_check(
    10,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "fftfilt=weight_Y=0.25",
    vf_extra25_input_yuv420,
    vf_extra25_fftfilt_yuv_weight_inherit,
  )

  vf_extra_check(
    10,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "fftfilt=eval=frame:weight_Y=weight_Y(X\\,Y)*0.5",
    vf_extra25_input_yuv420,
    vf_extra25_fftfilt_yuv_func_frame,
  )

  vf_extra_check(
    10,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "fftfilt=eval=frame:weight_Y=0.5:weight_U=weight_Y(X\\,Y):weight_V=weight_U(X\\,Y)",
    vf_extra25_input_yuv420,
    vf_extra25_fftfilt_yuv_func_cross,
  )

  vf_extra_check(
    10,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "fftfilt=dc_Y=10:weight_Y=weight_Y(X\\,Y)",
    vf_extra25_input_yuv420,
    vf_extra25_fftfilt_yuv_func_init,
  )

  vf_extra_check(
    10,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "fftfilt=eval=frame:weight_Y=X/WS:weight_U=Y/HS:weight_V=1",
    vf_extra25_input_yuv420,
    vf_extra25_fftfilt_yuv_eval_frame_xy,
  )

  vf_extra_check(
    10,
    6,
    vf_extra_yuv420,
    "yuvj420p",
    "fftfilt=dc_Y=30",
    vf_extra25_input_yuv420,
    vf_extra25_fftfilt_yuvj_dc,
  )

  vf_extra_check(
    10,
    6,
    vf_extra25_yuv422,
    "yuv422p",
    "fftfilt=weight_Y=0.5",
    vf_extra25_input_yuv422,
    vf_extra25_fftfilt_yuv422_weight,
  )

  vf_extra_check(
    6,
    4,
    vf_extra25_yuv444,
    "yuv444p",
    "fftfilt=dc_V=10",
    vf_extra25_input_yuv444,
    vf_extra25_fftfilt_yuv444_dc,
  )

  vf_extra_check(
    10,
    6,
    vf_extra25_yuv420p_16bit,
    "yuv420p10le",
    "fftfilt",
    vf_extra25_input_yuv420p10,
    vf_extra25_fftfilt_yuv420p10_default,
  )

  vf_extra_check(
    10,
    6,
    vf_extra25_yuv420p_16bit,
    "yuv420p10le",
    "fftfilt=dc_Y=100:weight_Y=0.5",
    vf_extra25_input_yuv420p10,
    vf_extra25_fftfilt_yuv420p10_dc,
  )

  vf_extra_check(
    10,
    6,
    vf_extra25_yuv420p_16bit,
    "yuv420p16le",
    "fftfilt=dc_Y=2:weight_Y=0.75",
    vf_extra25_input_yuv420p16,
    vf_extra25_fftfilt_yuv420p16_dc,
  )

}

///|
test "fftfilt evaluates weights per frame" {
  let frames : Array[Bytes] = [
    vf_extra_hex(vf_extra25_multi_input_0),
    vf_extra_hex(vf_extra25_multi_input_1),
  ]
  let input = y4m_encode(10, 6, "yuv420p", frames, 25, 1)
  let (_, out) = filter_y4m(
    input,
    "fftfilt=eval=frame:weight_Y=X/WS:weight_U=Y/HS:weight_V=N/10",
  ) catch {
    error => fail(error.to_string())
  }
  let (_, decoded) = y4m_decode(out) catch { error => fail(error.to_string()) }
  assert_eq(decoded.length(), 2)
  assert_eq(
    vf_extra_values(decoded[0]),
    vf_extra_values(vf_extra_hex(vf_extra25_fftfilt_multi_2f_0)),
    msg="frame 0",
  )
  assert_eq(
    vf_extra_values(decoded[1]),
    vf_extra_values(vf_extra_hex(vf_extra25_fftfilt_multi_2f_1)),
    msg="frame 1",
  )
}

///|
test "fftfilt rejects invalid options and formats" {
  for filter in [
    "fftfilt=dc_Y=-1",
    "fftfilt=dc_Y=1001",
    "fftfilt=dc_U=1001",
    "fftfilt=dc_V=-1",
    "fftfilt=eval=2",
    "fftfilt=eval=foo",
    "fftfilt=unknown=1",
    "fftfilt=1:2:3:4:5:6:7:8",
  ] {
    assert_true(vf_extra_parse_fails(filter), msg=filter)
  }

  for filter in [
    "fftfilt=weight_Y=(",
    "fftfilt=weight_Y=foo(1)",
    "fftfilt=weight_U=1+",
  ] {
    assert_true(
      vf_extra_filter_rejects(
        10,
        6,
        vf_extra_yuv420,
        "yuv420p",
        filter,
        vf_extra25_input_yuv420,
      ),
      msg=filter,
    )
  }

  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra_rgb24,
      "rgb24",
      "fftfilt",
      vf_extra_input_rgb_8x6,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      4,
      4,
      Packed(2),
      "gray16be",
      "fftfilt",
      vf_extra21_field_input_gray16_4x4,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      6,
      4,
      vf_extra25_yuva420,
      "yuva420p",
      "fftfilt",
      vf_extra25_zero_yuva420,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      6,
      4,
      vf_extra25_yuv440,
      "yuv440p",
      "fftfilt",
      vf_extra25_zero_yuv440,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      2,
      2,
      vf_extra25_grayf32,
      "grayf32le",
      "fftfilt",
      vf_extra25_zero_grayf32,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      1,
      1,
      vf_extra_gray8,
      "gray8",
      "fftfilt",
      "00",
    ),
  )
}
