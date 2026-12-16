///|
/// Container → codec-parameter bridge.
///
/// This is the MoonBit equivalent of what `mov_read_trak` / `matroska_parse_tracks`
/// hand to `avcodec_parameters_from_context`: it combines the container's
/// declared geometry/sample rate with the codec-specific extradata parsers.
/// The H.264/HEVC SPS walk lives in `patented/format_decode`, the AV1/VP9
/// configuration records too; the audio parsers stay behind the libavcodec
/// facade. MP4/MOV and Matroska therefore expose the same `CodecParameters`
/// shape used by this port.

///|
/// Codec parameters as far as the demuxing slices need them. */
pub struct CodecParameters {
  /// FFmpeg codec name ("h264", "hevc", "aac", "mp3", ...).
  codec : String
  /// Numeric profile (H.264/HEVC profile_idc, AAC object type); 0 unknown.
  mut profile : Int32
  /// Level (H.264 level_idc or HEVC general_level_idc); 0 unknown.
  mut level : Int32
  mut width : Int32
  mut height : Int32
  /// Chroma format (0 mono, 1 4:2:0, 2 4:2:2, 3 4:4:4).
  mut chroma_format : Int32
  mut bit_depth : Int32
  /// FFmpeg pixel-format name ("yuv420p", "yuv420p10le", ...).
  mut pix_fmt : String
  mut sample_rate : Int32
  mut channels : Int32
  /// PCM samples per frame (AAC 1024, MP3 1152/576); 0 for video.
  mut frame_size : Int32
  /// Opus pre-skip (`OpusHead`/`dOps`), in 48 kHz samples.
  mut initial_padding : Int32
  /// Frame rate from the H.264/HEVC VUI, as a rational; 0/0 when absent.
  mut fps_num : Int32
  mut fps_den : Int32
  /// Sample aspect ratio from the VUI; 0/1 when unspecified.
  mut sar_num : Int32
  mut sar_den : Int32
  /// True when the codec-specific extradata was successfully parsed.
  mut extradata_parsed : Bool
}

///|
/// Empty parameters with a codec name. */
fn new_codec_parameters(codec : String) -> CodecParameters {
  {
    codec,
    profile: 0,
    level: 0,
    width: 0,
    height: 0,
    chroma_format: 0,
    bit_depth: 0,
    pix_fmt: "",
    sample_rate: 0,
    channels: 0,
    frame_size: 0,
    initial_padding: 0,
    fps_num: 0,
    fps_den: 0,
    sar_num: 0,
    sar_den: 1,
    extradata_parsed: false,
  }
}

///|
/// FFmpeg's native-endian pixel-format names for 4:2:0/4:2:2/4:4:4/gray. */
fn pix_fmt_name(chroma : Int32, depth : Int32) -> String {
  @patented_format_decode.pix_fmt_name(chroma, depth)
}

///|
/// `OpusHead`: channels, pre-skip and the original input sample rate.
/// Malformed versions, channel maps and stream counts return None.
pub fn opus_head_parse(extra : Bytes) -> (Int32, Int32, Int32)? {
  match @libavcodec.opus_parse_head(extra) {
    Ok(head) =>
      Some(
        (
          head.channels,
          head.pre_skip,
          head.input_sample_rate.reinterpret_as_int(),
        ),
      )
    Err(_) => None
  }
}

