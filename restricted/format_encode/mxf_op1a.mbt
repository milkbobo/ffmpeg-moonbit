/// MoonBit port of FFmpeg 9.0.3 libavformat/mxfenc.c (LGPL-2.1-or-later).
/// Copyright (c) 2008 GUCAS, Zhentan Feng <spyfeng@gmail.com>
/// Copyright (c) 2008 Baptiste Coudurier <baptiste dot coudurier at gmail dot com>
/// Distributed without warranty. See LICENSE.md.

// ---------------------------------------------------------------------------
// keys and labels
// ---------------------------------------------------------------------------

///|
let mxf_mux_edit_units_per_body : Int32 = 250

///|
let mxf_mux_op1a_ul : Bytes = b"\x06\x0E\x2B\x34\x04\x01\x01\x01\x0D\x01\x02\x01\x01\x01\x09\x00"

///|
let mxf_mux_multiple_desc_ul : Bytes = b"\x06\x0E\x2B\x34\x04\x01\x01\x03\x0D\x01\x03\x01\x02\x7F\x01\x00"

///|
let mxf_mux_footer_partition_key : Bytes = b"\x06\x0E\x2B\x34\x02\x05\x01\x01\x0D\x01\x02\x01\x01\x04\x04\x00"

///|
let mxf_mux_header_closed_partition_key : Bytes = b"\x06\x0E\x2B\x34\x02\x05\x01\x01\x0D\x01\x02\x01\x01\x02\x04\x00"

///|
let mxf_mux_primer_pack_key : Bytes = b"\x06\x0E\x2B\x34\x02\x05\x01\x01\x0D\x01\x02\x01\x01\x05\x01\x00"

///|
let mxf_mux_index_table_segment_key : Bytes = b"\x06\x0E\x2B\x34\x02\x53\x01\x01\x0D\x01\x02\x01\x01\x10\x01\x00"

///|
let mxf_mux_klv_fill_key : Bytes = b"\x06\x0E\x2B\x34\x01\x01\x01\x02\x03\x01\x02\x10\x01\x00\x00\x00"

///|
let mxf_mux_body_partition_key : Bytes = b"\x06\x0E\x2B\x34\x02\x05\x01\x01\x0D\x01\x02\x01\x01\x03\x04\x00"

///|
let mxf_mux_header_metadata_key : Bytes = b"\x06\x0E\x2B\x34\x02\x53\x01\x01\x0D\x01\x01\x01\x01"

///|
let mxf_mux_random_index_pack_key : Bytes = b"\x06\x0E\x2B\x34\x02\x05\x01\x01\x0D\x01\x02\x01\x01\x11\x01\x00"

///|
let mxf_mux_system_metadata_pack_key : Bytes = b"\x06\x0E\x2B\x34\x02\x05\x01\x01\x0D\x01\x03\x01\x04\x01\x01\x00"

///|
let mxf_mux_system_metadata_package_set_key : Bytes = b"\x06\x0E\x2B\x34\x02\x43\x01\x01\x0D\x01\x03\x01\x04\x01\x02\x01"

///|
let mxf_mux_cdci_descriptor_key : Bytes = b"\x06\x0E\x2B\x34\x02\x53\x01\x01\x0D\x01\x01\x01\x01\x01\x28\x00"

///|
let mxf_mux_aes3_descriptor_key : Bytes = b"\x06\x0E\x2B\x34\x02\x53\x01\x01\x0D\x01\x01\x01\x01\x01\x47\x00"

///|
let mxf_mux_product_uid : Bytes = b"\xAD\xAB\x44\x24\x2f\x25\x4d\xc7\x92\xff\x29\xbd\x00\x0c\x00\x02"

///|
let mxf_mux_uuid_base : Bytes = b"\xAD\xAB\x44\x24\x2f\x25\x4d\xc7\x92\xff"

///|
let mxf_mux_umid_ul : Bytes = b"\x06\x0A\x2B\x34\x01\x01\x01\x05\x01\x01\x0D\x00\x13"

///|
let mxf_mux_aes3_container_ul : Bytes = b"\x06\x0E\x2B\x34\x04\x01\x01\x01\x0D\x01\x03\x01\x02\x06\x03\x00"

///|
let mxf_mux_aes3_element_key : Bytes = b"\x06\x0E\x2B\x34\x01\x02\x01\x01\x0D\x01\x03\x01\x16\x01\x03\x00"

///|
let mxf_mux_video_data_ul : Bytes = b"\x06\x0E\x2B\x34\x04\x01\x01\x01\x01\x03\x02\x02\x01\x00\x00\x00"

///|
let mxf_mux_audio_data_ul : Bytes = b"\x06\x0E\x2B\x34\x04\x01\x01\x01\x01\x03\x02\x02\x02\x00\x00\x00"

///|
let mxf_mux_smpte_12m_timecode_ul : Bytes = b"\x06\x0E\x2B\x34\x04\x01\x01\x01\x01\x03\x02\x01\x01\x00\x00\x00"

///|
// `mxf_content_package_rates`: (rate code, time base numerator, denominator).
let mxf_mux_content_package_rates : Array[(Int32, Int32, Int32)] = [
  (2, 1, 24),
  (3, 1001, 24000),
  (4, 1, 25),
  (6, 1, 30),
  (7, 1001, 30000),
  (8, 1, 48),
  (9, 1001, 48000),
  (10, 1, 50),
  (12, 1, 60),
  (13, 1001, 60000),
  (14, 1, 72),
  (15, 1001, 72000),
  (16, 1, 75),
  (18, 1, 90),
  (19, 1001, 90000),
  (20, 1, 96),
  (21, 1001, 96000),
  (22, 1, 100),
  (24, 1, 120),
  (25, 1001, 120000),
]

