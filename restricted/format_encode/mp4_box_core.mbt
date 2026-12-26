// Moved to the restricted format_encode package on 2026-12-08.
///|
/// Pure ISO BMFF / MP4 box-writing primitives.

///|
///
/// Copyright (c) 2003 Thomas Raivio
/// Copyright (c) 2004 Gildas Bazin <gbazin at videolan dot org>
/// Copyright (c) 2009 Baptiste Coudurier <baptiste dot coudurier at gmail dot com>
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
pub fn mp4_u16(dst : Array[Byte], v : Int32) -> Unit {
  dst.push(((v >> 8) & 0xFF).to_byte())
  dst.push((v & 0xFF).to_byte())
}


///|
pub fn mp4_u32(dst : Array[Byte], v : UInt32) -> Unit {
  for i in 0..<4 {
    dst.push(((v >> (24 - 8 * i)) & 0xFFU).to_byte())
  }
}


///|
/// Pack a 3-letter ISO 639-2/T code into the `mdhd` language field (pad bit
/// clear). Anything unrecognised becomes "und" (0x55C4), like movenc.
pub fn mp4_language_code(lang : String) -> Int32 {
  if lang.length() != 3 {
    return 0x55C4
  }
  let mut v = 0
  for i in 0..<3 {
    let c = lang[i].to_int() - 0x60
    if c < 1 || c > 26 {
      return 0x55C4
    }
    v = (v << 5) | c
  }
  v
}


///|
pub fn mp4_tag(dst : Array[Byte], tag : String) -> Unit {
  for c in tag {
    dst.push(c.to_int().to_byte())
  }
}


///|
pub fn mp4_box(tag : String, body : Array[Byte]) -> Array[Byte] {
  let out : Array[Byte] = []
  mp4_u32(out, (8 + body.length()).reinterpret_as_uint())
  mp4_tag(out, tag)
  out.append(body)
  out
}


///|
pub fn mp4_full_box(
  tag : String,
  version : Int32,
  flags : Int32,
  body : Array[Byte],
) -> Array[Byte] {
  let full : Array[Byte] = []
  mp4_u32(
    full,
    (version << 24).reinterpret_as_uint() | flags.reinterpret_as_uint(),
  )
  full.append(body)
  mp4_box(tag, full)
}


///|
pub fn mp4_cat(parts : Array[Array[Byte]]) -> Array[Byte] {
  let out : Array[Byte] = []
  for p in parts {
    out.append(p)
  }
  out
}


///|
/// `edts`/`elst` with a single edit that skips `priming` leading media
/// samples (AAC encoder delay), mirroring the edit list `movenc` writes for
/// `initial_padding`. `movie_timescale` is the enclosing movie time base,
/// `media_timescale` the track media one.
pub fn mp4_edit_list(
  priming : Int32,
  media_duration : Int32,
  movie_timescale : Int32,
  media_timescale : Int32,
) -> Array[Byte] {
  let skip = if priming < media_duration { priming } else { media_duration }
  let kept = media_duration - skip
  // Round the edit duration up: a truncated movie-timescale duration would
  // make demuxers trim the tail of the last kept frame.
  let movie_duration = (
      kept.to_int64() * movie_timescale.to_int64() +
      media_timescale.to_int64() -
      1L
    ) /
    media_timescale.to_int64()
  let body : Array[Byte] = []
  mp4_u32(body, 1U) // entry_count
  mp4_u32(body, movie_duration.to_int().reinterpret_as_uint())
  mp4_u32(body, skip.reinterpret_as_uint()) // media_time
  mp4_u32(body, 0x00010000U) // media_rate 1.0
  mp4_box("edts", mp4_full_box("elst", 0, 0, body))
}


///|
/// One-edit `edts` that starts playback at `media_time` (media timescale) and
/// presents `movie_duration` (movie timescale) units.
pub fn mp4_edit_list_at(media_time : Int32, movie_duration : Int32) -> Array[Byte] {
  let body : Array[Byte] = []
  mp4_u32(body, 1U) // entry_count
  mp4_u32(body, movie_duration.reinterpret_as_uint())
  mp4_u32(body, media_time.reinterpret_as_uint())
  mp4_u32(body, 0x00010000U)
  mp4_box("edts", mp4_full_box("elst", 0, 0, body))
}


