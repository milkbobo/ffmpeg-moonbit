// AEA (MD STUDIO) demuxer ported on 2026-12-10 from FFmpeg n9.0.3
// libavformat/aeadec.c.
// Copyright (c) 2009 Benjamin Larsson.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.
//
// Layout: 4-byte magic `00 08 00 00` (little-endian 0x800), a 256-byte
// title, a 4-byte block count, a 1-byte channel count, 1783 padding bytes
// (data starts at 2048), then 212 * channels byte sound units.

///|
const AEA_SU_SIZE : Int32 = 212

///|
const AEA_DATA_START : Int32 = 2048

///|
/// `aea_read_probe` (aeadec.c): magic check plus a redundancy check on the
/// first two bytes of each sound unit (block size mode + info byte are
/// duplicated inside every unit). Returns an FFmpeg probe score.
pub fn av_aea_probe(buf : Bytes) -> Int32 {
  let n = buf.length()
  if n <= AEA_DATA_START + AEA_SU_SIZE {
    return 0
  }
  // AV_RL32(buf) == 0x800
  if (buf[0].to_int() | (buf[1].to_int() << 8)) != 0x800 ||
    buf[2] != b'\x00' ||
    buf[3] != b'\x00' {
    return 0
  }
  let ch = buf[264].to_int()
  if ch != 1 && ch != 2 {
    return 0
  }
  let block_size = ch * AEA_SU_SIZE
  let mut score = 0
  let mut i = AEA_DATA_START + block_size
  while i + block_size <= n {
    // AV_RN16(p->buf+i) != AV_RN16(p->buf+i+AT1_SU_SIZE)
    let a0 = buf[i].to_int() | (buf[i + 1].to_int() << 8)
    let b0 = buf[i + AEA_SU_SIZE].to_int() | (buf[i + AEA_SU_SIZE + 1].to_int() << 8)
    if a0 != b0 {
      return 0
    }
    score += 1
    i += block_size
  }
  let v = probe_score_max / 4 + score
  if v < probe_score_max {
    v
  } else {
    probe_score_max
  }
}

///|
/// One ATRAC1 frame indexed from an AEA file.
pub struct AeaTrack {
  channels : Int32
  title : String
  frames : Array[@format_shared.RawAudioFrame]
}

///|
/// `aea_read_header` + `aea_read_packet`: index the fixed-size sound units.
pub fn av_aea_open(data : Bytes) -> Result[AeaTrack, String] {
  let n = data.length()
  if n < AEA_DATA_START {
    return Err("aea: truncated header")
  }
  if (data[0].to_int() | (data[1].to_int() << 8)) != 0x800 ||
    data[2] != b'\x00' ||
    data[3] != b'\x00' {
    return Err("aea: bad magic")
  }
  // 256-byte title (nul-terminated C string)
  let mut title_len = 4
  while title_len < 4 + 256 && title_len < n && data[title_len] != b'\x00' {
    title_len += 1
  }
  let title = decode_latin1(data[4:title_len].to_owned())
  let channels = data[264].to_int()
  if channels < 1 || channels > 8 {
    return Err("aea: channels \{channels} not supported")
  }
  let block_align = AEA_SU_SIZE * channels
  let frames : Array[@format_shared.RawAudioFrame] = []
  let mut pos = AEA_DATA_START
  let mut pts : Int64 = 0L
  while pos + block_align <= n {
    frames.push({
      pos: pos.to_int64(),
      size: block_align,
      pts,
      duration: aea_su_samples,
      is_keyframe: true,
    })
    pos += block_align
    pts += aea_su_samples.to_int64()
  }
  Ok({ channels, title, frames, })
}

///|
/// One sound unit's payload bytes.
pub fn AeaTrack::packet_data(
  self : AeaTrack,
  data : Bytes,
  index : Int,
) -> Bytes {
  let f = self.frames[index]
  let start = f.pos.to_int()
  let sz = f.size
  data[start:start + sz].to_owned()
}

///|
fn decode_latin1(b : Bytes) -> String {
  let chars : Array[Char] = []
  for c in b {
    chars.push(c.to_int().unsafe_to_char())
  }
  String::from_array(chars[:])
}

///|
/// Sound unit sample count, shared with the ATRAC1 decoder package.
let aea_su_samples : Int32 = @audio_decode.AT1_SU_SAMPLES
