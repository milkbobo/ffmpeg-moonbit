///|
/// MoonBit port of the FFmpeg 9.0.3 MXF demuxer (`libavformat/mxfdec.c`,
/// `mxf.c`), reduced to what OP1a files need for playback: KLV walking,
/// the Preface → ContentStorage → SourcePackage → Track → Sequence →
/// SourceClip metadata chain, CDCI / MPEG2Video / WaveAudio descriptors,
/// Generic Container essence elements, and index table segments: they give the
/// video pictures their reordered presentation times and the offset to
/// resume from when seeking. Encrypted essence, OPAtom, timecode and data
/// tracks are not supported.
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
///
/// For the MPEG2VideoDescriptor key from FFmpeg n9.0.3 `libavformat/mxfdec.c`:
/// Copyright (c) 2006 SmartJog S.A., Baptiste Coudurier
/// <baptiste dot coudurier at smartjog dot com>.
/// Licensed under the GNU Lesser General Public License, version 2.1 or
/// later. Distributed without any warranty, including merchantability or
/// fitness for a particular purpose. See LICENSE.md.
/// The MoonBit port adds MPEG-2 picture descriptor support (2026-12-08).

///|
/// One elementary stream found in an MXF file.
pub struct MxfStream {
  index : Int32
  /// Last four bytes of the essence element key that carries this stream.
  track_number : Int32
  media_type : MediaType
  codec : String
  width : Int32
  height : Int32
  sample_rate : Int32
  channels : Int32
  bits_per_sample : Int32
  /// Presentation time base (`edit_rate.den / edit_rate.num` for video).
  time_base_num : Int32
  time_base_den : Int32
  /// Length of the stream in edit units (`0` when unknown).
  duration : Int64
}

///|
/// One essence element. `pos` and `size` locate the KLV payload in the file.
pub struct MxfPacket {
  stream_index : Int32
  pos : Int64
  size : Int32
  /// In the stream time base.
  pts : Int64
  keyframe : Bool
}

///|
/// One entry of the index table (`mxf_read_index_entry_array`).
pub struct MxfIndexEntry {
  /// Edit unit the entry describes, counted from the first segment.
  edit_unit : Int64
  temporal_offset : Int32
  /// Picture flags: `0x80` random access, `0x30` B picture, `0x20` P picture.
  flags : Int32
  /// Byte offset of the edit unit (its system item) in the file.
  stream_offset : Int64
}

///|
/// An opened MXF file with its stream table, essence elements and index.
pub struct MxfDemux {
  streams : Array[MxfStream]
  packets : Array[MxfPacket]
  /// The index entries of all segments, in edit-unit order (empty when the
  /// file has no usable index table).
  index : Array[MxfIndexEntry]
  index_rate_num : Int32
  index_rate_den : Int32
}

///|
/// One index table segment (`MXFIndexTableSegment`).
priv struct MxfIndexSegment {
  mut start : Int64
  mut duration : Int64
  mut rate_num : Int32
  mut rate_den : Int32
  /// (temporal offset, flags, stream offset) of each edit unit.
  entries : Array[(Int32, Int32, Int64)]
}

///|
/// Extract a packet's payload bytes from the input buffer.
pub fn MxfDemux::packet_data(
  self : MxfDemux,
  data : Bytes,
  packet : MxfPacket,
) -> Result[Bytes, String] {
  ignore(self)
  let start = packet.pos.to_int()
  let end = start + packet.size
  guard start >= 0 && packet.size >= 0 && end <= data.length() else {
    return Err("mxf: packet extends past end of file")
  }
  Ok(data[start:end].to_owned())
}

///|
/// Length of the longest stream in seconds: the declared `ContainerDuration`
/// when the file has one, otherwise the end of the last packet of a stream
/// (the way `ffprobe` derives it).
pub fn MxfDemux::duration_seconds(self : MxfDemux) -> Double {
  let mut max = 0.0
  for i, stream in self.streams {
    if stream.time_base_num <= 0 || stream.time_base_den <= 0 {
      continue
    }
    let tick = stream.time_base_num.to_double() / stream.time_base_den.to_double()
    let mut end = stream.duration
    if end <= 0L {
      // The last packet of the stream: its pts plus its own duration.
      let mut last : MxfPacket? = None
      for p in self.packets {
        if p.stream_index == i && p.pts >= 0L {
          last = Some(p)
        }
      }
      if last is Some(p) {
        let frame = if stream.media_type == Video {
          1L
        } else {
          let bpf = (stream.channels * stream.bits_per_sample / 8).to_int64()
          if bpf > 0L {
            p.size.to_int64() / bpf
          } else {
            0L
          }
        }
        end = p.pts + frame
      }
    }
    let seconds = end.to_double() * tick
    if seconds > max {
      max = seconds
    }
  }
  max
}

