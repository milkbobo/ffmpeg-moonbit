// Moved to patented/format_shared on 2026-12-08.
// Copyright (c) 2012, Luca Barbato
// Copyright (c) 2017 Akamai Technologies, Inc.
///|
/// A byte range on a segment/map (`EXT-X-BYTERANGE`); `offset` is -1 when the
/// tag omitted it (meaning "follow the previous range"). */
pub(all) struct HlsByteRange {
  length : Int64
  offset : Int64
}


///|
/// Encrypt one AES-128-CBC HLS segment with PKCS#7 padding, matching the
/// FFmpeg `crypto` protocol that `hlsenc.c` connects to the segment muxer.
///|
/// `offset < 0` means "start after the previous sub-range" for segment tags;
/// `EXT-X-MAP` treats it as 0, like FFmpeg's zero-initialized init section.
pub fn HlsByteRange::new(length : Int64, offset~ : Int64 = -1L) -> HlsByteRange {
  { length, offset, }
}


///|
pub fn hls_encrypt_aes128(
  key : Bytes,
  iv : Bytes,
  data : Bytes,
) -> Result[Bytes, String] {
  if key.length() != 16 {
    return Err("hls: AES-128 key must be 16 bytes")
  }
  if iv.length() != 16 {
    return Err("hls: IV must be 16 bytes")
  }
  let pad = 16 - data.length() % 16
  let padded : Array[Byte] = []
  for b in data {
    padded.push(b)
  }
  for _ in 0..<pad {
    padded.push(pad.to_byte())
  }
  let aes = @libavutil.av_aes_alloc()
  match @libavutil.av_aes_init(aes, key, 128, false) {
    Ok(_) => ()
    Err(e) => return Err("hls: AES init failed: \{e}")
  }
  let chain : FixedArray[Byte] = FixedArray::make(16, b'\x00')
  for i in 0..<16 {
    chain[i] = iv[i]
  }
  let payload = Bytes::from_array(padded)
  Ok(@libavutil.av_aes_crypt(aes, payload, payload.length() / 16, Some(chain)))
}

///|
/// Build the implicit IV from `EXT-X-MEDIA-SEQUENCE` (big-endian 128-bit). */
pub fn hls_iv_from_sequence(sequence : Int64) -> Bytes {
  let iv : Array[Byte] = []
  for _ in 0..<8 {
    iv.push(b'\x00')
  }
  for i in 0..<8 {
    iv.push(((sequence >> (56 - 8 * i)) & 0xFFL).to_int().to_byte())
  }
  Bytes::from_array(iv[:])
}

