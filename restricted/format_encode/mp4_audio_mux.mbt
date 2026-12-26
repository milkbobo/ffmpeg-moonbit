// Minimal audio-in-MP4/MOV writer: one audio track with an `alac` sample
// entry (nested 36-byte magic cookie) or an `ima4` Apple IMA4 sample entry,
// sample tables and a single mdat chunk.
//
// Original FFmpeg mp4/mov muxing behavior is LGPL-2.1-or-later; this port
// keeps the same license. Distributed WITHOUT ANY WARRANTY.
/// Copyright (c) 2003 Thomas Raivio
/// Copyright (c) 2004 Gildas Bazin <gbazin at videolan dot org>
/// Copyright (c) 2009 Baptiste Coudurier <baptiste dot coudurier at gmail dot com>

///|
/// Internal builder for a single non-fragmented MP4/MOV document carrying one
/// audio track. `format` is the sample-entry fourcc, `entry_extra` bytes are
/// appended inside the sample entry (for example the ALAC magic cookie), and
/// `brands` lists the `ftyp` compatible brands after `major_brand`.
fn mp4_audio_document(
  label : String,
  format : String,
  entry_extra : Bytes,
  major_brand : String,
  brands : Array[String],
  channels : Int32,
  bits : Int32,
  sample_rate : Int32,
  frame_size : Int32,
  total_samples : Int64,
  frames : Array[Bytes],
  compression_id~ : Int32 = 0,
  quicktime_duration~ : Int32? = None,
) -> Bytes raise {
  guard channels > 0 && sample_rate > 0 && frame_size > 0 else {
    fail("EINVAL: invalid \{label} parameters")
  }
  guard !frames.is_empty() else {
    fail("EINVAL: \{label} stream has no frames")
  }
  guard total_samples > 0L && total_samples <= 0xffffffffL else {
    fail("EINVAL: \{label} duration out of range")
  }
  let total_duration = total_samples.to_int()
  let presentation = match quicktime_duration {
    Some(value) => value
    None => total_duration
  }
  guard presentation > 0 && presentation <= total_duration else {
    fail("EINVAL: \{label} presentation length is out of range")
  }
  let quicktime = quicktime_duration is Some(_)
  let sample_count = frames.length()
  let last_samples = total_samples -
    (sample_count - 1).to_int64() * frame_size.to_int64()
  guard last_samples > 0L && last_samples <= frame_size.to_int64() else {
    fail("EINVAL: \{label} frame count disagrees with duration")
  }
  let last_duration = last_samples.to_int()
  let data : Array[Byte] = []
  for frame in frames {
    data.append(frame.to_array())
  }
  let ftyp_body : Array[Byte] = []
  mp4_tag(ftyp_body, major_brand)
  mp4_u32(ftyp_body, 0x200U)
  for brand in brands {
    mp4_tag(ftyp_body, brand)
  }
  let ftyp = mp4_box("ftyp", ftyp_body)
  let mdat = mp4_box("mdat", data)
  let chunk_offset = ftyp.length() + 8
  let duration = presentation.reinterpret_as_uint()
  let media_duration = total_duration.reinterpret_as_uint()
  let rate = sample_rate.reinterpret_as_uint()

  let mvhd_body : Array[Byte] = []
  mp4_u32(mvhd_body, 0U)
  mp4_u32(mvhd_body, 0U)
  mp4_u32(mvhd_body, rate)
  mp4_u32(mvhd_body, duration)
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
  mp4_u32(tkhd_body, duration)
  for _ in 0..<2 {
    mp4_u32(tkhd_body, 0U)
  }
  mp4_u16(tkhd_body, 0)
  mp4_u16(tkhd_body, 0)
  mp4_u16(tkhd_body, 0x0100)
  mp4_u16(tkhd_body, 0)
  mp4_matrix(tkhd_body)
  mp4_u32(tkhd_body, 0U)
  mp4_u32(tkhd_body, 0U)
  let tkhd = mp4_full_box("tkhd", 0, if quicktime { 7 } else { 3 }, tkhd_body)

  let mdhd_body : Array[Byte] = []
  mp4_u32(mdhd_body, 0U)
  mp4_u32(mdhd_body, 0U)
  mp4_u32(mdhd_body, rate)
  mp4_u32(mdhd_body, media_duration)
  mp4_u16(mdhd_body, 0x55C4)
  mp4_u16(mdhd_body, 0)
  let mdhd = mp4_full_box("mdhd", 0, 0, mdhd_body)

  let hdlr_body : Array[Byte] = []
  if quicktime {
    mp4_tag(hdlr_body, "mhlr")
  } else {
    mp4_u32(hdlr_body, 0U)
  }
  mp4_tag(hdlr_body, "soun")
  for _ in 0..<3 {
    mp4_u32(hdlr_body, 0U)
  }
  if quicktime {
    hdlr_body.push(12) // Pascal string in QuickTime
  }
  mp4_tag(hdlr_body, "SoundHandler")
  if !quicktime {
    hdlr_body.push(b'\x00')
  }
  let hdlr = mp4_full_box("hdlr", 0, 0, hdlr_body)

  let smhd_body : Array[Byte] = []
  mp4_u16(smhd_body, 0)
  mp4_u16(smhd_body, 0)
  let smhd = mp4_full_box("smhd", 0, 0, smhd_body)

  let url_body : Array[Byte] = []
  mp4_u32(url_body, 1U)
  let url = mp4_box("url ", url_body)
  let dref_body : Array[Byte] = []
  mp4_u32(dref_body, 1U)
  dref_body.append(url)
  let dref = mp4_full_box("dref", 0, 0, dref_body)
  let dinf = mp4_box("dinf", dref)

  let entry_body : Array[Byte] = []
  for _ in 0..<6 {
    entry_body.push(b'\x00')
  }
  mp4_u16(entry_body, 1)
  for _ in 0..<2 {
    mp4_u32(entry_body, 0U)
  }
  mp4_u16(entry_body, channels)
  mp4_u16(entry_body, bits)
  mp4_u16(entry_body, compression_id)
  mp4_u16(entry_body, 0)
  mp4_u32(entry_body, rate << 16)
  entry_body.append(entry_extra.to_array())
  let sample_entry = mp4_box(format, entry_body)
  let stsd_body : Array[Byte] = []
  mp4_u32(stsd_body, 1U)
  stsd_body.append(sample_entry)
  let stsd = mp4_full_box("stsd", 0, 0, stsd_body)

  let runs : Array[(Int32, Int32)] = []
  for i in 0..<sample_count {
    let d = if i + 1 == sample_count { last_duration } else { frame_size.to_int() }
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

  let stsc_body : Array[Byte] = []
  mp4_u32(stsc_body, 1U)
  mp4_u32(stsc_body, 1U)
  mp4_u32(stsc_body, sample_count.reinterpret_as_uint())
  mp4_u32(stsc_body, 1U)
  let stsc = mp4_full_box("stsc", 0, 0, stsc_body)

  let stsz_body : Array[Byte] = []
  mp4_u32(stsz_body, 0U)
  mp4_u32(stsz_body, sample_count.reinterpret_as_uint())
  for frame in frames {
    mp4_u32(stsz_body, frame.length().reinterpret_as_uint())
  }
  let stsz = mp4_full_box("stsz", 0, 0, stsz_body)

  let stco_body : Array[Byte] = []
  mp4_u32(stco_body, 1U)
  mp4_u32(stco_body, chunk_offset.reinterpret_as_uint())
  let stco = mp4_full_box("stco", 0, 0, stco_body)

  let stbl = mp4_box("stbl", mp4_cat([stsd, stts, stsc, stsz, stco]))
  let minf = mp4_box("minf", mp4_cat([smhd, dinf, stbl]))
  let mdia = mp4_box("mdia", mp4_cat([mdhd, hdlr, minf]))
  let edts : Array[Byte] = if quicktime && presentation < total_duration {
    mp4_edit_list_at(0, presentation)
  } else {
    []
  }
  let trak = mp4_box("trak", mp4_cat([tkhd, edts, mdia]))
  let moov = mp4_box("moov", mp4_cat([mvhd, trak]))
  Bytes::from_array(mp4_cat([ftyp, mdat, moov]))
}

///|
/// Build one non-fragmented QuickTime MOV document carrying one mono 8 kHz
/// GSM (`agsm`) audio track. `packets` are 33-byte GSM frames (160 samples
/// each); `total_samples` is the coded duration and `valid_samples` the exact
/// PCM presentation length recorded in the edit list when it is shorter.
pub fn mp4_gsm_document(
  packets : Array[Bytes],
  total_samples : Int64,
  valid_samples : Int32,
) -> Bytes raise {
  guard !packets.is_empty() && total_samples > 0L &&
    total_samples <= 0xffffffffL else {
    fail("EINVAL: invalid MOV GSM parameters")
  }
  guard valid_samples > 0 && valid_samples.to_int64() <= total_samples &&
    total_samples - valid_samples.to_int64() < 160L else {
    fail("EINVAL: invalid MOV GSM presentation length")
  }
  for packet in packets {
    guard packet.length() == 33 else {
      fail("EINVAL: invalid MOV GSM frame size")
    }
  }
  let extra : Array[Byte] = []
  mp4_u32(extra, 160U) // samples per packet
  mp4_u32(extra, 33U) // bytes per packet
  mp4_u32(extra, 33U) // bytes per frame
  mp4_u32(extra, 2U) // bytes per decoded sample
  mp4_audio_document(
    "MOV GSM",
    "agsm",
    Bytes::from_array(extra),
    "qt  ",
    ["qt  "],
    1,
    16,
    8000,
    160,
    total_samples,
    packets,
    compression_id=0xfffe,
    quicktime_duration=Some(valid_samples),
  )
}

///|
/// Build one non-fragmented MP4/M4A document carrying one ALAC audio track.
/// `frames` are complete ALAC packets; `total_samples` is the presentation
/// length used for the movie/track duration and final stts sample duration.
pub fn mp4_alac_document(
  cookie : Bytes,
  channels : Int32,
  bits : Int32,
  sample_rate : Int32,
  frame_size : Int32,
  total_samples : Int64,
  frames : Array[Bytes],
) -> Bytes raise {
  guard cookie.length() >= 36 else {
    fail("EINVAL: invalid MP4 ALAC parameters")
  }
  mp4_audio_document(
    "MP4 ALAC",
    "alac",
    cookie,
    "isom",
    ["isom", "iso2", "M4A ", "mp41"],
    channels,
    bits,
    sample_rate,
    frame_size,
    total_samples,
    frames,
  )
}

///|
/// Build one non-fragmented MOV document carrying one Apple IMA4 (`ima4`)
/// audio track. `frames` are 34-bytes-per-channel blocks of 64 samples per
/// channel; `total_samples` is the presentation length used for the duration
/// and final stts sample duration.
pub fn mp4_ima4_document(
  channels : Int32,
  sample_rate : Int32,
  total_samples : Int64,
  frames : Array[Bytes],
) -> Bytes raise {
  guard channels > 0 && channels <= 2 && sample_rate > 0 else {
    fail("EINVAL: invalid MP4 IMA4 parameters")
  }
  let expected = 34 * channels.to_int()
  for frame in frames {
    guard frame.length() == expected else {
      fail("EINVAL: invalid MP4 IMA4 packet size")
    }
  }
  mp4_audio_document(
    "MP4 IMA4",
    "ima4",
    b"",
    "qt  ",
    ["qt  "],
    channels,
    16,
    sample_rate,
    64,
    total_samples,
    frames,
  )
}
///|
/// Build one non-fragmented QuickTime MOV document carrying one PCM audio
/// track: `format` is a PCM sample-entry fourcc (`raw `, `sowt`, `twos`,
/// `in24`, `in32`, `fl32` or `fl64`), `frame_bytes` is the size of one
/// interleaved PCM frame, `total_frames` the number of PCM sample frames and
/// `payload` the raw interleaved samples in the byte order required by
/// `format`. Formats wider than 16 bits use a version-1 sound description with
/// `wave`/`frma`/`enda` and `chan` atoms, matching FFmpeg's MOV layout.
pub fn mp4_pcm_document(
  format : String,
  channels : Int32,
  sample_rate : Int32,
  frame_bytes : Int32,
  total_frames : Int64,
  payload : Bytes,
) -> Bytes raise {
  let version : Int32 = match format {
    "in24" | "in32" | "fl32" | "fl64" => 1
    "raw " | "sowt" | "twos" => 0
    _ => fail("EINVAL: unsupported MP4 PCM sample entry \{format}")
  }
  guard channels == 1 || channels == 2 else {
    fail("EINVAL: MP4 PCM supports mono or stereo")
  }
  guard sample_rate > 0 && frame_bytes > 0 &&
    frame_bytes % channels == 0 else {
    fail("EINVAL: invalid MP4 PCM parameters")
  }
  guard total_frames > 0L && total_frames <= 0x7fffffffL else {
    fail("EINVAL: MP4 PCM duration out of range")
  }
  guard payload.length().to_int64() == total_frames * frame_bytes.to_int64() else {
    fail("EINVAL: MP4 PCM payload size disagrees with duration")
  }
  let sample_count = total_frames.to_int()
  let ftyp_body : Array[Byte] = []
  mp4_tag(ftyp_body, "qt  ")
  mp4_u32(ftyp_body, 0x200U)
  mp4_tag(ftyp_body, "qt  ")
  let ftyp = mp4_box("ftyp", ftyp_body)
  let mdat = mp4_box("mdat", payload.to_array())
  let chunk_offset = ftyp.length() + 8
  let duration = sample_count.reinterpret_as_uint()
  let rate = sample_rate.reinterpret_as_uint()

  let mvhd_body : Array[Byte] = []
  mp4_u32(mvhd_body, 0U)
  mp4_u32(mvhd_body, 0U)
  mp4_u32(mvhd_body, rate)
  mp4_u32(mvhd_body, duration)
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
  mp4_u32(tkhd_body, duration)
  for _ in 0..<2 {
    mp4_u32(tkhd_body, 0U)
  }
  mp4_u16(tkhd_body, 0)
  mp4_u16(tkhd_body, 0)
  mp4_u16(tkhd_body, 0x0100)
  mp4_u16(tkhd_body, 0)
  mp4_matrix(tkhd_body)
  mp4_u32(tkhd_body, 0U)
  mp4_u32(tkhd_body, 0U)
  let tkhd = mp4_full_box("tkhd", 0, 3, tkhd_body)

  let mdhd_body : Array[Byte] = []
  mp4_u32(mdhd_body, 0U)
  mp4_u32(mdhd_body, 0U)
  mp4_u32(mdhd_body, rate)
  mp4_u32(mdhd_body, duration)
  mp4_u16(mdhd_body, 0x55C4)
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
  mp4_u32(url_body, 1U)
  let url = mp4_box("url ", url_body)
  let dref_body : Array[Byte] = []
  mp4_u32(dref_body, 1U)
  dref_body.append(url)
  let dref = mp4_full_box("dref", 0, 0, dref_body)
  let dinf = mp4_box("dinf", dref)

  let entry_body : Array[Byte] = []
  for _ in 0..<6 {
    entry_body.push(b'\x00')
  }
  mp4_u16(entry_body, 1)
  mp4_u16(entry_body, version)
  mp4_u16(entry_body, 0)
  mp4_u32(entry_body, 0U)
  mp4_u16(entry_body, channels)
  mp4_u16(entry_body, if format == "raw " { 8 } else { 16 })
  mp4_u16(entry_body, 0)
  mp4_u16(entry_body, 0)
  mp4_u32(entry_body, rate << 16)
  if version == 1 {
    mp4_u32(entry_body, 1U)
    mp4_u32(entry_body, (frame_bytes / channels).reinterpret_as_uint())
    mp4_u32(entry_body, frame_bytes.reinterpret_as_uint())
    mp4_u32(entry_body, 2U)
    let wave_body : Array[Byte] = []
    let frma_body : Array[Byte] = []
    mp4_tag(frma_body, format)
    wave_body.append(mp4_box("frma", frma_body))
    let enda_body : Array[Byte] = [b'\x00', b'\x00']
    wave_body.append(mp4_box("enda", enda_body))
    for _ in 0..<8 {
      wave_body.push(b'\x00')
    }
    entry_body.append(mp4_box("wave", wave_body))
  }
  let chan_body : Array[Byte] = []
  mp4_u32(chan_body, 0U)
  mp4_u32(chan_body, if channels == 1 { 0x00640001U } else { 0x00650002U })
  mp4_u32(chan_body, 0U)
  mp4_u32(chan_body, 0U)
  entry_body.append(mp4_box("chan", chan_body))
  let sample_entry = mp4_box(format, entry_body)
  let stsd_body : Array[Byte] = []
  mp4_u32(stsd_body, 1U)
  stsd_body.append(sample_entry)
  let stsd = mp4_full_box("stsd", 0, 0, stsd_body)

  let stts_body : Array[Byte] = []
  mp4_u32(stts_body, 1U)
  mp4_u32(stts_body, sample_count.reinterpret_as_uint())
  mp4_u32(stts_body, 1U)
  let stts = mp4_full_box("stts", 0, 0, stts_body)

  let stsc_body : Array[Byte] = []
  mp4_u32(stsc_body, 1U)
  mp4_u32(stsc_body, 1U)
  mp4_u32(stsc_body, sample_count.reinterpret_as_uint())
  mp4_u32(stsc_body, 1U)
  let stsc = mp4_full_box("stsc", 0, 0, stsc_body)

  let stsz_body : Array[Byte] = []
  mp4_u32(stsz_body, frame_bytes.reinterpret_as_uint())
  mp4_u32(stsz_body, sample_count.reinterpret_as_uint())
  let stsz = mp4_full_box("stsz", 0, 0, stsz_body)

  let stco_body : Array[Byte] = []
  mp4_u32(stco_body, 1U)
  mp4_u32(stco_body, chunk_offset.reinterpret_as_uint())
  let stco = mp4_full_box("stco", 0, 0, stco_body)

  let stbl = mp4_box("stbl", mp4_cat([stsd, stts, stsc, stsz, stco]))
  let minf = mp4_box("minf", mp4_cat([smhd, dinf, stbl]))
  let mdia = mp4_box("mdia", mp4_cat([mdhd, hdlr, minf]))
  let trak = mp4_box("trak", mp4_cat([tkhd, mdia]))
  let moov = mp4_box("moov", mp4_cat([mvhd, trak]))
  Bytes::from_array(mp4_cat([ftyp, mdat, moov]))
}
///|
/// Build one non-fragmented QuickTime MOV document carrying one FLAC audio
/// track using FFmpeg's MOV layout: an `ms` sound sample entry tagged with
/// WAV format tag 0xF1AC and a `glbl` child box holding the 34-byte
/// STREAMINFO payload. `frames` are complete FLAC frames and `frame_size` is
/// the nominal samples per frame (the last frame may be shorter).
pub fn mp4_flac_document(
  streaminfo : Bytes,
  channels : Int32,
  bits : Int32,
  sample_rate : Int32,
  frame_size : Int32,
  total_samples : Int64,
  frames : Array[Bytes],
) -> Bytes raise {
  guard streaminfo.length() >= 34 && channels > 0 && channels <= 8 &&
    bits > 0 && sample_rate > 0 && frame_size > 0 else {
    fail("EINVAL: invalid MP4 FLAC parameters")
  }
  let glbl : Array[Byte] = []
  for i in 0..<34 {
    glbl.push(streaminfo[i])
  }
  let entry_extra = Bytes::from_array(mp4_box("glbl", glbl))
  let format = StringBuilder()
  format.write_char('m')
  format.write_char('s')
  format.write_char((0xF1).unsafe_to_char())
  format.write_char((0xAC).unsafe_to_char())
  mp4_audio_document(
    "MP4 FLAC",
    format.to_string(),
    entry_extra,
    "qt  ",
    ["qt  "],
    channels,
    bits,
    sample_rate,
    frame_size,
    total_samples,
    frames,
  )
}
///|
/// Build one non-fragmented QuickTime MOV document carrying one ALAC audio
/// track (`qt  ` ftyp and an `alac` sample entry with the 36-byte magic
/// cookie). `frames` are complete ALAC packets.
pub fn mp4_mov_alac_document(
  cookie : Bytes,
  channels : Int32,
  bits : Int32,
  sample_rate : Int32,
  frame_size : Int32,
  total_samples : Int64,
  frames : Array[Bytes],
) -> Bytes raise {
  guard cookie.length() >= 36 else {
    fail("EINVAL: invalid MP4 ALAC parameters")
  }
  mp4_audio_document(
    "MOV ALAC",
    "alac",
    cookie,
    "qt  ",
    ["qt  "],
    channels,
    bits,
    sample_rate,
    frame_size,
    total_samples,
    frames,
  )
}
