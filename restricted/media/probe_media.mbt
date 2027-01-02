///|
/// Probe the wired audio/video container demuxers and return an ffprobe-style
/// JSON envelope, or None when no demuxer accepts the data. Shared by the
/// browser API and the CLI probe command. Formats without container magic
/// (raw GSM/SBC/G.723.1 byte streams) are intentionally not probed here to
/// avoid false positives on arbitrary data.

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn probe_audio_envelope(
  format_name : String,
  codec : String,
  rate : Int32,
  channels : Int32,
  frames : Int64,
) -> Json {
  probe_audio_envelope_seconds(
    format_name,
    codec,
    rate,
    channels,
    frames.to_double() / rate.to_double(),
  )
}

///|
fn probe_audio_envelope_seconds(
  format_name : String,
  codec : String,
  rate : Int32,
  channels : Int32,
  duration : Double,
) -> Json {
  let format : Json = {
    "format_name": format_name,
    "nb_streams": 1,
    "duration": duration,
  }
  let stream : Json = {
    "index": 0,
    "codec_type": "audio",
    "codec_name": codec,
    "sample_rate": rate,
    "channels": channels,
  }
  {
    "ok": true,
    "probe": { "format": format, "streams": [stream] },
  }
}

///|
fn probe_video_envelope(
  format_name : String,
  codec : String,
  width : Int,
  height : Int,
  pix_fmt : String,
  duration : Double,
  frame_rate : String,
) -> Json {
  let format : Json = {
    "format_name": format_name,
    "nb_streams": 1,
    "duration": duration,
  }
  let stream : Json = {
    "index": 0,
    "codec_type": "video",
    "codec_name": codec,
    "width": width,
    "height": height,
    "pix_fmt": pix_fmt,
    "r_frame_rate": frame_rate,
  }
  {
    "ok": true,
    "probe": { "format": format, "streams": [stream] },
  }
}

///|
fn probe_envelope_add_tags(
  envelope : Json,
  tags : Array[(String, String)],
) -> Json {
  if tags.is_empty() {
    return envelope
  }
  guard envelope is Object(fields) else { return envelope }
  guard fields.get("probe") is Some(Object(probe_fields)) else {
    return envelope
  }
  guard probe_fields.get("format") is Some(Object(fmt_fields)) else {
    return envelope
  }
  let tags_map : Map[String, Json] = Map::new()
  for tag in tags {
    let (key, value) = tag
    tags_map.set(key, Json::string(value))
  }
  let fmt_map : Map[String, Json] = Map::new()
  for f in fmt_fields {
    let (k, v) = f
    if k == "tags" { continue }
    fmt_map.set(k, v)
  }
  fmt_map.set("tags", Json::object(tags_map))
  // Rebuild the envelope: { ok, probe: { format (with tags), streams } }.
  let envelope_map : Map[String, Json] = Map::new()
  for f in fields {
    let (k, v) = f
    if k == "probe" { continue }
    envelope_map.set(k, v)
  }
  let inner_map : Map[String, Json] = Map::new()
  for f in probe_fields {
    let (k, v) = f
    if k == "format" { continue }
    inner_map.set(k, v)
  }
  inner_map.set("format", Json::object(fmt_map))
  envelope_map.set("probe", Json::object(inner_map))
  Json::object(envelope_map)
}

///|
fn probe_audio_envelope_with_tags(
  format_name : String,
  codec : String,
  rate : Int32,
  channels : Int32,
  frames : Int64,
  tags : Array[(String, String)],
) -> Json {
  probe_envelope_add_tags(
    probe_audio_envelope(format_name, codec, rate, channels, frames),
    tags,
  )
}

///|
fn probe_video_envelope_with_tags(
  format_name : String,
  codec : String,
  width : Int,
  height : Int,
  pix_fmt : String,
  duration : Double,
  frame_rate : String,
  tags : Array[(String, String)],
) -> Json {
  probe_envelope_add_tags(
    probe_video_envelope(
      format_name,
      codec,
      width,
      height,
      pix_fmt,
      duration,
      frame_rate,
    ),
    tags,
  )
}
///|
fn probe_mkv_duration_seconds(data : Bytes) -> Double {
  mkv_probe_duration_seconds(data) catch {
    _ => 0.0
  }
}

///|
fn mkv_probe_duration_seconds(data : Bytes) -> Double raise {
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
    guard !unknown else { fail("unknown-size element before Segment") }
    pos = ds + size.to_int()
  }
  guard seg_start >= 0 else { return 0.0 }
  let mut scale = 1000000L
  let mut duration = 0.0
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
          scale = mkv_read_u64(data, cds, ce)
        } else if cid == 0x4489U {
          let width = ce - cds
          if width == 4 {
            duration = mkv_be32_float(data, cds)
          } else if width == 8 {
            duration = mkv_read_u64(data, cds, ce).reinterpret_as_double()
          }
        }
        ip = ce
      }
    }
    p = e
  }
  if duration <= 0.0 {
    return 0.0
  }
  duration * scale.to_double() / 1000000000.0
}

///|
fn probe_mkv_codec_name(track : MkvAlacTrack) -> String? {
  match track.codec_id {
    "A_FLAC" => Some("flac")
    "A_TTA1" => Some("tta")
    "A_WAVPACK4" => Some("wavpack")
    "A_VORBIS" => Some("vorbis")
    "A_MPEG/L1" => Some("mp1")
    "A_MPEG/L2" => Some("mp2")
    "A_MPEG/L3" => Some("mp3")
    "A_ALAC" => Some("alac")
    "A_PCM/INT/LIT" =>
      match track.bits {
        8 => Some("pcm_u8")
        16 => Some("pcm_s16le")
        24 => Some("pcm_s24le")
        32 => Some("pcm_s32le")
        _ => None
      }
    "A_PCM/INT/BIG" =>
      match track.bits {
        16 => Some("pcm_s16be")
        24 => Some("pcm_s24be")
        32 => Some("pcm_s32be")
        _ => None
      }
    "A_PCM/FLOAT/IEEE" =>
      match track.bits {
        32 => Some("pcm_f32le")
        64 => Some("pcm_f64le")
        _ => None
      }
    "A_MS/ACM" =>
      if track.codec_private.length() < 18 {
        None
      } else {
        let tag = track.codec_private[0].to_int() |
          (track.codec_private[1].to_int() << 8)
        if tag == 0xA109 {
          Some("speex")
        } else if tag == 0x0160 {
          Some("wmav1")
        } else if tag == 0x0161 {
          Some("wmav2")
        } else if tag == 0x0002 {
          Some("adpcm_ms")
        } else if tag == 0x0006 {
          Some("pcm_alaw")
        } else if tag == 0x0007 {
          Some("pcm_mulaw")
        } else if tag == 0x0011 {
          Some("adpcm_ima_wav")
        } else if tag == 0x0020 {
          Some("adpcm_yamaha")
        } else if tag == 0x0010 || tag == 0x0017 {
          Some("adpcm_ima_oki")
        } else if tag == 0x0200 {
          Some("adpcm_ct")
        } else if tag == 0x0061 {
          Some("adpcm_ima_dk4")
        } else if tag == 0x0062 {
          Some("adpcm_ima_dk3")
        } else if tag == 0x0031 {
          Some("gsm_ms")
        } else if tag == 0x028f {
          Some("adpcm_g722")
        } else if tag == 0x0045 {
          Some("adpcm_g726")
        } else {
          None
        }
      }
    _ => None
  }
}

///|
fn probe_mkv_still_rate(bytes : Bytes, info : MkvVideoTrackInfo) -> String {
  if info.default_duration_ns >= 1000000L {
    return probe_rational(1000000000L, info.default_duration_ns)
  }
  let timed = mkv_video_collect_timed_packets(bytes, info.track_number, 8) catch {
    _ => []
  }
  let mut best = 0L
  for i in 1..<timed.length() {
    let d = timed[i].0 - timed[i - 1].0
    if d > 0L && (best == 0L || d < best) {
      best = d
    }
  }
  if best > 0L {
    probe_rational(1000L, best)
  } else {
    "0/1"
  }
}