// ---------------------------------------------------------------------------
// configuration and state
// ---------------------------------------------------------------------------

///|
/// Stream and essence labels for one OP1a picture track.
pub(all) struct MxfOp1aVideoConfig {
  width : Int32
  height : Int32
  time_base_num : Int32
  time_base_den : Int32
  limited_range : Bool
  container_ul : Bytes
  element_key : Bytes
  reordered : Bool
}

///|
/// Descriptor properties required before the first picture is written.
pub(all) struct MxfOp1aPictureDescription {
  codec_ul : Bytes
  interlaced : Int32
  aspect_num : Int32
  aspect_den : Int32
  horizontal_subsampling : Int32
  vertical_subsampling : Int32
  subdescriptor : (Bytes, Int32, Int32)?
  descriptor_key : Bytes?
}

///|
/// One 48 kHz little-endian 16- or 24-bit PCM stream.
pub(all) struct MxfOp1aAudioConfig {
  channels : Int32
  bits : Int32
}

///|
/// One index entry (`MXFIndexEntry`): byte offset of the edit unit in the
/// body, the picture flags and the audio slice offset within the unit.
struct MxfMuxIndexEntry {
  offset : Int64
  mut flags : Int32
  mut slice_offset : Int32
  temporal_offset : Int32
}

///|
pub struct MxfOp1aMuxer {
  video : MxfOp1aVideoConfig
  audio : MxfOp1aAudioConfig?
  mut out : Array[Byte]
  mut header_written : Bool
  content_package_rate : Int32
  timecode_fps : Int32
  mut picture : MxfOp1aPictureDescription?
  index_entries : Array[MxfMuxIndexEntry]
  mut edit_units_count : Int32
  mut last_indexed_edit_unit : Int32
  mut last_key_index : Int32
  mut body_offset : Int64
  body_partition_offsets : Array[Int64]
  mut footer_partition_offset : Int64
  mut duration : Int64
  audio_frame_size : Int32
}

// ---------------------------------------------------------------------------
// byte output
// ---------------------------------------------------------------------------

///|
fn MxfOp1aMuxer::w8(self : MxfOp1aMuxer, v : Int32) -> Unit {
  self.out.push(v.to_byte())
}

///|
fn MxfOp1aMuxer::w16(self : MxfOp1aMuxer, v : Int32) -> Unit {
  self.w8((v >> 8) & 0xFF)
  self.w8(v & 0xFF)
}

///|
fn MxfOp1aMuxer::w32(self : MxfOp1aMuxer, v : Int32) -> Unit {
  self.w16((v >> 16) & 0xFFFF)
  self.w16(v & 0xFFFF)
}

///|
fn MxfOp1aMuxer::w64(self : MxfOp1aMuxer, v : Int64) -> Unit {
  self.w32(((v >> 32) & 0xFFFFFFFFL).to_int())
  self.w32((v & 0xFFFFFFFFL).to_int())
}

///|
fn MxfOp1aMuxer::zeros(self : MxfOp1aMuxer, count : Int32) -> Unit {
  for _i = 0; _i < count; _i = _i + 1 {
    self.w8(0)
  }
}

///|
fn MxfOp1aMuxer::write(self : MxfOp1aMuxer, data : Bytes) -> Unit {
  for b in data {
    self.out.push(b)
  }
}

///|
fn MxfOp1aMuxer::put64(self : MxfOp1aMuxer, pos : Int32, v : Int64) -> Unit {
  for i = 0; i < 8; i = i + 1 {
    self.out[pos + i] = ((v >> (8 * (7 - i))) & 0xFFL).to_byte()
  }
}

///|
/// `klv_encode_ber_length`: the shortest BER encoding.
fn MxfOp1aMuxer::ber(self : MxfOp1aMuxer, len : Int32) -> Unit {
  if len < 128 {
    self.w8(len)
  } else {
    let mut size = 1
    let mut v = len
    while v >= 256 {
      v = v >> 8
      size = size + 1
    }
    self.w8(0x80 + size)
    for i = size - 1; i >= 0; i = i - 1 {
      self.w8((len >> (8 * i)) & 0xFF)
    }
  }
}

///|
/// `klv_encode_ber4_length`.
fn MxfOp1aMuxer::ber4(self : MxfOp1aMuxer, len : Int32) -> Unit {
  self.w8(0x83)
  self.w16((len >> 8) & 0xFFFF)
  self.w8(len & 0xFF)
}

///|
/// `klv_fill_size`: bytes of KLV fill that align `size` to the KAG.
fn mxf_mux_fill_size(size : Int64) -> Int64 {
  let pad = 512L - (size & 511L)
  if pad < 20 {
    pad + 512L
  } else {
    pad & 511L
  }
}

///|
/// `mxf_write_klv_fill` at the current output position.
fn MxfOp1aMuxer::klv_fill(self : MxfOp1aMuxer) -> Unit {
  let pad = mxf_mux_fill_size(self.out.length().to_int64())
  if pad > 0 {
    self.write(mxf_mux_klv_fill_key)
    let zeros = (pad - 20L).to_int()
    self.ber4(zeros)
    self.zeros(zeros)
  }
}

