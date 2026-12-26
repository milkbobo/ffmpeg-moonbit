///|
/// Reverse 16-bit word byte order at the RealMedia dnet boundary.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn realmedia_dnet_packet(payload : Bytes) -> Bytes {
  Bytes::makei(payload.length(), i => {
    let other = i ^ 1
    payload[if other < payload.length() { other } else { i }]
  })
}
