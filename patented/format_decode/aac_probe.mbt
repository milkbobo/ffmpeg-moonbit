// ADTS/LOAS probing, moved from libavformat on 2026-12-09.
// FFmpeg n9.0.3 libavformat/aacdec.c and loasdec.c, copyright (c) 2008
// Michael Niedermayer, and (c) 2009 Robert Swain (aacdec.c).
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
/// `adts_aac_probe`: count consecutive ADTS headers from every candidate
/// start, keeping the best run. Anything that does not chain from the buffer
/// start is scored only by the longest run found anywhere.
pub fn probe_adts_aac(pd : ProbeData) -> Int32 {
  let buf = pd.buf
  let end = buf.length() - 7
  let mut max_frames = 0
  let mut first_frames = 0
  let mut pos = 0
  while pos < end {
    let mut buf2 = pos
    let mut frames = 0
    while buf2 < end {
      let header = pb_be16(buf, buf2)
      if (header & 0xFFF6_U) != 0xFFF0_U {
        if pos != 0 {
          // Not an ADTS header away from the start: discard this run.
          frames = 0
        }
        break
      }
      let mut fsize = ((pb_be32(buf, buf2 + 3) >> 13) & 0x1FFF_U).reinterpret_as_int()
      if fsize < 7 {
        break
      }
      fsize = fsize.min(end - buf2)
      frames = frames + 1
      buf2 = buf2 + fsize
    }
    max_frames = max_frames.max(frames)
    if pos == 0 {
      first_frames = frames
    }
    pos = buf2 + 1
  }
  if first_frames >= 3 {
    probe_score_extension + 1
  } else if max_frames > 100 {
    probe_score_extension
  } else if max_frames >= 3 {
    probe_score_extension / 2
  } else if first_frames >= 1 && probe_complete_short_adts(buf) {
    probe_score_extension / 2
  } else if first_frames >= 1 {
    1
  } else {
    0
  }
}

///|
/// Keep short, complete clips detectable without a filename hint.
fn probe_complete_short_adts(buf : Bytes) -> Bool {
  let mut pos = 0
  while buf.length() - pos >= @patented_shared.av_aac_adts_header_size {
    if (pb_be16(buf, pos) & 0xFFF6_U) != 0xFFF0_U {
      return false
    }
    let header = match
      @patented_shared.ff_adts_header_parse_buf(
        buf[pos:pos + @patented_shared.av_aac_adts_header_size].to_owned(),
      ) {
      Ok(v) => v
      Err(_) => return false
    }
    let header_size = @patented_shared.av_aac_adts_header_size +
      (if header.crc_absent == 0 { 2 } else { 0 })
    if header.frame_length <= header_size ||
      header.frame_length > buf.length() - pos {
      return false
    }
    pos += header.frame_length
  }
  pos == buf.length()
}

///|
/// LOAS AudioSyncStream. Check for three consecutive headers from the start
/// as in FFmpeg's loasdec.c. Short complete clips also qualify when their
/// StreamMuxConfig and all payload lengths parse successfully.
pub fn probe_loas(pd : ProbeData) -> Int32 {
  let data = pd.buf
  let mut pos = 0
  let mut frames = 0
  while data.length() - pos >= 3 {
    let header = pb_be24(data, pos)
    if header >> 13 != 0x2B7U {
      break
    }
    let size = (header & 0x1FFFU).reinterpret_as_int()
    if size < 4 {
      break
    }
    frames += 1
    if frames == 3 {
      return probe_score_extension + 1
    }
    if size > data.length() - pos - 3 {
      break
    }
    pos += size + 3
  }
  if frames > 0 &&
    pos == data.length() &&
    @latm.latm_parse_stream(data) is Ok({ frames: [_, ..], .. }) {
    probe_score_extension / 2
  } else {
    0
  }
}