///|
/// `mxf_write_uuid`.
fn MxfOp1aMuxer::uuid(self : MxfOp1aMuxer, set_type : Int32, value : Int32) -> Unit {
  self.write(mxf_mux_uuid_base)
  self.w16(set_type)
  self.w32(value)
}

///|
/// `mxf_write_umid` with a zero material number (bit-exact mode).
fn MxfOp1aMuxer::umid(self : MxfOp1aMuxer, set_type : Int32) -> Unit {
  self.write(mxf_mux_umid_ul)
  self.zeros(18)
  self.w8(set_type)
}

///|
fn MxfOp1aMuxer::local_tag(self : MxfOp1aMuxer, size : Int32, tag : Int32) -> Unit {
  self.w16(tag)
  self.w16(size)
}

///|
/// `mxf_write_metadata_key`.
fn MxfOp1aMuxer::metadata_key(self : MxfOp1aMuxer, value : Int32) -> Unit {
  self.write(mxf_mux_header_metadata_key)
  self.w24(value)
}

///|
fn MxfOp1aMuxer::w24(self : MxfOp1aMuxer, v : Int32) -> Unit {
  self.w8((v >> 16) & 0xFF)
  self.w16(v & 0xFFFF)
}

///|
/// `mxf_write_refs_count`.
fn MxfOp1aMuxer::refs_count(self : MxfOp1aMuxer, count : Int32) -> Unit {
  self.w32(count)
  self.w32(16)
}

///|
/// `mxf_write_local_tag_utf16` for an ASCII string.
fn MxfOp1aMuxer::utf16_tag(self : MxfOp1aMuxer, tag : Int32, text : Bytes) -> Unit {
  self.local_tag((text.length() + 1) * 2, tag)
  for b in text {
    self.w16(b.to_int())
  }
  self.w16(0)
}

// ---------------------------------------------------------------------------
// header metadata
// ---------------------------------------------------------------------------

///|
fn MxfOp1aMuxer::has_audio(self : MxfOp1aMuxer) -> Bool {
  self.audio is Some(_)
}

///|
/// `DESCRIPTOR_COUNT(essence_container_count)`.
fn MxfOp1aMuxer::descriptor_count(self : MxfOp1aMuxer) -> Int32 {
  if self.has_audio() {
    3
  } else {
    1
  }
}

///|
/// `mxf_write_essence_container_refs`.
fn MxfOp1aMuxer::essence_container_refs(self : MxfOp1aMuxer) -> Unit {
  self.refs_count(self.descriptor_count())
  self.write(self.video.container_ul)
  if self.has_audio() {
    self.write(mxf_mux_aes3_container_ul)
    self.write(mxf_mux_multiple_desc_ul)
  }
}

///|
/// `mxf_write_primer_pack`: every batch tag but the unused ones.
fn MxfOp1aMuxer::write_primer_pack(self : MxfOp1aMuxer) -> Unit {
  let count = mxf_mux_tag_batch.length() - mxf_mux_unused_tags.length()
  self.write(mxf_mux_primer_pack_key)
  self.ber(count * 18 + 8)
  self.w32(count)
  self.w32(18)
  for (tag, ul) in mxf_mux_tag_batch {
    if !mxf_mux_unused_tags.contains(tag) {
      self.w16(tag)
      self.write(ul)
    }
  }
}

///|
fn MxfOp1aMuxer::write_preface(self : MxfOp1aMuxer) -> Unit {
  self.metadata_key(0x012F00)
  self.ber(138 + 16 * self.descriptor_count())
  self.local_tag(16, 0x3C0A)
  self.uuid(11, 0)
  self.local_tag(8, 0x3B02)
  self.w64(0L)
  self.local_tag(2, 0x3B05)
  self.w16(259)
  self.local_tag(4, 0x3B07)
  self.w32(1)
  self.local_tag(24, 0x3B06)
  self.refs_count(1)
  self.uuid(12, 0)
  self.local_tag(16, 0x3B03)
  self.uuid(13, 0)
  self.local_tag(16, 0x3B09)
  self.write(mxf_mux_op1a_ul)
  self.local_tag(8 + 16 * self.descriptor_count(), 0x3B0A)
  self.essence_container_refs()
  self.local_tag(8, 0x3B0B)
  self.w64(0L)
}

///|
/// `mxf_write_identification`: 100 bytes plus the four UTF-16 strings.
fn MxfOp1aMuxer::write_identification(self : MxfOp1aMuxer) -> Unit {
  let company = b"FFmpeg"

  let product = b"OP1a Muxer"

  let version = b"0.0.0"

  let platform = b"Lavf"

  let length = 100 +
    4 +
    2 * (company.length() + 1) +
    4 +
    2 * (product.length() + 1) +
    4 +
    2 * (version.length() + 1) +
    4 +
    2 * (platform.length() + 1)
  self.metadata_key(0x013000)
  self.ber(length)
  self.local_tag(16, 0x3C0A)
  self.uuid(12, 0)
  self.local_tag(16, 0x3C09)
  self.uuid(12, 1)
  self.utf16_tag(0x3C01, company)
  self.utf16_tag(0x3C02, product)
  // Product version: `store_version` writes zeros in bit-exact mode.
  self.local_tag(10, 0x3C03)
  self.zeros(10)
  self.utf16_tag(0x3C04, version)
  self.utf16_tag(0x3C08, platform)
  self.local_tag(16, 0x3C05)
  self.write(mxf_mux_product_uid)
  self.local_tag(8, 0x3C06)
  self.w64(0L)
  self.local_tag(10, 0x3C07)
  self.zeros(10)
}

