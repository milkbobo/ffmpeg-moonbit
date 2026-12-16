// Reference vectors from FFmpeg 9.0.3 (docker ffmpeg-903-ref:n9.0.3): a C
// program linked against its libavutil parses each line of
// scratch/eval_fx/exprs.txt with the constants x = 1.5, y = -2.25 and the
// functions f(a) = a*a - 1.5, g(a, b) = a + 2b, then evaluates it twice.
// Regenerate with python scratch/eval_fx/gen_eval_vec.py.

///|
fn eval_test_func1(_index : Int32, a : Double) -> Double {
  a * a - 1.5
}

///|
fn eval_test_func2(_index : Int32, a : Double, b : Double) -> Double {
  a + 2.0 * b
}

///|
fn eval_assert(e : AvExpr, first : UInt64, second : UInt64) -> Unit raise {
  let values = [1.5, -2.25]
  assert_eq(e.eval(values, func1=eval_test_func1, func2=eval_test_func2).reinterpret_as_uint64(), first)
  assert_eq(e.eval(values, func1=eval_test_func1, func2=eval_test_func2).reinterpret_as_uint64(), second)
}

///|
test "av_expr_parse reports upstream's messages" {
  let bad = av_expr_parse("foo(1)")
  assert_true(bad is Err("Unknown function in 'foo(1)'"))
  assert_true(av_expr_parse("bar") is Err("Undefined constant or missing '(' in 'bar'"))
  assert_true(av_expr_parse("x +", const_names=["x"]) is Err("Undefined constant or missing '(' in ''"))
  assert_true(av_expr_parse("(x", const_names=["x"]) is Err("Missing ')' in '(x'"))
  assert_true(av_expr_parse("x)", const_names=["x"]) is Err("Invalid chars ')' at the end of expression 'x)'"))
  assert_true(av_expr_parse("sin") is Err("Undefined constant or missing '(' in 'sin'"))
}

///|
test "eval vector 0 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("1", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3ff0000000000000UL, 0x3ff0000000000000UL)
}

///|
test "eval vector 1 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("1.5", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3ff8000000000000UL, 0x3ff8000000000000UL)
}

///|
test "eval vector 2 matches FFmpeg n9.0.3" {
  let e = av_expr_parse(".5", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3fe0000000000000UL, 0x3fe0000000000000UL)
}

///|
test "eval vector 3 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("1.", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3ff0000000000000UL, 0x3ff0000000000000UL)
}

///|
test "eval vector 4 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("1e3", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x408f400000000000UL, 0x408f400000000000UL)
}

///|
test "eval vector 5 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("1E3", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x408f400000000000UL, 0x408f400000000000UL)
}

///|
test "eval vector 6 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("1e-3", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3f50624dd2f1a9fcUL, 0x3f50624dd2f1a9fcUL)
}

///|
test "eval vector 7 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("0x1F", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x403f000000000000UL, 0x403f000000000000UL)
}

///|
test "eval vector 8 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("0x10", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x4030000000000000UL, 0x4030000000000000UL)
}

///|
test "eval vector 9 rejects as upstream" {
  assert_true(av_expr_parse("0xg", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 10 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("1k", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x408f400000000000UL, 0x408f400000000000UL)
}

///|
test "eval vector 11 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("1Ki", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x4090000000000000UL, 0x4090000000000000UL)
}

///|
test "eval vector 12 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("1K", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x408f400000000000UL, 0x408f400000000000UL)
}

///|
test "eval vector 13 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("2.5M", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x414312d000000000UL, 0x414312d000000000UL)
}

///|
test "eval vector 14 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("3dB", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3ff699c0f7e86e0fUL, 0x3ff699c0f7e86e0fUL)
}

///|
test "eval vector 15 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("-3dB", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3fe6a77deae8ab8aUL, 0x3fe6a77deae8ab8aUL)
}

///|
test "eval vector 16 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("-3dB+0", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3fe6a77deae8ab8aUL, 0x3fe6a77deae8ab8aUL)
}

///|
test "eval vector 17 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("3B", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x4038000000000000UL, 0x4038000000000000UL)
}

///|
test "eval vector 18 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("5B", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x4044000000000000UL, 0x4044000000000000UL)
}