///|
let mxf_ul_prefix : Bytes = b"\x06\x0e\x2b\x34"

///|
/// Partition pack (header `..01 01`, body `..01 02`, footer `..01 04`).
let mxf_partition_key : Bytes = b"\x06\x0e\x2b\x34\x02\x05\x01\x01\x0d\x01\x02\x01"

///|
let mxf_set_key : Bytes = b"\x06\x0e\x2b\x34\x02\x53\x01\x01\x0d\x01\x01\x01\x01"

///|
let mxf_essence_key : Bytes = b"\x06\x0e\x2b\x34\x01\x02\x01\x01\x0d\x01\x03\x01"

///|
let mxf_picture_data_definition : Bytes =
  b"\x06\x0e\x2b\x34\x04\x01\x01\x01\x01\x03\x02\x02\x01"

///|
let mxf_sound_data_definition : Bytes =
  b"\x06\x0e\x2b\x34\x04\x01\x01\x01\x01\x03\x02\x02\x02"

// Metadata set kinds (byte 14 of the set key, `MXFMetadataSetType`).
///|
let mxf_set_source_clip : Int32 = 0x11

///|
let mxf_set_sequence : Int32 = 0x0F

///|
let mxf_set_content_storage : Int32 = 0x18

///|
let mxf_set_source_package : Int32 = 0x37

///|
let mxf_set_material_package : Int32 = 0x36

///|
let mxf_set_track : Int32 = 0x3B

///|
let mxf_set_multiple_descriptor : Int32 = 0x44

///|
let mxf_set_cdci_descriptor : Int32 = 0x28

///|
/// MPEG2VideoDescriptor, read as a generic picture descriptor by mxfdec.c.
let mxf_set_mpeg2_video_descriptor : Int32 = 0x51

///|
let mxf_set_wav_descriptor : Int32 = 0x47

///|
fn mxf_be32(data : Bytes, pos : Int32) -> Int32 {
  if pos + 4 > data.length() {
    return 0
  }
  (data[pos].to_int() << 24) |
  (data[pos + 1].to_int() << 16) |
  (data[pos + 2].to_int() << 8) |
  data[pos + 3].to_int()
}

///|
let mxf_index_segment_key : Bytes = b"\x06\x0e\x2b\x34\x02\x53\x01\x01\x0d\x01\x02\x01\x01\x10\x01\x00"

///|
fn mxf_has_prefix(data : Bytes, pos : Int32, prefix : Bytes) -> Bool {
  if pos < 0 || pos + prefix.length() > data.length() {
    return false
  }
  for i in 0..<prefix.length() {
    if data[pos + i] != prefix[i] {
      return false
    }
  }
  true
}

///|
/// One metadata set with the fields the demuxer resolves.
priv struct MxfSet {
  mut kind : Int32
  mut instance : Bytes
  /// Track `0x4801`, SourceClip `0x1102`.
  mut track_id : Int32
  /// Track `0x4804`.
  mut track_number : Int32
  mut edit_rate_num : Int32
  mut edit_rate_den : Int32
  /// Sequence `0x0201`.
  mut data_definition : Bytes
  /// Sequence components `0x1001`, package tracks `0x4701`, storage
  /// packages `0x1901`, sub-descriptors `0x3F01`: strong reference batches.
  mut refs : Array[Bytes]
  /// Track sequence `0x4803`.
  mut sequence : Bytes?
  /// SourceClip source package `0x1101`, package UMID `0x4401`.
  mut package_uid : Bytes
  /// Package descriptor batch `0x4403`.
  mut descriptor_refs : Array[Bytes]
  mut linked_track_id : Int32
  mut essence_container_ul : Bytes
  mut codec_ul : Bytes
  mut essence_codec_ul : Bytes
  mut width : Int32
  mut height : Int32
  mut sample_rate_num : Int32
  mut sample_rate_den : Int32
  mut channels : Int32
  mut bits_per_sample : Int32
  mut duration : Int64
}

///|
/// Decode a BER length. Returns `(length, header size)`.
fn mxf_ber_length(data : Bytes, pos : Int32) -> (Int32, Int32)? {
  guard pos < data.length() else { return None }
  let first = data[pos].to_int()
  if (first & 0x80) == 0 {
    return Some((first, 1))
  }
  let count = first & 0x7F
  if count == 0 || count > 4 || (pos + 1 + count) > data.length() {
    return None
  }
  let mut len = 0
  for i in 1..=count {
    len = (len << 8) | data[pos + i].to_int()
  }
  Some((len, 1 + count))
}

