// Moved to the restricted format_decode package on 2026-12-08.
///|
/// Raw G.723.1 demuxer, ported from FFmpeg 9.0.3 `libavformat/g723_1.c`
/// (LGPL-2.1-or-later): 8000 Hz mono, packets framed by the first byte's
/// two low bits (`frame_size[byte & 3]` = 24 / 20 / 4 / 1), every packet
/// worth 240 samples. The C demuxer registers no `read_probe`; files are
/// recognized by extension only (`tco`, `rco`, `g723_1`).
/// Copyright (c) 2010 Mohamed Naufal Basheer

///|
/// `frame_size[4]` from `g723_1.c`'s demuxer.
fn g7231_frame_bytes(mode : Int32) -> Int32 {
  match mode {
    0 => 24
    1 => 20
    2 => 4
    _ => 1
  }
}

///|
/// Frame the raw stream and build the audio track. A tail shorter than the
/// frame its first byte declares ends the track (the C errors out there and
/// ffmpeg drops the packet).
pub fn g7231_open(data : Bytes) -> Result[RawAudioTrack, String] {
  if data.is_empty() {
    return Err("g723_1: empty stream")
  }
  let frames : Array[RawAudioFrame] = []
  let mut pos = 0
  let mut pts = 0L
  while pos < data.length() {
    let size = g7231_frame_bytes(data[pos].to_int() & 3)
    guard size <= data.length() - pos else { break }
    frames.push({
      pos: pos.to_int64(),
      size,
      pts,
      duration: 240,
      is_keyframe: true,
    })
    pos += size
    pts += 240L
  }
  guard frames.length() > 0 else { return Err("g723_1: no complete frame") }
  Ok({
    codec: "g723_1",
    profile: "",
    sample_rate: 8000,
    channels: 1,
    frame_size: 240,
    frames,
    total_samples: pts,
    bit_rate: 6400,
    id3v2_size: 0,
    info_frame_size: 0,
  })
}
