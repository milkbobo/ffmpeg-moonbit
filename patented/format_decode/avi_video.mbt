// AVI H.264 seed detection, moved from libavformat on 2026-12-09.
// Copyright (c) 2001 Fabrice Bellard
// FFmpeg n9.0.3 libavformat/avidec.c. LGPL-2.1-or-later.
// Distributed WITHOUT ANY WARRANTY.

///|
/// H.264 in AVI is Annex B without a `strd` record, like a raw stream: the
/// first access unit carries SPS/PPS and seeds the decoder. True when the
/// payload starts with a 3- or 4-byte start code.
pub fn avi_h264_annexb_payload(payload : Bytes) -> Bool {
  payload.length() > 4 &&
  payload[0] == 0 &&
  payload[1] == 0 &&
  (payload[2] == 1 || (payload[2] == 0 && payload[3] == 1))
}
