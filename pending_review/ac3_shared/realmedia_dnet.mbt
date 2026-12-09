///|
/// Reverse 16-bit word byte order at the RealMedia dnet boundary.
pub fn realmedia_dnet_packet(payload : Bytes) -> Bytes {
  Bytes::makei(payload.length(), i => {
    let other = i ^ 1
    payload[if other < payload.length() { other } else { i }]
  })
}
