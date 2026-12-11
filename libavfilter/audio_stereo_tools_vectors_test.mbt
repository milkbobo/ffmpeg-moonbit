// Vectors from FFmpeg 9.0.3 (docker ffmpeg-903-ref:n9.0.3) running the
// lowshelf, highshelf, stereotools, crossfeed and deesser filters over
// scratch/stereo_tools_fx/vec_st.wav. Regenerate with
// `python scratch/stereo_tools_fx/gen_vec.py script`, docker `gen_vec.sh`,
// then `python scratch/stereo_tools_fx/gen_vec.py`.

///|
/// The stereo ramp every vector reads.
fn stereo_tools_vector_input() -> Array[Array[Double]] {
  let left = [
    -12000, -11625, -11250, -10875, -10500, -10125, -9750, -9375, -9000, -8625, -8250, -7875, -7500, -7125, -6750, -6375,
    -6000, -5625, -5250, -4875, -4500, -4125, -3750, -3375, -3000, -2625, -2250, -1875, -1500, -1125, -750, -375,
    0, 375, 750, 1125, 1500, 1875, 2250, 2625, 3000, 3375, 3750, 4125, 4500, 4875, 5250, 5625,
    6000, 6375, 6750, 7125, 7500, 7875, 8250, 8625, 9000, 9375, 9750, 10125, 10500, 10875, 11250, 11625,
  ]
  let right = [
    -10500, -10125, -9750, -9375, -9000, -8625, -8250, -7875, -7500, -7125, -6750, -6375, -6000, -5625, -5250, -4875,
    -4500, -4125, -3750, -3375, -3000, -2625, -2250, -1875, -1500, -1125, -750, -375, 0, 375, 750, 1125,
    1500, 1875, 2250, 2625, 3000, 3375, 3750, 4125, 4500, 4875, 5250, 5625, 6000, 6375, 6750, 7125,
    7500, 7875, 8250, 8625, 9000, 9375, 9750, 10125, 10500, 10875, 11250, 11625, 12000, 12375, 12750, 13125,
  ]
  [
    Array::makei(64, i => left[i].to_double() / 32768.0),
    Array::makei(64, i => right[i].to_double() / 32768.0),
  ]
}
///|
/// `lowshelf=g=6:f=300:w=0.5:precision=f64`
fn stereo_tools_vector_lowshelf() -> Array[Array[Double]] {
  let left = [
    -12913, -14202, -15186, -15910, -16411, -16721, -16869, -16878, -16770, -16562, -16269, -15904, -15479, -15002, -14482, -13926,
    -13339, -12726, -12091, -11438, -10769, -10087, -9395, -8693, -7984, -7268, -6547, -5822, -5093, -4360, -3625, -2888,
    -2149, -1408, -666, 77, 820, 1565, 2310, 3056, 3802, 4548, 5295, 6042, 6789, 7537, 8284, 9032,
    9780, 10527, 11275, 12023, 12771, 13519, 14267, 15015, 15764, 16512, 17260, 18008, 18756, 19504, 20253, 21001,
  ]
  let right = [
    -11299, -12376, -13180, -13751, -14122, -14322, -14376, -14306, -14131, -13866, -13526, -13121, -12662, -12157, -11613, -11037,
    -10433, -9806, -9159, -8496, -7819, -7130, -6432, -5725, -5012, -4293, -3569, -2841, -2110, -1376, -639, 99,
    839, 1581, 2323, 3067, 3811, 4556, 5301, 6047, 6794, 7540, 8287, 9034, 9782, 10529, 11277, 12024,
    12772, 13520, 14268, 15016, 15764, 16512, 17260, 18008, 18756, 19505, 20253, 21001, 21749, 22497, 23245, 23994,
  ]
  [
    Array::makei(64, i => left[i].to_double() / 32768.0),
    Array::makei(64, i => right[i].to_double() / 32768.0),
  ]
}