///|
/// `mxf_write_content_storage`.
fn MxfOp1aMuxer::write_content_storage(self : MxfOp1aMuxer) -> Unit {
  self.metadata_key(0x011800)
  self.ber(92)
  self.local_tag(16, 0x3C0A)
  self.uuid(13, 0)
  self.local_tag(40, 0x1901)
  self.refs_count(2)
  self.uuid(1, 0)
  self.uuid(2, 1)
  self.local_tag(24, 0x1902)
  self.refs_count(1)
  self.uuid(16, 0)
}

///|
/// `mxf_write_track`, `mxf_write_sequence` and the structural component of
/// one track.  `stream` is -1 for the timecode track, else the stream index;
/// the material package's clips refer to the file package.
fn MxfOp1aMuxer::write_track(
  self : MxfOp1aMuxer,
  stream : Int32,
  instance : Int32,
  material : Bool,
) -> Unit {
  let data_ul = if stream < 0 {
    mxf_mux_smpte_12m_timecode_ul
  } else if stream == 0 {
    mxf_mux_video_data_ul
  } else {
    mxf_mux_audio_data_ul
  }
  self.metadata_key(0x013B00)
  self.ber(80)
  self.local_tag(16, 0x3C0A)
  self.uuid(9, instance)
  self.local_tag(4, 0x4801)
  self.w32(stream + 2)
  self.local_tag(4, 0x4804)
  if material || stream < 0 {
    self.w32(0)
  } else if stream == 0 {
    self.write(self.video.element_key[12:].to_owned())
  } else {
    self.write(mxf_mux_aes3_element_key[12:].to_owned())
  }
  self.local_tag(8, 0x4B01)
  self.w32(self.video.time_base_den)
  self.w32(self.video.time_base_num)
  self.local_tag(8, 0x4B02)
  self.w64(0L)
  self.local_tag(16, 0x4803)
  self.uuid(6, instance)
  self.metadata_key(0x010F00)
  self.ber(80)
  self.local_tag(16, 0x3C0A)
  self.uuid(6, instance)
  self.local_tag(16, 0x0201)
  self.write(data_ul)
  self.local_tag(8, 0x0202)
  self.w64(self.duration)
  self.local_tag(24, 0x1001)
  self.refs_count(1)
  if stream < 0 {
    self.uuid(4, instance)
  } else {
    self.uuid(3, instance)
  }
  if stream < 0 {
    // `mxf_write_timecode_component`.
    self.metadata_key(0x011400)
    self.ber(75)
    self.local_tag(16, 0x3C0A)
    self.uuid(4, instance)
    self.local_tag(16, 0x0201)
    self.write(data_ul)
    self.local_tag(8, 0x0202)
    self.w64(self.duration)
    self.local_tag(8, 0x1501)
    self.w64(0L)
    self.local_tag(2, 0x1502)
    self.w16(self.timecode_fps)
    self.local_tag(1, 0x1503)
    self.w8(0)
  } else {
    // `mxf_write_structural_component`.
    self.metadata_key(0x011100)
    self.ber(108)
    self.local_tag(16, 0x3C0A)
    self.uuid(3, instance)
    self.local_tag(16, 0x0201)
    self.write(data_ul)
    self.local_tag(8, 0x0202)
    self.w64(self.duration)
    self.local_tag(8, 0x1201)
    self.w64(0L)
    self.local_tag(32, 0x1101)
    if material {
      self.umid(1)
    } else {
      self.zeros(32)
    }
    self.local_tag(4, 0x1102)
    self.w32(if material { stream + 2 } else { 0 })
  }
}

///|
/// `mxf_write_generic_desc`: the file descriptor head.  Returns the value
/// position for `mxf_update_klv_size`.
fn MxfOp1aMuxer::write_generic_desc(
  self : MxfOp1aMuxer,
  key : Bytes,
  stream : Int32,
) -> Int32 {
  self.write(key)
  self.ber4(0)
  let pos = self.out.length()
  self.local_tag(16, 0x3C0A)
  self.uuid(14, stream)
  self.local_tag(4, 0x3006)
  self.w32(stream + 2)
  self.local_tag(8, 0x3001)
  if stream == 0 {
    self.w32(self.video.time_base_den)
    self.w32(self.video.time_base_num)
  } else {
    self.w32(48000)
    self.w32(1)
  }
  self.local_tag(16, 0x3004)
  self.write(
    if stream == 0 {
      self.video.container_ul
    } else {
      mxf_mux_aes3_container_ul
    },
  )
  pos
}

///|
/// `mxf_update_klv_size` for a set whose value starts at `pos`.
fn MxfOp1aMuxer::update_klv_size(self : MxfOp1aMuxer, pos : Int32) -> Unit {
  let size = self.out.length() - pos
  self.out[pos - 3] = ((size >> 16) & 0xFF).to_byte()
  self.out[pos - 2] = ((size >> 8) & 0xFF).to_byte()
  self.out[pos - 1] = (size & 0xFF).to_byte()
}