///|
/// The items of a strong reference batch (`count`, `item size`, items).
fn mxf_ref_items(v : Bytes) -> Array[Bytes] {
  let out : Array[Bytes] = []
  // A lone strong reference (not a batch).
  if v.length() == 16 {
    out.push(v)
    return out
  }
  if v.length() < 8 {
    return out
  }
  let count = mxf_be32(v, 0)
  let size = mxf_be32(v, 4)
  if size <= 0 {
    return out
  }
  let n = if count < (v.length() - 8) / size {
    count
  } else {
    (v.length() - 8) / size
  }
  for i in 0..<n {
    out.push(v[8 + i * size:8 + (i + 1) * size].to_owned())
  }
  out
}

///|
/// Parse one metadata set: the batch header, then its local tags
/// (`mxf_read_local_tags` and the set readers of `mxfdec.c`).
fn mxf_parse_set(body : Bytes) -> MxfSet {
  let end = body.length()
  let st : MxfSet = {
    kind: 0,
    instance: b"",
    track_id: 0,
    track_number: 0,
    edit_rate_num: 0,
    edit_rate_den: 0,
    data_definition: b"",
    refs: [],
    sequence: None,
    package_uid: b"",
    descriptor_refs: [],
    linked_track_id: 0,
    essence_container_ul: b"",
    codec_ul: b"",
    essence_codec_ul: b"",
    width: 0,
    height: 0,
    sample_rate_num: 0,
    sample_rate_den: 0,
    channels: 0,
    bits_per_sample: 0,
    duration: 0L,
  }
  let mut pos = 0
  // Batch header: `0x83`, item count, the instance UIDs.
  if end > 0 && body[0] == b'\x83' {
    pos = 2 + body[1].to_int() * 16
  }
  while pos + 4 <= end {
    let tag = (body[pos].to_int() << 8) | body[pos + 1].to_int()
    let len = (body[pos + 2].to_int() << 8) | body[pos + 3].to_int()
    pos = pos + 4
    if pos + len > end {
      break
    }
    let v = body[pos:pos + len].to_owned()
    pos = pos + len
    if tag == 0x3C0A {
      st.instance = v
    } else if tag == 0x4801 || tag == 0x1102 {
      if len == 4 {
        st.track_id = mxf_be32(v, 0)
      }
    } else if tag == 0x4804 {
      if len == 4 {
        st.track_number = mxf_be32(v, 0)
      }
    } else if tag == 0x1501 || tag == 0x4B01 {
      // Sequence duration / TrackEditRate: both are edit rates.
      if len == 8 {
        st.edit_rate_num = mxf_be32(v, 0)
        st.edit_rate_den = mxf_be32(v, 4)
      }
    } else if tag == 0x0201 {
      st.data_definition = v
    } else if tag == 0x1001 || tag == 0x1901 || tag == 0x3F01 {
      st.refs = mxf_ref_items(v)
    } else if tag == 0x4403 {
      st.refs = mxf_ref_items(v)
    } else if tag == 0x4803 {
      if len == 16 {
        st.sequence = Some(v)
      }
    } else if tag == 0x1101 || tag == 0x4401 {
      st.package_uid = v[:v.length().min(32)].to_owned()
    } else if tag == 0x4701 {
      st.descriptor_refs = mxf_ref_items(v)
    } else if tag == 0x3006 {
      st.linked_track_id = mxf_be32(v, 0)
    } else if tag == 0x3004 {
      st.essence_container_ul = v[:v.length().min(16)].to_owned()
    } else if tag == 0x3005 {
      st.codec_ul = v[:v.length().min(16)].to_owned()
    } else if tag == 0x3201 || tag == 0x3D06 {
      st.essence_codec_ul = v[:v.length().min(16)].to_owned()
    } else if tag == 0x3203 {
      st.width = mxf_be32(v, 0)
    } else if tag == 0x3202 {
      st.height = mxf_be32(v, 0)
    } else if tag == 0x3D03 {
      if len == 8 {
        st.sample_rate_num = mxf_be32(v, 0)
        st.sample_rate_den = mxf_be32(v, 4)
      }
    } else if tag == 0x3D07 {
      st.channels = mxf_be32(v, 0)
    } else if tag == 0x3D01 {
      st.bits_per_sample = mxf_be32(v, 0)
    } else if tag == 0x3002 {
      if len == 8 {
        st.duration = mxf_be64(v)
      }
    }
  }
  st
}

