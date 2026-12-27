// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), fftools/textformat/ (the
// formatter option tables of tf_default.c, tf_ini.c, tf_flat.c,
// tf_compact.c, tf_json.c and tf_xml.c).
// Copyright (c) The FFmpeg developers
// Copyright (c) 2007-2010 Stefano Sabatini
// MoonBit port by the project contributors, 2026-12-26: the `-of` formats
// and the options each one takes in `name=key=value` form.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// The seven ffprobe output formats (`-of`).
#derive(Debug, Eq)
pub(all) enum ProbeFormat {
  Default
  Compact
  Csv
  Flat
  Ini
  Json
  Xml
}

///|
/// The options a `-of name=key=value:key=value` spec can set. The defaults
/// are ffprobe's; `probe_format_options` applies the per-format ones.
pub(all) struct ProbeRenderOptions {
  /// `nokey` / `nk`: print values without their keys.
  mut nokey : Bool
  /// `noprint_wrappers` / `nw` (default): skip the `[SECTION]` lines.
  mut noprint_wrappers : Bool
  /// `item_sep` / `s` (compact, csv).
  mut item_sep : Char
  /// `sep_char` / `s` (flat).
  mut sep_char : Char
  /// `hierarchical` / `h` (flat, ini).
  mut hierarchical : Bool
  /// `escape` / `e` (compact, csv): `"csv"`, `"c"` or `"none"`.
  mut escape : String
  /// `print_section` / `p` (compact, csv).
  mut print_section : Bool
  /// `compact` / `c` (json).
  mut compact : Bool
  /// `fully_qualified` / `q` (xml).
  mut fully_qualified : Bool
}

///|
/// The per-format defaults of the formatter options.
pub fn probe_format_options(format : ProbeFormat) -> ProbeRenderOptions {
  {
    nokey: format == Csv,
    noprint_wrappers: false,
    item_sep: if format == Csv { ',' } else { '|' },
    sep_char: '.',
    hierarchical: true,
    escape: if format == Compact { "c" } else { "csv" },
    print_section: true,
    compact: false,
    fully_qualified: false,
  }
}

///|
/// Resolve a `-of` format name.
pub fn probe_format_by_name(name : String) -> Result[ProbeFormat, String] {
  match name {
    "default" => Ok(Default)
    "compact" => Ok(Compact)
    "csv" => Ok(Csv)
    "flat" => Ok(Flat)
    "ini" => Ok(Ini)
    "json" => Ok(Json)
    "xml" => Ok(Xml)
    other => Err("Unknown output format with name '\{other}'")
  }
}

///|
/// Split a `-of` argument into the format name and the option string after
/// its `=` (empty when there is none).
pub fn probe_parse_output_format(
  spec : String,
) -> Result[(ProbeFormat, String), String] {
  let (name, args) = match spec.split_once("=") {
    Some((k, v)) => (k.to_owned(), v.to_owned())
    None => (spec, "")
  }
  match probe_format_by_name(name) {
    Ok(format) => Ok((format, args))
    Err(e) => Err(e)
  }
}

