///|
/// MoonBit port of the FFmpeg 9.0.3 WAV/RIFF demuxer slice:
/// `libavformat/wavdec.c` (`wav_read_header`, `wav_read_packet`,
/// `wav_probe`, `set_max_size`), `libavformat/riffdec.c`
/// (`ff_get_wav_header`, `ff_wav_codec_get_id`, `parse_waveformatex`) and
/// `libavformat/pcm.c` (`ff_pcm_default_packet_size`).
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
///
/// The demuxer works on an in-memory file (the same design as the MP4,
/// Matroska and raw-audio slices) and materialises the packet list eagerly.
/// Packet boundaries follow `wav_read_packet`: at most `max_size` bytes,
/// truncated to `data_end` and rounded down to `block_align`, with
/// `max_size` derived from the bit rate at the 10 fps PCM target.
///
/// Out of scope: W64 GUID chunk walking, SMV video appended to a WAV,
/// BEXT/LIST/cue metadata, XMA2/HEAACWAVEINFO extradata,
/// and decoding of packet payloads (handled by the codec layer).

///|
/// `WAVEFORMATEX` fields this slice needs. `extradata` is the `cbSize`
/// payload (e.g. `AudioSpecificConfig` for WAVE_FORMAT_AAC). */
pub struct WavFormat {
  format_tag : Int32
  codec : String
  channels : Int32
  sample_rate : Int32
  /// `nAvgBytesPerSec` after `compute_bitrate` reconciliation.
  byte_rate : Int32
  bit_rate : Int32
  block_align : Int32
  bits_per_sample : Int32
  channel_mask : UInt32
  extradata : Bytes
}

///|
/// One demuxed WAV packet. Times are in PCM sample units (the stream's
/// time base is 1/sample_rate). */
pub struct WavPacket {
  /// File offset of the first coded byte or word. `WavDemux::packet_data`
  /// assembles payloads that span MAT data bands.
  pos : Int64
  size : Int32
  pts : Int64
  duration : Int32
  is_keyframe : Bool
}

///|
/// A parsed WAV stream plus its eagerly framed packets. */
pub struct WavDemux {
  format : WavFormat
  data_offset : Int64
  data_size : Int64
  /// Duration in PCM samples.
  sample_count : Int64
  /// Packet size cap, or the largest indexed compressed frame.
  max_size : Int32
  packets : Array[WavPacket]
  priv spdif_big_endian : Bool?
}

///|
/// Extract a packet from the input used to open this demuxer. For an IEC
/// 61937 carrier this restores the compressed payload's byte order.
pub fn WavDemux::packet_data(
  self : WavDemux,
  data : Bytes,
  packet : WavPacket,
) -> Result[Bytes, String] {
  let start = packet.pos
  if self.spdif_big_endian is Some(big_endian) {
    if self.format.codec == "truehd" {
      return spdif_mat_packet_data(
        data[:],
        self.data_offset.to_int(),
        big_endian,
        start,
        packet.size,
      )
    }
    return spdif_read_payload(data, start, packet.size, big_endian)
  }
  let size = packet.size.to_int64()
  guard start >= 0L && size >= 0L && start <= data.length().to_int64() - size else {
    return Err("wav packet extends past end of file")
  }
  Ok(data[start.to_int():(start + size).to_int()].to_owned())
}

///|
/// `PCM_DEMUX_TARGET_FPS`: the packetiser aims for this many PCM packets
/// per second. */
let pcm_demux_target_fps : Int32 = 10

///|
fn wav_u16(data : BytesView, off : Int32, big_endian : Bool) -> Int32 {
  if off < 0 || off + 2 > data.length() {
    return 0
  }
  let a = data[off].to_int()
  let b = data[off + 1].to_int()
  if big_endian {
    (a << 8) | b
  } else {
    a | (b << 8)
  }
}

///|
fn wav_u32(data : BytesView, off : Int32, big_endian : Bool) -> Int64 {
  if off < 0 || off + 4 > data.length() {
    return 0L
  }
  let a = data[off].to_int().to_int64()
  let b = data[off + 1].to_int().to_int64()
  let c = data[off + 2].to_int().to_int64()
  let d = data[off + 3].to_int().to_int64()
  if big_endian {
    (a << 24) | (b << 16) | (c << 8) | d
  } else {
    a | (b << 8) | (c << 16) | (d << 24)
  }
}