///|
fn mxf_be64(v : Bytes) -> Int64 {
  (mxf_be32(v, 0).to_int64() << 32) |
  (mxf_be32(v, 4).to_int64() & 0xFFFFFFFFL)
}

///|
/// `mxf_read_index_table_segment`: the edit rate, start position, duration
/// and entry array of one segment.
fn mxf_parse_index_segment(body : Bytes) -> MxfIndexSegment {
  let segment : MxfIndexSegment = {
    start: 0L,
    duration: 0L,
    rate_num: 0,
    rate_den: 0,
    entries: [],
  }
  let mut pos = 0
  while pos + 4 <= body.length() {
    let tag = mxf_be32(body, pos) >> 16
    let size = mxf_be32(body, pos) & 0xFFFF
    let value = pos + 4
    if value + size > body.length() {
      break
    }
    if tag == 0x3F0B && size >= 8 {
      segment.rate_num = mxf_be32(body, value)
      segment.rate_den = mxf_be32(body, value + 4)
    } else if tag == 0x3F0C && size >= 8 {
      segment.start = mxf_be64(body[value:value + 8].to_owned())
    } else if tag == 0x3F0D && size >= 8 {
      segment.duration = mxf_be64(body[value:value + 8].to_owned())
    } else if tag == 0x3F0A && size >= 8 && segment.entries.is_empty() {
      let count = mxf_be32(body, value)
      let length = mxf_be32(body, value + 4)
      if length >= 11 && count.to_int64() * length.to_int64() <= (size - 8).to_int64() {
        let mut q = value + 8
        for _i = 0; _i < count; _i = _i + 1 {
          let raw = body[q].to_int()
          let temporal = if raw >= 128 { raw - 256 } else { raw }
          segment.entries.push((
            temporal,
            body[q + 2].to_int(),
            mxf_be64(body[q + 3:q + 11].to_owned()),
          ))
          q = q + length
        }
      }
    }
    pos = value + size
  }
  segment
}

///|
/// `mxf_compute_index_tables` + `mxf_compute_ptses_fake_index`: the entries
/// of all segments by edit unit, and for each edit unit the picture that is
/// presented then (`av_nopts_value` for a gap).  The index is dropped when
/// an entry count does not match its segment's duration.
fn mxf_compute_index(
  segments : Array[MxfIndexSegment],
  index : Array[MxfIndexEntry],
) -> (Int32, Int32, Array[Int64]) {
  segments.sort_by(fn(a, b) { a.start.compare(b.start) })
  let mut count = 0L
  for segment in segments {
    let n = segment.entries.length().to_int64()
    if n == 0L ||
      (n != segment.duration &&
        n != segment.duration + 1L &&
        n != segment.duration * 2L + 1L) {
      return (0, 0, [])
    }
    count = count + segment.duration
  }
  if count <= 0L || segments[0].rate_num <= 0 || segments[0].rate_den <= 0 {
    return (0, 0, [])
  }
  let ptses : Array[Int64] = Array::make(count.to_int(), av_nopts_value)
  let mut x = 0L
  for segment in segments {
    let n = segment.entries.length().to_int64()
    // The last entry of an "n + 1" segment holds the container size.
    let used = if n == segment.duration + 1L || n == segment.duration * 2L + 1L {
      n - 1L
    } else {
      n
    }
    for j = 0L; j < used; j = j + 1L {
      let (temporal, flags, offset) = segment.entries[j.to_int()]
      index.push({ edit_unit: x, temporal_offset: temporal, flags, stream_offset: offset })
      // Bucket sort: entry j is presented at edit unit j + TemporalOffset.
      let at = x + temporal.to_int64()
      if x < count && at >= 0L && at < count {
        ptses[at.to_int()] = x
      }
      x = x + 1L
    }
    x = x + (segment.duration - used)
  }
  (segments[0].rate_num, segments[0].rate_den, ptses)
}

///|
/// Offset to resume reading from when seeking video `stream_index` to
/// `target` (in the stream time base): the edit unit of the last I frame
/// (`!(flags & 0x30)`, the `AVINDEX_KEYFRAME` rule) at or before it.  `-1`
/// without an index or before the first entry.
pub fn MxfDemux::seek_offset(
  self : MxfDemux,
  stream_index : Int32,
  target : Int64,
) -> Int64 {
  if stream_index < 0 ||
    stream_index >= self.streams.length() ||
    self.streams[stream_index].time_base_den != self.index_rate_num ||
    self.streams[stream_index].time_base_num != self.index_rate_den {
    return -1L
  }
  let mut found = -1L
  for entry in self.index {
    if entry.edit_unit > target {
      break
    }
    if (entry.flags & 0x30) == 0 {
      found = entry.stream_offset
    }
  }
  found
}

