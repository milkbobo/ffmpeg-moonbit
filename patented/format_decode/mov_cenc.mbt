// CENC sample decryption moved from libavformat (mov.mbt) on 2026-12-09.
// Behavior follows the `cenc_scheme_decrypt` family of FFmpeg 9.0.3
// `libavformat/mov.c`; the box parsers (`sinf`/`schm`/`tenc`/`senc`/
// `saiz`/`saio`) and the track wiring stay in the facade demuxer.
//
// Copyright (c) 2001 Fabrice Bellard and (c) 2009 Baptiste Coudurier.
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
// Distributed WITHOUT ANY WARRANTY.

///|
/// `cenc` (AES-CTR, full sample). */
let schm_cenc : UInt32 = 0x63656E63

///|
/// `cens` (AES-CTR with pattern). */
let schm_cens : UInt32 = 0x63656E73

///|
/// `cbc1` (AES-CBC, full sample). */
let schm_cbc1 : UInt32 = 0x63626331

///|
/// `cbcs` (AES-CBC with pattern). */
let schm_cbcs : UInt32 = 0x63626373

///|
/// `AVSubsampleEncryptionInfo` from libavutil/encryption_info.h. */
pub(all) struct MovSubSample {
  bytes_of_clear : Int32
  bytes_of_protected : Int32
}

///|
/// Per-sample (or default) `AVEncryptionInfo` subset used by the cenc path:
/// a zero-padded 16-byte IV plus the optional subsample map.
pub(all) struct MovEncSample {
  iv : FixedArray[Byte]
  subsamples : Array[MovSubSample]
}

///|
/// `cenc_scheme_decrypt`: AES-CTR over the whole sample or over each protected
/// subrange (the keystream keeps advancing across subranges).
fn cenc_ctr_decrypt(
  key : Bytes,
  iv : FixedArray[Byte],
  subs : Array[MovSubSample],
  out : Array[Byte],
  size : Int32,
) -> Result[Unit, String] {
  let ctx = @libavutil.av_aes_ctr_alloc()
  match @libavutil.av_aes_ctr_init(ctx, key) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  @libavutil.av_aes_ctr_set_full_iv(ctx, Bytes::from_array(iv[:]))
  if subs.length() == 0 {
    let enc = @libavutil.av_aes_ctr_crypt(ctx, Bytes::from_array(out[:]), size)
    for i = 0; i < size; i = i + 1 {
      out[i] = enc[i]
    }
    return Ok(())
  }
  let mut pos = 0
  for i = 0; i < subs.length(); i = i + 1 {
    let clear = subs[i].bytes_of_clear
    let prot = subs[i].bytes_of_protected
    pos = pos + clear
    let enc = @libavutil.av_aes_ctr_crypt(
      ctx,
      Bytes::from_array(out[pos:pos + prot]),
      prot,
    )
    for j = 0; j < prot; j = j + 1 {
      out[pos + j] = enc[j]
    }
    pos = pos + prot
  }
  Ok(())
}

///|
/// `cbc1_scheme_decrypt`: AES-CBC over whole 16-byte blocks, IV chained across
/// subranges via a single running `iv` buffer.
fn cenc_cbc_decrypt(
  key : Bytes,
  iv : FixedArray[Byte],
  subs : Array[MovSubSample],
  out : Array[Byte],
  size : Int32,
) -> Result[Unit, String] {
  let aes = @libavutil.av_aes_alloc()
  match @libavutil.av_aes_init(aes, key, 128, true) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let ivbuf : FixedArray[Byte] = iv.copy()
  if subs.length() == 0 {
    let blocks = size / 16
    let dec = @libavutil.av_aes_crypt(
      aes,
      Bytes::from_array(out[:]),
      blocks,
      Some(ivbuf),
    )
    for i = 0; i < blocks * 16; i = i + 1 {
      out[i] = dec[i]
    }
    return Ok(())
  }
  let mut pos = 0
  for i = 0; i < subs.length(); i = i + 1 {
    let clear = subs[i].bytes_of_clear
    let prot = subs[i].bytes_of_protected
    if prot % 16 != 0 {
      return Err("subsample not a multiple of 16")
    }
    pos = pos + clear
    let blocks = prot / 16
    if blocks > 0 {
      let dec = @libavutil.av_aes_crypt(
        aes,
        Bytes::from_array(out[pos:pos + prot]),
        blocks,
        Some(ivbuf),
      )
      for j = 0; j < blocks * 16; j = j + 1 {
        out[pos + j] = dec[j]
      }
    }
    pos = pos + prot
  }
  Ok(())
}

///|
/// `cens_scheme_decrypt`: AES-CTR with a crypt/skip block pattern. */
fn cens_decrypt(
  key : Bytes,
  iv : FixedArray[Byte],
  subs : Array[MovSubSample],
  cb : UInt32,
  sb : UInt32,
  out : Array[Byte],
  size : Int32,
) -> Result[Unit, String] {
  let ctx = @libavutil.av_aes_ctr_alloc()
  match @libavutil.av_aes_ctr_init(ctx, key) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  @libavutil.av_aes_ctr_set_full_iv(ctx, Bytes::from_array(iv[:]))
  if subs.length() == 0 {
    let enc = @libavutil.av_aes_ctr_crypt(ctx, Bytes::from_array(out[:]), size)
    for i = 0; i < size; i = i + 1 {
      out[i] = enc[i]
    }
    return Ok(())
  }
  if cb == 0 && sb == 0 {
    return Err("pattern missing in cens")
  }
  let cbb = cb.reinterpret_as_int() * 16
  let sbb = sb.reinterpret_as_int() * 16
  let mut pos = 0
  for i = 0; i < subs.length(); i = i + 1 {
    let clear = subs[i].bytes_of_clear
    let prot = subs[i].bytes_of_protected
    pos = pos + clear
    let mut rem = prot
    let mut d = pos
    while rem > 0 {
      if rem < cbb {
        break
      }
      let enc = @libavutil.av_aes_ctr_crypt(
        ctx,
        Bytes::from_array(out[d:d + cbb]),
        cbb,
      )
      for j = 0; j < cbb; j = j + 1 {
        out[d + j] = enc[j]
      }
      d = d + cbb
      rem = rem - cbb
      let sk = if sbb < rem { sbb } else { rem }
      d = d + sk
      rem = rem - sk
    }
    pos = pos + prot
  }
  Ok(())
}

