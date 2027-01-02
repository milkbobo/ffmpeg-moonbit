///|
/// Minimal Matroska/WebM audio reader for the restricted ALAC track:
/// parses EBML element headers, the Tracks audio description, and
/// Cluster SimpleBlock/BlockGroup frames (including Xiph/fixed/EBML lacing).

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
priv struct MkvAlacTrack {
  mut track_number : Int
  mut codec_id : String
  mut codec_private : Bytes
  mut channels : Int
  mut sample_rate : Int
  mut bits : Int
}

///|
fn mkv_read_header(
  data : Bytes,
  pos : Int,
  end : Int,
) -> (UInt32, Int, Int64, Bool) raise {
  guard pos >= 0 && pos + 2 <= end else {
    fail("restricted: truncated Matroska element header")
  }
  let b = data[pos].to_int()
  guard b != 0 else { fail("restricted: invalid Matroska element ID") }
  let mut id_len = 1
  let mut mask = 0x80
  while id_len <= 4 && (b & mask) == 0 {
    id_len += 1
    mask = mask >> 1
  }
  guard id_len <= 4 && pos + id_len < end else {
    fail("restricted: invalid Matroska element ID")
  }
  let mut id = 0U
  for i in 0..<id_len {
    id = (id << 8) | data[pos + i].to_uint()
  }
  let size_pos = pos + id_len
  let sb = data[size_pos].to_int()
  guard sb != 0 else { fail("restricted: invalid Matroska element size") }
  let mut size_len = 1
  let mut smask = 0x80
  while size_len <= 8 && (sb & smask) == 0 {
    size_len += 1
    smask = smask >> 1
  }
  guard size_len <= 8 && size_pos + size_len <= end else {
    fail("restricted: truncated Matroska element size")
  }
  let mut value = (sb & (smask - 1)).to_int64()
  for i in 1..<size_len {
    value = (value << 8) | data[size_pos + i].to_int64()
  }
  let unknown = value == (1L << (7 * size_len)) - 1L
  let data_start = size_pos + size_len
  guard data_start <= end else {
    fail("restricted: truncated Matroska element header")
  }
  if !unknown {
    guard data_start.to_int64() + value <= end.to_int64() else {
      fail("restricted: truncated Matroska element")
    }
  }
  (id, data_start, value, unknown)
}

///|
fn mkv_read_uint_vint(data : Bytes, pos : Int, end : Int) -> (Int, Int) raise {
  guard pos < end else { fail("restricted: truncated Matroska vint") }
  let b = data[pos].to_int()
  guard b != 0 else { fail("restricted: invalid Matroska vint") }
  let mut len = 1
  let mut mask = 0x80
  while len <= 8 && (b & mask) == 0 {
    len += 1
    mask = mask >> 1
  }
  guard len <= 8 && pos + len <= end else {
    fail("restricted: truncated Matroska vint")
  }
  let mut value = (b & (mask - 1)).to_int64()
  for i in 1..<len {
    value = (value << 8) | data[pos + i].to_int64()
  }
  guard value >= 0L && value <= 0x7fffffffL else {
    fail("restricted: Matroska vint overflows")
  }
  (value.to_int(), pos + len)
}

///|
fn mkv_read_uint(data : Bytes, start : Int, end : Int) -> Int raise {
  guard end > start && end - start <= 8 else {
    fail("restricted: invalid Matroska uint size")
  }
  let mut v = 0L
  let mut i = start
  while i < end {
    v = (v << 8) | data[i].to_int64()
    i += 1
  }
  guard v >= 0L && v <= 0x7fffffffL else {
    fail("restricted: Matroska uint overflows")
  }
  v.to_int()
}

///|
fn mkv_read_string(data : Bytes, start : Int, end : Int) -> String {
  let out = StringBuilder()
  let mut i = start
  while i < end {
    let c = data[i].to_int()
    if c != 0 {
      out.write_char(c.unsafe_to_char())
    }
    i += 1
  }
  out.to_string()
}

///|
fn mkv_read_u64(data : Bytes, start : Int, end : Int) -> Int64 {
  let mut v = 0L
  let mut i = start
  while i < end {
    v = (v << 8) | data[i].to_int64()
    i += 1
  }
  v
}

