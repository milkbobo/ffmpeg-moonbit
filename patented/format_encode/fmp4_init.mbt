// Codec-specific fMP4 initialization from the FFmpeg n9.0.3 movenc.c port.
// Copyright (c) 2003 Thomas Raivio, (c) 2004 Gildas Bazin, and
// (c) 2009 Baptiste Coudurier. LGPL-2.1-or-later. WITHOUT ANY WARRANTY.
// Moved the initialization and CENC entry metadata on 2026-12-09.

///|
fn fmp4_dinf() -> Array[Byte] {
  let url_body : Array[Byte] = []
  mp4_u32(url_body, 1U) // self-contained
  let dref_body : Array[Byte] = []
  mp4_u32(dref_body, 1U)
  dref_body.append(mp4_box("url ", url_body))
  mp4_box("dinf", mp4_full_box("dref", 0, 0, dref_body))
}

///|
/// `stbl` for an initialization segment: the sample description only, with
/// empty sample tables (the fragments carry the samples).
fn fmp4_stbl(entry : Array[Byte]) -> Array[Byte] {
  let stsd_body : Array[Byte] = []
  mp4_u32(stsd_body, 1U)
  stsd_body.append(entry)
  let stsd = mp4_full_box("stsd", 0, 0, stsd_body)
  let stts_body : Array[Byte] = []
  mp4_u32(stts_body, 0U)
  let stts = mp4_full_box("stts", 0, 0, stts_body)
  let stsc_body : Array[Byte] = []
  mp4_u32(stsc_body, 0U)
  let stsc = mp4_full_box("stsc", 0, 0, stsc_body)
  let stsz_body : Array[Byte] = []
  mp4_u32(stsz_body, 0U)
  mp4_u32(stsz_body, 0U)
  let stsz = mp4_full_box("stsz", 0, 0, stsz_body)
  let stco_body : Array[Byte] = []
  mp4_u32(stco_body, 0U)
  let stco = mp4_full_box("stco", 0, 0, stco_body)
  mp4_box("stbl", mp4_cat([stsd, stts, stsc, stsz, stco]))
}

///|
fn fmp4_ftyp() -> Array[Byte] {
  let body : Array[Byte] = []
  mp4_tag(body, "isom")
  mp4_u32(body, 0x200U)
  for brand in ["isom", "iso6", "mp41", "dash"] {
    mp4_tag(body, brand)
  }
  mp4_box("ftyp", body)
}

///|
fn fmp4_mvhd(timescale : Int32, next_track_id : Int32) -> Array[Byte] {
  let body : Array[Byte] = []
  mp4_u32(body, 0U)
  mp4_u32(body, 0U)
  mp4_u32(body, timescale.reinterpret_as_uint())
  mp4_u32(body, 0U) // duration: fragments carry it
  mp4_u32(body, 0x00010000U)
  mp4_u16(body, 0x0100)
  mp4_u16(body, 0)
  for _ in 0..<2 {
    mp4_u32(body, 0U)
  }
  mp4_matrix(body)
  for _ in 0..<6 {
    mp4_u32(body, 0U)
  }
  mp4_u32(body, next_track_id.reinterpret_as_uint())
  mp4_full_box("mvhd", 0, 0, body)
}

