///|
test "ra144 encoder produces decodable 20-byte frames" {
  let samples : Array[Int32] = []
  for i in 0..<1600 {
    let t = i.to_double() / 8000.0
    samples.push((@math.sin(2.0 * 3.141592653589793 * 440.0 * t) * 8000.0).to_int())
  }
  let raw = ra144_encode(samples)
  assert_eq(raw.length(), 200)
  let decoder = @audio_decode.Ra144Decoder::new()
  let decoded = match decoder.decode_packet(raw) {
    Ok(value) => value
    Err(message) => fail(message)
  }
  assert_eq(decoded.length(), 1600)
  let mut energy = 0.0
  for s in decoded {
    energy = energy + s.to_double() * s.to_double()
  }
  assert_true(energy > 100000.0)
  let mut best_snr = -100.0
  for off in 0..<240 {
    let mut se = 0.0
    let mut ee = 0.0
    let n = 1600 - off
    for i in 0..<n {
      let x = samples[i].to_double()
      let y = decoded[i + off].to_double()
      se = se + x * x
      let d = x - y
      ee = ee + d * d
    }
    let v = 10.0 * @math.log10(se / (ee + 1.0))
    if v > best_snr {
      best_snr = v
    }
  }
  assert_true(best_snr > 12.0, msg="\{best_snr}")
}
