///|
/// Convert the payload following the version field of an OpusSpecificBox.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn mov_opus_head(payload : Bytes) -> Bytes? {
  guard payload.length() >= 10 else { return None }
  let out = b"OpusHead\x01".to_array()
  out.append(payload.to_array())
  out.swap(10, 11)
  out.swap(12, 15)
  out.swap(13, 14)
  out.swap(16, 17)
  Some(Bytes::from_array(out))
}

///|
pub fn flv_opus_sequence(data : Bytes) -> Result[(Int32, Int32, Bool), String] {
  @opus_shared.opus_parse_head(data).map(head => {
    (head.channels, head.pre_skip, head.stream_count > 1)
  })
}

///|
pub fn flv_opus_samples(
  data : BytesView,
  self_delimiting : Bool,
) -> Result[Int32, String] {
  @opus_shared.opus_parse_packet_with(data.to_owned(), self_delimiting).map(packet => {
    packet.total_samples()
  })
}