///|
fn wav_u64(data : BytesView, off : Int32) -> Int64 {
  if off < 0 || off + 8 > data.length() {
    return 0L
  }
  let lo = wav_u32(data, off, false)
  let hi = wav_u32(data, off + 4, false)
  (hi << 32) | (lo & 0xFFFFFFFFL)
}

///|
/// Four-character chunk id as a string (`MKTAG` order). */
pub fn wav_fourcc(data : BytesView, off : Int32) -> String {
  if off < 0 || off + 4 > data.length() {
    return ""
  }
  let sb = StringBuilder()
  for i in 0..<4 {
    sb.write_char(data[off + i].to_int().unsafe_to_char())
  }
  sb.to_string()
}

///|
/// `wav_probe`: `RIFF`/`RIFX` + `WAVE`, or `RF64`/`BW64` + `ds64`. */
pub fn av_wav_probe(data : BytesView) -> Bool {
  if data.length() <= 32 {
    return false
  }
  let riff = wav_fourcc(data, 0)
  if wav_fourcc(data, 8) != "WAVE" {
    return false
  }
  riff == "RIFF" ||
  riff == "RIFX" ||
  ((riff == "RF64" || riff == "BW64") && wav_fourcc(data, 12) == "ds64")
}

///|
/// `ff_wav_codec_id`: the subset of `ff_codec_wav_tags` this port names,
/// resolved by bits per sample where the tag table has several entries.
pub fn ff_wav_codec_id(tag : Int32, bits : Int32) -> String {
  match tag {
    0x0001 =>
      if bits <= 8 {
        "pcm_u8"
      } else if bits <= 16 {
        "pcm_s16le"
      } else if bits <= 24 {
        "pcm_s24le"
      } else if bits <= 32 {
        "pcm_s32le"
      } else {
        "pcm_s64le"
      }
    0x0003 => if bits > 32 { "pcm_f64le" } else { "pcm_f32le" }
    0x0002 => "adpcm_ms"
    0x0006 => "pcm_alaw"
    0x0007 => "pcm_mulaw"
    0x000A => "wmavoice"
    0x0010 | 0x0017 => "adpcm_ima_oki"
    0x0011 => "adpcm_ima_wav"
    0x0020 => "adpcm_yamaha"
    0x0031 | 0x0032 | 0x1500 => "gsm_ms"
    0x028F => "adpcm_g722"
    0x028E => "msnsiren"
    0x0042 | 0x0111 | 0xA100 => "g723_1"
    0x0045 | 0x0014 | 0x0040 | 0x0064 => "adpcm_g726"
    0x0050 => "mp2"
    0x0055 => "mp3"
    0x0061 => "adpcm_ima_dk4"
    0x0062 => "adpcm_ima_dk3"
    0x0083 | 0x2222 => "g729"
    0x00FF | 0x1600 | 0x1610 => "aac"
    0x0130 => "sipr"
    0x1602 => "aac_latm"
    0x0160 => "wmav1"
    0x0161 => "wmav2"
    0x0162 => "wmapro"
    0x0163 => "wmalossless"
    0x0200 => "adpcm_ct"
    0x2000 => "ac3"
    0x2001 => "dts"
    0x5346 => "adpcm_swf"
    0x594A => "xan_dpcm"
    0xF1AC => "flac"
    _ => ""
  }
}

///|
/// `ff_get_wav_header` reads RIFX fields big-endian but keeps the little-endian
/// codec id, so FFmpeg reports e.g. `pcm_s16le` and decodes the BE payload
/// byte-swapped. The port maps the ids to their BE variants instead, making
/// `pcm_*be` the codec name for the (spec-correct) big-endian payload.
fn wav_codec_be(codec : String) -> String {
  match codec {
    "pcm_s16le" => "pcm_s16be"
    "pcm_s24le" => "pcm_s24be"
    "pcm_s32le" => "pcm_s32be"
    "pcm_s64le" => "pcm_s64be"
    "pcm_u16le" => "pcm_u16be"
    "pcm_u24le" => "pcm_u24be"
    "pcm_u32le" => "pcm_u32be"
    "pcm_f32le" => "pcm_f32be"
    "pcm_f64le" => "pcm_f64be"
    _ => codec
  }
}