///|
/// `mxf_resolve_strong_ref`: the last set of `kind` with the instance UID.
fn mxf_find_set(sets : Array[MxfSet], uid : Bytes, kind : Int32) -> MxfSet? {
  if uid.length() != 16 {
    return None
  }
  for i = sets.length() - 1; i >= 0; i = i - 1 {
    let st = sets[i]
    if st.kind == kind && st.instance == uid {
      return Some(st)
    }
  }
  None
}

///|
fn mxf_find_package(sets : Array[MxfSet], uid : Bytes) -> MxfSet? {
  if uid.length() != 16 {
    return None
  }
  for i = sets.length() - 1; i >= 0; i = i - 1 {
    let st = sets[i]
    // The clip's SourcePackageID names the first 16 bytes of the UMID.
    if (st.kind == mxf_set_source_package || st.kind == mxf_set_material_package) &&
      st.package_uid.length() >= 16 &&
      st.package_uid[:16] == uid {
      return Some(st)
    }
  }
  None
}

///|
fn mxf_hex_nibble(c : Char) -> Int32 {
  if c >= '0' && c <= '9' {
    c.to_int() - 48
  } else {
    (c.to_int() | 0x20) - 87
  }
}

///|
/// `mxf_match_uid`: the first `matching_len` bytes of the UL must equal the
/// table entry, except byte 7 (a version).
fn mxf_match_uid(ul : Bytes, prefix : String, matching_len : Int32) -> Bool {
  if ul.length() < matching_len || prefix.length() < matching_len * 2 {
    return false
  }
  for i in 0..<matching_len {
    if i == 7 {
      continue
    }
    let expected = (mxf_hex_nibble(prefix.get_char(i * 2).unwrap()) << 4) |
      mxf_hex_nibble(prefix.get_char(i * 2 + 1).unwrap())
    if ul[i].to_int() != expected {
      return false
    }
  }
  true
}

///|
/// Codec name of a UL in a `(UL, matching length, codec)` table
/// (`mxf_get_codec_ul`).
fn mxf_lookup_ul(table : Array[(String, Int32, String)], ul : Bytes) -> String {
  if ul.length() < 16 {
    return ""
  }
  for entry in table {
    let (prefix, matching_len, codec) = entry
    if mxf_match_uid(ul, prefix, matching_len) {
      return codec
    }
  }
  ""
}

///|
/// `ff_mxf_codec_uls`: the entries whose codecs this port can name.
let mxf_codec_uls : Array[(String, Int32, String)] = [
  ("060e2b34040101030401020201011100", 14, "mpeg2video"),
  ("060e2b34040101010401020201020101", 14, "mpeg2video"),
  ("060e2b34040101030401020201030300", 14, "mpeg2video"),
  ("060e2b34040101030401020201040200", 14, "mpeg2video"),
  ("060e2b34040101030401020201200203", 14, "mpeg4"),
  ("060e2b34040101010401020202010200", 13, "dvvideo"),
  ("060e2b34040101070401020203010100", 14, "jpeg2000"),
  ("060e2b340401010a0401020204010000", 14, "vc1"),
  ("060e2b3404010101040102017f000000", 13, "rawvideo"),
  ("060e2b340401010a0401020101020100", 15, "rawvideo"),
  ("060e2b34040101010401020271000000", 13, "dnxhd"),
  ("060e2b340401010a0401020201320000", 14, "h264"),
  ("060e2b340401010a0401020201311101", 14, "h264"),
  ("060e2b340401010d0401020203060000", 14, "prores"),
  ("060e2b34040101030402020203030100", 14, "aac"),
  ("060e2b34040101010402020100000000", 13, "pcm_s16le"),
  ("060e2b3404010101040202017f000000", 13, "pcm_s16le"),
  ("060e2b3404010107040202017e000000", 13, "pcm_s16be"),
  ("060e2b34040101040402020203010100", 15, "pcm_alaw"),
  ("060e2b34040101010402020203020100", 15, "ac3"),
  ("060e2b34040101010402020203020500", 15, "mp2"),
  ("060e2b340401010d0402020204030000", 14, "aac"),
  ("060e2b340401010d0402020204040000", 14, "aac"),
]

