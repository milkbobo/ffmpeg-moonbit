// maud_audio demuxer, moved from libavformat on 2026-12-09. The export entry
// (DecodedAudio facade API) stays in the facade.
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY.

///|
/// Amiga MAUD layout from FFmpeg 9.0.3 iff.c and the SoX MAUD handler.
/// Copyright (c) 2008 Jaikrishnan Menon <realityman@gmx.net>
/// Copyright (c) 2010 Peter Ross <pross@xvid.org>
/// Copyright (c) 2010 Sebastian Vater <cdgs.basty@googlemail.com>
pub fn probe_maud(pd : ProbeData) -> Int32 {
  let data = pd.buf
  if data.length() >= 12 && data[:4] == b"FORM" && data[8:12] == b"MAUD" {
    probe_score_max
  } else {
    0
  }
}

///|
pub fn maud_open(data : Bytes) -> Result[RawAudioTrack, String] {
  guard probe_maud(ProbeData::new(data)) > 0 else {
    return Err("maud: invalid FORM")
  }
  let size = pb_be32(data, 4).to_int64()
  guard size >= 4L && size <= (data.length() - 8).to_int64() else {
    return Err("maud: invalid FORM size")
  }
  let end = 8 + size.to_int()
  let mut header = -1
  let mut body = -1
  let mut body_size = 0
  for pos = 12; pos < end; {
    guard pos <= end - 8 else { return Err("maud: truncated chunk header") }
    let start = pos + 8
    let length = pb_be32(data, pos + 4).to_int64()
    let padded = length + (length & 1L)
    guard padded <= (end - start).to_int64() else {
      return Err("maud: truncated chunk")
    }
    match wav_fourcc(data[:], pos) {
      "MHDR" => {
        guard header < 0 && length >= 32L else {
          return Err("maud: invalid MHDR chunk")
        }
        header = start
      }
      "MDAT" => {
        guard body < 0 else { return Err("maud: duplicate MDAT chunk") }
        body = start
        body_size = length.to_int()
      }
      _ => ()
    }
    continue start + padded.to_int()
  }
  guard header >= 0 && body >= 0 && body_size > 0 else {
    return Err("maud: missing MHDR or audio payload")
  }
  let divisor = pb_be16(data, header + 12).to_int64()
  guard divisor != 0L else { return Err("maud: zero clock divisor") }
  let rate = pb_be32(data, header + 8).to_int64() / divisor
  let channels = pb_be16(data, header + 16).reinterpret_as_int()
  guard rate >= 1L && rate <= 0x7fffffffL && channels > 0 && channels <= 512 else {
    return Err("maud: invalid stream parameters")
  }
  let (codec, width) = match
    (pb_be16(data, header + 4), pb_be16(data, header + 18)) {
    (8U, 0U) => ("pcm_u8", 1)
    (16U, 0U) => ("pcm_s16be", 2)
    (8U, 2U) => ("pcm_alaw", 1)
    (8U, 3U) => ("pcm_mulaw", 1)
    _ => return Err("maud: unsupported sample encoding")
  }
  guard body_size % (channels * width) == 0 else {
    return Err("maud: incomplete sample frame")
  }
  Ok(
    raw_pcm_track(body + body_size, body, codec, rate.to_int(), channels, width),
  )
}

