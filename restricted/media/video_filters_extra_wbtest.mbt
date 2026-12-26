///|
fn vf_extra_digit(code : UInt16) -> Int {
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
fn vf_extra_hex(text : String) -> Bytes {
  let count = text.length() / 2
  let values : Array[Byte] = Array::makei(count, i => {
    let high = vf_extra_digit(text[i * 2])
    let low = vf_extra_digit(text[i * 2 + 1])
    ((high << 4) | low).to_byte()
  })
  Bytes::from_array(values)
}

///|
fn vf_extra_values(data : Bytes) -> Array[Int] {
  Array::makei(data.length(), i => data[i].to_int() & 0xFF)
}

///|
let vf_extra_yuv420 : VideoLayout = PlanarYuv(
  sample_bytes=1,
  chroma_w_shift=1,
  chroma_h_shift=1,
  alpha=false,
)

///|
let vf_extra_gbrp : VideoLayout = PlanarRgb(sample_bytes=1, alpha=false)

///|
fn vf_extra_check(
  width : Int32,
  height : Int32,
  layout : VideoLayout,
  format : String,
  filter : String,
  input_hex : String,
  expected_hex : String,
) -> Unit raise {
  let out = video_filter(
    vf_extra_hex(input_hex),
    width,
    height,
    layout,
    format,
    extract_parse_filters(filter),
  ).unwrap()
  assert_eq(out.width, width, msg=filter)
  assert_eq(out.height, height, msg=filter)
  assert_eq(
    vf_extra_values(out.data),
    vf_extra_values(vf_extra_hex(expected_hex)),
    msg=filter,
  )
}

///|
fn vf_extra_check_dims(
  width : Int32,
  height : Int32,
  layout : VideoLayout,
  format : String,
  filter : String,
  input_hex : String,
  out_w : Int32,
  out_h : Int32,
  expected_hex : String,
) -> Unit raise {
  let out = video_filter(
    vf_extra_hex(input_hex),
    width,
    height,
    layout,
    format,
    extract_parse_filters(filter),
  ).unwrap()
  assert_true(out.width == out_w, msg=filter)
  assert_true(out.height == out_h, msg=filter)
  assert_eq(
    vf_extra_values(out.data),
    vf_extra_values(vf_extra_hex(expected_hex)),
    msg=filter,
  )
}

///|
let vf_extra_input_8x6 : String = "00254a6f94b9de0311365b80a5caef1422476c91b6db0025" +
  "33587da2c7ec113644698eb3d8fd2247557a9fc4e90e335811283f563a51687f" +
  "637a91a85b6875827a8794a199a6b3c0"

///|
let vf_extra_input_rgb_8x6 : String = "0b5299286fb6458cd362a9f07fc60d9c" +
  "e32ab90047d61d644087ce5da4eb7ac10897de25b4fb42d1185fee357c0b52" +
  "9975bc0392d920aff63dcc135ae93077064d94236ab14087ceaaf138c70e55e" +
  "42b7201488f1e65ac3b82c9589fe675bc03df266dfc438a1960a7367dc4539" +
  "ae170b7fe8dd41baaf138145ba23178bf4e95dc6bb2f988cf16a5ec33c20950" +
  "df266d"

///|
let vf_extra_input_gbrp_6x4 : String = "0726456483a236557493b2d16584a3c2" +
  "e10094b3d2f1102f446382a1c0df7392b1d0ef0ea2c1e0ff1e3dd1f00f2e4d" +
  "6c81a0bfdefd1cb0cfee0d2c4bdffe1d3c5b7a0e2d4c6b8aa9"

///|
test "pad matches FFmpeg 9.0.2 references" {
  let pad_yuv = "515151515151515151515151515151515151515151515151515100254a6f" +
    "94b9de035151515111365b80a5caef145151515122476c91b6db00255151" +
    "515133587da2c7ec11365151515144698eb3d8fd224751515151557a9fc4" +
    "e90e33585151515151515151515151515151515151515151515151515151" +
    "5a5a5a5a5a5a5a11283f565a5a3a51687f5a5a637a91a85a5a5a5a5a5a5a" +
    "f0f0f0f0f0f0f05b687582f0f07a8794a1f0f099a6b3c0f0f0f0f0f0f0f0"
  vf_extra_check_dims(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "pad=12:10:2:2:red",
    vf_extra_input_8x6,
    12,
    10,
    pad_yuv,
  )
  let pad_yuv_expr = "ebebebebebebebebebebebebebebebebebebebebebebebebebeb00254a6f" +
    "94b9de03ebebebeb11365b80a5caef14ebebebeb22476c91b6db0025ebeb" +
    "ebeb33587da2c7ec1136ebebebeb44698eb3d8fd2247ebebebeb557a9fc4" +
    "e90e3358ebebebebebebebebebebebebebebebebebebebebebebebebebeb" +
    "8080808080808011283f5680803a51687f8080637a91a880808080808080" +
    "808080808080805b68758280807a8794a1808099a6b3c080808080808080"
  vf_extra_check_dims(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "pad=w=iw+4:h=ih+4:x=(ow-iw)/2:y=(oh-ih)/2:color=white",
    vf_extra_input_8x6,
    12,
    10,
    pad_yuv_expr,
  )
  let pad_rgb = "336699336699336699336699336699336699336699336699336699336699" +
    "3366993366993366990b5299286fb6458cd362a9f07fc60d9ce32ab90047" +
    "d61d643366993366993366993366994087ce5da4eb7ac10897de25b4fb42" +
    "d1185fee357c0b529933669933669933669933669975bc0392d920aff63d" +
    "cc135ae93077064d94236ab14087ce336699336699336699336699aaf138" +
    "c70e55e42b7201488f1e65ac3b82c9589fe675bc03336699336699336699" +
    "336699df266dfc438a1960a7367dc4539ae170b7fe8dd41baaf138336699" +
    "336699336699336699145ba23178bf4e95dc6bb2f988cf16a5ec33c20950" +
    "df266d336699336699336699336699336699336699336699336699336699" +
    "336699336699336699336699336699336699"
  vf_extra_check_dims(
    8,
    6,
    Packed(3),
    "rgb24",
    "pad=w=12:h=8:x=1:y=1:color=#336699",
    vf_extra_input_rgb_8x6,
    12,
    8,
    pad_rgb,
  )
}

///|
test "rotate matches FFmpeg 9.0.2 references" {
  let rot_yuv = "101011142c1010101010101032253c657c101010103c2e465d758cb5" +
    "cc10455d4f677f96aec5e62067597188a0b7cfbc7607587892a9c1d8a3081e" +
    "156b8babcbdafa45292d24109dbddd6c3132443b33101010bc103050534a10" +
    "803f278080452e2d5555745d5c5b56697d8b8a7974889ca89d807b69808081" +
    "706c8682a2918d89829ca7aeaa9ca2aeb9c0b7"
  vf_extra_check_dims(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "rotate=PI/6:ow=rotw(PI/6):oh=roth(PI/6)",
    vf_extra_input_8x6,
    10,
    9,
    rot_yuv,
  )
  let rot_yuv_90 = "5544332211007a69584736259f8e7d6c5b4ac4b3a291806fe9d8c7b6" +
    "a5940efdecdbcab933221100efde584736251403633a117a512891683fa87f56" +
    "997a5ba68768b39475c0a182"
  vf_extra_check_dims(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "rotate=PI/2:ow=6:oh=8:fillcolor=blue",
    vf_extra_input_8x6,
    6,
    8,
    rot_yuv_90,
  )
  let rot_yuv_nearest = "000000000000000000000000111100250000000000332211364a4a" +
    "000000443333475b5b6f9400005544587d6c80a594b900557a8e7da2b6a5ca" +
    "de037a9f9fb3c7c7dbef1403009fc4e9d8ec112514140000e9e90e22363625" +
    "000000000e33584736000000111100003a3a112800633a513f3f637a686856" +
    "7a91917f7f005b5b00007a7a5b6800997a87757599a6949482a6b3b3a1a1"
  vf_extra_check_dims(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "rotate=PI/4:ow=10:oh=10:fillcolor=none:bilinear=0",
    vf_extra_input_8x6,
    10,
    10,
    rot_yuv_nearest,
  )
  let rot_rgb = "ff0000ff0000ff0000266db44a91d8ff0000ff0000ff0000ff0000ff0000" +
    "ff0000ff000071b83460a7d83279c0569da3ff0000ff0000ff0000ff0000" +
    "ff0000bc9a4aab77397dc4406cb38b5ba2887fc661ff0000ff0000ff0000" +
    "684e95f63e84c85256b77e45a6dc3495cb2384cb62a8cb36ff0000ff0000" +
    "2f76bd745aa1a94990ab387f7b426ecf4b5dbabf4cad9b3bd1385fff0000" +
    "276eb53b82c93c83ca2f72b91a61a86e50973e4486d12e75b61d644d4087" +
    "3b82c95097de64abf265aca3549be2438ad13279c04568af0f569d893178" +
    "ff000064abf279c0878ed51c8ed57d7dc47a6cb3825aa168357cc30f569d" +
    "ff0000ff00008ed51ca2e930b75e45b75f45a5ec337fc60d5aa168ff0000" +
    "ff0000ff0000ff0000b75e45cb1259df266dca7258a5ec33ff0000ff0000"
  vf_extra_check_dims(
    8,
    6,
    Packed(3),
    "rgb24",
    "rotate=PI/4:ow=10:oh=10:fillcolor=red",
    vf_extra_input_rgb_8x6,
    10,
    10,
    rot_rgb,
  )
}

///|
test "median matches FFmpeg 9.0.2 references" {
  let median_yuv = "11254a6f94b9b91422365b80a5b9b91433476c91b6c7362544587da2" +
    "c7c7362555698eb3c7c73636557a9fc4c4333347283a51563a51687f6368" +
    "7f91687582827a8794a19999a6b3"
  vf_extra_check(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "median",
    vf_extra_input_8x6,
    median_yuv,
  )
  let median_yuv_p = "0011365b80a514031122476c91a514032233587da2a514143344" +
    "698eb322222244557a9fb322223355557a9fb322223311283f56283a515651" +
    "637a7f5b687582687582828794a1a1"
  vf_extra_check(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "median=radius=1:radiusV=2:percentile=0.25",
    vf_extra_input_8x6,
    median_yuv_p,
  )
  let median_gbrp = "2636557493a236557493a2a26584a3b2b22f94a3c2d22f2f4463" +
    "82a1c0df7392b1d0ef0ea2c1e0ff1e3dd1f00f2e4d6ca0b0bfde4b2cb0bfbf" +
    "5b4b4bb0b04c4c5b7a2d2d4c5b7a8a"
  vf_extra_check(
    6,
    4,
    vf_extra_gbrp,
    "gbrp",
    "median=radius=1:planes=5",
    vf_extra_input_gbrp_6x4,
    median_gbrp,
  )
}

///|
let vf_extra_fade_inputs : Array[String] = [
  "00254a6f11365b8011285b68",
  "355a7fa4466b90b52e456e7b",
  "6a8fb4d97ba0c5ea4b62818e",
  "9fc4e90eb0d5fa1f687f94a1",
  "d4f91e43e50a2f54859ca7b4",
]

///|
fn vf_extra_fade_y4m() -> Bytes raise {
  let frames : Array[Bytes] = []
  for text in vf_extra_fade_inputs {
    frames.push(vf_extra_hex(text))
  }
  y4m_encode(4, 2, "yuv420p", frames, 25, 1)
}

///|
test "fade matches FFmpeg 9.0.2 references across Y4M frames" {
  let input = vf_extra_fade_y4m() catch { error => fail(error.to_string()) }
  let (info, out) = filter_y4m(input, "fade=t=in:st=0:nb_frames=4") catch {
    error => fail(error.to_string())
  }
  assert_eq(vf_test_int(info, "frame_count"), 5)
  let (_, frames) = y4m_decode(out) catch { error => fail(error.to_string()) }
  let expected_in : Array[String] = [
    "101010101010101080808080",
    "19232c351e2730396b717b7f",
    "3d50627546586b7d65718087",
    "7b97b30f88a4c01b6e7f8f99",
    "d4f91e43e50a2f54859ca7b4",
  ]
  assert_eq(frames.length(), 5)
  for i in 0..<5 {
    assert_eq(
      vf_extra_values(frames[i]),
      vf_extra_values(vf_extra_hex(expected_in[i])),
      msg="fade in frame \{i}",
    )
  }
  let (_, out2) = filter_y4m(input, "fade=t=out:st=1:nb_frames=2") catch {
    error => fail(error.to_string())
  }
  let (_, frames2) = y4m_decode(out2) catch { error => fail(error.to_string()) }
  let expected_out : Array[String] = [
    "00254a6f11365b8011285b68",
    "355a7fa4466b90b52e456e7b",
    "6a8fb4d97ba0c5ea4b62818e",
    "9fc4e90eb0d5fa1f687f94a1",
    "d4f91e43e50a2f54859ca7b4",
  ]
  assert_eq(frames2.length(), 5)
  for i in 0..<5 {
    assert_eq(
      vf_extra_values(frames2[i]),
      vf_extra_values(vf_extra_hex(expected_out[i])),
      msg="fade out frame \{i}",
    )
  }
}

///|
test "fade to white on RGB and fade alpha" {
  let input_rgb: Bytes = vf_extra_hex(
    "2168af3e85cc5ba2e978bf06569de473ba0190d71eadf43b",
  )
  let (info, out) = filter_video_frame(
    input_rgb,
    4,
    2,
    "rgb24",
    "fade=t=in:st=0:nb_frames=2:color=white",
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(vf_test_int(info, "width"), 4)
  assert_eq(vf_test_int(info, "height"), 2)
  assert_eq(
    vf_extra_values(out),
    vf_extra_values(
      vf_extra_hex("ffffffffffffffffffffffffffffffffffffffffffffffff"),
    ),
  )
  // Alpha-only fade on yuva420p at frame 0 fades alpha to zero.
  let yuva_layout = PlanarYuv(
    sample_bytes=1,
    chroma_w_shift=1,
    chroma_h_shift=1,
    alpha=true,
  )
  let yuva_input : Bytes = b"\x10\x20\x30\x40\x50\x60\x70\x80\x90\xa0\xb0\xc0" +
    b"\xd0\xe0\xf0\x01\xff\xee\xdd\xcc"
  let out_alpha = video_filter(
    yuva_input,
    4,
    2,
    yuva_layout,
    "yuva420p",
    extract_parse_filters("fade=t=in:st=0:nb_frames=2:alpha=1"),
  ).unwrap()
  let values = vf_extra_values(out_alpha.data)
  assert_eq(values[12], 0)
  assert_eq(values[13], 0)
  assert_eq(values[14], 0)
  assert_eq(values[15], 0)
  assert_eq(values[16], 0)
  assert_eq(values[17], 0)
  assert_eq(values[18], 0)
  assert_eq(values[19], 0)
  assert_eq(values[0], 0x10)
}

///|
test "pad, rotate, median and fade parse and reject bad options" {
  match extract_parse_filters("pad,rotate,median,fade")[:] {
    [Pad(pad), Rotate(rotate), Median(median), Fade(fade)] => {
      assert_eq([pad.width, pad.height, pad.x, pad.y], ["iw", "ih", "0", "0"])
      assert_eq(pad.color, "black")
      assert_eq([rotate.angle, rotate.out_w, rotate.out_h], ["0", "iw", "ih"])
      assert_true(rotate.fill_enable)
      assert_true(rotate.bilinear)
      assert_eq([median.radius, median.radius_v, median.planes], [1, 0, 15])
      assert_true(median.percentile == 0.5)
      assert_false(fade.fade_out)
      assert_eq([fade.start_frame, fade.nb_frames], [0, 25])
      assert_false(fade.alpha)
      assert_eq(fade.color, "black")
    }
    _ => fail("unexpected defaults")
  }
  match extract_parse_filters(
    "pad=14:12:2:2:red:frame,rotate=a=PI/4:ow=rotw(PI/4):oh=roth(PI/4):c=none:bilinear=0,median=2:7:3:0.75,fade=out:1:2:1:0.5s:250ms:white",
  )[:] {
    [Pad(pad), Rotate(rotate), Median(median), Fade(fade)] => {
      assert_eq([pad.width, pad.height, pad.x, pad.y], ["14", "12", "2", "2"])
      assert_eq(pad.color, "red")
      assert_true(pad.eval_frame)
      assert_eq(rotate.angle, "PI/4")
      assert_eq(rotate.out_w, "rotw(PI/4)")
      assert_eq(rotate.out_h, "roth(PI/4)")
      assert_false(rotate.fill_enable)
      assert_false(rotate.bilinear)
      assert_eq([median.radius, median.planes, median.radius_v], [2, 7, 3])
      assert_true(median.percentile == 0.75)
      assert_true(fade.fade_out)
      assert_eq([fade.start_frame, fade.nb_frames], [1, 2])
      assert_true(fade.alpha)
      assert_true(fade.start_time == 0.5)
      assert_true(fade.duration == 0.25)
      assert_eq(fade.color, "white")
    }
    _ => fail("unexpected configured chain")
  }
  for spec in [
    "pad=x=expr(", "pad=color=no-such-color", "pad=eval=bad", "pad=unknown=1",
    "rotate=angle=(", "rotate=out_h=rotw()",
    "rotate=fillcolor=nope", "rotate=bilinear=maybe", "rotate=unknown=1",
    "median=radius=0", "median=radius=128", "median=planes=16",
    "median=radiusV=128", "median=percentile=1.5", "median=unknown=1",
    "fade=type=sideways", "fade=nb_frames=0", "fade=start_time=-1s",
    "fade=duration=bad", "fade=color=nope", "fade=alpha=maybe",
    "fade=unknown=1",
  ] {
    let mut rejected = false
    ignore(extract_parse_filters(spec)) catch {
      _ => rejected = true
    }
    assert_true(rejected, msg=spec)
  }
  // Invalid geometry/options at kernel time.
  assert_true(
    video_filter(
      vf_extra_hex(vf_extra_input_8x6),
      8,
      6,
      vf_extra_yuv420,
      "yuv420p",
      extract_parse_filters("pad=4:4:0:0"),
    )
    is Err(_),
  )
  assert_true(
    video_filter(
      vf_extra_hex(vf_extra_input_rgb_8x6),
      8,
      6,
      Packed(3),
      "rgb24",
      extract_parse_filters("median"),
    )
    is Err(_),
  )
  assert_true(
    video_filter(
      vf_extra_hex(vf_extra_input_8x6),
      8,
      6,
      vf_extra_yuv420,
      "yuv420p",
      extract_parse_filters("rotate=out_w=0"),
    )
    is Err(_),
  )
  assert_true(
    video_filter(
      vf_extra_hex("00000000"),
      2,
      1,
      Packed(2),
      "gray16le",
      extract_parse_filters("fade"),
    )
    is Err(_),
  )
}

///|
test "fade time-based and 10-bit rotate match FFmpeg 9.0.2" {
  let input = vf_extra_fade_y4m() catch { error => fail(error.to_string()) }
  let (_, out) = filter_y4m(input, "fade=t=in:st=0.04:d=0.12") catch {
    error => fail(error.to_string())
  }
  let (_, frames) = y4m_decode(out) catch { error => fail(error.to_string()) }
  let expected : Array[String] = [
    "101010101010101080808080",
    "101010101010101080808080",
    "2e3a475334404c596e768085",
    "6f88a10f7b93ac1a707f8d96",
    "d4f91e43e50a2f54859ca7b4",
  ]
  assert_eq(frames.length(), 5)
  for i in 0..<5 {
    assert_eq(
      vf_extra_values(frames[i]),
      vf_extra_values(vf_extra_hex(expected[i])),
      msg="fade time frame \{i}",
    )
  }
  let input10 = vf_extra_hex(
    "0d141b222930373e454c535a61686f767d848b9299a0a7aeb5bcc3cad1d8df" +
    "e6edf4fb020910171e252c333a41484f565d646b727980878e959ca3aab1b8" +
    "bfc6cdd4dbe2e9f0f7fe",
  )
  let layout10 = PlanarYuv(
    sample_bytes=2,
    chroma_w_shift=0,
    chroma_h_shift=0,
    alpha=false,
  )
  let out10 = video_filter(
    input10,
    4,
    3,
    layout10,
    "yuv444p10le",
    extract_parse_filters("rotate=PI/6:ow=6:oh=4:fillcolor=red"),
  ).unwrap()
  assert_true(out10.width == 6, msg="rotate 10-bit width")
  assert_true(out10.height == 4, msg="rotate 10-bit height")
  let expected10 = "4701bd33f74d073e47014701647b746b764d863dce650950b58cd38a" +
    "2d853d759c648048ae85da91069e32aa4c9530796a0156a874a928736a016a" +
    "011a4e5e1c3f4bd1947f3c39a75d347b320c2de51cbc5d20c2562d8239ae45" +
    "da51f43cd820c3030d84479e578ec303c303b4cbc4bbc69dd68d1eb659a005" +
    "dd23db7dd58dc5ecb4d098fed52ae256ee82fa9ce580c9"
  assert_eq(
    vf_extra_values(out10.data),
    vf_extra_values(vf_extra_hex(expected10)),
    msg="rotate 10-bit",
  )
}

///|
test "10-bit median and fade match FFmpeg 9.0.2" {
  let input10 = vf_extra_hex(
    "0d00320057007c00a100c600eb00100135015a017f01a401c901ee011302" +
    "38025d028202a702cc02f10216033b0360038503aa03cf03f40319003e00" +
    "63008800ad00d200f7001c01",
  )
  let layout10 = PlanarYuv(
    sample_bytes=2,
    chroma_w_shift=0,
    chroma_h_shift=0,
    alpha=false,
  )
  let median10 = video_filter(
    input10,
    4,
    3,
    layout10,
    "yuv444p10le",
    extract_parse_filters("median"),
  ).unwrap()
  let expected_median10 = "320057007c007c00a100c600eb001001350135015a017f01ee0113" +
    "02380238025d028202a702cc02f102f10216033b0385038503aa03cf03ad" +
    "00d200f7001c01ad00ad00d200f700"
  assert_eq(
    vf_extra_values(median10.data),
    vf_extra_values(vf_extra_hex(expected_median10)),
    msg="median 10-bit",
  )
  let fade10 = video_filter(
    input10,
    4,
    3,
    layout10,
    "yuv444p10le",
    extract_parse_filters("fade=t=in:st=0:nb_frames=2"),
  ).unwrap()
  let expected_fade10 = "400040004000400040004000400040004000400040004000000200020002" +
    "000200020002000200020002000200020002000200020002000200020002" +
    "000200020002000200020002"
  assert_eq(
    vf_extra_values(fade10.data),
    vf_extra_values(vf_extra_hex(expected_fade10)),
    msg="fade 10-bit",
  )
}