///|
/// CDCI descriptor for an 8-bit picture track and its optional sub-descriptor.
fn MxfOp1aMuxer::write_cdci_desc(self : MxfOp1aMuxer) -> Unit {
  let width = self.video.width
  let height = self.video.height
  let description = self.picture.unwrap()
  let interlaced = description.interlaced
  let pos = self.write_generic_desc(description.descriptor_key.unwrap_or(mxf_mux_cdci_descriptor_key), 0)
  // Stored width / height: 16x16 macroblocks.
  self.local_tag(4, 0x3203)
  self.w32((width + 15) / 16 * 16)
  self.local_tag(4, 0x3202)
  self.w32(((height + 15) / 16 * 16) >> interlaced)
  // Sampled width / height, sampled X / Y offset.
  self.local_tag(4, 0x3205)
  self.w32(width)
  self.local_tag(4, 0x3204)
  self.w32(height >> interlaced)
  self.local_tag(4, 0x3206)
  self.w32(0)
  self.local_tag(4, 0x3207)
  self.w32(0)
  // Display width / height, display X / Y offset.
  self.local_tag(4, 0x3209)
  self.w32(width)
  self.local_tag(4, 0x3208)
  self.w32(height >> interlaced)
  self.local_tag(4, 0x320A)
  self.w32(0)
  self.local_tag(4, 0x320B)
  self.w32(0)
  self.local_tag(4, 0x3301)
  self.w32(8)
  self.local_tag(4, 0x3302)
  self.w32(description.horizontal_subsampling)
  self.local_tag(4, 0x3308)
  self.w32(description.vertical_subsampling)
  // Color siting: unspecified.
  self.local_tag(1, 0x3303)
  self.w8(0xFF)
  self.local_tag(2, 0x3307)
  self.w16(0)
  if self.video.limited_range {
    self.local_tag(4, 0x3304)
    self.w32(16)
    self.local_tag(4, 0x3305)
    self.w32(235)
    self.local_tag(4, 0x3306)
    self.w32(225)
  }
  // Frame layout, video line map (none for this height), aspect ratio.
  self.local_tag(1, 0x320C)
  self.w8(interlaced)
  self.local_tag(16, 0x320D)
  self.w32(2)
  self.w32(4)
  self.w32(0)
  self.w32(0)
  self.local_tag(8, 0x320E)
  self.w32(description.aspect_num)
  self.w32(description.aspect_den)
  self.local_tag(16, 0x3201)
  self.write(description.codec_ul)
  if description.subdescriptor is Some(_) {
    self.local_tag(24, 0x8100)
    self.refs_count(1)
    self.uuid(20, 0)
  }
  self.update_klv_size(pos)
  if description.subdescriptor is Some((key, profile, level)) {
    self.write(key)
    self.ber4(0)
    let pos = self.out.length()
    self.local_tag(16, 0x3C0A)
    self.uuid(20, 0)
    self.local_tag(1, 0x8200)
    self.w8(0xFF)
    self.local_tag(1, 0x8201)
    self.w8(profile)
    self.local_tag(1, 0x8202)
    self.w8(level)
    self.update_klv_size(pos)
  }
}

///|
/// `mxf_write_aes3_desc` for 16/24-bit PCM.
fn MxfOp1aMuxer::write_aes3_desc(self : MxfOp1aMuxer, audio : MxfOp1aAudioConfig) -> Unit {
  let block_align = audio.channels * audio.bits / 8
  let pos = self.write_generic_desc(mxf_mux_aes3_descriptor_key, 1)
  self.local_tag(1, 0x3D02)
  self.w8(1)
  self.local_tag(8, 0x3D03)
  self.w32(48000)
  self.w32(1)
  self.local_tag(4, 0x3D07)
  self.w32(audio.channels)
  self.local_tag(4, 0x3D01)
  self.w32(audio.bits)
  self.local_tag(2, 0x3D0A)
  self.w16(block_align)
  self.local_tag(4, 0x3D09)
  self.w32(block_align * 48000)
  self.update_klv_size(pos)
}

///|
/// `mxf_write_multi_descriptor`.
fn MxfOp1aMuxer::write_multi_descriptor(self : MxfOp1aMuxer) -> Unit {
  self.metadata_key(0x014400)
  self.ber(96)
  self.local_tag(16, 0x3C0A)
  self.uuid(7, 0)
  self.local_tag(8, 0x3001)
  self.w32(self.video.time_base_den)
  self.w32(self.video.time_base_num)
  self.local_tag(16, 0x3004)
  self.write(mxf_mux_multiple_desc_ul)
  self.local_tag(40, 0x3F01)
  self.refs_count(2)
  self.uuid(14, 0)
  self.uuid(14, 1)
}

