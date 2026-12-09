// IRCAM reading split on 2026-12-09 from the FFmpeg n9.0.3 ircamdec.c port.
// Copyright (c) 2012 Paul B Mahol.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
using @format_shared {ircam_codecs, ircam_header_size}

///|
fn ircam_big_endian(data : BytesView) -> Bool? {
  match wav_u32(data, 0, false) {
    0x64A30100L | 0x64A30300L | 0x0002A364L => Some(true)
    0x64A30200L | 0x64A30400L | 0x0001A364L | 0x0003A364L => Some(false)
    _ => None
  }
}

///|
pub fn probe_ircam(pd : ProbeData) -> Int32 {
  let data = pd.buf
  if data.length() >= 16 &&
    ircam_big_endian(data[:]) is Some(_) &&
    wav_u32(data[:], 4, false) != 0L &&
    wav_u32(data[:], 8, false) != 0L {
    probe_score_max * 3 / 4
  } else {
    0
  }
}

///|
pub fn ircam_open(data : Bytes) -> Result[RawAudioTrack, String] {
  guard data.length() >= ircam_header_size else {
    return Err("ircam: truncated header")
  }
  let view = data[:]
  guard ircam_big_endian(view) is Some(be) else {
    return Err("ircam: unrecognized header")
  }
  let rate = Float::reinterpret_from_uint(
    wav_u32(view, 4, be).to_int().reinterpret_as_uint(),
  ).to_double()
  let channels = wav_u32(view, 8, be)
  guard rate > 0.5 && rate <= 2147483647.0 && channels >= 1L && channels <= 512L else {
    return Err("ircam: invalid sample rate or channel count")
  }
  let rate_floor = rate.floor().to_int()
  let fraction = rate - rate_floor.to_double()
  let sample_rate = if fraction > 0.5 ||
    (fraction == 0.5 && rate_floor % 2 == 1) {
    rate_floor + 1
  } else {
    rate_floor
  }
  let codec_tag = wav_u32(view, 12, be)
  for entry in ircam_codecs {
    let (tag, le, big, width) = entry
    if tag == codec_tag {
      let ch = channels.to_int()
      let payload = data.length() - ircam_header_size
      guard payload % (ch * width) == 0 else {
        return Err("ircam: incomplete PCM frame")
      }
      return Ok(
        raw_pcm_track(
          data.length(),
          ircam_header_size,
          if be {
            big
          } else {
            le
          },
          sample_rate,
          ch,
          width,
        ),
      )
    }
  }
  Err("ircam: unsupported encoding tag")
}
