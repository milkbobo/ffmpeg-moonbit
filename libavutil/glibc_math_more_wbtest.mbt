///|
/// The reference platform (glibc 2.43) on the special arguments of pow,
/// log, log10, tan, atan2 and hypot. From a C program run in the reference
/// container, see `scratch/vd/trig/specials.c`.
/// Each row: the function, two argument patterns, the result pattern.
let glibc_math_specials : Array[(String, UInt64, UInt64, UInt64)] = [
  ("pow", 0x3ff0000000000000UL, 0x7ff0000000000000UL, 0x3ff0000000000000UL),
  ("pow", 0xbff0000000000000UL, 0x7ff0000000000000UL, 0x3ff0000000000000UL),
  ("pow", 0x3ff0000000000000UL, 0x7ff8000000000000UL, 0x3ff0000000000000UL),
  ("pow", 0x0000000000000000UL, 0x0000000000000000UL, 0x3ff0000000000000UL),
  ("pow", 0x8000000000000000UL, 0x3ff0000000000000UL, 0x8000000000000000UL),
  ("pow", 0xc020000000000000UL, 0x3fd5555555555555UL, 0xfff8000000000000UL),
  ("pow", 0x4000000000000000UL, 0x4090000000000000UL, 0x7ff0000000000000UL),
  ("pow", 0x4000000000000000UL, 0xc0e0000000000000UL, 0x0000000000000000UL),
  ("pow", 0xc000000000000000UL, 0x4008000000000000UL, 0xc020000000000000UL),
  ("pow", 0xc000000000000000UL, 0x4000000000000000UL, 0x4010000000000000UL),
  ("pow", 0x3ff0000000000001UL, 0x3bbcc87e9e000000UL, 0x3ff0000000000000UL),
  ("pow", 0x0000000000000001UL, 0x3fe0000000000000UL, 0x1e60000000000000UL),
  ("pow", 0x0000000000000001UL, 0xbfe0000000000000UL, 0x6180000000000000UL),
  ("pow", 0x3ff0000000000000UL, 0x0000000000000000UL, 0x3ff0000000000000UL),
  ("pow", 0x4005bf0a8b145769UL, 0x3ff0000000000000UL, 0x4005bf0a8b145769UL),
  ("log", 0x0000000000000000UL, 0x0UL, 0xfff0000000000000UL),
  ("log", 0x8000000000000000UL, 0x0UL, 0xfff0000000000000UL),
  ("log", 0xbff0000000000000UL, 0x0UL, 0xfff8000000000000UL),
  ("log", 0x7ff0000000000000UL, 0x0UL, 0x7ff0000000000000UL),
  ("log", 0x3ff0000000000000UL, 0x0UL, 0x0000000000000000UL),
  ("log", 0x0000000000000001UL, 0x0UL, 0xc0874385446d71c3UL),
  ("log", 0x000fffffffffffffUL, 0x0UL, 0xc086232bdd7abcd2UL),
  ("log", 0x7ff8000000000000UL, 0x0UL, 0x7ff8000000000000UL),
  ("log", 0x3fe0000000000000UL, 0x0UL, 0xbfe62e42fefa39efUL),
  ("log10", 0x0000000000000000UL, 0x0UL, 0xfff0000000000000UL),
  ("log10", 0xbff0000000000000UL, 0x0UL, 0x7ff8000000000000UL),
  ("log", 0x4059000000000000UL, 0x0UL, 0x40126bb1bbb55516UL),
  ("log10", 0x4059000000000000UL, 0x0UL, 0x4000000000000000UL),
  ("log10", 0x4024000000000000UL, 0x0UL, 0x3ff0000000000000UL),
  ("log10", 0x0010000000000000UL, 0x0UL, 0xc0733a7146f72a42UL),
  ("log10", 0x0000000000000001UL, 0x0UL, 0xc07434e6420f4374UL),
  ("log10", 0x7ff0000000000000UL, 0x0UL, 0x7ff0000000000000UL),
  ("tan", 0x0000000000000000UL, 0x0UL, 0x0000000000000000UL),
  ("tan", 0x3ff921fb54442d18UL, 0x0UL, 0x434d02967c31cdb5UL),
  ("tan", 0x3fb0000000000000UL, 0x0UL, 0x3fb005577854df01UL),
  ("tan", 0x3fe92f1a00000000UL, 0x0UL, 0x3ff00d240fb70850UL),
  ("tan", 0x4039000000000000UL, 0x0UL, 0xbfc11764afa7aa31UL),
  ("tan", 0x3e4b096c00000000UL, 0x0UL, 0x3e4b096c00000000UL),
  ("tan", 0x3e4b096d00000000UL, 0x0UL, 0x3e4b096d00000000UL),
  ("tan", 0x4034100000000000UL, 0x0UL, 0x400564a090eb2da0UL),
  ("atan2", 0x0000000000000000UL, 0x0000000000000000UL, 0x0000000000000000UL),
  ("atan2", 0x8000000000000000UL, 0x0000000000000000UL, 0x8000000000000000UL),
  ("atan2", 0x0000000000000000UL, 0x8000000000000000UL, 0x400921fb54442d18UL),
  ("atan2", 0x8000000000000000UL, 0x8000000000000000UL, 0xc00921fb54442d18UL),
  ("atan2", 0x3ff0000000000000UL, 0x0000000000000000UL, 0x3ff921fb54442d18UL),
  ("atan2", 0xbff0000000000000UL, 0x8000000000000000UL, 0xbff921fb54442d18UL),
  ("atan2", 0x7ff0000000000000UL, 0x7ff0000000000000UL, 0x3fe921fb54442d18UL),
  ("atan2", 0xbff0000000000000UL, 0xfff0000000000000UL, 0xc00921fb54442d18UL),
  ("atan2", 0x3ff0000000000000UL, 0xfff0000000000000UL, 0x400921fb54442d18UL),
  ("atan2", 0x7ff0000000000000UL, 0x3ff0000000000000UL, 0x3ff921fb54442d18UL),
  ("atan2", 0x7ff8000000000000UL, 0x3ff0000000000000UL, 0x7ff8000000000000UL),
  ("atan2", 0x3ff0000000000000UL, 0x7ff8000000000000UL, 0x7ff8000000000000UL),
  ("atan2", 0x3ff0000000000000UL, 0x3fb0000000000000UL, 0x3ff82250768ac529UL),
  ("atan2", 0xbfd0000000000000UL, 0x4000000000000000UL, 0xbfbfd5ba9aac2f6eUL),
  ("hypot", 0x7ff0000000000000UL, 0x3ff0000000000000UL, 0x7ff0000000000000UL),
  ("hypot", 0x7ff8000000000000UL, 0x3ff0000000000000UL, 0x7ff8000000000000UL),
  ("hypot", 0x3ff0000000000000UL, 0x7ff8000000000000UL, 0x7ff8000000000000UL),
  ("hypot", 0x4008000000000000UL, 0x4010000000000000UL, 0x4014000000000000UL),
  ("hypot", 0x3ff0000000000000UL, 0x3e112e0be826d695UL, 0x3ff0000000000000UL),
  ("hypot", 0x7e37e43c8800759cUL, 0x7e37e43c8800759cUL, 0x7e40e4d50f99b211UL),
  ("hypot", 0x0090000000000000UL, 0x0090000000000000UL, 0x0096a09e667f3bcdUL),
  ("hypot", 0x0010000000000000UL, 0x0000000000000001UL, 0x0010000000000000UL),
  ("hypot", 0x0000000000000000UL, 0x0000000000000000UL, 0x0000000000000000UL),
]