///|
/// `mxf_write_package` for the material package (instance 0) or the file
/// package (instance 1), which carries the descriptors.
fn MxfOp1aMuxer::write_package(self : MxfOp1aMuxer, material : Bool) -> Unit {
  let track_count = if self.has_audio() { 3 } else { 2 }
  self.metadata_key(if material { 0x013600 } else { 0x013700 })
  self.ber(
    if material {
      92 + 16 * track_count
    } else {
      112 + 16 * track_count
    },
  )
  self.local_tag(16, 0x3C0A)
  self.uuid(if material { 1 } else { 2 }, if material { 0 } else { 1 })
  self.local_tag(32, 0x4401)
  self.umid(if material { 0 } else { 1 })
  self.local_tag(8, 0x4405)
  self.w64(0L)
  self.local_tag(8, 0x4404)
  self.w64(0L)
  self.local_tag(track_count * 16 + 8, 0x4403)
  self.refs_count(track_count)
  // Track instance numbers keep counting across the packages.
  let first = if material { 0 } else { track_count }
  for i = 0; i < track_count; i = i + 1 {
    self.uuid(9, first + i)
  }
  if !material {
    // Descriptor reference.
    self.local_tag(16, 0x4701)
    if self.has_audio() {
      self.uuid(7, 0)
      self.write_multi_descriptor()
    } else {
      self.uuid(14, 0)
    }
  }
  self.write_track(-1, first, material)
  self.write_track(0, first + 1, material)
  if !material {
    self.write_cdci_desc()
  }
  if self.has_audio() {
    self.write_track(1, first + 2, material)
    if !material {
      match self.audio {
        Some(config) => self.write_aes3_desc(config)
        None => ()
      }
    }
  }
}

///|
/// `mxf_write_essence_container_data`.
fn MxfOp1aMuxer::write_essence_container_data(self : MxfOp1aMuxer) -> Unit {
  self.metadata_key(0x012300)
  self.ber(72)
  self.local_tag(16, 0x3C0A)
  self.uuid(16, 0)
  self.local_tag(32, 0x2701)
  self.umid(1)
  self.local_tag(4, 0x3F07)
  self.w32(1)
  self.local_tag(4, 0x3F06)
  self.w32(2)
}

///|
/// `mxf_write_partition` at the end of the output.
fn MxfOp1aMuxer::write_partition(
  self : MxfOp1aMuxer,
  key : Bytes,
  bodysid : Int32,
  indexsid : Int32,
  write_metadata : Bool,
) -> Unit {
  let streams = if self.has_audio() { 2 } else { 1 }
  let mut index_byte_count = 0
  if self.edit_units_count > 0 {
    index_byte_count = 85 +
      12 +
      (streams + 1) * 6 +
      12 +
      self.edit_units_count * 15
    index_byte_count = index_byte_count + 20
    index_byte_count = index_byte_count +
      mxf_mux_fill_size(index_byte_count.to_int64()).to_int()
  }
  let partition_offset = self.out.length().to_int64()
  let body_count = self.body_partition_offsets.length()
  if key == mxf_mux_body_partition_key {
    self.body_partition_offsets.push(partition_offset)
  }
  self.write(key)
  self.ber4(88 + 16 * self.descriptor_count())
  self.w16(1)
  self.w16(3)
  self.w32(512)
  self.w64(partition_offset)
  // PreviousPartition.
  if key == mxf_mux_body_partition_key && body_count > 0 {
    self.w64(self.body_partition_offsets[body_count - 1])
  } else if key == mxf_mux_footer_partition_key && body_count > 0 {
    self.w64(self.body_partition_offsets[body_count - 1])
  } else {
    self.w64(0L)
  }
  self.w64(self.footer_partition_offset)
  let header_byte_count_offset = self.out.length()
  self.w64(0L)
  self.w64(index_byte_count.to_int64())
  self.w32(if index_byte_count > 0 { indexsid } else { 0 })
  if bodysid > 0 && self.edit_units_count > 0 && body_count > 0 {
    self.w64(self.body_offset)
  } else {
    self.w64(0L)
  }
  self.w32(bodysid)
  self.write(mxf_mux_op1a_ul)
  self.essence_container_refs()
  if write_metadata {
    self.klv_fill()
    let start = self.out.length()
    self.write_primer_pack()
    self.klv_fill()
    self.write_preface()
    self.write_identification()
    self.write_content_storage()
    self.write_package(true)
    self.write_package(false)
    self.write_essence_container_data()
    let header_byte_count = self.out.length().to_int64() -
      start.to_int64() +
      mxf_mux_fill_size(self.out.length().to_int64())
    self.put64(header_byte_count_offset, header_byte_count)
  }
}

// ---------------------------------------------------------------------------
// body
// ---------------------------------------------------------------------------

///|
/// `mxf_write_system_item`.
fn MxfOp1aMuxer::write_system_item(self : MxfOp1aMuxer) -> Unit {
  let frame = self.last_indexed_edit_unit + self.edit_units_count
  self.write(mxf_mux_system_metadata_pack_key)
  self.ber4(57)
  // UL, user date/time stamp, picture present, plus sound when there is audio.
  self.w8(if self.has_audio() { 0x5C } else { 0x58 })
  self.w8(self.content_package_rate)
  self.w8(0)
  self.w16(0)
  self.w16(frame & 0xFFFF)
  if self.has_audio() {
    self.write(mxf_mux_multiple_desc_ul)
  } else {
    self.write(self.video.container_ul)
  }
  self.w8(0)
  self.w64(0L)
  self.w64(0L)
  // SMPTE 12M time code as BCD hh:mm:ss:ff (`av_timecode_get_smpte`).
  self.w8(0x81)
  let fps = self.timecode_fps
  let ff = frame % fps
  let ss = frame / fps % 60
  let mm = frame / (fps * 60) % 60
  let hh = frame / (fps * 3600) % 24
  // BCD digits of a field: tens to the nibble above `shift`.
  fn bcd(d : Int32, shift : Int32) -> Int32 {
    ((d / 10) << (shift + 4)) | ((d % 10) << shift)
  }
  self.w32(bcd(ff, 24) | bcd(ss, 16) | bcd(mm, 8) | bcd(hh, 0))
  self.w32(0)
  self.w64(0L)
  self.write(mxf_mux_system_metadata_package_set_key)
  self.ber4(35)
  self.w8(0x83)
  self.w16(0x20)
  self.umid(1)
}

