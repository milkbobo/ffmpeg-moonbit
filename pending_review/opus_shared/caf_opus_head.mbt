// Shared CAF OpusHead synthesis, moved on 2026-12-09.
// Based on FFmpeg n9.0.3 libavformat/cafdec.c.
// Copyright (c) 2007 Justin Ruggles and (c) 2009 Peter Ross.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
/// FFmpeg synthesizes a family-0 OpusHead from CAF stream parameters; the
/// CAF reader uses the same cookie when presenting the track to the decoder.
pub fn caf_opus_head(channels : Int32, rate : Int32, priming : Int32) -> Bytes {
  let head = b"OpusHead\x01".to_array()
  head.push(channels.to_byte())
  head.push(priming.to_byte())
  head.push((priming >> 8).to_byte())
  for byte in 0..<4 {
    head.push((rate >> (8 * byte)).to_byte())
  }
  head.append([0, 0, 0]) // output gain and channel mapping family
  Bytes::from_array(head)
}
