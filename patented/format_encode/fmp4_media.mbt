// fMP4 media segment writing moved from libavformat on 2026-12-09.
// Based on FFmpeg n9.0.3 libavformat/movenc.c.
// Copyright (c) 2003 Thomas Raivio, (c) 2004 Gildas Bazin,
// and (c) 2009 Baptiste Coudurier.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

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
pub fn fmp4_media_segment_signed(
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