///|
/// `mxf_picture_essence_container_uls` and `mxf_sound_essence_container_uls`:
/// `(UL, matching length, codec, 0 for picture / 1 for sound)`.
let mxf_container_uls : Array[(String, Int32, String, Int32)] = [
  ("060e2b34040101070d010301020c0100", 14, "jpeg2000", 0),
  ("060e2b34040101020d01030102106001", 14, "h264", 0),
  ("060e2b34040101020d01030102110100", 14, "dnxhd", 0),
  ("060e2b34040101020d01030102120100", 14, "vc1", 0),
  ("060e2b34040101020d01030102046001", 14, "mpeg2video", 0),
  ("060e2b34040101010d01030102010401", 14, "mpeg2video", 0),
  ("060e2b34040101010d01030102024101", 14, "dvvideo", 0),
  ("060e2b34040101010d01030102050000", 14, "rawvideo", 0),
  ("060e2b340401010a0e15000402100001", 16, "hevc", 0),
  ("060e2b34040101020d010301021c0100", 14, "prores", 0),
  ("060e2b34040101010d01030102060100", 14, "pcm_s16le", 1),
  ("060e2b34040101020d01030102044001", 14, "mp2", 1),
  ("060e2b34040101010d01030102010101", 14, "pcm_s16le", 1),
  ("060e2b34040101030402020202030100", 14, "aac", 1),
  ("060e2b340401010d0d01030102160000", 14, "aac", 1),
  ("060e2b340401010d0d01030102170000", 14, "aac", 1),
  ("060e2b340401010d0d01030102180000", 14, "aac", 1),
]

///|
/// The codec named by the essence container UL of a picture (`group` 0) or
/// sound (`group` 1) stream.
fn mxf_container_codec(ul : Bytes, group : Int32) -> String {
  if ul.length() < 16 {
    return ""
  }
  for entry in mxf_container_uls {
    let (prefix, matching_len, codec, g) = entry
    if g == group && mxf_match_uid(ul, prefix, matching_len) {
      return codec
    }
  }
  ""
}

///|
/// The descriptor of a source package that belongs to a track: the package
/// descriptor itself, or for a multiple descriptor the sub-descriptor whose
/// `LinkedTrackID` names the track.
fn mxf_track_descriptor(
  sets : Array[MxfSet],
  pkg : MxfSet,
  track_id : Int32,
) -> MxfSet? {
  let kinds = [
    mxf_set_cdci_descriptor,
    mxf_set_mpeg2_video_descriptor,
    mxf_set_wav_descriptor,
  ]
  let candidates : Array[MxfSet] = []
  for dref in pkg.descriptor_refs {
    if mxf_find_set(sets, dref, mxf_set_multiple_descriptor)
      is Some(multiple) {
      for sref in multiple.refs {
        for kind in kinds {
          if mxf_find_set(sets, sref, kind) is Some(d) {
            candidates.push(d)
          }
        }
      }
    } else {
      for kind in kinds {
        if mxf_find_set(sets, dref, kind) is Some(d) {
          candidates.push(d)
        }
      }
    }
  }
  for d in candidates {
    if d.linked_track_id != 0 && d.linked_track_id == track_id {
      return Some(d)
    }
  }
  if candidates.is_empty() {
    None
  } else {
    Some(candidates[0])
  }
}

///|
/// `mxf_probe`: a header, body or footer partition pack at the start of the
/// file (after any Run-In sequence).
pub fn av_mxf_probe(buf : Bytes) -> Int32 {
  let n = buf.length()
  // The 14-byte partition pack key must fit after the Run-In sequence.
  let end = (n.min(65536 + 15)) - 14
  let mut pos = 0
  while pos < end {
    if ((buf[pos + 13].to_int() - 1) & 0xF2) != 0 {
      pos = pos + 10
      continue
    }
    if mxf_has_prefix(buf, pos, mxf_partition_key) {
      return if pos == 0 { probe_score_max } else { probe_score_max - 1 }
    }
    pos = pos + 1
  }
  0
}

///|
/// Key frame flag of an essence element. Like FFmpeg's parser, Annex B
/// H.264/HEVC pictures are classified by their first VCL NAL unit,
/// MPEG-1/2 pictures are classified by their picture coding type, and
/// everything else counts as a key frame.
fn mxf_is_keyframe(data : Bytes, codec : String) -> Bool {
  if mpegvideo_is_codec(codec) {
    return @mpeg12.first_picture_is_intra(data)
  }
  if codec != "h264" && codec != "hevc" {
    return true
  }
  let n = data.length()
  let mut pos = 0
  let mut vcl_seen = false
  // Parameter sets, SEI and AUD come first; a dozen NAL units is plenty.
  for _i in 0..<12 {
    while pos + 4 <= n &&
      !(data[pos] == b'\x00' &&
      data[pos + 1] == b'\x00' &&
      data[pos + 2] == b'\x01') {
      pos = pos + 1
    }
    if pos + 4 > n {
      break
    }
    let b0 = data[pos + 3].to_int()
    if codec == "h264" {
      let nal_type = b0 & 0x1F
      if nal_type == 1 || nal_type == 5 {
        vcl_seen = true
        return nal_type == 5
      }
    } else {
      let hevc_type = (b0 >> 1) & 0x3F
      if hevc_type < 32 {
        vcl_seen = true
        return hevc_type == 19 || hevc_type == 20
      }
    }
    pos = pos + 3
  }
  ignore(vcl_seen)
  // No VCL NAL unit found in a coded stream: not a key frame.
  false
}

