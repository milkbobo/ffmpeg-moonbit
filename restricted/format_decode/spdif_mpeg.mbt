// Ported from FFmpeg libavformat/spdifdec.c:
// Copyright (c) 2010 Anssi Hannula
// IEC 61937 MPEG-audio burst check, moved from libavformat on 2026-12-09.
// Based on FFmpeg libavformat/spdifdec.c, copyright (c) 2010 Anssi Hannula.
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY.

///|
using @shared {
  avpriv_mpegaudio_decode_header,
  ff_mpa_decode_header,
}

///|
using @format_shared {
  rb32,
  type SpdifBurst,
}

///|
/// Validate one MPEG audio frame as an IEC 61937 burst payload of the given
/// burst kind (`spdifdec.c`).
pub fn spdif_mpeg_burst(
  coded : Bytes,
  kind : Int32,
  period : Int32,
  big_endian : Bool,
) -> SpdifBurst? {
  let word = rb32(coded, 0)
  guard avpriv_mpegaudio_decode_header(word) is Ok(header) &&
    !header.free_format &&
    ((header.frame_size + 1) & -2) == coded.length() else {
    return None
  }
  let version = ((word >> 19) & 3U).reinterpret_as_int()
  let matches = match kind {
    0x04 => version == 3 && header.layer == 1
    0x05 => version >= 2 && header.layer >= 2
    0x06 => version == 2
    _ => header.lsf != 0 && header.layer == kind - 7
  }
  guard matches && ff_mpa_decode_header(word) is Ok(info) else {
    return None
  }
  let samples = info.samples_per_frame
  Some({
    codec: info.codec,
    sample_rate: info.sample_rate,
    channels: info.channels,
    period,
    big_endian,
    samples,
    frames: [
      {
        pos: 0L,
        size: header.frame_size,
        pts: 0L,
        duration: samples,
        is_keyframe: true,
      },
    ],
  })
}

///|
pub using @format_shared { spdif_mpeg_kind }
