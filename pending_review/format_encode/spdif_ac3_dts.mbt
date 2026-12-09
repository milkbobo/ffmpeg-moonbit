// IEC 61937 burst framing for AC-3/E-AC-3/DTS-core payloads, moved from
// libavformat (spdif_mux.mbt) on 2026-12-09. Adapted from FFmpeg 9.0.3
// `libavformat/spdifenc.c` (LGPL-2.1-or-later, copyright Bartlomiej Wolowiec,
// Anssi Hannula, and Carl Eugen Hoyos). The burst preamble/carrier writer
// stays in the facade; this module consumes indexed frames, selects per-frame burst
// types and combines E-AC-3 frames into 1536-sample bursts.
// Distributed WITHOUT ANY WARRANTY.

///|
/// Wrap a contiguous (E-)AC-3 stream as IEC 61937. Plain AC-3 frames each
/// carry burst type 0x01 with the per-frame bitstream mode; E-AC-3 frames
/// accumulate into full 1536-sample bursts of type 0x15.
pub fn spdif_mux_ac3_frames(
  data : Bytes,
  frames : ArrayView[@format_shared.RawAudioFrame],
  codec~ : String,
  write_burst~ : (BytesView, Int32, Bool) -> Result[Unit, String],
) -> Result[Unit, String] {
  let mut end = 0
  let mut burst_start = 0
  let mut burst_samples = 0
  for frame in frames {
    let start = end
    guard frame.pos == start.to_int64() else {
      return Err("spdif: expected contiguous frames")
    }
    guard frame.size >= 6 && frame.size <= data.length() - end else {
      return Err("spdif: invalid AC-3 frame size")
    }
    end += frame.size
    if codec == "ac3" {
      let payload = data[start:end]
      let bitstream_mode = payload[5].to_int() & 7
      if write_burst(payload, 0x01 | (bitstream_mode << 8), false) is Err(e) {
        return Err(e)
      }
    } else {
      burst_samples += frame.duration
      guard burst_samples <= 1536 else {
        return Err("spdif: E-AC-3 frames exceed burst duration")
      }
      if burst_samples < 1536 {
        continue
      }
      if write_burst(data[burst_start:end], 0x15, false) is Err(e) {
        return Err(e)
      }
      burst_samples = 0
      burst_start = end
    }
  }
  guard end == data.length() else { return Err("spdif: trailing coded data") }
  guard burst_samples == 0 else { return Err("spdif: incomplete E-AC-3 burst") }
  Ok(())
}

///|
/// Wrap a contiguous DTS core stream as IEC 61937, choosing the burst type
/// from the frame duration and switching the payload byte order per frame.
pub fn spdif_mux_dts_core_frames(
  data : Bytes,
  frames : ArrayView[@format_shared.RawAudioFrame],
  write_burst~ : (BytesView, Int32, Bool) -> Result[Unit, String],
) -> Result[Unit, String] {
  let mut end = 0
  for frame in frames {
    let start = end
    guard frame.pos == start.to_int64() else {
      return Err("spdif: expected contiguous frames")
    }
    guard frame.size >= 4 && frame.size <= data.length() - end else {
      return Err("spdif: invalid DTS core frame size")
    }
    end += frame.size
    let payload = data[start:end]
    let kind = match frame.duration {
      512 => 0x0b
      1024 => 0x0c
      2048 => 0x0d
      _ => return Err("spdif: unsupported DTS frame duration")
    }
    let payload_little_endian = match payload {
      [0xfe, 0x7f, 0x01, 0x80, ..] | [0xff, 0x1f, 0x00, 0xe8, ..] => true
      _ => false
    }
    if write_burst(payload, kind, payload_little_endian) is Err(e) {
      return Err(e)
    }
  }
  guard end == data.length() else { return Err("spdif: trailing coded data") }
  Ok(())
}
