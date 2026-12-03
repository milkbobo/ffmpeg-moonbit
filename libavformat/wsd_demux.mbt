///|
/// Wideband Single-bit Data (WSD) 1-bit DSD container demuxer, ported from
/// FFmpeg 9.0.3 `libavformat/wsddec.c`.
///
/// Supports version 1.0 (fixed `0x80`/`0x800` text/data offsets) and version
/// 1.1+ (header-specified offsets), SMPTE BCD `playback_time` metadata,
/// WSD channel-assignment bitmask mapping, all 10 fixed-width text metadata
/// fields, and interleaved `dsd_msbf` packet indexing compatible with
/// `DsdTrack` and `@libavcodec.dsd_decoder_new`.
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
/// Parsed Wideband Single-bit Data (`.wsd`) container header and packet index.
pub struct WsdDemux {
  version_major : Int32
  version_minor : Int32
  codec : String
  sample_rate : Int32
  channels : Int32
  bit_rate : Int64
  channel_mask : UInt64
  playback_time : String
  text_offset : Int32
  data_offset : Int32
  emphasis : UInt32
  tags : Array[(String, String)]
  track : DsdTrack
}

///|
/// Probe a WSD (`1bit`) header, mirroring FFmpeg `wsd_probe`.
pub fn av_wsd_probe(data : Bytes) -> Bool {
  if data.length() < 45 || !pb_match(data, 0, "1bit") {
    return false
  }
  if pb_be32(data, 36) == 0U || data[44] == b'\x00' {
    return false
  }
  // Mirrors FFmpeg `wsd_probe`: p->buf[0] ('1' == 0x31 >= 0x10) requires
  // text_offset >= 0x80 and data_offset >= 0x80.
  if pb_be32(data, 20) < 0x80U || pb_be32(data, 24) < 0x80U {
    return false
  }
  true
}

///|
fn wsd_bcd2uint(bcd : Int32) -> Int32 {
  let low = bcd & 0x0F
  let high = (bcd >> 4) & 0x0F
  if low > 9 || high > 9 {
    0
  } else {
    low + 10 * high
  }
}

///|
fn wsd_two_digits(v : Int32) -> String {
  let d1 = (v / 10) % 10
  let d0 = v % 10
  let sb = StringBuilder()
  sb.write_char((0x30 + d1).unsafe_to_char())
  sb.write_char((0x30 + d0).unsafe_to_char())
  sb.to_string()
}

///|
/// Format the 24-bit SMPTE BCD `playback_time` field identically to FFmpeg
/// `av_timecode_make_smpte_tc_string2(..., {1,1}, rb32 & 0x00ffffff, 1, 1)`.
fn wsd_format_playback_time(raw : UInt32) -> String {
  let tc = (raw & 0x00FFFFFFU).reinterpret_as_int()
  let hh = wsd_bcd2uint(tc & 0x3F)
  let mm = wsd_bcd2uint((tc >> 8) & 0x7F)
  let ss = wsd_bcd2uint((tc >> 16) & 0x7F)
  let ff = wsd_bcd2uint((tc >> 24) & 0x3F)
  wsd_two_digits(hh) +
  ":" +
  wsd_two_digits(mm) +
  ":" +
  wsd_two_digits(ss) +
  ":" +
  wsd_two_digits(ff)
}

///|
/// Map one WSD channel-assignment bit to its FFmpeg `AV_CH_*` bitmask.
fn wsd_channel_bit_mask(bit : Int32) -> UInt64 {
  match bit {
    2 => 0x00000020UL // AV_CH_BACK_RIGHT
    4 => 0x00000100UL // AV_CH_BACK_CENTER
    6 => 0x00000010UL // AV_CH_BACK_LEFT
    24 => 0x00000008UL // AV_CH_LOW_FREQUENCY
    26 => 0x00000002UL // AV_CH_FRONT_RIGHT
    27 => 0x00000080UL // AV_CH_FRONT_RIGHT_OF_CENTER
    28 => 0x00000004UL // AV_CH_FRONT_CENTER
    29 => 0x00000040UL // AV_CH_FRONT_LEFT_OF_CENTER
    30 => 0x00000001UL // AV_CH_FRONT_LEFT
    _ => 0UL
  }
}

