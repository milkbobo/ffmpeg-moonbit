// Moved to the restricted format_shared package on 2026-12-08.
///|
/// Raw AAC (ADTS) and MPEG-audio (MP1/MP2/MP3) stream framing, following the
/// frame walk of FFmpeg 9.0.3 `libavformat/aacdec.c` / `libavformat/mp3dec.c`
/// and `libavcodec/adts_header.c` + `libavcodec/mpegaudiodecheader.c`.
/// Copyright (c) 2003 Fabrice Bellard
/// Copyright (c) 2003 Michael Niedermayer
/// Copyright (c) 2009 Alex Converse
/// Copyright (c) 2001, 2002 Fabrice Bellard
/// Copyright (c) 2008 Michael Niedermayer <michaelni@gmx.at>
/// Copyright (c) 2009 Robert Swain ( rob opendot cl )
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
///
/// The demuxers in the C read fixed-size chunks and leave frame splitting to
/// the codec parser. This port materialises frames eagerly (the same design as
/// the MP4/Matroska slices): every returned frame spans one complete ADTS or
/// MPEG-audio frame, so its `pos`/`size` match `ffprobe -show_packets`.
///
/// Out of scope: ID3 tag *contents* (only the v2 size and v1 footer are
/// skipped), Xing/VBRI duration/TOC fields (the leading Xing/Info frame is
/// detected and skipped, matching the C parser), and resync heuristics beyond
/// byte-wise sync scanning.

// ---------------------------------------------------------------------------
// data model
// ---------------------------------------------------------------------------

///|
/// One frame of a raw audio stream. */
pub(all) struct RawAudioFrame {
  /// Byte offset in the input.
  pos : Int64
  /// Frame size in bytes, including the ADTS/MPEG header.
  size : Int32
  /// Presentation time in PCM sample units (frame-aligned, starts at 0).
  pts : Int64
  /// Duration in PCM samples.
  duration : Int32
  is_keyframe : Bool
}

///|
/// A parsed raw audio stream. */
pub(all) struct RawAudioTrack {
  /// "aac", "mp3", "mp2" or "mp1".
  codec : String
  /// ADTS profile name ("Main"/"LC"/"SSR"/"LTP") or "".
  profile : String
  sample_rate : Int32
  channels : Int32
  /// PCM samples per coded frame (1024 for ADTS, 1152/576 for MP3).
  frame_size : Int32
  frames : Array[RawAudioFrame]
  total_samples : Int64
  /// Average bit rate (AAC) or the first frame's bit rate (MPEG audio).
  bit_rate : Int32
  /// Bytes of a leading ID3v2 tag.
  id3v2_size : Int32
  /// Bytes of a skipped leading Xing/Info/VBRI frame (MPEG audio).
  info_frame_size : Int32
}

///|
/// Index a contiguous, frame-aligned interleaved PCM payload.
pub fn raw_pcm_track(
  end : Int32,
  start : Int32,
  codec : String,
  rate : Int32,
  channels : Int32,
  sample_bytes : Int32,
) -> RawAudioTrack {
  let align = channels * sample_bytes
  let size = wav_pcm_default_packet_size(align, codec, rate, channels, 0)
  let frames : Array[RawAudioFrame] = []
  for pos = start; pos < end; {
    let bytes = (end - pos).min(size)
    frames.push({
      pos: pos.to_int64(),
      size: bytes,
      pts: ((pos - start) / align).to_int64(),
      duration: bytes / align,
      is_keyframe: true,
    })
    continue pos + bytes
  }
  {
    codec,
    profile: "",
    sample_rate: rate,
    channels,
    frame_size: size / align,
    frames,
    total_samples: ((end - start) / align).to_int64(),
    bit_rate: (rate.to_int64() * align.to_int64() * 8L)
    .min(0x7fffffffL)
    .to_int(),
    id3v2_size: 0,
    info_frame_size: 0,
  }
}