///|
/// `highshelf=g=-8:f=900:p=1:precision=f64`
fn stereo_tools_vector_highshelf_p1() -> Array[Array[Double]] {
  let left = [
    -6141, -8162, -9278, -9831, -10033, -10018, -9866, -9630, -9342, -9021, -8680, -8325, -7963, -7596, -7227, -6855,
    -6482, -6108, -5734, -5359, -4984, -4610, -4235, -3860, -3485, -3110, -2735, -2360, -1985, -1610, -1235, -860,
    -485, -110, 265, 640, 1015, 1390, 1765, 2140, 2515, 2890, 3265, 3640, 4015, 4390, 4765, 5140,
    5515, 5890, 6265, 6640, 7015, 7390, 7765, 8140, 8515, 8890, 9265, 9640, 10015, 10390, 10765, 11140,
  ]
  let right = [
    -5373, -7118, -8061, -8507, -8643, -8586, -8409, -8157, -7859, -7531, -7186, -6829, -6466, -6098, -5727, -5355,
    -4982, -4608, -4234, -3859, -3484, -3110, -2735, -2360, -1985, -1610, -1235, -860, -485, -110, 265, 640,
    1015, 1390, 1765, 2140, 2515, 2890, 3265, 3640, 4015, 4390, 4765, 5140, 5515, 5890, 6265, 6640,
    7015, 7390, 7765, 8140, 8515, 8890, 9265, 9640, 10015, 10390, 10765, 11140, 11515, 11890, 12265, 12640,
  ]
  [
    Array::makei(64, i => left[i].to_double() / 32768.0),
    Array::makei(64, i => right[i].to_double() / 32768.0),
  ]
}

///|
/// `stereotools=level_in=0.8:balance_in=-0.4:softclip=1:slev=0.6:sbal=0.2:mlev=1.5:mpan=-0.3:base=0.5:delay=5:sclevel=2:phase=30`
fn stereo_tools_vector_stereotools_delay() -> Array[Array[Double]] {
  let left = [
    -31034, -30175, -29305, -28423, -27531, -26627, -25712, -24786, -23850, -22903, -21946, -20979, -20002, -19015, -18019, -17014,
    -16000, -14978, -13948, -12911, 929, 1581, 2236, 2892, 3551, 4210, 4870, 5531, 6191, 6851, 7509, 8165,
    8819, 9470, 10117, 10761, 11400, 12034, 12663, 13286, 13903, 14513, 15116, 15712, 16300, 16880, 17451, 18014,
    18568, 19114, 19649, 20176, 20692, 21200, 21697, 22185, 22662, 23130, 23588, 24037, 24475, 24904, 25323, 25732,
  ]
  let right = [
    -6351, -6175, -5997, -5816, -5634, -5449, -5262, -5072, -4881, -4687, -4491, -4293, -4093, -3891, -3687, -3482,
    -3274, -3065, -2854, -2642, -13775, -13206, -12633, -12056, -11474, -10889, -10300, -9708, -9112, -8513, -7911, -7306,
    -6699, -6090, -5478, -4865, -4250, -3634, -3016, -2398, -1778, -1159, -539, 81, 700, 1319, 1938, 2555,
    3171, 3786, 4399, 5010, 5619, 6226, 6830, 7431, 8030, 8625, 9218, 9806, 10391, 10973, 11550, 12124,
  ]
  [
    Array::makei(64, i => left[i].to_double() / 32768.0),
    Array::makei(64, i => right[i].to_double() / 32768.0),
  ]
}

///|
/// `stereotools=mode=lr>rl:mutel=1`
fn stereo_tools_vector_stereotools_modes() -> Array[Array[Double]] {
  let left = [
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
  ]
  let right = [
    -12000, -11625, -11250, -10875, -10500, -10125, -9750, -9375, -9000, -8625, -8250, -7875, -7500, -7125, -6750, -6375,
    -6000, -5625, -5250, -4875, -4500, -4125, -3750, -3375, -3000, -2625, -2250, -1875, -1500, -1125, -750, -375,
    0, 375, 750, 1125, 1500, 1875, 2250, 2625, 3000, 3375, 3750, 4125, 4500, 4875, 5250, 5625,
    6000, 6375, 6750, 7125, 7500, 7875, 8250, 8625, 9000, 9375, 9750, 10125, 10500, 10875, 11250, 11625,
  ]
  [
    Array::makei(64, i => left[i].to_double() / 32768.0),
    Array::makei(64, i => right[i].to_double() / 32768.0),
  ]
}

