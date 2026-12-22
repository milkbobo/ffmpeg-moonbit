///|
fn video_more_digit(code : UInt16) -> Int {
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
fn video_more_bytes(text : String) -> Bytes {
  let count = text.length() / 2
  let values : Array[Byte] = Array::makei(count, i => {
    let high = video_more_digit(text[i * 2])
    let low = video_more_digit(text[i * 2 + 1])
    ((high << 4) | low).to_byte()
  })
  Bytes::from_array(values)
}

///|
fn video_more_values(data : Bytes) -> Array[Int] {
  Array::makei(data.length(), i => data[i].to_int() & 0xFF)
}

///|
fn video_more_check(
  width : Int32,
  height : Int32,
  layout : VideoLayout,
  format : String,
  filter : String,
  input_hex : String,
  output_hex : String,
) -> Unit raise {
  let out = video_filter(
    video_more_bytes(input_hex),
    width,
    height,
    layout,
    format,
    extract_parse_filters(filter),
  ).unwrap()
  assert_eq(
    video_more_values(out.data),
    video_more_values(video_more_bytes(output_hex)),
    msg=filter,
  )
}

///|
test "drawbox and drawgrid match old FFmpeg vectors" {
  let yuv420 = PlanarYuv(
    sample_bytes=1,
    chroma_w_shift=1,
    chroma_h_shift=1,
    alpha=false,
  )
  let yuv444 = PlanarYuv(
    sample_bytes=1,
    chroma_w_shift=0,
    chroma_h_shift=0,
    alpha=false,
  )
  let yuv410 = PlanarYuv(
    sample_bytes=1,
    chroma_w_shift=2,
    chroma_h_shift=2,
    alpha=false,
  )
  video_more_check(
    8,
    6,
    yuv420,
    "yuv420p",
    "drawbox=x=1:y=1:w=5:h=3:t=1:color=white@0.5",
    "4670f968b223e02be3629fe7460411972dd88a355363187ddee383163f7bb0b0aa9f20d21f31b85c35f01d071413305e60479000fe651b23e680e5a582461a2541c2aef658e2ede5",
    "4670f968b223e02be3a6c4e8987711972de18a3553a6187ddee6b68094b2b0b0aa9f20d21f31b85c35f01d071413305e6f7184009f787223e680e5a5817065256f9085f658e2ede5",
  )
  video_more_check(
    4,
    4,
    yuv444,
    "yuv444p",
    "drawbox=x=0:y=1:w=4:h=2:t=2:color=0x112233aa",
    "4687a8715de34f166571139640f84b0e54dcd61804f3c38ffc541dda0e1947d8a03a85befa049e82f0d3ac95ae12961c",
    "4687a8713b6736233d41224e40f84b0e54dcd6185dad9d8bb07765a40e1947d8a03a85bea250847a9f958881ae12961c",
  )
  video_more_check(
    8,
    6,
    yuv420,
    "yuv420p",
    "drawgrid=x=-1:y=1:w=3:h=2:t=1:color=yellow@0.5",
    "469e587b07a2bd00e77f87453bec86857be023fbb4836fa21ac5b69edeb7ddff97d5ebabd6d684a7acb73b244912fcdaf9fdf2b818f5b0f6d4a181efcd651a74e713226be43946ed",
    "469e947b07b9bd00dca8ac8b86dfabab7be07afbb4aa6fa275cbc3b7d8c4d7e897d5deabd6d484a7bec4867a8d71e7d64a2d2c3a122c244941221e47a08b8289a7818387a68687a8",
  )
  video_more_check(
    8,
    8,
    yuv410,
    "yuv410p",
    "drawgrid=x=2:y=-2:w=4:h=3:t=2:color=invert",
    "46b60784b2622beb6a8efbf535dfc0fda2e46fde65131ab438365063ad5574278e715197b1a96acd679bcab2e41261984557239425bd7b5fcb31d09473f41a9c3abbdca6aae5f371",
    "46b6f87bb262d4149571040aca203f025d1b90219aece54b3836af9cad558bd8718eae684e5695329864354d1bed9e674557dc6b25bd84a034ce2f6b8c0be5633abbdca6aae5f371",
  )
}

///|
test "edgedetect and unsharp match old FFmpeg vectors" {
  let gray = Packed(1)
  let gbrp = PlanarRgb(sample_bytes=1, alpha=false)
  let yuv420 = PlanarYuv(
    sample_bytes=1,
    chroma_w_shift=1,
    chroma_h_shift=1,
    alpha=false,
  )
  video_more_check(
    8,
    6,
    gray,
    "gray8",
    "edgedetect",
    "46cdb68d5c219ad6ec9d70a42fd3fb74c9e8bcc116a3c6c656a7e9277cf30a4f840cb7838c7b50f2237f5a417e12c756",
    "000000000000000000ff00f8c4ff000000ff000000ffff0000ff00000000000000fffffefc00ff000000000000000000",
  )
  video_more_check(
    8,
    6,
    gbrp,
    "gbrp",
    "edgedetect=mode=colormix:high=0.3:low=0.1",
    "46e4669707e108c06eabe45329c735ebf1ec08a4c73371d9741883ec4c91a1777ba71c6f684d3618de62e9cf19112d14de0d864d3f4d1132ba526cdfbe1219ebe00c501c363c4c79aad392ed44f1bcafa7dfbf175864ccaf7a3f21901cf48c66475760a6639820d7abb530f3b394373f50301628568b9600026235a100d1af6062602fcc041d491a1ed5185c157f39b8",
    "2372334b03700460375572a914639a75787683526319b46c3a8b41762648503b3dd38db2b3a69a0c6f3174670c08160a6f0643261f2608195d29b56f5f098c757085288d9a1ea53c55e9c8762278dd57536fdf0b2cb19c573d1f10480e7a4633232b3053314c106b555a97f959c91b1f28970b93aa454b0001921a5000e8d73031a01766818e240d0f6a0c2e0a3f1c5c",
  )
  video_more_check(
    8,
    6,
    yuv420,
    "yuv420p",
    "unsharp=la=1.5:ca=-0.5:lx=3:ly=3:cx=3:cy=3",
    "47fb15a0b2a076abf0ba580323ba706318f0558778c31deb928a1cb01b2f379e7142825c43201c3e9a46785eb31192d12a67b7294c15dc9bb1e3ba8464a1191333b50a56fce8f9fd",
    "00ff00f2e6b258d3ffdf3a0000ff552b00ff29c68eff00ffbda900ff001213cf660dad4a31000000c517933eff00ccff32669e465446bb94a7c8b58e67872b195ba13d5ee5dbe1e5",
  )
  video_more_check(
    8,
    6,
    yuv420,
    "yuv420p",
    "drawbox=x=1:y=1:w=4:h=3:t=1:color=red@0.5,unsharp=la=1:lx=3:ly=3",
    "4713c4aa5c5fe59572c9ccb21daeaada3ff4a16a2953c9fdb0fbb574eacdcdc668dee8481ef20263552a07ec4e11f88f76c2e80559dda704a87308290930193b865dc491c294a680",
    "4400f8c24a3aff7883a18e8709da9ee709b6b563111dd5ffd2a97053c2fff1d94fffff1c00ff0044510200ff3800ff8c6874a105597a6d04a87308297cbf843bd4cae491c294a680",
  )
  assert_true(
    video_filter(
      video_more_bytes("00000000"),
      2,
      2,
      yuv420,
      "yuv420p",
      extract_parse_filters("edgedetect"),
    )
    is Err(_),
  )
  assert_true(
    video_filter(
      video_more_bytes("00000000"),
      2,
      2,
      PlanarRgb(sample_bytes=1, alpha=true),
      "rgba",
      extract_parse_filters("drawbox"),
    )
    is Err(_),
  )
}
