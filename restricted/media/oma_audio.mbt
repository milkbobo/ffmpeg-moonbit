///|
/// Shared Sony OpenMG Audio (OMA/AA3) header parsing and a codec-dispatching
/// entry point. Only codecs whose decoders live in the restricted snapshot
/// (ATRAC3, MP3, LPCM and ATRAC3 Advanced Lossless) are decoded.

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
priv struct OmaAudioHeader {
  codec_tag : Int
  codec_params : Int
  content_start : Int
}

///|
/// Parse the optional `ea3` ID3v2 prefix and the 96-byte `EA3` header,
/// validating the encryption id. Returns the codec tag, the 24-bit codec
/// parameter word and the payload offset.
fn oma_parse_audio_header(data : Bytes) -> OmaAudioHeader raise {
  let n = data.length()
  guard n >= 96 else { fail("restricted: truncated OMA EA3 header") }
  let mut pos = 0
  if oma_ea3_id3_match(data) {
    let tag_len = oma_ea3_id3_len(data)
    guard tag_len >= 10 && tag_len <= n else {
      fail("restricted: truncated OMA ea3 ID3 header")
    }
    pos = tag_len
  }
  guard pos + 96 <= n else { fail("restricted: truncated OMA EA3 header") }
  guard data[pos] == b'E' &&
    data[pos + 1] == b'A' &&
    data[pos + 2] == b'3' &&
    data[pos + 4] == b'\x00' &&
    data[pos + 5].to_int() == 96 else {
    fail("restricted: could not find OMA EA3 header")
  }
  let eid = oma_be16(data, pos + 6)
  guard eid == 0xFFFF || eid == 0xFF80 else {
    fail("restricted: encrypted OMA files are not supported")
  }
  let codec_tag = data[pos + 32].to_int()
  let codec_params = oma_be24(data, pos + 33)
  { codec_tag, codec_params, content_start: pos + 96 }
}

///|
/// Decode an OMA LPCM (`codec_tag == 4`) payload: 44.1 kHz stereo signed
/// 16-bit big-endian samples, converted to a 16-bit little-endian WAV.
fn oma_lpcm_payload_to_wav(payload : Bytes) -> Bytes raise {
  guard payload.length() > 0 && payload.length() % 4 == 0 else {
    fail("restricted: OMA LPCM stream has incomplete sample frames")
  }
  let pcm = Bytes::makei(payload.length(), i => {
    let j = if i % 2 == 1 { i - 1 } else { i + 1 }
    payload[j]
  })
  encode_wav(2, 44100, 16, pcm)
}

///|
/// Decode an OMA ATRAC3 Advanced Lossless (`codec_tag == 34`) payload.
/// Blocks are 24-byte headers (`'B''L''K'`, big-endian size at +4) followed
/// by a 4096-byte base-layer packet; the restricted ATRAC3 decoder runs in
/// `advanced_lossless` mode and returns 1024 samples per channel per block.
fn oma_atrac3al_payload_to_wav(data : Bytes, content_start : Int) -> Bytes raise {
  let decoder = require(
    @audio_decode.Atrac3Decoder::new(2, 4096, b"", advanced_lossless=true),
  )
  let n = data.length()
  let samples : Array[Int32] = []
  let mut cur = content_start
  let mut blocks = 0
  while cur + 24 <= n {
    let tag24 = oma_be24(data, cur)
    if tag24 == 0 {
      break
    }
    // 0x424C4B = 'B' 'L' 'K'
    guard tag24 == 0x424C4B else {
      fail("restricted: invalid ATRAC3AL block marker")
    }
    let pkt_sz = oma_be16(data, cur + 4)
    let payload_pos = cur + 24
    if payload_pos + pkt_sz > n {
      break
    }
    guard pkt_sz > 0 else {
      fail("restricted: OMA ATRAC3AL has an empty audio block")
    }
    let frame = require(
      decoder.decode_frame(data[payload_pos:payload_pos + pkt_sz].to_owned()),
    )
    for i in 0..<1024 {
      for ch in 0..<2 {
        if ch < frame.length() && i < frame[ch].length() {
          samples.push(pm_flt_to_s16(frame[ch][i]))
        }
      }
    }
    blocks += 1
    cur = payload_pos + pkt_sz
  }
  guard blocks > 0 && !samples.is_empty() else {
    fail("restricted: OMA ATRAC3AL has no audio blocks")
  }
  acw_wav_from_samples(samples, 16, 44100, 2)
}

///|
/// Decode an unencrypted Sony OpenMG Audio (`.oma`/`.aa3`) file to signed
/// 16-bit WAV, dispatching on the EA3 codec tag:
/// - `0`: ATRAC3 stereo (same as `oma_atrac3_to_wav`)
/// - `3`: MP3 frames (decoded like a raw MPEG audio stream)
/// - `4`: LPCM, 44.1 kHz stereo signed 16-bit big-endian
/// - `34`: ATRAC3 Advanced Lossless (`BLK` chunks, base layer only)
/// ATRAC3+ (`1`), AAC (`2`) and ATRAC3PAL (`33`) are rejected because the
/// restricted snapshot has no decoder for them.
pub fn oma_to_wav(data : Bytes) -> Bytes raise {
  let header = oma_parse_audio_header(data)
  let n = data.length()
  guard header.content_start < n else {
    fail("restricted: OMA file has no audio payload")
  }
  match header.codec_tag {
    0 => oma_atrac3_to_wav(data)
    3 => mpeg_audio_to_wav(data[header.content_start:n].to_owned())
    4 => oma_lpcm_payload_to_wav(data[header.content_start:n].to_owned())
    34 => oma_atrac3al_payload_to_wav(data, header.content_start)
    1 => fail("restricted: OMA ATRAC3+ decoding is not supported")
    2 => fail("restricted: OMA AAC decoding is not supported")
    33 => fail("restricted: OMA ATRAC3PAL decoding is not supported")
    tag => fail("restricted: unsupported OMA codec tag \{tag}")
  }
}