///|
test "eval vector 19 rejects as upstream" {
  assert_true(av_expr_parse("1e", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 20 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("3E", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x43c4d1120d7b1600UL, 0x43c4d1120d7b1600UL)
}

///|
test "eval vector 21 rejects as upstream" {
  assert_true(av_expr_parse("1x", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 22 rejects as upstream" {
  assert_true(av_expr_parse("0x", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 23 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("1.0e308*10", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x7ff0000000000000UL, 0x7ff0000000000000UL)
}

///|
test "eval vector 24 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("-0", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x8000000000000000UL, 0x8000000000000000UL)
}

///|
test "eval vector 25 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("1e400", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x7ff0000000000000UL, 0x7ff0000000000000UL)
}

///|
test "eval vector 26 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("inf", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x7ff0000000000000UL, 0x7ff0000000000000UL)
}

///|
test "eval vector 27 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("-inf", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0xfff0000000000000UL, 0xfff0000000000000UL)
}

///|
test "eval vector 28 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("1/0", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x7ff0000000000000UL, 0x7ff0000000000000UL)
}

///|
test "eval vector 29 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("0/0", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0xfff8000000000000UL, 0xfff8000000000000UL)
}

///|
test "eval vector 30 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("nan", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x7ff8000000000000UL, 0x7ff8000000000000UL)
}

///|
test "eval vector 31 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("1.7976931348623157e308", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x7fefffffffffffffUL, 0x7fefffffffffffffUL)
}

///|
test "eval vector 32 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("0.1", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3fb999999999999aUL, 0x3fb999999999999aUL)
}

///|
test "eval vector 33 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("123456789012345678901234567890", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x45f8ee90ff6c373eUL, 0x45f8ee90ff6c373eUL)
}

///|
test "eval vector 34 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("4.9406564584124654e-324", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x0000000000000001UL, 0x0000000000000001UL)
}

///|
test "eval vector 35 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("9007199254740993", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x4340000000000000UL, 0x4340000000000000UL)
}

///|
test "eval vector 36 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("2.2250738585072011e-308", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x000fffffffffffffUL, 0x000fffffffffffffUL)
}

///|
test "eval vector 37 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("0.30000000000000004", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3fd3333333333334UL, 0x3fd3333333333334UL)
}

///|
test "eval vector 38 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("1e-5", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3ee4f8b588e368f1UL, 0x3ee4f8b588e368f1UL)
}

///|
test "eval vector 39 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("1.0000000000000002", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3ff0000000000001UL, 0x3ff0000000000001UL)
}

///|
test "eval vector 40 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("9999999999999999999", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x43e158e460913d00UL, 0x43e158e460913d00UL)
}

///|
test "eval vector 41 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("1e22", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x4480f0cf064dd592UL, 0x4480f0cf064dd592UL)
}

///|
test "eval vector 42 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("1e23", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x44b52d02c7e14af6UL, 0x44b52d02c7e14af6UL)
}

///|
test "eval vector 43 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("123.456e-7", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3ee9e3fe580f5494UL, 0x3ee9e3fe580f5494UL)
}

///|
test "eval vector 44 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("1e+2", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x4059000000000000UL, 0x4059000000000000UL)
}

///|
test "eval vector 45 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("1.e2", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x4059000000000000UL, 0x4059000000000000UL)
}

///|
test "eval vector 46 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("+3", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x4008000000000000UL, 0x4008000000000000UL)
}

///|
test "eval vector 47 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("0x7fffffffffffffff", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x43e0000000000000UL, 0x43e0000000000000UL)
}

///|
test "eval vector 48 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("0xffffffffffffffff", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x43f0000000000000UL, 0x43f0000000000000UL)
}

///|
test "eval vector 49 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("0x10000000000000000", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x43f0000000000000UL, 0x43f0000000000000UL)
}

///|
test "eval vector 50 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("E", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x4005bf0a8b145769UL, 0x4005bf0a8b145769UL)
}

///|
test "eval vector 51 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("PI", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x400921fb54442d18UL, 0x400921fb54442d18UL)
}

///|
test "eval vector 52 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("PHI", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3ff9e3779b97f4a8UL, 0x3ff9e3779b97f4a8UL)
}

///|
test "eval vector 53 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("QP2LAMBDA", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x405d800000000000UL, 0x405d800000000000UL)
}

///|
test "eval vector 54 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("x", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3ff8000000000000UL, 0x3ff8000000000000UL)
}

