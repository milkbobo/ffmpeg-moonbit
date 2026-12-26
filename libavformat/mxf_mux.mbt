/// H.264-specific MXF OP1a configuration. The container writer is in restricted/format_encode.

///|
/// The H.264 stream: Annex B frames, one access unit per packet.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub struct MxfVideoConfig {
  width : Int32
  height : Int32
  /// The frame rate as the track time base (`1 / 25` is 25 fps).
  time_base_num : Int32
  time_base_den : Int32
  /// Write the limited-range reference levels 16 / 235 / 225 (`tv` range).
  limited_range : Bool
}

///|
/// H.264 pictures of `width` x `height` at the frame rate `time_base_num /
/// time_base_den` (1 / 25 is 25 fps), in limited range.
pub fn MxfVideoConfig::new(
  width : Int32,
  height : Int32,
  time_base_num : Int32,
  time_base_den : Int32,
) -> MxfVideoConfig {
  { width, height, time_base_num, time_base_den, limited_range: true, }
}

///|
/// One PCM stream: 48 kHz little-endian 16- or 24-bit samples.
pub struct MxfAudioConfig {
  channels : Int32
  /// 16 or 24.
  bits : Int32
}

///|
/// A PCM stream with `channels` channels of `bits` (16 or 24) bits.
pub fn MxfAudioConfig::new(channels : Int32, bits : Int32) -> MxfAudioConfig {
  { channels, bits, }
}

///|
let mxf_mux_avc_subdescriptor_key : Bytes = b"\x06\x0E\x2B\x34\x02\x53\x01\x01\x0D\x01\x01\x01\x01\x01\x6E\x00"

///|
pub struct MxfMuxer {
  writer : @format_encode.MxfOp1aMuxer
  video : MxfVideoConfig
  mut codec_ul : Bytes
  mut profile : Int32
  mut level : Int32
  mut interlaced : Int32
  mut aspect_num : Int32
  mut aspect_den : Int32
}

///|
/// The SPS of the first frame: profile, level, interlace, aspect ratio and
/// the picture essence coding UL (`mxf_parse_h264_frame`).  Later frames only
/// yield their index flags.
fn MxfMuxer::h264_frame_flags(
  self : MxfMuxer,
  data : Bytes,
) -> Result[Int32, String] {
  let (flags, has_sps, sps) = match
    @patented_format_encode.mxf_h264_frame_info(data, self.codec_ul.length() == 0) {
    Ok(info) => info
    Err(error) => return Err(error)
  }
  if self.codec_ul.length() == 0 && has_sps {
    match sps {
      None => ()
      Some(sps) => {
        self.interlaced = if sps.frame_mbs_only_flag != 0 { 0 } else { 1 }
        self.profile = sps.profile_idc
        self.level = sps.level_idc
        self.codec_ul = @patented_format_encode.mxf_h264_codec_ul(
          sps.profile_idc, sps.constraint_set_flags,
        )
        // Display aspect ratio: width / height times the sample aspect ratio.
        let mut num = self.video.width * sps.vui.sar_num
        let mut den = self.video.height * sps.vui.sar_den
        let mut a = num
        let mut b = den
        while b != 0 {
          let t = a % b
          a = b
          b = t
        }
        if a > 1 {
          num = num / a
          den = den / a
        }
        self.aspect_num = num
        self.aspect_den = den
      }
    }
    if self.codec_ul.length() == 0 {
      return Err("mxf: h264 profile not supported")
    }
  }
  if self.codec_ul.length() == 0 {
    return Err("mxf: the first frame carries no SPS")
  }
  Ok(flags)
}

///|
fn mxf_mux_gcd(a : Int32, b : Int32) -> Int32 {
  let mut a = a
  let mut b = b
  while b != 0 {
    let t = a % b
    a = b
    b = t
  }
  a
}

///|
pub fn MxfMuxer::new(
  video : MxfVideoConfig,
  audio~ : MxfAudioConfig? = None,
) -> Result[MxfMuxer, String] {
  let writer = match @format_encode.MxfOp1aMuxer::new(
    {
      width: video.width,
      height: video.height,
      time_base_num: video.time_base_num,
      time_base_den: video.time_base_den,
      limited_range: video.limited_range,
      container_ul: mxf_mux_h264_container_ul,
      element_key: mxf_mux_h264_element_key,
      reordered: false,
    },
    audio=audio.map(fn(config) { { channels: config.channels, bits: config.bits } }),
  ) {
    Ok(writer) => writer
    Err(error) => return Err(error)
  }
  let gcd = mxf_mux_gcd(video.width, video.height)
  Ok({
    writer,
    video,
    codec_ul: b"",
    profile: 0,
    level: 0,
    interlaced: 0,
    aspect_num: video.width / gcd,
    aspect_den: video.height / gcd,
  })
}

///|
pub fn MxfMuxer::write_packet(
  self : MxfMuxer,
  stream_index : Int32,
  data : Bytes,
) -> Result[Unit, String] {
  match stream_index {
    1 => self.writer.write_pcm(data)
    0 => {
      let flags = match self.h264_frame_flags(data) {
        Ok(flags) => flags
        Err(error) => return Err(error)
      }
      self.writer.write_picture(data, {
        codec_ul: self.codec_ul,
        interlaced: self.interlaced,
        aspect_num: self.aspect_num,
        aspect_den: self.aspect_den,
        horizontal_subsampling: 2,
        vertical_subsampling: 2,
        subdescriptor: Some((mxf_mux_avc_subdescriptor_key, self.profile, self.level)),
        descriptor_key: None,
      }, flags)
    }
    _ => Err("mxf: unknown stream")
  }
}

///|
pub fn MxfMuxer::finish(self : MxfMuxer) -> Result[Bytes, String] {
  self.writer.finish()
}