///|
/// `mxf_write_index_table_segment` for the edit units written so far.
fn MxfOp1aMuxer::write_index_table_segment(self : MxfOp1aMuxer) -> Unit {
  let count = self.edit_units_count
  if count == 0 {
    return
  }
  let streams = if self.has_audio() { 2 } else { 1 }
  self.write(mxf_mux_index_table_segment_key)
  self.ber4(0)
  let pos = self.out.length()
  let mut key_index = self.last_key_index
  let base = self.index_entries.length() - count
  self.local_tag(16, 0x3C0A)
  self.uuid(15, self.last_indexed_edit_unit)
  self.local_tag(8, 0x3F0B)
  self.w32(self.video.time_base_den)
  self.w32(self.video.time_base_num)
  self.local_tag(8, 0x3F0C)
  self.w64(self.last_indexed_edit_unit.to_int64())
  self.local_tag(8, 0x3F0D)
  self.w64(count.to_int64())
  self.local_tag(4, 0x3F05)
  self.w32(0)
  self.local_tag(4, 0x3F06)
  self.w32(2)
  self.local_tag(4, 0x3F07)
  self.w32(1)
  // Slice count - 1.
  self.local_tag(1, 0x3F08)
  self.w8(1)
  // Delta entry array: the system item, then one entry per stream.
  self.local_tag(8 + (streams + 1) * 6, 0x3F09)
  self.w32(streams + 1)
  self.w32(6)
  self.w8(0)
  self.w8(0)
  self.w32(0)
  self.w8(if self.video.reordered { 0xff } else { 0 })
  self.w8(0)
  self.w32(512)
  if streams == 2 {
    self.w8(0)
    self.w8(1)
    self.w32(0)
  }
  self.local_tag(8 + count * 15, 0x3F0A)
  self.w32(count)
  self.w32(15)
  for i = 0; i < count; i = i + 1 {
    let entry = self.index_entries[base + i]
    // I-frame: the start of a GOP.
    if (entry.flags & 0x33) == 0 {
      self.last_key_index = key_index
      key_index = i
    }
    let offset : Int32 = if (entry.flags & 0x30) == 0x30 {
      self.last_key_index - i
    } else {
      if (entry.flags & 0x20) == 0x20 {
        self.last_key_index = key_index
      }
      key_index - i
    }
    if (entry.flags & 0x33) == 0 && (entry.flags & 0x40) != 0 {
      entry.flags = entry.flags | 0x80
    }
    self.w8(entry.temporal_offset & 0xFF)
    self.w8(offset & 0xFF)
    self.w8(entry.flags)
    self.w64(entry.offset)
    self.w32(if streams == 2 { entry.slice_offset } else { 0 })
  }
  self.last_key_index = key_index - count
  self.last_indexed_edit_unit = self.last_indexed_edit_unit + count
  self.edit_units_count = 0
  self.update_klv_size(pos)
}

///|
/// One audio edit unit: the AES3 element with `size` bytes of samples
/// (`mxf_write_packet` for a non-video stream).
fn MxfOp1aMuxer::write_audio_block(
  self : MxfOp1aMuxer,
  data : Bytes,
  size : Int32,
) -> Unit {
  self.klv_fill()
  let entry = self.index_entries.length() - 1
  if entry >= 0 {
    self.index_entries[entry].slice_offset = (self.body_offset -
    self.index_entries[entry].offset).to_int()
  }
  self.write(mxf_mux_aes3_element_key)
  self.ber4(size)
  for i = 0; i < size; i = i + 1 {
    self.out.push(data[i])
  }
  let total = (20 + size).to_int64()
  self.body_offset = self.body_offset + total + mxf_mux_fill_size(total)
}

// ---------------------------------------------------------------------------
// public interface
// ---------------------------------------------------------------------------

///|
/// Create a muxer.  The frame rate has to be one of the MXF content package
/// rates; audio is 48 kHz PCM with 1-8 channels of 16 or 24 bits.
pub fn MxfOp1aMuxer::new(
  video : MxfOp1aVideoConfig,
  audio~ : MxfOp1aAudioConfig? = None,
) -> Result[MxfOp1aMuxer, String] {
  let mut rate = 0
  for (code, num, den) in mxf_mux_content_package_rates {
    if num == video.time_base_num && den == video.time_base_den {
      rate = code
    }
  }
  if rate == 0 {
    return Err("mxf: unsupported frame rate")
  }
  if video.width <= 0 || video.height <= 0 {
    return Err("mxf: invalid picture size")
  }
  if video.container_ul.length() != 16 || video.element_key.length() != 16 {
    return Err("mxf: invalid picture essence labels")
  }
  let mut frame_size = 0
  match audio {
    None => ()
    Some(config) => {
      if config.channels < 1 || config.channels > 8 {
        return Err("mxf: 1 to 8 audio channels")
      }
      if config.bits != 16 && config.bits != 24 {
        return Err("mxf: 16 or 24 bit audio")
      }
      // Samples of one edit unit, rounded up (`av_rescale_rnd`).
      let rate = (48000 * video.time_base_num + video.time_base_den - 1) /
        video.time_base_den
      frame_size = config.channels * rate * config.bits / 8
    }
  }
  let audio_frame_size = if audio is Some(_) { frame_size } else { 0 }
  let muxer : MxfOp1aMuxer = {
    video,
    audio,
    out: [],
    header_written: false,
    content_package_rate: rate,
    timecode_fps: (video.time_base_den + video.time_base_num / 2) /
    video.time_base_num,
    picture: None,
    index_entries: [],
    edit_units_count: 0,
    last_indexed_edit_unit: 0,
    last_key_index: 0,
    body_offset: 0L,
    body_partition_offsets: [],
    footer_partition_offset: 0L,
    duration: -1L,
    audio_frame_size,
  }
  Ok(muxer)
}

