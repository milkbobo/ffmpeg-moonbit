///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn probe_mpegvideo(pd : ProbeData) -> Int32 {
  @patented_format_decode.mpegvideo_probe_with_ts(pd, probe_mpegts)
}

///|
fn mpegvideo_playback_open(data : Bytes) -> MediaFile raise MediaError {
  guard @mpeg12.sequence_dimensions(data) is Some((width, height, mpeg2)) else {
    raise DemuxError("mpegvideo: missing sequence header")
  }
  let units = @mpeg12.split_pictures(data)
  if units.is_empty() {
    raise DemuxError("mpegvideo: no pictures")
  }
  let packets = units.map(unit => {
    let (_, data, keyframe) = unit
    MediaPacket::{ stream_index: 0, data, pts: av_nopts_value, keyframe, }
  })
  let streams = [
    StreamInfo::{
      index: 0,
      media_type: Video,
      codec_id: if mpeg2 {
        "mpeg2video"
      } else {
        "mpeg1video"
      },
      sample_rate: 0,
      channels: 0,
      width,
      height,
      extradata: None,
      bits_per_coded_sample: 0,
      palette: None,
    },
  ]
  {
    format_name: "mpegvideo",
    streams,
    source: RawMpegVideo(packets),
    cursor: [0],
  }
}
