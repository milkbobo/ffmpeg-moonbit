///|
test "float transform rejects lengths outside its supported powers of two" {
  for len in [-1, 0, 1, 3, 262144] {
    assert_true(
      @libavutil.AvTxFloat::init(kind=AvTxFFT, inv=false, len~) is Err(_),
    )
  }
  assert_true(
    @libavutil.AvTxFloat::init(kind=AvTxRDFT, inv=true, len=4) is Err(_),
  )
}

///|
test "RDFT round trip uses 1/len scaling and preserves the spectrum" {
  let input : Array[Float] = [1.0, 2.0, -2.0, 4.0, -1.0, 0.0, 2.0, 0.0]
  let spectrum : Array[Float] = Array::make(10, 0.0)
  let output : Array[Float] = Array::make(8, 0.0)
  let forward = @libavutil.AvTxFloat::init(kind=AvTxRDFT, inv=false, len=8).unwrap()
  let inverse = @libavutil.AvTxFloat::init(
    kind=AvTxRDFT,
    inv=true,
    len=8,
    scale=0.125,
  ).unwrap()
  forward.run(spectrum, input)
  assert_eq(spectrum[0], 6.0)
  assert_eq(spectrum[1], 0.0)
  assert_eq(spectrum[8], -6.0)
  assert_eq(spectrum[9], 0.0)
  let saved = spectrum.copy()
  inverse.run(output, spectrum)
  assert_eq(spectrum, saved)
  for i in 0..<8 {
    assert_true((output[i] - input[i]).abs() < 0.000001)
  }
}