///|
/// Convert an IEEE-754 big-endian float32 to Double (used when a Matroska
/// file stores SamplingFrequency in 4 bytes). Handles normals, subnormals
/// and zero; special values collapse to zero.
fn mkv_be32_float(data : Bytes, off : Int) -> Double {
  let bits = mov_be32u(data, off)
  let sign = if (bits >> 31) == 1U { -1.0 } else { 1.0 }
  let exp = ((bits >> 23) & 0xFFU).reinterpret_as_int()
  let frac = (bits & 0x7FFFFFU).to_double()
  if exp == 0 {
    if frac == 0.0 {
      return sign * 0.0
    }
    let mut m = frac / 8388608.0
    let mut n = 126
    while n > 0 {
      m = m * 0.5
      n -= 1
    }
    return sign * m
  }
  if exp == 255 {
    return 0.0
  }
  let mut m = 1.0 + frac / 8388608.0
  let mut power = exp - 127
  if power >= 0 {
    while power > 0 {
      m = m * 2.0
      power -= 1
    }
  } else {
    let mut neg = -power
    while neg > 0 {
      m = m * 0.5
      neg -= 1
    }
  }
  sign * m
}

///|
fn mkv_parse_audio(
  data : Bytes,
  start : Int,
  end : Int,
  track : MkvAlacTrack,
) -> Unit raise {
  let mut p = start
  while p < end {
    let (id, ds, size, unknown) = mkv_read_header(data, p, end)
    guard !unknown else { fail("restricted: unknown-size Matroska Audio element") }
    let e = ds + size.to_int()
    if id == 0x9FU {
      track.channels = mkv_read_uint(data, ds, e)
    } else if id == 0xB5U {
      let width = e - ds
      if width == 8 {
        let bits = mkv_read_u64(data, ds, e)
        track.sample_rate = bits.reinterpret_as_double().to_int()
      } else if width == 4 {
        track.sample_rate = mkv_be32_float(data, ds).to_int()
      } else {
        fail("restricted: invalid Matroska sampling frequency size")
      }
    } else if id == 0x6264U {
      track.bits = mkv_read_uint(data, ds, e)
    }
    p = e
  }
}

///|
fn mkv_parse_track_entry(
  data : Bytes,
  start : Int,
  end : Int,
  out : MkvAlacTrack,
) -> Unit raise {
  let cand = MkvAlacTrack::{
    track_number: 0,
    codec_id: "",
    codec_private: Bytes::from_array([]),
    channels: 0,
    sample_rate: 0,
    bits: 0,
  }
  let mut p = start
  while p < end {
    let (id, ds, size, unknown) = mkv_read_header(data, p, end)
    guard !unknown else { fail("restricted: unknown-size Matroska TrackEntry field") }
    let e = ds + size.to_int()
    if id == 0xD7U {
      cand.track_number = mkv_read_uint(data, ds, e)
    } else if id == 0x86U {
      cand.codec_id = mkv_read_string(data, ds, e)
    } else if id == 0x63A2U {
      cand.codec_private = data[ds:e].to_owned()
    } else if id == 0xE1U {
      mkv_parse_audio(data, ds, e, cand)
    }
    p = e
  }
  if cand.codec_id.has_prefix("A_") && out.track_number == 0 {
    out.track_number = cand.track_number
    out.codec_id = cand.codec_id
    out.codec_private = cand.codec_private
    out.channels = cand.channels
    out.sample_rate = cand.sample_rate
    out.bits = cand.bits
  }
}

///|
fn mkv_parse_tracks(
  data : Bytes,
  start : Int,
  end : Int,
  track : MkvAlacTrack,
) -> Unit raise {
  let mut p = start
  while p < end {
    let (id, ds, size, unknown) = mkv_read_header(data, p, end)
    guard !unknown else { fail("restricted: unknown-size Matroska Tracks element") }
    let e = ds + size.to_int()
    if id == 0xAEU {
      mkv_parse_track_entry(data, ds, e, track)
    }
    p = e
  }
}

