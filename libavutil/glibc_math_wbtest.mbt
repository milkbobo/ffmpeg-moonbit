///|
/// The reference platform (glibc 2.43) over a grid of (0, 2 pi], around the
/// branch boundaries of the sine and cosine, and random arguments; the
/// exponential is of -x. Values from a C program run in the reference
/// container, see `scratch/vd/trig/big.c`.
let glibc_math_vectors : Array[(Double, Double, Double, Double)] = [
  (5.992112452678286e-06, 5.9921124526424275e-06, 0.9999999999820472, 0.9999940079055),
  (1.1984224905356572e-05, 1.1984224905069705e-05, 0.9999999999281892, 0.9999880158469052),
  (1.5708023189073492, 0.9999999999820472, -5.992112452571417e-06, 0.2078783307166958),
  (3.141598645702246, -5.992112452732229e-06, -0.9999999999820472, 0.043213659321890294),
  (4.712394972497142, -0.9999999999820472, 5.992112452226908e-06, 0.008983237192400712),
  (6.283185307179586, -2.4492935982947064e-16, 1.0, 0.0018674427317079893),
  (0.09412693977355956, 0.09398800908903682, 0.9955733293672944, 0.9101672184867571),
  (0.09412693977355957, 0.09398800908903683, 0.9955733293672944, 0.9101672184867571),
  (0.09412693977355958, 0.09398800908903684, 0.9955733293672944, 0.9101672184867571),
  (0.85546875, 0.7548784356501264, 0.6558647325404974, 0.42508388630216154),
  (2.426263809204101, 0.6558656894169271, -0.7548776042814218, 0.0883663702103553),
  (2.4262638092041016, 0.6558656894169268, -0.754877604281422, 0.08836637021035526),
  (1.5707963267948963, 1.0, 2.83276944882399e-16, 0.20787957635076196),
  (1.5707963267948966, 1.0, 6.123233995736766e-17, 0.20787957635076193),
  (3.1415926535897927, 5.66553889764798e-16, -1.0, 0.04321391826377227),
  (3.141592653589793, 1.2246467991473532e-16, -1.0, 0.04321391826377226),
]

///|
test "sine, cosine and exponential match the reference bit for bit" {
  for row in glibc_math_vectors {
    let (x, s, c, e) = row
    assert_eq(av_sin(x).reinterpret_as_uint64(), s.reinterpret_as_uint64())
    assert_eq(av_cos(x).reinterpret_as_uint64(), c.reinterpret_as_uint64())
    assert_eq(av_exp(-x).reinterpret_as_uint64(), e.reinterpret_as_uint64())
    // Odd functions and symmetries.
    assert_eq(av_sin(-x), -s)
    assert_eq(av_cos(-x), c)
  }
  // The first argument of the old implementation differed here by one
  // unit of the last place.
  assert_eq(av_cos(2.0 * 3.141592653589793 * 700.0 / 8000.0), 0.8526401643540922)
}

///|
/// Wide random arguments, the branch boundaries 2^-54, 512 and 1024, and
/// tiny arguments: x and exp(x).
let glibc_math_exp_vectors : Array[(Double, Double)] = [
  (532.1207708189281, 1.250588621033095e+231),
  (648.4886482600832, 4.315603297384311e+281),
  (391.87504719883145, 1.5458615459429811e+170),
  (456.7560698632151, 2.326166073716603e+198),
  (678.8627990503228, 6.704518553628551e+294),
  (324.38377437952386, 7.552369539836699e+140),
  (676.3320628193801, 5.336823213591057e+293),
  (440.60813967554077, 2.2577910271429776e+191),
  (494.43413267671394, 5.37050946246523e+214),
  (497.20636425108023, 8.58974678225114e+215),
  (286.8819311486541, 3.901572267442677e+124),
  (520.622937683107, 1.2696060639067252e+226),
  (361.2099384490257, 7.438460771979044e+156),
  (440.52917795133135, 2.0863689060250262e+191),
  (356.81592481128746, 9.187285250811315e+154),
  (678.2289702075218, 3.5571258286321507e+294),
  (2.1385835777746553e-308, 1.0),
  (1.448212709576542e-308, 1.0),
  (1.1665053170290053e-308, 1.0),
  (1.383106472028636e-308, 1.0),
  (1.5495403105784895e-308, 1.0),
  (5.166782489532707e-309, 1.0),
  (1.996190758859818e-308, 1.0),
  (7.1312868610322e-309, 1.0),
]

///|
test "exponential matches the reference bit for bit over its whole range" {
  for row in glibc_math_exp_vectors {
    let (x, e) = row
    assert_eq(av_exp(x).reinterpret_as_uint64(), e.reinterpret_as_uint64())
  }
  let inf = 0x7FF0000000000000UL.reinterpret_as_double()
  assert_eq(av_exp(710.0), inf)
  // The smallest subnormal double.
  assert_eq(av_exp(-745.0).reinterpret_as_uint64(), 1UL)
  assert_eq(av_exp(-746.0), 0.0)
  assert_eq(av_exp(-inf), 0.0)
  assert_eq(av_exp(inf), inf)
  assert_eq(av_exp(0.0), 1.0)
  assert_eq(av_exp(1.0e-300), 1.0)
  assert_true(
    ((av_exp(inf - inf).reinterpret_as_uint64() >> 52) & 0x7FFUL) == 0x7FFUL,
  )
}

///|
test "sine and cosine of the special arguments" {
  let inf = 0x7FF0000000000000UL.reinterpret_as_double()
  assert_eq(av_sin(0.0), 0.0)
  assert_eq(av_sin(1.0e-300), 1.0e-300)
  assert_eq(av_cos(0.0), 1.0)
  assert_eq(av_cos(1.0e-300), 1.0)
  // Infinity gives the negative quiet NaN of the reference's x / x.
  assert_eq(av_sin(inf).reinterpret_as_uint64(), 0xFFF8000000000000UL)
  assert_eq(av_cos(inf).reinterpret_as_uint64(), 0xFFF8000000000000UL)
  assert_true(
    ((av_cos(inf - inf).reinterpret_as_uint64() >> 52) & 0x7FFUL) == 0x7FFUL,
  )
  // Beyond 105414350 the port falls back to `@math`, which is within
  // one unit of the last place.
  let x = 2.0e8
  assert_true((av_sin(x) - @math.sin(x)).abs() <= 1.0e-15)
  assert_true((av_cos(x) - @math.cos(x)).abs() <= 1.0e-15)
}
