// AC-3 container-specific remux entries for CAF, audio-only MPEG-TS and
// RealMedia, moved from libavformat (caf_ac3_mux.mbt, ts_ac3_mux.mbt and
// rm_mux.mbt) on 2026-12-09. The generic container writers live in
// `restricted/format_encode` and `patented/format_encode`; the stream
// splitter is shared with the decoder via `pending_review/format_decode`
// and `pending_review/ac3_shared`.
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY.
// Ported from FFmpeg n9.0.3: libavformat/cafenc.c, libavformat/mpegtsenc.c, libavformat/rmenc.c.
// Copyright (c) 2011 Carl Eugen Hoyos
// Copyright (c) 2003 Fabrice Bellard
// Copyright (c) 2000, 2001 Fabrice Bellard

///|
/// Wrap contiguous AC-3 syncframes in CAF. Optional priming and valid frame
/// counts describe the PCM samples to skip before and after presentation.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn av_caf_mux_ac3(
  data : Bytes,
  priming~ : Int32 = 0,
  valid_frames? : Int64,
) -> Result[Bytes, String] {
  let track = match @ac3_shared.av_ac3_open_fixed(data) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  guard track.codec == "ac3" && priming >= 0 && priming < 1536 else {
    return Err("caf: expected AC-3 and a valid priming count")
  }
  let frames = valid_frames.unwrap_or(track.total_samples - priming.to_int64())
  guard frames > 0L && frames <= track.total_samples - priming.to_int64() else {
    return Err("caf: invalid AC-3 presentation sample count")
  }
  let tail = track.total_samples - priming.to_int64() - frames
  guard tail < 1536L else { return Err("caf: invalid AC-3 tail padding") }
  let first = track.frames[0]
  let start = first.pos.to_int()
  let header = match
    @ac3_shared.ac3_parse_header(data[start:start + first.size].to_owned()) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let lengths : Array[Byte] = []
  let mut end = start
  for packet in track.frames {
    guard packet.pos == end.to_int64() else {
      return Err("caf: AC-3 syncframes must be contiguous")
    }
    let prefix = data[end:end + packet.size.min(128)].to_owned()
    guard @ac3_shared.ac3_parse_header(prefix) is Ok(current) &&
      current.channel_mode == header.channel_mode &&
      current.lfe_on == header.lfe_on else {
      return Err("caf: changing AC-3 channel layout")
    }
    caf_mux_descr_len(lengths, packet.size)
    end += packet.size
  }
  guard start == track.id3v2_size &&
    end == data.length() &&
    (end - start).to_int64() + lengths.length().to_int64() <= 0x7fffffffL - 128L else {
    return Err("caf: truncated, noncontiguous or oversized AC-3 data")
  }

  let desc : Array[Byte] = []
  caf_mux_double(desc, track.sample_rate.to_double())
  caf_mux_tag(desc, "ac-3")
  caf_mux_u32be(desc, 0U)
  caf_mux_u32be(desc, 0U) // frame sizes vary at 44.1 kHz
  caf_mux_u32be(desc, 1536U)
  caf_mux_u32be(desc, track.channels.reinterpret_as_uint())
  caf_mux_u32be(desc, 0U)
  let mask = @ac3_shared.ac3_channel_mask(header)
  let layout = match mask {
    4U => 0x00640001U
    3U => 0x00650002U
    7U => 0x00710003U
    0x103U => 0x00830003U
    0x107U => 0x00730004U
    0x603U => 0x00840004U
    0x607U => 0x00750005U
    0x60fU => 0x00790006U
    _ => 0x10000U
  }
  let chan : Array[Byte] = []
  caf_mux_u32be(chan, layout)
  caf_mux_u32be(chan, if layout == 0x10000U { mask } else { 0U })
  caf_mux_u32be(chan, 0U)
  let out = b"caff\x00\x01\x00\x00".to_array()
  caf_mux_chunk(out, "desc", desc)
  caf_mux_chunk(out, "chan", chan)
  caf_mux_tag(out, "data")
  caf_mux_u64be(out, ((end - start).to_int64() + 4L).reinterpret_as_uint64())
  caf_mux_u32be(out, 0U)
  for byte in data[start:end] {
    out.push(byte)
  }
  let pakt : Array[Byte] = []
  caf_mux_u64be(pakt, track.frames.length().reinterpret_as_uint().to_uint64())
  caf_mux_u64be(pakt, frames.reinterpret_as_uint64())
  caf_mux_u32be(pakt, priming.reinterpret_as_uint())
  caf_mux_u32be(pakt, tail.to_int().reinterpret_as_uint())
  pakt.append(lengths)
  caf_mux_chunk(out, "pakt", pakt)
  Ok(Bytes::from_array(out))
}