///|
fn mkv_parse_block(
  data : Bytes,
  start : Int,
  end : Int,
  frames : Array[(Int, Bytes)],
) -> Unit raise {
  let (track_no, p1) = mkv_read_uint_vint(data, start, end)
  guard p1 + 3 <= end else { fail("restricted: truncated Matroska block") }
  let flags = data[p1 + 2].to_int()
  let mut pos = p1 + 3
  let lacing = (flags >> 1) & 3
  if lacing == 0 {
    if end > pos {
      frames.push((track_no, data[pos:end].to_owned()))
    }
    return
  }
  guard pos < end else { fail("restricted: truncated Matroska lace count") }
  let count = data[pos].to_int() + 1
  pos += 1
  let sizes : Array[Int] = []
  let first_count = count - 1
  if lacing == 1 {
    for _ in 0..<first_count {
      let mut s = 0
      let mut done = false
      while !done {
        guard pos < end else { fail("restricted: truncated Xiph lacing") }
        let b = data[pos].to_int()
        pos += 1
        s += b
        if b < 255 {
          done = true
        }
      }
      sizes.push(s)
    }
  } else if lacing == 2 {
    let remaining = end - pos
    guard count > 0 && remaining % count == 0 else {
      fail("restricted: invalid fixed-size lacing")
    }
    let sz = remaining / count
    for _ in 0..<first_count {
      sizes.push(sz)
    }
  } else {
    for _ in 0..<first_count {
      let (sz, next) = mkv_read_uint_vint(data, pos, end)
      sizes.push(sz)
      pos = next
    }
  }
  for sz in sizes {
    guard sz >= 0 && pos + sz <= end else {
      fail("restricted: Matroska laced frame exceeds block")
    }
    frames.push((track_no, data[pos:pos + sz].to_owned()))
    pos += sz
  }
  if end > pos {
    frames.push((track_no, data[pos:end].to_owned()))
  }
}

///|
fn mkv_cluster_element(
  data : Bytes,
  id : UInt32,
  start : Int,
  end : Int,
  frames : Array[(Int, Bytes)],
) -> Unit raise {
  if id == 0xA3U {
    mkv_parse_block(data, start, end, frames)
  } else if id == 0xA0U {
    let mut p = start
    while p < end {
      let (cid, cds, csize, cunknown) = mkv_read_header(data, p, end)
      guard !cunknown else { fail("restricted: unknown-size Matroska BlockGroup field") }
      let ce = cds + csize.to_int()
      if cid == 0xA1U {
        mkv_parse_block(data, cds, ce, frames)
      }
      p = ce
    }
  }
}

///|
fn mkv_is_segment_child(id : UInt32) -> Bool {
  id == 0x114D9B74U ||
  id == 0x1549A966U ||
  id == 0x1F43B675U ||
  id == 0x1654AE6BU ||
  id == 0x1C53BB6BU ||
  id == 0x1941A469U ||
  id == 0x1043A770U ||
  id == 0x1254C367U
}

///|
fn mkv_parse_known_cluster(
  data : Bytes,
  start : Int,
  end : Int,
  frames : Array[(Int, Bytes)],
) -> Unit raise {
  let mut p = start
  while p < end {
    let (id, ds, size, unknown) = mkv_read_header(data, p, end)
    guard !unknown else { fail("restricted: unknown-size Matroska Cluster child") }
    let e = ds + size.to_int()
    mkv_cluster_element(data, id, ds, e, frames)
    p = e
  }
}

///|
fn mkv_parse_unknown_cluster(
  data : Bytes,
  start : Int,
  end : Int,
  frames : Array[(Int, Bytes)],
) -> Int raise {
  let mut p = start
  while p < end {
    let (id, ds, size, unknown) = mkv_read_header(data, p, end)
    if mkv_is_segment_child(id) {
      return p
    }
    guard !unknown else { fail("restricted: unknown-size Matroska Cluster child") }
    let e = ds + size.to_int()
    mkv_cluster_element(data, id, ds, e, frames)
    p = e
  }
  p
}

///|
fn mkv_parse_segment(
  data : Bytes,
  start : Int,
  end : Int,
  track : MkvAlacTrack,
  frames : Array[(Int, Bytes)],
) -> Unit raise {
  let mut p = start
  while p < end {
    let (id, ds, size, unknown) = mkv_read_header(data, p, end)
    if id == 0x1654AE6BU {
      guard !unknown else { fail("restricted: unknown-size Matroska Tracks") }
      let e = ds + size.to_int()
      mkv_parse_tracks(data, ds, e, track)
      p = e
    } else if id == 0x1F43B675U {
      if unknown {
        p = mkv_parse_unknown_cluster(data, ds, end, frames)
      } else {
        let e = ds + size.to_int()
        mkv_parse_known_cluster(data, ds, e, frames)
        p = e
      }
    } else {
      guard !unknown else {
        fail("restricted: unsupported unknown-size Matroska element")
      }
      p = ds + size.to_int()
    }
  }
}

