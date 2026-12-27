// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), fftools/textformat/
// avtextformat.c (`print_data_xxd`) and fftools/ffprobe.c (`opt_sections`,
// `print_section`): the hex dump `-show_data` prints and the section list.
// Copyright (c) 2007-2010 Stefano Sabatini
// MoonBit port by the project contributors, 2026-12-27.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including implied warranties of
// MERCHANTABILITY or FITNESS FOR A PURPOSE.

///|
/// Two lower-case hex digits of a byte.
fn probe_hex2(value : Int) -> String {
  let digits = value.to_string(radix=16)
  if digits.length() < 2 { "0\{digits}" } else { digits }
}

///|
/// `print_data_xxd`: 16 bytes per line as an eight-digit offset, hex pairs
/// and the printable characters; every line ends with a newline.
pub fn probe_data_dump(data : Bytes) -> String {
  let out = StringBuilder()
  out.write_char('\n')
  let n = data.length()
  let mut offset = 0
  while offset < n {
    let l = if n - offset < 16 { n - offset } else { 16 }
    let digits = offset.to_string(radix=16)
    out.write_string("00000000"[digits.length():].to_owned())
    out.write_string(digits)
    out.write_string(": ")
    for i = 0; i < l; i = i + 1 {
      out.write_string(probe_hex2(data[offset + i].to_int()))
      if i % 2 == 1 {
        out.write_char(' ')
      }
    }
    // the character column starts after the longest hex column
    for _ in 0..<(41 - 2 * l - l / 2) {
      out.write_char(' ')
    }
    for i = 0; i < l; i = i + 1 {
      let c = data[offset + i].to_int()
      if c >= 32 && c < 127 {
        out.write_char(c.to_char().unwrap())
      } else {
        out.write_char('.')
      }
    }
    out.write_char('\n')
    offset = offset + l
  }
  out.to_string()
}

///|
/// `-sections`: every section of the report tree, flag letters, name and
/// unique name, one indent per level.
pub fn probe_sections_list() -> String {
  let out = StringBuilder()
  for line in [
    "Sections:",
    "W... = Section is a wrapper (contains other sections, no local entries)",
    ".A.. = Section contains an array of elements of the same type",
    "..V. = Section may contain a variable number of fields with variable keys",
    "...T = Section contain a unique type",
    "FLAGS NAME/UNIQUE_NAME",
    "----",
  ] {
    out.write_string(line)
    out.write_char('\n')
  }
  probe_print_section(out, Root, 0)
  out.to_string()
}

///|
fn probe_print_section(out : StringBuilder, id : Section, level : Int) -> Unit {
  let flags = section_flags(id)
  out.write_char(if (flags & SEC_WRAPPER) != 0 { 'W' } else { '.' })
  out.write_char(if (flags & SEC_ARRAY) != 0 { 'A' } else { '.' })
  out.write_char(if (flags & SEC_VARIABLE_FIELDS) != 0 { 'V' } else { '.' })
  out.write_char(if (flags & SEC_HAS_TYPE) != 0 { 'T' } else { '.' })
  let width = if level * 4 < 1 { 1 } else { level * 4 }
  for _ in 0..<width {
    out.write_char(' ')
  }
  out.write_string("  ")
  out.write_string(section_name(id))
  let unique = section_unique_name(id)
  if unique != "" {
    out.write_string("/")
    out.write_string(unique)
  }
  out.write_char('\n')
  for child in section_children(id) {
    probe_print_section(out, child, level + 1)
  }
}