///|
test "eval vector 55 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("y", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0xc002000000000000UL, 0xc002000000000000UL)
}

///|
test "eval vector 56 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("x+y", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0xbfe8000000000000UL, 0xbfe8000000000000UL)
}

///|
test "eval vector 57 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("x*y/2", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0xbffb000000000000UL, 0xbffb000000000000UL)
}

///|
test "eval vector 58 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("x^y", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3fd9b3d438ada293UL, 0x3fd9b3d438ada293UL)
}

///|
test "eval vector 59 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("x^-y", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x4003eb971cfb5f72UL, 0x4003eb971cfb5f72UL)
}

///|
test "eval vector 60 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("-x^2", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0xc002000000000000UL, 0xc002000000000000UL)
}

///|
test "eval vector 61 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("(-x)^2", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x4002000000000000UL, 0x4002000000000000UL)
}

///|
test "eval vector 62 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("2^3^2", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x4050000000000000UL, 0x4050000000000000UL)
}

///|
test "eval vector 63 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("-2^2", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0xc010000000000000UL, 0xc010000000000000UL)
}

///|
test "eval vector 64 rejects as upstream" {
  assert_true(av_expr_parse("x - -y", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 65 rejects as upstream" {
  assert_true(av_expr_parse("x--y", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 66 rejects as upstream" {
  assert_true(av_expr_parse("x+-y", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 67 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("1+2*3", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x401c000000000000UL, 0x401c000000000000UL)
}

///|
test "eval vector 68 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("2*3^2", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x4032000000000000UL, 0x4032000000000000UL)
}

///|
test "eval vector 69 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("1-2-3", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0xc010000000000000UL, 0xc010000000000000UL)
}

///|
test "eval vector 70 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("2/3*4", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x4005555555555555UL, 0x4005555555555555UL)
}

///|
test "eval vector 71 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("x;y", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0xc002000000000000UL, 0xc002000000000000UL)
}

///|
test "eval vector 72 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("1;2;3", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x4008000000000000UL, 0x4008000000000000UL)
}

///|
test "eval vector 73 matches FFmpeg n9.0.3" {
  let e = av_expr_parse(" x + y ", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0xbfe8000000000000UL, 0xbfe8000000000000UL)
}

///|
test "eval vector 74 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("	x	*	y", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0xc00b000000000000UL, 0xc00b000000000000UL)
}

///|
test "eval vector 75 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("sin(x)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3fefeb7a9b2c6d8bUL, 0x3fefeb7a9b2c6d8bUL)
}

///|
test "eval vector 76 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("cos(x)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3fb21bd54fc5f9a7UL, 0x3fb21bd54fc5f9a7UL)
}

///|
test "eval vector 77 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("tan(x)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x402c33ed50b88777UL, 0x402c33ed50b88777UL)
}

///|
test "eval vector 78 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("atan(x)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3fef730bd281f69bUL, 0x3fef730bd281f69bUL)
}

///|
test "eval vector 79 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("asin(0.5)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3fe0c152382d7366UL, 0x3fe0c152382d7366UL)
}

///|
test "eval vector 80 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("acos(0.5)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3ff0c152382d7366UL, 0x3ff0c152382d7366UL)
}

///|
test "eval vector 81 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("sinh(x)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x400108c3aabd6a60UL, 0x400108c3aabd6a60UL)
}

///|
test "eval vector 82 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("cosh(x)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x4002d1bc21e22022UL, 0x4002d1bc21e22022UL)
}

///|
test "eval vector 83 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("tanh(x)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3fecf6f9786df577UL, 0x3fecf6f9786df577UL)
}

///|
test "eval vector 84 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("exp(x)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x4011ed3fe64fc541UL, 0x4011ed3fe64fc541UL)
}

///|
test "eval vector 85 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("log(x)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3fd9f323ecbf984cUL, 0x3fd9f323ecbf984cUL)
}

///|
test "eval vector 86 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("log(-1)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0xfff8000000000000UL, 0xfff8000000000000UL)
}

///|
test "eval vector 87 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("abs(y)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x4002000000000000UL, 0x4002000000000000UL)
}

///|
test "eval vector 88 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("squish(x)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3f64417772fa800fUL, 0x3f64417772fa800fUL)
}

///|
test "eval vector 89 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("gauss(x)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3fc0940856d21e85UL, 0x3fc0940856d21e85UL)
}

