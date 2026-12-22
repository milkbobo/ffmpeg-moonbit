// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavutil/eval.c and
// libavutil/sfc64.h.
// Copyright (c) 2002 Michael Niedermayer <michaelni@gmx.at>
// MoonBit port by the project contributors, 2026-12-15: the expression
// parser and evaluator of `av_expr_parse` / `av_expr_eval`, with the
// generator behind `random`.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
const EVAL_MAX_DEPTH = 100

///|
const EVAL_VARS = 10

///|
const EVAL_UINT64_MAX = 18446744073709551615.0

///|
/// `NAN` of the C library, with its sign bit clear.
fn eval_nan() -> Double {
  (0.0 / 0.0).abs()
}

///|
pub(all) enum EvalKind {
  EvalValue
  EvalConst
  EvalFunc0
  EvalFunc1
  EvalFunc2
  EvalSquish
  EvalGauss
  EvalLd
  EvalIsnan
  EvalIsinf
  EvalMod
  EvalMax
  EvalMin
  EvalEq
  EvalGt
  EvalGte
  EvalLte
  EvalLt
  EvalPow
  EvalMul
  EvalDiv
  EvalAdd
  EvalLast
  EvalSt
  EvalWhile
  EvalTaylor
  EvalRoot
  EvalFloor
  EvalCeil
  EvalTrunc
  EvalRound
  EvalSqrt
  EvalNot
  EvalRandom
  EvalHypot
  EvalGcd
  EvalIf
  EvalIfnot
  EvalPrint
  EvalBitand
  EvalBitor
  EvalBetween
  EvalClip
  EvalAtan2
  EvalLerp
  EvalSgn
  EvalRandomi
}

///|
/// The reason an expression did not parse.
pub(all) suberror EvalError {
  EvalError(String)
}

///|
pub(all) enum EvalFunc0 {
  EvalSinh
  EvalCosh
  EvalTanh
  EvalSin
  EvalCos
  EvalTan
  EvalAtan
  EvalAsin
  EvalAcos
  EvalExp
  EvalLog
  EvalAbs
  EvalTime
}

///|
/// The state of `ff_sfc64`.
pub(all) struct Sfc64 {
  mut a : UInt64
  mut b : UInt64
  mut c : UInt64
  mut counter : UInt64
}

///|
/// `ff_sfc64_init`.
pub fn Sfc64::init(
  seeda : UInt64,
  seedb : UInt64,
  seedc : UInt64,
  rounds : Int32,
) -> Sfc64 {
  let s : Sfc64 = { a: seeda, b: seedb, c: seedc, counter: 1UL }
  for _ in 0..<rounds {
    ignore(s.get())
  }
  s
}

///|
/// `ff_sfc64_get`.
pub fn Sfc64::get(self : Sfc64) -> UInt64 {
  let tmp = self.a + self.b + self.counter
  self.counter += 1UL
  self.a = self.b ^ (self.b >> 11)
  self.b = self.c + (self.c << 3)
  self.c = (((self.c << 24) | (self.c >> 40)) + tmp)
  tmp
}

///|
/// One parsed expression. `value` is a sign for the operator kinds, as
/// upstream. The root keeps the `st`/`ld` variables, the `random`
/// generators and the values `print` wrote.
pub(all) struct AvExpr {
  mut kind : EvalKind
  mut value : Double
  mut const_index : Int32
  mut func0 : EvalFunc0
  param : Array[AvExpr?]
  mut depth : Int32
  mut vars : Array[Double]
  mut prng : Array[Sfc64]
  printed : Array[Double]
}

///|
fn eval_node(kind : EvalKind, value : Double) -> AvExpr {
  {
    kind,
    value,
    const_index: 0,
    func0: EvalSin,
    param: [None, None, None],
    depth: 0,
    vars: [],
    prng: [],
    printed: [],
  }
}

///|
/// `ff_reverse`: a byte with its bits reversed.
fn eval_reverse_table() -> Array[Int] {
  Array::makei(256, i => {
    let mut v = 0
    for bit in 0..<8 {
      if (i & (1 << bit)) != 0 {
        v = (v | (1 << (7 - bit)))
      }
    }
    v
  })
}

///|
let eval_reverse : Array[Int] = eval_reverse_table()

///|
fn eval_is_space(c : Int) -> Bool {
  c == 32 || (c >= 9 && c <= 13)
}

///|
fn eval_is_digit(c : Int) -> Bool {
  c >= 48 && c <= 57
}

///|
fn eval_is_identifier_char(c : Int) -> Bool {
  eval_is_digit(c) ||
  (c >= 97 && c <= 122) ||
  (c >= 65 && c <= 90) ||
  c == 95
}

///|
fn eval_is_hex_digit(c : Int) -> Bool {
  eval_is_digit(c) || (c >= 97 && c <= 102) || (c >= 65 && c <= 70)
}