// ---------------------------------------------------------------------------
// ID3v2 helpers (id3v2.c)
// ---------------------------------------------------------------------------

///|
/// `ID3v2_HEADER_SIZE`. */
pub let id3v2_header_size : Int32 = 10

///|
/// `ff_id3v2_match(buf, "ID3")`. */
pub fn ff_id3v2_match(buf : Bytes) -> Bool {
  if buf.length() < id3v2_header_size {
    return false
  }
  buf[0] == b'I' &&
  buf[1] == b'D' &&
  buf[2] == b'3' &&
  buf[3] != b'\xFF' &&
  buf[4] != b'\xFF' &&
  (buf[6].to_int() & 0x80) == 0 &&
  (buf[7].to_int() & 0x80) == 0 &&
  (buf[8].to_int() & 0x80) == 0 &&
  (buf[9].to_int() & 0x80) == 0
}

///|
/// `ff_id3v2_tag_len`: total tag size including the 10-byte header and the
/// optional 10-byte footer. */
pub fn ff_id3v2_tag_len(buf : Bytes) -> Int32 {
  if buf.length() < id3v2_header_size {
    return 0
  }
  let mut len = ((buf[6].to_int() & 0x7F) << 21) +
    ((buf[7].to_int() & 0x7F) << 14) +
    ((buf[8].to_int() & 0x7F) << 7) +
    (buf[9].to_int() & 0x7F) +
    id3v2_header_size
  if (buf[5].to_int() & 0x10) != 0 {
    len = len + id3v2_header_size
  }
  len
}

///|
/// Skip a leading ID3v2 tag if present. */
pub fn id3_skip(data : Bytes) -> Int32 {
  if !ff_id3v2_match(data) {
    return 0
  }
  let len = ff_id3v2_tag_len(data)
  if len > data.length() {
    data.length()
  } else {
    len
  }
}

// ---------------------------------------------------------------------------
// helpers
// ---------------------------------------------------------------------------

///|
/// Big-endian 32-bit read (AV_RB32). */
pub fn rb32(data : Bytes, pos : Int32) -> UInt32 {
  if pos < 0 || pos + 4 > data.length() {
    return 0U
  }
  (data[pos].to_uint() << 24) |
  (data[pos + 1].to_uint() << 16) |
  (data[pos + 2].to_uint() << 8) |
  data[pos + 3].to_uint()
}

///|
/// Compare four bytes against an ASCII tag. */
pub fn match_fourcc(data : Bytes, pos : Int32, tag : Bytes) -> Bool {
  if pos < 0 || pos + 4 > data.length() || tag.length() < 4 {
    return false
  }
  data[pos] == tag[0] &&
  data[pos + 1] == tag[1] &&
  data[pos + 2] == tag[2] &&
  data[pos + 3] == tag[3]
}


// ---------------------------------------------------------------------------
// MPEG audio
// ---------------------------------------------------------------------------

///|
/// Xing/Info tag offset from the end of the 4-byte frame header
/// (`xing_offtbl[lsf == 1][nb_channels == 1]`). */
pub fn xing_offset(h : @shared.MpaDecodeHeader) -> Int32 {
  if h.lsf == 1 {
    if h.nb_channels == 1 {
      9
    } else {
      17
    }
  } else if h.nb_channels == 1 {
    17
  } else {
    32
  }
}

///|
/// Whether this frame is a Xing/Info/VBRI metadata frame. */
pub fn mpa_is_info_frame(
  data : Bytes,
  pos : Int32,
  h : @shared.MpaDecodeHeader,
) -> Bool {
  if h.layer != 3 {
    return false
  }
  let offset = 4 + xing_offset(h)
  if h.frame_size >= offset + 4 &&
    (
      match_fourcc(data, pos + offset, b"Xing") ||
      match_fourcc(data, pos + offset, b"Info")
    ) {
    return true
  }
  // VBRI is always 32 bytes after the end of the MPEG header.
  h.frame_size >= 40 && match_fourcc(data, pos + 4 + 32, b"VBRI")
}

