///|
/// Minimal fragmented-MP4 (fMP4) segment writer, one track per segment plus a
/// muxed H.264+AAC pair with one `traf` per track in a shared `moof`.
/// Emits a DASH/HLS-style initialization segment (`ftyp`+`moov` with
/// `mvex`/`trex`) and media segments (`styp`+`moof`+`mdat`) that the existing
/// MOV demuxer and FFmpeg's `mov` demuxer both accept.  Tracks cover H.264
/// (`avc1`), HEVC (`hvc1`), AV1 (`av01`), VP9 (`vp09`), AAC (`mp4a`) and Opus
/// (`Opus`), which is what the DASH SegmentTemplate writer addresses as one
/// Representation per track.
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
/// One sample inside a media segment.  `duration` is in the track timescale.
pub struct Fmp4Sample {
  data : Bytes
  duration : Int32
  keyframe : Bool
  /// Presentation offset (PTS - DTS) in the track timescale.
  cts : Int32
}

///|
pub fn fmp4_sample(
  data : Bytes,
  duration : Int32,
  keyframe : Bool,
  cts~ : Int32 = 0,
) -> Fmp4Sample {
  { data, duration, keyframe, cts, }
}

///|
fn fmp4_u64(dst : Array[Byte], v : Int64) -> Unit {
  for i in 0..<8 {
    dst.push(((v >> (56 - 8 * i)) & 0xFFL).to_int().to_byte())
  }
}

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
fn fmp4_init_segment(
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
/// Initialization segment for an Opus track (`Opus`/`dOps`).  The media
/// timescale is normally 48000, the Opus decoder rate.
pub fn fmp4_opus_init_segment(
  channels : Int32,
  pre_skip : Int32,
  input_sample_rate : Int32,
  timescale : Int32,
  track_id~ : Int32 = 1,
  language~ : String = "und",
  cenc_kid~ : Bytes? = None,
) -> Result[Bytes, String] {
  if channels < 1 ||
    channels > 2 ||
    pre_skip < 0 ||
    input_sample_rate <= 0 ||
    timescale <= 0 ||
    track_id <= 0 {
    return Err("EINVAL: invalid Opus fMP4 stream parameters")
  }
  fmp4_init_segment(
    track_id,
    timescale,
    "soun",
    mp4_opus_entry(channels, pre_skip, input_sample_rate),
    0,
    0,
    mp4_language_code(language),
    cenc_kid~,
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
fn fmp4_styp() -> Array[Byte] {
  let body : Array[Byte] = []
  mp4_tag(body, "msdh")
  mp4_u32(body, 0U)
  for brand in ["msdh", "msix"] {
    mp4_tag(body, brand)
  }
  mp4_box("styp", body)
}

///|
fn fmp4_mfhd(sequence_number : Int32) -> Array[Byte] {
  let body : Array[Byte] = []
  mp4_u32(body, sequence_number.reinterpret_as_uint())
  mp4_full_box("mfhd", 0, 0, body)
}

///|
/// One `traf` with an explicit `trun` data offset.  `data_offset` is relative
/// to the enclosing `moof` start (`default-base-is-moof`) and points past the
/// 8-byte `mdat` header.
fn fmp4_traf(
  track_id : Int32,
  base_decode_time : Int64,
  samples : Array[Fmp4Sample],
  data_offset : UInt32,
  extra~ : Array[Array[Byte]] = [],
) -> Array[Byte] {
  let tfhd_body : Array[Byte] = []
  mp4_u32(tfhd_body, track_id.reinterpret_as_uint())
  mp4_u32(tfhd_body, samples[0].duration.reinterpret_as_uint())
  mp4_u32(tfhd_body, samples[0].data.length().reinterpret_as_uint())
  mp4_u32(tfhd_body, 0x01010000U)
  let tfhd = mp4_full_box("tfhd", 0, 0x020038, tfhd_body)

  let tfdt_body : Array[Byte] = []
  fmp4_u64(tfdt_body, base_decode_time)
  let tfdt = mp4_full_box("tfdt", 1, 0, tfdt_body)

  let mut has_cts = false
  let mut cts_version = 0
  for sample in samples {
    if sample.cts != 0 {
      has_cts = true
    }
    if sample.cts < 0 {
      cts_version = 1
    }
  }
  let mut uniform_duration = true
  for sample in samples {
    if sample.duration != samples[0].duration {
      uniform_duration = false
    }
  }
  let trun_body : Array[Byte] = []
  mp4_u32(trun_body, samples.length().reinterpret_as_uint())
  mp4_u32(trun_body, data_offset)
  for sample in samples {
    if !uniform_duration {
      mp4_u32(trun_body, sample.duration.reinterpret_as_uint())
    }
    mp4_u32(trun_body, sample.data.length().reinterpret_as_uint())
    mp4_u32(trun_body, if sample.keyframe { 0x02000000U } else { 0x01010000U })
    if has_cts {
      mp4_u32(trun_body, sample.cts.reinterpret_as_uint())
    }
  }
  let trun_flags = 0x0601 |
    (if has_cts { 0x0800 } else { 0 }) |
    (if uniform_duration { 0 } else { 0x0100 })
  let trun = mp4_full_box("trun", cts_version, trun_flags, trun_body)
  let children : Array[Array[Byte]] = [tfhd, tfdt, trun]
  children.append(extra)
  mp4_box("traf", mp4_cat(children))
}

///|
fn fmp4_payload(samples : Array[Fmp4Sample]) -> Array[Byte] {
  let data : Array[Byte] = []
  for sample in samples {
    for b in sample.data {
      data.push(b)
    }
  }
  data
}

///|
/// Initialization segment for an AC-3 track (`ac-3`/`dac3`).  `first_frame`
/// supplies the sample rate, channel count and `dac3` fields; media samples
/// are whole AC-3 frames with 1536-sample durations. `priming` is stored as an
/// `elst` media time for fragmented input.
pub fn fmp4_ac3_init_segment(
  first_frame : Bytes,
  track_id~ : Int32 = 1,
  language~ : String = "und",
  priming~ : Int32 = 0,
  cenc_kid~ : Bytes? = None,
) -> Result[Bytes, String] {
  let hdr = match @libavcodec.ac3_parse_header(first_frame) {
    Ok(h) => h
    Err(e) => return Err("EINVAL: \{e}")
  }
  if hdr.bitstream_id > 10 || track_id <= 0 || priming < 0 {
    return Err("EINVAL: invalid AC-3 fMP4 stream parameters")
  }
  fmp4_init_segment(
    track_id,
    hdr.sample_rate,
    "soun",
    mp4_ac3_entry(hdr),
    0,
    0,
    mp4_language_code(language),
    priming~,
    cenc_kid~,
  )
}

///|
/// Initialization segment for an E-AC-3 track (`ec-3`/`dec3`).  Media
/// samples are independent E-AC-3 frames (one substream). `priming` is stored
/// as an `elst` media time for fragmented input.
pub fn fmp4_eac3_init_segment(
  first_frame : Bytes,
  track_id~ : Int32 = 1,
  language~ : String = "und",
  priming~ : Int32 = 0,
  cenc_kid~ : Bytes? = None,
) -> Result[Bytes, String] {
  let hdr = match @libavcodec.ac3_parse_header(first_frame) {
    Ok(h) => h
    Err(e) => return Err("EINVAL: \{e}")
  }
  if hdr.bitstream_id <= 10 ||
    hdr.frame_type == 1 ||
    track_id <= 0 ||
    priming < 0 {
    return Err("EINVAL: invalid E-AC-3 fMP4 stream parameters")
  }
  fmp4_init_segment(
    track_id,
    hdr.sample_rate,
    "soun",
    mp4_eac3_entry(hdr),
    0,
    0,
    mp4_language_code(language),
    priming~,
    cenc_kid~,
  )
}

///|
/// Build one media segment (`styp`+`moof`+`mdat`).  `base_decode_time` is the
/// decode time of the first sample in the track timescale; `sequence_number`
/// goes into `mfhd`.
pub fn fmp4_media_segment(
  track_id : Int32,
  sequence_number : Int32,
  base_decode_time : Int64,
  samples : Array[Fmp4Sample],
) -> Result[Bytes, String] {
  fmp4_media_segment_impl(
    track_id, sequence_number, base_decode_time, samples, false,
  )
}

///|
/// Signed-DTS variant used by DASH for tracks whose first decode timestamp is
/// negative (H.264 reorder or Opus pre-skip). The public wrapper keeps its
/// historical non-negative validation.
fn fmp4_media_segment_signed(
  track_id : Int32,
  sequence_number : Int32,
  base_decode_time : Int64,
  samples : Array[Fmp4Sample],
) -> Result[Bytes, String] {
  fmp4_media_segment_impl(
    track_id, sequence_number, base_decode_time, samples, true,
  )
}

///|
fn fmp4_media_segment_impl(
  track_id : Int32,
  sequence_number : Int32,
  base_decode_time : Int64,
  samples : Array[Fmp4Sample],
  allow_negative : Bool,
) -> Result[Bytes, String] {
  if track_id <= 0 ||
    sequence_number < 0 ||
    (!allow_negative && base_decode_time < 0L) {
    return Err("EINVAL: invalid fMP4 media segment parameters")
  }
  if samples.length() == 0 {
    return Err("EINVAL: empty fMP4 media segment")
  }
  for sample in samples {
    if sample.data.length() == 0 || sample.duration <= 0 {
      return Err("EINVAL: empty fMP4 sample or duration")
    }
  }
  let mfhd = fmp4_mfhd(sequence_number)
  // The field width does not change with the value, so sizing the `moof`
  // with a zero offset first gives the final offset for every sample.
  let traf_ph = fmp4_traf(track_id, base_decode_time, samples, 0U)
  let moof_ph = mp4_box("moof", mp4_cat([mfhd, traf_ph]))
  let data_offset = moof_ph.length() + 8
  let moof = mp4_box(
    "moof",
    mp4_cat([
      mfhd,
      fmp4_traf(
        track_id,
        base_decode_time,
        samples,
        data_offset.reinterpret_as_uint(),
      ),
    ]),
  )
  Ok(
    Bytes::from_array(
      mp4_cat([fmp4_styp(), moof, mp4_box("mdat", fmp4_payload(samples))]),
    ),
  )
}

///|
/// Build one media segment carrying both a video and an audio fragment in a
/// single `moof`.  The `mdat` holds the video payloads followed by the audio
/// payloads; each `traf` points at its own run.
pub fn fmp4_av_media_segment(
  sequence_number : Int32,
  video_samples : Array[Fmp4Sample],
  audio_samples : Array[Fmp4Sample],
  video_track_id~ : Int32 = 1,
  audio_track_id~ : Int32 = 2,
  video_base_decode_time~ : Int64 = 0L,
  audio_base_decode_time~ : Int64 = 0L,
) -> Result[Bytes, String] {
  if video_track_id <= 0 ||
    audio_track_id <= 0 ||
    video_track_id == audio_track_id ||
    sequence_number < 0 ||
    video_base_decode_time < 0L ||
    audio_base_decode_time < 0L {
    return Err("EINVAL: invalid A/V fMP4 media segment parameters")
  }
  if video_samples.length() == 0 && audio_samples.length() == 0 {
    return Err("EINVAL: empty fMP4 media segment")
  }
  for samples in [video_samples, audio_samples] {
    for sample in samples {
      if sample.data.length() == 0 || sample.duration <= 0 {
        return Err("EINVAL: empty fMP4 sample or duration")
      }
    }
  }
  let mfhd = fmp4_mfhd(sequence_number)
  let parts_ph : Array[Array[Byte]] = [mfhd]
  if video_samples.length() > 0 {
    parts_ph.push(
      fmp4_traf(video_track_id, video_base_decode_time, video_samples, 0U),
    )
  }
  if audio_samples.length() > 0 {
    parts_ph.push(
      fmp4_traf(audio_track_id, audio_base_decode_time, audio_samples, 0U),
    )
  }
  let moof_ph = mp4_box("moof", mp4_cat(parts_ph))
  let video_offset = moof_ph.length() + 8
  let video_payload = fmp4_payload(video_samples)
  let audio_offset = video_offset + video_payload.length()
  let parts : Array[Array[Byte]] = [mfhd]
  if video_samples.length() > 0 {
    parts.push(
      fmp4_traf(
        video_track_id,
        video_base_decode_time,
        video_samples,
        video_offset.reinterpret_as_uint(),
      ),
    )
  }
  if audio_samples.length() > 0 {
    parts.push(
      fmp4_traf(
        audio_track_id,
        audio_base_decode_time,
        audio_samples,
        audio_offset.reinterpret_as_uint(),
      ),
    )
  }
  let moof = mp4_box("moof", mp4_cat(parts))
  let data = video_payload
  for sample in audio_samples {
    for b in sample.data {
      data.push(b)
    }
  }
  Ok(Bytes::from_array(mp4_cat([fmp4_styp(), moof, mp4_box("mdat", data)])))
}

///|
/// One `sidx` reference: a media subsegment (`moof`+`mdat`) and its duration
/// in the track timescale.
pub struct Fmp4SidxRef {
  size : Int32
  duration : Int64
}

///|
pub fn Fmp4SidxRef::new(size : Int32, duration : Int64) -> Fmp4SidxRef {
  { size, duration, }
}

///|
/// A global `sidx` box (version 1, as `movenc.c` writes for fragmented
/// output) indexing consecutive media subsegments that start right after the
/// box. `earliest_presentation_time` is in `timescale` units.
pub fn fmp4_sidx(
  track_id : Int32,
  timescale : Int32,
  earliest_presentation_time : Int64,
  refs : ArrayView[Fmp4SidxRef],
) -> Result[Bytes, String] {
  if track_id <= 0 || timescale <= 0 || earliest_presentation_time < 0L {
    return Err("EINVAL: invalid sidx parameters")
  }
  if refs.length() > 65535 {
    return Err("EINVAL: too many sidx references")
  }
  for r in refs {
    if r.size < 0 || r.duration < 0L || r.duration > 0xFFFFFFFFL {
      return Err("EINVAL: invalid sidx reference")
    }
  }
  let body : Array[Byte] = []
  mp4_u32(body, track_id.reinterpret_as_uint()) // reference_ID
  mp4_u32(body, timescale.reinterpret_as_uint())
  fmp4_u64(body, earliest_presentation_time)
  fmp4_u64(body, 0L) // first_offset: first moof follows the sidx
  mp4_u16(body, 0) // reserved
  mp4_u16(body, refs.length())
  for r in refs {
    mp4_u32(body, r.size.reinterpret_as_uint() & 0x7FFFFFFFU) // media ref
    mp4_u32(body, r.duration.to_int().reinterpret_as_uint())
    mp4_u32(body, 0x80000000U) // starts_with_SAP, SAP_type 0
  }
  Ok(Bytes::from_array(mp4_full_box("sidx", 1, 0, body)))
}
