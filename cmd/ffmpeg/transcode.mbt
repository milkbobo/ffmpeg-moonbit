// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), fftools/ffmpeg_demux.c and
// fftools/ffmpeg_enc.c (`demux_packet`, `encode_frame`: packets of the input
// are decoded, the pictures encoded, the output muxed): the `-c:v h264`
// transcode path on top of the facade's decoders and the H.264 encoder.
// Copyright (c) 2001-2003 Fabrice Bellard
// Copyright (c) The FFmpeg developers
// MoonBit port by the project contributors, 2026-12-27.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including implied warranties of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// The NAL units of an Annex B access unit, without their start codes.
fn transcode_nals(au : Bytes) -> Array[Bytes] {
  let nals : Array[Bytes] = []
  let n = au.length()
  let mut start = -1
  let mut i = 0
  while i + 2 < n {
    let code = au[i] == 0 && au[i + 1] == 0 && (au[i + 2] == 1 || au[i + 2] == 0)
    if code && i + 3 < n && au[i + 2] == 0 && au[i + 3] == 1 {
      if start >= 0 {
        nals.push(au[start:i].to_owned())
      }
      i = i + 4
      start = i
    } else if code && au[i + 2] == 1 {
      if start >= 0 {
        nals.push(au[start:i].to_owned())
      }
      i = i + 3
      start = i
    } else {
      i = i + 1
    }
  }
  if start >= 0 {
    nals.push(au[start:n].to_owned())
  }
  nals
}

///|
/// `avcC` from the SPS and PPS NAL units (`ff_isom_write_avcc`).
fn transcode_avcc(sps : Bytes, pps : Bytes) -> Bytes {
  let out : Array[Byte] = [
    1,
    sps[1],
    sps[2],
    sps[3],
    0xFF,
    0xE1,
    (sps.length() >> 8).to_byte(),
    (sps.length() & 0xFF).to_byte(),
  ]
  for b in sps {
    out.push(b)
  }
  out.push(1)
  out.push((pps.length() >> 8).to_byte())
  out.push((pps.length() & 0xFF).to_byte())
  for b in pps {
    out.push(b)
  }
  Bytes::from_array(out)
}

///|
/// One encoded access unit: whether it holds an IDR picture and, for the
/// first one, the parameter sets.
fn transcode_au_info(au : Bytes) -> (Bool, Bytes?, Bytes?) {
  let mut key = false
  let mut sps : Bytes? = None
  let mut pps : Bytes? = None
  for nal in transcode_nals(au) {
    if nal.length() == 0 {
      continue
    }
    match nal[0].to_int() & 0x1F {
      5 => key = true
      7 => sps = Some(nal)
      8 => pps = Some(nal)
      _ => ()
    }
  }
  (key, sps, pps)
}

///|
/// The MPEG-1/2 Video encoder of the generic command: the MPEG-2 or MPEG-1
/// encoder selected by `-c:v mpeg2video` / `-c:v mpeg1video`.
priv enum TranscodeMpeg {
  Mpeg2(@mpeg12_encode.Mpeg2Encoder)
  Mpeg1(@mpeg12_encode.Mpeg1Encoder)
}

///|
fn TranscodeMpeg::header(self : TranscodeMpeg) -> Bytes {
  match self {
    Mpeg2(enc) => enc.sequence_header()
    Mpeg1(enc) => enc.sequence_header()
  }
}

///|
fn TranscodeMpeg::open(
  video_codec : String,
  width : Int32,
  height : Int32,
) -> Result[TranscodeMpeg, String] {
  if video_codec == "mpeg1video" {
    let enc = try
      @mpeg12_encode.Mpeg1Encoder::new(width.to_int(), height.to_int())
    catch {
      e => return Err(e.to_string())
    }
    Ok(Mpeg1(enc))
  } else {
    let enc = try
      @mpeg12_encode.Mpeg2Encoder::new(width.to_int(), height.to_int())
    catch {
      e => return Err(e.to_string())
    }
    Ok(Mpeg2(enc))
  }
}

