///|
/// `amr_probe`: `#!AMR` (covers AMR-NB, AMR-WB and the multichannel headers). */
pub fn probe_amr(pd : @format_shared.ProbeData) -> Int32 {
  if pd.buf.length() >= 5 && pd.buf[:5] == b"#!AMR" {
    @format_shared.probe_score_max
  } else {
    0
  }
}
