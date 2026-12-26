///|
/// Configuration and packet list of one AVI video stream produced from a
/// raw MJPEG, MPEG-4 Part 2 or DV elementary stream.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
priv struct AviMuxVideoTrack {
  config : @format_encode.AviVideoStreamConfig
  frames : Array[(Bytes, Bool)]
  frame_scale : Int32
  frame_rate : Int32
}

///|
/// Reduce a frame period fraction to the `(scale, rate)` pair AVI stores in
/// `strh`; a frame lasts `scale / rate` seconds.
fn avmv_reduce(num : Int64, den : Int64) -> (Int32, Int32) raise {
  guard num > 0L && den > 0L else {
    fail("restricted: invalid AVI frame rate")
  }
  let mut a = num
  let mut b = den
  while b != 0L {
    let t = a % b
    a = b
    b = t
  }
  let n = num / a
  let d = den / a
  guard n <= 2147483647L && d <= 2147483647L else {
    fail("restricted: AVI frame rate is out of range")
  }
  (n.to_int(), d.to_int())
}

///|
fn avmv_make_track(
  tag : String,
  width : Int32,
  height : Int32,
  frame_scale : Int32,
  frame_rate : Int32,
  frames : Array[(Bytes, Bool)],
) -> AviMuxVideoTrack {
  let config = @format_encode.AviVideoStreamConfig::new(
    @format_encode.avi_mux_tag(tag),
    width,
    height,
    frame_rate=(frame_scale, frame_rate),
  )
  { config, frames, frame_scale, frame_rate }
}

///|
/// Parse a concatenated JPEG/MJPEG stream into AVI video packets. Every
/// frame must carry a valid JPEG SOF header with the first frame's size.
fn avmv_mjpeg_track(
  data : Bytes,
  frame_duration_ms : Int32,
) -> AviMuxVideoTrack raise {
  guard frame_duration_ms > 0 else {
    fail("restricted: MJPEG frame duration must be positive")
  }
  let packets = require(@format_decode.av_image2_split(data, "mjpeg"))
  guard !packets.is_empty() else {
    fail("restricted: MJPEG stream has no frames")
  }
  let (width, height, _) = match probe_jpeg_sof(packets[0]) {
    Some(v) => v
    None => fail("restricted: MJPEG stream header is invalid")
  }
  let frames : Array[(Bytes, Bool)] = []
  for packet in packets {
    match probe_jpeg_sof(packet) {
      Some((w, h, _)) => {
        guard w == width && h == height else {
          fail("restricted: MJPEG frames have inconsistent dimensions")
        }
      }
      None => fail("restricted: MJPEG stream has an invalid picture header")
    }
    frames.push((packet, true))
  }
  let (scale, rate) = avmv_reduce(frame_duration_ms.to_int64(), 1000L)
  avmv_make_track("MJPG", width, height, scale, rate, frames)
}

///|
/// Parse a raw MPEG-4 Part 2 elementary stream into AVI video packets,
/// taking the dimensions and frame period from `Mpeg4Decoder::probe_stream`
/// and I-frame keyframe flags from each VOP header.
fn avmv_mpeg4_track(data : Bytes) -> AviMuxVideoTrack raise {
  let first_vop = mpeg4_find_vop(data, 0)
  guard first_vop > 0 else {
    fail("restricted: MPEG-4 stream has no header before VOP")
  }
  let ranges = mpeg4_packet_ranges(data)
  let decoder = @mpeg4.Mpeg4Decoder::new()
  let (width, height, res, period) = decoder.probe_stream(data)
  guard width > 0 &&
    height > 0 &&
    res > 0 &&
    period > 0 else {
    fail("restricted: MPEG-4 stream header is invalid or has no frame rate")
  }
  let frames : Array[(Bytes, Bool)] = []
  for range in ranges {
    let (start, end) = range
    let packet = data[start:end].to_owned()
    let (time, pict_type) = decoder.read_vop_timing(packet)
    guard time >= 0L && pict_type >= 1 && pict_type <= 3 else {
      fail("restricted: invalid MPEG-4 VOP header")
    }
    frames.push((packet, pict_type == 1))
  }
  guard !frames.is_empty() else {
    fail("restricted: MPEG-4 stream has no VOPs")
  }
  let (scale, rate) = avmv_reduce(period.to_int64(), res.to_int64())
  avmv_make_track("FMP4", width, height, scale, rate, frames)
}