///|
/// `av_get_bits_per_sample` for the PCM/ADPCM codecs this demuxer names. */
pub fn wav_bits_per_sample(codec : String) -> Int32 {
  match codec {
    "dfpwm" => 1
    "pcm_u8"
    | "pcm_s8"
    | "pcm_alaw"
    | "pcm_mulaw"
    | "derf_dpcm"
    | "wady_dpcm" => 8
    "pcm_s16le" | "pcm_s16be" | "pcm_u16le" | "pcm_u16be" => 16
    "pcm_s24le" | "pcm_s24be" | "pcm_u24le" | "pcm_u24be" => 24
    "pcm_s32le"
    | "pcm_s32be"
    | "pcm_u32le"
    | "pcm_u32be"
    | "pcm_f32le"
    | "pcm_f32be"
    | "pcm_f24le"
    | "pcm_f16le" => 32
    "pcm_f64le" | "pcm_f64be" | "pcm_s64le" | "pcm_s64be" => 64
    "adpcm_ms"
    | "adpcm_ima_wav"
    | "adpcm_ima_oki"
    | "adpcm_ct"
    | "adpcm_yamaha"
    | "adpcm_g722" => 4
    _ => 0
  }
}

///|
/// `compute_bitrate` for the deterministic block codecs (PCM). Returns 0 when
/// the header is not self-consistent. */
fn wav_expected_bitrate(
  codec : String,
  sample_rate : Int32,
  channels : Int32,
  block_align : Int32,
  bits_per_coded_sample : Int32,
) -> Int64 {
  if sample_rate <= 0 || block_align <= 0 || channels <= 0 {
    return 0L
  }
  match codec {
    "pcm_s8"
    | "pcm_u8"
    | "pcm_s16le"
    | "pcm_s16be"
    | "pcm_u16le"
    | "pcm_u16be"
    | "pcm_s24le"
    | "pcm_s24be"
    | "pcm_s32le"
    | "pcm_s32be"
    | "pcm_s64le"
    | "pcm_f32le"
    | "pcm_f32be"
    | "pcm_f64le"
    | "pcm_f64be"
    | "pcm_alaw"
    | "pcm_mulaw" => {
      let align = (bits_per_coded_sample + 7) / 8 * channels
      if block_align != align {
        0L
      } else {
        sample_rate.to_int64() * align.to_int64() * 8L
      }
    }
    _ => 0L
  }
}

///|
/// `av_log2` for a positive value. */
fn wav_log2(v : Int32) -> Int32 {
  let mut n = -1
  let mut x = v
  while x > 0 {
    x = x >> 1
    n = n + 1
  }
  n
}

///|
/// `ff_pcm_default_packet_size`; a negative result becomes the C's 4096
/// fallback in `set_max_size`. */
fn wav_pcm_default_packet_size(
  block_align : Int32,
  codec : String,
  sample_rate : Int32,
  channels : Int32,
  bit_rate : Int32,
) -> Int32 {
  if block_align <= 0 {
    return -1
  }
  let max_samples = 2147483647 / block_align
  let bits = wav_bits_per_sample(codec)
  let mut br = bit_rate.to_int64()
  if bits > 0 && sample_rate > 0 && channels > 0 {
    br = bits.to_int64() * sample_rate.to_int64() * channels.to_int64()
  }
  let mut nb_samples = 0
  if br > 0 {
    let mut n = br /
      8L /
      pcm_demux_target_fps.to_int64() /
      block_align.to_int64()
    if n < 1L {
      n = 1L
    }
    if n > max_samples.to_int64() {
      n = max_samples.to_int64()
    }
    nb_samples = 1 << wav_log2(n.to_int())
  } else {
    nb_samples = 4096 / block_align
    if nb_samples < 1 {
      nb_samples = 1
    }
    if nb_samples > max_samples {
      nb_samples = max_samples
    }
  }
  block_align * nb_samples
}