///|
pub fn mp4_matrix(dst : Array[Byte]) -> Unit {
  let matrix : Array[UInt32] = [
    0x00010000U, 0U, 0U, 0U, 0x00010000U, 0U, 0U, 0U, 0x40000000U,
  ]
  for v in matrix {
    mp4_u32(dst, v)
  }
}


///|
/// `ctts` box for per-sample PTS-DTS offsets: consecutive equal offsets are
/// run-length merged, version 1 is used when any offset is negative, and
/// `None` means every offset is zero (box omitted).
pub fn mp4_ctts_box(cts : Array[Int32]) -> Array[Byte]? {
  let mut has_cts = false
  for c in cts {
    if c != 0 {
      has_cts = true
    }
  }
  if !has_cts {
    return None
  }
  let mut version = 0
  for c in cts {
    if c < 0 {
      version = 1
    }
  }
  let runs : Array[(Int32, Int32)] = []
  for c in cts {
    if runs.length() > 0 && runs[runs.length() - 1].1 == c {
      runs[runs.length() - 1] = (runs[runs.length() - 1].0 + 1, c)
    } else {
      runs.push((1, c))
    }
  }
  let body : Array[Byte] = []
  mp4_u32(body, runs.length().reinterpret_as_uint())
  for run in runs {
    mp4_u32(body, run.0.reinterpret_as_uint())
    mp4_u32(body, run.1.reinterpret_as_uint())
  }
  Some(mp4_full_box("ctts", version, 0, body))
}


///|
/// Video `edts` for a sample list with composition offsets: when the first
/// displayed PTS is positive (B-frame reorder delay), trim it so presentation
/// starts at 0. `total_duration` is the full media duration in the track
/// timescale (single-track writers use it as the movie timescale too).
pub fn mp4_video_edts(
  durations : Array[Int32],
  cts : Array[Int32],
  total_duration : Int32,
) -> Array[Byte] {
  let mut first_pts = 0L
  let mut dts = 0L
  for i in 0..<durations.length() {
    let c = if i < cts.length() { cts[i].to_int64() } else { 0L }
    let pts = dts + c
    if i == 0 || pts < first_pts {
      first_pts = pts
    }
    dts = dts + durations[i].to_int64()
  }
  if first_pts <= 0L || first_pts >= total_duration.to_int64() {
    return []
  }
  mp4_edit_list_at(first_pts.to_int(), total_duration)
}

///|
/// `VisualSampleEntry` with one decoder-config child, shared by the plain and
/// fragmented video writers.
pub fn mp4_visual_entry(
  width : Int32,
  height : Int32,
  tag : String,
  config_tag : String,
  config : Bytes,
) -> Array[Byte] {
  let body : Array[Byte] = []
  for _ in 0..<6 {
    body.push(b'\x00')
  }
  mp4_u16(body, 1) // data_reference_index
  mp4_u16(body, 0) // pre_defined
  mp4_u16(body, 0) // reserved
  for _ in 0..<3 {
    mp4_u32(body, 0U)
  }
  mp4_u16(body, width)
  mp4_u16(body, height)
  mp4_u32(body, 0x00480000U) // 72 dpi
  mp4_u32(body, 0x00480000U)
  mp4_u32(body, 0U)
  mp4_u16(body, 1) // frame_count
  for _ in 0..<32 {
    body.push(b'\x00') // compressorname
  }
  mp4_u16(body, 0x0018) // depth
  mp4_u16(body, 0xFFFF) // pre_defined = -1
  if config_tag != "" {
    let config_body : Array[Byte] = []
    for b in config {
      config_body.push(b)
    }
    body.append(mp4_box(config_tag, config_body))
  }
  mp4_box(tag, body)
}


