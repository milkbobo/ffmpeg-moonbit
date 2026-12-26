// Math helpers used by the restricted copy of FFmpeg's expression evaluator
// (`libavutil/eval.c`). The double precision functions come from
// `audio_glibc_math.mbt`; only `av_gcd` remains here.
// Copyright (c) 2002-2006 Michael Niedermayer <michaelni@gmx.at>
// Copyright (c) 2006 Oded Shimon <ods15@ods15.dyndns.org>
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.

///|
fn av_gcd(a : Int64, b : Int64) -> Int64 {
  if a == 0L {
    return if b < 0L { -b } else { b }
  }
  if b == 0L {
    return if a < 0L { -a } else { a }
  }
  if a == -9223372036854775808L || b == -9223372036854775808L {
    return -9223372036854775808L
  }
  let mut x = if a < 0L { -a } else { a }
  let mut y = if b < 0L { -b } else { b }
  while y != 0L {
    let r = x % y
    x = y
    y = r
  }
  x
}