///|
/// The encoder and what the loops learned about the stream.
priv struct TranscodeState {
  mut encoder : @codec.VideoEncoder?
  mut width : Int32
  mut height : Int32
  mut avcc : Bytes?
  /// The source timestamp of the picture each access unit codes, in the
  /// source's ticks (-1 when unknown).
  stamps : Array[Int64]
  mut pending_pts : Int64
  /// The MPEG-1/2 encoder (`-c:v mpeg2video` / `-c:v mpeg1video`), the
  /// sequence header to put in front of the first picture and the number of
  /// pictures written so far.
  mut mpeg_enc : TranscodeMpeg?
  mut mpeg_header : Bytes
  mut mpeg_count : Int
}

///|
/// Encode one decoded picture as MPEG-1/2 Video: an I picture for the first
/// picture and every 12th one, P pictures in between (no B pictures, so decode
/// order and display order agree). The sequence/GOP header starts the first
/// picture's sample.
fn transcode_mpeg_picture(
  video_codec : String,
  picture : @avf.VideoFrame,
  st : TranscodeState,
  videos : Array[Bytes],
  keys : Array[Bool],
) -> Result[Unit, String] {
  let enc = match st.mpeg_enc {
    Some(e) => e
    None => {
      let width = picture.width()
      let height = picture.height()
      if width <= 0 || height <= 0 || width % 2 != 0 || height % 2 != 0 {
        return Err(
          "cannot encode a \{width}x\{height} picture: even dimensions required",
        )
      }
      let e = match TranscodeMpeg::open(video_codec, width, height) {
        Ok(e) => e
        Err(msg) => return Err(msg)
      }
      st.width = width
      st.height = height
      st.mpeg_header = e.header()
      st.mpeg_count = 0
      st.mpeg_enc = Some(e)
      e
    }
  }
  let (y, u, v) = match transcode_frame(picture, st.width * st.height * 3 / 2) {
    Ok(planes) => planes
    Err(msg) => return Err(msg)
  }
  let index = st.mpeg_count
  let key = index % 12 == 0
  let coded = match (enc, key) {
    (Mpeg2(e), true) =>
      try e.encode_frame(y, u, v) catch {
        err => return Err(err.to_string())
      }
    (Mpeg2(e), false) =>
      try e.encode_p_frame(y, u, v) catch {
        err => return Err(err.to_string())
      }
    (Mpeg1(e), true) =>
      try e.encode_frame(y, u, v) catch {
        err => return Err(err.to_string())
      }
    (Mpeg1(e), false) =>
      try e.encode_p_frame(y, u, v) catch {
        err => return Err(err.to_string())
      }
  }
  videos.push(if index == 0 { st.mpeg_header + coded } else { coded })
  keys.push(key)
  st.stamps.push(st.pending_pts)
  st.mpeg_count = index + 1
  Ok(())
}