///|
fn probe_mkv_video(bytes : Bytes) -> Json? {
  let info = mkv_video_track_info(bytes) catch { _ => return None }
  guard info.track_number > 0 else { return None }
  if info.codec_id == "V_MJPEG" {
    let first = mkv_video_collect_packets(bytes, info.track_number, 1) catch {
      _ => []
    }
    guard !first.is_empty() else { return None }
    guard probe_jpeg_sof(first[0]) is Some((jw, jh, pix_fmt)) else {
      return None
    }
    return Some(
      probe_video_envelope(
        "matroska,webm",
        "mjpeg",
        jw,
        jh,
        pix_fmt,
        probe_mkv_duration_seconds(bytes),
        probe_mkv_still_rate(bytes, info),
      ),
    )
  }
  if info.codec_id == "V_VP8" || info.codec_id == "V_VP9" {
    let first = mkv_video_collect_packets(bytes, info.track_number, 1) catch {
      _ => []
    }
    guard !first.is_empty() && info.width > 0 && info.height > 0 else {
      return None
    }
    let pix_fmt = if info.codec_id == "V_VP8" {
      "yuv420p"
    } else {
      match vp9_frame_header(first[0]) {
        Some(h) if h.keyframe => vp9_pix_fmt(h)
        _ => return None
      }
    }
    let codec = if info.codec_id == "V_VP9" { "vp9" } else { "vp8" }
    return Some(
      probe_video_envelope(
        "matroska,webm",
        codec,
        info.width,
        info.height,
        pix_fmt,
        probe_mkv_duration_seconds(bytes),
        probe_mkv_still_rate(bytes, info),
      ),
    )
  }
  if info.codec_id == "V_MPEG1" || info.codec_id == "V_MPEG2" {
    let first = mkv_video_collect_packets(bytes, info.track_number, 1) catch {
      _ => []
    }
    guard !first.is_empty() else { return None }
    let buf : Array[Byte] = []
    for b in info.codec_private {
      buf.push(b)
    }
    for b in first[0] {
      buf.push(b)
    }
    guard lxf_mpeg_sequence(Bytes::from_array(buf)) is Some(seq) else {
      return None
    }
    let pix_fmt = if !seq.mpeg2 {
      "yuv420p"
    } else if seq.chroma_format == 2 {
      "yuv422p"
    } else if seq.chroma_format == 3 {
      "yuv444p"
    } else {
      "yuv420p"
    }
    let fps = if seq.fps_num > 0 && seq.fps_den > 0 {
      probe_rational(seq.fps_num.to_int64(), seq.fps_den.to_int64())
    } else if info.default_duration_ns > 0L {
      probe_rational(1000000000L, info.default_duration_ns)
    } else {
      "0/1"
    }
    let codec = if info.codec_id == "V_MPEG1" {
      "mpeg1video"
    } else {
      "mpeg2video"
    }
    return Some(
      probe_video_envelope(
        "matroska,webm",
        codec,
        seq.width,
        seq.height,
        pix_fmt,
        probe_mkv_duration_seconds(bytes),
        fps,
      ),
    )
  }
  if mkv_video_is_png(info) {
    let first = mkv_video_collect_packets(bytes, info.track_number, 1) catch {
      _ => []
    }
    guard !first.is_empty() else { return None }
    let (dinfo, _pixels) = decode(first[0]) catch { _ => return None }
    guard dinfo is {
      "width": Number(dw, ..),
      "height": Number(dh, ..),
      "pixel_format": String(dpix),
      ..
    } else {
      return None
    }
    return Some(
      probe_video_envelope(
        "matroska,webm",
        "png",
        dw.to_int(),
        dh.to_int(),
        dpix,
        probe_mkv_duration_seconds(bytes),
        probe_mkv_still_rate(bytes, info),
      ),
    )
  }
  guard info.codec_id.has_prefix("V_MPEG4/ISO/") && info.width > 0 &&
    info.height > 0 else {
    return None
  }
  let packets = mkv_video_collect_packets(bytes, info.track_number, 8) catch {
    _ => []
  }
  let profile_buf : Array[Byte] = []
  for b in info.codec_private {
    profile_buf.push(b)
  }
  for packet in packets {
    for b in packet {
      profile_buf.push(b)
    }
  }
  let decoder = @mpeg4.Mpeg4Decoder::new()
  let (_w, _h, res, period) = decoder.probe_stream(Bytes::from_array(profile_buf))
  let mut fps = "0/1"
  if res > 0 && period > 0 {
    fps = probe_rational(res.to_int64(), period.to_int64())
  } else if info.default_duration_ns > 0L {
    fps = probe_rational(1000000000L, info.default_duration_ns)
  }
  Some(
    probe_video_envelope(
      "matroska,webm",
      "mpeg4",
      info.width,
      info.height,
      "yuv420p",
      probe_mkv_duration_seconds(bytes),
      fps,
    ),
  )
}

///|
/// Audio codec name for an MP4/MOV audio sample entry, or None when the
/// codec is not one of the probed entries. `mp4a` resolves `esds` object
/// types (`aac` by default; MP3/AC3/E-AC3/DTS/Vorbis named); `sowt`/`twos`
/// with 8-bit samples are signed PCM (`pcm_s8`). WAV-tag sample entries
/// (`ms..`/`TS..`) use the shared fallback table.
fn mov_probe_audio_codec(
  format : String,
  bits : Int,
  codec_id : String,
) -> String? {
  let wav = @format_shared.mov_wav_fallback_codec(format)
  if wav != "" {
    return Some(wav)
  }
  match format {
    "alac" => Some("alac")
    "ima4" => Some("adpcm_ima_qt")
    "mp4a" => Some(if codec_id != "" { codec_id } else { "aac" })
    "sowt" => Some(if bits <= 8 { "pcm_s8" } else { "pcm_s16le" })
    "twos" => Some(if bits <= 8 { "pcm_s8" } else { "pcm_s16be" })
    "raw " => Some("pcm_u8")
    "alaw" => Some("pcm_alaw")
    "ulaw" => Some("pcm_mulaw")
    "in24" => Some("pcm_s24be")
    "in32" => Some("pcm_s32be")
    "fl32" => Some("pcm_f32be")
    "fl64" => Some("pcm_f64be")
    "ac-3" => Some("ac3")
    "ec-3" => Some("eac3")
    ".mp3" | "mp3 " => Some("mp3")
    "Opus" => Some("opus")
    "fLaC" => Some("flac")
    "dtsc" | "dtsh" | "dtsl" | "dtse" | "DTS " => Some("dts")
    "mlpa" => Some("truehd")
    "agsm" => Some("gsm")
    "MAC3" => Some("mace3")
    "MAC6" => Some("mace6")
    _ => None
  }
}

///|
fn mov_audio_codec_little_endian(codec : String) -> String {
  match codec {
    "pcm_s16be" => "pcm_s16le"
    "pcm_s24be" => "pcm_s24le"
    "pcm_s32be" => "pcm_s32le"
    "pcm_f32be" => "pcm_f32le"
    "pcm_f64be" => "pcm_f64le"
    _ => codec
  }
}

///|
/// Extra stream metadata of the first MP4/MOV audio track for `ffprobe`:
/// sample-entry fourcc, sample count, average bit rate and the tags derived
/// from `mdhd`/`hdlr`/the sample entry.
pub struct MovAudioProbeInfo {
  codec_tag : String
  sample_count : Int64
  bit_rate : Int64
  language : String
  handler_name : String
  vendor_id : String
  track_id : Int
}