///|
fn mkv_alac_cookie(cookie_bytes : Bytes) -> Bytes raise {
  if cookie_bytes.length() >= 36 && cookie_bytes[4:8] == b"alac"[:] {
    cookie_bytes[:36].to_owned()
  } else {
    guard cookie_bytes.length() >= 24 else {
      fail("restricted: MKV ALAC codec private is too short")
    }
    let out : Array[Byte] = []
    for x in [0, 0, 0, 36, 97, 108, 97, 99, 0, 0, 0, 0] {
      out.push(x.to_byte())
    }
    for i in 0..<24 {
      out.push(cookie_bytes[i])
    }
    Bytes::from_array(out)
  }
}

///|
/// Locate the ALAC audio track (`A_ALAC`) and return its metadata plus the
/// track's block payloads.
fn mkv_alac_parts(data : Bytes) -> (MkvAlacTrack, Array[Bytes]) raise {
  let len = data.length()
  let mut pos = 0
  let mut seg_start = -1
  let mut seg_end = -1
  while pos < len {
    let (id, ds, size, unknown) = mkv_read_header(data, pos, len)
    if id == 0x18538067U {
      seg_start = ds
      seg_end = if unknown { len } else { ds + size.to_int() }
      break
    }
    guard !unknown else { fail("restricted: unknown-size element before Segment") }
    pos = ds + size.to_int()
  }
  guard seg_start >= 0 else { fail("restricted: Matroska file has no Segment") }
  let track = MkvAlacTrack::{
    track_number: 0,
    codec_id: "",
    codec_private: Bytes::from_array([]),
    channels: 0,
    sample_rate: 0,
    bits: 0,
  }
  let frames : Array[(Int, Bytes)] = []
  mkv_parse_segment(data, seg_start, seg_end, track, frames)
  guard track.codec_id == "A_ALAC" && track.track_number > 0 else {
    fail("restricted: Matroska file has no ALAC track")
  }
  let selected : Array[Bytes] = []
  for (track_no, frame) in frames {
    if track_no == track.track_number {
      selected.push(frame)
    }
  }
  guard !selected.is_empty() else {
    fail("restricted: Matroska ALAC track has no samples")
  }
  (track, selected)
}

///|
/// Decode the ALAC audio track of a Matroska/WebM file (`A_ALAC`) to WAV at
/// the coded rate, channels and depth. CodecPrivate may be the 24-byte
/// ALACSpecificConfig or the 36-byte `alac` atom; 16-bit streams become
/// 16-bit WAV and wider streams keep FFmpeg's left-justified 32-bit output.
pub fn mkv_alac_to_wav(data : Bytes) -> Bytes raise {
  let (track, frames) = mkv_alac_parts(data)
  let cookie = mkv_alac_cookie(track.codec_private)
  let decoder = require(@audio_decode.alac_decoder_new(cookie))
  let samples : Array[Int32] = []
  for frame in frames {
    let decoded = require(decoder.decode_frame(frame))
    samples.append(decoded.samples)
  }
  guard !samples.is_empty() else {
    fail("restricted: Matroska ALAC track has no samples")
  }
  let sample_bits = cookie[17].to_int()
  let wav_bits = if sample_bits > 16 { 32 } else { 16 }
  let cookie_channels = cookie[21].to_int()
  let cookie_rate = mov_be32(cookie, 32)
  let channels = if track.channels > 0 {
    track.channels
  } else if cookie_channels > 0 {
    cookie_channels
  } else {
    fail("restricted: Matroska ALAC channel count is unknown")
  }
  let rate = if track.sample_rate > 0 {
    track.sample_rate
  } else if cookie_rate > 0 {
    cookie_rate
  } else {
    fail("restricted: Matroska ALAC sample rate is unknown")
  }
  acw_wav_from_samples(samples, wav_bits, rate, channels)
}