///|
test "pow, log, log10, tan, atan2 and hypot of the special arguments" {
  // One line per mismatching set, in the failure message.
  let bad = StringBuilder()
  for row in glibc_math_specials {
    let (name, a, b, expected) = row
    let x = a.reinterpret_as_double()
    let y = b.reinterpret_as_double()
    let got = if name == "pow" {
      av_pow(x, y)
    } else if name == "log" {
      av_log(x)
    } else if name == "log10" {
      av_log10(x)
    } else if name == "tan" {
      av_tan(x)
    } else if name == "atan2" {
      av_atan2(x, y)
    } else {
      av_hypot(x, y)
    }
    if got.reinterpret_as_uint64() != expected {
      bad.write_string(name)
      bad.write_string(" ")
      bad.write_string(a.to_string(radix=16))
      bad.write_string(" ")
      bad.write_string(b.to_string(radix=16))
      bad.write_string(" -> ")
      bad.write_string(got.reinterpret_as_uint64().to_string(radix=16))
      bad.write_string(" ")
      bad.write_string(expected.to_string(radix=16))
      bad.write_string("; ")
    }
  }
  assert_eq(bad.to_string(), "")
  // Infinity gives the negative quiet NaN of the reference.
  assert_eq(av_tan(0x7FF0000000000000UL.reinterpret_as_double()).reinterpret_as_uint64(), 0xFFF8000000000000UL)
}

