///|
/// MXF (OP1a) muxer for one H.264 video stream and optional 16/24-bit PCM
/// audio, following FFmpeg 9.0.3 `libavformat/mxfenc.c` in its `-bitexact`
/// mode: the identification carries FFmpeg's fixed names with a zero
/// version, and UMIDs and dates are zero.
///
/// The output layout is the one of `mxf_write_packet`: a header partition
/// (primer pack and metadata sets), one body partition per GOP (at most 250
/// edit units) each followed by its index table segment, one edit unit per
/// video frame (system item, picture, audio block) aligned to the 512-byte
/// KAG, and a footer partition with the last index table segment and the
/// random index pack.
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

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
let mxf_mux_avc_subdescriptor_key : Bytes = b"\x06\x0E\x2B\x34\x02\x53\x01\x01\x0D\x01\x01\x01\x01\x01\x6E\x00"

///|
let mxf_mux_product_uid : Bytes = b"\xAD\xAB\x44\x24\x2f\x25\x4d\xc7\x92\xff\x29\xbd\x00\x0c\x00\x02"

///|
let mxf_mux_uuid_base : Bytes = b"\xAD\xAB\x44\x24\x2f\x25\x4d\xc7\x92\xff"

///|
let mxf_mux_umid_ul : Bytes = b"\x06\x0A\x2B\x34\x01\x01\x01\x05\x01\x01\x0D\x00\x13"

///|
// `mxf_essence_container_uls[INDEX_H264]` and the AES3 entry used for PCM.
let mxf_mux_h264_container_ul : Bytes = b"\x06\x0E\x2B\x34\x04\x01\x01\x0A\x0D\x01\x03\x01\x02\x10\x60\x01"

///|
let mxf_mux_h264_element_key : Bytes = b"\x06\x0E\x2B\x34\x01\x02\x01\x01\x0D\x01\x03\x01\x15\x01\x05\x00"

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
// `mxf_h264_codec_uls`: (profile_idc, constraint_set3 intra flag it expects
// or -1, UL) of the long-GoP rows; the AVC-Intra rows select a fixed frame
// size and are not ported.
let mxf_mux_h264_codec_uls : Array[(Int32, Int32, Bytes)] = [
  (66, -1, b"\x06\x0E\x2B\x34\x04\x01\x01\x0A\x04\x01\x02\x02\x01\x31\x11\x01"),
  (77, -1, b"\x06\x0E\x2B\x34\x04\x01\x01\x0A\x04\x01\x02\x02\x01\x31\x20\x01"),
  (88, -1, b"\x06\x0E\x2B\x34\x04\x01\x01\x0A\x04\x01\x02\x02\x01\x31\x30\x01"),
  (100, -1, b"\x06\x0E\x2B\x34\x04\x01\x01\x0A\x04\x01\x02\x02\x01\x31\x40\x01"),
  (110, -1, b"\x06\x0E\x2B\x34\x04\x01\x01\x0A\x04\x01\x02\x02\x01\x31\x50\x01"),
  (122, -1, b"\x06\x0E\x2B\x34\x04\x01\x01\x0A\x04\x01\x02\x02\x01\x31\x60\x01"),
  (244, -1, b"\x06\x0E\x2B\x34\x04\x01\x01\x0A\x04\x01\x02\x02\x01\x31\x70\x01"),
  (110, 1, b"\x06\x0E\x2B\x34\x04\x01\x01\x0A\x04\x01\x02\x02\x01\x32\x20\x01"),
  (122, 1, b"\x06\x0E\x2B\x34\x04\x01\x01\x0A\x04\x01\x02\x02\x01\x32\x30\x01"),
  (244, 1, b"\x06\x0E\x2B\x34\x04\x01\x01\x0D\x04\x01\x02\x02\x01\x32\x40\x01"),
  (44, -1, b"\x06\x0E\x2B\x34\x04\x01\x01\x0D\x04\x01\x02\x02\x01\x32\x50\x01"),
]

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
/// The H.264 stream: Annex B frames, one access unit per packet.
pub struct MxfVideoConfig {
  width : Int32
  height : Int32
  /// The frame rate as the track time base (`1 / 25` is 25 fps).
  time_base_num : Int32
  time_base_den : Int32
  /// Write the limited-range reference levels 16 / 235 / 225 (`tv` range).
  limited_range : Bool
}

