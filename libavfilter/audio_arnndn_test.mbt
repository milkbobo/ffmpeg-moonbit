// Unit tests for the port of libavfilter/af_arnndn.c.
// No rnnoise-nu model file is shipped with the repository and no reference
// vectors were generated this round, so these tests use a small synthetic
// model in the upstream text format and check the public pipeline:
// validation, the mix=0 frame delay, per-channel independence and tail
// handling. The white-box tests cover the model parser, FFT, activations
// and the FMA3 scalar product.

///|
fn arnndn_test_values(
  sb : StringBuilder,
  count : Int,
  nonzero : Bool,
) -> Unit {
  for i in 0..<count {
    if i > 0 {
      sb.write_string(" ")
    }
    let value = if nonzero {
      ((i * 13 + 5) % 9) - 4
    } else {
      0
    }
    sb.write_string("\{value}")
  }
  sb.write_string("\n")
}

///|
fn arnndn_test_model_text(nonzero : Bool) -> String {
  let sb = StringBuilder()
  sb.write_string("rnnoise-nu model file version 1\n")
  // input_dense: 42 -> 4, tanh
  sb.write_string("42 4 0\n")
  arnndn_test_values(sb, 42 * 4, nonzero)
  arnndn_test_values(sb, 4, nonzero)
  // vad_gru: 4 -> 2, sigmoid
  sb.write_string("4 2 1\n")
  arnndn_test_values(sb, 4 * 2 * 3, nonzero)
  arnndn_test_values(sb, 2 * 2 * 3, nonzero)
  arnndn_test_values(sb, 2 * 3, nonzero)
  // noise_gru: 4 + 2 + 42 = 48 -> 3, tanh
  sb.write_string("48 3 0\n")
  arnndn_test_values(sb, 48 * 3 * 3, nonzero)
  arnndn_test_values(sb, 3 * 3 * 3, nonzero)
  arnndn_test_values(sb, 3 * 3, nonzero)
  // denoise_gru: 2 + 3 + 42 = 47 -> 4, relu
  sb.write_string("47 4 2\n")
  arnndn_test_values(sb, 47 * 4 * 3, nonzero)
  arnndn_test_values(sb, 4 * 4 * 3, nonzero)
  arnndn_test_values(sb, 4 * 3, nonzero)
  // denoise_output: 4 -> 22, sigmoid
  sb.write_string("4 22 1\n")
  arnndn_test_values(sb, 4 * 22, nonzero)
  arnndn_test_values(sb, 22, nonzero)
  // vad_output: 2 -> 1, sigmoid
  sb.write_string("2 1 1\n")
  arnndn_test_values(sb, 2, nonzero)
  arnndn_test_values(sb, 1, nonzero)
  sb.to_string()
}

///|
fn arnndn_test_assert_finite(
  planes : Array[Array[Double]],
) -> Unit raise {
  for plane in planes {
    for value in plane {
      if !(value == value) || value > 1.0e30 || value < -1.0e30 {
        fail("arnndn produced a non-finite sample: \{value}")
      }
    }
  }
}

///|
test "audio_arnndn rejects invalid inputs and models" {
  let mono : Array[Array[Double]] = [Array::make(16, 0.0)]
  let model = arnndn_test_model_text(false)
  assert_true(
    @libavfilter.audio_arnndn(
      [[0.0], [0.0, 0.0]],
      model=model,
      sample_rate=48000,
    )
    is Err(_),
  )
  assert_true(
    @libavfilter.audio_arnndn([], model=model, sample_rate=48000) is Err(_),
  )
  assert_true(
    @libavfilter.audio_arnndn(mono, model=model, sample_rate=44100) is Err(_),
  )
  assert_true(
    @libavfilter.audio_arnndn(
      mono,
      model=model,
      mix=Float::from_double(1.5),
      sample_rate=48000,
    )
    is Err(_),
  )
  assert_true(
    @libavfilter.audio_arnndn(
      mono,
      model=model,
      mix=Float::from_double(-1.5),
      sample_rate=48000,
    )
    is Err(_),
  )
  assert_true(
    @libavfilter.audio_arnndn(mono, model="bad", sample_rate=48000) is Err(_),
  )
  assert_true(
    @libavfilter.audio_arnndn(
      mono,
      model="rnnoise-nu model file version 2\n",
      sample_rate=48000,
    )
    is Err(_),
  )
  assert_true(
    @libavfilter.audio_arnndn(
      mono,
      model=model[:200].to_owned(),
      sample_rate=48000,
    )
    is Err(_),
  )
}

///|
test "audio_arnndn mix zero delays by exactly one frame" {
  let model = arnndn_test_model_text(false)
  let input : Array[Double] = Array::makei(1000, i => {
    let value = ((i * 7 + 3) % 17) - 8
    value.to_double() / 16.0
  })
  match
    @libavfilter.audio_arnndn(
      [input],
      model=model,
      mix=Float::from_double(0.0),
      sample_rate=48000,
    ) {
    Ok(output) => {
      assert_eq(output.length(), 1)
      assert_eq(output[0].length(), input.length())
      for i in 0..<input.length() {
        let expected = if i < 480 {
          0.0
        } else {
          input[i - 480]
        }
        if output[0][i] != expected {
          fail(
            "sample \{i}: got \{output[0][i]}, expected \{expected}",
          )
        }
      }
    }
    Err(error) => fail(error)
  }
}

///|
test "audio_arnndn keeps tail length and processes channels independently" {
  let model = arnndn_test_model_text(true)
  let ch0 : Array[Double] = Array::makei(700, i => {
    (((i * 11 + 1) % 29) - 14).to_double() / 32.0
  })
  let ch1 : Array[Double] = Array::makei(700, i => {
    (((i * 17 + 5) % 23) - 11).to_double() / 24.0
  })
  let stereo = match
    @libavfilter.audio_arnndn(
      [ch0, ch1],
      model=model,
      mix=Float::from_double(0.75),
      sample_rate=48000,
    ) {
    Ok(output) => output
    Err(error) => fail(error)
  }
  arnndn_test_assert_finite(stereo)
  assert_eq(stereo.length(), 2)
  assert_eq(stereo[0].length(), 700)
  assert_eq(stereo[1].length(), 700)
  let mono0 = match
    @libavfilter.audio_arnndn(
      [ch0],
      model=model,
      mix=Float::from_double(0.75),
      sample_rate=48000,
    ) {
    Ok(output) => output[0]
    Err(error) => fail(error)
  }
  let mono1 = match
    @libavfilter.audio_arnndn(
      [ch1],
      model=model,
      mix=Float::from_double(0.75),
      sample_rate=48000,
    ) {
    Ok(output) => output[0]
    Err(error) => fail(error)
  }
  assert_eq(stereo[0], mono0)
  assert_eq(stereo[1], mono1)
  // A single-sample input still produces one sample (zero-padded frame).
  let tiny = match
    @libavfilter.audio_arnndn(
      [[0.25]],
      model=model,
      mix=Float::from_double(0.0),
      sample_rate=48000,
    ) {
    Ok(output) => output
    Err(error) => fail(error)
  }
  assert_eq(tiny, [[0.0]])
}
