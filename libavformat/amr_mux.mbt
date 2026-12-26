///|
/// Re-mux a raw `.amr` or `.awb` file into a 3GPP `.3gp` container.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn av_3gp_mux_amr_file(amr_data : Bytes) -> Result[Bytes, String] {
  let track = match av_amr_open(amr_data) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  let wideband = track.codec == "amrwb" || track.codec == "amr_wb"
  let frames : Array[Bytes] = []
  for f in track.frames {
    let s = f.pos.to_int()
    frames.push(amr_data[s:s + f.size].to_owned())
  }
  av_3gp_mux_amr(frames, wideband~)
}