///|
/// Remux an AC-3 elementary stream as ATSC AC-3 in audio-only MPEG-TS.
///
/// ```mbt check
/// test {
///   assert_true(@format_encode.av_ts_mux_ac3(b"") is Err(_))
/// }
/// ```
pub fn av_ts_mux_ac3(data : Bytes) -> Result[Bytes, String] {
  ts_mux_dolby_audio(data, "ac3", 0x81, b"AC-3")
}

///|
/// Remux an independent E-AC-3 elementary stream into audio-only MPEG-TS.
pub fn av_ts_mux_eac3(data : Bytes) -> Result[Bytes, String] {
  ts_mux_dolby_audio(data, "eac3", 0x87, b"EAC3")
}

///|
fn ts_mux_dolby_audio(
  data : Bytes,
  codec : String,
  stream_type : Int32,
  registration : Bytes,
) -> Result[Bytes, String] {
  let track = match @ac3_shared.av_ac3_open_fixed(data) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  let codec_name = if codec == "ac3" { "AC-3" } else { "E-AC-3" }
  guard track.codec == codec else {
    return Err("mpegts: expected \{codec_name} syncframes")
  }
  let mux = @patented_format_encode.ts_muxer_new(
    video=false,
    service_type=0x02,
    audio_stream_type=stream_type,
    audio_registration=registration,
  )
  let rate = track.sample_rate.to_int64()
  let mut end = track.id3v2_size
  for frame in track.frames {
    guard frame.pos == end.to_int64() else {
      return Err("mpegts: \{codec_name} syncframes must be contiguous")
    }
    let next = end + frame.size
    let pts = @libavutil.av_rescale(frame.pts, 90000L, rate)
    mux.write_audio(pts, data[end:next].to_owned())
    end = next
  }
  guard end == data.length() else {
    return Err("mpegts: incomplete \{codec_name} stream")
  }
  Ok(mux.finish_with_probe_padding())
}

///|
/// Remux a raw AC-3 elementary stream into a RealMedia (`.rm`) container with
/// the `dnet` codec tag.
pub fn av_rm_mux_ac3(
  data : Bytes,
  tags~ : Array[(String, String)] = [],
) -> Result[Bytes, String] {
  let track = match @ac3_shared.av_ac3_open_fixed(data) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  guard track.codec == "ac3" else {
    return Err("rm_mux: expected AC-3 syncframes")
  }
  guard track.frames.length() > 0 else {
    return Err("rm_mux: empty AC-3 stream")
  }
  let frame_bytes = track.frames[0].size
  let frame_dur = if track.frames[0].duration > 0 {
    track.frames[0].duration
  } else {
    1536
  }
  let bit_rate = (frame_bytes.to_int64() *
  8L *
  track.sample_rate.to_int64() /
  frame_dur.to_int64()).to_int()
  let mux = match
    rm_audio_muxer_new(
      "ac3",
      track.sample_rate,
      track.channels,
      bit_rate,
      frame_size=frame_dur,
      tags~,
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let mut end = track.id3v2_size
  for frame in track.frames {
    guard frame.pos == end.to_int64() else {
      return Err("rm_mux: AC-3 syncframes must be contiguous")
    }
    let next = end + frame.size
    if mux.write_packet(data[end:next].to_owned()) is Err(e) {
      return Err(e)
    }
    end = next
  }
  guard end == data.length() else {
    return Err("rm_mux: incomplete AC-3 stream")
  }
  Ok(mux.finish())
}