///|
/// Open an in-memory MXF (OP1a) file and index its essence elements.
pub fn av_mxf_open(data : Bytes) -> Result[MxfDemux, String] {
  let sets : Array[MxfSet] = []
  // (track number, payload offset, payload length)
  let elements : Array[(Int32, Int64, Int32)] = []
  let segments : Array[MxfIndexSegment] = []
  let n = data.length()
  let mut pos = 0
  while pos + 16 <= n {
    if !mxf_has_prefix(data, pos, mxf_ul_prefix) {
      pos = pos + 1
      continue
    }
    guard mxf_ber_length(data, pos + 16) is Some((length, hl)) else { break }
    let body = pos + 16 + hl
    if body + length > n {
      break
    }
    let key = data[pos:pos + 16].to_owned()
    if mxf_has_prefix(data, pos, mxf_set_key) {
      let parsed = mxf_parse_set(data[body:body + length].to_owned())
      parsed.kind = key[14].to_int()
      sets.push(parsed)
    } else if mxf_has_prefix(data, pos, mxf_index_segment_key) {
      segments.push(mxf_parse_index_segment(data[body:body + length].to_owned()))
    } else if mxf_has_prefix(data, pos, mxf_essence_key) &&
      (key[12].to_int() & 0xF0) == 0x10 {
      elements.push((mxf_be32(key, 12), body.to_int64(), length))
    }
    pos = body + length
  }
  mxf_resolve(sets, elements, segments, data)
}

