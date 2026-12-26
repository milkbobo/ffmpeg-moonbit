///|
/// `amr_probe`: `#!AMR` (covers AMR-NB, AMR-WB and the multichannel headers). */
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn probe_amr(pd : @format_shared.ProbeData) -> Int32 {
  if pd.buf.length() >= 5 && pd.buf[:5] == b"#!AMR" {
    @format_shared.probe_score_max
  } else {
    0
  }
}