///|
pub fn probe_mov_audio_info(bytes : Bytes) -> MovAudioProbeInfo? {
  let track = mov_probe_audio_track(
    bytes, format => mov_probe_audio_codec(format, 16, "") is Some(_),
  ) catch {
    _ => return None
  }
  match track {
    Some(track) => {
      let codec = match mov_probe_audio_codec(track.format, track.bits, track.codec_id) {
        Some(codec) => if track.little_endian {
          mov_audio_codec_little_endian(codec)
        } else {
          codec
        }
        None => return None
      }
      let duration_ts = if track.duration > 0L {
        track.duration
      } else if track.sample_delta > 0 && track.sample_count > 0 {
        track.sample_count.to_int64() * track.sample_delta.to_int64()
      } else {
        0L
      }
      let bit_rate = if duration_ts > 0L && track.total_bytes > 0L &&
        track.timescale > 0 && !codec.has_prefix("pcm_") {
        track.total_bytes * 8L * track.timescale.to_int64() / duration_ts
      } else {
        0L
      }
      Some({
        codec_tag: track.format,
        sample_count: track.sample_count.to_int64(),
        bit_rate,
        language: track.language,
        handler_name: track.handler_name,
        vendor_id: track.vendor_id,
        track_id: track.track_id,
      })
    }
    None => None
  }
}

///|
fn probe_mkv_metadata_key(name : String) -> String {
  if name == "LEAD_PERFORMER" {
    "performer"
  } else if name == "PART_NUMBER" {
    "track"
  } else {
    name
  }
}

///|
fn probe_mkv_parse_simpletag(
  data : Bytes,
  start : Int,
  end : Int,
  targeted : Bool,
  out : Array[(String, String)],
) -> Unit raise {
  let mut p = start
  let mut name : String? = None
  let mut value : String? = None
  while p < end {
    let (id, ds, size, unknown) = mkv_read_header(data, p, end)
    guard !unknown else {
      fail("restricted: unknown-size Matroska SimpleTag child")
    }
    let e = ds + size.to_int()
    if id == 0x45A3U {
      name = Some(mkv_read_string(data, ds, e))
    } else if id == 0x4487U {
      value = Some(mkv_read_string(data, ds, e))
    } else if id == 0x67C8U {
      probe_mkv_parse_simpletag(data, ds, e, targeted, out)
    }
    match (name, value) {
      (Some(key), Some(text)) => {
        if !targeted {
          out.push((probe_mkv_metadata_key(key), text))
        }
        name = None
        value = None
      }
      _ => ()
    }
    p = e
  }
}

///|
fn probe_mkv_parse_tag(
  data : Bytes,
  start : Int,
  end : Int,
  out : Array[(String, String)],
) -> Unit raise {
  let mut p = start
  let mut targeted = false
  while p < end {
    let (id, ds, size, unknown) = mkv_read_header(data, p, end)
    guard !unknown else {
      fail("restricted: unknown-size Matroska Tag child")
    }
    let e = ds + size.to_int()
    if id == 0x63C0U {
      let mut q = ds
      while q < e {
        let (tid, tds, tsize, tunk) = mkv_read_header(data, q, e)
        guard !tunk else {
          fail("restricted: unknown-size Matroska Targets child")
        }
        let te = tds + tsize.to_int()
        if tid == 0x63C5U || tid == 0x63C4U || tid == 0x63C6U {
          if te > tds && mkv_read_uint(data, tds, te) != 0 {
            targeted = true
          }
        }
        q = te
      }
    } else if id == 0x67C8U {
      probe_mkv_parse_simpletag(data, ds, e, targeted, out)
    }
    p = e
  }
}

///|
fn probe_mkv_parse_tags(
  data : Bytes,
  start : Int,
  end : Int,
  out : Array[(String, String)],
) -> Unit raise {
  let mut p = start
  while p < end {
    let (id, ds, size, unknown) = mkv_read_header(data, p, end)
    guard !unknown else {
      fail("restricted: unknown-size Matroska Tags child")
    }
    let e = ds + size.to_int()
    if id == 0x7373U {
      probe_mkv_parse_tag(data, ds, e, out)
    }
    p = e
  }
}

///|
fn mkv_read_probe_tags(data : Bytes) -> Array[(String, String)] raise {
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
  guard seg_start >= 0 else { fail("restricted: Matroska file has no Segment") }
  let out : Array[(String, String)] = []
  let dummy_frames : Array[(Int, Bytes)] = []
  let mut p = seg_start
  while p < seg_end {
    let (id, ds, size, unknown) = mkv_read_header(data, p, seg_end)
    if id == 0x1254C367U {
      guard !unknown else { fail("restricted: unknown-size Matroska Tags") }
      let e = ds + size.to_int()
      probe_mkv_parse_tags(data, ds, e, out)
      p = e
    } else if id == 0x1F43B675U {
      if unknown {
        p = mkv_parse_unknown_cluster(data, ds, seg_end, dummy_frames)
      } else {
        p = ds + size.to_int()
      }
    } else {
      guard !unknown else {
        fail("restricted: unknown-size Matroska segment child")
      }
      p = ds + size.to_int()
    }
  }
  out
}

///|
/// The codec name of an AVI audio stream's `WAVEFORMATEX` tag.
fn avi_audio_codec_name(tag : Int, bits : Int) -> String {
  match tag {
    1 =>
      match bits {
        8 => "pcm_u8"
        16 => "pcm_s16le"
        24 => "pcm_s24le"
        32 => "pcm_s32le"
        _ => ""
      }
    3 =>
      match bits {
        32 => "pcm_f32le"
        64 => "pcm_f64le"
        _ => ""
      }
    2 => "adpcm_ms"
    0x11 => "adpcm_ima_wav"
    6 => "pcm_alaw"
    7 => "pcm_mulaw"
    0x50 => "mp2"
    0x55 => "mp3"
    0x2000 => "ac3"
    _ => ""
  }
}

///|
/// The `WAVEFORMATEX` format tag of an AVI audio stream, or 0.
pub fn probe_avi_audio_tag(bytes : Bytes) -> Int {
  let found = avi_find_audio_track(bytes) catch { _ => None }
  match found {
    Some(pair) => pair.1.format_tag
    None => 0
  }
}

///|
/// Offset of the first `movi` payload in an AVI file, or -1.
fn avi_movi_data_offset(bytes : Bytes) -> Int {
  let n = bytes.length()
  let mut at = 12
  while at + 12 <= n {
    let size = bytes[at + 4].to_int() |
      (bytes[at + 5].to_int() << 8) |
      (bytes[at + 6].to_int() << 16) |
      (bytes[at + 7].to_int() << 24)
    if bytes[at:at + 4].to_owned() == b"LIST" &&
      bytes[at + 8:at + 12].to_owned() == b"movi" {
      return at + 12
    }
    at = at + 8 + size + (size & 1)
  }
  -1
}

///|
/// The `dwLength` field of an AVI audio stream header, or 0.
pub fn probe_avi_audio_frames(bytes : Bytes) -> Int64 {
  let found = avi_find_audio_track(bytes) catch { _ => None }
  match found {
    Some(pair) => pair.1.length.to_int64()
    None => 0L
  }
}

