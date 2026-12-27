// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), fftools/ffprobe.c (the
// `sections` table and the `SectionID` enum).
// Copyright (c) 2007-2010 Stefano Sabatini
// MoonBit port by the project contributors, 2026-12-26: the section tree an
// ffprobe report is cut into. Every section has a name, optional flags and
// the ids of the sections it may contain; the formatters and the
// `-show_entries` selector both walk this tree.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// Identifies one section of an ffprobe report.
#derive(Eq, Debug, Hash)
pub(all) enum Section {
  Root
  PacketsAndFrames
  Packets
  Packet
  PacketTags
  PacketSideDataList
  PacketSideData
  Error
  Chapters
  Chapter
  ChapterTags
  Format
  FormatTags
  Frames
  Frame
  FrameTags
  FrameSideDataList
  FrameSideData
  FrameSideDataTimecodeList
  FrameSideDataTimecode
  FrameSideDataComponentList
  FrameSideDataComponent
  FrameSideDataPieceList
  FrameSideDataPiece
  FrameLogs
  FrameLog
  ProgramVersion
  LibraryVersions
  LibraryVersion
  PixelFormats
  PixelFormat
  PixelFormatFlags
  PixelFormatComponents
  PixelFormatComponent
  Program
  ProgramStreamDisposition
  ProgramStreamTags
  ProgramStreams
  ProgramStream
  ProgramTags
  Programs
  StreamGroup
  StreamGroupTags
  StreamGroupDisposition
  StreamGroupComponents
  StreamGroupComponent
  StreamGroupSideDataList
  StreamGroupSideData
  StreamGroupSubcomponents
  StreamGroupSubcomponent
  StreamGroupPieces
  StreamGroupPiece
  StreamGroupSubpieces
  StreamGroupSubpiece
  StreamGroupBlocks
  StreamGroupBlock
  StreamGroupStreams
  StreamGroupStream
  StreamGroupStreamDisposition
  StreamGroupStreamTags
  StreamGroups
  Streams
  Stream
  StreamDisposition
  StreamTags
  StreamSideDataList
  StreamSideData
  Subtitle
}

///|
/// `AV_TEXTFORMAT_SECTION_FLAG_IS_WRAPPER`: contains other sections only.
pub const SEC_WRAPPER : Int = 1

///|
/// `AV_TEXTFORMAT_SECTION_FLAG_IS_ARRAY`: contains elements of one type.
pub const SEC_ARRAY : Int = 2

///|
/// `AV_TEXTFORMAT_SECTION_FLAG_HAS_VARIABLE_FIELDS`: the keys are data
/// (the `tags` sections).
pub const SEC_VARIABLE_FIELDS : Int = 4

///|
/// `AV_TEXTFORMAT_SECTION_FLAG_HAS_TYPE`: elements carry a type name.
pub const SEC_HAS_TYPE : Int = 8

///|
/// `AV_TEXTFORMAT_SECTION_FLAG_NUMBERING_BY_TYPE`.
pub const SEC_NUMBERING_BY_TYPE : Int = 16