///|
fn eval_slice(text : Array[Int], from : Int, to : Int) -> String {
  let out : Array[Char] = []
  for i in from..<to {
    out.push(text[i].unsafe_to_char())
  }
  String::from_array(out)
}

///|
/// Where `strtod` stops in `text` at `at`: after the longest number it
/// would read, or `at` when there is none. Infinity and NaN count.
fn eval_strtod_end(text : Array[Int], at : Int) -> Int {
  let n = text.length()
  let mut i = at
  if i < n && (text[i] == 43 || text[i] == 45) {
    i += 1
  }
  for word in ["infinity", "inf", "nan"] {
    let w = word.to_array()
    if i + w.length() <= n {
      let mut same = true
      for k in 0..<w.length() {
        if (text[i + k] | 0x20) != w[k].to_int() {
          same = false
        }
      }
      if same {
        return i + w.length()
      }
    }
  }
  let mantissa = i
  while i < n && eval_is_digit(text[i]) {
    i += 1
  }
  let mut digits = i - mantissa
  if i < n && text[i] == 46 {
    i += 1
    while i < n && eval_is_digit(text[i]) {
      i += 1
    }
    digits = i - mantissa - 1
  }
  if digits == 0 {
    return at
  }
  let mantissa_end = i
  if i < n && (text[i] | 0x20) == 101 {
    let mut j = i + 1
    if j < n && (text[j] == 43 || text[j] == 45) {
      j += 1
    }
    if j < n && eval_is_digit(text[j]) {
      i = j
      while i < n && eval_is_digit(text[i]) {
        i += 1
      }
    } else {
      i = mantissa_end
    }
  }
  i
}

///|
/// The number `strtod` reads at `at`; `eval_strtod_end` says how much.
fn eval_strtod_value(text : Array[Int], at : Int, end : Int) -> Double {
  let body = if text[at] == 43 || text[at] == 45 { at + 1 } else { at }
  let negative = text[at] == 45
  let sign = if negative { -1.0 } else { 1.0 }
  let word = eval_slice(text, body, end)
  if word == "infinity" || word == "inf" {
    return sign * 1.0 / 0.0
  }
  if word == "nan" {
    return eval_nan()
  }
  // `1.` and `.5` read the same as `1.0` and `0.5`.
  let whole = if eval_slice(text, at, body).length() > 0 &&
    eval_slice(text, body, body + 1) ==
    "." {
    "0"
  } else {
    ""
  }
  let mut norm = whole + word
  if norm.has_suffix(".") {
    norm = norm + "0"
  }
  let sign_text = if negative { "-" } else { "" }
  @string.parse_double(sign_text + norm) catch {
    // Out of range: `strtod` gives a signed infinity or a signed zero.
    _ =>
      if norm.contains("e-") || norm.contains("E-") {
        sign * 0.0
      } else {
        sign * 1.0 / 0.0
      }
  }
}

///|
priv struct EvalSiPrefix {
  bin : Double
  dec : Double
  exp : Int
}

///|
fn eval_si_prefix(c : Int) -> EvalSiPrefix {
  let none : EvalSiPrefix = { bin: 0.0, dec: 0.0, exp: 0 }
  let pick = fn(bin : Double, dec : Double, exp : Int) -> EvalSiPrefix {
    ({ bin, dec, exp } : EvalSiPrefix)
  }
  match c {
    121 => pick(8.271806125530276749e-25, 1.0e-24, -24)
    122 => pick(8.4703294725430034e-22, 1.0e-21, -21)
    97 => pick(8.6736173798840355e-19, 1.0e-18, -18)
    102 => pick(8.8817841970012523e-16, 1.0e-15, -15)
    112 => pick(9.0949470177292824e-13, 1.0e-12, -12)
    110 => pick(9.3132257461547852e-10, 1.0e-9, -9)
    117 => pick(9.5367431640625e-7, 1.0e-6, -6)
    109 => pick(9.765625e-4, 1.0e-3, -3)
    99 => pick(9.8431332023036951e-3, 1.0e-2, -2)
    100 => pick(9.921256574801246e-2, 1.0e-1, -1)
    104 => pick(1.0159366732596479e2, 1.0e2, 2)
    107 | 75 => pick(1.024e3, 1.0e3, 3)
    77 => pick(1.048576e6, 1.0e6, 6)
    71 => pick(1.073741824e9, 1.0e9, 9)
    84 => pick(1.099511627776e12, 1.0e12, 12)
    80 => pick(1.125899906842624e15, 1.0e15, 15)
    69 => pick(1.152921504606847e18, 1.0e18, 18)
    90 => pick(1.1805916207174113e21, 1.0e21, 21)
    89 => pick(1.2089258196146292e24, 1.0e24, 24)
    _ => none
  }
}

///|
fn eval_ff_exp10(x : Double) -> Double {
  av_exp2(3.321928094887362 * x)
}

