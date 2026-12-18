// Psion 3 WVE container reader.
// Based on FFmpeg n9.0.3 libavformat/wvedec.c.
// Copyright (c) 2015 Paul B Mahol.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
using @format_shared {wve_magic, wve_header_suffix}

///|
pub fn probe_wve(pd : ProbeData) -> Int32 {
  let data = pd.buf
  if data.length() >= 32 &&
    data[:18] == wve_magic &&
    data[22:32] == wve_header_suffix {
    probe_score_max
  } else {
    0
  }
}

///|
pub fn wve_open(data : Bytes) -> Result[RawAudioTrack, String] {
  guard probe_wve(ProbeData::new(data)) > 0 else {
    return Err("wve: invalid header")
  }
  let size = pb_be32(data, 18).to_int64()
  guard data.length() > 32 && size <= (data.length() - 32).to_int64() else {
    return Err("wve: missing or truncated A-law payload")
  }
  Ok(raw_pcm_track(data.length(), 32, "pcm_alaw", 8000, 1, 1))
}