///|
/// `stereotools=mode=ms>rl:bmode_in=power:balance_in=0.6:bmode_out=amplitude:balance_out=-0.5:slev=1.4:mlev=0.7`
fn stereo_tools_vector_stereotools_ms() -> Array[Array[Double]] {
  let left = [
    32767, 32767, 32767, 32767, 32288, 30909, 29531, 28153, 26775, 25397, 24019, 22641, 21262, 19884, 18506, 17128,
    15750, 14372, 12994, 11616, 10238, 8859, 7481, 6103, 4725, 3347, 1969, 591, -788, -2166, -3544, -4922,
    -6300, -7678, -9056, -10434, -11812, -13191, -14569, -15947, -17325, -18703, -20081, -21459, -22838, -24216, -25594, -26972,
    -28350, -29728, -31106, -32484, -32768, -32768, -32768, -32768, -32768, -32768, -32768, -32768, -32768, -32768, -32768, -32768,
  ]
  let right = [
    -16800, -16209, -15619, -15028, -14438, -13847, -13256, -12666, -12075, -11484, -10894, -10303, -9712, -9122, -8531, -7941,
    -7350, -6759, -6169, -5578, -4988, -4397, -3806, -3216, -2625, -2034, -1444, -853, -262, 328, 919, 1509,
    2100, 2691, 3281, 3872, 4462, 5053, 5644, 6234, 6825, 7416, 8006, 8597, 9188, 9778, 10369, 10959,
    11550, 12141, 12731, 13322, 13912, 14503, 15094, 15684, 16275, 16866, 17456, 18047, 18638, 19228, 19819, 20409,
  ]
  [
    Array::makei(64, i => left[i].to_double() / 32768.0),
    Array::makei(64, i => right[i].to_double() / 32768.0),
  ]
}

///|
/// `crossfeed`
fn stereo_tools_vector_crossfeed() -> Array[Array[Double]] {
  let left = [
    -10671, -10175, -9800, -9454, -9114, -8776, -8438, -8101, -7763, -7426, -7088, -6751, -6413, -6076, -5738, -5401,
    -5063, -4726, -4388, -4051, -3713, -3376, -3038, -2701, -2363, -2026, -1688, -1351, -1013, -676, -338, -1,
    337, 674, 1012, 1349, 1687, 2024, 2362, 2699, 3037, 3374, 3712, 4049, 4387, 4724, 5062, 5399,
    5737, 6074, 6412, 6749, 7087, 7424, 7762, 8099, 8437, 8774, 9112, 9449, 9787, 10124, 10462, 10799,
  ]
  let right = [
    -9579, -9400, -9100, -8771, -8436, -8099, -7762, -7424, -7087, -6749, -6412, -6074, -5737, -5399, -5062, -4724,
    -4387, -4049, -3712, -3374, -3037, -2699, -2362, -2024, -1687, -1349, -1012, -674, -337, 1, 338, 676,
    1013, 1351, 1688, 2026, 2363, 2701, 3038, 3376, 3713, 4051, 4388, 4726, 5063, 5401, 5738, 6076,
    6413, 6751, 7088, 7426, 7763, 8101, 8438, 8776, 9113, 9451, 9788, 10126, 10463, 10801, 11138, 11476,
  ]
  [
    Array::makei(64, i => left[i].to_double() / 32768.0),
    Array::makei(64, i => right[i].to_double() / 32768.0),
  ]
}

///|
/// `crossfeed=strength=0.9:range=0.05:slope=0.9:level_in=1:level_out=0.5`
fn stereo_tools_vector_crossfeed_edge() -> Array[Array[Double]] {
  let left = [
    -5705, -5388, -5305, -5065, -4894, -4706, -4515, -4330, -4141, -3954, -3767, -3579, -3392, -3204, -3017, -2829,
    -2642, -2454, -2267, -2079, -1892, -1704, -1517, -1329, -1142, -954, -767, -579, -392, -204, -17, 171,
    358, 546, 733, 921, 1108, 1296, 1483, 1671, 1858, 2046, 2233, 2421, 2608, 2796, 2983, 3171,
    3358, 3546, 3733, 3921, 4108, 4296, 4483, 4671, 4858, 5046, 5233, 5421, 5608, 5796, 5983, 6171,
  ]
  let right = [
    -5545, -5487, -5195, -5060, -4856, -4669, -4485, -4295, -4109, -3921, -3733, -3546, -3358, -3171, -2983, -2796,
    -2608, -2421, -2233, -2046, -1858, -1671, -1483, -1296, -1108, -921, -733, -546, -358, -171, 17, 204,
    392, 579, 767, 954, 1142, 1329, 1517, 1704, 1892, 2079, 2267, 2454, 2642, 2829, 3017, 3204,
    3392, 3579, 3767, 3954, 4142, 4329, 4517, 4704, 4892, 5079, 5267, 5454, 5642, 5829, 6017, 6204,
  ]
  [
    Array::makei(64, i => left[i].to_double() / 32768.0),
    Array::makei(64, i => right[i].to_double() / 32768.0),
  ]
}

