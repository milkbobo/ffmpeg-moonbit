// Shared IRCAM, NIST SPHERE and DFPWM container fields split on 2026-12-09.
// Based on FFmpeg n9.0.3 libavformat/ircam.c and nistspheredec.c (Paul B Mahol,
// copyright (c) 2012), and riff.c (copyright (c) 2000 Fabrice Bellard).
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
/// Berkeley/IRCAM/CARL Sound Format from FFmpeg 9.0.3 ircam*.c.
/// Copyright (c) 2012 Paul B Mahol. LGPL-2.1-or-later.
pub let ircam_codecs : FixedArray[(Int64, String, String, Int32)] = [
  (0x00001L, "pcm_s8", "pcm_s8", 1),
  (0x00002L, "pcm_s16le", "pcm_s16be", 2),
  (0x00003L, "pcm_s24le", "pcm_s24be", 3),
  (0x00004L, "pcm_f32le", "pcm_f32be", 4),
  (0x00008L, "pcm_f64le", "pcm_f64be", 8),
  (0x10001L, "pcm_alaw", "pcm_alaw", 1),
  (0x20001L, "pcm_mulaw", "pcm_mulaw", 1),
  (0x40004L, "pcm_s32le", "pcm_s32be", 4),
]

///|
pub let ircam_header_size = 1024

///|
/// NIST SPHERE fields from FFmpeg 9.0.3 nistspheredec.c.
/// Copyright (c) 2012 Paul B Mahol. LGPL-2.1-or-later.
pub let sphere_magic : Bytes = b"NIST_1A\n"

///|
pub let sphere_encodings : FixedArray[(String, String, String, Int32, String)] = [
  ("pcm_s8", "pcm", "1", 1, "pcm_s8"),
  ("pcm_s16le", "pcm", "01", 2, "pcm_s16be"),
  ("pcm_s24le", "pcm", "01", 3, "pcm_s24be"),
  ("pcm_s32le", "pcm", "01", 4, "pcm_s32be"),
  ("pcm_alaw", "alaw", "1", 1, "pcm_alaw"),
  ("pcm_mulaw", "ulaw", "1", 1, "pcm_mulaw"),
]

///|
/// Copy bytes up to the first NUL (the C string view `av_stristr` sees). */
pub fn probe_ascii(buf : Bytes) -> String {
  let chars : Array[Char] = []
  for i in 0..<buf.length() {
    let c = buf[i].to_int()
    if c == 0 {
      break
    }
    chars.push(c.unsafe_to_char())
  }
  String::from_array(chars)
}

///|
pub let wav_dfpwm_guid : Bytes = b"\x3a\xc1\xfa\x38\x81\x1d\x43\x61\xa4\x0d\xce\x53\xca\x60\x7c\xd1"