///|
/// Build one non-fragmented video MP4.  `brands` is the `ftyp` compatible
/// brand list; callers writing a non-AVC track must not advertise `avc1`.
pub fn mp4_video_document(
  width : Int32,
  height : Int32,
  timescale : Int32,
  entry : Array[Byte],
  packets : Array[Bytes],
  durations : Array[Int32],
  keyframes : Array[Bool],
  cts : Array[Int32],
  language : Int32,
  brands~ : Array[String] = ["isom", "iso2", "avc1", "mp41"],
) -> Bytes {
  let sample_count = packets.length()
  let mut total_duration = 0
  for d in durations {
    total_duration = total_duration + d
  }
  let data : Array[Byte] = []
  for packet in packets {
    for b in packet {
      data.push(b)
    }
  }
  let ftyp_body : Array[Byte] = []
  mp4_tag(ftyp_body, "isom")
  mp4_u32(ftyp_body, 0x200U)
  for brand in brands {
    mp4_tag(ftyp_body, brand)
  }
  let ftyp = mp4_box("ftyp", ftyp_body)
  let mdat = mp4_box("mdat", data)
  let chunk_offset = ftyp.length() + 8

  let mvhd_body : Array[Byte] = []
  mp4_u32(mvhd_body, 0U)
  mp4_u32(mvhd_body, 0U)
  mp4_u32(mvhd_body, timescale.reinterpret_as_uint())
  mp4_u32(mvhd_body, total_duration.reinterpret_as_uint())
  mp4_u32(mvhd_body, 0x00010000U)
  mp4_u16(mvhd_body, 0x0100)
  mp4_u16(mvhd_body, 0)
  for _ in 0..<2 {
    mp4_u32(mvhd_body, 0U)
  }
  mp4_matrix(mvhd_body)
  for _ in 0..<6 {
    mp4_u32(mvhd_body, 0U)
  }
  mp4_u32(mvhd_body, 2U)
  let mvhd = mp4_full_box("mvhd", 0, 0, mvhd_body)

  let tkhd_body : Array[Byte] = []
  mp4_u32(tkhd_body, 0U)
  mp4_u32(tkhd_body, 0U)
  mp4_u32(tkhd_body, 1U)
  mp4_u32(tkhd_body, 0U)
  mp4_u32(tkhd_body, total_duration.reinterpret_as_uint())
  for _ in 0..<2 {
    mp4_u32(tkhd_body, 0U)
  }
  mp4_u16(tkhd_body, 0)
  mp4_u16(tkhd_body, 0)
  mp4_u16(tkhd_body, 0)
  mp4_u16(tkhd_body, 0)
  mp4_matrix(tkhd_body)
  mp4_u32(tkhd_body, (width << 16).reinterpret_as_uint())
  mp4_u32(tkhd_body, (height << 16).reinterpret_as_uint())
  let tkhd = mp4_full_box("tkhd", 0, 7, tkhd_body)

  let mdhd_body : Array[Byte] = []
  mp4_u32(mdhd_body, 0U)
  mp4_u32(mdhd_body, 0U)
  mp4_u32(mdhd_body, timescale.reinterpret_as_uint())
  mp4_u32(mdhd_body, total_duration.reinterpret_as_uint())
  mp4_u16(mdhd_body, language)
  mp4_u16(mdhd_body, 0)
  let mdhd = mp4_full_box("mdhd", 0, 0, mdhd_body)

  let hdlr_body : Array[Byte] = []
  mp4_u32(hdlr_body, 0U)
  mp4_tag(hdlr_body, "vide")
  for _ in 0..<3 {
    mp4_u32(hdlr_body, 0U)
  }
  mp4_tag(hdlr_body, "VideoHandler")
  hdlr_body.push(b'\x00')
  let hdlr = mp4_full_box("hdlr", 0, 0, hdlr_body)

  let vmhd_body : Array[Byte] = []
  mp4_u16(vmhd_body, 0)
  for _ in 0..<3 {
    mp4_u16(vmhd_body, 0)
  }
  let vmhd = mp4_full_box("vmhd", 0, 1, vmhd_body)

  let url_body : Array[Byte] = []
  mp4_u32(url_body, 1U)
  let url = mp4_box("url ", url_body)
  let dref_body : Array[Byte] = []
  mp4_u32(dref_body, 1U)
  dref_body.append(url)
  let dref = mp4_full_box("dref", 0, 0, dref_body)
  let dinf = mp4_box("dinf", dref)

  let stsd_body : Array[Byte] = []
  mp4_u32(stsd_body, 1U)
  stsd_body.append(entry)
  let stsd = mp4_full_box("stsd", 0, 0, stsd_body)

  let runs : Array[(Int32, Int32)] = []
  for d in durations {
    if runs.length() > 0 && runs[runs.length() - 1].1 == d {
      runs[runs.length() - 1] = (runs[runs.length() - 1].0 + 1, d)
    } else {
      runs.push((1, d))
    }
  }
  let stts_body : Array[Byte] = []
  mp4_u32(stts_body, runs.length().reinterpret_as_uint())
  for run in runs {
    mp4_u32(stts_body, run.0.reinterpret_as_uint())
    mp4_u32(stts_body, run.1.reinterpret_as_uint())
  }
  let stts = mp4_full_box("stts", 0, 0, stts_body)

  let mut has_cts = false
  for c in cts {
    if c != 0 {
      has_cts = true
    }
  }
  let ctts = if has_cts {
    let mut version = 0
    for c in cts {
      if c < 0 {
        version = 1
      }
    }
    let cts_runs : Array[(Int32, Int32)] = []
    for c in cts {
      if cts_runs.length() > 0 && cts_runs[cts_runs.length() - 1].1 == c {
        cts_runs[cts_runs.length() - 1] = (
          cts_runs[cts_runs.length() - 1].0 + 1,
          c,
        )
      } else {
        cts_runs.push((1, c))
      }
    }
    let body : Array[Byte] = []
    mp4_u32(body, cts_runs.length().reinterpret_as_uint())
    for run in cts_runs {
      mp4_u32(body, run.0.reinterpret_as_uint())
      mp4_u32(body, run.1.reinterpret_as_uint())
    }
    Some(mp4_full_box("ctts", version, 0, body))
  } else {
    None
  }

  let sync : Array[Int32] = []
  for i in 0..<keyframes.length() {
    if keyframes[i] {
      sync.push(i + 1)
    }
  }
  let stss = if sync.length() > 0 {
    let body : Array[Byte] = []
    mp4_u32(body, sync.length().reinterpret_as_uint())
    for n in sync {
      mp4_u32(body, n.reinterpret_as_uint())
    }
    Some(mp4_full_box("stss", 0, 0, body))
  } else {
    None
  }

  let stsc_body : Array[Byte] = []
  mp4_u32(stsc_body, if sample_count > 0 { 1U } else { 0U })
  if sample_count > 0 {
    mp4_u32(stsc_body, 1U)
    mp4_u32(stsc_body, sample_count.reinterpret_as_uint())
    mp4_u32(stsc_body, 1U)
  }
  let stsc = mp4_full_box("stsc", 0, 0, stsc_body)

  let stsz_body : Array[Byte] = []
  mp4_u32(stsz_body, 0U)
  mp4_u32(stsz_body, sample_count.reinterpret_as_uint())
  for packet in packets {
    mp4_u32(stsz_body, packet.length().reinterpret_as_uint())
  }
  let stsz = mp4_full_box("stsz", 0, 0, stsz_body)

  let stco_body : Array[Byte] = []
  mp4_u32(stco_body, if sample_count > 0 { 1U } else { 0U })
  if sample_count > 0 {
    mp4_u32(stco_body, chunk_offset.reinterpret_as_uint())
  }
  let stco = mp4_full_box("stco", 0, 0, stco_body)

  let stbl_parts : Array[Array[Byte]] = [stsd, stts]
  match ctts {
    Some(box) => stbl_parts.push(box)
    None => ()
  }
  match stss {
    Some(box) => stbl_parts.push(box)
    None => ()
  }
  stbl_parts.push(stsc)
  stbl_parts.push(stsz)
  stbl_parts.push(stco)
  let stbl = mp4_box("stbl", mp4_cat(stbl_parts))
  let minf = mp4_box("minf", mp4_cat([vmhd, dinf, stbl]))
  let mdia = mp4_box("mdia", mp4_cat([mdhd, hdlr, minf]))
  let edts = mp4_video_edts(durations, cts, total_duration)
  let trak_parts : Array[Array[Byte]] = [tkhd]
  if edts.length() > 0 {
    trak_parts.push(edts)
  }
  trak_parts.push(mdia)
  let trak = mp4_box("trak", mp4_cat(trak_parts))
  let moov = mp4_box("moov", mp4_cat([mvhd, trak]))
  Bytes::from_array(mp4_cat([ftyp, mdat, moov]))
}

