// AAC IEC 61937 packet selection moved from libavformat on 2026-12-09.
// Based on FFmpeg n9.0.3 libavformat/spdifenc.c.
// Copyright (c) 2009 Bartlomiej Wolowiec, (c) 2010 and 2020 Anssi Hannula,
// and (c) 2010 Carl Eugen Hoyos.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
pub fn spdif_mux_aac_frames(
  data : Bytes,
  frames : ArrayView[@format_shared.RawAudioFrame],
  emit : (BytesView, Int32) -> Result[Unit, String],
) -> Result[Unit, String] {
  let mut end = 0
  let mut config = None
  let header_size = @patented_shared.av_aac_adts_header_size
  for frame in frames {
    let start = end
    guard frame.pos == start.to_int64() else {
      return Err("spdif: expected contiguous frames")
    }
    guard frame.size >= header_size && frame.size <= data.length() - start else {
      return Err("spdif: unsupported ADTS header")
    }
    end += frame.size
    let prefix = data[start:start + header_size].to_owned()
    guard @patented_format_shared.spdif_adts_header(prefix) is Some(header) &&
      @patented_format_shared.spdif_aac_kind(header.num_aac_frames)
      is Some(kind) else {
      return Err("spdif: unsupported ADTS header")
    }
    let key = (header.sample_rate, header.chan_config)
    if config is Some(first) && key != first {
      return Err("spdif: changing ADTS stream format")
    }
    config = Some(key)
    if emit(data[start:end], kind) is Err(error) {
      return Err(error)
    }
  }
  guard end == data.length() else { return Err("spdif: trailing coded data") }
  Ok(())
}