///|
/// `av_strtod`: the number and its postfixes. The second value is where
/// the reading stopped, `at` when there is no number.
pub fn av_strtod(text : Array[Int], at : Int) -> (Double, Int) {
  let n = text.length()
  if at + 1 < n &&
    text[at] == 48 &&
    (text[at + 1] | 0x20) == 120 {
    // `strtoul` in base 16: "0x" alone reads as 0.
    let mut i = at + 2
    let mut v = 0UL
    let mut overflow = false
    while i < n && eval_is_hex_digit(text[i]) {
      let c = text[i]
      let d = if eval_is_digit(c) {
        c - 48
      } else if (c | 0x20) >= 97 && (c | 0x20) <= 102 {
        (c | 0x20) - 87
      } else {
        (c | 0x20) - 55
      }
      let next_v = v * 16UL + d.to_uint64()
      if next_v < v {
        overflow = true
      }
      v = next_v
      i += 1
    }
    if overflow {
      v = 0xFFFFFFFFFFFFFFFFUL
    }
    if i == at + 2 {
      return (0.0, at + 1)
    }
    return (v.to_double(), i)
  }
  let end = eval_strtod_end(text, at)
  if end == at {
    return (0.0, at)
  }
  let mut d = eval_strtod_value(text, at, end)
  let mut next = end
  if next < n && text[next] == 100 && next + 1 < n && text[next + 1] == 66 {
    d = eval_ff_exp10(d / 20.0)
    next += 2
  } else if next < n && text[next] >= 69 && text[next] <= 122 {
    let si = eval_si_prefix(text[next])
    if si.exp != 0 {
      if next + 1 < n && text[next + 1] == 105 {
        d *= si.bin
        next += 2
      } else {
        d *= si.dec
        next += 1
      }
    }
  }
  if next < n && text[next] == 66 {
    d *= 8.0
    next += 1
  }
  (d, next)
}

///|
priv struct EvalParser {
  text : Array[Int]
  mut pos : Int
  mut stack_index : Int
  const_names : Array[String]
  func1_names : Array[String]
  func2_names : Array[String]
  // The sign each `parse_pow` stepped over, innermost last.
  signs : Array[Int]
  mut node : AvExpr
}

///|
fn eval_strmatch(p : EvalParser, at : Int, prefix : String) -> Bool {
  let bytes = prefix.to_array()
  for i in 0..<bytes.length() {
    if at + i >= p.text.length() ||
      p.text[at + i] != bytes[i].to_int() {
      return false
    }
  }
  let end = at + bytes.length()
  end >= p.text.length() || !eval_is_identifier_char(p.text[end])
}

///|
fn eval_make(kind : EvalKind, value : Double, p0 : AvExpr, p1 : AvExpr?) -> AvExpr raise EvalError {
  let a = p0.depth
  let depth = (match p1 {
    Some(e) => if a > e.depth { a } else { e.depth }
    None => a
  }) + 1
  if depth > EVAL_MAX_DEPTH {
    raise EvalError("Expression too deep")
  }
  let e = eval_node(kind, value)
  e.param[0] = Some(p0)
  e.param[1] = p1
  e.depth = depth
  e
}

///|
/// The number or named constant `parse_primary` reads first.
fn eval_parse_number(p : EvalParser, start : Int) -> AvExpr raise EvalError {
  let d = eval_node(EvalValue, 1.0)
  let (value, next) = av_strtod(p.text, start)
  if next != start {
    d.value = value
    p.pos = next
    return d
  }
  for i in 0..<p.const_names.length() {
    if eval_strmatch(p, start, p.const_names[i]) {
      p.pos += p.const_names[i].length()
      d.kind = EvalConst
      d.const_index = i
      return d
    }
  }
  let constants : Array[(String, Double)] = [
    ("E", 2.7182818284590452354),
    ("PI", 3.14159265358979323846),
    ("PHI", 1.61803398874989484820),
    ("QP2LAMBDA", 118.0),
  ]
  for entry in constants {
    let (name, constant) = entry
    if eval_strmatch(p, start, name) {
      p.pos += name.length()
      d.value = constant
      return d
    }
  }
  raise EvalError("not a number")
}

