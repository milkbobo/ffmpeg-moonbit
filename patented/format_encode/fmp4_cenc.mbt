// CENC media segment writing moved from libavformat on 2026-12-09.
// Box layout based on FFmpeg n9.0.3 libavformat/movenccenc.c.
// Copyright (c) 2015 Eran Kornblau <erankor at gmail dot com>.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
/// Common Encryption (CENC) helpers for fragmented MP4 media segments:
/// AES-CTR full-sample encryption and per-fragment `senc`/`saiz`/`saio`.

///|
fn fmp4_cenc_iv(track_id : Int32, sample_index : Int32) -> Bytes {
  let iv : Array[Byte] = []
  for i in 0..<4 {
    iv.push(((track_id >> (24 - 8 * i)) & 0xFF).to_byte())
  }
  for _ in 0..<4 {
    iv.push(b'\x00')
  }
  let sample_index = sample_index.to_int64()
  for i in 0..<8 {
    iv.push(((sample_index >> (56 - 8 * i)) & 0xFFL).to_int().to_byte())
  }
  Bytes::from_array(iv[:])
}

///|
fn fmp4_cenc_encrypt_sample(
  key : Bytes,
  iv : Bytes,
  data : Bytes,
) -> Result[Bytes, String] {
  if key.length() != 16 || iv.length() != 16 {
    return Err("EINVAL: invalid CENC key or IV")
  }
  let ctx = @libavutil.av_aes_ctr_alloc()
  match @libavutil.av_aes_ctr_init(ctx, key) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  @libavutil.av_aes_ctr_set_full_iv(ctx, iv)
  Ok(@libavutil.av_aes_ctr_crypt(ctx, data, data.length()))
}

///|
fn fmp4_cenc_senc(ivs : Array[Bytes]) -> Array[Byte] {
  let body : Array[Byte] = []
  mp4_u32(body, ivs.length().reinterpret_as_uint())
  for iv in ivs {
    for byte in iv {
      body.push(byte)
    }
  }
  mp4_full_box("senc", 0, 0, body)
}

///|
fn fmp4_cenc_saiz(sample_count : Int32) -> Array[Byte] {
  let body : Array[Byte] = []
  body.push(b'\x10')
  mp4_u32(body, sample_count.reinterpret_as_uint())
  mp4_full_box("saiz", 0, 0, body)
}

///|
fn fmp4_cenc_saio(offset : Int64) -> Array[Byte] {
  if offset >= 0L && offset <= 0xFFFFFFFFL {
    let body : Array[Byte] = []
    mp4_u32(body, 1U)
    mp4_u32(body, offset.to_int().reinterpret_as_uint())
    mp4_full_box("saio", 0, 0, body)
  } else {
    let body : Array[Byte] = []
    mp4_u32(body, 1U)
    fmp4_u64(body, offset)
    mp4_full_box("saio", 1, 0, body)
  }
}

///|
fn fmp4_cenc_find_tag(data : Array[Byte], tag : String) -> Int32? {
  let bytes = @utf8.encode(tag)
  if bytes.length() == 0 || data.length() < bytes.length() {
    return None
  }
  for i in 0..<=(data.length() - bytes.length()) {
    let mut found = true
    for j in 0..<bytes.length() {
      if data[i + j] != bytes[j] {
        found = false
      }
    }
    if found {
      return Some(i)
    }
  }
  None
}

///|
fn fmp4_cenc_media_segment_impl(
  track_id : Int32,
  sequence_number : Int32,
  base_decode_time : Int64,
  samples : Array[Fmp4Sample],
  key : Bytes,
  sample_offset : Int32,
  iv_track_id : Int32,
  allow_negative : Bool,
) -> Result[Bytes, String] {
  if track_id <= 0 ||
    sequence_number < 0 ||
    sample_offset < 0 ||
    iv_track_id <= 0 ||
    (!allow_negative && base_decode_time < 0L) ||
    key.length() != 16 {
    return Err("EINVAL: invalid CENC fMP4 media segment parameters")
  }
  if samples.length() == 0 {
    return Err("EINVAL: empty CENC fMP4 media segment")
  }
  let encrypted : Array[Fmp4Sample] = []
  let ivs : Array[Bytes] = []
  for i, sample in samples {
    if sample.data.length() == 0 || sample.duration <= 0 {
      return Err("EINVAL: empty CENC fMP4 sample or duration")
    }
    let iv = fmp4_cenc_iv(iv_track_id, sample_offset + i)
    let data = match fmp4_cenc_encrypt_sample(key, iv, sample.data) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    ivs.push(iv)
    encrypted.push(
      fmp4_sample(data, sample.duration, sample.keyframe, cts=sample.cts),
    )
  }
  let senc = fmp4_cenc_senc(ivs)
  let saiz = fmp4_cenc_saiz(samples.length())
  let mfhd = fmp4_mfhd(sequence_number)
  let build_traf = fn(
    data_offset : UInt32,
    saio_offset : Int64,
  ) -> Array[Byte] {
    fmp4_traf(track_id, base_decode_time, encrypted, data_offset, extra=[
      senc,
      fmp4_cenc_saio(saio_offset),
      saiz,
    ])
  }
  let traf_ph = build_traf(0U, 0L)
  let moof_ph = mp4_box("moof", mp4_cat([mfhd, traf_ph]))
  let senc_pos = match fmp4_cenc_find_tag(moof_ph, "senc") {
    Some(v) => v
    None => return Err("EINVAL: missing CENC senc box")
  }
  let saio_offset = senc_pos.to_int64() + 12L
  let data_offset = (moof_ph.length() + 8).reinterpret_as_uint()
  let moof = mp4_box(
    "moof",
    mp4_cat([mfhd, build_traf(data_offset, saio_offset)]),
  )
  Ok(
    Bytes::from_array(
      mp4_cat([fmp4_styp(), moof, mp4_box("mdat", fmp4_payload(encrypted))]),
    ),
  )
}

///|
/// Build a CENC-encrypted fMP4 media segment with per-sample AES-CTR IVs.
pub fn fmp4_cenc_media_segment(
  track_id : Int32,
  sequence_number : Int32,
  base_decode_time : Int64,
  samples : Array[Fmp4Sample],
  key : Bytes,
  sample_offset~ : Int32 = 0,
  iv_track_id~ : Int32 = 0,
) -> Result[Bytes, String] {
  fmp4_cenc_media_segment_impl(
    track_id,
    sequence_number,
    base_decode_time,
    samples,
    key,
    sample_offset,
    if iv_track_id == 0 {
      track_id
    } else {
      iv_track_id
    },
    false,
  )
}

///|
/// Signed-DTS variant used by DASH for negative source decode timestamps.
pub fn fmp4_cenc_media_segment_signed(
  track_id : Int32,
  sequence_number : Int32,
  base_decode_time : Int64,
  samples : Array[Fmp4Sample],
  key : Bytes,
  sample_offset : Int32,
  iv_track_id : Int32,
) -> Result[Bytes, String] {
  fmp4_cenc_media_segment_impl(
    track_id, sequence_number, base_decode_time, samples, key, sample_offset, iv_track_id,
    true,
  )
}
