// White-box tests for the port of libavfilter/af_arnndn.c: the model parser
// layout (including FFALIGN(...,4) GRU strides), activations, the 960-point
// complex FFT against a direct DFT, and the FMA3 scalar product.

///|
fn arnndn_wb_range(
  sb : StringBuilder,
  base : Int,
  count : Int,
) -> Unit {
  for i in 0..<count {
    if i > 0 {
      sb.write_string(" ")
    }
    sb.write_string("\{base + i}")
  }
  sb.write_string("\n")
}

///|
fn arnndn_wb_model_text() -> String {
  let sb = StringBuilder()
  sb.write_string("rnnoise-nu model file version 1\n")
  // input_dense: 2 -> 3, tanh
  sb.write_string("2 3 0\n")
  arnndn_wb_range(sb, 0, 6)
  arnndn_wb_range(sb, 10, 3)
  // vad_gru: 3 -> 2, sigmoid
  sb.write_string("3 2 1\n")
  arnndn_wb_range(sb, 100, 3 * 2 * 3)
  arnndn_wb_range(sb, 200, 2 * 2 * 3)
  arnndn_wb_range(sb, 300, 2 * 3)
  // noise_gru: 2 -> 5, relu
  sb.write_string("2 5 2\n")
  arnndn_wb_range(sb, 400, 2 * 5 * 3)
  arnndn_wb_range(sb, 500, 5 * 5 * 3)
  arnndn_wb_range(sb, 600, 5 * 3)
  // denoise_gru: 5 -> 3, activation 7 defaults to tanh
  sb.write_string("5 3 7\n")
  arnndn_wb_range(sb, 700, 5 * 3 * 3)
  arnndn_wb_range(sb, 800, 3 * 3 * 3)
  arnndn_wb_range(sb, 900, 3 * 3)
  // denoise_output: 3 -> 2, sigmoid
  sb.write_string("3 2 1\n")
  arnndn_wb_range(sb, 1000, 6)
  arnndn_wb_range(sb, 1100, 2)
  // vad_output: 2 -> 1, sigmoid
  sb.write_string("2 1 1\n")
  arnndn_wb_range(sb, 1200, 2)
  arnndn_wb_range(sb, 1300, 1)
  sb.to_string()
}

///|
fn arnndn_wb_parse_error(text : String) -> Bool {
  ignore(arnndn_parse_model(text)) catch {
    ArnndnBadModel(_) => return true
  }
  false
}

///|
fn arnndn_wb_abs(value : Float) -> Float {
  if value < Float::from_double(0.0) {
    -value
  } else {
    value
  }
}