///|
/// `deesser=i=0.8:m=0.9:f=0.3`
fn stereo_tools_vector_deesser() -> Array[Array[Double]] {
  let left = [
    -6958, -9312, -6604, -8753, -6243, -8190, -5876, -7624, -5501, -7053, -5119, -6478, -4731, -5899, -4334, -5315,
    -3930, -4728, -3519, -4136, -3099, -3539, -2672, -2939, -2237, -2334, -1793, -1724, -1342, -1110, -882, -492,
    -414, 130, 62, 757, 545, 1387, 1035, 2021, 1532, 2658, 2035, 3299, 2545, 3943, 3060, 4589,
    3581, 5239, 4107, 5891, 4638, 6546, 5174, 7203, 5714, 7863, 6258, 8525, 6807, 9189, 7359, 9855,
  ]
  let right = [
    -6092, -8495, -5730, -7897, -5362, -7296, -4986, -6691, -4603, -6082, -4212, -5470, -3814, -4854, -3408, -4235,
    -2995, -3612, -2573, -2985, -2143, -2355, -1705, -1721, -1259, -1083, -805, -442, -342, 203, 129, 851,
    607, 1503, 1093, 2157, 1585, 2814, 2084, 3475, 2589, 4138, 3099, 4803, 3616, 5471, 4138, 6141,
    4665, 6813, 5196, 7487, 5733, 8163, 6273, 8841, 6818, 9521, 7366, 10203, 7919, 10886, 8474, 11570,
  ]
  [
    Array::makei(64, i => left[i].to_double() / 32768.0),
    Array::makei(64, i => right[i].to_double() / 32768.0),
  ]
}

///|
/// `deesser=i=1:m=0:f=1:s=e`
fn stereo_tools_vector_deesser_ess() -> Array[Array[Double]] {
  let left = [
    -10504, -7195, -8599, -5844, -6888, -4639, -5362, -3572, -4012, -2635, -2826, -1819, -1793, -1113, -900, -508,
    -135, 6, 513, 437, 1058, 796, 1510, 1090, 1880, 1327, 2177, 1515, 2413, 1661, 2594, 1770,
    2729, 1858, 2854, 1939, 2972, 2013, 3085, 2084, 3194, 2152, 3302, 2218, 3409, 2284, 3516, 2349,
    3625, 2414, 3735, 2480, 3848, 2547, 3964, 2616, 4084, 2687, 4208, 2759, 4337, 2835, 4470, 2913,
  ]
  let right = [
    -9126, -5705, -7314, -4530, -5705, -3495, -4288, -2590, -3049, -1806, -1973, -1131, -1048, -556, -258, -70,
    409, 336, 967, 672, 1428, 946, 1804, 1166, 2106, 1339, 2343, 1473, 2526, 1581, 2689, 1676,
    2837, 1761, 2974, 1839, 3104, 1912, 3228, 1981, 3349, 2047, 3467, 2112, 3585, 2176, 3703, 2239,
    3823, 2303, 3945, 2367, 4069, 2433, 4198, 2500, 4330, 2569, 4467, 2640, 4609, 2713, 4757, 2790,
  ]
  [
    Array::makei(64, i => left[i].to_double() / 32768.0),
    Array::makei(64, i => right[i].to_double() / 32768.0),
  ]
}

///|
/// Round to the nearest integer, ties to even, as FFmpeg's `lrint` does.
fn stereo_tools_vector_rint(value : Double) -> Int {
  let lower = value.floor()
  let fraction = value - lower
  let nearer = if fraction > 0.5 ||
    (fraction == 0.5 && lower.to_int() % 2 != 0) {
    lower + 1.0
  } else {
    lower
  }
  nearer.to_int()
}

///|
/// The output of a vector, rounded to s16 as FFmpeg's encoder does.
fn stereo_tools_vector_s16(planes : Array[Array[Double]]) -> Array[Array[Int]] {
  planes.map(plane =>
    plane.map(value => {
      let scaled = value * 32768.0
      if scaled >= 32767.0 {
        32767
      } else if scaled <= -32768.0 {
        -32768
      } else {
        stereo_tools_vector_rint(scaled)
      }
    })
  )
}