///|
/// One section's table row: name, unique name, element name, flags and the
/// child section ids (the `-1` terminator of the C array is dropped).
pub fn section_info(
  id : Section,
) -> (String, String, String, Int, Array[Section]) {
  match id {
    Root =>
      (
        "root",
        "",
        "",
        SEC_WRAPPER,
        [
          Chapters,
          Format,
          Frames,
          Programs,
          StreamGroups,
          Streams,
          Packets,
          Error,
          ProgramVersion,
          LibraryVersions,
          PixelFormats,
        ],
      )
    Chapters => ("chapters", "", "", SEC_ARRAY, [Chapter])
    Chapter => ("chapter", "", "", 0, [ChapterTags])
    ChapterTags =>
      ("tags", "chapter_tags", "tag", SEC_VARIABLE_FIELDS, [])
    Format => ("format", "", "", 0, [FormatTags])
    FormatTags =>
      ("tags", "format_tags", "tag", SEC_VARIABLE_FIELDS, [])
    Frames => ("frames", "", "", SEC_ARRAY, [Frame, Subtitle])
    Frame => ("frame", "", "", 0, [FrameTags, FrameSideDataList, FrameLogs])
    FrameTags => ("tags", "frame_tags", "tag", SEC_VARIABLE_FIELDS, [])
    FrameSideDataList =>
      (
        "side_data_list",
        "frame_side_data_list",
        "side_data",
        SEC_ARRAY,
        [FrameSideData],
      )
    FrameSideData =>
      (
        "side_data",
        "frame_side_data",
        "side_datum",
        SEC_VARIABLE_FIELDS | SEC_HAS_TYPE,
        [FrameSideDataTimecodeList, FrameSideDataComponentList],
      )
    FrameSideDataTimecodeList =>
      ("timecodes", "", "", SEC_ARRAY, [FrameSideDataTimecode])
    FrameSideDataTimecode => ("timecode", "", "", 0, [])
    FrameSideDataComponentList =>
      (
        "components",
        "frame_side_data_components",
        "component",
        SEC_ARRAY,
        [FrameSideDataComponent],
      )
    FrameSideDataComponent =>
      (
        "component",
        "frame_side_data_component",
        "component_entry",
        SEC_VARIABLE_FIELDS | SEC_HAS_TYPE,
        [FrameSideDataPieceList],
      )
    FrameSideDataPieceList =>
      (
        "pieces",
        "frame_side_data_pieces",
        "piece",
        SEC_ARRAY,
        [FrameSideDataPiece],
      )
    FrameSideDataPiece =>
      (
        "piece",
        "frame_side_data_piece",
        "piece_entry",
        SEC_VARIABLE_FIELDS | SEC_HAS_TYPE,
        [],
      )
    FrameLogs => ("logs", "", "", SEC_ARRAY, [FrameLog])
    FrameLog => ("log", "", "", 0, [])
    ProgramVersion => ("program_version", "", "", 0, [])
    LibraryVersions =>
      ("library_versions", "", "", SEC_ARRAY, [LibraryVersion])
    LibraryVersion => ("library_version", "", "", 0, [])
    Packets => ("packets", "", "", SEC_ARRAY, [Packet])
    PacketsAndFrames =>
      (
        "packets_and_frames",
        "",
        "",
        SEC_ARRAY | SEC_NUMBERING_BY_TYPE,
        [Packet],
      )
    Packet => ("packet", "", "", 0, [PacketTags, PacketSideDataList])
    PacketTags => ("tags", "packet_tags", "tag", SEC_VARIABLE_FIELDS, [])
    PacketSideDataList =>
      (
        "side_data_list",
        "packet_side_data_list",
        "side_data",
        SEC_ARRAY,
        [PacketSideData],
      )
    PacketSideData =>
      (
        "side_data",
        "packet_side_data",
        "side_datum",
        SEC_VARIABLE_FIELDS | SEC_HAS_TYPE,
        [],
      )
    PixelFormats => ("pixel_formats", "", "", SEC_ARRAY, [PixelFormat])
    PixelFormat =>
      ("pixel_format", "", "", 0, [PixelFormatFlags, PixelFormatComponents])
    PixelFormatFlags => ("flags", "pixel_format_flags", "", 0, [])
    PixelFormatComponents =>
      (
        "components",
        "pixel_format_components",
        "",
        SEC_ARRAY,
        [PixelFormatComponent],
      )
    PixelFormatComponent => ("component", "", "", 0, [])
    Error => ("error", "", "", 0, [])
    ProgramStreamDisposition =>
      ("disposition", "program_stream_disposition", "", 0, [])
    ProgramStreamTags =>
      (
        "tags",
        "program_stream_tags",
        "tag",
        SEC_VARIABLE_FIELDS,
        [],
      )
    Program => ("program", "", "", 0, [ProgramTags, ProgramStreams])
    ProgramStreams =>
      (
        "streams",
        "program_streams",
        "",
        SEC_ARRAY,
        [ProgramStream],
      )
    ProgramStream =>
      (
        "stream",
        "program_stream",
        "",
        0,
        [ProgramStreamDisposition, ProgramStreamTags],
      )
    ProgramTags => ("tags", "program_tags", "tag", SEC_VARIABLE_FIELDS, [])
    Programs => ("programs", "", "", SEC_ARRAY, [Program])
    StreamGroupStreamDisposition =>
      ("disposition", "stream_group_stream_disposition", "", 0, [])
    StreamGroupStreamTags =>
      (
        "tags",
        "stream_group_stream_tags",
        "tag",
        SEC_VARIABLE_FIELDS,
        [],
      )
    StreamGroup =>
      (
        "stream_group",
        "",
        "",
        0,
        [
          StreamGroupTags,
          StreamGroupDisposition,
          StreamGroupComponents,
          StreamGroupStreams,
        ],
      )
    StreamGroupComponents =>
      (
        "components",
        "stream_group_components",
        "component",
        SEC_ARRAY,
        [StreamGroupComponent],
      )
    StreamGroupComponent =>
      (
        "component",
        "stream_group_component",
        "component_entry",
        SEC_VARIABLE_FIELDS | SEC_HAS_TYPE,
        [StreamGroupSideDataList, StreamGroupSubcomponents],
      )
    StreamGroupSubcomponents =>
      (
        "subcomponents",
        "",
        "component",
        SEC_ARRAY,
        [StreamGroupSubcomponent],
      )
    StreamGroupSubcomponent =>
      (
        "subcomponent",
        "",
        "subcomponent_entry",
        SEC_VARIABLE_FIELDS | SEC_HAS_TYPE,
        [StreamGroupPieces],
      )
    StreamGroupPieces =>
      (
        "pieces",
        "stream_group_pieces",
        "piece",
        SEC_ARRAY,
        [StreamGroupPiece],
      )
    StreamGroupPiece =>
      (
        "piece",
        "stream_group_piece",
        "piece_entry",
        SEC_VARIABLE_FIELDS | SEC_HAS_TYPE,
        [StreamGroupSubpieces],
      )
    StreamGroupSubpieces =>
      (
        "subpieces",
        "",
        "subpiece",
        SEC_ARRAY,
        [StreamGroupSubpiece],
      )
    StreamGroupSubpiece =>
      (
        "subpiece",
        "",
        "subpiece_entry",
        SEC_VARIABLE_FIELDS | SEC_HAS_TYPE,
        [StreamGroupBlocks],
      )
    StreamGroupBlocks =>
      ("blocks", "", "block", SEC_ARRAY, [StreamGroupBlock])
    StreamGroupBlock =>
      (
        "block",
        "",
        "block_entry",
        SEC_VARIABLE_FIELDS | SEC_HAS_TYPE,
        [],
      )
    StreamGroupSideDataList =>
      (
        "side_data_list",
        "stream_group_side_data_list",
        "side_data",
        SEC_ARRAY,
        [StreamGroupSideData],
      )
    StreamGroupSideData =>
      (
        "side_data",
        "stream_group_side_data",
        "side_datum",
        SEC_HAS_TYPE | SEC_VARIABLE_FIELDS,
        [],
      )
    StreamGroupStreams =>
      (
        "streams",
        "stream_group_streams",
        "",
        SEC_ARRAY,
        [StreamGroupStream],
      )
    StreamGroupStream =>
      (
        "stream",
        "stream_group_stream",
        "",
        0,
        [StreamGroupStreamDisposition, StreamGroupStreamTags],
      )
    StreamGroupDisposition =>
      ("disposition", "stream_group_disposition", "", 0, [])
    StreamGroupTags =>
      ("tags", "stream_group_tags", "tag", SEC_VARIABLE_FIELDS, [])
    StreamGroups => ("stream_groups", "", "", SEC_ARRAY, [StreamGroup])
    Streams => ("streams", "", "", SEC_ARRAY, [Stream])
    Stream => ("stream", "", "", 0, [StreamDisposition, StreamTags, StreamSideDataList])
    StreamDisposition => ("disposition", "stream_disposition", "", 0, [])
    StreamTags => ("tags", "stream_tags", "tag", SEC_VARIABLE_FIELDS, [])
    StreamSideDataList =>
      (
        "side_data_list",
        "stream_side_data_list",
        "side_data",
        SEC_ARRAY,
        [StreamSideData],
      )
    StreamSideData =>
      (
        "side_data",
        "stream_side_data",
        "side_datum",
        SEC_HAS_TYPE | SEC_VARIABLE_FIELDS,
        [],
      )
    Subtitle => ("subtitle", "", "", 0, [])
  }
}

///|
/// The section's name, the key the formatters print for it.
pub fn section_name(id : Section) -> String {
  (section_info(id)).0
}

///|
/// The unique name `-show_entries` accepts, `""` when the section has none.
pub fn section_unique_name(id : Section) -> String {
  (section_info(id)).1
}

///|
/// `element_name` when the section declares one, else its name.
pub fn section_element_name(id : Section) -> String {
  let (_, _, element, _, _) = section_info(id)
  if element is "" {
    section_name(id)
  } else {
    element
  }
}

///|
/// The section flags (`SEC_*`).
pub fn section_flags(id : Section) -> Int {
  (section_info(id)).3
}

///|
/// The sections this section may contain.
pub fn section_children(id : Section) -> Array[Section] {
  (section_info(id)).4
}