///|
/// One `trak` for an initialization segment.  `handler` is `"vide"` or
/// `"soun"`, `entry` the sample description built by the codec helpers.
fn fmp4_trak(
  track_id : Int32,
  timescale : Int32,
  handler : String,
  entry : Array[Byte],
  width : Int32,
  height : Int32,
  language : Int32,
  priming~ : Int32 = 0,
) -> Array[Byte] {
  let tkhd_body : Array[Byte] = []
  mp4_u32(tkhd_body, 0U)
  mp4_u32(tkhd_body, 0U)
  mp4_u32(tkhd_body, track_id.reinterpret_as_uint())
  mp4_u32(tkhd_body, 0U)
  mp4_u32(tkhd_body, 0U) // duration
  for _ in 0..<2 {
    mp4_u32(tkhd_body, 0U)
  }
  mp4_u16(tkhd_body, 0)
  mp4_u16(tkhd_body, 0)
  mp4_u16(tkhd_body, if handler == "soun" { 0x0100 } else { 0 })
  mp4_u16(tkhd_body, 0)
  mp4_matrix(tkhd_body)
  mp4_u32(tkhd_body, (width << 16).reinterpret_as_uint())
  mp4_u32(tkhd_body, (height << 16).reinterpret_as_uint())
  let tkhd = mp4_full_box("tkhd", 0, 7, tkhd_body)

  let mdhd_body : Array[Byte] = []
  mp4_u32(mdhd_body, 0U)
  mp4_u32(mdhd_body, 0U)
  mp4_u32(mdhd_body, timescale.reinterpret_as_uint())
  mp4_u32(mdhd_body, 0U) // duration
  mp4_u16(mdhd_body, language)
  mp4_u16(mdhd_body, 0)
  let mdhd = mp4_full_box("mdhd", 0, 0, mdhd_body)

  let hdlr_body : Array[Byte] = []
  mp4_u32(hdlr_body, 0U)
  mp4_tag(hdlr_body, handler)
  for _ in 0..<3 {
    mp4_u32(hdlr_body, 0U)
  }
  mp4_tag(
    hdlr_body,
    if handler == "soun" {
      "SoundHandler"
    } else {
      "VideoHandler"
    },
  )
  hdlr_body.push(b'\x00')
  let hdlr = mp4_full_box("hdlr", 0, 0, hdlr_body)

  let media_header = if handler == "soun" {
    let body : Array[Byte] = []
    mp4_u16(body, 0)
    mp4_u16(body, 0)
    mp4_full_box("smhd", 0, 0, body)
  } else {
    let body : Array[Byte] = []
    mp4_u16(body, 0)
    for _ in 0..<3 {
      mp4_u16(body, 0)
    }
    mp4_full_box("vmhd", 0, 1, body)
  }
  let minf = mp4_box(
    "minf",
    mp4_cat([media_header, fmp4_dinf(), fmp4_stbl(entry)]),
  )
  let mdia = mp4_box("mdia", mp4_cat([mdhd, hdlr, minf]))
  let children : Array[Array[Byte]] = [tkhd]
  if priming > 0 {
    let body : Array[Byte] = []
    mp4_u32(body, 1U) // entry_count
    mp4_u32(body, 0U) // fragment duration is unknown in the init segment
    mp4_u32(body, priming.reinterpret_as_uint()) // media_time
    mp4_u32(body, 0x00010000U) // media_rate 1.0
    children.push(mp4_box("edts", mp4_full_box("elst", 0, 0, body)))
  }
  children.push(mdia)
  mp4_box("trak", mp4_cat(children))
}

///|
fn fmp4_trex(track_id : Int32) -> Array[Byte] {
  let body : Array[Byte] = []
  mp4_u32(body, track_id.reinterpret_as_uint())
  mp4_u32(body, 1U) // default_sample_description_index
  mp4_u32(body, 0U) // default_sample_duration
  mp4_u32(body, 0U) // default_sample_size
  mp4_u32(body, 0U) // default_sample_flags
  mp4_full_box("trex", 0, 0, body)
}

