// Reference vectors generated against FFmpeg n9.0.3 (`afwtdn`) by
// `scratch/vd/gen_afwtdn_vec.py`.

///|
fn afwtdn_test_input() -> Array[Array[Double]] {
  let n = 1200
  let rate = 16000.0
  let ch0 = Array::make(n, 0.0)
  let ch1 = Array::make(n, 0.0)
  let mut state = 0x12345678
  let two_pi = 2.0 * @math.PI
  for i in 0..<n {
    state = (state * 1103515245 + 12345) & 0x7FFFFFFF
    let n0 = ((state >> 16) - 16384).to_double() / 16384.0 * 0.08
    state = (state * 1103515245 + 12345) & 0x7FFFFFFF
    let n1 = ((state >> 16) - 16384).to_double() / 16384.0 * 0.08
    let t = i.to_double() / rate
    let mut s0 = 0.45 * @libavutil.av_sin(two_pi * 440.0 * t) +
      0.15 * @libavutil.av_cos(two_pi * 1320.0 * t) + n0
    let mut s1 = 0.35 * @libavutil.av_sin(two_pi * 660.0 * t + 0.4) + n1
    if i >= 300 && i < 600 {
      s0 *= 0.15
      s1 *= 0.15
    }
    // Quantize to s16 exactly as the WAV input fed to the reference.
    let q = (v : Double) => {
      let scaled = (v * 32768.0).clamp(min=-32768.0, max=32767.0)
      let magic = 6755399441055744.0
      ((scaled + magic) - magic) / 32768.0
    }
    ch0[i] = q(s0)
    ch1[i] = q(s1)
  }
  [ch0, ch1]
}

///|
fn afwtdn_quantize_s16(v : Double) -> Int {
  let scaled = (v * 32768.0).clamp(min=-32768.0, max=32767.0)
  let magic = 6755399441055744.0
  ((scaled + magic) - magic).to_int()
}

///|
test "afwtdn vector sym2_lvl1 matches FFmpeg n9.0.3" {
  let out = @libavfilter.audio_afwtdn(
    afwtdn_test_input(),
    sample_rate=16000,
    sigma=0.05, levels=1, wavelet=Sym2, nb_samples=512,
  ).unwrap()
  assert_eq(out.length(), 2)
  assert_eq(out[0].length(), 1533)
  assert_eq(out[1].length(), 1533)
  let expected : Array[(Int, Int, Int)] = [
    (0, 717, 4448), (1, 4646, 7372), (2, 7246, 10903), (7, 11313, 8059), (15, 7253, -8776), (63, -14055, -9383), (127, -3585, 10674), (255, 3587, -6460), (300, 3710, 2029), (350, -120, 18), (450, 1529, -149), (511, 115, 227), (512, 123, 255), (600, -3859, -8586), (750, -8392, 963), (900, -16572, 8651), (1023, 6980, 11646), (1024, 6776, 11784), (1100, 15429, 5922), (1150, -6657, -407), (1190, -12394, 9185), (1198, 855, 2674), (1199, 34, 775), (1532, 0, 0),
  ]
  for row in expected {
    assert_eq(afwtdn_quantize_s16(out[0][row.0]), row.1)
    assert_eq(afwtdn_quantize_s16(out[1][row.0]), row.2)
  }
}

///|
test "afwtdn vector sym4_sigma matches FFmpeg n9.0.3" {
  let out = @libavfilter.audio_afwtdn(
    afwtdn_test_input(),
    sample_rate=16000,
    sigma=0.08, levels=4, wavelet=Sym4, nb_samples=512, percent=85.0, softness=1.0,
  ).unwrap()
  assert_eq(out.length(), 2)
  assert_eq(out[0].length(), 1431)
  assert_eq(out[1].length(), 1431)
  let expected : Array[(Int, Int, Int)] = [
    (0, 3110, 5150), (1, 4309, 7060), (2, 5060, 9153), (7, 11521, 8438), (15, 8298, -8538), (63, -13804, -10084), (127, -1416, 9973), (255, 3429, -6289), (300, 5326, 2641), (350, -1097, 368), (450, 1351, -989), (511, 761, 764), (512, 1028, 1010), (600, -5194, -6508), (750, -8868, -253), (900, -16700, 9264), (1023, 9498, 11605), (1024, 8901, 10666), (1100, 15085, 4896), (1150, -7185, 143), (1190, -12712, 8857), (1198, -2802, 2980), (1199, -1495, 1557), (1430, 0, 0),
  ]
  for row in expected {
    assert_eq(afwtdn_quantize_s16(out[0][row.0]), row.1)
    assert_eq(afwtdn_quantize_s16(out[1][row.0]), row.2)
  }
}

