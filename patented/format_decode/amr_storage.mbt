// Shared AMR storage framing moved to preserve the AMR-WB distribution
// boundary on 2026-12-09. Based on FFmpeg n9.0.3 libavformat/amr.c,
// copyright (c) 2001 The FFmpeg Project. LGPL-2.1-or-later, WITHOUT ANY WARRANTY.
// ---------------------------------------------------------------------------
// AMR-NB / AMR-WB
// ---------------------------------------------------------------------------

///|
/// `#!AMR\n` / `#!AMR-WB\n` file signature (`libavformat/amr.c`). */
fn amr_header_len(data : Bytes) -> Int32 {
  if data.length() >= 6 &&
    data[0] == b'#' &&
    data[1] == b'!' &&
    data[2] == b'A' &&
    data[3] == b'M' &&
    data[4] == b'R' &&
    data[5] == b'\n' {
    return 6
  }
  if data.length() >= 9 &&
    data[0] == b'#' &&
    data[1] == b'!' &&
    data[2] == b'A' &&
    data[3] == b'M' &&
    data[4] == b'R' &&
    data[5] == b'-' &&
    data[6] == b'W' &&
    data[7] == b'B' &&
    data[8] == b'\n' {
    return 9
  }
  0
}

///|
/// The multichannel signatures `#!AMR_MC1.0\x0a` (12 bytes) and
/// `#!AMR-WB_MC1.0\x0a` (15 bytes) of `amr.c`.
fn amr_multichannel_header(data : Bytes) -> Bool {
  let nb = data.length() >= 12 &&
    data[0] == b'#' &&
    data[1] == b'!' &&
    data[2] == b'A' &&
    data[3] == b'M' &&
    data[4] == b'R' &&
    data[5] == b'_' &&
    data[6] == b'M' &&
    data[7] == b'C' &&
    data[8] == b'1' &&
    data[9] == b'.' &&
    data[10] == b'0' &&
    data[11] == b'\n'
  let wb = data.length() >= 15 &&
    data[0] == b'#' &&
    data[1] == b'!' &&
    data[2] == b'A' &&
    data[3] == b'M' &&
    data[4] == b'R' &&
    data[5] == b'-' &&
    data[6] == b'W' &&
    data[7] == b'B' &&
    data[8] == b'_' &&
    data[9] == b'M' &&
    data[10] == b'C' &&
    data[11] == b'1' &&
    data[12] == b'.' &&
    data[13] == b'0' &&
    data[14] == b'\n'
  nb || wb
}

///|
/// Parse a raw AMR stream: the optional `#!AMR\n` (AMR-NB) or
/// `#!AMR-WB\n` (AMR-WB) magic followed by RFC 4867 frames (a
/// table-of-contents byte plus speech payload), cut the way the AMR parser
/// of the C cuts them (`amrnb_packed_size` / `amrwb_packed_size` by frame
/// type). Each packet includes its TOC byte. A frame type outside the
/// codec's table ends the stream. `frame_size` is 160 samples at 8 kHz for
/// NB and 320 at 16 kHz for WB. The multichannel signatures are rejected,
/// as the decoders take one channel.
pub fn amr_open_with_frame_sizes(
  data : Bytes,
  narrowband_size : (Bytes) -> Int32,
  wideband_size : (Bytes) -> Int32,
) -> Result[RawAudioTrack, String] {
  let magic_len = amr_header_len(data)
  if magic_len == 0 && amr_multichannel_header(data) {
    return Err("multichannel AMR is not supported")
  }
  let wideband = magic_len >= 9
  let start = if magic_len >= 6 { magic_len } else { 0 }
  let frame_size = if wideband { 320 } else { 160 }
  let frames : Array[RawAudioFrame] = []
  let mut pos = start
  let mut pts : Int64 = 0
  while pos < data.length() {
    let frame = data[pos:].to_owned()
    let size = if wideband {
      wideband_size(frame)
    } else {
      narrowband_size(frame)
    }
    if size <= 0 || pos + size > data.length() {
      break
    }
    frames.push({
      pos: pos.to_int64(),
      size,
      pts,
      duration: frame_size,
      is_keyframe: true,
    })
    pts = pts + frame_size.to_int64()
    pos = pos + size
  }
  if frames.length() == 0 {
    return Err("EINVAL")
  }
  Ok({
    codec: if wideband {
      "amrwb"
    } else {
      "amrnb"
    },
    profile: "",
    sample_rate: if wideband {
      16000
    } else {
      8000
    },
    channels: 1,
    frame_size,
    frames,
    total_samples: pts,
    bit_rate: 0,
    id3v2_size: start,
    info_frame_size: 0,
  })
}
