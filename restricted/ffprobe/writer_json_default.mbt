// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), fftools/textformat/tf_json.c
// and tf_default.c.
// Copyright (c) The FFmpeg developers
// Copyright (c) 2007-2010 Stefano Sabatini
// MoonBit port by the project contributors, 2026-12-26.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
fn Fmt::json_sep(self : Fmt) -> String {
  if self.o.compact {
    ", "
  } else {
    ",\n"
  }
}

///|
/// json `item_start_end`: what follows an opening brace and precedes the
/// matching close.
fn Fmt::json_brace(self : Fmt) -> String {
  if self.o.compact {
    " "
  } else {
    "\n"
  }
}

///|
/// `JSON_INDENT`.
fn Fmt::json_indent(self : Fmt) -> Unit {
  for _ in 0..<(self.json_indent * 4) {
    self.out.write_char(' ')
  }
}

///|
/// `json_print_section_header`.
fn Fmt::json_header(self : Fmt) -> Unit {
  let lv = self.level
  let id = self.sec[lv]
  let flags = section_flags(id)
  if lv > 0 && self.nb_item[lv - 1] > 0 {
    self.out.write_string(",\n")
  }
  if (flags & SEC_WRAPPER) != 0 {
    self.out.write_string("{\n")
    self.json_indent = self.json_indent + 1
    return
  }
  let name = probe_json_escape(section_name(id))
  self.json_indent()
  self.json_indent = self.json_indent + 1
  let pf = self.parent_flags()
  if (flags & SEC_ARRAY) != 0 {
    self.out.write_string("\"\{name}\": [\n")
  } else if lv > 0 && (pf & SEC_ARRAY) == 0 {
    self.out.write_string("\"\{name}\": {\{self.json_brace()}")
  } else {
    self.out.write_string("{\{self.json_brace()}")
    // the "type" item lets a parser tell packets from frames
    if lv > 0 && (pf & SEC_NUMBERING_BY_TYPE) != 0 {
      if !self.o.compact {
        self.json_indent()
      }
      self.out.write_string("\"type\": \"\{name}\"")
      self.nb_item[lv] = self.nb_item[lv] + 1
    }
  }
}

///|
/// `json_print_section_footer`.
fn Fmt::json_footer(self : Fmt) -> Unit {
  let lv = self.level
  let flags = section_flags(self.sec[lv])
  if lv == 0 {
    self.json_indent = self.json_indent - 1
    self.out.write_string("\n}\n")
  } else if (flags & SEC_ARRAY) != 0 {
    self.out.write_char('\n')
    self.json_indent = self.json_indent - 1
    self.json_indent()
    self.out.write_char(']')
  } else {
    self.out.write_string(self.json_brace())
    self.json_indent = self.json_indent - 1
    if !self.o.compact {
      self.json_indent()
    }
    self.out.write_char('}')
  }
}

///|
/// `json_print_str`.
fn Fmt::json_print_str(self : Fmt, key : String, val : String) -> Unit {
  let lv = self.level
  if self.nb_item[lv] > 0 ||
    (lv > 0 && (self.parent_flags() & SEC_NUMBERING_BY_TYPE) != 0) {
    self.out.write_string(self.json_sep())
  }
  if !self.o.compact {
    self.json_indent()
  }
  self.out.write_string(
    "\"\{probe_json_escape(key)}\": \"\{probe_json_escape(val)}\"",
  )
}

///|
/// `json_print_int`.
fn Fmt::json_print_int(self : Fmt, key : String, val : Int64) -> Unit {
  let lv = self.level
  if self.nb_item[lv] > 0 ||
    (lv > 0 && (self.parent_flags() & SEC_NUMBERING_BY_TYPE) != 0) {
    self.out.write_string(self.json_sep())
  }
  if !self.o.compact {
    self.json_indent()
  }
  self.out.write_string("\"\{probe_json_escape(key)}\": \{val}")
}

///|
/// `default_print_section_header`. A section inside a plain (non-wrapper,
/// non-array) section is nested: it prints no bracket line and its keys
/// carry an `ELEMENT:` prefix.
fn Fmt::default_header(self : Fmt) -> Unit {
  let lv = self.level
  let id = self.sec[lv]
  let flags = section_flags(id)
  let pf = self.parent_flags()
  self.pbuf[lv] = ""
  if lv > 0 && (pf & (SEC_WRAPPER | SEC_ARRAY)) == 0 {
    self.nested[lv] = true
    self.pbuf[lv] =
      "\{self.pbuf[lv - 1]}\{probe_upcase(section_element_name(id))}:"
  }
  if self.o.noprint_wrappers || self.nested[lv] {
    return
  }
  if (flags & (SEC_WRAPPER | SEC_ARRAY)) == 0 {
    self.out.write_string("[\{probe_upcase(section_name(id))}]\n")
  }
}

///|
/// `default_print_section_footer`.
fn Fmt::default_footer(self : Fmt) -> Unit {
  let flags = section_flags(self.sec[self.level])
  if self.o.noprint_wrappers || self.nested[self.level] {
    return
  }
  if (flags & (SEC_WRAPPER | SEC_ARRAY)) == 0 {
    self.out.write_string("[/\{probe_upcase(section_name(self.sec[self.level]))}]\n")
  }
}

///|
/// `default_print_str`.
fn Fmt::default_print_str(self : Fmt, key : String, val : String) -> Unit {
  if !self.o.nokey {
    self.out.write_string("\{self.pbuf[self.level]}\{key}=")
  }
  self.out.write_string("\{val}\n")
}

///|
/// `default_print_int`.
fn Fmt::default_print_int(self : Fmt, key : String, val : Int64) -> Unit {
  if !self.o.nokey {
    self.out.write_string("\{self.pbuf[self.level]}\{key}=")
  }
  self.out.write_string("\{val}\n")
}