///|
/// H.264 pictures of `width` x `height` at the frame rate `time_base_num /
/// time_base_den` (1 / 25 is 25 fps), in limited range.
pub fn MxfVideoConfig::new(
  width : Int32,
  height : Int32,
  time_base_num : Int32,
  time_base_den : Int32,
) -> MxfVideoConfig {
  { width, height, time_base_num, time_base_den, limited_range: true, }
}

///|
/// One PCM stream: 48 kHz little-endian 16- or 24-bit samples.
pub struct MxfAudioConfig {
  channels : Int32
  /// 16 or 24.
  bits : Int32
}

///|
/// A PCM stream with `channels` channels of `bits` (16 or 24) bits.
pub fn MxfAudioConfig::new(channels : Int32, bits : Int32) -> MxfAudioConfig {
  { channels, bits, }
}

///|
/// One index entry (`MXFIndexEntry`): byte offset of the edit unit in the
/// body, the H.264 picture flags and the audio slice offset within the unit.
struct MxfMuxIndexEntry {
  offset : Int64
  mut flags : Int32
  mut slice_offset : Int32
}

///|
pub struct MxfMuxer {
  video : MxfVideoConfig
  audio : MxfAudioConfig?
  mut out : Array[Byte]
  mut header_written : Bool
  content_package_rate : Int32
  timecode_fps : Int32
  // From the first SPS in the stream (`mxf_parse_h264_frame`).
  mut codec_ul : Bytes
  mut profile : Int32
  mut level : Int32
  mut interlaced : Int32
  mut aspect_num : Int32
  mut aspect_den : Int32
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
fn MxfMuxer::w8(self : MxfMuxer, v : Int32) -> Unit {
  self.out.push(v.to_byte())
}

///|
fn MxfMuxer::w16(self : MxfMuxer, v : Int32) -> Unit {
  self.w8((v >> 8) & 0xFF)
  self.w8(v & 0xFF)
}

///|
fn MxfMuxer::w32(self : MxfMuxer, v : Int32) -> Unit {
  self.w16((v >> 16) & 0xFFFF)
  self.w16(v & 0xFFFF)
}

///|
fn MxfMuxer::w64(self : MxfMuxer, v : Int64) -> Unit {
  self.w32(((v >> 32) & 0xFFFFFFFFL).to_int())
  self.w32((v & 0xFFFFFFFFL).to_int())
}

///|
fn MxfMuxer::zeros(self : MxfMuxer, count : Int32) -> Unit {
  for _i = 0; _i < count; _i = _i + 1 {
    self.w8(0)
  }
}

///|
fn MxfMuxer::write(self : MxfMuxer, data : Bytes) -> Unit {
  for b in data {
    self.out.push(b)
  }
}

///|
fn MxfMuxer::put64(self : MxfMuxer, pos : Int32, v : Int64) -> Unit {
  for i = 0; i < 8; i = i + 1 {
    self.out[pos + i] = ((v >> (8 * (7 - i))) & 0xFFL).to_byte()
  }
}

///|
/// `klv_encode_ber_length`: the shortest BER encoding.
fn MxfMuxer::ber(self : MxfMuxer, len : Int32) -> Unit {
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
fn MxfMuxer::ber4(self : MxfMuxer, len : Int32) -> Unit {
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
fn MxfMuxer::klv_fill(self : MxfMuxer) -> Unit {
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
fn MxfMuxer::uuid(self : MxfMuxer, set_type : Int32, value : Int32) -> Unit {
  self.write(mxf_mux_uuid_base)
  self.w16(set_type)
  self.w32(value)
}

///|
/// `mxf_write_umid` with a zero material number (bit-exact mode).
fn MxfMuxer::umid(self : MxfMuxer, set_type : Int32) -> Unit {
  self.write(mxf_mux_umid_ul)
  self.zeros(18)
  self.w8(set_type)
}

///|
fn MxfMuxer::local_tag(self : MxfMuxer, size : Int32, tag : Int32) -> Unit {
  self.w16(tag)
  self.w16(size)
}

///|
/// `mxf_write_metadata_key`.
fn MxfMuxer::metadata_key(self : MxfMuxer, value : Int32) -> Unit {
  self.write(mxf_mux_header_metadata_key)
  self.w24(value)
}

///|
fn MxfMuxer::w24(self : MxfMuxer, v : Int32) -> Unit {
  self.w8((v >> 16) & 0xFF)
  self.w16(v & 0xFFFF)
}

///|
/// `mxf_write_refs_count`.
fn MxfMuxer::refs_count(self : MxfMuxer, count : Int32) -> Unit {
  self.w32(count)
  self.w32(16)
}

///|
/// `mxf_write_local_tag_utf16` for an ASCII string.
fn MxfMuxer::utf16_tag(self : MxfMuxer, tag : Int32, text : Bytes) -> Unit {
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
fn MxfMuxer::has_audio(self : MxfMuxer) -> Bool {
  self.audio is Some(_)
}

///|
/// `DESCRIPTOR_COUNT(essence_container_count)`.
fn MxfMuxer::descriptor_count(self : MxfMuxer) -> Int32 {
  if self.has_audio() {
    3
  } else {
    1
  }
}

///|
/// `mxf_write_essence_container_refs`.
fn MxfMuxer::essence_container_refs(self : MxfMuxer) -> Unit {
  self.refs_count(self.descriptor_count())
  self.write(mxf_mux_h264_container_ul)
  if self.has_audio() {
    self.write(mxf_mux_aes3_container_ul)
    self.write(mxf_mux_multiple_desc_ul)
  }
}

///|
/// `mxf_write_primer_pack`: every batch tag but the unused ones.
fn MxfMuxer::write_primer_pack(self : MxfMuxer) -> Unit {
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
fn MxfMuxer::write_preface(self : MxfMuxer) -> Unit {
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
fn MxfMuxer::write_identification(self : MxfMuxer) -> Unit {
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
fn MxfMuxer::write_content_storage(self : MxfMuxer) -> Unit {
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
fn MxfMuxer::write_track(
  self : MxfMuxer,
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
    self.write(mxf_mux_h264_element_key[12:].to_owned())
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
fn MxfMuxer::write_generic_desc(
  self : MxfMuxer,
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
      mxf_mux_h264_container_ul
    } else {
      mxf_mux_aes3_container_ul
    },
  )
  pos
}

///|
/// `mxf_update_klv_size` for a set whose value starts at `pos`.
fn MxfMuxer::update_klv_size(self : MxfMuxer, pos : Int32) -> Unit {
  let size = self.out.length() - pos
  self.out[pos - 3] = ((size >> 16) & 0xFF).to_byte()
  self.out[pos - 2] = ((size >> 8) & 0xFF).to_byte()
  self.out[pos - 1] = (size & 0xFF).to_byte()
}

///|
/// `mxf_write_cdci_desc` for H.264: 4:2:0 8-bit pictures with one AVC
/// sub-descriptor (`mxf_write_generic_picture_desc` keeps only the tags
/// written for this stream).
fn MxfMuxer::write_cdci_desc(self : MxfMuxer) -> Unit {
  let width = self.video.width
  let height = self.video.height
  let interlaced = self.interlaced
  let pos = self.write_generic_desc(mxf_mux_cdci_descriptor_key, 0)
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
  self.w32(2)
  self.local_tag(4, 0x3308)
  self.w32(2)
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
  self.w32(self.aspect_num)
  self.w32(self.aspect_den)
  self.local_tag(16, 0x3201)
  self.write(self.codec_ul)
  self.local_tag(24, 0x8100)
  self.refs_count(1)
  self.uuid(20, 0)
  self.update_klv_size(pos)
  // `mxf_write_avc_subdesc`.
  self.write(mxf_mux_avc_subdescriptor_key)
  self.ber4(0)
  let pos = self.out.length()
  self.local_tag(16, 0x3C0A)
  self.uuid(20, 0)
  self.local_tag(1, 0x8200)
  self.w8(0xFF)
  self.local_tag(1, 0x8201)
  self.w8(self.profile)
  self.local_tag(1, 0x8202)
  self.w8(self.level)
  self.update_klv_size(pos)
}

///|
/// `mxf_write_aes3_desc` for 16/24-bit PCM.
fn MxfMuxer::write_aes3_desc(self : MxfMuxer, audio : MxfAudioConfig) -> Unit {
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
fn MxfMuxer::write_multi_descriptor(self : MxfMuxer) -> Unit {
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
fn MxfMuxer::write_package(self : MxfMuxer, material : Bool) -> Unit {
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
fn MxfMuxer::write_essence_container_data(self : MxfMuxer) -> Unit {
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
fn MxfMuxer::write_partition(
  self : MxfMuxer,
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
fn MxfMuxer::write_system_item(self : MxfMuxer) -> Unit {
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
    self.write(mxf_mux_h264_container_ul)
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
fn MxfMuxer::write_index_table_segment(self : MxfMuxer) -> Unit {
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
  self.w8(0)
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
    self.w8(0)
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
fn MxfMuxer::write_audio_block(
  self : MxfMuxer,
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
/// The SPS of the first frame: profile, level, interlace, aspect ratio and
/// the picture essence coding UL (`mxf_parse_h264_frame`).  Later frames only
/// yield their index flags.
fn MxfMuxer::h264_frame_flags(
  self : MxfMuxer,
  data : Bytes,
) -> Result[Int32, String] {
  let pkt = match @libavcodec.ff_h2645_packet_split_annexb_h264(data) {
    Ok(v) => v
    Err(e) => return Err("mxf: h264 frame: " + e)
  }
  let mut flags = 0
  let mut has_sps = false
  let mut sps : @libavcodec.H264Sps? = None
  for nal in pkt.nals {
    if nal.nal_type == 7 {
      flags = flags | 0x40
      if self.codec_ul.length() == 0 {
        let gb = @libavcodec.BitReader::with_size(nal.data, nal.size_bits)
        gb.skip(8)
        let ps = @libavcodec.new_h264_param_sets()
        match @libavcodec.ff_h264_decode_seq_parameter_set(gb, ps, false) {
          Ok(_) => ()
          Err(_) => return Err("mxf: h264 frame: error parsing sps")
        }
        for candidate in ps.sps_list {
          if candidate is Some(_) {
            sps = candidate
          }
        }
        has_sps = true
      }
    } else if nal.nal_type == 8 {
      if (flags & 0x40) != 0 {
        flags = flags | 0x80
      }
    } else if nal.nal_type == 5 {
      flags = flags | 0x04
      break
    } else if nal.nal_type == 1 {
      let gb = @libavcodec.BitReader::with_size(nal.data, nal.size_bits)
      gb.skip(8)
      ignore(gb.read_ue_long())
      let slice_type = (gb.read_ue_long() % 5UL).to_int()
      if slice_type == 0 {
        flags = flags | 0x26
      } else if slice_type == 1 {
        flags = flags | 0x33
      }
      break
    }
  }
  if self.codec_ul.length() == 0 && has_sps {
    match sps {
      None => ()
      Some(sps) => {
        self.interlaced = if sps.frame_mbs_only_flag != 0 { 0 } else { 1 }
        self.profile = sps.profile_idc
        self.level = sps.level_idc
        let intra_only = (sps.constraint_set_flags >> 3) & 1
        for (profile, wants_intra, ul) in mxf_mux_h264_codec_uls {
          if profile == sps.profile_idc &&
            (wants_intra < 0 || wants_intra == intra_only) {
            self.codec_ul = ul
          }
        }
        // Display aspect ratio: width / height times the sample aspect ratio.
        let mut num = self.video.width * sps.vui.sar_num
        let mut den = self.video.height * sps.vui.sar_den
        let mut a = num
        let mut b = den
        while b != 0 {
          let t = a % b
          a = b
          b = t
        }
        if a > 1 {
          num = num / a
          den = den / a
        }
        self.aspect_num = num
        self.aspect_den = den
      }
    }
    if self.codec_ul.length() == 0 {
      return Err("mxf: h264 profile not supported")
    }
  }
  if self.codec_ul.length() == 0 {
    return Err("mxf: the first frame carries no SPS")
  }
  Ok(flags)
}

///|
/// Create a muxer.  The frame rate has to be one of the MXF content package
/// rates; audio is 48 kHz PCM with 1-8 channels of 16 or 24 bits.
pub fn MxfMuxer::new(
  video : MxfVideoConfig,
  audio~ : MxfAudioConfig? = None,
) -> Result[MxfMuxer, String] {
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
  let aspect_gcd = mxf_mux_gcd(video.width, video.height)
  let muxer : MxfMuxer = {
    video,
    audio,
    out: [],
    header_written: false,
    content_package_rate: rate,
    timecode_fps: (video.time_base_den + video.time_base_num / 2) /
    video.time_base_num,
    codec_ul: b"",
    profile: 0,
    level: 0,
    interlaced: 0,
    // `sample_aspect_ratio` is unset: `mxf_init` leaves 1 / 1 unless the
    // SPS VUI says otherwise.
    aspect_num: video.width / aspect_gcd,
    aspect_den: video.height / aspect_gcd,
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
  // The header is rebuilt with the real values by `finish`; its size only
  // depends on the stream layout, so a placeholder reserves the space.
  muxer.codec_ul = mxf_mux_h264_codec_uls[0].2
  muxer.write_partition(mxf_mux_header_closed_partition_key, 0, 0, true)
  muxer.codec_ul = b""
  Ok(muxer)
}

///|
fn mxf_mux_gcd(a : Int32, b : Int32) -> Int32 {
  let mut a = a
  let mut b = b
  while b != 0 {
    let t = a % b
    a = b
    b = t
  }
  a
}

///|
/// Write one H.264 access unit (stream 0) or a run of whole PCM samples
/// (stream 1).  Like the FFmpeg interleave, an audio element follows the
/// picture of its edit unit, so audio goes in between the pictures it
/// belongs to; a run longer than one frame splits into several elements.
pub fn MxfMuxer::write_packet(
  self : MxfMuxer,
  stream_index : Int32,
  data : Bytes,
) -> Result[Unit, String] {
  if stream_index == 1 {
    match self.audio {
      None => return Err("mxf: no audio stream")
      Some(config) =>
        if data.length() % (config.bits / 8) != 0 {
          return Err("mxf: partial sample")
        }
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
  if stream_index != 0 {
    return Err("mxf: unknown stream")
  }
  let flags = match self.h264_frame_flags(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  // First picture: close the header with its fill item, then open the body.
  if !self.header_written {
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
  self.index_entries.push({ offset: self.body_offset, flags, slice_offset: 0, })
  self.body_offset = self.body_offset + 512L
  self.edit_units_count = self.edit_units_count + 1
  self.klv_fill()
  self.write(mxf_mux_h264_element_key)
  self.ber4(data.length())
  self.write(data)
  let total = (20 + data.length()).to_int64()
  self.body_offset = self.body_offset + total + mxf_mux_fill_size(total)
  Ok(())
}

///|
/// Write the footer and return the complete file.
pub fn MxfMuxer::finish(self : MxfMuxer) -> Result[Bytes, String] {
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
/// `mxf_write_random_index_pack`.
fn MxfMuxer::write_random_index_pack(self : MxfMuxer) -> Unit {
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
