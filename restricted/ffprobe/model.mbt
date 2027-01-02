// The data a probe hands to the formatters: one tree of sections, each a
// list of key/value fields plus nested sections in print order.
//
// Copyright (c) 2026 the ffmpeg/moonbit contributors
// Licensed under LGPL-2.1-or-later. See LICENSE.md.

///|
/// One field value, already rendered the way ffprobe prints it.
pub(all) enum ProbeValue {
  /// An integer; formatters that key their fields print it unquoted.
  Int(Int64)
  /// A string.
  Str(String)
  /// An optional string. Formatters that support optional fields print it
  /// (ffprobe passes "N/A"); the JSON and XML formatters skip it.
  NA(String)
}

///|
/// One section instance: its fields and, in print order, the sections it
/// contains. `type_name` is the type of a section that has one (side data).
pub(all) struct ProbeNode {
  section : Section
  mut type_name : String
  fields : Array[(String, ProbeValue)]
  mut items : Array[ProbeNode]
}

///|
/// An empty node of the given section.
pub fn ProbeNode::new(section : Section) -> ProbeNode {
  { section, type_name: "", fields: [], items: [] }
}

///|
/// Add one field; `ProbeNode::str` and `ProbeNode::int` are the shorthands.
pub fn ProbeNode::add(self : ProbeNode, key : String, value : ProbeValue) -> Unit {
  self.fields.push((key, value))
}

///|
/// Add a string field.
pub fn ProbeNode::str(self : ProbeNode, key : String, value : String) -> Unit {
  self.fields.push((key, Str(value)))
}

///|
/// Add an integer field.
pub fn ProbeNode::int(self : ProbeNode, key : String, value : Int64) -> Unit {
  self.fields.push((key, Int(value)))
}

///|
/// Add an optional field (see `ProbeValue::NA`).
pub fn ProbeNode::na(self : ProbeNode, key : String, value : String) -> Unit {
  self.fields.push((key, NA(value)))
}

///|
/// Add a string field, or the optional value `unknown` when `value` is
/// empty (the way ffprobe prints an unset colour or sample format).
pub fn ProbeNode::na_or_str(self : ProbeNode, key : String, value : String) -> Unit {
  if value is "" {
    self.fields.push((key, NA("unknown")))
  } else {
    self.fields.push((key, Str(value)))
  }
}

///|
/// Append a nested section and return it so the caller can fill it in.
pub fn ProbeNode::sub(self : ProbeNode, child : ProbeNode) -> ProbeNode {
  self.items.push(child)
  child
}

///|
/// The constant the formatters print for `ProbeValue::NA`.
pub fn probe_na() -> String {
  "N/A"
}

///|
/// Render a `num`/`den` pair the way ffprobe's `print_q` does.
pub fn probe_rational(num : Int64, den : Int64, sep~ : Char) -> String {
  "\{num}\{sep}\{den}"
}

///|
/// Render a time in seconds the way `print_time` does: C `printf("%f")`
/// on the exact binary value, six decimals, ties to even. Large magnitudes
/// (beyond 2^31 seconds, where the integer path would overflow) fall back
/// to the shortest round-trip form; media timestamps never reach them.
pub fn probe_time(seconds : Double) -> String {
  let neg = seconds < 0.0 ||
    (seconds == 0.0 && (seconds.reinterpret_as_int64() >> 63) == 1L)
  let d = if neg { -seconds } else { seconds }
  if !(d < 2147483648.0) {
    let sign = if neg { "-" } else { "" }
    return sign + d.to_string()
  }
  let bits = d.reinterpret_as_int64()
  let exp = (bits >> 52) & 0x7FFL
  let (mant, e) = if exp == 0L {
    (bits & 0xFFFFFFFFFFFFFL, -1074)
  } else {
    ((bits & 0xFFFFFFFFFFFFFL) | (1L << 52), exp.to_int() - 1075)
  }
  // scaled = d * 10^6, rounded half to even.
  let scaled = if e >= 0 {
    (mant << e) * 1000000L
  } else {
    let s = -e
    if s <= 6 {
      (mant * 15625L) << (6 - s)
    } else {
      let t = s - 6
      if t >= 68 {
        0L
      } else if t >= 62 {
        // p = mant * 15625 as a 96-bit-ish pair (p_hi * 2^32 + p_lo)
        let p_lo = (mant & 0xFFFFFFFFL) * 15625L
        let p_hi = (mant >> 32) * 15625L + (p_lo >> 32)
        let p_low = p_lo & 0xFFFFFFFFL
        if t <= 63 {
          let shift = t - 32
          let q = p_hi >> shift
          let rem = ((p_hi & ((1L << shift) - 1L)) << 32) | p_low
          let half = 1L << (t - 1)
          if rem > half || (rem == half && (q & 1L) == 1L) {
            q + 1L
          } else {
            q
          }
        } else {
          let half_hi = 1L << (t - 33)
          if p_hi > half_hi || (p_hi == half_hi && p_low != 0L) {
            1L
          } else {
            0L
          }
        }
      } else {
        let (q, rem) = times_15625_shifted(mant, t)
        let half = if t == 0 { -1L } else { 1L << (t - 1) }
        if rem > half || (rem == half && (q & 1L) == 1L) {
          q + 1L
        } else {
          q
        }
      }
    }
  }
  let whole = scaled / 1000000L
  let frac = scaled % 1000000L
  let digits = (frac + 1000000L).to_string()
  let sign = if neg { "-" } else { "" }
  sign + whole.to_string() + "." + digits[1:].to_owned()
}

///|
/// `(mant * 5^6) >> t` exactly, with the remainder: the quotient rounded
/// down and `mant * 5^6` modulo `2^t`. The caller keeps `mant < 2^(37 + t)`,
/// so the product fits 64 bits for `t <= 12`; above that it is split in
/// halves that each stay well below 64 bits.
fn times_15625_shifted(mant : Int64, t : Int) -> (Int64, Int64) {
  if t <= 12 {
    let n = mant * 15625L
    (n >> t, n & ((1L << t) - 1L))
  } else {
    let low_bits = 12
    let hi = (mant >> low_bits) * 15625L
    let lo = (mant & ((1L << low_bits) - 1L)) * 15625L
    let u = t - low_bits
    (hi >> u, ((hi & ((1L << u) - 1L)) << low_bits) + lo)
  }
}
