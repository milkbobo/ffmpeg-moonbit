// Opus DVB extension descriptor for MPEG-TS PMT entries (extension
// descriptor tag 0x7F, ext tag 0x80 carrying the channel configuration
// byte), following FFmpeg 9.0.3 `libavformat/mpegts.c` and `mpegtsenc.c`.
// Copyright (c) 2002-2003 Fabrice Bellard
// Copyright (c) 2003 Fabrice Bellard
// Both TS container packages call into here so the read and write
// directions share one descriptor layout; the PMT loop itself and the DVB
// Opus access-unit payload stay in their respective direction packages.
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY.

///|
/// Serialize the four-byte DVB Opus descriptor for a PMT ES loop.
pub fn ts_opus_pmt_descriptor(config : Int32) -> Array[Byte] {
  [b'\x7f', 2, b'\x80', config.to_byte()]
}

///|
/// Parse the body of a PMT extension descriptor (`body`..`body+len` of
/// `data`, after the tag/length pair) and return the Opus channel
/// configuration when the extension tag is 0x80 with one config byte.
/// This is the read counterpart of `ts_opus_pmt_descriptor`.
pub fn ts_opus_descriptor_config(
  data : BytesView,
  body : Int32,
  len : Int32,
) -> Int32? {
  if len >= 2 && data[body] == b'\x80' {
    Some(data[body + 1].to_int())
  } else {
    None
  }
}