///|
/// Build the initialization segment for one track.
pub fn fmp4_init_segment(
  track_id : Int32,
  timescale : Int32,
  handler : String,
  entry : Array[Byte],
  width : Int32,
  height : Int32,
  language : Int32,
  priming~ : Int32 = 0,
  cenc_kid~ : Bytes? = None,
) -> Result[Bytes, String] {
  let entry = match cenc_kid {
    Some(kid) =>
      match fmp4_cenc_entry(entry, kid, handler == "vide") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
    None => entry
  }
  let children : Array[Array[Byte]] = [
    fmp4_mvhd(timescale, track_id + 1),
    fmp4_trak(
      track_id,
      timescale,
      handler,
      entry,
      width,
      height,
      language,
      priming~,
    ),
    mp4_box("mvex", fmp4_trex(track_id)),
  ]
  if cenc_kid is Some(_) {
    children.push(fmp4_cenc_pssh())
  }
  let moov = mp4_box("moov", mp4_cat(children))
  Ok(Bytes::from_array(mp4_cat([fmp4_ftyp(), moov])))
}

///|
/// Initialization segment for an H.264 track (`avc1`/`avcC`).
pub fn fmp4_h264_init_segment(
  width : Int32,
  height : Int32,
  timescale : Int32,
  avcc : Bytes,
  track_id~ : Int32 = 1,
  language~ : String = "und",
  cenc_kid~ : Bytes? = None,
) -> Result[Bytes, String] {
  if width <= 0 ||
    height <= 0 ||
    timescale <= 0 ||
    track_id <= 0 ||
    avcc.length() < 7 {
    return Err("EINVAL: invalid H.264 fMP4 stream parameters")
  }
  fmp4_init_segment(
    track_id,
    timescale,
    "vide",
    mp4_h264_entry(width, height, avcc),
    width,
    height,
    mp4_language_code(language),
    cenc_kid~,
  )
}

///|
/// Initialization segment for an AAC track (`mp4a`/`esds`).  The media
/// timescale is the sample rate, as in the plain MP4 AAC writer.
pub fn fmp4_aac_init_segment(
  sample_rate : Int32,
  channels : Int32,
  track_id~ : Int32 = 1,
  language~ : String = "und",
  cenc_kid~ : Bytes? = None,
) -> Result[Bytes, String] {
  if sample_rate <= 0 || channels < 1 || channels > 7 || track_id <= 0 {
    return Err("EINVAL: invalid AAC fMP4 stream parameters")
  }
  let mut rate_ok = false
  for rate in mp4_mux_rates() {
    if rate == sample_rate {
      rate_ok = true
    }
  }
  if !rate_ok {
    return Err("EINVAL: unsupported AAC sample rate")
  }
  fmp4_init_segment(
    track_id,
    sample_rate,
    "soun",
    mp4_aac_entry(sample_rate, channels),
    0,
    0,
    mp4_language_code(language),
    cenc_kid~,
  )
}

///|
/// Initialization segment for a HEVC track (`hvc1`/`hvcC`).
pub fn fmp4_hevc_init_segment(
  width : Int32,
  height : Int32,
  timescale : Int32,
  hvcc : Bytes,
  track_id~ : Int32 = 1,
  language~ : String = "und",
  cenc_kid~ : Bytes? = None,
) -> Result[Bytes, String] {
  if width <= 0 ||
    height <= 0 ||
    timescale <= 0 ||
    track_id <= 0 ||
    hvcc.length() < 4 {
    return Err("EINVAL: invalid HEVC fMP4 stream parameters")
  }
  fmp4_init_segment(
    track_id,
    timescale,
    "vide",
    mp4_hevc_entry(width, height, hvcc),
    width,
    height,
    mp4_language_code(language),
    cenc_kid~,
  )
}

///|
/// Initialization segment for an AV1 track (`av01`/`av1C`).
pub fn fmp4_av1_init_segment(
  width : Int32,
  height : Int32,
  timescale : Int32,
  av1c : Bytes,
  track_id~ : Int32 = 1,
  language~ : String = "und",
) -> Result[Bytes, String] {
  if width <= 0 ||
    height <= 0 ||
    timescale <= 0 ||
    track_id <= 0 ||
    av1c.length() < 4 {
    return Err("EINVAL: invalid AV1 fMP4 stream parameters")
  }
  fmp4_init_segment(
    track_id,
    timescale,
    "vide",
    mp4_av1_entry(width, height, av1c),
    width,
    height,
    mp4_language_code(language),
  )
}