///|
test "arnndn model parser reads dense and GRU layers with aligned strides" {
  let model = arnndn_parse_model(arnndn_wb_model_text())
  assert_eq(model.input_dense_size, 3)
  assert_eq(model.vad_gru_size, 2)
  assert_eq(model.noise_gru_size, 5)
  assert_eq(model.input_dense.nb_inputs, 2)
  assert_eq(model.input_dense.nb_neurons, 3)
  assert_eq(model.input_dense.activation, arnndn_activation_tanh)
  for j in 0..<2 {
    for i in 0..<3 {
      assert_eq(
        model.input_dense.input_weights[j * 3 + i].to_double(),
        (0 + j * 3 + i).to_double(),
      )
    }
  }
  for i in 0..<3 {
    assert_eq(model.input_dense.bias[i].to_double(), (10 + i).to_double())
  }
  assert_eq(model.vad_gru.nb_inputs, 3)
  assert_eq(model.vad_gru.nb_neurons, 2)
  assert_eq(model.vad_gru.activation, arnndn_activation_sigmoid)
  let am_vad = arnndn_align4(3)
  let an_vad = arnndn_align4(2)
  assert_eq(am_vad, 4)
  assert_eq(an_vad, 4)
  for k in 0..<3 {
    for gate in 0..<3 {
      for j in 0..<2 {
        let serial = (k * 3 + gate) * 2 + j
        let stored = j * 3 * am_vad + gate * am_vad + k
        assert_eq(
          model.vad_gru.input_weights[stored].to_double(),
          (100 + serial).to_double(),
        )
        if k < 2 {
          let rserial = (k * 3 + gate) * 2 + j
          let rstored = j * 3 * an_vad + gate * an_vad + k
          assert_eq(
            model.vad_gru.recurrent_weights[rstored].to_double(),
            (200 + rserial).to_double(),
          )
        }
      }
      // Padding past the 3 inputs of each aligned row stays zero.
      assert_eq(
        model.vad_gru.input_weights[1 * 3 * am_vad + gate * am_vad + 3]
        .to_double(),
        0.0,
      )
    }
  }
  for i in 0..<6 {
    assert_eq(model.vad_gru.bias[i].to_double(), (300 + i).to_double())
  }
  assert_eq(model.noise_gru.nb_inputs, 2)
  assert_eq(model.noise_gru.nb_neurons, 5)
  assert_eq(model.noise_gru.activation, arnndn_activation_relu)
  let am_noise = arnndn_align4(2)
  let an_noise = arnndn_align4(5)
  assert_eq(am_noise, 4)
  assert_eq(an_noise, 8)
  for k in 0..<2 {
    for gate in 0..<3 {
      for j in 0..<5 {
        let serial = (k * 3 + gate) * 5 + j
        let stored = j * 3 * am_noise + gate * am_noise + k
        assert_eq(
          model.noise_gru.input_weights[stored].to_double(),
          (400 + serial).to_double(),
        )
      }
    }
  }
  for k in 0..<5 {
    for gate in 0..<3 {
      for j in 0..<5 {
        let serial = (k * 3 + gate) * 5 + j
        let stored = j * 3 * an_noise + gate * an_noise + k
        assert_eq(
          model.noise_gru.recurrent_weights[stored].to_double(),
          (500 + serial).to_double(),
        )
      }
    }
  }
  for i in 0..<15 {
    assert_eq(model.noise_gru.bias[i].to_double(), (600 + i).to_double())
  }
  assert_eq(model.denoise_gru.nb_inputs, 5)
  assert_eq(model.denoise_gru.nb_neurons, 3)
  // Any activation value other than 1 or 2 selects tanh.
  assert_eq(model.denoise_gru.activation, arnndn_activation_tanh)
  let am_denoise = arnndn_align4(5)
  let an_denoise = arnndn_align4(3)
  assert_eq(am_denoise, 8)
  assert_eq(an_denoise, 4)
  for k in 0..<5 {
    for gate in 0..<3 {
      for j in 0..<3 {
        let serial = (k * 3 + gate) * 3 + j
        let stored = j * 3 * am_denoise + gate * am_denoise + k
        assert_eq(
          model.denoise_gru.input_weights[stored].to_double(),
          (700 + serial).to_double(),
        )
      }
    }
  }
  for i in 0..<9 {
    assert_eq(model.denoise_gru.bias[i].to_double(), (900 + i).to_double())
  }
  assert_eq(model.denoise_output.nb_inputs, 3)
  assert_eq(model.denoise_output.nb_neurons, 2)
  assert_eq(model.denoise_output.activation, arnndn_activation_sigmoid)
  for i in 0..<6 {
    assert_eq(
      model.denoise_output.input_weights[i].to_double(),
      (1000 + i).to_double(),
    )
  }
  for i in 0..<2 {
    assert_eq(
      model.denoise_output.bias[i].to_double(),
      (1100 + i).to_double(),
    )
  }
  assert_eq(model.vad_output.nb_neurons, 1)
  assert_eq(model.vad_output.activation, arnndn_activation_sigmoid)
}

///|
test "arnndn model parser rejects malformed files" {
  assert_true(arnndn_wb_parse_error("rnnoise-nu model file version 1\n"))
  assert_true(
    arnndn_wb_parse_error("rnnoise-nu model file version 2\n"),
  )
  assert_true(arnndn_wb_parse_error("not a model file\n"))
  let sb = StringBuilder()
  sb.write_string("rnnoise-nu model file version 1\n129 1 0\n")
  assert_true(arnndn_wb_parse_error(sb.to_string()))
  let sb = StringBuilder()
  sb.write_string("rnnoise-nu model file version 1\n-1 1 0\n")
  assert_true(arnndn_wb_parse_error(sb.to_string()))
  // A valid shape whose vad_output has two neurons.
  let sb = StringBuilder()
  sb.write_string("rnnoise-nu model file version 1\n")
  sb.write_string("1 1 0\n")
  arnndn_wb_range(sb, 0, 1)
  arnndn_wb_range(sb, 0, 1)
  sb.write_string("1 1 0\n")
  arnndn_wb_range(sb, 0, 3)
  arnndn_wb_range(sb, 0, 3)
  arnndn_wb_range(sb, 0, 3)
  sb.write_string("1 1 0\n")
  arnndn_wb_range(sb, 0, 3)
  arnndn_wb_range(sb, 0, 3)
  arnndn_wb_range(sb, 0, 3)
  sb.write_string("1 1 0\n")
  arnndn_wb_range(sb, 0, 3)
  arnndn_wb_range(sb, 0, 3)
  arnndn_wb_range(sb, 0, 3)
  sb.write_string("1 1 0\n")
  arnndn_wb_range(sb, 0, 1)
  arnndn_wb_range(sb, 0, 1)
  sb.write_string("1 2 1\n")
  arnndn_wb_range(sb, 0, 2)
  arnndn_wb_range(sb, 0, 2)
  assert_true(arnndn_wb_parse_error(sb.to_string()))
}