///|
/// First audio stream of an AVI: (codec, sample_rate, channels, bits,
/// block_align, duration_seconds), or None.
pub fn probe_avi_audio_params(
  bytes : Bytes,
) -> (String, Int, Int, Int, Int, Double)? {
  let found = avi_find_audio_track(bytes) catch { _ => return None }
  match found {
    Some(pair) => {
      let (_, track) = pair
      let codec = avi_audio_codec_name(track.format_tag, track.bits)
      if codec == "" || track.sample_rate <= 0 || track.channels <= 0 {
        return None
      }
      let mut duration = 0.0
      // FFmpeg's AVI demuxer leaves PCM stream duration unset and the
      // generic estimator derives it from the file bytes after data_offset.
      let data_offset = avi_movi_data_offset(bytes)
      let unit_bits = track.channels * track.bits
      if codec.has_prefix("pcm_") && unit_bits > 0 && data_offset > 0 &&
        bytes.length() > data_offset {
        let data = (bytes.length() - data_offset).to_int64()
        let ticks = data * 8L / unit_bits.to_int64()
        duration = ticks.to_double() / track.sample_rate.to_double()
      }
      if duration <= 0.0 {
        let index = probe_packets_avi(bytes) catch { _ => None }
        match index {
          Some(index) => {
            let mut samples = 0L
            for packet in index.packets {
              if packet.stream_index == pair.0 {
                samples = samples + packet.duration
              }
            }
            if samples > 0L {
              duration = samples.to_double() / track.sample_rate.to_double()
            }
          }
          None => ()
        }
      }
      if duration <= 0.0 && track.scale > 0 && track.rate > 0 &&
        track.length > 0 {
        duration = track.length.to_double() * track.scale.to_double() /
          track.rate.to_double()
      }
      let align = if track.block_align > 0 {
        track.block_align
      } else {
        track.channels * (track.bits / 8)
      }
      Some((codec, track.sample_rate, track.channels, track.bits, align, duration))
    }
    None => None
  }
}

