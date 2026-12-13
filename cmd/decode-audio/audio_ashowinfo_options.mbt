// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_ashowinfo.c, and the packet sizes of the PCM demuxers
// in libavformat/pcm.c, wavdec.c and cafdec.c.
// MoonBit CLI adaptation by the project contributors, 2026-12-13.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
fn pcm_parse_ashowinfo(name : String, options : String) -> PcmEdit raise {
  guard options == "" else {
    fail("decode-audio: \{name} takes no options")
  }
  AShowInfo
}

///|
/// The samples in one frame of a PCM file, as the demuxer packets it:
/// WAV aims at ten packets a second and rounds down to a power of two,
/// CAF cuts at 4096 bytes. `None` for a container without a model.
fn pcm_ashowinfo_frame_samples(
  container : String,
  rate : Int,
  block_align : Int,
) -> Int? {
  match container {
    "wav" => {
      let mut power = 1
      while power * 2 <= rate / 10 {
        power = power * 2
      }
      Some(power)
    }
    "caf" => Some(if block_align > 4096 { 1 } else { 4096 / block_align })
    _ => None
  }
}

///|
fn pcm_parse_replaygain(name : String, options : String) -> PcmEdit raise {
  guard options == "" else {
    fail("decode-audio: \{name} takes no options")
  }
  ReplayGain
}

///|
/// `av_ts2timestr` of a timestamp in samples: `%.*f` with five more
/// decimals than the magnitude has leading zeros, below one, and six
/// elsewhere; then the trailing zeros and point go.
fn pcm_ts_time(pts : Int64, rate : Int) -> String {
  let value = pts.to_double() * (1.0 / rate.to_double())
  let magnitude = value.abs()
  let digits = if magnitude > 0.0 {
    let log = @math.floor(@avu.av_log10(magnitude)).to_int()
    if log < 0 {
      -log + 5
    } else {
      6
    }
  } else {
    6
  }
  let text = pcm_fixed(value, digits)
  let mut end = text.length()
  while end > 1 && text[end - 1] == '0' {
    end -= 1
  }
  while end > 1 && text[end - 1] == '.' {
    end -= 1
  }
  text[:end].to_owned()
}

///|
/// Eight uppercase hex digits, as `%08PRIX32` prints them.
fn pcm_hex8(value : UInt) -> String {
  let digits = "0123456789ABCDEF".to_array()
  let mut text = ""
  let mut shift = 28
  while shift >= 0 {
    text = "\{text}\{digits[((value >> shift) & 0xfU).reinterpret_as_int()].to_string()}"
    shift -= 4
  }
  text
}

///|
test "ashowinfo parses bare and sizes frames as the demuxers do" {
  assert_true(decode_audio_parse_edits("ashowinfo")[:] is [AShowInfo])
  assert_true(decode_audio_parse_edits("replaygain")[:] is [ReplayGain])
  let rejected = try {
    ignore(decode_audio_parse_edits("replaygain=1"))
    false
  } catch {
    _ => true
  }
  assert_true(rejected)
  let invalid = try {
    ignore(decode_audio_parse_edits("ashowinfo=1"))
    false
  } catch {
    _ => true
  }
  assert_true(invalid)
  assert_eq(pcm_ashowinfo_frame_samples("wav", 44100, 2), Some(4096))
  assert_eq(pcm_ashowinfo_frame_samples("wav", 22050, 1), Some(2048))
  assert_eq(pcm_ashowinfo_frame_samples("wav", 64000, 4), Some(4096))
  assert_eq(pcm_ashowinfo_frame_samples("wav", 8, 1), Some(1))
  assert_eq(pcm_ashowinfo_frame_samples("caf", 44100, 8), Some(512))
  assert_eq(pcm_ashowinfo_frame_samples("mp3", 44100, 1), None)
  assert_eq(pcm_hex8(0x098aBcDeU), "098ABCDE")
  // The values the reference prints for frames at 44100 Hz.
  assert_eq(pcm_ts_time(0L, 44100), "0")
  assert_eq(pcm_ts_time(4096L, 44100), "0.0928798")
  assert_eq(pcm_ts_time(45056L, 44100), "1.021678")
  assert_eq(pcm_ts_time(57344L, 44100), "1.300317")
  assert_eq(pcm_ts_time(47L, 44100), "0.00106576")
  assert_eq(pcm_ts_time(57344L, 64000), "0.896")
}