///|
/// Initialization segment for a VP9 track (`vp09`/`vpcC`).
pub fn fmp4_vp9_init_segment(
  width : Int32,
  height : Int32,
  timescale : Int32,
  vpcc : Bytes,
  track_id~ : Int32 = 1,
  language~ : String = "und",
) -> Result[Bytes, String] {
  if width <= 0 ||
    height <= 0 ||
    timescale <= 0 ||
    track_id <= 0 ||
    vpcc.length() < 4 {
    return Err("EINVAL: invalid VP9 fMP4 stream parameters")
  }
  fmp4_init_segment(
    track_id,
    timescale,
    "vide",
    mp4_vp9_entry(width, height, vpcc),
    width,
    height,
    mp4_language_code(language),
  )
}

///|
/// Initialization segment carrying one H.264 or HEVC video track and one AAC,
/// Opus, AC-3 or E-AC-3 track in the same `moov` (progressive A/V fMP4 or a
/// muxed DASH Representation). The video track keeps `video_timescale`; the
/// audio timescale is the media sample rate. Opus uses a fixed 48 kHz timescale
/// and stores `audio_priming` as the `dOps` pre-skip value. AC-3/E-AC-3 require
/// an explicit `audio_entry` and store `audio_priming` as an `elst` media time.
pub fn fmp4_av_init_segment(
  width : Int32,
  height : Int32,
  video_timescale : Int32,
  avcc : Bytes,
  sample_rate : Int32,
  channels : Int32,
  video_track_id~ : Int32 = 1,
  audio_track_id~ : Int32 = 2,
  video_language~ : String = "und",
  audio_language~ : String = "und",
  video_codec~ : String = "h264",
  audio_codec~ : String = "aac",
  audio_priming~ : Int32 = 0,
  audio_entry~ : Array[Byte]? = None,
) -> Result[Bytes, String] {
  let min_config = if video_codec == "hevc" { 23 } else { 7 }
  if width <= 0 ||
    height <= 0 ||
    video_timescale <= 0 ||
    video_track_id <= 0 ||
    audio_track_id <= 0 ||
    video_track_id == audio_track_id ||
    avcc.length() < min_config ||
    (video_codec != "h264" && video_codec != "hevc") {
    return Err("EINVAL: invalid A/V fMP4 stream parameters")
  }
  if sample_rate <= 0 ||
    channels < 1 ||
    channels > 7 ||
    audio_priming < 0 ||
    (
      audio_codec != "aac" &&
      audio_codec != "opus" &&
      audio_codec != "ac3" &&
      audio_codec != "eac3"
    ) {
    return Err("EINVAL: invalid A/V fMP4 stream parameters")
  }
  if (audio_codec == "ac3" || audio_codec == "eac3") && audio_entry is None {
    return Err("EINVAL: AC-3/E-AC-3 fMP4 requires an explicit audio entry")
  }
  if audio_entry is Some(entry) && entry.length() == 0 {
    return Err("EINVAL: invalid A/V fMP4 stream parameters")
  }
  if audio_codec == "opus" && (sample_rate != 48000 || channels > 2) {
    return Err("EINVAL: invalid Opus fMP4 stream parameters")
  }
  if audio_codec == "aac" {
    let mut rate_ok = false
    for rate in mp4_mux_rates() {
      if rate == sample_rate {
        rate_ok = true
      }
    }
    if !rate_ok {
      return Err("EINVAL: unsupported AAC sample rate")
    }
  }
  let video_entry = if video_codec == "hevc" {
    mp4_hevc_entry(width, height, avcc)
  } else {
    mp4_h264_entry(width, height, avcc)
  }
  let audio_entry = match audio_entry {
    Some(entry) => entry
    None =>
      if audio_codec == "opus" {
        mp4_opus_entry(channels, audio_priming, sample_rate)
      } else {
        mp4_aac_entry(sample_rate, channels)
      }
  }
  let next_track_id = if video_track_id > audio_track_id {
    video_track_id + 1
  } else {
    audio_track_id + 1
  }
  let moov = mp4_box(
    "moov",
    mp4_cat([
      fmp4_mvhd(video_timescale, next_track_id),
      fmp4_trak(
        video_track_id,
        video_timescale,
        "vide",
        video_entry,
        width,
        height,
        mp4_language_code(video_language),
      ),
      fmp4_trak(
        audio_track_id,
        sample_rate,
        "soun",
        audio_entry,
        0,
        0,
        mp4_language_code(audio_language),
        priming=if audio_codec == "ac3" || audio_codec == "eac3" {
          audio_priming
        } else {
          0
        },
      ),
      mp4_box(
        "mvex",
        mp4_cat([fmp4_trex(video_track_id), fmp4_trex(audio_track_id)]),
      ),
    ]),
  )
  Ok(Bytes::from_array(mp4_cat([fmp4_ftyp(), moov])))
}

