// smjpeg_audio, moved from libavformat on 2026-12-09 (game/console private
// container; pending review per FORMAT_DISTRIBUTION chapter 4).
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY.

///|
/// Loki SMJPEG audio framing from FFmpeg 9.0.3 smjpegdec.c and smjpegenc.c.
/// Copyright (c) 2011 Paul B Mahol
/// Copyright (c) 2012 Paul B Mahol
/// LGPL-2.1-or-later. The file signature lives in `pending_review/shared`
/// because the muxer is in the write package.

///|
pub fn probe_smjpeg(pd : ProbeData) -> Int32 {
  if pd.buf.length() >= 8 && pd.buf[:8] == smjpeg_magic {
    probe_score_max
  } else {
    0
  }
}

///|
pub fn smjpeg_audio_open(data : Bytes) -> Result[(RawAudioTrack, Int64), String] {
  guard data.length() >= 20 && data[:8] == smjpeg_magic else {
    return Err("smjpeg: invalid header")
  }
  let declared_ms = pb_be32(data, 12).to_int64()
  let mut pos = 16
  let mut rate = 0
  let mut channels = 0
  let mut codec = ""
  let mut video = false
  while true {
    guard data.length() - pos >= 4 else { return Err("smjpeg: missing HEND") }
    let kind = data[pos:pos + 4]
    if kind == b"HEND" {
      pos += 4
      break
    }
    guard data.length() - pos >= 8 else {
      return Err("smjpeg: truncated header chunk")
    }
    let size = pb_be32(data, pos + 4).to_int64()
    let body = pos + 8
    guard size <= (data.length() - body).to_int64() else {
      return Err("smjpeg: truncated header payload")
    }
    match kind {
      [b'_', b'S', b'N', b'D'] => {
        guard size >= 8L && codec == "" else {
          return Err("smjpeg: invalid audio header")
        }
        rate = (data[body].to_int() << 8) | data[body + 1].to_int()
        channels = data[body + 3].to_int()
        match data[body + 4:body + 8] {
          [b'A', b'P', b'C', b'M'] => codec = "adpcm_ima_smjpeg"
          [b'N', b'O', b'N', b'E'] => codec = "pcm_s16le"
          _ => return Err("smjpeg: unsupported audio codec")
        }
      }
      [b'_', b'V', b'I', b'D'] => {
        guard size >= 12L && !video else {
          return Err("smjpeg: invalid video header")
        }
        video = true
      }
      [b'_', b'T', b'X', b'T'] => {
        guard size >= 1L && size <= 512L else {
          return Err("smjpeg: invalid text chunk")
        }
      }
      _ => return Err("smjpeg: unknown header chunk")
    }
    pos = body + size.to_int()
  }
  guard rate > 0 && (channels == 1 || channels == 2) else {
    return Err("smjpeg: missing audio or invalid audio parameters")
  }
  let compressed = codec == "adpcm_ima_smjpeg"
  let frames : Array[RawAudioFrame] = []
  let mut total = 0L
  while pos < data.length() {
    guard data.length() - pos >= 4 else {
      return Err("smjpeg: truncated packet tag")
    }
    let kind = data[pos:pos + 4]
    if kind == b"DONE" {
      break
    }
    guard data.length() - pos >= 12 else {
      return Err("smjpeg: truncated packet header")
    }
    let pts = pb_be32(data, pos + 4).to_int64()
    let size = pb_be32(data, pos + 8).to_int64()
    let body = pos + 12
    guard size <= (data.length() - body).to_int64() else {
      return Err("smjpeg: truncated packet")
    }
    if kind == b"sndD" {
      let bytes = size.to_int()
      let samples = if compressed {
        let audio = bytes - 4 * channels
        guard audio > 0 && audio <= 0x3fffffff else {
          return Err("smjpeg: invalid APCM payload size")
        }
        audio * 2 / channels
      } else {
        guard bytes > 0 && bytes % (2 * channels) == 0 else {
          return Err("smjpeg: invalid PCM payload size")
        }
        bytes / (2 * channels)
      }
      frames.push({
        pos: body.to_int64(),
        size: bytes,
        pts,
        duration: samples,
        is_keyframe: true,
      })
      total += samples.to_int64()
    } else if kind != b"vidD" || !video {
      return Err("smjpeg: unexpected packet tag")
    }
    pos = body + size.to_int()
  }
  guard !frames.is_empty() else { return Err("smjpeg: missing audio packets") }
  Ok(
    (
      {
        codec,
        profile: "",
        sample_rate: rate,
        channels,
        frame_size: frames[0].duration,
        frames,
        total_samples: total,
        bit_rate: rate * channels * (if compressed { 4 } else { 16 }),
        id3v2_size: 0,
        info_frame_size: 0,
      },
      declared_ms,
    ),
  )
}