///|
fn stereo_tools_vector_matches(
  name : String,
  planes : Array[Array[Double]],
  expected : Array[Array[Double]],
) -> Unit raise {
  let actual = stereo_tools_vector_s16(planes)
  let wanted = stereo_tools_vector_s16(expected)
  assert_eq(actual.length(), wanted.length(), msg=name)
  for channel in 0..<actual.length() {
    assert_eq(actual[channel].length(), wanted[channel].length(), msg=name)
    for i in 0..<actual[channel].length() {
      assert_eq(
        actual[channel][i],
        wanted[channel][i],
        msg="\{name} channel \{channel} sample \{i}",
      )
    }
  }
}

///|
test "shelf vectors match FFmpeg" {
  let pcm = stereo_tools_vector_input()
  stereo_tools_vector_matches(
    "lowshelf",
    @libavfilter.audio_biquad_filter(
      pcm,
      LowShelf(2, 6.0),
      sample_rate=8000,
      frequency=300.0,
      width=0.5,
    ).unwrap(),
    stereo_tools_vector_lowshelf(),
  )
  stereo_tools_vector_matches(
    "highshelf_p1",
    @libavfilter.audio_biquad_filter(
      pcm,
      HighShelf(1, -8.0),
      sample_rate=8000,
      frequency=900.0,
      width=0.5,
    ).unwrap(),
    stereo_tools_vector_highshelf_p1(),
  )
}

///|
test "stereotools vectors match FFmpeg" {
  let pcm = stereo_tools_vector_input()
  stereo_tools_vector_matches(
    "stereotools_delay",
    @libavfilter.audio_stereotools(
      pcm,
      sample_rate=8000,
      level_in=0.8,
      balance_in=-0.4,
      softclip=true,
      slev=0.6,
      sbal=0.2,
      mlev=1.5,
      mpan=-0.3,
      base=0.5,
      delay=5.0,
      sclevel=2.0,
      phase=30.0,
    ).unwrap(),
    stereo_tools_vector_stereotools_delay(),
  )
  stereo_tools_vector_matches(
    "stereotools_modes",
    @libavfilter.audio_stereotools(
      pcm,
      sample_rate=8000,
      mode=LrToRl,
      mute_left=true,
    ).unwrap(),
    stereo_tools_vector_stereotools_modes(),
  )
  stereo_tools_vector_matches(
    "stereotools_ms",
    @libavfilter.audio_stereotools(
      pcm,
      sample_rate=8000,
      mode=MsToRl,
      balance_mode_in=Power,
      balance_in=0.6,
      balance_mode_out=Amplitude,
      balance_out=-0.5,
      slev=1.4,
      mlev=0.7,
    ).unwrap(),
    stereo_tools_vector_stereotools_ms(),
  )
}

///|
test "crossfeed vectors match FFmpeg" {
  let pcm = stereo_tools_vector_input()
  stereo_tools_vector_matches(
    "crossfeed",
    @libavfilter.audio_crossfeed(pcm, sample_rate=8000).unwrap(),
    stereo_tools_vector_crossfeed(),
  )
  stereo_tools_vector_matches(
    "crossfeed_edge",
    @libavfilter.audio_crossfeed(
      pcm,
      sample_rate=8000,
      strength=0.9,
      range=0.05,
      slope=0.9,
      level_in=1.0,
      level_out=0.5,
    ).unwrap(),
    stereo_tools_vector_crossfeed_edge(),
  )
}

///|
test "deesser vectors match FFmpeg" {
  let pcm = stereo_tools_vector_input()
  stereo_tools_vector_matches(
    "deesser",
    @libavfilter.audio_deesser(
      pcm,
      sample_rate=8000,
      intensity=0.8,
      max=0.9,
      frequency=0.3,
    ).unwrap(),
    stereo_tools_vector_deesser(),
  )
  stereo_tools_vector_matches(
    "deesser_ess",
    @libavfilter.audio_deesser(
      pcm,
      sample_rate=8000,
      intensity=1.0,
      max=0.0,
      frequency=1.0,
      mode=Ess,
    ).unwrap(),
    stereo_tools_vector_deesser_ess(),
  )
}