///|
fn wsd_read_metadata_field(
  data : Bytes,
  pos : Int32,
  size : Int32,
  key : String,
  tags : Array[(String, String)],
) -> Int32? {
  if pos < 0 || size < 0 || pos + size > data.length() {
    return None
  }
  let mut all_space = true
  for i = 0; i < size; i = i + 1 {
    if data[pos + i] != b' ' {
      all_space = false
      break
    }
  }
  if !all_space {
    let mut nul_end = size
    for i = 0; i < size; i = i + 1 {
      if data[pos + i] == b'\x00' {
        nul_end = i
        break
      }
    }
    let val = utf8_to_string(data[pos:pos + nul_end].to_array())
    tags.push((key, val))
  }
  Some(pos + size)
}

///|
/// Open a Wideband Single-bit Data (`.wsd`) 1-bit DSD container file.
pub fn av_wsd_open(data : Bytes) -> Result[WsdDemux, String] {
  if data.length() < 72 || !pb_match(data, 0, "1bit") {
    return Err("wsd: missing 1bit header")
  }
  let version = data[8].to_int()
  let version_major = version >> 4
  let version_minor = version & 0x0F
  let (text_offset_u, data_offset_u) = if version < 0x10 {
    (0x80U, 0x800U)
  } else {
    (pb_be32(data, 20), pb_be32(data, 24))
  }
  let playback_time = wsd_format_playback_time(pb_be32(data, 32))
  let raw_rate = pb_be32(data, 36)
  let sample_rate = (raw_rate / 8U).reinterpret_as_int()
  if sample_rate <= 0 {
    return Err("wsd: invalid sample rate")
  }
  let channels = data[44].to_int() & 0x0F
  if channels <= 0 {
    return Err("wsd: invalid channel count")
  }
  let bit_rate = channels.to_int64() * sample_rate.to_int64() * 8L
  let channel_assign = pb_be32(data, 48)
  let mut channel_mask = 0UL
  if (channel_assign & 1U) == 0U {
    for bit = 1; bit < 32; bit = bit + 1 {
      if ((channel_assign >> bit) & 1U) != 0U {
        channel_mask = channel_mask | wsd_channel_bit_mask(bit)
      }
    }
  }
  let emphasis = pb_be32(data, 68)
  let tags : Array[(String, String)] = [("playback_time", playback_time)]
  let text_offset = text_offset_u.reinterpret_as_int()
  if text_offset >= 0 && text_offset <= data.length() {
    let fields : Array[(String, Int32)] = [
      ("title", 128),
      ("composer", 128),
      ("song_writer", 128),
      ("artist", 128),
      ("album", 128),
      ("genre", 32),
      ("date", 32),
      ("location", 32),
      ("comment", 512),
      ("user", 512),
    ]
    let mut tpos = text_offset
    for field in fields {
      match wsd_read_metadata_field(data, tpos, field.1, field.0, tags) {
        Some(next) => tpos = next
        None => break
      }
    }
  }
  let data_offset = data_offset_u.reinterpret_as_int()
  if data_offset < 0 || data_offset > data.length() {
    return Err("wsd: data offset out of range")
  }
  let payload_bytes = data.length() - data_offset
  let total_samples = (payload_bytes / channels).to_int64()
  let packet_samples = if 1024 / channels > 0 { 1024 / channels } else { 1 }
  let frames = dsd_index(data_offset, total_samples, channels, packet_samples)
  let track : DsdTrack = {
    codec: "dsd_msbf",
    sample_rate,
    channels,
    total_samples,
    frames,
    padded_plane_stride: 0,
  }
  Ok({
    version_major,
    version_minor,
    codec: "dsd_msbf",
    sample_rate,
    channels,
    bit_rate,
    channel_mask,
    playback_time,
    text_offset,
    data_offset,
    emphasis,
    tags,
    track,
  })
}
