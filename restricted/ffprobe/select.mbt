// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), fftools/ffprobe.c
// (`EntrySelection`, `mark_section_show_entries`, `match_section`,
// `opt_show_entries` and `check_section_show_entries`).
// Copyright (c) 2007-2010 Stefano Sabatini
// MoonBit port by the project contributors, 2026-12-26: which sections and
// which keys of a report `-show_entries` selects. A spec such as
// `stream=index,codec_name:format_tags` selects by section name or unique
// name; a section with no `=entries` shows every key, and a section is also
// shown when any section below it in the tree is selected.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
struct EntrySelection {
  mut show_all : Bool
  keys : Array[String]
}

///|
/// What a report shows: every section, or the sections and keys that one or
/// more `-show_entries` specs selected.
pub(all) struct ProbeSelector {
  sel : Map[Section, EntrySelection]
}

///|
/// Every section id.
pub fn all_sections() -> Array[Section] {
  [
    Root, PacketsAndFrames, Packets, Packet, PacketTags, PacketSideDataList, PacketSideData,
    Error, Chapters, Chapter, ChapterTags, Format, FormatTags, Frames, Frame, FrameTags,
    FrameSideDataList, FrameSideData, FrameSideDataTimecodeList, FrameSideDataTimecode,
    FrameSideDataComponentList, FrameSideDataComponent, FrameSideDataPieceList,
    FrameSideDataPiece, FrameLogs, FrameLog, ProgramVersion, LibraryVersions, LibraryVersion,
    PixelFormats, PixelFormat, PixelFormatFlags, PixelFormatComponents, PixelFormatComponent,
    Program, ProgramStreamDisposition, ProgramStreamTags, ProgramStreams, ProgramStream,
    ProgramTags, Programs, StreamGroup, StreamGroupTags, StreamGroupDisposition,
    StreamGroupComponents, StreamGroupComponent, StreamGroupSideDataList, StreamGroupSideData,
    StreamGroupSubcomponents, StreamGroupSubcomponent, StreamGroupPieces, StreamGroupPiece,
    StreamGroupSubpieces, StreamGroupSubpiece, StreamGroupBlocks, StreamGroupBlock,
    StreamGroupStreams, StreamGroupStream, StreamGroupStreamDisposition, StreamGroupStreamTags,
    StreamGroups, Streams, Stream, StreamDisposition, StreamTags, StreamSideDataList,
    StreamSideData, Subtitle,
  ]
}

///|
/// Turn one top-level section on the way `-show_format` or `-show_streams`
/// does: every key of the section and of the sections below it.
pub fn ProbeSelector::enable(self : ProbeSelector, id : Section) -> Unit {
  self.mark(id, true, [])
}

///|
/// A selector that shows nothing.
pub fn ProbeSelector::new() -> ProbeSelector {
  let sel : Map[Section, EntrySelection] = Map([])
  for id in all_sections() {
    sel[id] = { show_all: false, keys: [] }
  }
  { sel, }
}

///|
/// A selector that shows every section and key.
pub fn ProbeSelector::all() -> ProbeSelector {
  let s = ProbeSelector::new()
  for _, e in s.sel {
    e.show_all = true
  }
  s
}

///|
/// Record one `-show_entries` spec: `stream=index,codec_name` shows those
/// keys of every section named `stream`; `format_tags` (no `=`) shows the
/// whole section. Fails like ffprobe when no section has the name.
pub fn ProbeSelector::show_entries(
  self : ProbeSelector,
  spec : String,
) -> Result[Unit, String] {
  let chars = spec.to_array()
  let mut p = 0
  while p < chars.length() {
    let (name, next) = get_token(chars, p, ['=', ':'])
    p = next
    if name is "" {
      return Err("Missing section name for option 'show_entries'")
    }
    let keys = []
    let mut show_all = true
    if p < chars.length() && chars[p] == '=' {
      show_all = false
      p = p + 1
      while p < chars.length() && chars[p] != ':' {
        let (entry, next2) = get_token(chars, p, [',', ':'])
        p = next2
        if entry is "" {
          break
        }
        if !keys.contains(entry) {
          keys.push(entry)
        }
        if p < chars.length() && chars[p] == ',' {
          p = p + 1
        }
      }
    }
    if !self.match_section(name, show_all~, keys~) {
      return Err("No match for section '\{name}'")
    }
    if p < chars.length() && chars[p] == ':' {
      p = p + 1
    }
  }
  Ok(())
}

///|
/// `av_get_token`: read up to an unescaped terminator, dropping the
/// backslashes; `\n`, `\r` and `\t` name their control characters.
fn get_token(
  chars : Array[Char],
  start : Int,
  term : Array[Char],
) -> (String, Int) {
  let out = StringBuilder()
  let mut p = start
  while p < chars.length() {
    let c = chars[p]
    p = p + 1
    if c == '\\' && p < chars.length() {
      let e = chars[p]
      p = p + 1
      out.write_char(
        match e {
          'n' => '\n'
          'r' => '\r'
          't' => '\t'
          _ => e
        },
      )
    } else if term.contains(c) {
      p = p - 1
      break
    } else {
      out.write_char(c)
    }
  }
  (out.to_string(), p)
}

///|
fn ProbeSelector::mark(
  self : ProbeSelector,
  id : Section,
  show_all : Bool,
  keys : Array[String],
) -> Unit {
  let selection = self.sel[id]
  selection.show_all = show_all
  if show_all {
    for child in section_children(id) {
      self.mark(child, show_all, keys)
    }
  } else {
    for key in keys {
      if !selection.keys.contains(key) {
        selection.keys.push(key)
      }
    }
  }
}

///|
/// True when at least one section carries `name` (several do for `stream`
/// and `tags`); every one of them is marked.
fn ProbeSelector::match_section(
  self : ProbeSelector,
  name : String,
  show_all~ : Bool,
  keys~ : Array[String],
) -> Bool {
  let mut matched = false
  for id in all_sections() {
    let unique = section_unique_name(id)
    if section_name(id) == name || (unique != "" && unique == name) {
      matched = true
      self.mark(id, show_all, keys)
    }
  }
  matched
}

///|
/// `check_section_show_entries`: the section itself is selected, or one of
/// the sections below it is.
pub fn ProbeSelector::check(self : ProbeSelector, id : Section) -> Bool {
  let selection = self.sel[id]
  if selection.show_all || selection.keys.length() > 0 {
    return true
  }
  for child in section_children(id) {
    if self.check(child) {
      return true
    }
  }
  false
}

///|
/// Whether a key of section `id` was selected.
pub fn ProbeSelector::key_selected(
  self : ProbeSelector,
  id : Section,
  key : String,
) -> Bool {
  let selection = self.sel[id]
  selection.show_all || selection.keys.contains(key)
}

///|
/// Keep only the sections the selector shows. A nested section needs to be
/// selected itself, except that the elements of an array section are shown
/// whenever their array is (`parent_array`).
pub fn probe_prune(
  items : Array[ProbeNode],
  selector~ : ProbeSelector,
  parent_array~ : Bool = false,
) -> Array[ProbeNode] {
  let kept = []
  for node in items {
    if parent_array || selector.check(node.section) {
      node.items = probe_prune(
        node.items,
        selector~,
        parent_array=(section_flags(node.section) & SEC_ARRAY) != 0,
      )
      kept.push(node)
    }
  }
  kept
}