///|
pub fn probe_media(bytes : Bytes) -> Json? {
  if bytes.length() >= 4 &&
    bytes[0] == b'\x1a' &&
    bytes[1] == b'\x45' &&
    bytes[2] == b'\xdf' &&
    bytes[3] == b'\xa3' {
    let mkv_tags : Array[(String, String)] = mkv_read_probe_tags(bytes) catch {
      _ => []
    }
    let (track, frames) = mkv_audio_track_and_frames(bytes) catch {
      _ => match probe_mkv_video(bytes) {
        Some(env) => return Some(probe_envelope_add_tags(env, mkv_tags))
        None => return None
      }
    }
    let codec = match probe_mkv_codec_name(track) {
      Some(name) => name
      None =>
        match probe_mkv_video(bytes) {
          Some(env) => return Some(probe_envelope_add_tags(env, mkv_tags))
          None => return None
        }
    }
    guard track.channels > 0 && track.sample_rate > 0 else { return None }
    let mut duration = probe_mkv_duration_seconds(bytes)
    if duration <= 0.0 &&
      track.codec_id.has_prefix("A_PCM/") &&
      track.bits > 0 {
      let mut total_bytes = 0
      for frame in frames {
        total_bytes += frame.length()
      }
      let stride = track.channels * (track.bits / 8)
      if stride > 0 {
        duration = (total_bytes / stride).to_double() /
          track.sample_rate.to_double()
      }
    }
    return Some(
      probe_envelope_add_tags(
        probe_audio_envelope_seconds(
          "matroska,webm",
          codec,
          track.sample_rate.to_int(),
          track.channels.to_int(),
          duration,
        ),
        mkv_tags,
      ),
    )
  }
  if bytes.length() >= 12 &&
    bytes.has_prefix(b"RIFF") &&
    bytes[8:12] == b"WAVE" {
    match @wav.pcm_wav_read(bytes) {
      Ok(wave) => {
        let frames = wave.samples.length() /
          (wave.channels * (wave.bits_per_sample / 8))
        let codec = match wave.bits_per_sample {
          8 => "pcm_u8"
          16 => "pcm_s16le"
          24 => "pcm_s24le"
          _ => "pcm_s32le"
        }
        let tags = wav_probe_tags(bytes) catch { _ => [] }
        return Some(
          probe_audio_envelope_with_tags(
            "wav",
            codec,
            wave.sample_rate,
            wave.channels,
            frames.to_int64(),
            tags,
          ),
        )
      }
      Err(_) => ()
    }
    // 4-bit WAVE ADPCM: the same envelope, timed by the fact chunk (or the
    // payload when the codec restates the count, `wav_read_header`)
    match probe_adpcm_wav_info(bytes) {
      Some(info) => {
        let tags = wav_probe_tags(bytes) catch { _ => [] }
        return Some(
          probe_audio_envelope_with_tags(
            "wav",
            info.codec,
            info.sample_rate,
            info.channels,
            info.sample_count,
            tags,
          ),
        )
      }
      None => ()
    }
  }
  if bytes.has_prefix(@format_shared.w64_guid_riff) {
    match @format_decode.w64_pcm_open(bytes) {
      Ok(track) => {
        let tags : Array[(String, String)] = match
          @format_decode.w64_read_tags(bytes) {
          Ok(tags) => tags
          Err(_) => []
        }
        return Some(
          probe_audio_envelope_with_tags(
            "w64",
            track.codec,
            track.sample_rate,
            track.channels,
            track.total_samples,
            tags,
          ),
        )
      }
      Err(_) => ()
    }
  }
  if bytes.has_prefix(b"caff") {
    let caf = caf_parse(bytes) catch { _ => return None }
    let codec = match caf.codec_tag {
      0x63616C61 => "alac"
      0x34616D69 => "adpcm_ima_qt"
      0x6D63706C =>
        if (caf.format_flags & 1) != 0 {
          if caf.bits == 32 {
            if (caf.format_flags & 2) != 0 {
              "pcm_f32le"
            } else {
              "pcm_f32be"
            }
          } else if caf.bits == 64 {
            if (caf.format_flags & 2) != 0 {
              "pcm_f64le"
            } else {
              "pcm_f64be"
            }
          } else {
            ""
          }
        } else if caf.bits == 8 {
          "pcm_s8"
        } else if caf.bits == 16 || caf.bits == 24 || caf.bits == 32 {
          if (caf.format_flags & 2) != 0 {
            "pcm_s\{caf.bits}le"
          } else {
            "pcm_s\{caf.bits}be"
          }
        } else {
          ""
        }
      _ => ""
    }
    if codec == "" || caf.rate <= 0 || caf.channels <= 0 {
      return None
    }
    return Some(
      probe_audio_envelope_seconds(
        "caf",
        codec,
        caf.rate,
        caf.channels,
        caf.total_frames.to_double() / caf.rate.to_double(),
      ),
    )
  }
  if bytes.has_prefix(b"FORM") {
    match @format_decode.av_aiff_open(bytes) {
      Ok(demux) =>
        if demux.format.sample_rate > 0 && demux.format.channels > 0 {
          return Some(
            probe_audio_envelope(
              "aiff",
              demux.format.codec,
              demux.format.sample_rate,
              demux.format.channels,
              demux.sample_count,
            ),
          )
        } else {
          return None
        }
      Err(_) => ()
    }
  }
  if bytes.has_prefix(b".snd") {
    match @format_decode.av_au_open(bytes) {
      Ok(demux) =>
        if demux.format.sample_rate > 0 && demux.format.channels > 0 {
          return Some(
            probe_audio_envelope(
              "au",
              demux.format.codec,
              demux.format.sample_rate,
              demux.format.channels,
              demux.sample_count,
            ),
          )
        } else {
          return None
        }
      Err(_) => return None
    }
  }
  if bytes.has_prefix(b"EA3") || bytes.has_prefix(b"ea3") {
    let header = oma_parse_audio_header(bytes) catch { _ => return None }
    let n = bytes.length()
    if header.content_start >= n {
      return None
    }
    let payload_len = n - header.content_start
    match header.codec_tag {
      0 => {
        let rate = oma_srate_from_index((header.codec_params >> 13) & 7)
        let block_align = (header.codec_params & 0x3FF) * 8
        if rate > 0 && block_align > 0 {
          let packets = payload_len / block_align
          if packets > 0 {
            return Some(
              probe_audio_envelope(
                "oma",
                "atrac3",
                rate,
                2,
                packets.to_int64() * 1024L,
              ),
            )
          }
        }
      }
      3 => {
        let payload = bytes[header.content_start:n].to_owned()
        match @format_shared.av_mp3_open(payload) {
          Ok(track) =>
            if track.sample_rate > 0 && track.channels > 0 {
              return Some(
                probe_audio_envelope(
                  "oma",
                  track.codec,
                  track.sample_rate,
                  track.channels,
                  track.total_samples,
                ),
              )
            }
          Err(_) => ()
        }
      }
      4 =>
        if payload_len % 4 == 0 {
          let frames = payload_len / 4
          return Some(
            probe_audio_envelope(
              "oma",
              "pcm_s16be",
              44100,
              2,
              frames.to_int64(),
            ),
          )
        }
      34 => {
        let mut cur = header.content_start
        let mut blocks = 0
        while cur + 24 <= n {
          let tag24 = oma_be24(bytes, cur)
          if tag24 == 0 {
            break
          }
          if tag24 != 0x424C4B {
            break
          }
          let pkt_sz = oma_be16(bytes, cur + 4)
          if pkt_sz <= 0 || cur + 24 + pkt_sz > n {
            break
          }
          blocks += 1
          cur += 24 + pkt_sz
        }
        if blocks > 0 {
          return Some(
            probe_audio_envelope(
              "oma",
              "atrac3al",
              44100,
              2,
              blocks.to_int64() * 1024L,
            ),
          )
        }
      }
      _ => ()
    }
    return None
  }
  if bytes.length() >= 30 && asf_guid_is(bytes, 0, asf_guid_header) {
    let file = asf_parse_file(bytes) catch { _ => return None }
    let mut selected : AsfWmaTrack? = None
    for track in file.tracks {
      if selected is None && !track.is_video &&
        track.sample_rate > 0 && track.channels > 0 {
        selected = Some(track)
      }
    }
    match selected {
      Some(track) =>
        return Some(
          probe_audio_envelope_seconds(
            "asf",
            track.codec,
            track.sample_rate,
            track.channels,
            file.duration,
          ),
        )
      None => return None
    }
  }
  if bytes.length() >= 12 &&
    bytes.has_prefix(b"RIFF") &&
    avi_tag_is(bytes, 8, "AVI ") {
    let track = avi_find_video_track(bytes) catch {
      _ =>
        return match probe_avi_audio_params(bytes) {
          Some(info) => {
            let (codec, rate, channels, _, _, duration) = info
            Some(
              probe_audio_envelope_seconds(
                "avi", codec, rate, channels, duration,
              ),
            )
          }
          None => None
        }
    }
    let scale = track.scale
    let rate = track.rate
    if scale <= 0 || rate <= 0 {
      return None
    }
    let units = if track.length > 0 {
      track.length.to_double()
    } else {
      track.frames.length().to_double()
    }
    let duration = units * scale.to_double() / rate.to_double()
    let pix_fmt = probe_avi_pix_fmt(track, bytes)
    return Some(
      probe_video_envelope(
        "avi",
        track.codec,
        track.width,
        track.height,
        pix_fmt,
        duration,
        probe_rational(rate.to_int64(), scale.to_int64()),
      ),
    )
  }
  if bytes.length() >= 8 {
    let top_tag = mov_tag(bytes, 4)
    if top_tag == "ftyp" ||
      top_tag == "moov" ||
      top_tag == "mdat" ||
      top_tag == "free" ||
      top_tag == "skip" ||
      top_tag == "wide" {
      let video : MovVideoTrack? = try mov_find_video_track(bytes) catch {
        _ => None
      } noraise {
        track => Some(track)
      }
      match video {
        Some(track) =>
          if track.timescale > 0 && track.sample_delta > 0 {
            let duration = if track.duration > 0L {
              track.duration.to_double() / track.timescale.to_double()
            } else {
              track.samples.length().to_double() *
              track.sample_delta.to_double() /
              track.timescale.to_double()
            }
            let pix_fmt = probe_mov_pix_fmt(track, bytes)
            return Some(
              probe_video_envelope(
                "mov,mp4,m4a,3gp,3g2,mj2",
                track.codec,
                track.width,
                track.height,
                pix_fmt,
                duration,
                probe_rational(
                  track.timescale.to_int64(),
                  track.sample_delta.to_int64(),
                ),
              ),
            )
          }
        None => ()
      }
      let audio = mov_probe_audio_track(
        bytes, format => mov_probe_audio_codec(format, 16, "") is Some(_),
      ) catch { _ => None }
      match audio {
        Some(track) =>
          match mov_probe_audio_codec(track.format, track.bits, track.codec_id) {
            Some(codec) => {
              let codec = if track.little_endian {
                mov_audio_codec_little_endian(codec)
              } else {
                codec
              }
              let mut rate = track.sample_rate
              let mut channels = track.channels
              if track.format == "alac" {
                match track.cookie {
                  Some(cookie) =>
                    if cookie.length() >= 36 {
                      let cookie_channels = cookie[21].to_int()
                      let cookie_rate = mov_be32(cookie, 32)
                      if cookie_channels > 0 {
                        channels = cookie_channels
                      }
                      if cookie_rate > 0 {
                        rate = cookie_rate
                      }
                    }
                  None => ()
                }
              }
              if rate > 0 && channels > 0 {
                let duration = if track.duration > 0L && track.timescale > 0 {
                  track.duration.to_double() / track.timescale.to_double()
                } else if track.timescale > 0 && track.sample_delta > 0 {
                  track.sample_count.to_double() *
                  track.sample_delta.to_double() /
                  track.timescale.to_double()
                } else {
                  0.0
                }
                return Some(
                  probe_audio_envelope_seconds(
                    "mov,mp4,m4a,3gp,3g2,mj2",
                    codec,
                    rate,
                    channels,
                    duration,
                  ),
                )
              }
            }
            None => ()
          }
        None => ()
      }
      return None
    }
  }
  if bytes.length() >= 9 && bytes.has_prefix(b"FLV") {
    match flv_probe_info(bytes) {
      Some(info) =>
        return Some(
          probe_video_envelope(
            "flv",
            info.codec,
            info.width,
            info.height,
            info.pix_fmt,
            info.duration,
            probe_fps_rational(info.framerate),
          ),
        )
      None => return None
    }
  }
  if bytes.length() >= 4 && bytes.has_prefix(b".RMF") {
    let track = rm_parse_video_header(bytes) catch { _ => return None }
    return Some(
      probe_video_envelope(
        "rm",
        track.codec,
        track.width,
        track.height,
        "yuv420p",
        track.duration_ms.to_double() / 1000.0,
        probe_fps_from_fixed16(track.fps_fixed),
      ),
    )
  }
  if bytes.length() >= 480 &&
    bytes[0] == b'\x1f' &&
    bytes[1] == b'\x07' &&
    bytes[2] == b'\x00' {
    let info = match dv_header_info(bytes, 0) {
      Some(value) => value
      None => return None
    }
    if bytes.length() < info.frame_size {
      return None
    }
    let frames = bytes.length() / info.frame_size
    if frames <= 0 {
      return None
    }
    let frame_duration = if info.pal {
      1.0 / 25.0
    } else {
      1001.0 / 30000.0
    }
    return Some(
      probe_video_envelope(
        "dv",
        "dvvideo",
        info.width,
        info.height,
        info.pix_fmt,
        frames.to_double() * frame_duration,
        if info.pal {
          "25/1"
        } else {
          "30000/1001"
        },
      ),
    )
  }
  if bytes.length() >= 8 &&
    bytes[0].to_int() == 0 &&
    bytes[1].to_int() == 0 &&
    bytes[2].to_int() == 1 {
    let first = bytes[3].to_int()
    let first_ok = (first >= 0x20 && first <= 0x2f) ||
      first == 0xb0 || first == 0xb1 || first == 0xb2 ||
      first == 0xb3 || first == 0xb5 || first == 0xb6
    if first_ok && mpeg4_find_vop(bytes, 0) >= 0 {
      let decoder = @mpeg4.Mpeg4Decoder::new()
      let (w, h, fr_num, fr_den) = decoder.probe_stream(bytes)
      if w > 0 && h > 0 && fr_num > 0 && fr_den > 0 {
        return Some(
          probe_video_envelope(
            "m4v",
            "mpeg4",
            w,
            h,
            "yuv420p",
            0.0,
            probe_rational(fr_num.to_int64(), fr_den.to_int64()),
          ),
        )
      }
    }
  }
  // Uniform RawAudioTrack containers.
  for entry in [
    ("voc", b => @format_decode.av_voc_open(b)),
    ("pvf", b => @format_decode.av_pvf_open(b)),
    ("epaf", b => @format_decode.av_epaf_open(b)),
    ("svx", b => @format_decode.av_svx_open(b)),
    ("qoa", b => @format_decode.av_qoa_open(b)),
    ("ircam", b => @format_decode.ircam_open(b)),
    ("sox", b => @format_decode.sox_open(b)),
    ("nistsphere", b => @format_decode.sphere_open(b)),
    ("avr", b => @format_decode.avr_open(b)),
    ("wve", b => @format_decode.wve_open(b)),
    ("mmf", b => @format_decode.mmf_open(b)),
    ("sol", b => @format_decode.sol_open(b)),
    ("apc", b => @format_decode.apc_open(b)),
    ("maud", b => @format_decode.maud_open(b)),
    ("derf", b => @format_decode.derf_wady_open(b, wady=false)),
    ("wady", b => @format_decode.derf_wady_open(b, wady=true)),
  ] {
    let (name, open) = entry
    match open(bytes) {
      Ok(track) => {
        return Some(
          probe_audio_envelope(
            name,
            track.codec,
            track.sample_rate,
            track.channels,
            track.total_samples,
          ),
        )
      }
      Err(_) => ()
    }
  }
  match @format_decode.av_flac_open(bytes) {
    Ok(demux) => {
      let tags : Array[(String, String)] = match
        @format_shared.flac_read_tags(bytes) {
        Ok(tags) => tags
        Err(_) => []
      }
      return Some(
        probe_audio_envelope_with_tags(
          "flac",
          "flac",
          demux.sample_rate,
          demux.channels,
          demux.total_samples,
          tags,
        ),
      )
    }
    Err(_) => ()
  }
  match @format_decode.av_mpc7_open(bytes) {
    Ok(demux) => {
      return Some(
        probe_audio_envelope("mpc", "musepack7", demux.sample_rate, 2, (demux.frame_count * 1152).to_int64()),
      )
    }
    Err(_) => ()
  }
  match @format_decode.av_mpc8_open(bytes) {
    Ok(demux) => {
      return Some(
        probe_audio_envelope("mpc", "musepack8", demux.sample_rate, demux.channels, demux.samples),
      )
    }
    Err(_) => ()
  }
  match @format_decode.av_wv_open(bytes) {
    Ok(demux) => {
      let codec = if demux.is_dsd { "wavpack_dsd" } else { "wavpack" }
      return Some(
        probe_audio_envelope_with_tags("wv", codec, demux.sample_rate, demux.channels, demux.total_samples, demux.tags),
      )
    }
    Err(_) => ()
  }
  match @format_decode.av_ape_open(bytes) {
    Ok(demux) => {
      return Some(
        probe_audio_envelope("ape", "ape", demux.sample_rate, demux.channels, demux.total_samples),
      )
    }
    Err(_) => ()
  }
  match @format_decode.av_shorten_open(bytes) {
    Ok(demux) => {
      return Some(probe_audio_envelope("shn", "shorten", demux.sample_rate, demux.channels, 0L))
    }
    Err(_) => ()
  }
  match @format_decode.av_tta_open(bytes) {
    Ok(track) => {
      return Some(
        probe_audio_envelope(
          "tta",
          "tta",
          track.header.sample_rate,
          track.header.channels,
          track.header.total_samples,
        ),
      )
    }
    Err(_) => ()
  }
  match @format_decode.av_ogg_flac_open(bytes) {
    Ok(demux) => {
      return Some(
        probe_audio_envelope_with_tags("oggflac", "flac", demux.sample_rate, demux.channels, demux.total_samples, demux.tags),
      )
    }
    Err(_) => ()
  }
  match @format_decode.av_ogg_vorbis_open(bytes) {
    Ok(demux) => {
      return Some(
        probe_audio_envelope_with_tags("ogg", "vorbis", demux.sample_rate, demux.channels, demux.total_samples, demux.tags),
      )
    }
    Err(_) => ()
  }
  match @format_decode.av_ogg_speex_open(bytes) {
    Ok(demux) => {
      return Some(probe_audio_envelope_with_tags("ogg", "speex", demux.rate, demux.channels, demux.total_samples, demux.tags))
    }
    Err(_) => ()
  }
  match @format_decode.av_ogg_theora_open(bytes) {
    Ok(demux) =>
      if demux.width > 0 &&
        demux.height > 0 &&
        demux.fps_num > 0 &&
        demux.fps_den > 0 {
        let decoder = @theora.TheoraDecoder::new()
        decoder.parse_extradata(demux.extradata)
        if decoder.is_initialized() && decoder.error_count() == 0 {
          let duration = demux.total_frames.to_double() *
            demux.fps_den.to_double() /
            demux.fps_num.to_double()
          return Some(
            probe_video_envelope_with_tags(
              "ogg",
              "theora",
              demux.width.to_int(),
              demux.height.to_int(),
              decoder.pix_fmt(),
              duration,
              probe_rational(
                demux.fps_num.to_int64(),
                demux.fps_den.to_int64(),
              ),
              demux.tags,
            ),
          )
        }
        ()
      } else {
        ()
      }
    Err(_) => ()
  }
  match @format_decode.av_mlp_open(bytes) {
    Ok(demux) => {
      return Some(probe_audio_envelope("mlp", "mlp", demux.sample_rate, demux.channels, 0L))
    }
    Err(_) => ()
  }
  match @format_decode.av_truehd_open(bytes) {
    Ok(demux) => {
      return Some(probe_audio_envelope("truehd", "truehd", demux.sample_rate, demux.channels, 0L))
    }
    Err(_) => ()
  }
  match @format_decode.av_dsf_open(bytes) {
    Ok(track) => {
      return Some(
        probe_audio_envelope("dsf", track.codec, track.sample_rate, track.channels, track.total_samples),
      )
    }
    Err(_) => ()
  }
  match @format_decode.av_dff_open(bytes) {
    Ok(track) => {
      return Some(
        probe_audio_envelope("dff", track.codec, track.sample_rate, track.channels, track.total_samples),
      )
    }
    Err(_) => ()
  }
  match @format_decode.av_wsd_open(bytes) {
    Ok(demux) => {
      return Some(
        probe_audio_envelope_with_tags(
          "wsd",
          demux.track.codec,
          demux.track.sample_rate,
          demux.track.channels,
          demux.track.total_samples,
          demux.tags,
        ),
      )
    }
    Err(_) => ()
  }
  match @format_decode.av_sds_open(bytes) {
    Ok(demux) => {
      return Some(probe_audio_envelope("sds", "pcm_u32le", demux.sample_rate, demux.channels, demux.duration))
    }
    Err(_) => ()
  }
  match @format_decode.av_aea_open(bytes) {
    Ok(track) => {
      return Some(
        probe_audio_envelope(
          "aea",
          "atrac1",
          44100,
          track.channels,
          (track.frames.length() * 424).to_int64(),
        ),
      )
    }
    Err(_) => ()
  }
  match @format_decode.av_xwma_open(bytes) {
    Ok(demux) => {
      return Some(probe_audio_envelope("xwma", demux.codec, demux.sample_rate, demux.channels, demux.duration))
    }
    Err(_) => ()
  }
  match @format_decode.av_siff_open(bytes) {
    Ok(demux) =>
      if demux.is_sound_only && demux.streams.length() > 0 {
        let st = demux.streams[0]
        return Some(probe_audio_envelope("siff", st.codec, st.sample_rate, st.channels, 0L))
      } else {
        let mut video : @format_decode.SiffStream? = None
        for st in demux.streams {
          if video is None &&
            st.codec == "vb" &&
            st.width > 0 &&
            st.height > 0 {
            video = Some(st)
          }
        }
        match video {
          Some(st) => {
            let mut frames = 0L
            for p in demux.packets {
              if p.stream_index == st.index {
                frames += 1L
              }
            }
            if frames > 0L {
              return Some(
                probe_video_envelope(
                  "siff",
                  "vb",
                  st.width.to_int(),
                  st.height.to_int(),
                  "pal8",
                  frames.to_double() / 12.0,
                  "12/1",
                ),
              )
            }
          }
          None => ()
        }
      }
    Err(_) => ()
  }
  match @format_decode.av_lxf_open(bytes) {
    Ok(demux) => {
      let tb_num = demux.video_tb_num
      let tb_den = demux.video_tb_den
      let mut video_packet : Bytes? = None
      let mut video_packets = 0L
      for p in demux.packets {
        if p.stream_index == 0 {
          video_packets += 1L
          if video_packet is None {
            video_packet = Some(p.data)
          }
        }
      }
      let frames = if demux.duration > 0L {
        demux.duration
      } else {
        video_packets
      }
      if demux.video_codec == "dvvideo" && video_packet is Some(pkt) {
        match dv_header_info(pkt, 0) {
          Some(info) => {
            let fps_num = if info.pal { 25 } else { 30000 }
            let fps_den = if info.pal { 1 } else { 1001 }
            let duration = frames.to_double() * fps_den.to_double() /
              fps_num.to_double()
            return Some(
              probe_video_envelope(
                "lxf",
                "dvvideo",
                info.width,
                info.height,
                info.pix_fmt,
                duration,
                probe_rational(fps_num.to_int64(), fps_den.to_int64()),
              ),
            )
          }
          None => ()
        }
      } else if demux.video_codec == "mjpeg" &&
        video_packet is Some(pkt) &&
        tb_num > 0 &&
        tb_den > 0 {
        let (width, height, pix_fmt) = match probe_jpeg_sof(pkt) {
          Some(value) => value
          None => return None
        }
        let duration = frames.to_double() * tb_num.to_double() /
          tb_den.to_double()
        return Some(
          probe_video_envelope(
            "lxf",
            "mjpeg",
            width,
            height,
            pix_fmt,
            duration,
            probe_rational(tb_den.to_int64(), tb_num.to_int64()),
          ),
        )
      } else if (demux.video_codec == "mpeg1video" ||
        demux.video_codec == "mpeg2video") &&
        video_packet is Some(pkt) &&
        tb_num > 0 &&
        tb_den > 0 {
        match lxf_mpeg_sequence(pkt) {
          Some(info) => {
            let pix_fmt = if info.mpeg2 {
              if info.chroma_format == 2 {
                "yuv422p"
              } else if info.chroma_format == 3 {
                "yuv444p"
              } else {
                "yuv420p"
              }
            } else {
              "yuv420p"
            }
            let duration = frames.to_double() * tb_num.to_double() /
              tb_den.to_double()
            return Some(
              probe_video_envelope(
                "lxf",
                demux.video_codec,
                info.width,
                info.height,
                pix_fmt,
                duration,
                probe_rational(tb_den.to_int64(), tb_num.to_int64()),
              ),
            )
          }
          None => ()
        }
      }
      if demux.audio_codec != "" {
        let duration = frames.to_double() * tb_num.to_double() /
          tb_den.to_double()
        return Some(
          probe_audio_envelope_seconds(
            "lxf",
            demux.audio_codec,
            demux.sample_rate,
            demux.channels,
            duration,
          ),
        )
      }
    }
    Err(_) => ()
  }
  match @format_decode.av_swf_open(bytes) {
    Ok(demux) =>
      if demux.codec != "" {
        return Some(
          probe_audio_envelope("swf", demux.codec, demux.sample_rate, demux.channels, demux.duration),
        )
      } else {
        ()
      }
    Err(_) => ()
  }
  match @format_decode.av_wsvqa_open(bytes) {
    Ok(demux) => {
      let mut video : @format_decode.WsVqaStream? = None
      for st in demux.streams {
        if video is None &&
          st.codec == "ws_vqa" &&
          st.width > 0 &&
          st.height > 0 {
          video = Some(st)
        }
      }
      match video {
        Some(st) => {
          let mut frames = 0L
          for p in demux.packets {
            if p.stream_index == st.index {
              let end = p.pts + p.duration
              if end > frames {
                frames = end
              }
            }
          }
          let duration = if demux.frames > 0 && demux.fps > 0 {
            demux.frames.to_double() / demux.fps.to_double()
          } else if frames > 0L && demux.fps > 0 {
            frames.to_double() / demux.fps.to_double()
          } else {
            0.0
          }
          return Some(
            probe_video_envelope(
              "wsvqa",
              st.codec,
              st.width.to_int(),
              st.height.to_int(),
              "pal8",
              duration,
              probe_rational(demux.fps.to_int64(), 1L),
            ),
          )
        }
        None => {
          let mut found = false
          for st in demux.streams {
            if !found && st.sample_rate > 0 {
              found = true
              return Some(
                probe_audio_envelope(
                  "wsvqa",
                  st.codec,
                  st.sample_rate,
                  st.channels,
                  0L,
                ),
              )
            }
          }
        }
      }
    }
    Err(_) => ()
  }
  match @format_decode.av_y4m_open(bytes) {
    Ok(demux) => {
      return Some(
        probe_video_envelope(
          "y4m",
          "rawvideo",
          demux.width,
          demux.height,
          demux.pix_fmt,
          demux.duration_seconds(),
          "\{demux.frame_rate_num}/\{demux.frame_rate_den}",
        ),
      )
    }
    Err(_) => ()
  }
  match @format_decode.av_ivf_open(bytes) {
    Ok(demux) => {
      return Some(
        probe_video_envelope(
          "ivf",
          demux.codec,
          demux.width,
          demux.height,
          "",
          demux.frame_count.to_double() * demux.time_base_num.to_double() / demux.time_base_den.to_double(),
          "\{demux.time_base_den}/\{demux.time_base_num}",
        ),
      )
    }
    Err(_) => ()
  }
  if @format_decode.av_mxf_probe(bytes) > 0 {
    match @format_decode.av_mxf_open(bytes) {
      Ok(demux) => {
        let streams = mxf_streams_json(demux)
        return Some(
          {
            "ok": true,
            "probe": {
              "format": mxf_format_json(demux),
              "streams": Json::array(streams),
            },
          },
        )
      }
      Err(_) => ()
    }
  }
  let has_id3 = bytes.length() >= 3 &&
    bytes[0] == b'I' &&
    bytes[1] == b'D' &&
    bytes[2] == b'3'
  let has_mpeg_sync = bytes.length() >= 4 &&
    bytes[0].to_int() == 0xFF &&
    (bytes[1].to_int() & 0xE0) == 0xE0
  if has_id3 || has_mpeg_sync {
    match @format_shared.av_mp3_open(bytes) {
      Ok(track) => {
        let tags = mp3_read_tags(bytes) catch { _ => [] }
        return Some(
          probe_audio_envelope_with_tags(
            "mp3",
            track.codec,
            track.sample_rate,
            track.channels,
            track.total_samples,
            tags,
          ),
        )
      }
      Err(_) => ()
    }
  }
  None
}