///|
/// Parse a `fmt ` chunk body starting at `off`.
fn wav_parse_fmt(
  data : BytesView,
  off : Int32,
  size : Int32,
  big_endian : Bool,
) -> Result[WavFormat, String] {
  if size < 14 {
    return Err("EINVAL: wav header size < 14")
  }
  let mut pos = off
  let mut format_tag = wav_u16(data, pos, big_endian)
  pos = pos + 2
  let mut channels = 0
  let mut sample_rate = 0
  let mut byte_rate = 0L
  let mut block_align = 0
  if format_tag != 0x0165 {
    channels = wav_u16(data, pos, big_endian)
    pos = pos + 2
    sample_rate = wav_u32(data, pos, big_endian).to_int()
    pos = pos + 4
    byte_rate = wav_u32(data, pos, big_endian)
    pos = pos + 4
    block_align = wav_u16(data, pos, big_endian)
    pos = pos + 2
  }
  let mut bits = 8
  if size == 14 {
    bits = 8
  } else {
    bits = wav_u16(data, pos, big_endian)
    pos = pos + 2
  }
  let mut codec = if format_tag == 0xFFFE {
    ""
  } else {
    ff_wav_codec_id(format_tag, bits)
  }
  let mut channel_mask : UInt32 = 0
  let mut extradata : Bytes = b""
  if size >= 18 && format_tag != 0x0165 {
    let mut cb_size = wav_u16(data, pos, big_endian)
    pos = pos + 2
    if big_endian {
      return Err("PATCHWELCOME: WAVEFORMATEX support for RIFX files")
    }
    let mut remaining = size - 18
    if cb_size > remaining {
      cb_size = remaining
    }
    let mut cb = cb_size
    if cb >= 22 && format_tag == 0xFFFE {
      let valid_bits = wav_u16(data, pos, big_endian)
      if valid_bits != 0 {
        bits = valid_bits
      }
      pos = pos + 2
      channel_mask = wav_u32(data, pos, false).to_int().reinterpret_as_uint()
      pos = pos + 4
      let subformat = data[pos:pos + 16]
      pos = pos + 16
      let base_matches = subformat.length() == 16 &&
        subformat[4] == b'\x00' &&
        subformat[5] == b'\x00' &&
        subformat[6] == b'\x10' &&
        subformat[7] == b'\x00' &&
        subformat[8] == b'\x80' &&
        subformat[9] == b'\x00' &&
        subformat[10] == b'\x00' &&
        subformat[11] == b'\xaa' &&
        subformat[12] == b'\x00' &&
        subformat[13] == b'\x38' &&
        subformat[14] == b'\x9b' &&
        subformat[15] == b'\x71'
      if base_matches {
        format_tag = wav_u32(subformat, 0, false).to_int()
        codec = ff_wav_codec_id(format_tag, bits)
      } else if subformat == wav_dfpwm_guid {
        codec = "dfpwm"
      } else {
        codec = match subformat {
          [
            0x2C,
            0x80,
            0x6D,
            0xE0,
            0x46,
            0xDB,
            0xCF,
            0x11,
            0xB4,
            0xD1,
            0x00,
            0x80,
            0x5F,
            0x6C,
            0xBB,
            0xEA,
          ] => "ac3"
          [
            0xAF,
            0x87,
            0xFB,
            0xA7,
            0x02,
            0x2D,
            0xFB,
            0x42,
            0xA4,
            0xD4,
            0x05,
            0xCD,
            0x93,
            0x84,
            0x3B,
            0xDD,
          ] => "eac3"
          _ => codec
        }
      }
      cb = cb - 22
      remaining = remaining - 22
    }
    if cb > 0 {
      let end = if pos + cb > data.length() { data.length() } else { pos + cb }
      extradata = data[pos:end].to_owned()
      pos = pos + cb
      remaining = remaining - cb
    }
    pos = pos + remaining
  } else if format_tag == 0x0165 && size >= 32 {
    let end = if off + size > data.length() {
      data.length()
    } else {
      off + size
    }
    extradata = data[off + 4:end].to_owned()
  }
  if sample_rate <= 0 {
    return Err("EINVAL: invalid sample rate")
  }
  let codec = if big_endian { wav_codec_be(codec) } else { codec }
  let mut bit_rate = byte_rate * 8L
  let expected = wav_expected_bitrate(
    codec, sample_rate, channels, block_align, bits,
  )
  if expected != 0L && bit_rate / 8L != expected / 8L {
    bit_rate = expected
  }
  Ok({
    format_tag,
    codec,
    channels,
    sample_rate,
    byte_rate: (bit_rate / 8L).to_int(),
    bit_rate: if bit_rate > 2147483647L {
      2147483647
    } else {
      bit_rate.to_int()
    },
    block_align,
    bits_per_sample: bits,
    channel_mask,
    extradata,
  })
}

