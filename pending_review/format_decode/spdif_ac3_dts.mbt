// (E-)AC-3 elementary stream opening lives in `pending_review/ac3_shared`
// (ac3_stream.mbt, moved on 2026-12-09 so the pending-review container
// writers can reuse it). This file keeps the IEC 61937 burst payload
// validation for AC-3/E-AC-3/DTS-core, moved from libavformat (rawaudio.mbt
// and spdif_demux.mbt) on 2026-12-09.
//
// The burst checks follow `libavformat/spdifdec.c` (LGPL-2.1-or-later,
// copyright 2010 Anssi Hannula). Original FFmpeg code is LGPL-2.1-or-later;
// this port keeps the same license. Distributed WITHOUT ANY WARRANTY.

///|
/// AC-3 / E-AC-3 burst payload check (`spdifdec.c`): the whole burst must
/// decode as a fixed-format stream matching the declared sample count; AC-3
/// bursts carry exactly one frame.
pub fn spdif_ac3_burst_frames(
  codec : String,
  coded : Bytes,
  burst_samples : Int32,
) -> (Int32, Int32, Array[RawAudioFrame])? {
  guard @ac3_shared.av_ac3_open_fixed(coded) is Ok(track) &&
    track.codec == codec &&
    track.total_samples == burst_samples.to_int64() &&
    (codec != "ac3" || track.frames.length() == 1) else {
    return None
  }
  let mut end = 0L
  for frame in track.frames {
    guard frame.pos == end else { return None }
    end += frame.size.to_int64()
  }
  guard end == coded.length().to_int64() else { return None }
  Some((track.sample_rate, track.channels, track.frames))
}

///|
/// DTS core burst payload check (`spdifdec.c`): the header's frame size must
/// cover the payload exactly and the declared burst sample count must match.
pub fn spdif_dts_burst_frames(
  coded : Bytes,
  burst_samples : Int32,
) -> (Int32, Int32, Array[RawAudioFrame])? {
  guard @pending_audio_decode.parse_dca_core_header(coded[:]) is Ok(header) &&
    ((header.frame_size + 1) & -2) == coded.length() &&
    header.samples == burst_samples else {
    return None
  }
  Some(
    (
      header.sample_rate,
      header.channels,
      [
        {
          pos: 0L,
          size: header.frame_size,
          pts: 0L,
          duration: header.samples,
          is_keyframe: true,
        },
      ],
    ),
  )
}