///|
test "eval vector 90 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("mod(x,y)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0xbfe8000000000000UL, 0xbfe8000000000000UL)
}

///|
test "eval vector 91 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("mod(x,0)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0xfff8000000000000UL, 0xfff8000000000000UL)
}

///|
test "eval vector 92 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("max(x,y)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3ff8000000000000UL, 0x3ff8000000000000UL)
}

///|
test "eval vector 93 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("min(x,y)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0xc002000000000000UL, 0xc002000000000000UL)
}

///|
test "eval vector 94 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("eq(x,y)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x0000000000000000UL, 0x0000000000000000UL)
}

///|
test "eval vector 95 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("gt(x,y)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3ff0000000000000UL, 0x3ff0000000000000UL)
}

///|
test "eval vector 96 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("gte(x,y)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3ff0000000000000UL, 0x3ff0000000000000UL)
}

///|
test "eval vector 97 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("lt(x,y)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x0000000000000000UL, 0x0000000000000000UL)
}

///|
test "eval vector 98 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("lte(x,y)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x0000000000000000UL, 0x0000000000000000UL)
}

///|
test "eval vector 99 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("isnan(0/0)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3ff0000000000000UL, 0x3ff0000000000000UL)
}

///|
test "eval vector 100 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("isinf(1/0)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3ff0000000000000UL, 0x3ff0000000000000UL)
}

///|
test "eval vector 101 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("sqrt(x)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3ff3988e1409212eUL, 0x3ff3988e1409212eUL)
}

///|
test "eval vector 102 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("sqrt(-1)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0xfff8000000000000UL, 0xfff8000000000000UL)
}

///|
test "eval vector 103 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("pow(x,y)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3fd9b3d438ada293UL, 0x3fd9b3d438ada293UL)
}

///|
test "eval vector 104 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("pow(x,-y)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x4003eb971cfb5f72UL, 0x4003eb971cfb5f72UL)
}

///|
test "eval vector 105 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("hypot(x,y)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x4005a22073490377UL, 0x4005a22073490377UL)
}

///|
test "eval vector 106 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("atan2(y,x)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0xbfef730bd281f69bUL, 0xbfef730bd281f69bUL)
}

///|
test "eval vector 107 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("gcd(12,18)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x4018000000000000UL, 0x4018000000000000UL)
}

///|
test "eval vector 108 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("gcd(x,y)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3ff0000000000000UL, 0x3ff0000000000000UL)
}

///|
test "eval vector 109 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("if(x,y,5)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0xc002000000000000UL, 0xc002000000000000UL)
}

///|
test "eval vector 110 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("if(eq(x,1),y)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x0000000000000000UL, 0x0000000000000000UL)
}

///|
test "eval vector 111 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("ifnot(x,y,3)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x4008000000000000UL, 0x4008000000000000UL)
}

///|
test "eval vector 112 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("between(x,0,2)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3ff0000000000000UL, 0x3ff0000000000000UL)
}

///|
test "eval vector 113 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("clip(x,0,1)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3ff0000000000000UL, 0x3ff0000000000000UL)
}

///|
test "eval vector 114 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("clip(x,3,1)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x7ff8000000000000UL, 0x7ff8000000000000UL)
}

///|
test "eval vector 115 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("clip(0/0,0,1)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x7ff8000000000000UL, 0x7ff8000000000000UL)
}

///|
test "eval vector 116 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("lerp(x,y,0.5)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0xbfd8000000000000UL, 0xbfd8000000000000UL)
}

///|
test "eval vector 117 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("sgn(y)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0xbff0000000000000UL, 0xbff0000000000000UL)
}

///|
test "eval vector 118 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("sgn(0)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x0000000000000000UL, 0x0000000000000000UL)
}

///|
test "eval vector 119 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("floor(x)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3ff0000000000000UL, 0x3ff0000000000000UL)
}

///|
test "eval vector 120 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("ceil(y)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0xc000000000000000UL, 0xc000000000000000UL)
}

///|
test "eval vector 121 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("trunc(y)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0xc000000000000000UL, 0xc000000000000000UL)
}

///|
test "eval vector 122 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("round(0.5)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3ff0000000000000UL, 0x3ff0000000000000UL)
}

///|
test "eval vector 123 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("round(-0.5)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0xbff0000000000000UL, 0xbff0000000000000UL)
}

