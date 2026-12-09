// Based on FFmpeg libavformat/ivfenc.c (LGPL-2.1-or-later).
// Copyright (c) 2010 Reimar Döffinger. Distributed WITHOUT ANY WARRANTY.

///|
/// Supply the AV1 temporal delimiter expected by the IVF writer.
pub fn ivf_av1_prepare_packet(packet : Bytes) -> Bytes {
  if packet.is_empty() || ((packet[0].to_int() >> 3) & 0x0F) == 2 {
    packet
  } else {
    Bytes::from_array([0x12, 0x00, ..packet.to_array()])
  }
}