///|
/// `mxf_parse_structural_metadata` for the material package: follow each of
/// its timeline tracks to the source track and its descriptor, in that order.
fn mxf_resolve(
  sets : Array[MxfSet],
  elements : Array[(Int32, Int64, Int32)],
  segments : Array[MxfIndexSegment],
  data : Bytes,
) -> Result[MxfDemux, String] {
  let streams : Array[MxfStream] = []
  let numbers : Array[Int32] = []
  // Per stream: the bytes of one sample frame (0 for video).
  let frames : Array[Int32] = []
  let mut storage : MxfSet? = None
  for st in sets {
    if st.kind == mxf_set_content_storage {
      storage = Some(st)
    }
  }
  guard storage is Some(content) && content.refs.length() > 0 else {
    return Err("mxf: no content storage found")
  }
  // The storage references its packages by instance UID, the material
  // package first (`mxf_resolve_strong_ref` over either package kind).
  let mut material : MxfSet? = None
  for pref in content.refs {
    let found = mxf_find_set(sets, pref, mxf_set_material_package)
    if found is None {
      continue
    }
    material = found
    break
  }
  guard material is Some(material) else {
    return Err("mxf: no material package found")
  }
  for track_ref in material.refs {
    guard mxf_find_set(sets, track_ref, mxf_set_track)
      is Some(track) &&
      track.sequence is Some(seq_ref) else {
      continue
    }
    guard mxf_find_set(sets, seq_ref, mxf_set_sequence)
      is Some(sequence) else {
      continue
    }
    let is_video = mxf_has_prefix(sequence.data_definition, 0, mxf_picture_data_definition)
    let is_audio = mxf_has_prefix(sequence.data_definition, 0, mxf_sound_data_definition)
    if !is_video && !is_audio {
      continue
    }
    // The first SourceClip component of the timeline places the essence.
    let mut source_package : Bytes? = None
    let mut source_track_id = 0
    for clip_ref in sequence.refs {
      if mxf_find_set(sets, clip_ref, mxf_set_source_clip)
        is Some(clip) &&
        clip.package_uid.length() >= 16 {
        source_package = Some(clip.package_uid[:16].to_owned())
        source_track_id = clip.track_id
        break
      }
    }
    guard source_package is Some(pkg_uid) else { continue }
    guard mxf_find_package(sets, pkg_uid) is Some(pkg) else { continue }
    let mut source : MxfSet? = None
    for r in pkg.refs {
      if mxf_find_set(sets, r, mxf_set_track)
        is Some(t) &&
        t.track_id == source_track_id &&
        t.track_number != 0 {
        source = Some(t)
        break
      }
    }
    guard source is Some(src) && src.track_number != 0 else { continue }
    guard mxf_track_descriptor(sets, pkg, src.track_id) is Some(desc) else {
      continue
    }
    let mut codec = mxf_lookup_ul(mxf_codec_uls, desc.essence_codec_ul)
    if codec == "" {
      codec = mxf_lookup_ul(mxf_codec_uls, desc.codec_ul)
    }
    if codec == "" {
      codec =
        mxf_container_codec(desc.essence_container_ul, if is_video { 0 } else { 1 })
    }
    if codec == "" && is_video {
      // FFmpeg sets `request_probe` here.
      for element in elements {
        let (number, offset, length) = element
        if number == src.track_number {
          let end = (offset + length.to_int64()).to_int()
          if end <= data.length() {
            codec = mxf_probe_codec(data[offset.to_int():end].to_owned())
          }
          break
        }
      }
    }
    if codec == "" {
      continue
    }
    let (tb_num, tb_den, sample_rate, channels, bits) = if is_video {
      let num = if track.edit_rate_num > 0 { track.edit_rate_num } else { 25 }
      let den = if track.edit_rate_den > 0 { track.edit_rate_den } else { 1 }
      (den, num, 0, 0, 0)
    } else {
      let sr = if desc.sample_rate_den > 0 {
        desc.sample_rate_num / desc.sample_rate_den
      } else {
        0
      }
      let sr = if sr > 0 { sr } else { 48000 }
      // PCM without a declared bit depth: 16 bits (`av_get_bits_per_sample`).
      let bits = if desc.bits_per_sample > 0 { desc.bits_per_sample } else { 16 }
      (1, sr, sr, desc.channels, bits)
    }
    streams.push({
      index: streams.length().to_int(),
      track_number: src.track_number,
      media_type: if is_video { Video } else { Audio },
      codec,
      width: desc.width,
      height: desc.height,
      sample_rate,
      channels,
      bits_per_sample: bits,
      time_base_num: tb_num,
      time_base_den: tb_den,
      duration: desc.duration,
    })
    numbers.push(src.track_number)
    frames.push(channels * bits / 8)
  }
  if streams.is_empty() {
    return Err("mxf: no essence tracks found")
  }
  let packets : Array[MxfPacket] = []
  // Timestamps are counted per stream while walking the file.
  let counts : Array[Int64] = Array::make(streams.length(), 0L)
  let index : Array[MxfIndexEntry] = []
  let (index_rate_num, index_rate_den, index_pts) = mxf_compute_index(segments, index)
  for element in elements {
    let (number, offset, length) = element
    let mut stream_index = -1
    for i, candidate in numbers {
      if candidate == number {
        stream_index = i
        break
      }
    }
    if stream_index < 0 {
      continue
    }
    let stream = streams[stream_index]
    let mut pts = av_nopts_value
    if stream.media_type == Video || frames[stream_index] > 0 {
      pts = counts[stream_index]
    }
    // `mxf_set_pts`: the index table gives the video its presentation times.
    if stream.media_type == Video &&
      counts[stream_index] < index_pts.length().to_int64() &&
      stream.time_base_den == index_rate_num &&
      stream.time_base_num == index_rate_den {
      pts = index_pts[counts[stream_index].to_int()]
    }
    let mut keyframe = true
    let end = (offset + length.to_int64()).to_int()
    if end <= data.length() {
      keyframe = mxf_is_keyframe(data[offset.to_int():end].to_owned(), stream.codec)
    }
    if frames[stream_index] > 0 {
      counts[stream_index] = counts[stream_index] +
        length.to_int64() / frames[stream_index].to_int64()
    } else {
      counts[stream_index] = counts[stream_index] + 1L
    }
    packets.push({ stream_index, pos: offset, size: length, pts, keyframe })
  }
  Ok({ streams, packets, index, index_rate_num, index_rate_den })
}

///|
/// Probe a stream FFmpeg leaves to `request_probe`: Annex B H.264 and HEVC.
fn mxf_probe_codec(first : Bytes) -> String {
  let pd = ProbeData::new(first)
  if probe_h264(pd) > 0 {
    "h264"
  } else if probe_hevc(pd) > 0 {
    "hevc"
  } else {
    ""
  }
}

///|
/// Payload of the first essence element of one stream, if any.
fn mxf_first_packet(demux : MxfDemux, data : Bytes, stream_index : Int32) -> Bytes? {
  for p in demux.packets {
    if p.stream_index == stream_index {
      return match demux.packet_data(data, p) {
        Ok(b) => Some(b)
        Err(_) => None
      }
    }
  }
  None
}
