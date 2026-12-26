/// OP1a stream-copy entry points for DV and MPEG-2 picture essence.
/// Essence labels follow FFmpeg 9.0.3 libavformat/mxfenc.c
/// (LGPL-2.1-or-later). See LICENSE.md.
/// Copyright (c) 2008 GUCAS, Zhentan Feng <spyfeng at gmail dot com>
/// Copyright (c) 2008 Baptiste Coudurier <baptiste dot coudurier at gmail dot com>

///|
fn mxf_write_video(
  config : @format_encode.MxfOp1aVideoConfig,
  description : @format_encode.MxfOp1aPictureDescription,
  packets : Array[Bytes],
  flags : Array[Int],
  temporal_offsets : Array[Int],
  wav : Bytes?,
) -> Bytes raise {
  let wave = match wav {
    Some(data) => Some(require(@wav.pcm_wav_read(data)))
    None => None
  }
  let audio = match wave {
    Some(wave) => {
      guard wave.sample_rate == 48000 else { fail("mxf: expected 48 kHz PCM WAV") }
      Some(@format_encode.MxfOp1aAudioConfig::{
        channels: wave.channels, bits: wave.bits_per_sample,
      })
    }
    None => None
  }
  let muxer = require(@format_encode.MxfOp1aMuxer::new(config, audio~))
  let sample_rate_num = 48000L * config.time_base_num.to_int64()
  let sample_rate_den = config.time_base_den.to_int64()
  let mut offset = 0
  for index, packet in packets {
    require(muxer.write_picture(
      packet, description, flags[index], temporal_offset=temporal_offsets[index],
    ))
    if wave is Some(pcm) {
      let end_samples = ((index + 1).to_int64() * sample_rate_num +
        sample_rate_den / 2L) / sample_rate_den
      let end = end_samples * (pcm.channels * (pcm.bits_per_sample / 8)).to_int64()
      guard end <= pcm.samples.length().to_int64() else {
        fail("mxf: WAV is shorter than the picture track")
      }
      require(muxer.write_pcm(pcm.samples[offset:end.to_int()].to_owned()))
      offset = end.to_int()
    }
  }
  if wave is Some(pcm) {
    guard offset == pcm.samples.length() else { fail("mxf: WAV is longer than the picture track") }
  }
  require(muxer.finish())
}

///|
/// Write native DV/DVCPRO picture packets, optionally with a matching PCM WAV.
pub fn dv_to_mxf(data : Bytes, wav? : Bytes) -> Bytes raise {
  guard dv_header_info(data, 0) is Some(first) else { fail("mxf: invalid DV frame header") }
  let source_type = data[451].to_int() & 0x1f
  let pal = if first.pal { 1 } else { 0 }
  let (container_suffix, coding_family, coding_suffix) = match source_type {
    0x18 => (0x62 + pal, 2, 7 + pal)
    0x14 => (0x60 + pal, 2, 5 + pal)
    0x04 => (0x50 + pal, 2, 3 + pal)
    0x00 | 0x01 =>
      if (data[4].to_int() & 7) == 0 { (1 + pal, 1, 1 + pal) }
      else { (0x40 + pal, 2, 1 + pal) }
    _ => fail("mxf: unsupported DV profile")
  }
  let container_ul = mxf_label_suffix(
    b"\x06\x0e\x2b\x34\x04\x01\x01\x01\x0d\x01\x03\x01\x02\x02", container_suffix, 1,
  )
  let codec_ul = mxf_label_suffix(
    mxf_label_suffix(b"\x06\x0e\x2b\x34\x04\x01\x01\x01\x04\x01\x02\x02", 2, coding_family),
    coding_suffix, 0,
  )
  let packets : Array[Bytes] = []
  let mut offset = 0
  while offset < data.length() {
    guard dv_header_info(data, offset) is Some(frame) &&
      frame.frame_size == first.frame_size && frame.width == first.width &&
      frame.height == first.height && frame.pix_fmt == first.pix_fmt && frame.pal == first.pal else {
      fail("mxf: DV stream changes profile or has an invalid frame header")
    }
    let end = offset + frame.frame_size
    guard end <= data.length() else { fail("mxf: truncated DV frame") }
    packets.push(data[offset:end].to_owned())
    offset = end
  }
  let (num, den) = if first.pal {
    (1, if source_type == 0x18 { 50 } else { 25 })
  } else {
    (1001, if source_type == 0x18 { 60000 } else { 30000 })
  }
  let wide = (data[455].to_int() & 7) == 2 || first.width > 720
  let (aspect_num, aspect_den) = if wide { (16, 9) } else { (4, 3) }
  mxf_write_video(
    {
      width: first.width, height: first.height, time_base_num: num, time_base_den: den,
      limited_range: true, container_ul,
      element_key: b"\x06\x0e\x2b\x34\x01\x02\x01\x01\x0d\x01\x03\x01\x18\x01\x01\x00",
      reordered: false,
    },
    {
      codec_ul, interlaced: if source_type != 0x18 { (data[456].to_int() >> 4) & 1 } else { 0 },
      aspect_num, aspect_den,
      horizontal_subsampling: if first.pix_fmt == "yuv411p" { 4 } else { 2 },
      vertical_subsampling: if first.pix_fmt == "yuv420p" { 2 } else { 1 },
      subdescriptor: None, descriptor_key: None,
    },
    packets, Array::make(packets.length(), 0xC0), Array::make(packets.length(), 0), wav,
  )
}