///|
/// `parse_primary`; the result is `p.node`.
fn eval_parse_primary(p : EvalParser) -> Unit raise EvalError {
  let start = p.pos
  let mut d = eval_node(EvalValue, 1.0)
  let is_number = try {
    d = eval_parse_number(p, start)
    true
  } catch {
    _ => false
  }
  if is_number {
    p.node = d
    return
  }
  // The `(` of a function call, wherever it is.
  let mut paren = -1
  for i in start..<p.text.length() {
    if p.text[i] == 40 {
      paren = i
      break
    }
  }
  if paren < 0 {
    raise EvalError("Undefined constant or missing '(' in '\{eval_slice(p.text, start, p.text.length())}'")
  }
  p.pos = paren + 1
  if p.text[start] == 40 {
    // A parenthesised expression does nothing.
    eval_parse_expr(p)
    if p.pos >= p.text.length() || p.text[p.pos] != 41 {
      raise EvalError("Missing ')' in '\{eval_slice(p.text, start, p.text.length())}'")
    }
    p.pos += 1
    return
  }
  eval_parse_expr(p)
  d.param[0] = Some(p.node)
  for slot in 1..<3 {
    if p.pos < p.text.length() && p.text[p.pos] == 44 {
      p.pos += 1
      // Upstream lets a failed argument stay empty.
      try {
        eval_parse_expr(p)
        d.param[slot] = Some(p.node)
      } catch {
        _ => ()
      }
    }
  }
  if p.pos >= p.text.length() || p.text[p.pos] != 41 {
    raise EvalError("Missing ')' or too many args in '\{eval_slice(p.text, start, p.text.length())}'")
  }
  p.pos += 1
  for slot in 0..<3 {
    match d.param[slot] {
      Some(arg) => if d.depth < arg.depth + 1 { d.depth = arg.depth + 1 }
      None => ()
    }
  }
  if d.depth > EVAL_MAX_DEPTH {
    raise EvalError("Expression too deep")
  }
  d.kind = EvalFunc0
  let matches = fn(name : String) -> Bool { eval_strmatch(p, start, name) }
  let simple = fn(kind : EvalKind) -> Bool {
    d.kind = kind
    true
  }
  let func0 = fn(f : EvalFunc0) -> Bool {
    d.func0 = f
    true
  }
  if matches("sinh") {
    ignore(func0(EvalSinh))
  } else if matches("cosh") {
    ignore(func0(EvalCosh))
  } else if matches("tanh") {
    ignore(func0(EvalTanh))
  } else if matches("sin") {
    ignore(func0(EvalSin))
  } else if matches("cos") {
    ignore(func0(EvalCos))
  } else if matches("tan") {
    ignore(func0(EvalTan))
  } else if matches("atan") {
    ignore(func0(EvalAtan))
  } else if matches("asin") {
    ignore(func0(EvalAsin))
  } else if matches("acos") {
    ignore(func0(EvalAcos))
  } else if matches("exp") {
    ignore(func0(EvalExp))
  } else if matches("log") {
    ignore(func0(EvalLog))
  } else if matches("abs") {
    ignore(func0(EvalAbs))
  } else if matches("time") {
    ignore(func0(EvalTime))
  } else if matches("squish") {
    ignore(simple(EvalSquish))
  } else if matches("gauss") {
    ignore(simple(EvalGauss))
  } else if matches("mod") {
    ignore(simple(EvalMod))
  } else if matches("max") {
    ignore(simple(EvalMax))
  } else if matches("min") {
    ignore(simple(EvalMin))
  } else if matches("eq") {
    ignore(simple(EvalEq))
  } else if matches("gte") {
    ignore(simple(EvalGte))
  } else if matches("gt") {
    ignore(simple(EvalGt))
  } else if matches("lte") {
    ignore(simple(EvalLte))
  } else if matches("lt") {
    ignore(simple(EvalLt))
  } else if matches("ld") {
    ignore(simple(EvalLd))
  } else if matches("isnan") {
    ignore(simple(EvalIsnan))
  } else if matches("isinf") {
    ignore(simple(EvalIsinf))
  } else if matches("st") {
    ignore(simple(EvalSt))
  } else if matches("while") {
    ignore(simple(EvalWhile))
  } else if matches("taylor") {
    ignore(simple(EvalTaylor))
  } else if matches("root") {
    ignore(simple(EvalRoot))
  } else if matches("floor") {
    ignore(simple(EvalFloor))
  } else if matches("ceil") {
    ignore(simple(EvalCeil))
  } else if matches("trunc") {
    ignore(simple(EvalTrunc))
  } else if matches("round") {
    ignore(simple(EvalRound))
  } else if matches("sqrt") {
    ignore(simple(EvalSqrt))
  } else if matches("not") {
    ignore(simple(EvalNot))
  } else if matches("pow") {
    ignore(simple(EvalPow))
  } else if matches("print") {
    ignore(simple(EvalPrint))
  } else if matches("random") {
    ignore(simple(EvalRandom))
  } else if matches("randomi") {
    ignore(simple(EvalRandomi))
  } else if matches("hypot") {
    ignore(simple(EvalHypot))
  } else if matches("gcd") {
    ignore(simple(EvalGcd))
  } else if matches("if") {
    ignore(simple(EvalIf))
  } else if matches("ifnot") {
    ignore(simple(EvalIfnot))
  } else if matches("bitand") {
    ignore(simple(EvalBitand))
  } else if matches("bitor") {
    ignore(simple(EvalBitor))
  } else if matches("between") {
    ignore(simple(EvalBetween))
  } else if matches("clip") {
    ignore(simple(EvalClip))
  } else if matches("atan2") {
    ignore(simple(EvalAtan2))
  } else if matches("lerp") {
    ignore(simple(EvalLerp))
  } else if matches("sgn") {
    ignore(simple(EvalSgn))
  } else {
    for i in 0..<p.func1_names.length() {
      if eval_strmatch(p, start, p.func1_names[i]) {
        d.kind = EvalFunc1
        d.const_index = i
        p.node = d
        return
      }
    }
    for i in 0..<p.func2_names.length() {
      if eval_strmatch(p, start, p.func2_names[i]) {
        d.kind = EvalFunc2
        d.const_index = i
        p.node = d
        return
      }
    }
    raise EvalError("Unknown function in '\{eval_slice(p.text, start, p.text.length())}'")
  }
  p.node = d
}

