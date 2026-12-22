// Reference vectors for acrossover: the first eight samples of the left
// channel of as_vec.wav at 8 kHz (16-bit; right silent), as FFmpeg n9.0.3.
// MoonBit restricted adaptation by the project contributors, 2026-12-15.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.

///|
/// The left channel of `as_vec.wav` (8000 Hz, 16-bit) over its first
/// eight samples; the right channel is silent.
fn acrossover_test_input() -> Array[Array[Double]] {
  let scale = 1.0 / 32768.0
  [
    [23574, -31705, -6884, 10902, -24804, 11618, -25137, -9555].map(value =>
      value.to_double() * scale
    ),
    Array::make(8, 0.0),
  ]
}

///|
test "acrossover vector matches the reference in double precision" {
  let options : ACrossoverOptions = {
    splits: [500.0, 1200.0],
    order: 1,
    level_in: Float::from_double(0.8),
    gains: [
      Float::from_double(0.5),
      av_expf(Float::from_double(-6.0 * 2.302585092994046 / 20.0)),
      Float::from_double(1.0),
    ],
    precision: Some(Double),
  }
  let bands = audio_acrossover(
    acrossover_test_input(),
    options~,
    precision=Double,
    sample_rate=8000,
  ).unwrap()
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
  let options : ACrossoverOptions = {
    splits: [500.0, 1200.0],
    order: 1,
    level_in: Float::from_double(0.8),
    gains: [
      Float::from_double(0.5),
      av_expf(Float::from_double(-6.0 * 2.302585092994046 / 20.0)),
      Float::from_double(1.0),
    ],
    precision: Some(Float),
  }
  let bands = audio_acrossover(
    acrossover_test_input(),
    options~,
    precision=Float,
    sample_rate=8000,
  ).unwrap()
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
    assert_eq(
      bands[band][0],
      expected[band].map(value => Float::from_double(value).to_double()),
    )
  }
  assert_eq(
    av_expf(Float::from_double(-6.0 * 2.302585092994046 / 20.0)).to_double(),
    0.501187264919281,
  )
}

///|
test "acrossover vector matches the reference for a sixth order split" {
  let options : ACrossoverOptions = {
    splits: [700.0],
    order: 2,
    level_in: Float::from_double(1.0),
    gains: [Float::from_double(1.0), Float::from_double(1.0)],
    precision: Some(Double),
  }
  let bands = audio_acrossover(
    acrossover_test_input(),
    options~,
    precision=Double,
    sample_rate=8000,
  ).unwrap()
  let expected = [
    0.00011881519538161035, 0.0010074641006517816, 0.003887951692027074,
    0.0089932022485947, 0.013476544439941066, 0.011798712745276477,
    -0.0011876785299491455, -0.027474420170120226,
  ]
  assert_eq(bands[0][0], expected)
}