///|
test "afwtdn vector rbior68_profile matches FFmpeg n9.0.3" {
  let out = @libavfilter.audio_afwtdn(
    afwtdn_test_input(),
    sample_rate=16000,
    wavelet=Rbior68, levels=4, nb_samples=512, profile=true,
  ).unwrap()
  assert_eq(out.length(), 2)
  assert_eq(out[0].length(), 1281)
  assert_eq(out[1].length(), 1281)
  let expected : Array[(Int, Int, Int)] = [
    (0, 414, 960), (1, 911, 818), (2, 964, 1708), (7, 1785, 1466), (15, 1233, -1415), (63, -2282, -1482), (127, -451, 1350), (255, 595, -725), (300, 295, 120), (350, -120, 18), (450, 325, -149), (511, 115, 227), (512, 123, 255), (600, -700, -1475), (750, -1334, -119), (900, -2591, 1217), (1023, 1333, 1667), (1024, 849, 1884), (1100, 2484, 987), (1150, -1038, 365), (1190, -1871, 1090), (1198, -150, 436), (1199, 378, -108), (1280, 0, 0),
  ]
  for row in expected {
    assert_eq(afwtdn_quantize_s16(out[0][row.0]), row.1)
    assert_eq(afwtdn_quantize_s16(out[1][row.0]), row.2)
  }
}

///|
test "afwtdn vector deb10_adaptive matches FFmpeg n9.0.3" {
  let out = @libavfilter.audio_afwtdn(
    afwtdn_test_input(),
    sample_rate=16000,
    wavelet=Deb10, levels=4, nb_samples=512, adaptive=true,
  ).unwrap()
  assert_eq(out.length(), 2)
  assert_eq(out[0].length(), 1251)
  assert_eq(out[1].length(), 1251)
  let expected : Array[(Int, Int, Int)] = [
    (0, 2762, 6403), (1, 6072, 5451), (2, 6429, 11388), (7, 11898, 9775), (15, 8218, -9432), (63, -15215, -9883), (127, -3009, 9003), (255, 3967, -4831), (300, 1969, 802), (350, -801, 120), (450, 2170, -993), (511, 765, 1513), (512, 820, 1699), (600, -4664, -9836), (750, -8896, -792), (900, -17273, 8116), (1023, 8887, 11112), (1024, 5657, 12560), (1100, 16558, 6581), (1150, -6922, 2432), (1190, -12476, 7269), (1198, -1001, 2909), (1199, 2518, -723), (1250, 0, 0),
  ]
  for row in expected {
    assert_eq(afwtdn_quantize_s16(out[0][row.0]), row.1)
    assert_eq(afwtdn_quantize_s16(out[1][row.0]), row.2)
  }
}

///|
test "afwtdn vector coif5_soft matches FFmpeg n9.0.3" {
  let out = @libavfilter.audio_afwtdn(
    afwtdn_test_input(),
    sample_rate=16000,
    sigma=0.1, wavelet=Coif5, levels=3, nb_samples=512, percent=50.0, softness=2.5,
  ).unwrap()
  assert_eq(out.length(), 2)
  assert_eq(out[0].length(), 1333)
  assert_eq(out[1].length(), 1333)
  let expected : Array[(Int, Int, Int)] = [
    (0, 3017, 6153), (1, 5195, 6087), (2, 5726, 9419), (7, 11705, 8874), (15, 7879, -9870), (63, -14828, -10054), (127, -2589, 10125), (255, 3946, -5719), (300, 4050, 3277), (350, -1056, 61), (450, 1885, -492), (511, 267, 883), (512, 284, 987), (600, -5150, -8303), (750, -8871, -268), (900, -16672, 8654), (1023, 8203, 11018), (1024, 6969, 11808), (1100, 15663, 5460), (1150, -7605, 729), (1190, -11760, 7198), (1198, -2686, 3622), (1199, 236, 812), (1332, 0, 0),
  ]
  for row in expected {
    assert_eq(afwtdn_quantize_s16(out[0][row.0]), row.1)
    assert_eq(afwtdn_quantize_s16(out[1][row.0]), row.2)
  }
}

///|
test "afwtdn vector bl3_overlap_gt_frame matches FFmpeg n9.0.3" {
  let out = @libavfilter.audio_afwtdn(
    afwtdn_test_input(),
    sample_rate=16000,
    sigma=0.05, wavelet=Bl3, levels=10, nb_samples=512,
  ).unwrap()
  assert_eq(out.length(), 2)
  assert_eq(out[0].length(), 1200)
  assert_eq(out[1].length(), 1200)
  let expected : Array[(Int, Int, Int)] = [
    (0, 3058, 6259), (1, 4826, 7131), (2, 5838, 8800), (7, 10792, 7718), (15, 8031, -9523), (63, -13840, -9782), (127, -2817, 10486), (255, 4478, -5796), (300, 5036, 4586), (350, -1437, 203), (450, 1815, -1491), (511, 809, 1251), (512, 1036, 1400), (600, -4940, -6697), (750, -8015, -321), (900, -15520, 9346), (1023, 7382, 11017), (1024, 8011, 10945), (1100, 14814, 5061), (1150, -7061, 293), (1190, -11559, 7279), (1198, -1842, 4115), (1199, 539, 2034),
  ]
  for row in expected {
    assert_eq(afwtdn_quantize_s16(out[0][row.0]), row.1)
    assert_eq(afwtdn_quantize_s16(out[1][row.0]), row.2)
  }
}