///|
/// `parse_pow`; the sign it stepped over goes onto `p.signs`.
fn eval_parse_pow(p : EvalParser) -> Unit raise EvalError {
  let c = if p.pos < p.text.length() { p.text[p.pos] } else { 0 }
  let sign = (if c == 43 { 1 } else { 0 }) - (if c == 45 { 1 } else { 0 })
  p.pos += if sign != 0 { 1 } else { 0 }
  p.signs.push(sign)
  eval_parse_primary(p)
}

///|
/// `parse_dB`.
fn eval_parse_db(p : EvalParser) -> Unit raise EvalError {
  // `-3dB` is not `-(3dB)`: the sign stays for the number to read.
  if p.pos < p.text.length() && p.text[p.pos] == 45 {
    let end = eval_strtod_end(p.text, p.pos)
    if end != p.pos &&
      end + 1 < p.text.length() &&
      p.text[end] == 100 &&
      p.text[end + 1] == 66 {
      p.signs.push(0)
      eval_parse_primary(p)
      return
    }
  }
  eval_parse_pow(p)
}

///|
/// `parse_factor`.
fn eval_parse_factor(p : EvalParser) -> Unit raise EvalError {
  eval_parse_db(p)
  let sign = p.signs.pop().unwrap()
  let mut e0 = p.node
  while p.pos < p.text.length() && p.text[p.pos] == 94 {
    p.pos += 1
    let e1 = e0
    eval_parse_db(p)
    let sign2 = p.signs.pop().unwrap()
    let e2 = p.node
    e0 = eval_make(EvalPow, 1.0, e1, Some(e2))
    // The exponent carries its own sign.
    match e0.param[1] {
      Some(x) => x.value *= (if sign2 == -1 { -1.0 } else { 1.0 })
      None => ()
    }
  }
  e0.value *= (if sign == -1 { -1.0 } else { 1.0 })
  p.node = e0
}

///|
/// `parse_term`.
fn eval_parse_term(p : EvalParser) -> Unit raise EvalError {
  eval_parse_factor(p)
  let mut e0 = p.node
  while p.pos < p.text.length() && (p.text[p.pos] == 42 || p.text[p.pos] == 47) {
    let c = p.text[p.pos]
    p.pos += 1
    let e1 = e0
    eval_parse_factor(p)
    let e2 = p.node
    e0 = eval_make(
      if c == 42 { EvalMul } else { EvalDiv },
      1.0,
      e1,
      Some(e2),
    )
  }
  p.node = e0
}

///|
/// `parse_subexpr`.
fn eval_parse_subexpr(p : EvalParser) -> Unit raise EvalError {
  eval_parse_term(p)
  let mut e0 = p.node
  while p.pos < p.text.length() && (p.text[p.pos] == 43 || p.text[p.pos] == 45) {
    let e1 = e0
    eval_parse_term(p)
    let e2 = p.node
    e0 = eval_make(EvalAdd, 1.0, e1, Some(e2))
  }
  p.node = e0
}

///|
/// `parse_expr`.
fn eval_parse_expr(p : EvalParser) -> Unit raise EvalError {
  if p.stack_index <= 0 {
    raise EvalError("Expression too deep")
  }
  p.stack_index -= 1
  eval_parse_subexpr(p)
  let mut e0 = p.node
  while p.pos < p.text.length() && p.text[p.pos] == 59 {
    p.pos += 1
    let e1 = e0
    eval_parse_subexpr(p)
    let e2 = p.node
    e0 = eval_make(EvalLast, 1.0, e1, Some(e2))
  }
  p.stack_index += 1
  p.node = e0
}

///|
fn eval_verify(e : AvExpr?) -> Bool {
  match e {
    None => false
    Some(e) =>
      match e.kind {
        EvalValue | EvalConst => true
        EvalFunc0 |
        EvalFunc1 |
        EvalSquish |
        EvalLd |
        EvalGauss |
        EvalIsnan |
        EvalIsinf |
        EvalFloor |
        EvalCeil |
        EvalTrunc |
        EvalRound |
        EvalSqrt |
        EvalNot |
        EvalRandom |
        EvalSgn =>
          eval_verify(e.param[0]) && e.param[1] is None
        EvalPrint =>
          eval_verify(e.param[0]) &&
          (e.param[1] is None || eval_verify(e.param[1]))
        EvalIf |
        EvalIfnot |
        EvalTaylor =>
          eval_verify(e.param[0]) &&
          eval_verify(e.param[1]) &&
          (e.param[2] is None || eval_verify(e.param[2]))
        EvalBetween | EvalClip | EvalLerp | EvalRandomi =>
          eval_verify(e.param[0]) &&
          eval_verify(e.param[1]) &&
          eval_verify(e.param[2])
        _ =>
          eval_verify(e.param[0]) &&
          eval_verify(e.param[1]) &&
          e.param[2] is None
      }
  }
}

