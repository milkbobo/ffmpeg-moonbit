///|
/// White-box tests for the RealMedia RealVideo track wiring (RV10/RV20/RV30/RV40).
let tiny_rm_rv20_b64 = "LlJNRgAAABIAAAAAAAAAAAAFUFJPUAAAADIAAAADDUAAAw1AAAAQAAAAAe0AAAACAAAAyAAAAAAAAAAAAAAAygABAANDT05UAAAAEgAAAAAAAAAAAABNRFBSAAAAdAAAAAAAAw1AAAMNQAAAEAAAAAHtAAAAAAAAAAAAAADIEFRoZSBWaWRlbyBTdHJlYW0UdmlkZW8veC1wbi1yZWFsdmlkZW8AAAAiAAAAIlZJRE9SVjIwACAAGAAKAAAAAAAKAAAAAAAIIBAwAURBVEEAAAQWAAAAAAACAAAAAAAAAykAAAAAAAAAAoGBQxZDFgBDAADYMBeAwFyDAcWAjYGw2SaxodtsJWVCnm6NkXaxzhayg+UgwX31hvg2KeAeZ6iRr6Cg60ZZBgCiSQQ5FpAYEJkkVSA4XyDAHQMBXAwejwGHJAVwMX2g4HADAcAMATgwnmDEBIOZ8gwCKDAY6VvrWIt7QPIgUTAjQp6k7t8n23aV1f3oaYD8EYNBCEMGAOQ5SIB4IIKdsGA2EIeof26l0NhASBoIEv1pxIiyxjkWzqFH0doen2wYCAUIDAE4MJ5gxASDmfIMBzAwFwDAFPUAhcBgOMOOAwQckLcRBui5xmgwIV0N/ghJYUcrDQhaykBQdA/1iNFqMbIEBTEecCQGARQYAnBhPMGICQcz5BgKoGAygYNDBgNIGIHwYvlBfAwEBPsGAyGmO7Gd5L1BVLGp+XcLOb6gZzbLFVWTxzIK8ORDLEgMAfiAiSssDYP2AYDTaDdFlBggUt4kSjYQUQ9xV9AlQcZY7AO4V5NKGWcMtwGAxAYAcBgNYbh7wP2RAregoIWRnGQ4U0QhAZRo4xiBhn+3nRDbs8xUbI9UAdUZhgFMCuBgcwDzYMCIAwf2BIFCDBioMN+jwGD+ioFKBoSyIGAnwYDZBhA0GI9wcwHEMGAJwYTzBiAkHM+QYDLBgMsGA5uCACsEJQDADgMAQIepWEZShSh9GUIEkKBjLGQP5f+qf6+YTAjAwA6DAcg3DQGA4hABTNtDYFekELo3YEBsFSx0Ny0bRsEZEIaEGBCO1vOIKjb3yEoYg956auFLYbgwBcDAmQKBKCGDB/JQwPQYPsHYHR4OioGF/B0sXkWgwHADAboMAQsNBqDADgMBzBrAYEPDfWsLSzEAg9HuhohYLeYChDRBrfKgQjy7OIeVTKwz/3SAGAYQYAnBhPMGICQcz5BgDoGAxQYPt6DD+QIoMX8ECQGA2gYAc0FcHpYzAYDkBgN8N4jR7OoA/BHBgfZF7EkbkjAHmBHkV/WjgVIMBxgrkQMByhwCMHLbKUNm0AcAqRBLGARu4NkAgM4CnBXB12DbLxvUXEaAQ2alnO/bZxi2qMuPAAAAyQAAAAAAZAAAgQFAtkC2AYIBABT0JUuj42m1c8ghU0xHa3ArASyzvMg5Q0XNRbelCdpZGeCngJBGSJimp8cAkGb/3anRanmFQ5IlmWsRasugMhTxKHwMD80vgKHVCgFQBLiod7veRvh8egwwI1k1L0HF/gEAJHvU28qjjVYxNe1AeVj1geKs1vOr7LS2yTSUKeJZeCgA9R4BsdApykHCAh41YrxtEwzGuiwBOi1QBwFT0FL1gqCcuHjXx79kRR0xGsWtrC5GAAAAAAAAAAA="

///|
test "RealMedia container: RV20 video track decodes to yuv420p" {
  let rm = @base64.decode(tiny_rm_rv20_b64) catch {
    _ => fail("invalid RealMedia RV20 fixture base64")
  }
  let (info, frames) = realmedia_video_decode_frames(rm)
  guard info is {
    "format": "rm",
    "codec": "rv20",
    "width": Number(w, ..),
    "height": Number(h, ..),
    "pixel_format": "yuv420p",
    "frame_count": Number(n, ..),
    ..
  } else {
    fail("unexpected RealMedia RV20 info shape")
  }
  assert_eq(w.to_int(), 32)
  assert_eq(h.to_int(), 24)
  assert_eq(n.to_int(), 2)
  assert_eq(frames.length(), 2)
  assert_eq(frames[0].length(), 1152)
  assert_eq(md5_hex(frames[0]), "8c3bf5c6855995c8f76cda185bfa2800")
  assert_eq(md5_hex(frames[1]), "36f92ca029e630cdb21561ac0bcfab9f")
}

///|
test "RealMedia container: video decode rejects malformed inputs" {
  let rm = @base64.decode(tiny_rm_rv20_b64) catch {
    _ => fail("invalid RealMedia RV20 fixture base64")
  }
  let tiny_wav = @base64.decode(
    "UklGRiQAAABXQVZFZm10IBAAAAABAAEAQB8AAIA+AAACABAAAAAAAAAAAABkYXRhAgAAAAAA",
  ) catch {
    _ => fail("invalid WAV fixture base64")
  }
  try realmedia_video_decode_frames(tiny_wav) catch {
    _ => ()
  } noraise {
    _ => fail("expected non-RealMedia rejection")
  }
  try realmedia_video_decode_frames(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected junk RealMedia rejection")
  }
  try realmedia_video_decode_frames(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty RealMedia rejection")
  }
  try realmedia_video_decode_frames(rm[:150].to_owned()) catch {
    _ => ()
  } noraise {
    _ => fail("expected truncated RealMedia header rejection")
  }
  let audio_rm = @base64.decode(tiny_rm_atrac3_b64) catch {
    _ => fail("invalid RealMedia audio fixture base64")
  }
  try realmedia_video_decode_frames(audio_rm) catch {
    _ => ()
  } noraise {
    _ => fail("expected audio-only RealMedia rejection")
  }
  let bad_codec : Array[Byte] = rm.to_array()
  bad_codec[176] = b'R'
  bad_codec[177] = b'V'
  bad_codec[178] = b'9'
  bad_codec[179] = b'9'
  try realmedia_video_decode_frames(Bytes::from_array(bad_codec)) catch {
    _ => ()
  } noraise {
    _ => fail("expected unsupported RealVideo codec rejection")
  }
}