///|
/// Read one MSB-first bit from an ALAC packet.
fn mkv_alac_bit(packet : Bytes, bit : Int) -> Int {
  (packet[bit >> 3].to_int() >> (7 - (bit & 7))) & 1
}

///|
/// Samples carried by one ALAC packet: parse the first element header's
/// has-size flag and optional 32-bit sample count (`max_samples` fallback).
fn mkv_alac_packet_samples(
  packet : Bytes,
  max_samples : Int,
) -> Int? {
  guard packet.length() * 8 >= 23 else { return None }
  let mut element = 0
  for i in 0..<3 {
    element = (element << 1) | mkv_alac_bit(packet, i)
  }
  guard element != 7 else { return None }
  let has_size = mkv_alac_bit(packet, 19) != 0
  if !has_size {
    return Some(max_samples)
  }
  guard packet.length() * 8 >= 55 else { return None }
  let mut size = 0
  for i in 0..<32 {
    size = (size << 1) | mkv_alac_bit(packet, 23 + i)
  }
  if size <= 0 || size > max_samples {
    None
  } else {
    Some(size)
  }
}

///|
/// Extract the ALAC audio track of a Matroska/WebM file (`A_ALAC`) as a
/// Core Audio Format file without re-encoding: desc/kuki carry the track's
/// ALAC cookie, `data` holds every block payload verbatim, and `pakt` lists
/// the packet sizes and exact valid frame count parsed from each packet.
pub fn mkv_alac_to_caf(data : Bytes) -> Bytes raise {
  let (track, frames) = mkv_alac_parts(data)
  let cookie = mkv_alac_cookie(track.codec_private)
  let cookie_channels = cookie[21].to_int()
  let cookie_rate = mov_be32(cookie, 32)
  let channels = if track.channels > 0 {
    track.channels
  } else if cookie_channels > 0 {
    cookie_channels
  } else {
    fail("restricted: Matroska ALAC channel count is unknown")
  }
  let rate = if track.sample_rate > 0 {
    track.sample_rate
  } else if cookie_rate > 0 {
    cookie_rate
  } else {
    fail("restricted: Matroska ALAC sample rate is unknown")
  }
  caf_alac_from_packets(cookie, rate, channels, frames)
}

///|
/// Extract the ALAC audio track of a Matroska/WebM file (`A_ALAC`) as a
/// standalone MP4/M4A file without re-encoding: the track's ALAC cookie and
/// block payloads are written into an `alac` sample entry and `mdat`, with
/// exact valid frames summed from the ALAC packet headers.
pub fn mkv_alac_to_m4a(data : Bytes) -> Bytes raise {
  let (track, frames) = mkv_alac_parts(data)
  guard !frames.is_empty() else {
    fail("restricted: Matroska ALAC track has no frames")
  }
  let cookie = mkv_alac_cookie(track.codec_private)
  let cookie_channels = cookie[21].to_int()
  let cookie_rate = mov_be32(cookie, 32)
  let channels = if track.channels > 0 {
    track.channels
  } else if cookie_channels > 0 {
    cookie_channels
  } else {
    fail("restricted: Matroska ALAC channel count is unknown")
  }
  let rate = if track.sample_rate > 0 {
    track.sample_rate
  } else if cookie_rate > 0 {
    cookie_rate
  } else {
    fail("restricted: Matroska ALAC sample rate is unknown")
  }
  let frame_size = mov_be32(cookie, 12)
  guard frame_size > 0 else {
    fail("restricted: invalid ALAC magic cookie")
  }
  let mut total_samples = 0L
  for frame in frames {
    let n = match mkv_alac_packet_samples(frame, frame_size) {
      Some(value) => value
      None => fail("restricted: invalid ALAC packet size")
    }
    total_samples += n.to_int64()
  }
  @format_encode.mp4_alac_document(
    cookie,
    channels,
    cookie[17].to_int(),
    rate,
    frame_size,
    total_samples,
    frames,
  )
}

///|
/// Minimal Matroska video track metadata (first MPEG-4 Part 2 track).
pub struct ProbeMkvVideoInfo {
  codec_id : String
  width : Int
  height : Int
  private_size : Int
  language : String
}

///|
pub fn probe_mkv_video_info(bytes : Bytes) -> ProbeMkvVideoInfo? {
  let info = mkv_video_track_info(bytes) catch { _ => return None }
  if info.track_number <= 0 {
    return None
  }
  Some({
    codec_id: info.codec_id,
    width: info.width,
    height: info.height,
    private_size: info.codec_private.length(),
    language: info.language,
  })
}