///|
/// `av_expr_parse`: `const_names` name `eval`'s `const_values`, and
/// `func1_names` / `func2_names` name the callbacks of `eval`. Whitespace
/// is not significant. The error is upstream's message.
pub fn av_expr_parse(
  s : String,
  const_names~ : Array[String] = [],
  func1_names~ : Array[String] = [],
  func2_names~ : Array[String] = [],
) -> Result[AvExpr, String] {
  let source = s.to_array()
  let stripped : Array[Int] = []
  for i in 0..<source.length() {
    let c = source[i].to_int()
    if !eval_is_space(c) {
      stripped.push(c)
    }
  }
  let p : EvalParser = {
    text: stripped,
    pos: 0,
    stack_index: 100,
    const_names,
    func1_names,
    func2_names,
    signs: [],
    node: eval_node(EvalValue, 0.0),
  }
  let e = try {
    eval_parse_expr(p)
    p.node
  } catch {
    EvalError(message) => return Err(message)
  }
  if p.pos < p.text.length() {
    return Err(
      "Invalid chars '\{eval_slice(p.text, p.pos, p.text.length())}' at the end of expression '\{s}'",
    )
  }
  if !eval_verify(Some(e)) {
    return Err("Invalid expression")
  }
  e.vars = Array::make(EVAL_VARS, 0.0)
  e.prng = Array::makei(EVAL_VARS, _ => {
    a: 0UL,
    b: 0UL,
    c: 0UL,
    counter: 0UL,
  })
  Ok(e)
}

///|
priv struct EvalCtx {
  const_values : Array[Double]
  vars : Array[Double]
  prng : Array[Sfc64]
  printed : Array[Double]
  func1 : (Int32, Double) -> Double
  func2 : (Int32, Double, Double) -> Double
  time : () -> Double
}

///|
/// `av_clip` on the integer a double converts to.
fn eval_clip_index(x : Double, low : Int, high : Int) -> Int {
  let a = if x >= -2147483648.0 && x <= 2147483647.0 {
    x.to_int()
  } else {
    -2147483648
  }
  if a < low {
    low
  } else if a > high {
    high
  } else {
    a
  }
}

///|
/// The `int64_t` an x86-64 build makes of a double.
fn eval_to_i64(x : Double) -> Int64 {
  if x >= -9223372036854775808.0 && x < 9223372036854775808.0 {
    x.to_int64()
  } else {
    -9223372036854775808L
  }
}

///|
/// `cosh` of the reference platform's C library.
fn eval_cosh(x : Double) -> Double {
  if x == 0.0 {
    return 1.0
  }
  let e = av_exp(x)
  0.5 * (e + 1.0 / e)
}

///|
/// C `round`: half away from zero.
fn eval_round_half_away(x : Double) -> Double {
  if x.is_nan() || x.is_inf() || x.abs() >= 4503599627370496.0 {
    return x
  }
  if x < 0.0 {
    return -eval_round_half_away(-x)
  }
  let f = x.floor()
  if x - f >= 0.5 {
    f + 1.0
  } else {
    f
  }
}

