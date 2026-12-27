// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), fftools/textformat/
// avtextformat.c (`avtext_print_section_header`, `avtext_print_section_footer`,
// `avtext_print_string`, `avtext_print_integer`).
// Copyright (c) The FFmpeg developers
// Copyright (c) 2007-2010 Stefano Sabatini
// MoonBit port by the project contributors, 2026-12-26: the tree walk every
// formatter shares. A section header pushes a level with its item counters
// cleared, a footer pops it and counts the item in the parent; a field is
// printed only when its key was selected, and an optional value only by the
// formatters that print optional fields.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// Render a report. `items` are the top-level sections in print order;
/// `args` is the option string after the `=` in `-of name=args`. With
/// `prune` on, the tree is first cut down to what `selector` shows and only
/// the selected keys are printed; a report built without `-show_entries`
/// renders whole.
pub fn probe_render(
  items : Array[ProbeNode],
  format~ : ProbeFormat,
  args~ : String = "",
  selector~ : ProbeSelector = ProbeSelector::new(),
  prune~ : Bool = true,
) -> Result[String, String] {
  let opts = probe_format_options(format)
  match opts.apply(args, format~) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let f = Fmt::new(format, opts, selector)
  f.filter = prune
  f.header(ProbeNode::new(Root))
  for node in (if prune { probe_prune(items, selector~) } else { items }) {
    f.walk(node)
  }
  f.footer()
  Ok(f.out.to_string())
}

const PROBE_MAX_LEVELS = 8

///|
/// One formatter run: the output, the section stack and the item counters
/// `avtext_print_section_*` maintains, plus the state the individual
/// formatters keep.
priv struct Fmt {
  kind : ProbeFormat
  o : ProbeRenderOptions
  sel : ProbeSelector
  /// whether only the keys `sel` selects are printed
  mut filter : Bool
  out : StringBuilder
  /// The current section level, -1 before the root header.
  mut level : Int
  /// `section[level]`.
  sec : Array[Section]
  /// `nb_item[level]`: items printed in the section, or inherited from the
  /// parent for a nested section of the compact formatter.
  nb_item : Array[Int]
  /// `nb_item_type[level - 1][id]`: items of section `id` closed in it.
  nb_type : Array[Map[Section, Int]]
  /// `section_pbuf[level]`: the key prefix formatters build per section.
  pbuf : Array[String]
  /// `nested_section[level]` (default, compact); never cleared, as upstream.
  nested : Array[Bool]
  /// `has_nested_elems[level]` (compact).
  has_nested : Array[Bool]
  /// json `indent_level`.
  mut json_indent : Int
  /// xml `indent_level` and `within_tag`.
  mut indent : Int
  mut within_tag : Bool
}

///|
fn Fmt::new(
  kind : ProbeFormat,
  o : ProbeRenderOptions,
  sel : ProbeSelector,
) -> Fmt {
  let n = PROBE_MAX_LEVELS + 1
  {
    kind,
    o,
    sel,
    filter: true,
    out: StringBuilder(),
    level: -1,
    sec: Array::makei(n, fn(_) { Root }),
    nb_item: Array::makei(n, fn(_) { 0 }),
    nb_type: Array::makei(n, fn(_) { Map([]) }),
    pbuf: Array::makei(n, fn(_) { "" }),
    nested: Array::makei(n, fn(_) { false }),
    has_nested: Array::makei(n, fn(_) { false }),
    json_indent: 0,
    indent: 0,
    within_tag: false,
  }
}

///|
/// The flags of the section containing the current one, 0 at the root.
fn Fmt::parent_flags(self : Fmt) -> Int {
  if self.level > 0 {
    section_flags(self.sec[self.level - 1])
  } else {
    0
  }
}

///|
/// `n` for a numbered section: the parent's count of this section type
/// when the parent numbers by type, else its item count.
fn Fmt::ordinal(self : Fmt, id : Section) -> Int {
  let lv = self.level - 1
  if (self.parent_flags() & SEC_NUMBERING_BY_TYPE) != 0 {
    self.nb_type[lv].get(id).unwrap_or(0)
  } else {
    self.nb_item[lv]
  }
}

///|
/// `avtext_print_section_header`: push the level, then the formatter's hook.
fn Fmt::header(self : Fmt, node : ProbeNode) -> Unit {
  self.level = self.level + 1
  let lv = self.level
  self.sec[lv] = node.section
  self.nb_item[lv] = 0
  self.nb_type[lv] = Map([])
  match self.kind {
    Default => self.default_header()
    Ini => self.ini_header()
    Flat => self.flat_header()
    Compact | Csv => self.compact_header(node.type_name)
    Json => self.json_header()
    Xml => self.xml_header(node.type_name)
  }
}

///|
/// `avtext_print_section_footer`: count the item in the parent, run the
/// formatter's hook, pop the level.
fn Fmt::footer(self : Fmt) -> Unit {
  if self.level > 0 {
    let id = self.sec[self.level]
    let plv = self.level - 1
    self.nb_item[plv] = self.nb_item[plv] + 1
    let counts = self.nb_type[plv]
    counts[id] = counts.get(id).unwrap_or(0) + 1
  }
  match self.kind {
    Default => self.default_footer()
    Ini => self.ini_footer()
    Flat => self.flat_footer()
    Compact | Csv => self.compact_footer()
    Json => self.json_footer()
    Xml => self.xml_footer()
  }
  self.level = self.level - 1
}

///|
/// Print one field when its key is selected. Optional values go only to
/// the formatters that support optional fields.
fn Fmt::value(self : Fmt, key : String, v : ProbeValue) -> Unit {
  let id = self.sec[self.level]
  if self.filter && !self.sel.key_selected(id, key) {
    return
  }
  match v {
    Int(n) => self.print_int(key, n)
    Str(s) => self.print_str(key, s)
    NA(s) => if self.supports_optional() {
      self.print_str(key, s)
    }
  }
}

///|
/// `AV_TEXTFORMAT_FLAG_SUPPORTS_OPTIONAL_FIELDS`.
fn Fmt::supports_optional(self : Fmt) -> Bool {
  match self.kind {
    Json | Xml => false
    _ => true
  }
}

///|
/// `avtext_print_string` after the selection checks.
fn Fmt::print_str(self : Fmt, key : String, val : String) -> Unit {
  match self.kind {
    Default => self.default_print_str(key, val)
    Ini => self.ini_print_str(key, val)
    Flat => self.flat_print_str(key, val)
    Compact | Csv => self.compact_print_str(key, val)
    Json => self.json_print_str(key, val)
    Xml => self.xml_print_str(key, val)
  }
  self.nb_item[self.level] = self.nb_item[self.level] + 1
}

///|
/// `avtext_print_integer` after the selection checks.
fn Fmt::print_int(self : Fmt, key : String, val : Int64) -> Unit {
  match self.kind {
    Default => self.default_print_int(key, val)
    Ini => self.ini_print_int(key, val)
    Flat => self.flat_print_int(key, val)
    Compact | Csv => self.compact_print_int(key, val)
    Json => self.json_print_int(key, val)
    Xml => self.xml_print_int(key, val)
  }
  self.nb_item[self.level] = self.nb_item[self.level] + 1
}

///|
/// One section instance: header, fields, nested sections, footer.
fn Fmt::walk(self : Fmt, node : ProbeNode) -> Unit {
  self.header(node)
  for field in node.fields {
    self.value(field.0, field.1)
  }
  for child in node.items {
    self.walk(child)
  }
  self.footer()
}