///|
fn probe_gcd(a : Int64, b : Int64) -> Int64 {
  let mut x = a
  let mut y = b
  while y != 0L {
    let t = x % y
    x = y
    y = t
  }
  if x < 0L {
    -x
  } else {
    x
  }
}

///|
fn probe_rational(num : Int64, den : Int64) -> String {
  if num <= 0L || den <= 0L {
    return "0/1"
  }
  let g = probe_gcd(num, den)
  "\{num / g}/\{den / g}"
}

///|
fn probe_fps_rational(fps : Double) -> String {
  if fps <= 0.0 {
    return "0/1"
  }
  let rounded = (fps + 0.5).floor()
  if (fps - rounded).abs() < 0.0005 {
    return "\{rounded.to_int()}/1"
  }
  let ntsc = fps * 1001.0 / 1000.0
  let n = (ntsc + 0.5).floor()
  if (ntsc - n).abs() < 0.001 && n > 0.0 {
    return "\{(n.to_int() * 1000)}/1001"
  }
  probe_rational(((fps * 1000.0) + 0.5).floor().to_int().to_int64(), 1000L)
}

///|
fn probe_fps_from_fixed16(fixed : Int) -> String {
  if fixed <= 0 {
    return "0/1"
  }
  let hi = (fixed >> 16) & 0xffff
  let lo = fixed & 0xffff
  probe_fps_rational(hi.to_double() + lo.to_double() / 65536.0)
}