///|
/// Write audio for the previous picture edit unit.
pub fn MxfOp1aMuxer::write_pcm(
  self : MxfOp1aMuxer,
  data : Bytes,
) -> Result[Unit, String] {
  match self.audio {
    None => return Err("mxf: no audio stream")
    Some(config) =>
      if data.length() % (config.channels * (config.bits / 8)) != 0 {
        return Err("mxf: partial sample")
      }
  }
  if !self.header_written {
    return Err("mxf: write a picture before audio")
  }
  let frame = self.audio_frame_size
  let mut offset = 0
  while offset < data.length() {
    let size = if data.length() - offset > frame {
      frame
    } else {
      data.length() - offset
    }
    self.write_audio_block(data[offset:offset + size].to_owned(), size)
    offset = offset + size
  }
  return Ok(())
}

///|
pub fn MxfOp1aMuxer::write_picture(
  self : MxfOp1aMuxer,
  data : Bytes,
  picture : MxfOp1aPictureDescription,
  flags : Int32,
  temporal_offset? : Int32 = 0,
) -> Result[Unit, String] {
  // First picture: close the header with its fill item, then open the body.
  if !self.header_written {
    if picture.codec_ul.length() != 16 || data.is_empty() {
      return Err("mxf: missing picture description or essence")
    }
    self.picture = Some(picture)
    self.write_partition(mxf_mux_header_closed_partition_key, 0, 0, true)
    self.klv_fill()
    self.header_written = true
  }
  // A new body partition and index table segment at each GOP start.
  if (
      self.edit_units_count == 0 ||
      self.edit_units_count > mxf_mux_edit_units_per_body
    ) &&
    (flags & 0x33) == 0 {
    self.klv_fill()
    self.write_partition(mxf_mux_body_partition_key, 1, 2, false)
    self.klv_fill()
    self.write_index_table_segment()
  }
  self.klv_fill()
  self.write_system_item()
  self.index_entries.push({ offset: self.body_offset, flags, slice_offset: 0, temporal_offset, })
  self.body_offset = self.body_offset + 512L
  self.edit_units_count = self.edit_units_count + 1
  self.klv_fill()
  self.write(self.video.element_key)
  self.ber4(data.length())
  self.write(data)
  let total = (20 + data.length()).to_int64()
  self.body_offset = self.body_offset + total + mxf_mux_fill_size(total)
  Ok(())
}

///|
/// Write the footer and return the complete file.
pub fn MxfOp1aMuxer::finish(self : MxfOp1aMuxer) -> Result[Bytes, String] {
  if !self.header_written {
    return Err("mxf: no video frame written")
  }
  self.duration = (self.last_indexed_edit_unit + self.edit_units_count).to_int64()
  self.klv_fill()
  self.footer_partition_offset = self.out.length().to_int64()
  self.write_partition(mxf_mux_footer_partition_key, 0, 2, false)
  self.klv_fill()
  self.write_index_table_segment()
  self.klv_fill()
  self.write_random_index_pack()
  // Rewrite the header: closed partition with the real duration, and the
  // footer offset in every body partition.
  let body = self.out
  self.out = []
  self.write_partition(mxf_mux_header_closed_partition_key, 0, 0, true)
  let header = self.out
  self.out = body
  for i = 0; i < header.length(); i = i + 1 {
    self.out[i] = header[i]
  }
  for offset in self.body_partition_offsets {
    let pos = (offset + 44L).to_int()
    let mut value = self.footer_partition_offset
    for i = 0; i < 8; i = i + 1 {
      self.out[pos + 7 - i] = (value & 0xFFL).to_byte()
      value = value >> 8
    }
  }
  Ok(Bytes::from_array(self.out))
}

///|
pub fn MxfOp1aMuxer::partition_count(self : MxfOp1aMuxer) -> Int {
  self.body_partition_offsets.length()
}

///|
pub fn MxfOp1aMuxer::duration(self : MxfOp1aMuxer) -> Int64 {
  self.duration
}

///|
/// `mxf_write_random_index_pack`.
fn MxfOp1aMuxer::write_random_index_pack(self : MxfOp1aMuxer) -> Unit {
  let pos = self.out.length()
  self.write(mxf_mux_random_index_pack_key)
  self.ber(28 + 12 * self.body_partition_offsets.length())
  self.w32(0)
  self.w64(0L)
  for offset in self.body_partition_offsets {
    self.w32(1)
    self.w64(offset)
  }
  self.w32(0)
  self.w64(self.footer_partition_offset)
  self.w32(self.out.length() - pos + 4)
}