///|
fn eval_expr(ctx : EvalCtx, e : AvExpr) -> Double {
  let v = e.value
  match e.kind {
    EvalValue => v
    EvalConst => v * ctx.const_values[e.const_index]
    EvalFunc0 => {
      let x = eval_expr(ctx, e.param[0].unwrap())
      v *
      (match e.func0 {
        EvalSinh => av_sinh(x)
        EvalCosh => eval_cosh(x)
        EvalTanh => av_tanh(x)
        EvalSin => av_sin(x)
        EvalCos => av_cos(x)
        EvalTan => av_tan(x)
        EvalAtan => av_atan(x)
        EvalAsin => av_asin(x)
        EvalAcos => av_acos(x)
        EvalExp => av_exp(x)
        EvalLog => av_log(x)
        EvalAbs => x.abs()
        EvalTime => (ctx.time)()
      })
    }
    EvalFunc1 =>
      v *
      (ctx.func1)(
        e.const_index,
        eval_expr(ctx, e.param[0].unwrap()),
      )
    EvalFunc2 =>
      v *
      (ctx.func2)(
        e.const_index,
        eval_expr(ctx, e.param[0].unwrap()),
        eval_expr(ctx, e.param[1].unwrap()),
      )
    EvalSquish => v / (1.0 + av_exp(4.0 * eval_expr(ctx, e.param[0].unwrap())))
    EvalGauss => {
      let d = eval_expr(ctx, e.param[0].unwrap())
      v * av_exp(-d * d / 2.0) / (2.0 * 3.141592653589793).sqrt()
    }
    EvalLd => ctx.vars[eval_clip_index(eval_expr(ctx, e.param[0].unwrap()), 0, EVAL_VARS - 1)]
    EvalIsnan => v * (if eval_expr(ctx, e.param[0].unwrap()).is_nan() { 1.0 } else { 0.0 })
    EvalIsinf => v * (if eval_expr(ctx, e.param[0].unwrap()).is_inf() { 1.0 } else { 0.0 })
    EvalFloor => v * eval_expr(ctx, e.param[0].unwrap()).floor()
    EvalCeil => v * eval_expr(ctx, e.param[0].unwrap()).ceil()
    EvalTrunc => v * eval_expr(ctx, e.param[0].unwrap()).trunc()
    EvalRound => v * eval_round_half_away(eval_expr(ctx, e.param[0].unwrap()))
    EvalSgn => {
      let x = eval_expr(ctx, e.param[0].unwrap())
      v * (if x > 0.0 { 1.0 } else if x < 0.0 { -1.0 } else { 0.0 })
    }
    EvalSqrt => v * eval_expr(ctx, e.param[0].unwrap()).sqrt()
    EvalNot => v * (if eval_expr(ctx, e.param[0].unwrap()) == 0.0 { 1.0 } else { 0.0 })
    EvalIf =>
      if eval_expr(ctx, e.param[0].unwrap()) != 0.0 {
        v * eval_expr(ctx, e.param[1].unwrap())
      } else if e.param[2] is Some(_) {
        v * eval_expr(ctx, e.param[2].unwrap())
      } else {
        v * 0.0
      }
    EvalIfnot =>
      if eval_expr(ctx, e.param[0].unwrap()) == 0.0 {
        v * eval_expr(ctx, e.param[1].unwrap())
      } else if e.param[2] is Some(_) {
        v * eval_expr(ctx, e.param[2].unwrap())
      } else {
        v * 0.0
      }
    EvalClip => {
      let x = eval_expr(ctx, e.param[0].unwrap())
      let low = eval_expr(ctx, e.param[1].unwrap())
      let high = eval_expr(ctx, e.param[2].unwrap())
      if low.is_nan() || high.is_nan() || x.is_nan() || low > high {
        eval_nan()
      } else if x < low {
        v * low
      } else if x > high {
        v * high
      } else {
        v * x
      }
    }
    EvalBetween => {
      let d = eval_expr(ctx, e.param[0].unwrap())
      v *
      (if d >= eval_expr(ctx, e.param[1].unwrap()) &&
        d <= eval_expr(ctx, e.param[2].unwrap()) {
        1.0
      } else {
        0.0
      })
    }
    EvalLerp => {
      let v0 = eval_expr(ctx, e.param[0].unwrap())
      let v1 = eval_expr(ctx, e.param[1].unwrap())
      let f = eval_expr(ctx, e.param[2].unwrap())
      v * (v0 + (v1 - v0) * f)
    }
    EvalPrint => {
      let x = eval_expr(ctx, e.param[0].unwrap())
      if e.param[1] is Some(level) {
        ignore(eval_clip_index(eval_expr(ctx, level), -2147483648, 2147483647))
      }
      ctx.printed.push(x)
      v * x
    }
    EvalRandom | EvalRandomi => {
      let mut low = 0.0
      let mut high = 0.0
      if e.kind is EvalRandomi {
        low = eval_expr(ctx, e.param[1].unwrap())
        high = eval_expr(ctx, e.param[2].unwrap())
      }
      let idx = eval_clip_index(eval_expr(ctx, e.param[0].unwrap()), 0, EVAL_VARS - 1)
      let s = ctx.prng[idx]
      if s.counter == 0UL {
        let seed = if ctx.vars[idx].is_nan() { 0.0 } else { ctx.vars[idx] }
        let bits = eval_to_i64(seed).reinterpret_as_uint64()
        ctx.prng[idx] = Sfc64::init(bits, bits, bits, 12)
      }
      let r = ctx.prng[idx].get()
      ctx.vars[idx] = r.to_double()
      if e.kind is EvalRandom {
        r.to_double() * (1.0 / EVAL_UINT64_MAX)
      } else {
        low + (high - low) * r.to_double() / EVAL_UINT64_MAX
      }
    }
    EvalWhile => {
      let mut d = eval_nan()
      while eval_expr(ctx, e.param[0].unwrap()) != 0.0 {
        d = eval_expr(ctx, e.param[1].unwrap())
      }
      d
    }
    EvalTaylor => {
      let mut t = 1.0
      let mut d = 0.0
      let x = eval_expr(ctx, e.param[1].unwrap())
      let id = match e.param[2] {
        Some(term) => eval_clip_index(eval_expr(ctx, term), 0, EVAL_VARS - 1)
        None => 0
      }
      let var0 = ctx.vars[id]
      for i in 0..<1000 {
        let ld = d
        ctx.vars[id] = i.to_double()
        let value = eval_expr(ctx, e.param[0].unwrap())
        d += t * value
        if ld == d && value != 0.0 {
          break
        }
        t *= x / (i + 1).to_double()
      }
      ctx.vars[id] = var0
      d
    }
    EvalRoot => {
      let mut low = -1.0
      let mut high = -1.0
      let mut low_v = -1.7976931348623157e308
      let mut high_v = 1.7976931348623157e308
      let var0 = ctx.vars[0]
      let x_max = eval_expr(ctx, e.param[1].unwrap())
      for i in -1..<1024 {
        if i < 255 {
          ctx.vars[0] = eval_reverse[i & 255].to_double() * x_max / 255.0
        } else {
          ctx.vars[0] = x_max * av_pow(0.9, (i - 255).to_double())
          if (i & 1) != 0 {
            ctx.vars[0] *= -1.0
          }
          if (i & 2) != 0 {
            ctx.vars[0] += low
          } else {
            ctx.vars[0] += high
          }
        }
        let value = eval_expr(ctx, e.param[0].unwrap())
        if value <= 0.0 && value > low_v {
          low = ctx.vars[0]
          low_v = value
        }
        if value >= 0.0 && value < high_v {
          high = ctx.vars[0]
          high_v = value
        }
        if low >= 0.0 && high >= 0.0 {
          for _ in 0..<1000 {
            ctx.vars[0] = (low + high) * 0.5
            if low == ctx.vars[0] || high == ctx.vars[0] {
              break
            }
            let value = eval_expr(ctx, e.param[0].unwrap())
            if value <= 0.0 {
              low = ctx.vars[0]
            }
            if value >= 0.0 {
              high = ctx.vars[0]
            }
            if value.is_nan() {
              low = value
              high = value
              break
            }
          }
          break
        }
      }
      ctx.vars[0] = var0
      if -low_v < high_v {
        low
      } else {
        high
      }
    }
    EvalSt => {
      let d = eval_expr(ctx, e.param[0].unwrap())
      let d2 = eval_expr(ctx, e.param[1].unwrap())
      let index = eval_clip_index(d, 0, EVAL_VARS - 1)
      ctx.prng[index].counter = 0UL
      ctx.vars[index] = d2
      v * d2
    }
    _ => {
      let d = eval_expr(ctx, e.param[0].unwrap())
      let d2 = eval_expr(ctx, e.param[1].unwrap())
      match e.kind {
        EvalMod => v * (d - (if d2 != 0.0 { d / d2 } else { d * 1.0 / 0.0 }).floor() * d2)
        EvalGcd => v * av_gcd(eval_to_i64(d), eval_to_i64(d2)).to_double()
        EvalMax => v * (if d > d2 { d } else { d2 })
        EvalMin => v * (if d < d2 { d } else { d2 })
        EvalEq => v * (if d == d2 { 1.0 } else { 0.0 })
        EvalGt => v * (if d > d2 { 1.0 } else { 0.0 })
        EvalGte => v * (if d >= d2 { 1.0 } else { 0.0 })
        EvalLt => v * (if d < d2 { 1.0 } else { 0.0 })
        EvalLte => v * (if d <= d2 { 1.0 } else { 0.0 })
        EvalPow => v * av_pow(d, d2)
        EvalMul => v * (d * d2)
        EvalDiv => v * (if d2 != 0.0 { d / d2 } else { d * 1.0 / 0.0 })
        EvalAdd => v * (d + d2)
        EvalLast => v * d2
        EvalHypot => v * av_hypot(d, d2)
        EvalAtan2 => v * av_atan2(d, d2)
        EvalBitand | EvalBitor =>
          if d.is_nan() || d2.is_nan() {
            eval_nan()
          } else {
            let a = eval_to_i64(d)
            let b = eval_to_i64(d2)
            v *
            (if e.kind is EvalBitand {
              (a & b).to_double()
            } else {
              (a | b).to_double()
            })
          }
        _ => eval_nan()
      }
    }
  }
}

///|
/// `av_expr_eval`. `const_values` are the values of the names given to
/// `av_expr_parse`; `func1` and `func2` take the index of the matched
/// name. `print` collects its values in `printed` instead of logging,
/// and `time` is the caller's clock. The `st`/`ld` variables and the
/// `random` generators persist between calls, as upstream.
pub fn AvExpr::eval(
  self : AvExpr,
  const_values : Array[Double],
  func1~ : (Int32, Double) -> Double = fn(_index, x) { x },
  func2~ : (Int32, Double, Double) -> Double = fn(_index, x, _y) { x },
  time~ : () -> Double = fn() { 0.0 },
) -> Double {
  let ctx : EvalCtx = {
    const_values,
    vars: self.vars,
    prng: self.prng,
    printed: self.printed,
    func1,
    func2,
    time,
  }
  eval_expr(ctx, self)
}
