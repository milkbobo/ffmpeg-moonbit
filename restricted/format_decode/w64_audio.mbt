// Wave64 audio chunk parsing adapted from FFmpeg n9.0.3 libavformat/wavdec.c.
// Copyright (c) 2001, 2002 Fabrice Bellard and (c) 2009 Daniel Verkamp.
// LGPL-2.1-or-later. Modified for MoonBit on 2026-12-10.
// Distributed WITHOUT ANY WARRANTY.

///|
using @format_shared {w64_guid_data, w64_guid_fact, w64_guid_fmt, w64_guid_wave}

///|
/// Find the audio payload and fact count while the caller interprets fmt.
pub fn w64_read_audio_chunks(
  file : Bytes,
  read_format : (Int32, Int32) -> Result[Unit, String],
) -> Result[(Int32, Int32, Int64), String] {
  guard file.length() >= 40 else { return Err("EINVAL: file too short") }
  guard file[:16] == w64_guid_riff else {
    return Err("EINVAL: missing Wave64 riff GUID")
  }
  // FFmpeg requires room for the RIFF, WAVE and format GUID and size.
  guard wav_u64(file, 16) >= 72L else {
    return Err("EINVAL: invalid Wave64 size")
  }
  guard file[24:40] == w64_guid_wave else {
    return Err("EINVAL: missing Wave64 wave GUID")
  }
  let mut has_format = false
  let mut data_offset = -1
  let mut data_size = 0
  let mut sample_count = 0L
  if w64_visit_chunks(file, (guid, body, size) => {
      if guid == w64_guid_fmt {
        has_format = true
        return read_format(body, size)
      }
      if guid == w64_guid_fact && size >= 8 {
        sample_count = wav_u64(file, body)
      } else if guid == w64_guid_data {
        data_offset = body
        data_size = size
      }
      Ok(())
    })
    is Err(error) {
    return Err(error)
  }
  guard has_format else { return Err("EINVAL: no Wave64 fmt chunk") }
  guard data_offset >= 0 else { return Err("EINVAL: no Wave64 data chunk") }
  Ok((data_offset, data_size, sample_count))
}

///|
/// Trim Wave64 alignment bytes when the fact count and zero padding agree.
pub fn w64_pcm_data_size(
  file : Bytes,
  offset : Int32,
  size : Int32,
  align : Int32,
  sample_count : Int64,
) -> Int32 {
  guard offset >= 0 && size >= 0 && offset <= file.length() - size else {
    return size
  }
  if sample_count > 0L && align > 0 && sample_count <= (size / align).to_int64() {
    let used = sample_count.to_int() * align
    if size - used < 8 &&
      file[offset + used:offset + size].iter().all(b => b == 0) {
      return used
    }
  }
  size
}

///|
/// Open Wave64 containing integer PCM, IEEE float or G.711.
/// Packet positions index the original file and use PCM sample timestamps.
pub fn w64_pcm_open(file : Bytes) -> Result[RawAudioTrack, String] {
  let mut format = None
  let chunks = w64_read_audio_chunks(file, (off, size) => {
    guard size >= 16 else { return Err("EINVAL: truncated Wave64 fmt chunk") }
    let base_tag = wav_u16(file, off, false)
    let tag = if base_tag == 0xFFFE {
      guard size >= 40 &&
        wav_u16(file, off + 16, false) >= 22 &&
        file[off + 26:off + 40] ==
        b"\x00\x00\x00\x00\x10\x00\x80\x00\x00\xaa\x00\x38\x9b\x71"[:] else {
        return Err("Wave64: unsupported extensible PCM format")
      }
      wav_u16(file, off + 24, false)
    } else {
      base_tag
    }
    let channels = wav_u16(file, off + 2, false)
    let rate = wav_u32(file, off + 4, false)
    let align = wav_u16(file, off + 12, false)
    let bits = wav_u16(file, off + 14, false)
    let codec = match (tag, bits) {
      (1, 8) => "pcm_u8"
      (1, 16) => "pcm_s16le"
      (1, 24) => "pcm_s24le"
      (1, 32) => "pcm_s32le"
      (1, 64) => "pcm_s64le"
      (3, 32) => "pcm_f32le"
      (3, 64) => "pcm_f64le"
      (6, 8) => "pcm_alaw"
      (7, 8) => "pcm_mulaw"
      _ => return Err("Wave64: unsupported PCM format")
    }
    guard channels > 0 &&
      rate > 0L &&
      rate <= 0x7fffffffL &&
      align == channels * (bits / 8) else {
      return Err("Wave64: invalid PCM stream parameters")
    }
    format = Some((codec, rate.to_int(), channels, bits / 8, tag))
    Ok(())
  })
  let (offset, size, fact) = match chunks {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  guard format is Some((codec, rate, channels, width, tag)) else {
    return Err("EINVAL: no Wave64 fmt chunk")
  }
  let align = channels * width
  let usable = if tag != 1 || fact > 0L {
    w64_pcm_data_size(file, offset, size, align, fact)
  } else {
    size
  }
  // Without a fact count, whole zero samples are indistinguishable from
  // alignment. Keep complete frames and discard only an incomplete tail.
  Ok(
    raw_pcm_track(
      offset + usable - usable % align,
      offset,
      codec,
      rate,
      channels,
      width,
    ),
  )
}
