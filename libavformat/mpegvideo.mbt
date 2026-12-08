///|
/// Probe ported from FFmpeg n9.0.3, libavformat/mpegvideodec.c.
/// Copyright (c) 2002-2003 Fabrice Bellard
/// Copyright (c) 2006 Michael Niedermayer <michaelni@gmx.at>
///
/// This file is part of FFmpeg.
///
/// FFmpeg is free software; you can redistribute it and/or
/// modify it under the terms of the GNU Lesser General Public
/// License as published by the Free Software Foundation; either
/// version 2.1 of the License, or (at your option) any later version.
///
/// FFmpeg is distributed in the hope that it will be useful,
/// but WITHOUT ANY WARRANTY; without even the implied warranty of
/// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU
/// Lesser General Public License for more details.
///
/// You should have received a copy of the GNU Lesser General Public
/// License along with FFmpeg; if not, write to the Free Software
/// Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA 02110-1301 USA
///
/// MoonBit port (2026-12-08). Bounds-checks the sequence header against
/// the probe window and lets MPEG-TS sync take precedence over video PES.

///|
fn mpegvideo_probe_sequence(data : Bytes, start : Int32) -> Bool {
  if start + 8 > data.length() || (data[start + 6].to_int() & 0x20) == 0 {
    return false
  }
  // Each optional quantization matrix adds 64 bytes. The second load flag
  // follows the optional intra matrix.
  let flags = if (data[start + 7].to_int() & 2) != 0 {
    start + 71
  } else {
    start + 7
  }
  if flags >= data.length() {
    return false
  }
  let end = if (data[flags].to_int() & 1) != 0 { flags + 65 } else { flags + 1 }
  if end > data.length() {
    return false
  }
  // FFmpeg's probe buffer is zero-padded.
  let byte_at = fn(i) { if i < data.length() { data[i].to_int() } else { 0 } }
  (byte_at(end) | byte_at(end + 1) | (byte_at(end + 2) & 0xFE)) == 0
}

///|
fn probe_mpegvideo(pd : ProbeData) -> Int32 {
  let data = pd.buf
  let mut code = -1
  let mut last = -1
  let mut sequences = 0
  let mut pictures = 0
  let mut slices = 0
  let mut unordered_slices = 0
  let mut video_pes = false
  for i, byte in data {
    code = (code << 8) | byte.to_int()
    if (code & 0xFFFFFF00) != 0x100 {
      continue
    }
    let id = code & 0xFF
    match id {
      0xB3 => if mpegvideo_probe_sequence(data, i + 1) { sequences += 1 }
      0x00 => pictures += 1
      0xB6 | 0xBA => return 0 // MPEG-4 VOP or MPEG-PS pack
      _ => ()
    }
    if id >= 1 && id <= 0xAF {
      if (last >= 1 && last <= 0xAF && id >= last) ||
        ((last < 1 || last > 0xAF) && id == 1) {
        slices += 1
      } else {
        unordered_slices += 1
      }
    }
    if (id & 0xF0) == 0xE0 {
      video_pes = true
    } else if (id & 0xE0) == 0xC0 {
      return 0
    }
    last = id
  }
  if sequences == 0 ||
    sequences * 9 > pictures * 10 ||
    pictures * 9 > slices * 10 ||
    slices <= unordered_slices {
    0
  } else if video_pes {
    if probe_mpegts(pd) > 0 {
      0
    } else {
      probe_score_extension / 4
    }
  } else if pictures > 1 {
    probe_score_extension + 1
  } else {
    probe_score_extension / 2
  }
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
    },
  ]
  {
    format_name: "mpegvideo",
    streams,
    source: RawMpegVideo(packets),
    cursor: [0],
  }
}

///|
fn mpegvideo_is_codec(codec : String) -> Bool {
  codec == "mpeg1video" || codec == "mpeg2video"
}

///|
/// Index each picture under the container packet containing its first byte,
/// so playback can retain the packet's position relative to other tracks.
fn mpegvideo_reframe_tracks(
  tracks : Map[Int32, Array[(Int32, Bytes)]],
) -> Map[Int32, Array[(Bytes, Bool)]] {
  let frames : Map[Int32, Array[(Bytes, Bool)]] = Map([])
  for _, chunks in tracks {
    let offsets = []
    let es = []
    for chunk in chunks {
      offsets.push(es.length().to_int64())
      for byte in chunk.1 {
        es.push(byte)
      }
    }
    let mut i = 0
    for picture in @mpeg12.split_pictures(Bytes::from_array(es)) {
      let (pos, data, keyframe) = picture
      while i + 1 < offsets.length() && offsets[i + 1] <= pos {
        i += 1
      }
      let packet = chunks[i].0
      match frames.get(packet) {
        Some(list) => list.push((data, keyframe))
        None => frames[packet] = [(data, keyframe)]
      }
    }
  }
  frames
}
