///|
/// Common Encryption (CENC) helpers for fragmented MP4: AES-CTR full-sample
/// encryption, encrypted sample entries (`encv`/`enca` + `sinf`), per-fragment
/// `senc`/`saiz`/`saio`, and a minimal ISO CENC `pssh`.

///|
fn fmp4_cenc_tag(data : Bytes, offset : Int32) -> String {
  let chars : Array[Char] = []
  for i in 0..<4 {
    chars.push(data[offset + i].to_char())
  }
  String::from_array(chars[:])
}

///|
fn fmp4_cenc_sinf(original_format : String, kid : Bytes) -> Array[Byte] {
  let frma_body : Array[Byte] = []
  mp4_tag(frma_body, original_format)
  let frma = mp4_box("frma", frma_body)
  let schm_body : Array[Byte] = []
  mp4_tag(schm_body, "cenc")
  mp4_u32(schm_body, 0x00010000U)
  let schm = mp4_full_box("schm", 0, 0, schm_body)
  let tenc_body : Array[Byte] = []
  tenc_body.push(b'\x00') // reserved
  tenc_body.push(b'\x00') // crypt/skip pattern
  tenc_body.push(b'\x01') // is_protected
  tenc_body.push(b'\x10') // per-sample IV size
  for byte in kid {
    tenc_body.push(byte)
  }
  let tenc = mp4_full_box("tenc", 0, 0, tenc_body)
  let schi = mp4_box("schi", tenc)
  mp4_box("sinf", mp4_cat([frma, schm, schi]))
}

///|
fn fmp4_cenc_entry(
  entry : Array[Byte],
  kid : Bytes,
  video : Bool,
) -> Result[Array[Byte], String] {
  if entry.length() < 8 || kid.length() != 16 {
    return Err("EINVAL: invalid CENC sample entry parameters")
  }
  let size = (entry[0].to_int() << 24) |
    (entry[1].to_int() << 16) |
    (entry[2].to_int() << 8) |
    entry[3].to_int()
  if size != entry.length() {
    return Err("EINVAL: invalid CENC sample entry size")
  }
  let original_format = fmp4_cenc_tag(Bytes::from_array(entry[:]), 4)
  let body : Array[Byte] = []
  for i in 8..<entry.length() {
    body.push(entry[i])
  }
  body.append(fmp4_cenc_sinf(original_format, kid))
  let out : Array[Byte] = []
  mp4_u32(out, (8 + body.length()).reinterpret_as_uint())
  mp4_tag(out, if video { "encv" } else { "enca" })
  out.append(body)
  Ok(out)
}

///|
fn fmp4_cenc_pssh() -> Array[Byte] {
  let body : Array[Byte] = []
  for
    byte in b"\x10\x77\xef\xec\xc0\xb2\x4d\x02\xac\xe3\x3c\x1e\x52\xe2\xfb\x4b" {
    body.push(byte)
  }
  mp4_u32(body, 0U) // empty data
  mp4_full_box("pssh", 0, 0, body)
}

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
fn fmp4_cenc_media_segment_signed(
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