///|
priv struct MkvVideoTrackInfo {
  mut track_number : Int
  mut codec_id : String
  mut codec_private : Bytes
  mut width : Int
  mut height : Int
  mut default_duration_ns : Int64
  mut language : String
}

///|
fn mkv_parse_video_element(
  data : Bytes,
  start : Int,
  end : Int,
  info : MkvVideoTrackInfo,
) -> Unit raise {
  let mut p = start
  while p < end {
    let (id, ds, size, unknown) = mkv_read_header(data, p, end)
    guard !unknown else {
      fail("restricted: unknown-size Matroska Video element")
    }
    let e = ds + size.to_int()
    if id == 0xB0U {
      info.width = mkv_read_uint(data, ds, e)
    } else if id == 0xBAU {
      info.height = mkv_read_uint(data, ds, e)
    }
    p = e
  }
}

///|
fn mkv_parse_video_tracks(
  data : Bytes,
  start : Int,
  end : Int,
  out : MkvVideoTrackInfo,
  codec_id : String?,
) -> Unit raise {
  let mut p = start
  while p < end {
    let (id, ds, size, unknown) = mkv_read_header(data, p, end)
    guard !unknown else {
      fail("restricted: unknown-size Matroska Tracks element")
    }
    let e = ds + size.to_int()
    if id == 0xAEU {
      let cand = MkvVideoTrackInfo::{
        track_number: 0,
        codec_id: "",
        codec_private: Bytes::from_array([]),
        width: 0,
        height: 0,
        default_duration_ns: 0L,
        language: "",
      }
      let mut track_type = 0
      let mut q = ds
      while q < e {
        let (fid, fds, fsize, funknown) = mkv_read_header(data, q, e)
        guard !funknown else {
          fail("restricted: unknown-size Matroska TrackEntry field")
        }
        let fe = fds + fsize.to_int()
        if fid == 0xD7U {
          cand.track_number = mkv_read_uint(data, fds, fe)
        } else if fid == 0x83U {
          track_type = mkv_read_uint(data, fds, fe)
        } else if fid == 0x86U {
          cand.codec_id = mkv_read_string(data, fds, fe)
        } else if fid == 0x63A2U {
          cand.codec_private = data[fds:fe].to_owned()
        } else if fid == 0x23E383U {
          cand.default_duration_ns = mkv_read_u64(data, fds, fe)
        } else if fid == 0x22B59CU {
          cand.language = mkv_read_string(data, fds, fe)
        } else if fid == 0xE0U {
          mkv_parse_video_element(data, fds, fe, cand)
        }
        q = fe
      }
      let is_vfw_png = cand.codec_id == "V_MS/VFW/FOURCC" &&
        cand.codec_private.length() >= 40 &&
        cand.codec_private[16:20] == b"MPNG"[:]
      let supported = match codec_id {
        Some(id) => cand.codec_id == id
        None =>
          cand.codec_id.has_prefix("V_MPEG4/ISO/") ||
          cand.codec_id == "V_MJPEG" ||
          cand.codec_id == "V_VP8" ||
          cand.codec_id == "V_VP9" ||
          cand.codec_id == "V_MPEG1" ||
          cand.codec_id == "V_MPEG2" || is_vfw_png
      }
      if out.codec_id == "" && track_type == 1 && supported {
        out.track_number = cand.track_number
        out.codec_id = cand.codec_id
        out.codec_private = cand.codec_private
        out.width = cand.width
        out.height = cand.height
        out.default_duration_ns = cand.default_duration_ns
        out.language = if cand.language == "" { "eng" } else { cand.language }
      }
    }
    p = e
  }
}