///|
/// Open an in-memory WAV/RIFX/RF64/BW64 file.
pub fn av_wav_open(data : Bytes) -> Result[WavDemux, String] {
  if data.length() < 12 {
    return Err("EINVAL: file too short")
  }
  let riff = wav_fourcc(data, 0)
  let big_endian = riff == "RIFX"
  let rf64 = riff == "RF64" || riff == "BW64"
  if riff != "RIFF" && riff != "RIFX" && !rf64 {
    return Err("EINVAL: invalid start code in RIFF header")
  }
  if wav_fourcc(data, 8) != "WAVE" {
    return Err("EINVAL: invalid format in RIFF header")
  }
  let mut pos = 12
  let mut rf64_data_size = 0L
  let mut rf64_sample_count = 0L
  if rf64 {
    if wav_fourcc(data, pos) != "ds64" {
      return Err("EINVAL: missing ds64")
    }
    let size = wav_u32(data, pos + 4, false).to_int()
    if size < 24 {
      return Err("EINVAL: ds64 too short")
    }
    rf64_data_size = wav_u64(data, pos + 12)
    rf64_sample_count = wav_u64(data, pos + 20)
    if rf64_data_size < 0L || rf64_sample_count < 0L {
      return Err("EINVAL: negative ds64 size")
    }
    pos = pos + 8 + size
  }
  let mut format : WavFormat? = None
  let mut got_fmt = false
  let mut data_ofs = -1L
  let mut data_size = 0L
  let mut sample_count = 0L
  while pos + 8 <= data.length() {
    let tag = wav_fourcc(data, pos)
    let size64 = wav_u32(data, pos + 4, big_endian)
    let body = pos + 8
    let next_ofs = body.to_int64() + size64 + (size64 & 1L)
    if tag == "fmt " && !got_fmt {
      match wav_parse_fmt(data, body, size64.to_int(), big_endian) {
        Ok(parsed) => {
          format = Some(parsed)
          got_fmt = true
        }
        Err(e) => return Err(e)
      }
    } else if tag == "fact" {
      if sample_count == 0L && body + 4 <= data.length() {
        sample_count = wav_u32(data, body, big_endian)
      }
    } else if tag == "data" {
      let size = if rf64 {
        rf64_data_size
      } else if size64 > 0L && size64 != 0xFFFFFFFFL {
        size64
      } else {
        0L
      }
      data_size = size
      data_ofs = body.to_int64()
      if rf64 && sample_count == 0L {
        sample_count = rf64_sample_count
      }
      if size == 0L {
        // A zero (or 0xFFFFFFFF) `data` size means "unknown/rest of file".
        // FFmpeg stops chunk walking here (`goto break_loop`), because there
        // is no telltale boundary before the payload ends.
        if !rf64 {
          data_size = data.length().to_int64() - data_ofs
        }
        break
      }
    }
    if next_ofs <= pos.to_int64() {
      break
    }
    if next_ofs >= data.length().to_int64() {
      break
    }
    pos = next_ofs.to_int()
  }
  let fmt = match format {
    Some(f) => f
    None => return Err("EINVAL: no 'fmt ' tag found")
  }
  if data_ofs < 0L {
    return Err("EINVAL: no 'data' tag found")
  }
  wav_build_demux(data, fmt, data_ofs, data_size, sample_count)
}