///|
fn mxf_label_suffix(prefix : Bytes, a : Int, b : Int) -> Bytes {
  let out = prefix.to_array()
  out.push(a.to_byte())
  out.push(b.to_byte())
  Bytes::from_array(out)
}

///|
fn mxf_mpeg2_extension(data : Bytes, kind : Int) -> Int? {
  for i in 0..<(data.length() - 9) {
    if data[i] == b'\x00' && data[i + 1] == b'\x00' && data[i + 2] == b'\x01' &&
      data[i + 3] == b'\xb5' && (data[i + 4].to_int() >> 4) == kind {
      return Some(i + 4)
    }
  }
  None
}

///|
/// Write MPEG-2 elementary pictures in decode order, with an OP1a temporal
/// index for B pictures and optional matching PCM WAV.
pub fn mpeg2_to_mxf(data : Bytes, wav? : Bytes) -> Bytes raise {
  guard lxf_mpeg_sequence(data) is Some(seq) && seq.mpeg2 else {
    fail("mxf: expected an MPEG-2 sequence header")
  }
  let packets = mpeg_elementary_pictures(data)
  let first = packets[0]
  guard mxf_mpeg2_extension(first, 1) is Some(extension) else {
    fail("mxf: MPEG-2 sequence extension missing")
  }
  let profile = first[extension].to_int() & 7
  let level = first[extension + 1].to_int() >> 4
  let (coding_profile, coding_gop) = match (profile, level) {
    (4, 8) => (1, 0x11)
    (0, 5) => (2, 3)
    (4, 4) => (3, 3)
    (0, 2) => (4, 3)
    (4, 6) => (5, 3)
    _ => fail("mxf: unsupported MPEG-2 profile and level")
  }
  let codec_ul = mxf_label_suffix(
    mxf_label_suffix(b"\x06\x0e\x2b\x34\x04\x01\x01\x03\x04\x01\x02\x02", 1, coding_profile),
    coding_gop, 0,
  )
  let (aspect_num, aspect_den) = match first[7].to_int() >> 4 {
    2 => (4, 3)
    3 => (16, 9)
    4 => (221, 100)
    _ => (seq.width, seq.height)
  }
  let interlaced = match mxf_mpeg2_extension(first, 8) {
    Some(ext) => if (first[ext + 4].to_int() & 0x80) == 0 { 1 } else { 0 }
    None => 0
  }
  let infos : Array[MpegPictureInfo] = []
  let flags : Array[Int] = []
  let mut reordered = false
  for index, packet in packets {
    let picture = mpeg_picture_info(packet, index == 0)
    infos.push(picture)
    let flag = match picture.picture_type {
      1 => if picture.starts_gop { 0xC0 } else { 0 }
      2 => 0x22
      _ => {
        reordered = true
        0x33
      }
    }
    flags.push(flag)
  }
  guard infos[0].picture_type == 1 else { fail("mxf: first picture must be an I-picture") }
  let offsets = Array::make(packets.length(), 0)
  let mut start = 0
  while start < infos.length() {
    let mut end = start + 1
    while end < infos.length() && !infos[end].starts_gop {
      end += 1
    }
    let order : Array[Int] = []
    for index in start..<end {
      order.push(index)
    }
    order.sort_by(fn(a, b) { infos[a].temporal_reference.compare(infos[b].temporal_reference) })
    for index, decode_index in order {
      let delta = decode_index - (start + index)
      guard delta >= -128 && delta <= 127 else { fail("mxf: temporal offset exceeds index range") }
      offsets[start + index] = delta
    }
    start = end
  }
  mxf_write_video(
    {
      width: seq.width, height: seq.height, time_base_num: seq.fps_den, time_base_den: seq.fps_num,
      limited_range: true, reordered,
      container_ul: b"\x06\x0e\x2b\x34\x04\x01\x01\x02\x0d\x01\x03\x01\x02\x04\x60\x01",
      element_key: b"\x06\x0e\x2b\x34\x01\x02\x01\x01\x0d\x01\x03\x01\x15\x01\x05\x00",
    },
    {
      codec_ul, interlaced, aspect_num, aspect_den, horizontal_subsampling: 2,
      vertical_subsampling: if seq.chroma_format == 2 { 1 } else { 2 },
      subdescriptor: None,
      descriptor_key: Some(b"\x06\x0e\x2b\x34\x02\x53\x01\x01\x0d\x01\x01\x01\x01\x01\x51\x00"),
    },
    packets, flags, offsets, wav,
  )
}