///|
/// Re-encode the video stream (`video_codec` "h264", "mjpeg", "mpeg2video" or
/// "mpeg1video") and copy the audio stream (H.264, MPEG-2 and MPEG-1 only: an
/// MJPEG output is video-only). Only 8-bit planar YUV 4:2:0 sources can be fed
/// to the encoders; the audio stream must be AAC (an ADTS header is stripped)
/// or absent.
fn transcode_to_mp4(
  data : Bytes,
  drop_audio~ : Bool = false,
  video_codec~ : String = "h264",
) -> Result[Bytes, String] {
  let mjpeg = video_codec is "mjpeg"
  let mpeg_video = video_codec == "mpeg2video" || video_codec == "mpeg1video"
  let source = try @avf.MediaFile::open(data) catch {
    e => return Err(e.message())
  }
  let streams = source.streams()
  let mut vi = -1
  let mut ai = -1
  for i, stream in streams {
    if stream.media_type is @avf.MediaType::Video {
      if vi < 0 {
        vi = i
      }
    } else if stream.media_type is @avf.MediaType::Audio {
      if ai < 0 {
        ai = i
      }
    }
  }
  if vi < 0 {
    return Err("no video stream to encode")
  }
  let vstream = streams[vi]
  let decoder = try @avf.VideoDecoder::open(vstream) catch {
    e => return Err("\{vstream.codec_id}: \{e.message()}")
  }
  let astream = if ai >= 0 && !drop_audio { Some(streams[ai]) } else { None }
  if mjpeg && astream is Some(_) {
    return Err("MJPEG output is video-only; add -an to drop the audio")
  }
  if astream is Some(stream) && stream.codec_id != "aac" {
    return Err(
      "cannot copy the \{stream.codec_id} audio stream into MP4; use -c:a aac",
    )
  }
  // The encoder opens with the first picture's size: a container need not
  // tell the stream's dimensions (MPEG-4 in MPEG-TS does not).
  let st : TranscodeState = {
    encoder: None,
    width: 0,
    height: 0,
    avcc: None,
    stamps: [],
    pending_pts: -1L,
    mpeg_enc: None,
    mpeg_header: b"",
    mpeg_count: 0,
  }
  let videos : Array[Bytes] = []
  let keys : Array[Bool] = []
  let audios : Array[Bytes] = []
  // The access units made final so far, in decode order
  let collect = fn() -> Result[Unit, String] {
    for au in st.encoder.unwrap().drain() {
      let (key, sps, pps) = transcode_au_info(au)
      if st.avcc is None {
        if sps is Some(s) && pps is Some(pp) {
          st.avcc = Some(transcode_avcc(s, pp))
        }
      }
      videos.push(au)
      keys.push(key)
      st.stamps.push(st.pending_pts)
    }
    Ok(())
  }
  let encode = fn(picture : @avf.VideoFrame) -> Result[Unit, String] {
    if mjpeg {
      return transcode_mjpeg(picture, videos, keys, st.stamps, st.pending_pts)
    }
    if mpeg_video {
      return transcode_mpeg_picture(video_codec, picture, st, videos, keys)
    }
    if st.encoder is None {
      st.width = picture.width()
      st.height = picture.height()
      if st.width <= 0 || st.height <= 0 || st.width % 2 != 0 || st.height % 2 != 0 {
        return Err(
          "cannot encode a \{st.width}x\{st.height} picture: even dimensions required",
        )
      }
      // No B pictures, so the decode order is the display order (no
      // composition offsets) and every access unit is final once its frame
      // is pushed.
      let base = @codec.VideoEncConfig::new(width=st.width, height=st.height)
      let config : @codec.VideoEncConfig = {
        ..base,
        b_slices: false,
        b_parts: false,
        intra_in_b: false,
        intra4x4_in_b: false,
        keyint: 250,
      }
      st.encoder = match
        @codec.VideoEncoder::open(codec=@codec.VideoCodec::H264, config~) {
        Ok(v) => Some(v)
        Err(e) => return Err(e)
      }
    }
    let (y, u, v) = match transcode_frame(picture, st.width * st.height * 3 / 2) {
      Ok(planes) => planes
      Err(e) => return Err(e)
    }
    match st.encoder.unwrap().push_frame(y, u, v) {
      Ok(_) => collect()
      Err(e) => Err(e)
    }
  }
  let mut running = true
  while running {
    match (try source.next_packet() catch {
      e => return Err("\{vstream.codec_id}: \{e.message()}")
    }) {
      None => running = false
      Some(p) =>
        if p.stream_index.to_int() == vi {
          st.pending_pts = p.pts
          for picture in try decoder.decode(p) catch {
            e => return Err("\{vstream.codec_id}: \{e.message()}")
          } {
            match encode(picture) {
              Ok(_) => ()
              Err(e) => return Err(e)
            }
          }
        } else if p.stream_index.to_int() == ai {
          let frame = transcode_aac(p)
          if frame.length() > 0 {
            audios.push(frame)
          }
        }
    }
  }
  // the pictures the decoder held back have no timestamp of their own
  st.pending_pts = -1L
  if mjpeg {
    return transcode_mjpeg_file(source, vi, videos, keys, st.stamps)
  }
  for picture in try decoder.finish_video() catch {
    e => return Err("\{vstream.codec_id}: \{e.message()}")
  } {
    match encode(picture) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  if mpeg_video {
    if st.mpeg_enc is None {
      return Err("no frames to encode")
    }
    let width = st.width
    let height = st.height
    let durations = transcode_durations(
      st.stamps,
      source.stream_tick_rate(vi).unwrap_or(0.0),
    )
    transcode_mpeg_apply_rate(st, videos, durations[0])
    if astream is None {
      let cts : Array[Int32] = []
      for _ in videos {
        cts.push(0)
      }
      return Ok(
        @avf.mp4_mpeg_video_document(
          video_codec,
          width,
          height,
          videos,
          durations,
          keys,
          cts,
          @avf.mp4_language_code("und"),
        ),
      )
    } else {
      let stream = astream.unwrap()
      let mux = match
        @avf.mp4_av_muxer_new(
          width,
          height,
          b"",
          stream.sample_rate,
          stream.channels,
          video_codec=video_codec,
        ) {
        Ok(m) => m
        Err(e) => return Err(e)
      }
      for i, sample in videos {
        match
          mux.write_video(sample, duration=durations[i], keyframe=keys[i]) {
          Ok(_) => ()
          Err(e) => return Err(e)
        }
      }
      for frame in audios {
        match mux.write_audio(frame) {
          Ok(_) => ()
          Err(e) => return Err(e)
        }
      }
      return Ok(mux.finish())
    }
  }
  let encoder = match st.encoder {
    None => return Err("no frames to encode")
    Some(enc) => enc
  }
  match encoder.finish() {
    Ok(tail) =>
      for au in tail {
        let (key, _, _) = transcode_au_info(au)
        videos.push(au)
        keys.push(key)
        st.stamps.push(-1L)
      }
    Err(e) => return Err(e)
  }
  let width = st.width
  let height = st.height
  let avcc = match st.avcc {
    Some(v) => v
    None => return Err("the encoder wrote no sequence parameter set")
  }
  if videos.length() == 0 {
    return Err("no frames to encode")
  }
  let durations = transcode_durations(
    st.stamps,
    source.stream_tick_rate(vi).unwrap_or(0.0),
  )
  if astream is None {
    let cts : Array[Int32] = []
    for _ in videos {
      cts.push(0)
    }
    let entry = @avf.mp4_visual_entry(
      width,
      height,
      "avc1",
      "avc1",
      avcc,
    )
    Ok(
      @avf.mp4_video_document(
        width,
        height,
        90000,
        entry,
        videos,
        durations,
        keys,
        cts,
        @avf.mp4_language_code("und"),
      ),
    )
  } else {
    let stream = astream.unwrap()
    let mux = match
      @avf.mp4_av_muxer_new(
        width,
        height,
        avcc,
        stream.sample_rate,
        stream.channels,
      ) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    for i, au in videos {
      let sample = transcode_avcc_sample(au)
      match mux.write_video(sample, duration=durations[i], keyframe=keys[i]) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
    }
    for frame in audios {
      match mux.write_audio(frame) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
    }
    Ok(mux.finish())
  }
}

///|
/// The MPEG-1/2 sequence header `frame_rate_code` nearest to a picture
/// duration of `duration` 90 kHz units (0 = no standard rate).
fn transcode_mpeg_rate_code(duration : Int32) -> Int {
  if duration <= 0 {
    return 0
  }
  let fps = 90000.0 / duration.to_double()
  let table : Array[(Int, Double)] = [
    (1, 23.976), (2, 24.0), (3, 25.0), (4, 29.97), (5, 30.0), (6, 50.0),
    (7, 59.94), (8, 60.0),
  ]
  let mut best = 0
  let mut best_diff = 1.0e9
  for code_fps in table {
    let (code, rate) = code_fps
    let diff = (fps - rate).abs()
    if diff < best_diff {
      best_diff = diff
      best = code
    }
  }
  // within about 0.25 % of a standard rate
  if best_diff > fps * 0.0025 {
    0
  } else {
    best
  }
}

///|
/// Set the encoder's sequence header frame rate to the rate of `duration` (the
/// first picture's duration in 90 kHz units) and rewrite the header in front
/// of the first sample, so the coded sequence agrees with the output
/// timestamps.
fn transcode_mpeg_apply_rate(
  st : TranscodeState,
  videos : Array[Bytes],
  duration : Int32,
) -> Unit {
  let code = transcode_mpeg_rate_code(duration)
  if code == 0 {
    return
  }
  let header = match st.mpeg_enc {
    Some(Mpeg2(e)) => {
      try e.set_frame_rate_code(code) catch { _ => return }
      e.sequence_header()
    }
    Some(Mpeg1(e)) => {
      try e.set_frame_rate_code(code) catch { _ => return }
      e.sequence_header()
    }
    None => return
  }
  let old = st.mpeg_header.length()
  if header.length() != old || videos.length() == 0 {
    return
  }
  let first = videos[0]
  let rebuilt : Array[Byte] = []
  for b in header {
    rebuilt.push(b)
  }
  for i in old..<first.length() {
    rebuilt.push(first[i])
  }
  videos[0] = Bytes::from_array(rebuilt)
  st.mpeg_header = header
}

///|
/// Re-encode the video stream as an MPEG-2 (`video_codec` "mpeg2video") or
/// MPEG-1 ("mpeg1video") Video elementary stream, `-f mpegvideo`: the
/// sequence and GOP header, then one I picture per 12 frames with P pictures
/// in between, then the end-of-sequence code. The output carries no audio;
/// a source with an audio stream needs `-an`.
fn transcode_to_mpegvideo(
  data : Bytes,
  drop_audio~ : Bool = false,
  video_codec~ : String = "mpeg2video",
) -> Result[Bytes, String] {
  let source = try @avf.MediaFile::open(data) catch {
    e => return Err(e.message())
  }
  let streams = source.streams()
  let mut vi = -1
  let mut has_audio = false
  for i, stream in streams {
    if stream.media_type is @avf.MediaType::Video {
      if vi < 0 {
        vi = i
      }
    } else if stream.media_type is @avf.MediaType::Audio {
      has_audio = true
    }
  }
  if vi < 0 {
    return Err("no video stream to encode")
  }
  let name = if video_codec == "mpeg1video" { "MPEG-1" } else { "MPEG-2" }
  if has_audio && !drop_audio {
    return Err("\{name} elementary output is video-only; add -an to drop the audio")
  }
  let vstream = streams[vi]
  let decoder = try @avf.VideoDecoder::open(vstream) catch {
    e => return Err("\{vstream.codec_id}: \{e.message()}")
  }
  let st : TranscodeState = {
    encoder: None,
    width: 0,
    height: 0,
    avcc: None,
    stamps: [],
    pending_pts: -1L,
    mpeg_enc: None,
    mpeg_header: b"",
    mpeg_count: 0,
  }
  let videos : Array[Bytes] = []
  let keys : Array[Bool] = []
  let mut running = true
  while running {
    match (try source.next_packet() catch {
      e => return Err("\{vstream.codec_id}: \{e.message()}")
    }) {
      None => running = false
      Some(p) =>
        if p.stream_index.to_int() == vi {
          st.pending_pts = p.pts
          for picture in try decoder.decode(p) catch {
            e => return Err("\{vstream.codec_id}: \{e.message()}")
          } {
            match transcode_mpeg_picture(video_codec, picture, st, videos, keys) {
              Ok(_) => ()
              Err(e) => return Err(e)
            }
          }
        }
    }
  }
  for picture in try decoder.finish_video() catch {
    e => return Err("\{vstream.codec_id}: \{e.message()}")
  } {
    match transcode_mpeg_picture(video_codec, picture, st, videos, keys) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  if videos.length() == 0 {
    return Err("no frames to encode")
  }
  let durations = transcode_durations(
    st.stamps,
    source.stream_tick_rate(vi).unwrap_or(0.0),
  )
  transcode_mpeg_apply_rate(st, videos, durations[0])
  let out : Array[Byte] = []
  for video in videos {
    for b in video {
      out.push(b)
    }
  }
  let end_code = if video_codec == "mpeg1video" {
    @mpeg12_encode.mpeg1_sequence_end()
  } else {
    @mpeg12_encode.mpeg2_sequence_end()
  }
  for b in end_code {
    out.push(b)
  }
  Ok(Bytes::from_array(out))
}

///|
/// The 8-bit planar YUV 4:2:0 planes of a decoded picture, for the encoder.
fn transcode_frame(
  picture : @avf.VideoFrame,
  frame_size : Int32,
) -> Result[(Bytes, Bytes, Bytes), String] {
  match picture.data {
    Mjpeg(_) | Png(_) | Bmp(_) =>
      Err("cannot encode this picture: not a planar YUV frame")
    _ =>
      if picture.bit_depth() != 8 {
        Err("cannot encode this picture: only 8-bit video can be encoded")
      } else {
        let data = picture.yuv_bytes()
        if data.length() != frame_size {
          Err("cannot encode this picture: only 4:2:0 video can be encoded")
        } else {
          let luma = frame_size * 2 / 3
          Ok(
            (
              data[:luma].to_owned(),
              data[luma:luma + luma / 4].to_owned(),
              data[luma + luma / 4:].to_owned(),
            ),
          )
        }
      }
  }
}

///|
/// An AAC frame for MP4: the ADTS header of a raw stream is removed.
fn transcode_aac(pkt : @avf.MediaPacket) -> Bytes {
  let data = pkt.data
  if data.length() < 9 ||
    data[0] != 0xFF ||
    (data[1].to_int() & 0xF6) != 0xF0 {
    data
  } else {
    let header = if (data[1].to_int() & 0x01) != 0 { 7 } else { 9 }
    data[header:].to_owned()
  }
}

///|
/// The access unit as an MP4 sample: every start code is replaced by the
/// NAL unit's four-byte length (`ff_avc_parse_nal_units`).
fn transcode_avcc_sample(au : Bytes) -> Bytes {
  let out : Array[Byte] = []
  for nal in transcode_nals(au) {
    let n = nal.length()
    out.push((n >> 24).to_byte())
    out.push((n >> 16).to_byte())
    out.push((n >> 8).to_byte())
    out.push(n.to_byte())
    for b in nal {
      out.push(b)
    }
  }
  Bytes::from_array(out)
}

///|
/// One decoded picture as a baseline JPEG, appended to the output. The
/// picture's limited-range planes are expanded to the full range JPEG uses
/// (`swscale`'s yuv420p -> yuvj420p).
fn transcode_mjpeg(
  picture : @avf.VideoFrame,
  videos : Array[Bytes],
  keys : Array[Bool],
  stamps : Array[Int64],
  pts : Int64,
) -> Result[Unit, String] {
  let width = picture.width()
  let height = picture.height()
  if width <= 0 || height <= 0 {
    return Err("cannot encode a \{width}x\{height} picture")
  }
  let (y, u, v) = match transcode_frame(picture, width * height * 3 / 2) {
    Ok(planes) => planes
    Err(e) => return Err(e)
  }
  let packed : Array[Byte] = []
  for i = 0; i < y.length(); i = i + 1 {
    let scaled = (y[i].to_int() - 16) * 255 / 219
    packed.push(
      if scaled < 0 { 0 } else if scaled > 255 { 255 } else { scaled.to_byte() },
    )
  }
  for plane in [u, v] {
    for i = 0; i < plane.length(); i = i + 1 {
      let scaled = (plane[i].to_int() - 128) * 255 / 224 + 128
      packed.push(
        if scaled < 0 {
          0
        } else if scaled > 255 {
          255
        } else {
          scaled.to_byte()
        },
      )
    }
  }
  match
    @codec.av_mjpeg_encode(
      width,
      height,
      Bytes::from_array(packed),
      format="yuvj420p",
    ) {
    Ok(jpeg) => {
      videos.push(jpeg)
      keys.push(true)
      stamps.push(pts)
      Ok(())
    }
    Err(e) => Err(e)
  }
}

///|
/// The MJPEG output: one JPEG per picture in an MP4 of the source's timing.
fn transcode_mjpeg_file(
  source : @avf.MediaFile,
  vi : Int,
  videos : Array[Bytes],
  keys : Array[Bool],
  stamps : Array[Int64],
) -> Result[Bytes, String] {
  if videos.length() == 0 {
    return Err("no frames to encode")
  }
  let mux = match
    @avf.mp4_mjpeg_muxer_new(
      transcode_jpeg_size(videos[0], true),
      transcode_jpeg_size(videos[0], false),
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let durations = transcode_durations(
    stamps,
    source.stream_tick_rate(vi).unwrap_or(0.0),
  )
  for i, jpeg in videos {
    match mux.write_packet(jpeg, duration=durations[i], keyframe=keys[i]) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  Ok(mux.finish())
}

///|
/// The frame size a JPEG's SOF marker states.
fn transcode_jpeg_size(jpeg : Bytes, width : Bool) -> Int32 {
  let n = jpeg.length()
  let mut at = 2
  while at + 4 < n {
    if jpeg[at].to_int() != 0xFF {
      at = at + 1
      continue
    }
    let marker = jpeg[at + 1].to_int()
    // SOF0..SOF15 other than DHT (C4), JPG (C8) and DAC (CC)
    if marker >= 0xC0 && marker <= 0xCF && marker != 0xC4 && marker != 0xC8 && marker != 0xCC {
      if at + 9 > n {
        return 0
      }
      let value = if width {
        (jpeg[at + 7].to_int() << 8) | jpeg[at + 8].to_int()
      } else {
        (jpeg[at + 5].to_int() << 8) | jpeg[at + 6].to_int()
      }
      return value
    }
    let size = (jpeg[at + 2].to_int() << 8) | jpeg[at + 3].to_int()
    at = at + 2 + size
  }
  0
}

///|
/// The duration of every access unit in 90 kHz units: the gap to the next
/// known source timestamp, scaled from the source's tick rate. Pictures
/// without a timestamp (held back by the decoder) share what the gap leaves
/// after the timed picture before them keeps its last duration; with no
/// timestamps at all the output is 30 pictures per second.
fn transcode_durations(stamps : Array[Int64], ticks : Double) -> Array[Int32] {
  let n = stamps.length()
  let durations : Array[Int32] = []
  let mut last = 3000
  let mut i = 0
  while i < n {
    if stamps[i] < 0L || ticks <= 0.0 {
      durations.push(last)
      i = i + 1
      continue
    }
    let mut next = -1L
    let mut unknown = 0
    for j = i + 1; j < n; j = j + 1 {
      if stamps[j] >= 0L {
        next = stamps[j]
        break
      }
      unknown = unknown + 1
    }
    let gap = if next > stamps[i] {
      ((next - stamps[i]).to_double() * 90000.0 / ticks).to_int()
    } else {
      last
    }
    if next > stamps[i] {
      let keep = last
      if unknown > 0 {
        // the untimed pictures share what is left of the gap
        let share = (gap - keep) / unknown
        durations.push(keep)
        for _ in 0..<unknown {
          durations.push(if share > 0 { share } else { keep })
        }
        i = i + unknown + 1
        continue
      }
      last = gap
    }
    durations.push(if gap > 0 { gap } else { last })
    i = i + 1
  }
  durations
}