///|
/// Parse `extradata` for `codec` and merge it with the container-declared
/// dimensions/sample rate. Failure to parse is not fatal: the container
/// fields are returned with `extradata_parsed = false`.
pub fn codec_parameters_from_extradata(
  codec : String,
  extradata : Bytes?,
  width : Int32,
  height : Int32,
  sample_rate : Int32,
  channels : Int32,
) -> CodecParameters {
  let p = new_codec_parameters(codec)
  p.width = width
  p.height = height
  p.sample_rate = sample_rate
  p.channels = channels
  let extra = match extradata {
    Some(b) => b
    None => return p
  }
  if extra.length() == 0 {
    return p
  }
  if codec == "h264" {
    match @patented_format_decode.h264_container_params(extra) {
      None => return p
      Some(v) => {
        p.profile = v.profile
        p.level = v.level
        p.chroma_format = v.chroma_format
        p.bit_depth = v.bit_depth
        p.pix_fmt = v.pix_fmt
        if v.width > 0 {
          p.width = v.width
        }
        if v.height > 0 {
          p.height = v.height
        }
        p.fps_num = v.fps_num
        p.fps_den = v.fps_den
        p.sar_num = v.sar_num
        p.sar_den = v.sar_den
        p.extradata_parsed = true
      }
    }
  } else if codec == "hevc" {
    match @patented_format_decode.hevc_container_params(extra) {
      None => return p
      Some(v) => {
        p.profile = v.profile
        p.level = v.level
        p.chroma_format = v.chroma_format
        p.bit_depth = v.bit_depth
        p.pix_fmt = v.pix_fmt
        if v.width > 0 {
          p.width = v.width
        }
        if v.height > 0 {
          p.height = v.height
        }
        p.fps_num = v.fps_num
        p.fps_den = v.fps_den
        p.sar_num = v.sar_num
        p.sar_den = v.sar_den
        p.extradata_parsed = true
      }
    }
  } else if codec == "av1" || codec == "vp9" {
    let config = if codec == "av1" {
      av1c_parse(extra)
    } else {
      vp9_parse_vpcc(extra)
    }
    match config {
      Some((profile, level, depth, chroma)) => {
        p.profile = profile
        p.level = level
        p.bit_depth = depth
        p.chroma_format = chroma
        p.pix_fmt = pix_fmt_name(chroma, depth)
        p.extradata_parsed = true
      }
      None => ()
    }
  } else if codec == "alac" {
    if @libavcodec.alac_decoder_new(extra) is Ok(alac) && alac.sample_rate > 0 {
      p.sample_rate = alac.sample_rate
      p.channels = alac.channels
      p.bit_depth = alac.sample_size
      p.extradata_parsed = true
    }
  } else if codec == "flac" {
    if flac_streaminfo_payload(extra) is Some(streaminfo) {
      let packed = pb_be32(streaminfo, 10)
      let rate = (packed >> 12).reinterpret_as_int()
      let bits = ((packed >> 4) & 31U).reinterpret_as_int() + 1
      if rate > 0 && rate <= 655350 && bits >= 4 {
        p.sample_rate = rate
        p.channels = ((packed >> 9) & 7U).reinterpret_as_int() + 1
        p.bit_depth = bits
        p.extradata_parsed = true
      }
    }
  } else if codec == "opus" {
    match opus_head_parse(extra) {
      Some((channels, pre_skip, _rate)) => {
        if channels > 0 {
          p.channels = channels
        }
        // Opus always decodes at 48 kHz (libavcodec/opus/dec.c).
        p.sample_rate = 48000
        p.initial_padding = pre_skip
        p.extradata_parsed = true
      }
      None => ()
    }
  } else if codec == "aac" {
    let cfg = match @patented_format_decode.aac_container_config(extra) {
      Ok(v) => v
      Err(_) => return p
    }
    p.profile = cfg.object_type
    if cfg.sample_rate > 0 {
      p.sample_rate = cfg.sample_rate
    }
    if cfg.channels > 0 {
      p.channels = cfg.channels
    }
    p.frame_size = cfg.frame_length
    p.extradata_parsed = true
  }
  p
}

///|
/// UInt64 → Int for container fields, clamping out-of-range values to 0. */
fn u64_to_int(v : UInt64) -> Int32 {
  if v <= 2147483647UL {
    v.to_int()
  } else {
    0
  }
}

///|
/// Matroska track → codec parameters. `<unset>` display dimensions (all ones)
/// fall back to the pixel dimensions, matching what ffprobe reports.
pub fn mkv_track_codec_parameters(track : MkvTrack) -> CodecParameters {
  let raw = match track.codec_id {
    Some(s) => s
    None => ""
  }
  let mapped = ff_mkv_codec_id(raw)
  // Fixup passes (VfW / QuickTime sample descriptions) store the resolved
  // FFmpeg codec name directly in `codec_id`; container CodecIDs keep their
  // `V_`/`A_`/`S_`/`D_` prefix and map through `ff_mkv_codec_id`.
  let codec = if mapped != "" {
    mapped
  } else if raw != "" && !raw.contains("_") {
    // A codec name resolved by matroska_fixup_codec_priv.
    raw
  } else {
    ""
  }
  let mut width = 0
  let mut height = 0
  if track.track_type == mkv_track_type_video {
    width = if track.video.display_width == 0xFFFFFFFFFFFFFFFFUL {
      u64_to_int(track.video.pixel_width)
    } else {
      u64_to_int(track.video.display_width)
    }
    height = if track.video.display_height == 0xFFFFFFFFFFFFFFFFUL {
      u64_to_int(track.video.pixel_height)
    } else {
      u64_to_int(track.video.display_height)
    }
  }
  let sample_rate = if track.track_type == mkv_track_type_audio {
    track.audio.samplerate.to_int()
  } else {
    0
  }
  let channels = if track.track_type == mkv_track_type_audio {
    u64_to_int(track.audio.channels)
  } else {
    0
  }
  codec_parameters_from_extradata(
    codec,
    track.codec_priv,
    width,
    height,
    sample_rate,
    channels,
  )
}

///|
/// MP4/MOV track → codec parameters. */
pub fn mp4_track_codec_parameters(track : Mp4Track) -> CodecParameters {
  let codec = mov_codec_name(track.codec, track.codec_id)
  let sample_rate = if track.sample_rate <= 2147483647U {
    track.sample_rate.reinterpret_as_int()
  } else {
    0
  }
  let channels = if track.channels <= 2147483647U {
    track.channels.reinterpret_as_int()
  } else {
    0
  }
  codec_parameters_from_extradata(
    codec,
    track.extradata,
    track.width,
    track.height,
    sample_rate,
    channels,
  )
}