///|
/// Parse a raw MPEG-1 or MPEG-2 video elementary stream into AVI video
/// packets (one per picture, keeping sequence/GOP headers with the following
/// picture), take dimensions and frame rate from the sequence header and
/// mark I pictures as keyframes. MPEG-1 uses `mpg1`, MPEG-2 uses `mpg2`.
fn avmv_mpeg_track(data : Bytes) -> AviMuxVideoTrack raise {
  let seq = match lxf_mpeg_sequence(data) {
    Some(v) => v
    None => fail("restricted: invalid MPEG-1/2 elementary stream header")
  }
  let packets : Array[Bytes] = []
  let mut current_start = 0
  let mut picture_seen = false
  let mut pictures = 0
  let n = data.length()
  let mut i = 0
  while i + 3 < n {
    if data[i].to_int() == 0 &&
      data[i + 1].to_int() == 0 &&
      data[i + 2].to_int() == 1 {
      let code = data[i + 3].to_int()
      if code == 0x00 {
        if picture_seen {
          packets.push(data[current_start:i].to_owned())
          current_start = i
        }
        picture_seen = true
        pictures += 1
        i += 4
      } else if (code == 0xB3 || code == 0xB8) && picture_seen {
        packets.push(data[current_start:i].to_owned())
        current_start = i
        picture_seen = false
        i += 4
      } else {
        i += 4
      }
    } else {
      i += 1
    }
  }
  guard pictures > 0 else {
    fail("restricted: MPEG video stream has no pictures")
  }
  if current_start < n {
    packets.push(data[current_start:n].to_owned())
  }
  guard !packets.is_empty() else {
    fail("restricted: MPEG video stream has no pictures")
  }
  let frames : Array[(Bytes, Bool)] = []
  for idx, packet in packets {
    let picture = mpeg_picture_info(packet, idx == 0)
    frames.push((packet, picture.picture_type == 1))
  }
  let tag = if seq.mpeg2 { "mpg2" } else { "mpg1" }
  let (scale, rate) = avmv_reduce(
    seq.fps_den.to_int64(),
    seq.fps_num.to_int64(),
  )
  avmv_make_track(tag, seq.width, seq.height, scale, rate, frames)
}

///|
/// Split a native DV stream into whole DV frames and use its 25 fps (PAL)
/// or 30000/1001 fps (NTSC) rate and `dvsd` FourCC for AVI.
fn avmv_is_dv(data : Bytes) -> Bool {
  match dv_header_info(data, 0) {
    Some(info) => data.length() >= info.frame_size &&
      data.length() % info.frame_size == 0
    None => false
  }
}

///|
fn avmv_dv_track(data : Bytes) -> AviMuxVideoTrack raise {
  guard data.length() >= 480 else {
    fail("restricted: invalid DV stream")
  }
  let frames : Array[(Bytes, Bool)] = []
  let mut off = 0
  let mut first_size = 0
  let mut width : Int32 = 0
  let mut height : Int32 = 0
  let mut pal = true
  while off < data.length() {
    let info = match dv_header_info(data, off) {
      Some(v) => v
      None => fail("restricted: invalid DV frame header")
    }
    if first_size == 0 {
      first_size = info.frame_size
      width = info.width
      height = info.height
      pal = info.pal
    } else {
      guard info.frame_size == first_size else {
        fail("restricted: DV stream changes profile")
      }
    }
    let end = off + info.frame_size
    guard end <= data.length() else {
      fail("restricted: truncated DV frame")
    }
    frames.push((data[off:end].to_owned(), true))
    off = end
  }
  guard !frames.is_empty() else {
    fail("restricted: DV stream has no frames")
  }
  let (scale, rate) = if pal { (1, 25) } else { (1001, 30000) }
  avmv_make_track("dvsd", width, height, scale, rate, frames)
}

///|
/// Recognize a restricted video elementary stream (MJPEG, DV, MPEG-1/2
/// or MPEG-4 Part 2) and prepare its AVI video track configuration. MJPEG
/// uses a fixed 25 fps rate (frame duration 40 ms).
fn avmv_track(data : Bytes) -> AviMuxVideoTrack raise {
  if data.length() >= 2 &&
    data[0].to_int() == 0xFF &&
    data[1].to_int() == 0xD8 {
    avmv_mjpeg_track(data, 40)
  } else if avmv_is_dv(data) {
    avmv_dv_track(data)
  } else if data.length() >= 4 &&
    data[0].to_int() == 0 &&
    data[1].to_int() == 0 &&
    data[2].to_int() == 1 &&
    data[3].to_int() == 0xB3 {
    avmv_mpeg_track(data)
  } else if data.length() >= 4 &&
    data[0].to_int() == 0 &&
    data[1].to_int() == 0 &&
    data[2].to_int() == 1 {
    avmv_mpeg4_track(data)
  } else {
    fail("restricted: unsupported AVI video stream")
  }
}