///|
/// `cbcs_scheme_decrypt`: AES-CBC with a crypt/skip block pattern; the IV resets per subsample. */
fn cbcs_decrypt(
  key : Bytes,
  iv : FixedArray[Byte],
  subs : Array[MovSubSample],
  cb : UInt32,
  sb : UInt32,
  out : Array[Byte],
  size : Int32,
) -> Result[Unit, String] {
  let aes = @libavutil.av_aes_alloc()
  match @libavutil.av_aes_init(aes, key, 128, true) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if subs.length() == 0 {
    let ivbuf : FixedArray[Byte] = iv.copy()
    let blocks = size / 16
    let dec = @libavutil.av_aes_crypt(
      aes,
      Bytes::from_array(out[:]),
      blocks,
      Some(ivbuf),
    )
    for i = 0; i < blocks * 16; i = i + 1 {
      out[i] = dec[i]
    }
    return Ok(())
  }
  if cb == 0 && sb == 0 {
    return Err("pattern missing in cbcs")
  }
  let cbb = cb.reinterpret_as_int() * 16
  let sbb = sb.reinterpret_as_int() * 16
  let cblocks = cb.reinterpret_as_int()
  let mut pos = 0
  for i = 0; i < subs.length(); i = i + 1 {
    let clear = subs[i].bytes_of_clear
    let prot = subs[i].bytes_of_protected
    pos = pos + clear
    let ivbuf : FixedArray[Byte] = iv.copy()
    let mut rem = prot
    let mut d = pos
    while rem > 0 {
      if rem < cbb {
        break
      }
      let dec = @libavutil.av_aes_crypt(
        aes,
        Bytes::from_array(out[d:d + cbb]),
        cblocks,
        Some(ivbuf),
      )
      for j = 0; j < cbb; j = j + 1 {
        out[d + j] = dec[j]
      }
      d = d + cbb
      rem = rem - cbb
      let sk = if sbb < rem { sbb } else { rem }
      d = d + sk
      rem = rem - sk
    }
    pos = pos + prot
  }
  Ok(())
}

///|
fn cenc_validate_subsamples(
  subsamples : ArrayView[MovSubSample],
  size : Int32,
) -> Result[Unit, String] {
  if subsamples.is_empty() {
    return Ok(())
  }
  let mut remaining = size.to_int64()
  for sub in subsamples {
    let clear = sub.bytes_of_clear
    // Protected length comes from an unsigned 32-bit MOV field.
    let protected_size = sub.bytes_of_protected.reinterpret_as_uint().to_int64()
    guard clear >= 0 && clear.to_int64() + protected_size <= remaining else {
      return Err("subsample exceeds packet")
    }
    remaining -= clear.to_int64() + protected_size
  }
  if remaining != 0L {
    return Err("leftover packet bytes")
  }
  Ok(())
}

///|
/// `cenc_decrypt`: decrypt one sample's payload. The scheme, pattern, IV and
/// subsample map come from the track's cenc metadata (`sinf`/`schm`/`tenc`/
/// `senc`); `key` is the 16-byte AES-128 content key.
pub fn cenc_decrypt_sample(
  scheme : UInt32,
  crypt_byte_block : UInt32,
  skip_byte_block : UInt32,
  iv : FixedArray[Byte],
  subsamples : Array[MovSubSample],
  key : Bytes,
  payload : Bytes,
) -> Result[Bytes, String] {
  if key.length() != 16 || iv.length() != 16 {
    return Err("EINVAL")
  }
  if crypt_byte_block > 15U || skip_byte_block > 15U {
    return Err("invalid encryption pattern")
  }
  if cenc_validate_subsamples(subsamples[:], payload.length()) is Err(error) {
    return Err(error)
  }
  let out = payload.to_array()
  let size = out.length()
  let res = if scheme == schm_cenc && crypt_byte_block == 0 && skip_byte_block == 0 {
    cenc_ctr_decrypt(key, iv, subsamples, out, size)
  } else if scheme == schm_cbc1 &&
    crypt_byte_block == 0 &&
    skip_byte_block == 0 {
    cenc_cbc_decrypt(key, iv, subsamples, out, size)
  } else if scheme == schm_cens {
    cens_decrypt(key, iv, subsamples, crypt_byte_block, skip_byte_block, out, size)
  } else if scheme == schm_cbcs {
    cbcs_decrypt(key, iv, subsamples, crypt_byte_block, skip_byte_block, out, size)
  } else {
    Err("invalid encryption scheme")
  }
  match res {
    Err(e) => Err(e)
    Ok(_) => Ok(Bytes::from_array(out))
  }
}
