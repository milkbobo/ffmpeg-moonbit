///|
/// Minimal in-memory AAC-in-MP4 writer.  Emits one audio track with a
/// non-fragmented `ftyp`/`mdat`/`moov` layout and the sample tables the
/// existing MOV demuxer consumes (`stsd`/`stts`/`stsc`/`stsz`/`stco`).
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
pub struct Mp4AacMuxer {
  sample_rate : Int32
  channels : Int32
  /// Encoder delay in media samples, expressed as an `elst` edit.
  priming : Int32
  /// The `stsd` sample entry (AAC, AC-3, E-AC-3, ...).
  entry : Array[Byte]
  language : Int32
  packets : Array[Bytes]
  durations : Array[Int32]
}

///|
pub fn mp4_aac_muxer_new(
  sample_rate : Int32,
  channels : Int32,
  /// Leading samples (AAC encoder delay) to skip via `edts`/`elst`.
  priming~ : Int32 = 0,
  language~ : String = "und",
) -> Result[Mp4AacMuxer, String] {
  if sample_rate <= 0 || channels < 1 || channels > 7 || priming < 0 {
    return Err("EINVAL: invalid AAC MP4 stream parameters")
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
  mp4_audio_muxer_new(
    mp4_aac_entry(sample_rate, channels),
    sample_rate,
    channels,
    priming~,
    language~,
  )
}

///|
/// Generic one-track MP4 audio muxer: `entry` is a complete sample entry
/// (built by `mp4_aac_entry`, `mp4_ac3_entry`, `mp4_eac3_entry`, ...).
pub fn mp4_audio_muxer_new(
  entry : Array[Byte],
  sample_rate : Int32,
  channels : Int32,
  priming~ : Int32 = 0,
  language~ : String = "und",
) -> Result[Mp4AacMuxer, String] {
  if sample_rate <= 0 || channels < 1 || entry.length() == 0 || priming < 0 {
    return Err("EINVAL: invalid MP4 audio stream parameters")
  }
  Ok({
    sample_rate,
    channels,
    priming,
    entry,
    language: mp4_language_code(language),
    packets: [],
    durations: [],
  })
}

///|
/// Append one raw AAC access unit. `duration` is in the media timescale
/// (typically 1024 samples).
pub fn Mp4AacMuxer::write_packet(
  self : Mp4AacMuxer,
  packet : Bytes,
  duration~ : Int32 = 1024,
) -> Result[Unit, String] {
  if packet.length() == 0 || duration <= 0 {
    return Err("EINVAL: empty audio packet or duration")
  }
  self.packets.push(packet)
  self.durations.push(duration)
  Ok(())
}

///|
/// Encode mono or stereo PCM as AAC-LC MP4 at the source sample rate.
/// The edit list skips encoder priming and the last packet duration
/// excludes padding.
pub fn DecodedAudio::to_mp4_aac(self : DecodedAudio) -> Bytes raise MediaError {
  guard self.channels == 1 || self.channels == 2 else {
    raise UnsupportedCodec("MP4 AAC-LC export requires mono or stereo")
  }
  let frame_size = 1024
  let mux = match
    mp4_aac_muxer_new(self.sample_rate, self.channels, priming=frame_size) {
    Ok(value) => value
    Err(error) => raise DecodeError(error)
  }
  let samples = self.samples[0].length()
  let mut pts = -frame_size
  self.encode_aac_lc(payload => {
    let duration = if pts < 0 {
      frame_size
    } else {
      (samples - pts).min(frame_size)
    }
    pts += duration
    mux.write_packet(payload.to_owned(), duration~)
  })
  mux.finish()
}

///|
pub fn Mp4AacMuxer::finish(self : Mp4AacMuxer) -> Bytes {
  let sample_count = self.packets.length()
  let mut total_duration = 0
  for d in self.durations {
    total_duration = total_duration + d
  }
  let data : Array[Byte] = []
  for packet in self.packets {
    for b in packet {
      data.push(b)
    }
  }
  // ftyp is 32 bytes, so the mdat payload starts at 40.
  let ftyp_body : Array[Byte] = []
  mp4_tag(ftyp_body, "isom")
  mp4_u32(ftyp_body, 0x200U)
  for brand in ["isom", "iso2", "mp41"] {
    mp4_tag(ftyp_body, brand)
  }
  let ftyp = mp4_box("ftyp", ftyp_body)
  let mdat = mp4_box("mdat", data)
  let chunk_offset = ftyp.length() + 8
  let priming = if self.priming < total_duration {
    self.priming
  } else {
    total_duration
  }
  let display_duration = total_duration - priming
  let edts : Array[Byte] = if priming > 0 {
    mp4_edit_list(priming, total_duration, self.sample_rate, self.sample_rate)
  } else {
    []
  }

  let mvhd_body : Array[Byte] = []
  mp4_u32(mvhd_body, 0U)
  mp4_u32(mvhd_body, 0U)
  mp4_u32(mvhd_body, self.sample_rate.reinterpret_as_uint())
  mp4_u32(mvhd_body, display_duration.reinterpret_as_uint())
  mp4_u32(mvhd_body, 0x00010000U) // rate
  mp4_u16(mvhd_body, 0x0100) // volume
  mp4_u16(mvhd_body, 0)
  for _ in 0..<2 {
    mp4_u32(mvhd_body, 0U)
  }
  mp4_matrix(mvhd_body)
  for _ in 0..<6 {
    mp4_u32(mvhd_body, 0U)
  }
  mp4_u32(mvhd_body, 2U) // next_track_id
  let mvhd = mp4_full_box("mvhd", 0, 0, mvhd_body)

  let tkhd_body : Array[Byte] = []
  mp4_u32(tkhd_body, 0U)
  mp4_u32(tkhd_body, 0U)
  mp4_u32(tkhd_body, 1U) // track_id
  mp4_u32(tkhd_body, 0U)
  mp4_u32(tkhd_body, display_duration.reinterpret_as_uint())
  for _ in 0..<2 {
    mp4_u32(tkhd_body, 0U)
  }
  mp4_u16(tkhd_body, 0) // layer
  mp4_u16(tkhd_body, 0) // alternate_group
  mp4_u16(tkhd_body, 0x0100) // volume
  mp4_u16(tkhd_body, 0)
  mp4_matrix(tkhd_body)
  mp4_u32(tkhd_body, 0U) // width
  mp4_u32(tkhd_body, 0U) // height
  let tkhd = mp4_full_box("tkhd", 0, 7, tkhd_body)

  let mdhd_body : Array[Byte] = []
  mp4_u32(mdhd_body, 0U)
  mp4_u32(mdhd_body, 0U)
  mp4_u32(mdhd_body, self.sample_rate.reinterpret_as_uint())
  mp4_u32(mdhd_body, total_duration.reinterpret_as_uint())
  mp4_u16(mdhd_body, self.language)
  mp4_u16(mdhd_body, 0)
  let mdhd = mp4_full_box("mdhd", 0, 0, mdhd_body)

  let hdlr_body : Array[Byte] = []
  mp4_u32(hdlr_body, 0U)
  mp4_tag(hdlr_body, "soun")
  for _ in 0..<3 {
    mp4_u32(hdlr_body, 0U)
  }
  mp4_tag(hdlr_body, "SoundHandler")
  hdlr_body.push(b'\x00')
  let hdlr = mp4_full_box("hdlr", 0, 0, hdlr_body)

  let smhd_body : Array[Byte] = []
  mp4_u16(smhd_body, 0)
  mp4_u16(smhd_body, 0)
  let smhd = mp4_full_box("smhd", 0, 0, smhd_body)

  let url_body : Array[Byte] = []
  mp4_u32(url_body, 1U) // self-contained
  let url = mp4_box("url ", url_body)
  let dref_body : Array[Byte] = []
  mp4_u32(dref_body, 1U)
  dref_body.append(url)
  let dref = mp4_full_box("dref", 0, 0, dref_body)
  let dinf = mp4_box("dinf", dref)

  let stsd_body : Array[Byte] = []
  mp4_u32(stsd_body, 1U)
  stsd_body.append(self.entry)
  let stsd = mp4_full_box("stsd", 0, 0, stsd_body)

  let stts_body : Array[Byte] = []
  let runs : Array[(Int32, Int32)] = []
  for d in self.durations {
    if runs.length() > 0 && runs[runs.length() - 1].1 == d {
      runs[runs.length() - 1] = (runs[runs.length() - 1].0 + 1, d)
    } else {
      runs.push((1, d))
    }
  }
  mp4_u32(stts_body, runs.length().reinterpret_as_uint())
  for run in runs {
    mp4_u32(stts_body, run.0.reinterpret_as_uint())
    mp4_u32(stts_body, run.1.reinterpret_as_uint())
  }
  let stts = mp4_full_box("stts", 0, 0, stts_body)

  let stsc_body : Array[Byte] = []
  mp4_u32(stsc_body, if sample_count > 0 { 1U } else { 0U })
  if sample_count > 0 {
    mp4_u32(stsc_body, 1U) // first_chunk
    mp4_u32(stsc_body, sample_count.reinterpret_as_uint())
    mp4_u32(stsc_body, 1U) // sample_description_index
  }
  let stsc = mp4_full_box("stsc", 0, 0, stsc_body)

  let stsz_body : Array[Byte] = []
  mp4_u32(stsz_body, 0U)
  mp4_u32(stsz_body, sample_count.reinterpret_as_uint())
  for packet in self.packets {
    mp4_u32(stsz_body, packet.length().reinterpret_as_uint())
  }
  let stsz = mp4_full_box("stsz", 0, 0, stsz_body)

  let stco_body : Array[Byte] = []
  mp4_u32(stco_body, if sample_count > 0 { 1U } else { 0U })
  if sample_count > 0 {
    mp4_u32(stco_body, chunk_offset.reinterpret_as_uint())
  }
  let stco = mp4_full_box("stco", 0, 0, stco_body)

  let stbl = mp4_box("stbl", mp4_cat([stsd, stts, stsc, stsz, stco]))
  let minf = mp4_box("minf", mp4_cat([smhd, dinf, stbl]))
  let mdia = mp4_box("mdia", mp4_cat([mdhd, hdlr, minf]))
  let trak = mp4_box("trak", mp4_cat([tkhd, edts, mdia]))
  let moov = mp4_box("moov", mp4_cat([mvhd, trak]))
  Bytes::from_array(mp4_cat([ftyp, mdat, moov]))
}

///|
/// One-track AC-3-in-MP4 muxer.  `first_frame` supplies the sample rate,
/// channel count and `dac3` fields; the caller writes every frame (including
/// this one) with a 1536-sample duration. The `ac-3`/`dac3` entry lives in
/// `pending_review/format_encode`; this slice only wires the shared audio
/// muxer.
pub fn mp4_ac3_muxer_new(
  first_frame : Bytes,
  language~ : String = "und",
) -> Result[Mp4AacMuxer, String] {
  let hdr = match @libavcodec.ac3_parse_header(first_frame) {
    Ok(h) => h
    Err(e) => return Err("EINVAL: \{e}")
  }
  if hdr.bitstream_id > 10 {
    return Err("EINVAL: E-AC-3 frame in an AC-3 muxer")
  }
  mp4_audio_muxer_new(
    mp4_ac3_entry(hdr),
    hdr.sample_rate,
    hdr.channels,
    language~,
  )
}

///|
/// One-track E-AC-3-in-MP4 muxer (independent frames, one substream); the
/// `ec-3`/`dec3` entry lives in `pending_review/format_encode`. */
pub fn mp4_eac3_muxer_new(
  first_frame : Bytes,
  language~ : String = "und",
) -> Result[Mp4AacMuxer, String] {
  let hdr = match @libavcodec.ac3_parse_header(first_frame) {
    Ok(h) => h
    Err(e) => return Err("EINVAL: \{e}")
  }
  if hdr.bitstream_id <= 10 || hdr.frame_type == 1 {
    return Err("EINVAL: frame is not an independent E-AC-3 frame")
  }
  mp4_audio_muxer_new(
    mp4_eac3_entry(hdr),
    hdr.sample_rate,
    hdr.channels,
    language~,
  )
}