///|
fn probe_avi_pix_fmt(track : AviVideoTrack, data : Bytes) -> String {
  if track.codec == "msrle" {
    "pal8"
  } else if track.codec == "tscc" {
    if track.bpp == 8 {
      "pal8"
    } else if track.bpp == 16 {
      "rgb555le"
    } else if track.bpp == 24 {
      "bgr24"
    } else if track.bpp == 32 {
      "bgr0"
    } else {
      "rgb24"
    }
  } else if track.codec == "vp3" ||
    track.codec == "msmpeg4v1" ||
    track.codec == "mpeg4" {
    "yuv420p"
  } else if track.codec == "mjpeg" {
    if track.frames.length() > 0 {
      let (off, size) = track.frames[0]
      match probe_jpeg_sof(data[off:off + size].to_owned()) {
        Some((_, _, pix_fmt)) => pix_fmt
        None => ""
      }
    } else {
      ""
    }
  } else if track.codec == "mpeg1video" || track.codec == "mpeg2video" {
    if track.frames.length() > 0 {
      let (off, size) = track.frames[0]
      match lxf_mpeg_sequence(data[off:off + size].to_owned()) {
        Some(seq) =>
          if !seq.mpeg2 {
            "yuv420p"
          } else if seq.chroma_format == 2 {
            "yuv422p"
          } else if seq.chroma_format == 3 {
            "yuv444p"
          } else {
            "yuv420p"
          }
        None => ""
      }
    } else {
      ""
    }
  } else if track.codec == "dvvideo" {
    let (off, _) = track.frames[0]
    match dv_header_info(data, off) {
      Some(info) => info.pix_fmt
      None => ""
    }
  } else {
    ""
  }
}