///|
fn fmp4_cenc_tag(data : Bytes, offset : Int32) -> String {
  let chars : Array[Char] = []
  for i in 0..<4 {
    chars.push(data[offset + i].to_char())
  }
  String::from_array(chars[:])
}

///|
fn fmp4_cenc_sinf(original_format : String, kid : Bytes) -> Array[Byte] {
  let frma_body : Array[Byte] = []
  mp4_tag(frma_body, original_format)
  let frma = mp4_box("frma", frma_body)
  let schm_body : Array[Byte] = []
  mp4_tag(schm_body, "cenc")
  mp4_u32(schm_body, 0x00010000U)
  let schm = mp4_full_box("schm", 0, 0, schm_body)
  let tenc_body : Array[Byte] = []
  tenc_body.push(b'\x00') // reserved
  tenc_body.push(b'\x00') // crypt/skip pattern
  tenc_body.push(b'\x01') // is_protected
  tenc_body.push(b'\x10') // per-sample IV size
  for byte in kid {
    tenc_body.push(byte)
  }
  let tenc = mp4_full_box("tenc", 0, 0, tenc_body)
  let schi = mp4_box("schi", tenc)
  mp4_box("sinf", mp4_cat([frma, schm, schi]))
}

///|
fn fmp4_cenc_entry(
  entry : Array[Byte],
  kid : Bytes,
  video : Bool,
) -> Result[Array[Byte], String] {
  if entry.length() < 8 || kid.length() != 16 {
    return Err("EINVAL: invalid CENC sample entry parameters")
  }
  let size = (entry[0].to_int() << 24) |
    (entry[1].to_int() << 16) |
    (entry[2].to_int() << 8) |
    entry[3].to_int()
  if size != entry.length() {
    return Err("EINVAL: invalid CENC sample entry size")
  }
  let original_format = fmp4_cenc_tag(Bytes::from_array(entry[:]), 4)
  let body : Array[Byte] = []
  for i in 8..<entry.length() {
    body.push(entry[i])
  }
  body.append(fmp4_cenc_sinf(original_format, kid))
  let out : Array[Byte] = []
  mp4_u32(out, (8 + body.length()).reinterpret_as_uint())
  mp4_tag(out, if video { "encv" } else { "enca" })
  out.append(body)
  Ok(out)
}

///|
fn fmp4_cenc_pssh() -> Array[Byte] {
  let body : Array[Byte] = []
  for
    byte in b"\x10\x77\xef\xec\xc0\xb2\x4d\x02\xac\xe3\x3c\x1e\x52\xe2\xfb\x4b" {
    body.push(byte)
  }
  mp4_u32(body, 0U) // empty data
  mp4_full_box("pssh", 0, 0, body)
}