///|
/// Apply a `key=value:key=value` option string (`av_dict_parse_string`
/// with `=` and `:`: a pair without `=` cannot be parsed). Each option
/// belongs to the formatters upstream registers it for; elsewhere it
/// cannot be set. The error names the first bad pair.
pub fn ProbeRenderOptions::apply(
  self : ProbeRenderOptions,
  args : String,
  format~ : ProbeFormat,
) -> Result[Unit, String] {
  for part in args.split(":") {
    let pair = part.to_owned()
    if pair is "" {
      continue
    }
    let (name, value) = match pair.split_once("=") {
      Some((k, v)) => (k.to_owned(), v.to_owned())
      None =>
        return Err(
          "Failed to parse option string '\{args}' provided to textformat context",
        )
    }
    match self.apply_one(name, value, format~) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  Ok(())
}

///|
/// One `key=value` pair of a formatter option string.
fn ProbeRenderOptions::apply_one(
  self : ProbeRenderOptions,
  name : String,
  value : String,
  format~ : ProbeFormat,
) -> Result[Unit, String] {
  let unset = "Failed to set option '\{name}' with value '\{value}' provided to textformat context"
  if format is (Default | Compact | Csv) && name is ("nokey" | "nk") {
    match parse_bool(name, value) {
      Ok(b) => self.nokey = b
      Err(e) => return Err("\{e}\n\{unset}")
    }
  } else if format is Default && name is ("noprint_wrappers" | "nw") {
    match parse_bool(name, value) {
      Ok(b) => self.noprint_wrappers = b
      Err(e) => return Err("\{e}\n\{unset}")
    }
  } else if format is (Compact | Csv) && name is ("item_sep" | "s") {
    match single_char(value, "Item separator") {
      Ok(c) => self.item_sep = c
      Err(e) => return Err(e)
    }
  } else if format is Flat && name is ("sep_char" | "s") {
    match single_char(value, "Item separator") {
      Ok(c) => self.sep_char = c
      Err(e) => return Err(e)
    }
  } else if format is (Flat | Ini) && name is ("hierarchical" | "h") {
    match parse_bool(name, value) {
      Ok(b) => self.hierarchical = b
      Err(e) => return Err("\{e}\n\{unset}")
    }
  } else if format is (Compact | Csv) && name is ("escape" | "e") {
    if value == "csv" || value == "c" || value == "none" {
      self.escape = value
    } else {
      return Err("Unknown escape mode '\{value}'")
    }
  } else if format is (Compact | Csv) && name is ("print_section" | "p") {
    match parse_bool(name, value) {
      Ok(b) => self.print_section = b
      Err(e) => return Err("\{e}\n\{unset}")
    }
  } else if format is Json && name is ("compact" | "c") {
    match parse_bool(name, value) {
      Ok(b) => self.compact = b
      Err(e) => return Err("\{e}\n\{unset}")
    }
  } else if format is Xml &&
    name is ("fully_qualified" | "q" | "xsd_strict" | "x") {
    // `-x` implies fully qualified output, as `xml_init` does.
    match parse_bool(name, value) {
      Ok(b) => self.fully_qualified = b
      Err(e) => return Err("\{e}\n\{unset}")
    }
  } else {
    return Err(unset)
  }
  Ok(())
}

///|
/// `set_string_bool` for the 0/1 formatter options: the usual spellings,
/// else a decimal number. `Err` carries `av_opt`'s log line.
fn parse_bool(name : String, value : String) -> Result[Bool, String] {
  let n = match value {
    "true" | "y" | "yes" | "enable" | "enabled" | "on" => Some(1)
    "false" | "n" | "no" | "disable" | "disabled" | "off" => Some(0)
    _ =>
      match parse_decimal(value) {
        Ok(v) => Some(v)
        Err(_) => None
      }
  }
  match n {
    Some(0) => Ok(false)
    Some(1) => Ok(true)
    _ =>
      Err(
        "Unable to parse \"\{name}\" option value \"\{value}\" as boolean",
      )
  }
}

///|
/// `strtol` on a decimal number, base 10 only.
fn parse_decimal(value : String) -> Result[Int, Unit] {
  let mut n = 0
  let mut i = 0
  let negative = value.has_prefix("-")
  if negative || value.has_prefix("+") {
    i = 1
  }
  if i >= value.length() {
    return Err(())
  }
  while i < value.length() {
    let digit = value.get_char(i).unwrap().to_int() - 48
    if digit < 0 || digit > 9 {
      return Err(())
    }
    n = n * 10 + digit
    i = i + 1
  }
  Ok(if negative { -n } else { n })
}

///|
/// A formatter option that must be one character.
fn single_char(value : String, what : String) -> Result[Char, String] {
  if value.length() == 1 {
    Ok(value.get_char(0).unwrap())
  } else {
    Err("\{what} '\{value}' specified, but must contain a single character")
  }
}
