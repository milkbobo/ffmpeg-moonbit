// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), fftools/textformat/ (the
// string escape functions of tf_json.c, tf_ini.c, tf_flat.c, tf_compact.c
// and tf_default.c) and libavutil/bprint.c (`av_escape`, XML mode).
// Copyright (c) The FFmpeg developers
// Copyright (c) 2007-2010 Stefano Sabatini
// MoonBit port by the project contributors, 2026-12-26.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// `json_escape_str`: `"` and `\`, the short control names, `\u00xx` for
/// the rest of the C0 range.
pub fn probe_json_escape(s : String) -> String {
  let out = StringBuilder()
  for c in s {
    match c {
      '"' => out.write_string("\\\"")
      '\\' => out.write_string("\\\\")
      '\u{08}' => out.write_string("\\b")
      '\u{0c}' => out.write_string("\\f")
      '\n' => out.write_string("\\n")
      '\r' => out.write_string("\\r")
      '\t' => out.write_string("\\t")
      _ =>
        if c.to_int() < 32 {
          out.write_string("\\u00\{hex2(c.to_int())}")
        } else {
          out.write_char(c)
        }
    }
  }
  out.to_string()
}

///|
/// `ini_escape_str`: the short escapes for `\b \f \n \r \t`, a backslash
/// before `\ # = :`, `\x00xx` for the other control characters.
pub fn probe_ini_escape(s : String) -> String {
  let out = StringBuilder()
  for c in s {
    match c {
      '\u{08}' => out.write_string("\\b")
      '\u{0c}' => out.write_string("\\f")
      '\n' => out.write_string("\\n")
      '\r' => out.write_string("\\r")
      '\t' => out.write_string("\\t")
      '\\' | '#' | '=' | ':' => {
        out.write_char('\\')
        out.write_char(c)
      }
      _ =>
        if c.to_int() < 32 {
          out.write_string("\\x00\{hex2(c.to_int())}")
        } else {
          out.write_char(c)
        }
    }
  }
  out.to_string()
}

///|
/// `flat_escape_key_str`: every character but ASCII letters and digits
/// becomes `_`.
pub fn probe_flat_escape_key(s : String) -> String {
  let out = StringBuilder()
  for c in s {
    let n = c.to_int()
    if (n >= 48 && n <= 57) ||
      (n >= 65 && n <= 90) ||
      (n >= 97 && n <= 122) {
      out.write_char(c)
    } else {
      out.write_char('_')
    }
  }
  out.to_string()
}

///|
/// `flat_escape_value_str`: `\n \r \\ " \` $`.
pub fn probe_flat_escape_value(s : String) -> String {
  let out = StringBuilder()
  for c in s {
    match c {
      '\n' => out.write_string("\\n")
      '\r' => out.write_string("\\r")
      '\\' => out.write_string("\\\\")
      '"' => out.write_string("\\\"")
      '`' => out.write_string("\\`")
      '$' => out.write_string("\\$")
      _ => out.write_char(c)
    }
  }
  out.to_string()
}

///|
/// `c_escape_str`: `\b \f \n \r \\`, and a backslash before the item
/// separator.
pub fn probe_c_escape(s : String, sep~ : Char) -> String {
  let out = StringBuilder()
  for c in s {
    match c {
      '\u{08}' => out.write_string("\\b")
      '\u{0c}' => out.write_string("\\f")
      '\n' => out.write_string("\\n")
      '\r' => out.write_string("\\r")
      '\\' => out.write_string("\\\\")
      _ => {
          if c == sep {
            out.write_char('\\')
          }
          out.write_char(c)
        }
    }
  }
  out.to_string()
}

///|
/// `csv_escape_str`: quote the whole string when it holds the separator,
/// a double quote or a line break; double the quotes inside.
pub fn probe_csv_escape(s : String, sep~ : Char) -> String {
  let quote = s.contains_char(sep) ||
    s.contains_char('"') ||
    s.contains_char('\n') ||
    s.contains_char('\r')
  let out = StringBuilder()
  if quote {
    out.write_char('"')
  }
  for c in s {
    if c == '"' {
      out.write_char('"')
    }
    out.write_char(c)
  }
  if quote {
    out.write_char('"')
  }
  out.to_string()
}

///|
/// `av_escape` in XML mode with `AV_ESCAPE_FLAG_XML_DOUBLE_QUOTES`.
pub fn probe_xml_escape(s : String) -> String {
  let out = StringBuilder()
  for c in s {
    match c {
      '&' => out.write_string("&amp;")
      '<' => out.write_string("&lt;")
      '>' => out.write_string("&gt;")
      '"' => out.write_string("&quot;")
      _ => out.write_char(c)
    }
  }
  out.to_string()
}

///|
/// `upcase_string`: ASCII upper case.
pub fn probe_upcase(s : String) -> String {
  let out = StringBuilder()
  for c in s {
    let n = c.to_int()
    out.write_char(
      if n >= 97 && n <= 122 {
        (n - 32).to_char().unwrap()
      } else {
        c
      },
    )
  }
  out.to_string()
}

///|
/// Two lower-case hex digits.
fn hex2(n : Int) -> String {
  "\{((n >> 4) & 15).to_string(radix=16)}\{(n & 15).to_string(radix=16)}"
}
