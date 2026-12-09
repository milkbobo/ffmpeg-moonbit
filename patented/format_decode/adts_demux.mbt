// Moved ADTS framing from libavformat on 2026-12-09.
// FFmpeg n9.0.3 libavformat/aacdec.c, copyright (c) 2008 Michael Niedermayer
// and (c) 2009 Robert Swain. LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
using @format_shared {
  type RawAudioTrack,
  id3_skip,
  probe_id3v2_match_at,
  probe_id3v2_tag_len_at,
}

///|
/// `ff_mpeg4audio_channels` subset used for ADTS channel_configuration. */
fn adts_channels(chan_config : Int32) -> Int32 {
  if chan_config >= 1 && chan_config <= 6 {
    chan_config
  } else if chan_config == 7 {
    8
  } else {
    0
  }
}

///|
/// ADTS `profile_objecttype` (object_type - 1). */
fn adts_profile_name(object_type : Int32) -> String {
  match object_type {
    1 => "Main"
    2 => "LC"
    3 => "SSR"
    4 => "LTP"
    _ => ""
  }
}

// ---------------------------------------------------------------------------
// AAC ADTS
// ---------------------------------------------------------------------------

///|
/// Parse a raw ADTS AAC stream. Frames are split on `aac_frame_length`; each
/// returned frame includes its 7-byte ADTS header (plus CRC when present).
pub fn av_adts_open(data : Bytes) -> Result[RawAudioTrack, String] {
  adts_open(data, for_playback=false)
}

///|
pub fn adts_open(
  data : Bytes,
  for_playback~ : Bool,
) -> Result[RawAudioTrack, String] {
  let start = id3_skip(data)
  let frames : Array[RawAudioFrame] = []
  let mut pos = start
  let mut pts : Int64 = 0
  let mut sample_rate = 0
  let mut channels = 0
  let mut frame_size = 0
  let mut profile = ""
  while data.length() - pos >= @patented_shared.av_aac_adts_header_size {
    if probe_id3v2_match_at(data, pos) {
      let size = probe_id3v2_tag_len_at(data, pos)
      if size > data.length() - pos {
        break
      }
      pos += size
      continue
    }
    let hdr = data
      .clamped_view(
        start=pos,
        end=pos + @patented_shared.av_aac_adts_header_size,
      )
      .to_owned()
    let header = match @patented_shared.ff_adts_header_parse_buf(hdr) {
      Ok(h) => h
      Err(_) => {
        // Resync one byte at a time (the C parser's av_parser_parse2 loop).
        pos = pos + 1
        continue
      }
    }
    let len = header.frame_length
    if len > data.length() - pos {
      break
    }
    if for_playback {
      if header.object_type != 2 ||
        header.chan_config == 0 ||
        header.num_aac_frames != 1 {
        return Err(
          "adts: expected an AAC-LC core, a header channel configuration and one raw data block per frame",
        )
      }
      if len <=
        @patented_shared.av_aac_adts_header_size +
        (if header.crc_absent == 0 { 2 } else { 0 }) {
        return Err("adts: missing AAC payload")
      }
      if frames.length() > 0 &&
        (
          header.sample_rate != sample_rate ||
          adts_channels(header.chan_config) != channels
        ) {
        return Err("adts: changing sample rate or channel configuration")
      }
    }
    if frames.length() == 0 {
      sample_rate = header.sample_rate
      channels = adts_channels(header.chan_config)
      frame_size = header.samples
      profile = adts_profile_name(header.object_type)
    } else if header.sample_rate != sample_rate {
      // A format change mid-stream is not representable in one track.
      break
    }
    frames.push({
      pos: pos.to_int64(),
      size: len,
      pts,
      duration: header.samples,
      is_keyframe: true,
    })
    pts = pts + header.samples.to_int64()
    pos = pos + len
  }
  if frames.length() == 0 {
    return Err("EINVAL")
  }
  let bit_rate = if pts > 0L {
    ((data.length() - start).to_int64() * 8L * sample_rate.to_int64() / pts).to_int()
  } else {
    0
  }
  Ok({
    codec: "aac",
    profile,
    sample_rate,
    channels,
    frame_size,
    frames,
    total_samples: pts,
    bit_rate,
    id3v2_size: start,
    info_frame_size: 0,
  })
}