///|
fn probe_mov_pix_fmt(track : MovVideoTrack, data : Bytes) -> String {
  if track.codec == "qtrle" {
    if track.depth == 1 ||
      track.depth == 2 ||
      track.depth == 4 ||
      track.depth == 8 ||
      track.depth == 33 ||
      track.depth == 34 ||
      track.depth == 36 ||
      track.depth == 40 {
      "pal8"
    } else if track.depth == 16 {
      "rgb555be"
    } else if track.depth == 24 {
      "rgb24"
    } else if track.depth == 32 {
      "bgra"
    } else {
      "rgb24"
    }
  } else if track.codec == "cinepak" {
    "rgb24"
  } else if track.codec == "msvideo1" || track.codec == "rpza" {
    "rgb555le"
  } else if track.codec == "smc" {
    "pal8"
  } else if track.codec == "8bps" {
    "bgr24"
  } else if track.codec == "mjpeg" {
    if track.samples.length() > 0 {
      let (off, size) = track.samples[0]
      match probe_jpeg_sof(data[off:off + size].to_owned()) {
        Some((_, _, pix_fmt)) => pix_fmt
        None => ""
      }
    } else {
      ""
    }
  } else if track.codec == "mpeg4" {
    "yuv420p"
  } else if track.codec == "dvvideo" {
    if track.samples.length() > 0 {
      let (off, _) = track.samples[0]
      match dv_header_info(data, off) {
        Some(info) => info.pix_fmt
        None => ""
      }
    } else {
      ""
    }
  } else {
    ""
  }
}

///|
fn probe_jpeg_sof(data : Bytes) -> (Int, Int, String)? {
  if data.length() < 4 ||
    data[0].to_int() != 0xff ||
    data[1].to_int() != 0xd8 {
    return None
  }
  let mut pos = 2
  while pos + 2 <= data.length() {
    if data[pos].to_int() != 0xff {
      return None
    }
    let mut marker_pos = pos
    while marker_pos + 1 < data.length() &&
      data[marker_pos].to_int() == 0xff &&
      data[marker_pos + 1].to_int() == 0xff {
      marker_pos += 1
    }
    if marker_pos + 1 >= data.length() {
      return None
    }
    let marker = data[marker_pos + 1].to_int()
    if marker == 0xd9 || marker == 0xda {
      return None
    }
    if marker >= 0xd0 && marker <= 0xd7 {
      pos = marker_pos + 2
      continue
    }
    if marker_pos + 4 > data.length() {
      return None
    }
    let seg_len = (data[marker_pos + 2].to_int() << 8) |
      data[marker_pos + 3].to_int()
    if seg_len < 2 || marker_pos + 2 + seg_len > data.length() {
      return None
    }
    let is_sof = (marker >= 0xc0 && marker <= 0xc3) ||
      (marker >= 0xc5 && marker <= 0xc7) ||
      (marker >= 0xc9 && marker <= 0xcb) ||
      (marker >= 0xcd && marker <= 0xcf)
    if is_sof {
      if seg_len < 8 || marker_pos + 10 > data.length() {
        return None
      }
      let precision = data[marker_pos + 4].to_int()
      let height = (data[marker_pos + 5].to_int() << 8) |
        data[marker_pos + 6].to_int()
      let width = (data[marker_pos + 7].to_int() << 8) |
        data[marker_pos + 8].to_int()
      let comps = data[marker_pos + 9].to_int()
      if width <= 0 || height <= 0 || precision != 8 {
        return None
      }
      if comps == 1 {
        return Some((width, height, "gray"))
      }
      if comps == 3 {
        if seg_len < 8 + comps * 3 {
          return None
        }
        let luma = data[marker_pos + 11].to_int()
        let chroma = data[marker_pos + 14].to_int()
        let lh = (luma >> 4) & 0x0f
        let lv = luma & 0x0f
        let ch = (chroma >> 4) & 0x0f
        let cv = chroma & 0x0f
        if lh <= 0 || lv <= 0 || ch <= 0 || cv <= 0 {
          return None
        }
        let hsub = if lh % ch == 0 { lh / ch } else { 0 }
        let vsub = if lv % cv == 0 { lv / cv } else { 0 }
        let pix_fmt = if hsub == 1 && vsub == 1 {
          "yuvj444p"
        } else if hsub == 2 && vsub == 1 {
          "yuvj422p"
        } else if hsub == 2 && vsub == 2 {
          "yuvj420p"
        } else {
          "yuvj420p"
        }
        return Some((width, height, pix_fmt))
      }
      return None
    }
    pos = marker_pos + 2 + seg_len
  }
  None
}