///|
fn avmv_write_only(track : AviMuxVideoTrack) -> Bytes raise {
  let mux = require(
    @format_encode.AviMuxer::new([], video=Some(track.config)),
  )
  for frame in track.frames {
    require(mux.write_packet(0, frame.0, is_keyframe=frame.1))
  }
  mux.finish()
}

///|
/// Wrap a concatenated JPEG/MJPEG stream as a video-only AVI file with one
/// `MJPG` stream. `frame_duration_ms` sets the frame period stored in
/// `strh`.
pub fn mjpeg_to_avi(data : Bytes, frame_duration_ms : Int32) -> Bytes raise {
  let track = avmv_mjpeg_track(data, frame_duration_ms)
  avmv_write_only(track)
}

///|
/// Wrap a raw MPEG-4 Part 2 elementary stream (`.m4v`) as a video-only AVI
/// file with one `FMP4` stream; frames keep their parser packet boundaries
/// (including the in-band VOS/VOL header before the first VOP) and keyframe
/// flags come from the VOP picture type.
pub fn mpeg4_to_avi(data : Bytes) -> Bytes raise {
  let track = avmv_mpeg4_track(data)
  avmv_write_only(track)
}

///|
/// Wrap an MPEG-1 or MPEG-2 video elementary stream as a video-only AVI
/// file with one `mpg1` or `mpg2` video stream by stream copy. Pictures keep
/// their parser packet boundaries (sequence/GOP headers stay with the next
/// picture), dimensions and frame rate come from the sequence header, and
/// I pictures set the `idx1` keyframe flag.
pub fn mpeg_to_avi(data : Bytes) -> Bytes raise {
  let track = avmv_mpeg_track(data)
  avmv_write_only(track)
}

///|
/// Wrap a native DV stream as a video-only AVI file with one `dvsd` stream
/// at the stream's PAL (25 fps) or NTSC (30000/1001 fps) rate.
pub fn dv_to_avi(data : Bytes) -> Bytes raise {
  let track = avmv_dv_track(data)
  avmv_write_only(track)
}

///|
/// Mux an integer PCM or IEEE float32/float64 WAV and an MJPEG, DV,
/// MPEG-1/2 or MPEG-4 Part 2 video elementary stream into an AVI file with
/// a video stream (stream 0, chunks `00dc`) and a PCM audio stream (stream
/// 1, chunks `01wb`). Audio chunks carry up to 1024 frames and are
/// interleaved with video frames by stream timing; MJPEG video uses a fixed
/// 25 fps rate, while DV, MPEG-1/2 and MPEG-4 use the rate carried by their
/// headers. `tags` are written
/// as RIFF `LIST INFO` metadata with the same key mapping as
/// `wav_to_avi_tagged`.
pub fn wav_video_to_avi_tagged(
  wav : Bytes,
  video : Bytes,
  tags : Array[(String, String)],
) -> Bytes raise {
  let (audio_cfg, payload, block_align, sample_rate) = acw_avi_audio_stream(wav)
  guard block_align > 0 else {
    fail("restricted: WAV has an invalid block alignment")
  }
  guard payload.length() > 0 &&
    payload.length() % block_align == 0 else {
    fail("restricted: WAV has no complete sample frames")
  }
  let track = avmv_track(video)
  let mux = require(
    @format_encode.AviMuxer::new(
      [audio_cfg],
      tags~,
      video=Some(track.config),
    ),
  )
  let total_audio_frames = payload.length() / block_align
  let chunk_frames = 1024
  let mut audio_pos = 0
  for i, frame in track.frames {
    require(mux.write_packet(0, frame.0, is_keyframe=frame.1))
    let target64 = (i + 1).to_int64() *
      track.frame_scale.to_int64() *
      sample_rate.to_int64() /
      track.frame_rate.to_int64()
    let target = if target64 >= total_audio_frames.to_int64() {
      total_audio_frames
    } else {
      target64.to_int()
    }
    while audio_pos < target {
      let take = (target - audio_pos).min(chunk_frames)
      let start = audio_pos * block_align
      let end = start + take * block_align
      require(mux.write_packet(1, payload[start:end].to_owned()))
      audio_pos += take
    }
  }
  while audio_pos < total_audio_frames {
    let take = (total_audio_frames - audio_pos).min(chunk_frames)
    let start = audio_pos * block_align
    let end = start + take * block_align
    require(mux.write_packet(1, payload[start:end].to_owned()))
    audio_pos += take
  }
  mux.finish()
}

///|
/// Mux a WAV and an MJPEG, DV, MPEG-1/2 or MPEG-4 Part 2 video stream into
/// an AVI file without metadata tags.
pub fn wav_video_to_avi(wav : Bytes, video : Bytes) -> Bytes raise {
  wav_video_to_avi_tagged(wav, video, [])
}
