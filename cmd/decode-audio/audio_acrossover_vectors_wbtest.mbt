///|
test "acrossover s16 export matches FFmpeg overflow and scalar tails" {
  let nan = Float::reinterpret_from_uint(0x7FC00000U).to_double()
  let left = Array::make(17, 131072.25)
  let right = Array::make(17, 0.5)
  right[0] = nan
  right[16] = nan
  pcm_acrossover_prepare_wav_s16([left, right], Float)
  assert_eq(left[:16].to_owned(), Array::make(16, -1.0))
  assert_eq(left[16], 0.25)
  assert_eq(right[0], -1.0)
  assert_eq(right[15], 0.5)
  assert_eq(right[16], 0.0)

  let double = [131072.25, -131072.25, nan]
  pcm_acrossover_prepare_wav_s16([double], Double)
  assert_eq(double, [0.25, -0.25, 0.0])
}

///|
/// The left channel of `as_vec.wav` (8000 Hz, 16-bit) over its first
/// eight samples; the right channel is silent.
fn acrossover_vector_input() -> Array[Array[Double]] {
  let scale = 1.0 / 32768.0
  [
    [23574, -31705, -6884, 10902, -24804, 11618, -25137, -9555].map(value =>
      value.to_double() * scale
    ),
    Array::make(8, 0.0),
  ]
}

///|
/// The decibel gain of the reference, `expf(-6 dB)`.
fn acrossover_vector_db() -> Float {
  Float::from_double(
    @math.exp(Float::from_double(-6.0 * 2.302585092994046 / 20.0).to_double()),
  )
}

///|
test "acrossover vector matches the reference in double precision" {
  let edit = decode_audio_parse_edits(
    "acrossover=split=500|1200:order=4th:gain=0.5|-6dB:level=0.8:precision=double",
  )[0]
  guard edit is ACrossover(options) else { fail("not an acrossover") }
  let bands = @avfilter
    .audio_acrossover(
      acrossover_vector_input(),
      options~,
      precision=Double,
      sample_rate=8000,
    )
    .unwrap()
  assert_eq(bands.length(), 3)
  let expected : Array[Array[Double]] = [
    [
      7.028810407143793e-05, 0.0002505284727549818, 0.00028327707721474,
      0.0002362433474330254, 0.0009326670336625151, 0.002435135428422323,
      0.0032254789131857435, 0.001520955766440464,
    ],
    [
      0.0028418477191842735, 0.008693643113155096, 0.0013193290150455104,
      -0.024472782458844114, -0.03535627964773328, -0.011565016114879503,
      0.0209596450233777, 0.03285187120678437,
    ],
    [
      0.08412735839100306, -0.4156605206667974, 0.6722648588168589,
      -0.20465873545526225, -0.49618628356439065, 0.5378734312143981,
      -0.38108760327905195, 0.3851389574585332,
    ],
  ]
  for band in 0..<3 {
    assert_eq(bands[band][0], expected[band])
    assert_eq(bands[band][1], Array::make(8, 0.0))
  }
}

///|
test "acrossover vector matches the reference in single precision" {
  let edit = decode_audio_parse_edits(
    "acrossover=split=500|1200:order=4th:gain=0.5|-6dB:level=0.8:precision=float",
  )[0]
  guard edit is ACrossover(options) else { fail("not an acrossover") }
  let bands = @avfilter
    .audio_acrossover(
      acrossover_vector_input(),
      options~,
      precision=Float,
      sample_rate=8000,
    )
    .unwrap()
  let expected : Array[Array[Double]] = [
    [
      7.02881152392365e-05, 0.00025052850833162665, 0.00028327718609943986,
      0.00023624347522854805, 0.0009326671715825796, 0.002435135655105114,
      0.0032254797406494617, 0.0015209582634270191,
    ],
    [
      0.0028418474830687046, 0.008693641982972622, 0.0013193254126235843,
      -0.024472789838910103, -0.03535629063844681, -0.011565024964511395,
      0.0209596436470747, 0.03285188227891922,
    ],
    [
      0.08412735164165497, -0.4156605005264282, 0.672264814376831,
      -0.20465873181819916, -0.4961863160133362, 0.5378734469413757,
      -0.3810875117778778, 0.38513898849487305,
    ],
  ]
  for band in 0..<3 {
    // The reference values are the floats the filter computed; this
    // port keeps them as doubles that hold exactly those floats.
    assert_eq(
      bands[band][0],
      expected[band].map(value => Float::from_double(value).to_double()),
    )
  }
  // The decibel gain of the parser is the reference's `expf`.
  assert_eq(acrossover_vector_db().to_double(), 0.501187264919281)
}

///|
test "acrossover vector matches the reference for a sixth order split" {
  let edit = decode_audio_parse_edits(
    "acrossover=split=700:order=6th:precision=double",
  )[0]
  guard edit is ACrossover(options) else { fail("not an acrossover") }
  let bands = @avfilter
    .audio_acrossover(
      acrossover_vector_input(),
      options~,
      precision=Double,
      sample_rate=8000,
    )
    .unwrap()
  let expected = [
    0.00011881519538161035, 0.0010074641006517816, 0.003887951692027074,
    0.0089932022485947, 0.013476544439941066, 0.011798712745276477,
    -0.0011876785299491455, -0.027474420170120226,
  ]
  assert_eq(bands[0][0], expected)
}
