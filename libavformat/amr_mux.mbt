///|
/// Re-mux a raw `.amr` or `.awb` file into a 3GPP `.3gp` container.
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