///|
test "eval vector 124 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("round(2.5)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x4008000000000000UL, 0x4008000000000000UL)
}

///|
test "eval vector 125 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("round(1.4999999999999998)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3ff0000000000000UL, 0x3ff0000000000000UL)
}

///|
test "eval vector 126 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("not(x)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x0000000000000000UL, 0x0000000000000000UL)
}

///|
test "eval vector 127 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("not(0)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3ff0000000000000UL, 0x3ff0000000000000UL)
}

///|
test "eval vector 128 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("bitand(6,3)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x4000000000000000UL, 0x4000000000000000UL)
}

///|
test "eval vector 129 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("bitor(6,3)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x401c000000000000UL, 0x401c000000000000UL)
}

///|
test "eval vector 130 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("bitand(1.5,3.9)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3ff0000000000000UL, 0x3ff0000000000000UL)
}

///|
test "eval vector 131 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("bitand(x,3)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3ff0000000000000UL, 0x3ff0000000000000UL)
}

///|
test "eval vector 132 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("st(0,x)+ld(0)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x4008000000000000UL, 0x4008000000000000UL)
}

///|
test "eval vector 133 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("st(0,x);ld(0)*2", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x4008000000000000UL, 0x4008000000000000UL)
}

///|
test "eval vector 134 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("ld(0)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x0000000000000000UL, 0x0000000000000000UL)
}

///|
test "eval vector 135 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("st(1,y);st(2,3);ld(1)+ld(2)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3fe8000000000000UL, 0x3fe8000000000000UL)
}

///|
test "eval vector 136 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("st(0.9,7);ld(0.9)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x401c000000000000UL, 0x401c000000000000UL)
}

///|
test "eval vector 137 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("taylor(ld(3)*ld(3),0.5,3)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3ff3c8df2a9684f5UL, 0x3ff3c8df2a9684f5UL)
}

///|
test "eval vector 138 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("taylor(1,0.5)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3ffa61298e1e069aUL, 0x3ffa61298e1e069aUL)
}

///|
test "eval vector 139 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("root(ld(0)*ld(0)-2,2)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3ff6a09e667f3bcdUL, 0x3ff6a09e667f3bcdUL)
}

///|
test "eval vector 140 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("root(ld(0)^3-ld(0),2)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x0000000000000000UL, 0x0000000000000000UL)
}

///|
test "eval vector 141 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("root(ld(0)*ld(0)+1,2)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x0000000000000000UL, 0x0000000000000000UL)
}

///|
test "eval vector 142 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("random(0)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3fcd67d014f1e630UL, 0x3feeb6ca2b7e5dc8UL)
}

///|
test "eval vector 143 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("random(0);random(0)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3feeb6ca2b7e5dc8UL, 0x3fa6d5cea72bf1d8UL)
}

///|
test "eval vector 144 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("st(0,42);random(0)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3fe0a47d017262a5UL, 0x3fe0a47d017262a5UL)
}

///|
test "eval vector 145 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("randomi(0,-1,1)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0xbfe14c17f5870ce8UL, 0x3fed6d9456fcbb90UL)
}

///|
test "eval vector 146 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("random(0.5)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3fcd67d014f1e630UL, 0x3feeb6ca2b7e5dc8UL)
}

///|
test "eval vector 147 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("st(0,-1);random(0)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3fb307df447b2821UL, 0x3fb307df447b2821UL)
}

///|
test "eval vector 148 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("f(x)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3fe8000000000000UL, 0x3fe8000000000000UL)
}

///|
test "eval vector 149 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("f(x)+g(x,y)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0xc002000000000000UL, 0xc002000000000000UL)
}

///|
test "eval vector 150 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("2*f(1)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0xbff0000000000000UL, 0xbff0000000000000UL)
}

///|
test "eval vector 151 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("f(x)*g(y,2)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3ff5000000000000UL, 0x3ff5000000000000UL)
}

///|
test "eval vector 152 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("f(1)+f(2)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x4000000000000000UL, 0x4000000000000000UL)
}

///|
test "eval vector 153 rejects as upstream" {
  assert_true(av_expr_parse("g(1,2,3)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 154 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("print(x)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x3ff8000000000000UL, 0x3ff8000000000000UL)
}

///|
test "eval vector 155 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("print(y,16)+1", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0xbff4000000000000UL, 0xbff4000000000000UL)
}