///|
/// Random arguments of every size from the big comparisons: x, y, pow(x, y),
/// log(x), log10(x); then x, y, z, tan(x), atan2(y, z), hypot(y, z).
let glibc_math_random : Array[Array[UInt64]] = [
  [0x3ff0000003145e51UL, 0x402e000000000000UL, 0x3ff000002e3186fdUL, 0x3e48a2f285a10acfUL, 0x3e35662515dca95fUL],
  [0x000fb7fd02452bfeUL, 0x4028000000000000UL, 0x0000000000000000UL, 0xc086235030f6b3eeUL, 0xc0733a90d4651610UL],
  [0xd47d94319e460824UL, 0x423b0b4eb7940d34UL, 0xfff8000000000000UL, 0xfff8000000000000UL, 0x7ff8000000000000UL],
  [0x28190eaa1c34771cUL, 0xaaf242527a1658f2UL, 0x3ff0000000000000UL, 0xc07085569e68f905UL, 0xc05cb31cfd2c04b8UL],
  [0x3d0e586a0b9f8070UL, 0xd9688fe68e86a370UL, 0x7ff0000000000000UL, 0xc03ff017beb0207eUL, 0xc02bbda9f77deefbUL],
  [0x5cc8c00c16304150UL, 0x3ff937f100d8609cUL, 0x6d68430ed69a8c7bUL, 0x4073ffa22dcbfd9aUL, 0x40615edb6f461538UL],
  [0xa8167b1cc6d5b357UL, 0xbff215cbd09610f6UL, 0xfff8000000000000UL, 0xfff8000000000000UL, 0x7ff8000000000000UL],
  [0x716db2948aad5182UL, 0xbfa21f3e08530ec0UL, 0x3e2f5e8b1029de74UL, 0x4081272ee46db104UL, 0x406dcc443850e6a2UL],
  [0xef2cb0debcdca33dUL, 0xc032000000000000UL, 0x0000000000000000UL, 0xfff8000000000000UL, 0x7ff8000000000000UL],
  [0x4f31356f5bfa0f26UL, 0x4030800000000000UL, 0x7ff0000000000000UL, 0x4065266c76a863f3UL, 0x40525ee89ddaa4d9UL],
  [0x8f79e1d534044203UL, 0x3d63cfa243b2aa47UL, 0xfff8000000000000UL, 0xfff8000000000000UL, 0x7ff8000000000000UL],
  [0xadab6e5014911e79UL, 0x2206a87ab73a8205UL, 0xfff8000000000000UL, 0xfff8000000000000UL, 0x7ff8000000000000UL],
  [0x84f14c88b8ee8cd1UL, 0x1a5e5c6ec8b64588UL, 0x94b5c27c66014b03UL, 0x84f14c88b8ee8cd1UL, 0x3ff921fb54442d18UL, 0x1a5e5c6ec8b64588UL],
  [0x821e462ee1a20e22UL, 0x91330763905a82beUL, 0xe738a898a1fb583bUL, 0x821e462ee1a20e22UL, 0xc00921fb54442d18UL, 0x6738a898a1fb583bUL],
  [0x2a5905210a4282f9UL, 0xb7eb0f72bbd199bcUL, 0xf318215732e9d58fUL, 0x2a5905210a4282f9UL, 0xc00921fb54442d18UL, 0x7318215732e9d58fUL],
  [0x21da5051d0e5d73dUL, 0xfe542b35177073d3UL, 0x223572b8a0d007f4UL, 0x21da5051d0e5d73dUL, 0xbff921fb54442d18UL, 0x7e542b35177073d3UL],
]

///|
test "pow, log, log10, tan, atan2 and hypot match the reference on random arguments" {
  for r in glibc_math_random {
    if r.length() == 5 {
      let x = r[0].reinterpret_as_double()
      assert_eq(av_pow(x, r[1].reinterpret_as_double()).reinterpret_as_uint64(), r[2])
      assert_eq(av_log(x).reinterpret_as_uint64(), r[3])
      assert_eq(av_log10(x).reinterpret_as_uint64(), r[4])
    } else {
      let y = r[1].reinterpret_as_double()
      let z = r[2].reinterpret_as_double()
      assert_eq(av_tan(r[0].reinterpret_as_double()).reinterpret_as_uint64(), r[3])
      assert_eq(av_atan2(y, z).reinterpret_as_uint64(), r[4])
      assert_eq(av_hypot(y, z).reinterpret_as_uint64(), r[5])
    }
  }
}