///|
/// Parse a raw MPEG-audio stream. The leading Xing/Info/VBRI frame (if any) is
/// reported via `info_frame_size` and excluded from `frames`, matching the C
/// parser's packet stream. A trailing ID3v1 tag is ignored.
pub fn av_mp3_open(data : Bytes) -> Result[RawAudioTrack, String] {
  mpa_open(data, for_transport=false)
}

///|
pub fn mpa_open(
  data : Bytes,
  for_transport~ : Bool,
) -> Result[RawAudioTrack, String] {
  if data.length() < 4 {
    return Err("EINVAL")
  }
  let start = id3_skip(data)
  let mut end = data.length()
  if !for_transport && end >= 128 && data[end - 128:end - 125] == b"TAG"[:] {
    end = end - 128
  }
  // Find the first valid frame header.
  let mut pos = start
  let mut first = -1
  while pos + 4 <= end {
    let header = rb32(data, pos)
    if @shared.ff_mpa_check_header(header) {
      match @shared.avpriv_mpegaudio_decode_header(header) {
        Ok(h) =>
          if !h.free_format && pos + h.frame_size <= end {
            first = pos
            break
          }
        Err(_) => ()
      }
    }
    pos = pos + 1
  }
  if first < 0 {
    return Err("EINVAL")
  }
  let first_header = match
    @shared.avpriv_mpegaudio_decode_header(rb32(data, first)) {
    Ok(v) => v
    Err(_) => return Err("EINVAL")
  }
  let stream_info = match @shared.ff_mpa_decode_header(rb32(data, first)) {
    Ok(v) => v
    Err(_) => return Err("EINVAL")
  }
  let mut info_frame_size = 0
  let mut pos = first
  if !for_transport && mpa_is_info_frame(data, pos, first_header) {
    info_frame_size = first_header.frame_size
    pos = pos + first_header.frame_size
  }
  let frames : Array[RawAudioFrame] = []
  let mut pts : Int64 = 0
  while pos + 4 <= end {
    let header = rb32(data, pos)
    if !@shared.ff_mpa_check_header(header) {
      break
    }
    let h = match @shared.avpriv_mpegaudio_decode_header(header) {
      Ok(v) => v
      Err(_) => break
    }
    if h.free_format || h.frame_size <= 0 || pos + h.frame_size > end {
      break
    }
    if h.sample_rate != first_header.sample_rate ||
      h.layer != first_header.layer ||
      h.lsf != first_header.lsf {
      if for_transport {
        return Err("mpeg audio: changing layer or sample rate")
      }
      break
    }
    if for_transport && h.nb_channels != first_header.nb_channels {
      return Err("mpeg audio: changing channel count")
    }
    frames.push({
      pos: pos.to_int64(),
      size: h.frame_size,
      pts,
      duration: stream_info.samples_per_frame,
      is_keyframe: true,
    })
    pts = pts + stream_info.samples_per_frame.to_int64()
    pos = pos + h.frame_size
  }
  if frames.length() == 0 {
    return Err("EINVAL")
  }
  Ok({
    codec: stream_info.codec,
    profile: "",
    sample_rate: stream_info.sample_rate,
    channels: stream_info.channels,
    frame_size: stream_info.samples_per_frame,
    frames,
    total_samples: pts,
    bit_rate: stream_info.bit_rate,
    id3v2_size: start,
    info_frame_size,
  })
}

///|
/// Four-character chunk id as a string (`MKTAG` order).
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
/// Little-endian 64-bit read.
pub fn wav_u64(data : BytesView, off : Int32) -> Int64 {
  if off < 0 || off + 8 > data.length() {
    return 0L
  }
  let lo = wav_u32(data, off, false)
  let hi = wav_u32(data, off + 4, false)
  (hi << 32) | (lo & 0xFFFFFFFFL)
}
