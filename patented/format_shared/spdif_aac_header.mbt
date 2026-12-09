// Shared AAC IEC 61937 burst header rules moved from libavformat on 2026-12-09.
// Based on FFmpeg n9.0.3 libavformat/spdif.h, spdifdec.c and spdifenc.c.
// Copyright (c) 2009 Bartlomiej Wolowiec, (c) 2010 and 2020 Anssi Hannula,
// and (c) 2010 Carl Eugen Hoyos.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
pub fn spdif_aac_kind(blocks : Int32) -> Int32? {
  match blocks {
    1 => Some(0x07)
    2 => Some(0x13)
    4 => Some(0x33)
    _ => None
  }
}

///|
pub fn spdif_adts_header(coded : Bytes) -> @patented_shared.AacAdtsHeaderInfo? {
  guard @patented_shared.ff_adts_header_parse_buf(coded) is Ok(header) &&
    (coded[1].to_int() & 6) == 0 &&
    header.object_type == 2 &&
    header.chan_config != 0 else {
    return None
  }
  let crc_bytes = if header.crc_absent == 0 {
    2 * header.num_aac_frames
  } else {
    0
  }
  guard header.frame_length >
    @patented_shared.av_aac_adts_header_size + crc_bytes else {
    return None
  }
  Some(header)
}
