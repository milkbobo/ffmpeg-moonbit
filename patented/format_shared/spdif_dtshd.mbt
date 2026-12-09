// DTS Type IV framing moved from libavformat on 2026-12-09.
// Based on FFmpeg n9.0.3 libavformat/spdifenc.c.
// Copyright (c) 2009 Bartlomiej Wolowiec, (c) 2010 and 2020 Anssi Hannula,
// and (c) 2010 Carl Eugen Hoyos.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
pub let spdif_dtshd_start_code : Bytes = b"\x01\x00\x00\x00\x00\x00\x00\x00\xfe\xfe"

///|
pub(all) struct SpdifDtsCore {
  frame_size : Int32
  samples : Int32
  sample_rate : Int32
  channels : Int32
}

///|
pub fn spdif_dtshd_period(kind : Int32) -> Int32? {
  let subtype = (kind >> 8) & 0x1f
  if subtype <= 5 {
    Some(2048 << subtype)
  } else {
    None
  }
}