///|
test "arnndn activations match the reference approximation" {
  assert_eq(
    arnndn_tansig_approx(Float::from_double(0.0)),
    Float::from_double(0.0),
  )
  assert_eq(
    arnndn_tansig_approx(Float::from_double(8.0)),
    Float::from_double(1.0),
  )
  assert_eq(
    arnndn_tansig_approx(Float::from_double(-8.0)),
    Float::from_double(-1.0),
  )
  assert_eq(
    arnndn_sigmoid_approx(Float::from_double(0.0)),
    Float::from_double(0.5),
  )
  // Near the table boundary the approximation stays finite and below 1.
  let near = arnndn_tansig_approx(Float::from_double(7.99))
  assert_true(near > Float::from_double(0.999) && near <= Float::from_double(1.0))
}

///|
test "arnndn scalarproduct_float matches a naive sum" {
  for len in [4, 8, 12, 16, 20, 24, 28, 32, 36, 40, 48, 64] {
    let x : Array[Float] = Array::make(len + 6, 0.0)
    let y : Array[Float] = Array::make(len + 5, 0.0)
    for i in 0..<len {
      x[2 + i] = Float::from_double(
        ((((i * 17 + 3) % 11) - 5).to_double()) / 8.0,
      )
      y[1 + i] = Float::from_double(
        ((((i * 7 + 1) % 13) - 6).to_double()) / 4.0,
      )
    }
    let mut expected : Float = 0.0
    for i in 0..<len {
      expected = expected + x[2 + i] * y[1 + i]
    }
    let actual = arnndn_scalarproduct_float(x, 2, y, 1, len)
    let diff = arnndn_wb_abs(actual - expected)
    if diff > Float::from_double(1.0e-4) {
      fail(
        "len \{len}: got \{actual.to_double()}, expected \{expected.to_double()}",
      )
    }
  }
}

///|
test "arnndn FFT matches a direct DFT and round-trips" {
  let tables = arnndn_tables_new()
  // Impulse at n = 1: bin k = exp(-2*pi*i*k/960).
  let input : Array[Float] = Array::make(arnndn_window_size, 0.0)
  input[1] = 1.0
  let bins : Array[Float] = Array::make(2 * arnndn_freq_size, 0.0)
  arnndn_forward_transform(tables, bins, input)
  for k in 0..<arnndn_freq_size {
    let angle = -2.0 * arnndn_pi * k.to_double() /
      arnndn_window_size.to_double()
    let want_re = @math.cos(angle)
    let want_im = @math.sin(angle)
    let got_re = bins[2 * k].to_double()
    let got_im = bins[2 * k + 1].to_double()
    if (got_re - want_re).abs() > 2.0e-4 ||
      (got_im - want_im).abs() > 2.0e-4 {
      fail(
        "bin \{k}: got (\{got_re}, \{got_im}), expected (\{want_re}, \{want_im})",
      )
    }
  }
  // Forward then inverse reconstructs an arbitrary real signal.
  let signal : Array[Float] = Array::makei(arnndn_window_size, i => {
    let a = ((i * 23 + 7) % 31) - 15
    let b = ((i * 7 + 3) % 11) - 5
    Float::from_double(a.to_double() / 16.0 + b.to_double() / 32.0)
  })
  arnndn_forward_transform(tables, bins, signal)
  let recon : Array[Float] = Array::make(arnndn_window_size, 0.0)
  arnndn_inverse_transform(tables, recon, bins)
  for i in 0..<arnndn_window_size {
    let diff = (recon[i] - signal[i]).to_double().abs()
    if diff > 5.0e-4 {
      fail(
        "round-trip sample \{i}: got \{recon[i].to_double()}, expected \{signal[i].to_double()}",
      )
    }
  }
}
