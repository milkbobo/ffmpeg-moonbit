// DTS Type IV burst parsing moved from libavformat on 2026-12-09.
// Based on FFmpeg n9.0.3 libavformat/spdifdec.c, copyright (c) 2010 Anssi Hannula.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
pub fn spdif_dtshd_frame(
  coded : BytesView,
  parse_core : (BytesView) -> @patented_format_shared.SpdifDtsCore?,
) -> (Int32, Int32, RawAudioFrame)? {
  // Pd can cover up to 15 padding bytes beyond the embedded packet.
  guard coded.length() >= 12 &&
    coded[:10] == @patented_format_shared.spdif_dtshd_start_code[:] else {
    return None
  }
  let packet_end = 12 + ((coded[10].to_int() << 8) | coded[11].to_int())
  guard packet_end <= coded.length() &&
    coded.length() - packet_end <= 15 &&
    coded[packet_end:].iter().all(byte => byte == 0) else {
    return None
  }
  let packet = coded[12:packet_end]
  guard parse_core(packet) is Some(core) && core.frame_size <= packet.length() else {
    return None
  }
  let next = @pending_shared.dts_next_boundary(packet, core.frame_size)
  guard next == packet.length() || @pending_shared.dts_has_extension(packet[next:]) else {
    return None
  }
  Some(
    (
      core.sample_rate,
      core.channels,
      {
        pos: 12L,
        size: core.frame_size,
        pts: 0L,
        duration: core.samples,
        is_keyframe: true,
      },
    ),
  )
}
