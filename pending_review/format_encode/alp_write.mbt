// ALP container writer.
// Based on FFmpeg n9.0.3 libavformat/alp.c.
// Copyright (c) 2020 Zane van Iperen.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
/// Wrap a validated mono or stereo IMA ALP payload.
pub fn alp_wrap_adpcm(
  payload : Bytes,
  channels : Int32,
  rate : Int32,
  pcm : Bool,
) -> Bytes {
  let header : Array[Byte] = [
    b'A',
    b'L',
    b'P',
    b' ',
    if pcm {
      12
    } else {
      8
    },
    0,
    0,
    0,
    b'A',
    b'D',
    b'P',
    b'C',
    b'M',
    0,
    0,
    channels.to_byte(),
  ]
  if pcm {
    for i in 0..<4 {
      header.push((rate >> (8 * i)).to_byte())
    }
  }
  Bytes::makei(header.length() + payload.length(), i => {
    if i < header.length() {
      header[i]
    } else {
      payload[i - header.length()]
    }
  })
}