///|
/// Packetize the payload at `data_ofs..data_ofs+data_size` for the parsed
/// `fmt` (shared by the RIFF/RF64 and Wave64 readers).
fn wav_build_demux(
  data : Bytes,
  fmt : WavFormat,
  data_ofs : Int64,
  data_size_in : Int64,
  sample_count_in : Int64,
  wave64~ : Bool = false,
) -> Result[WavDemux, String] {
  let mut data_size = data_size_in
  let mut sample_count = sample_count_in
  let remaining = data.length().to_int64() - data_ofs
  if data_size <= 0L || data_size > remaining {
    data_size = remaining
  }
  if fmt.codec == "flac" {
    return wav_flac_demux(data, fmt, data_ofs, data_size, wave64~)
  }
  if fmt.codec == "ac3" || fmt.codec == "eac3" || fmt.codec == "dts" {
    let payload = data[data_ofs.to_int():(data_ofs + data_size).to_int()]
    return wav_surround_demux(payload, fmt, data_ofs, wave64~)
  }
  if (fmt.codec == "pcm_s16le" || fmt.codec == "pcm_s16be") &&
    fmt.channels == 2 &&
    fmt.bits_per_sample == 16 &&
    fmt.block_align == 4 {
    let payload = data[data_ofs.to_int():(data_ofs + data_size).to_int()]
    if wav_probe_spdif(payload, fmt, data_ofs, wave64~) is Some(demux) {
      return Ok(demux)
    }
    if fmt.codec == "pcm_s16le" &&
      fmt.sample_rate == 44100 &&
      wav_probe_dts_cd(payload, wave64~) is Some(track) {
      // The PCM carrier's speaker mask describes its two stored channels.
      return Ok(wav_dts_demux(track, { ..fmt, channel_mask: 0U, }, data_ofs))
    }
  }
  let exact_bits = wav_bits_per_sample(fmt.codec)
  let wav49 = fmt.codec == "gsm_ms" && fmt.block_align == 65
  let data_size = if wav49 {
    let padding = data_size % 65L
    if padding == 0L {
      data_size
    } else if wave64 && padding < 8L && data_size % 8L == 0L {
      let end = (data_ofs + data_size).to_int()
      guard data[end - padding.to_int():end].iter().all(byte => byte == 0) else {
        return Err("wav: incomplete WAV49 block")
      }
      data_size - padding
    } else {
      return Err("wav: incomplete WAV49 block")
    }
  } else {
    data_size
  }
  let swf = fmt.codec == "adpcm_swf"
  let xan = fmt.codec == "xan_dpcm"
  let duck = fmt.codec == "adpcm_ima_dk3" || fmt.codec == "adpcm_ima_dk4"
  let block_adpcm = fmt.codec == "adpcm_ima_wav" || fmt.codec == "adpcm_ms"
  let continuous_adpcm = fmt.codec == "adpcm_ct" ||
    fmt.codec == "adpcm_yamaha" ||
    fmt.codec == "adpcm_g722"
  if (swf || duck) && fmt.block_align <= 0 {
    let codec = if swf { "Flash ADPCM" } else { "Duck IMA" }
    return Err("wav: missing \{codec} block alignment")
  }
  let g726_bits = if fmt.codec == "adpcm_g726" &&
    fmt.channels == 1 &&
    fmt.bits_per_sample >= 2 &&
    fmt.bits_per_sample <= 5 {
    fmt.bits_per_sample
  } else {
    0
  }
  let alignment = fmt.block_align.max(1)
  let alignment = if g726_bits % 2 != 0 && alignment % g726_bits != 0 {
    // Three- and five-bit codewords cannot cross the packet boundary.
    alignment * g726_bits
  } else {
    alignment
  }
  if !block_adpcm &&
    (sample_count == 0L || !continuous_adpcm) &&
    fmt.channels > 0 &&
    data_size > 0L &&
    exact_bits > 0 {
    sample_count = data_size *
      8L /
      (fmt.channels.to_int64() * exact_bits.to_int64())
  }
  if wav49 {
    let coded = data_size / 65L * 320L
    if sample_count <= 0L ||
      sample_count > coded ||
      coded - sample_count >= 320L {
      sample_count = coded
    }
  }
  if sample_count == 0L && g726_bits > 0 {
    sample_count = data_size * 8L / g726_bits.to_int64()
  }
  let max_size = wav_pcm_default_packet_size(
    fmt.block_align,
    fmt.codec,
    fmt.sample_rate,
    fmt.channels,
    fmt.bit_rate,
  )
  let max_size = if swf || duck {
    fmt.block_align
  } else if wav49 {
    65
  } else if max_size < 0 {
    4096
  } else {
    max_size
  }
  let packets : Array[WavPacket] = []
  // §332: the C's WAV demuxer flags every audio stream
  // `AVSTREAM_PARSE_FULL_RAW`, and demux.c then splits each chunk through
  // the codec's registered AVParser. Only parsers with ports (AAC ADTS,
  // MPEG audio) reframe here; everything else keeps the PCM chunking.
  let mut fmt = fmt
  let mut raw_aac_whole = false
  let blob = data[data_ofs.to_int():(data_ofs + data_size).to_int()].to_owned()
  let framed : RawAudioTrack? = if fmt.codec == "aac" && data_size > 8L {
    // Genuine ADTS-in-WAV starts with a parseable ADTS header. RAW_AAC1
    // (how ffmpeg itself writes AAC in WAV: raw frames, ASC in the fmt
    // cbSize tail) has none - the C parser only cuts the byte run at
    // accidental sync words there, and the decoder saves it by iterating
    // frames inside one packet, so the whole data blob stays one packet.
    let sniff = data
      .clamped_view(
        start=data_ofs.to_int(),
        end=(data_ofs + @libavcodec.av_aac_adts_header_size.to_int64()).to_int(),
      )
      .to_owned()
    match @libavcodec.ff_adts_header_parse_buf(sniff) {
      Ok(_) =>
        match av_adts_open(blob) {
          Ok(t) => Some(t)
          Err(_) => None
        }
      Err(_) => {
        raw_aac_whole = true
        None
      }
    }
  } else if (fmt.codec == "mp3" || fmt.codec == "mp2" || fmt.codec == "mp1") &&
    data_size > 8L {
    match av_mp3_open(blob) {
      Ok(t) => Some(t)
      Err(_) => None
    }
  } else {
    None
  }
  match framed {
    Some(track) => {
      if fmt.codec == "aac" {
        sample_count = track.total_samples
      }
      // Timestamps: the mpegaudio parser derives CBR pts itself (the oracle
      // shows 1152-sample steps for MP3-in-WAV); the AAC parser leaves pts
      // untouched, so WAV AAC packets carry NOPTS in the C. The facade's
      // TS adapter interpolates AAC pts separately from real PES stamps.
      for f in track.frames {
        packets.push({
          pos: data_ofs + f.pos,
          size: f.size,
          pts: if fmt.codec == "aac" {
            ts_nopts
          } else {
            f.pts
          },
          duration: f.duration,
          is_keyframe: true,
        })
      }
      // The frame headers are the authority: real-world files disagree with
      // their fmt chunk (block_align means "max frame bytes" here), and the
      // decoder needs a rate/channels pair. AAC without an ASC in the fmt
      // tail gets one built from the first ADTS header, exactly like the
      // MPEG-TS facade path.
      let mut extradata = fmt.extradata
      if fmt.codec == "aac" &&
        extradata.length() == 0 &&
        track.frames.length() > 0 {
        let hdr = data
          .clamped_view(
            start=(data_ofs + track.frames[0].pos).to_int(),
            end=(data_ofs + track.frames[0].pos).to_int() +
              @libavcodec.av_aac_adts_header_size,
          )
          .to_owned()
        match @libavcodec.ff_adts_header_parse_buf(hdr) {
          Ok(h) =>
            extradata = ts_adts_to_asc(
              h.object_type,
              h.sampling_index,
              h.chan_config,
            )
          Err(_) => ()
        }
      }
      fmt = {
        ..fmt,
        sample_rate: track.sample_rate,
        channels: track.channels,
        extradata,
      }
    }
    None =>
      if raw_aac_whole {
        // One packet spanning the data: the facade's AAC decoder iterates the
        // frames inside it (decode.c consumes packets that way too). NOPTS
        // pts, as in the C.
        packets.push({
          pos: data_ofs,
          size: data_size.to_int(),
          pts: ts_nopts,
          duration: 0,
          is_keyframe: true,
        })
      } else {
        // The C leaves pts unset for these packets (`wav_read_packet`):
        // a WMA packet's length in samples is only known after decoding.
        let wma_packet = fmt.codec == "wmapro" ||
          fmt.codec == "wmav1" ||
          fmt.codec == "wmav2"
        let mut packet_pos = data_ofs
        let mut left = data_size
        let mut pts = 0L
        while left > 0L {
          let mut size = max_size
          if alignment > 1 {
            if size < alignment {
              size = alignment
            }
            size = size / alignment * alignment
          }
          if left < size.to_int64() {
            size = left.to_int()
          }
          let duration = if wma_packet {
            0
          } else if wav49 {
            (sample_count - pts).min(320L).to_int()
          } else if xan {
            match @libavcodec.xan_dpcm_packet_frames(size, fmt.channels) {
              Ok(count) => count
              Err(error) => return Err(error)
            }
          } else if swf {
            let offset = packet_pos.to_int()
            match
              @libavcodec.swf_adpcm_samples(
                data[offset:offset + size],
                fmt.channels,
              ) {
              Ok(n) => n
              Err(e) => return Err(e)
            }
          } else if duck {
            match
              @libavcodec.adpcm_duck_block_samples(
                fmt.codec,
                size,
                fmt.channels,
              ) {
              Ok(n) => n
              Err(e) => return Err(e)
            }
          } else if g726_bits > 0 {
            size * 8 / g726_bits
          } else if fmt.codec == "dfpwm" && fmt.channels > 0 {
            size * 8 / fmt.channels
          } else if block_adpcm {
            let block = if fmt.block_align > 0 { fmt.block_align } else { size }
            let samples = @libavcodec.adpcm_wav_block_samples(
              fmt.codec,
              block,
              fmt.channels,
              fmt.bits_per_sample,
            )
            size / block * samples +
            @libavcodec.adpcm_wav_block_samples(
              fmt.codec,
              size % block,
              fmt.channels,
              fmt.bits_per_sample,
            )
          } else if continuous_adpcm && fmt.channels > 0 {
            size * 2 / fmt.channels
          } else if fmt.codec == "msnsiren" && fmt.block_align > 0 {
            size / fmt.block_align * 320
          } else if fmt.block_align > 0 {
            size / fmt.block_align
          } else if fmt.channels > 0 && exact_bits > 0 {
            size * 8 / (fmt.channels * exact_bits)
          } else {
            0
          }
          packets.push({
            pos: packet_pos,
            size,
            pts: if wma_packet {
              ts_nopts
            } else {
              pts
            },
            duration,
            is_keyframe: true,
          })
          packet_pos = packet_pos + size.to_int64()
          pts = pts + duration.to_int64()
          left = left - size.to_int64()
        }
        if (swf || duck || block_adpcm || xan) && sample_count == 0L {
          sample_count = pts
        }
      }
  }
  Ok({
    format: fmt,
    data_offset: data_ofs,
    data_size,
    sample_count,
    max_size,
    packets,
    spdif_big_endian: None,
  })
}

///|
fn wav_indexed_demux(
  format : WavFormat,
  data_offset : Int64,
  frames : Array[RawAudioFrame],
  sample_count : Int64,
  frame_offset~ : Int64 = 0L,
  spdif_big_endian~ : Bool? = None,
) -> WavDemux {
  let mut max_size = 0
  let mut end = data_offset
  let packets = frames.map(frame => {
    let pos = frame_offset + frame.pos
    max_size = max_size.max(frame.size)
    end = pos + frame.size.to_int64()
    WavPacket::{
      pos,
      size: frame.size,
      pts: frame.pts,
      duration: frame.duration,
      is_keyframe: frame.is_keyframe,
    }
  })
  {
    format,
    data_offset,
    data_size: end - data_offset,
    sample_count,
    max_size,
    packets,
    spdif_big_endian,
  }
}