///|
fn mkv_video_track_info(data : Bytes, codec_id? : String) -> MkvVideoTrackInfo raise {
  let len = data.length()
  let mut pos = 0
  let mut seg_start = -1
  let mut seg_end = -1
  while pos < len {
    let (id, ds, size, unknown) = mkv_read_header(data, pos, len)
    if id == 0x18538067U {
      seg_start = ds
      seg_end = if unknown { len } else { ds + size.to_int() }
      break
    }
    guard !unknown else {
      fail("restricted: unknown-size element before Segment")
    }
    pos = ds + size.to_int()
  }
  guard seg_start >= 0 else {
    fail("restricted: Matroska file has no Segment")
  }
  let out = MkvVideoTrackInfo::{
    track_number: 0,
    codec_id: "",
    codec_private: Bytes::from_array([]),
    width: 0,
    height: 0,
    default_duration_ns: 0L,
    language: "",
  }
  let mut p = seg_start
  while p < seg_end {
    let (id, ds, size, unknown) = mkv_read_header(data, p, seg_end)
    guard !unknown else { break }
    let e = ds + size.to_int()
    if id == 0x1654AE6BU {
      mkv_parse_video_tracks(data, ds, e, out, codec_id)
    }
    p = e
  }
  out
}

///|
fn mkv_video_block_packet(
  data : Bytes,
  start : Int,
  end : Int,
  track_number : Int,
  packets : Array[Bytes],
  limit : Int,
) -> Unit raise {
  let (tno, p1) = mkv_read_uint_vint(data, start, end)
  guard p1 + 3 <= end else { fail("restricted: truncated Matroska block") }
  let flags = data[p1 + 2].to_int()
  let lacing = (flags >> 1) & 3
  if tno == track_number && lacing == 0 && p1 + 3 < end &&
    packets.length() < limit {
    packets.push(data[p1 + 3:end].to_owned())
  }
}

///|
/// Collect up to `limit` unlaced block payloads of one Matroska track.
fn mkv_video_collect_packets(
  data : Bytes,
  track_number : Int,
  limit : Int,
) -> Array[Bytes] raise {
  let packets : Array[Bytes] = []
  if track_number <= 0 || limit <= 0 {
    return packets
  }
  let len = data.length()
  let mut pos = 0
  let mut seg_start = -1
  let mut seg_end = -1
  while pos < len {
    let (id, ds, size, unknown) = mkv_read_header(data, pos, len)
    if id == 0x18538067U {
      seg_start = ds
      seg_end = if unknown { len } else { ds + size.to_int() }
      break
    }
    guard !unknown else {
      fail("restricted: unknown-size element before Segment")
    }
    pos = ds + size.to_int()
  }
  guard seg_start >= 0 else {
    fail("restricted: Matroska file has no Segment")
  }
  let mut p = seg_start
  while p < seg_end && packets.length() < limit {
    let (id, ds, size, unknown) = mkv_read_header(data, p, seg_end)
    guard !unknown else { break }
    let e = ds + size.to_int()
    if id == 0x1F43B675U {
      let mut q = ds
      while q < e && packets.length() < limit {
        let (cid, cds, csize, cunknown) = mkv_read_header(data, q, e)
        guard !cunknown else { break }
        let ce = cds + csize.to_int()
        if cid == 0xA3U {
          mkv_video_block_packet(data, cds, ce, track_number, packets, limit)
        } else if cid == 0xA0U {
          let mut g = cds
          while g < ce && packets.length() < limit {
            let (gid, gds, gsize, gunknown) = mkv_read_header(data, g, ce)
            guard !gunknown else { break }
            let ge = gds + gsize.to_int()
            if gid == 0xA1U {
              mkv_video_block_packet(
                data,
                gds,
                ge,
                track_number,
                packets,
                limit,
              )
            }
            g = ge
          }
        }
        q = ce
      }
    }
    p = e
  }
  packets
}

///|
fn mkv_video_block_timed(
  data : Bytes,
  start : Int,
  end : Int,
  track_number : Int,
  cluster_ts : Int64,
  packets : Array[(Int64, Bytes)],
  limit : Int,
) -> Unit raise {
  let (tno, p1) = mkv_read_uint_vint(data, start, end)
  guard p1 + 3 <= end else { fail("restricted: truncated Matroska block") }
  let flags = data[p1 + 2].to_int()
  let lacing = (flags >> 1) & 3
  if tno == track_number && lacing == 0 && p1 + 3 < end &&
    packets.length() < limit {
    let raw = (data[p1].to_int() << 8) | data[p1 + 1].to_int()
    let rel = if raw >= 32768 { raw - 65536 } else { raw }
    packets.push(
      (cluster_ts + rel.to_int64(), data[p1 + 3:end].to_owned()),
    )
  }
}