///|
test "eval vector 156 rejects as upstream" {
  assert_true(av_expr_parse("foo(1)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 157 rejects as upstream" {
  assert_true(av_expr_parse("x +", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 158 rejects as upstream" {
  assert_true(av_expr_parse("(x", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 159 rejects as upstream" {
  assert_true(av_expr_parse("x)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 160 matches FFmpeg n9.0.3" {
  let e = av_expr_parse("1 2", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]).unwrap()
  eval_assert(e, 0x4028000000000000UL, 0x4028000000000000UL)
}

///|
test "eval vector 161 rejects as upstream" {
  assert_true(av_expr_parse("sin()", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 162 rejects as upstream" {
  assert_true(av_expr_parse("", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 163 rejects as upstream" {
  assert_true(av_expr_parse("f(1,2)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 164 rejects as upstream" {
  assert_true(av_expr_parse("x+", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 165 rejects as upstream" {
  assert_true(av_expr_parse("st(0)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 166 rejects as upstream" {
  assert_true(av_expr_parse("mod(1)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 167 rejects as upstream" {
  assert_true(av_expr_parse("between(1,2)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 168 rejects as upstream" {
  assert_true(av_expr_parse("clip(1,2)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 169 rejects as upstream" {
  assert_true(av_expr_parse("if(1)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 170 rejects as upstream" {
  assert_true(av_expr_parse("sin(1,2)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 171 rejects as upstream" {
  assert_true(av_expr_parse("((((((((((((((((((((((((((((((((((((((((((((((((((((((((((((((((((((((((((((((((((((((((((((((((((((((((((((x))))))))))))))))))))))))))))))))))))))))))))))))))))))))))))))))))))))))))))))))))))))))))))))))))))))))))))", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 172 rejects as upstream" {
  assert_true(av_expr_parse("sin(", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 173 rejects as upstream" {
  assert_true(av_expr_parse("sin()", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 174 rejects as upstream" {
  assert_true(av_expr_parse("sinx(1)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 175 rejects as upstream" {
  assert_true(av_expr_parse("x y", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 176 rejects as upstream" {
  assert_true(av_expr_parse("1..5", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 177 rejects as upstream" {
  assert_true(av_expr_parse("3..5", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 178 rejects as upstream" {
  assert_true(av_expr_parse("->", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 179 rejects as upstream" {
  assert_true(av_expr_parse("<", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 180 rejects as upstream" {
  assert_true(av_expr_parse("!", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 181 rejects as upstream" {
  assert_true(av_expr_parse("@", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 182 rejects as upstream" {
  assert_true(av_expr_parse("#", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 183 rejects as upstream" {
  assert_true(av_expr_parse("$", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 184 rejects as upstream" {
  assert_true(av_expr_parse("%", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 185 rejects as upstream" {
  assert_true(av_expr_parse("&", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 186 rejects as upstream" {
  assert_true(av_expr_parse(",", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 187 rejects as upstream" {
  assert_true(av_expr_parse("'", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 188 rejects as upstream" {
  assert_true(av_expr_parse(":", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 189 rejects as upstream" {
  assert_true(av_expr_parse("?", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 190 rejects as upstream" {
  assert_true(av_expr_parse("[", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 191 rejects as upstream" {
  assert_true(av_expr_parse("]", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 192 rejects as upstream" {
  assert_true(av_expr_parse("{", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 193 rejects as upstream" {
  assert_true(av_expr_parse("}", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 194 rejects as upstream" {
  assert_true(av_expr_parse("\"", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 195 rejects as upstream" {
  assert_true(av_expr_parse("~", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 196 rejects as upstream" {
  assert_true(av_expr_parse("`", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 197 rejects as upstream" {
  assert_true(av_expr_parse("\\\\", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 198 rejects as upstream" {
  assert_true(av_expr_parse("1+", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 199 rejects as upstream" {
  assert_true(av_expr_parse("..", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 200 rejects as upstream" {
  assert_true(av_expr_parse("x.", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 201 rejects as upstream" {
  assert_true(av_expr_parse("0.5.5", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 202 rejects as upstream" {
  assert_true(av_expr_parse("x sin(y)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}

///|
test "eval vector 203 rejects as upstream" {
  assert_true(av_expr_parse("sq(2)", const_names=["x", "y"], func1_names=["f"], func2_names=["g"]) is Err(_))
}
