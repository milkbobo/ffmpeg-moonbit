// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), fftools/textformat/tf_ini.c,
// tf_flat.c and tf_compact.c (`compact` and `csv` share one formatter).
// Copyright (c) The FFmpeg developers
// Copyright (c) 2007-2010 Stefano Sabatini
// MoonBit port by the project contributors, 2026-12-26.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// `ini_print_section_header`: the `[a.b.N.c]` line of a plain section.
fn Fmt::ini_header(self : Fmt) -> Unit {
  let lv = self.level
  let id = self.sec[lv]
  let flags = section_flags(id)
  self.pbuf[lv] = ""
  if lv == 0 {
    self.out.write_string("# ffprobe output\n\n")
    return
  }
  if self.nb_item[lv - 1] > 0 {
    self.out.write_char('\n')
  }
  let mut buf = self.pbuf[lv - 1]
  if self.o.hierarchical || (flags & (SEC_ARRAY | SEC_WRAPPER)) == 0 {
    buf = buf +
      (if buf is "" { "" } else { "." }) +
      section_name(id)
    let pf = self.parent_flags()
    if (pf & SEC_ARRAY) != 0 {
      buf = buf + ".\{self.ordinal(id)}"
    }
  }
  self.pbuf[lv] = buf
  if (flags & (SEC_ARRAY | SEC_WRAPPER)) == 0 {
    self.out.write_string("[\{buf}]\n")
  }
}

///|
/// The ini formatter prints nothing at a section footer.
fn Fmt::ini_footer(_self : Fmt) -> Unit {
  ()
}

///|
/// `ini_print_str`.
fn Fmt::ini_print_str(self : Fmt, key : String, val : String) -> Unit {
  self.out.write_string(
    "\{probe_ini_escape(key)}=\{probe_ini_escape(val)}\n",
  )
}

///|
/// `ini_print_int`; keys are not escaped for integers, as upstream.
fn Fmt::ini_print_int(self : Fmt, key : String, val : Int64) -> Unit {
  self.out.write_string("\{key}=\{val}\n")
}

///|
/// `flat_print_section_header`: the `section.N.` key prefix.
fn Fmt::flat_header(self : Fmt) -> Unit {
  let lv = self.level
  let id = self.sec[lv]
  let flags = section_flags(id)
  let sep = self.o.sep_char
  self.pbuf[lv] = ""
  if lv == 0 {
    return
  }
  let mut buf = self.pbuf[lv - 1]
  if self.o.hierarchical || (flags & (SEC_ARRAY | SEC_WRAPPER)) == 0 {
    buf = buf + section_name(id) + sep.to_string()
    if (self.parent_flags() & SEC_ARRAY) != 0 {
      buf = buf + "\{self.ordinal(id)}\{sep}"
    }
  }
  self.pbuf[lv] = buf
}

///|
/// The flat formatter prints nothing at a section footer.
fn Fmt::flat_footer(_self : Fmt) -> Unit {
  ()
}

///|
/// `flat_print_str`.
fn Fmt::flat_print_str(self : Fmt, key : String, val : String) -> Unit {
  self.out.write_string(self.pbuf[self.level])
  self.out.write_string(
    "\{probe_flat_escape_key(key)}=\"\{probe_flat_escape_value(val)}\"\n",
  )
}

///|
/// `flat_print_int`; keys are not escaped for integers, as upstream.
fn Fmt::flat_print_int(self : Fmt, key : String, val : Int64) -> Unit {
  self.out.write_string("\{self.pbuf[self.level]}\{key}=\{val}\n")
}

///|
/// `compact_print_section_header`.
fn Fmt::compact_header(self : Fmt, type_name : String) -> Unit {
  let lv = self.level
  let id = self.sec[lv]
  let flags = section_flags(id)
  let pf = self.parent_flags()
  self.has_nested[lv] = false
  self.pbuf[lv] = ""
  if lv > 0 &&
    ((flags & SEC_HAS_TYPE) != 0 ||
      ((flags & SEC_ARRAY) == 0 && (pf & (SEC_WRAPPER | SEC_ARRAY)) == 0)) {
    // a section inside a plain section, or a typed array element: its
    // keys carry an `element:` or `element/type:` prefix, and it shares
    // its parent's item counter
    self.nested[lv] = true
    self.has_nested[lv - 1] = true
    let mut buf = self.pbuf[lv - 1] + section_element_name(id)
    if (flags & SEC_HAS_TYPE) != 0 {
      buf = buf + "/" + compact_type_name(type_name)
    }
    self.pbuf[lv] = buf + ":"
    self.nb_item[lv] = self.nb_item[lv - 1]
  } else {
    if lv > 0 && (pf & (SEC_WRAPPER | SEC_ARRAY)) == 0 && self.nb_item[lv - 1] > 0 {
      self.out.write_char(self.o.item_sep)
    }
    if self.o.print_section && (flags & (SEC_WRAPPER | SEC_ARRAY)) == 0 {
      self.out.write_string(section_name(id))
      self.out.write_char(self.o.item_sep)
    }
  }
}

///|
/// The section type of a typed element, lower-cased with every character
/// that is not a letter or a digit replaced by `_`.
fn compact_type_name(type_name : String) -> String {
  let out = StringBuilder()
  for c in type_name {
    let n = c.to_int()
    if (n >= 48 && n <= 57) || (n >= 65 && n <= 90) || (n >= 97 && n <= 122) {
      out.write_char(if n >= 65 && n <= 90 {
        (n + 32).to_char().unwrap()
      } else {
        c
      })
    } else {
      out.write_char('_')
    }
  }
  out.to_string()
}

///|
/// `compact_print_section_footer`: end the line of a top-level item.
/// `terminate_line` is only ever set upstream, so it is always on.
fn Fmt::compact_footer(self : Fmt) -> Unit {
  let flags = section_flags(self.sec[self.level])
  if !self.nested[self.level] && (flags & (SEC_WRAPPER | SEC_ARRAY)) == 0 {
    self.out.write_char('\n')
  }
}

///|
/// The compact formatter's `escape_str` for the selected escape mode.
fn Fmt::compact_escape(self : Fmt, val : String) -> String {
  match self.o.escape {
    "none" => val
    "csv" => probe_csv_escape(val, sep=self.o.item_sep)
    _ => probe_c_escape(val, sep=self.o.item_sep)
  }
}

///|
/// `compact_print_str`.
fn Fmt::compact_print_str(self : Fmt, key : String, val : String) -> Unit {
  if self.nb_item[self.level] > 0 {
    self.out.write_char(self.o.item_sep)
  }
  if !self.o.nokey {
    self.out.write_string("\{self.pbuf[self.level]}\{key}=")
  }
  self.out.write_string(self.compact_escape(val))
}

///|
/// `compact_print_int`.
fn Fmt::compact_print_int(self : Fmt, key : String, val : Int64) -> Unit {
  if self.nb_item[self.level] > 0 {
    self.out.write_char(self.o.item_sep)
  }
  if !self.o.nokey {
    self.out.write_string("\{self.pbuf[self.level]}\{key}=")
  }
  self.out.write_string("\{val}")
}
