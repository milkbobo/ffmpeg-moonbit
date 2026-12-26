///|
/// Decode WMV1/WMV2 video from an ASF container using the restricted MSMPEG4/
/// WMV decoder. Reuses the minimal ASF parser in `asf_wma.mbt` for header
/// objects and Data Object packet assembly; audio streams are ignored.

///|
/// Decode every video frame of an ASF (WMV1/WMV2) file in one pass. Returns
/// the summary (`format`, `codec`, `width`, `height`, `pixel_format`,
/// `frame_count`) and packed planar yuv420p frames.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn wmv_decode_frames(data : Bytes) -> (Json, Array[Bytes]) raise {
  let file = asf_parse_file(data)
  let video_tracks : Array[AsfWmaTrack] = []
  for t in file.tracks {
    if t.is_video &&
      (t.codec == "wmv1" ||
      t.codec == "wmv2" ||
      t.codec == "msmpeg4v2" ||
      t.codec == "msmpeg4v3") {
      video_tracks.push(t)
    }
  }
  guard !video_tracks.is_empty() else {
    fail("restricted: ASF file has no supported video stream")
  }
  let packets = asf_collect_packets(data, file, video_tracks)
  let track = video_tracks[0]
  guard track.width > 0 && track.height > 0 else {
    fail("restricted: ASF WMV stream has invalid dimensions")
  }
  let decoder = if track.codec == "wmv1" {
    @wmv.WmvDecoder::new_wmv1(track.width, track.height)
  } else if track.codec == "wmv2" {
    guard track.extradata.length() >= 4 else {
      fail("restricted: ASF WMV2 stream has no extradata")
    }
    let d = @wmv.WmvDecoder::new_wmv2(track.width, track.height)
    d.parse_extradata(track.extradata)
    guard d.error_count() == 0 else {
      fail("restricted: ASF WMV2 extradata is invalid")
    }
    d
  } else if track.codec == "msmpeg4v2" {
    @wmv.WmvDecoder::new_msmpeg4v2(track.width, track.height)
  } else {
    @wmv.WmvDecoder::new_msmpeg4v3(track.width, track.height)
  }
  let frames : Array[Bytes] = []
  for pkt in packets {
    if pkt.stream_index == 0 {
      for frame in decoder.decode(pkt.data) {
        frames.push(frame.data)
      }
    }
  }
  for frame in decoder.flush() {
    frames.push(frame.data)
  }
  guard decoder.error_count() == 0 else {
    fail("restricted: WMV decoding produced \{decoder.error_count()} errors")
  }
  guard !frames.is_empty() else {
    fail("restricted: ASF WMV stream has no decoded frames")
  }
  let info : Json = {
    "format": "asf",
    "codec": track.codec,
    "width": track.width,
    "height": track.height,
    "pixel_format": "yuv420p",
    "frame_count": frames.length(),
  }
  (info, frames)
}
