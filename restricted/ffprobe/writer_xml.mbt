// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), fftools/textformat/tf_xml.c.
// Copyright (c) The FFmpeg developers
// Copyright (c) 2007-2010 Stefano Sabatini
// MoonBit port by the project contributors, 2026-12-26.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// `XML_INDENT`.
fn Fmt::xml_indent(self : Fmt) -> Unit {
  for _ in 0..<(self.indent * 4) {
    self.out.write_char(' ')
  }
}

///|
/// `xml_print_section_header`. A plain section opens as `<name ` and its
/// fields follow as attributes until the first nested section or the close.
fn Fmt::xml_header(self : Fmt, type_name : String) -> Unit {
  let lv = self.level
  let id = self.sec[lv]
  let flags = section_flags(id)
  if lv == 0 {
    let qual = if self.o.fully_qualified {
      " xmlns:xsi=\"http://www.w3.org/2001/XMLSchema-instance\" xmlns:ffprobe=\"http://www.ffmpeg.org/schema/ffprobe\" xsi:schemaLocation=\"http://www.ffmpeg.org/schema/ffprobe ffprobe.xsd\""
    } else {
      ""
    }
    self.out.write_string("<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n")
    self.out.write_string(
      "<\{if self.o.fully_qualified { "ffprobe:" } else { "" }}ffprobe\{qual}>\n",
    )
    return
  }
  if self.within_tag {
    self.within_tag = false
    self.out.write_string(">\n")
  }
  if (self.parent_flags() & SEC_WRAPPER) != 0 && lv > 0 && self.nb_item[lv - 1] > 0 {
    self.out.write_char('\n')
  }
  self.indent = self.indent + 1
  if (flags & (SEC_ARRAY | SEC_VARIABLE_FIELDS)) != 0 {
    self.xml_indent()
    self.out.write_string("<\{section_name(id)}")
    if (flags & SEC_HAS_TYPE) != 0 {
      self.out.write_string(" type=\"\{probe_xml_escape(type_name)}\"")
    }
    self.out.write_string(">\n")
  } else {
    self.xml_indent()
    self.out.write_string("<\{section_name(id)} ")
    self.within_tag = true
  }
}

///|
/// `xml_print_section_footer`.
fn Fmt::xml_footer(self : Fmt) -> Unit {
  if self.level == 0 {
    self.out.write_string(
      "</\{if self.o.fully_qualified { "ffprobe:" } else { "" }}ffprobe>\n",
    )
  } else if self.within_tag {
    self.within_tag = false
    self.out.write_string("/>\n")
    self.indent = self.indent - 1
  } else {
    self.xml_indent()
    self.out.write_string("</\{section_name(self.sec[self.level])}>\n")
    self.indent = self.indent - 1
  }
}

///|
/// `xml_print_value`: a variable-field section prints `<element key="k"
/// value="v"/>` children; a plain section prints attributes.
fn Fmt::xml_value(self : Fmt, key : String, is_int : Bool, num : Int64, str : String) -> Unit {
  let lv = self.level
  let id = self.sec[lv]
  if (section_flags(id) & SEC_VARIABLE_FIELDS) != 0 {
    self.indent = self.indent + 1
    self.xml_indent()
    self.out.write_string(
      "<\{section_element_name(id)} key=\"\{probe_xml_escape(key)}\"",
    )
    if is_int {
      self.out.write_string(" value=\"\{num}\"/>\n")
    } else {
      self.out.write_string(" value=\"\{probe_xml_escape(str)}\"/>\n")
    }
    self.indent = self.indent - 1
  } else {
    if self.nb_item[lv] > 0 {
      self.out.write_char(' ')
    }
    if is_int {
      self.out.write_string("\{key}=\"\{num}\"")
    } else {
      self.out.write_string("\{key}=\"\{probe_xml_escape(str)}\"")
    }
  }
}

///|
/// `xml_print_str`.
fn Fmt::xml_print_str(self : Fmt, key : String, val : String) -> Unit {
  self.xml_value(key, false, 0L, val)
}

///|
/// `xml_print_int`.
fn Fmt::xml_print_int(self : Fmt, key : String, val : Int64) -> Unit {
  self.xml_value(key, true, val, "")
}