///|
/// Collect up to `limit` unlaced block payloads of one Matroska track with
/// their timestamps (cluster timestamp plus signed block timecode, in the
/// Matroska time-scale units).
fn mkv_video_collect_timed_packets(
  data : Bytes,
  track_number : Int,
  limit : Int,
) -> Array[(Int64, Bytes)] raise {
  let packets : Array[(Int64, Bytes)] = []
  if track_number <= 0 || limit <= 0 {
    return packets
  }
  let len = data.length()
  let mut pos = 0
  let mut seg_start = -1
  let mut seg_end = -1
  while pos < len {
    let (id, ds, size, unknown) = mkv_read_header(data, pos, len)
    if id == 0x18538067U {
      seg_start = ds
      seg_end = if unknown { len } else { ds + size.to_int() }
      break
    }
    guard !unknown else {
      fail("restricted: unknown-size element before Segment")
    }
    pos = ds + size.to_int()
  }
  guard seg_start >= 0 else {
    fail("restricted: Matroska file has no Segment")
  }
  let mut p = seg_start
  while p < seg_end && packets.length() < limit {
    let (id, ds, size, unknown) = mkv_read_header(data, p, seg_end)
    guard !unknown else { break }
    let e = ds + size.to_int()
    if id == 0x1F43B675U {
      let mut cluster_ts = 0L
      let mut q = ds
      while q < e && packets.length() < limit {
        let (cid, cds, csize, cunknown) = mkv_read_header(data, q, e)
        guard !cunknown else { break }
        let ce = cds + csize.to_int()
        if cid == 0xE7U {
          cluster_ts = mkv_read_uint(data, cds, ce).to_int64()
        } else if cid == 0xA3U {
          mkv_video_block_timed(
            data,
            cds,
            ce,
            track_number,
            cluster_ts,
            packets,
            limit,
          )
        } else if cid == 0xA0U {
          let mut g = cds
          while g < ce && packets.length() < limit {
            let (gid, gds, gsize, gunknown) = mkv_read_header(data, g, ce)
            guard !gunknown else { break }
            let ge = gds + gsize.to_int()
            if gid == 0xA1U {
              mkv_video_block_timed(
                data,
                gds,
                ge,
                track_number,
                cluster_ts,
                packets,
                limit,
              )
            }
            g = ge
          }
        }
        q = ce
      }
    }
    p = e
  }
  packets
}

///|
/// True when a Matroska video track is a VFW/MPNG still-image PNG track
/// (`V_MS/VFW/FOURCC` with `BITMAPINFOHEADER` fourcc `MPNG`).
fn mkv_video_is_png(info : MkvVideoTrackInfo) -> Bool {
  info.codec_id == "V_MS/VFW/FOURCC" && info.codec_private.length() >= 40 &&
  info.codec_private[16:20] == b"MPNG"[:]
}

///|
/// Read the Segment Info TimestampScale (nanoseconds per timestamp unit),
/// defaulting to 1,000,000 (milliseconds).
fn mkv_timestamp_scale(data : Bytes) -> Int64 raise {
  let len = data.length()
  let mut pos = 0
  let mut seg_start = -1
  let mut seg_end = -1
  while pos < len {
    let (id, ds, size, unknown) = mkv_read_header(data, pos, len)
    if id == 0x18538067U {
      seg_start = ds
      seg_end = if unknown { len } else { ds + size.to_int() }
      break
    }
    guard !unknown else {
      fail("restricted: unknown-size element before Segment")
    }
    pos = ds + size.to_int()
  }
  guard seg_start >= 0 else {
    fail("restricted: Matroska file has no Segment")
  }
  let mut scale = 1000000L
  let mut p = seg_start
  while p < seg_end {
    let (id, ds, size, unknown) = mkv_read_header(data, p, seg_end)
    guard !unknown else { break }
    let e = ds + size.to_int()
    if id == 0x1549A966U {
      let mut ip = ds
      while ip < e {
        let (cid, cds, csize, cunknown) = mkv_read_header(data, ip, e)
        guard !cunknown else { break }
        let ce = cds + csize.to_int()
        if cid == 0x2AD7B1U {
          let v = mkv_read_u64(data, cds, ce)
          if v > 0L {
            scale = v
          }
        }
        ip = ce
      }
    }
    p = e
  }
  scale
}
