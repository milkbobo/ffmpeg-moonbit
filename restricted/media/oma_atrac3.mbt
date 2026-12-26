///|
/// Minimal Sony OpenMG Audio (OMA/AA3) demuxer for unencrypted ATRAC3
/// streams. Parses the optional `ea3` ID3v2 prefix, the 96-byte `EA3`
/// header, the ATRAC3 codec parameters and the raw `block_align` frames,
/// then decodes them through the restricted ATRAC3 decoder.
/// Copyright (c) 2008, 2013 Maxim Poliakovski

///|
fn oma_be16(data : Bytes, off : Int) -> Int {
  (data[off].to_int() << 8) | data[off + 1].to_int()
}

///|
fn oma_be24(data : Bytes, off : Int) -> Int {
  (data[off].to_int() << 16) |
  (data[off + 1].to_int() << 8) |
  data[off + 2].to_int()
}

///|
fn oma_le16_push(out : Array[Byte], v : Int) -> Unit {
  out.push((v & 0xFF).to_byte())
  out.push(((v >> 8) & 0xFF).to_byte())
}

///|
fn oma_le32_push(out : Array[Byte], v : Int) -> Unit {
  out.push((v & 0xFF).to_byte())
  out.push(((v >> 8) & 0xFF).to_byte())
  out.push(((v >> 16) & 0xFF).to_byte())
  out.push(((v >> 24) & 0xFF).to_byte())
}

///|
fn oma_ea3_id3_match(buf : Bytes) -> Bool {
  buf.length() >= 10 &&
  buf[0] == b'e' &&
  buf[1] == b'a' &&
  buf[2] == b'3' &&
  buf[3] != b'\xff' &&
  buf[4] != b'\xff' &&
  (buf[6].to_int() & 0x80) == 0 &&
  (buf[7].to_int() & 0x80) == 0 &&
  (buf[8].to_int() & 0x80) == 0 &&
  (buf[9].to_int() & 0x80) == 0
}

///|
fn oma_ea3_id3_len(buf : Bytes) -> Int {
  let body = ((buf[6].to_int() & 0x7F) << 21) |
    ((buf[7].to_int() & 0x7F) << 14) |
    ((buf[8].to_int() & 0x7F) << 7) |
    (buf[9].to_int() & 0x7F)
  let footer = if (buf[5].to_int() & 0x10) != 0 { 10 } else { 0 }
  10 + body + footer
}

///|
fn oma_srate_from_index(idx : Int) -> Int {
  match idx {
    0 => 32000
    1 => 44100
    2 => 48000
    3 => 88200
    4 => 96000
    _ => 0
  }
}

///|
/// Decode an unencrypted OMA/AA3 file carrying an ATRAC3 stream
/// (`codec_tag == 0`) to signed 16-bit stereo WAV at the header's sample
/// rate. The OMA header encodes the frame size in 8-byte units and the
/// joint-stereo flag; the 14-byte WAV/OMA ATRAC3 extradata is synthesized
/// exactly as FFmpeg's `omadec.c` does.
pub fn oma_atrac3_to_wav(data : Bytes) -> Bytes raise {
  let n = data.length()
  let header = oma_parse_audio_header(data)
  guard header.codec_tag == 0 else {
    fail("restricted: OMA codec tag \{header.codec_tag} is not ATRAC3")
  }
  let codec_params = header.codec_params
  let rate = oma_srate_from_index((codec_params >> 13) & 7)
  guard rate > 0 else {
    fail("restricted: unsupported OMA ATRAC3 sample rate")
  }
  let block_align = (codec_params & 0x3FF) * 8
  guard block_align > 0 else {
    fail("restricted: invalid OMA ATRAC3 frame size")
  }
  let jsflag = (codec_params >> 17) & 1
  let content_start = header.content_start
  guard content_start < n else {
    fail("restricted: OMA file has no ATRAC3 payload")
  }
  let raw = data[content_start:n].to_owned()
  // 14-byte ATRAC3 codec data: version, rate, two joint-stereo flags,
  // channel-block factor 1 and reserved zero, as built by omadec.c.
  let ed : Array[Byte] = []
  oma_le16_push(ed, 1)
  oma_le32_push(ed, rate)
  oma_le16_push(ed, jsflag)
  oma_le16_push(ed, jsflag)
  oma_le16_push(ed, 1)
  oma_le16_push(ed, 0)
  atrac3_raw_to_wav(2, rate, block_align, Bytes::from_array(ed), raw)
}
