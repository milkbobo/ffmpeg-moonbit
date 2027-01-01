// Tests of the 4-bit WAVE ADPCM probe facts: the header fields of
// `ff_get_wav_header` / `wav_read_header`, the packet framing of
// `wav_read_packet` with `get_audio_frame_duration`, and the decoder frames
// of `get_nb_samples`.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.

///|
fn adpcm_test_wav(
  tag : Int32,
  channels : Int32,
  rate : Int32,
  block_align : Int32,
  byte_rate : Int32,
  bits : Int32,
  extra : Bytes,
  fact : Int32?,
  data_size : Int32,
  data_byte : Byte,
) -> Bytes {
  let u16 = fn(buf : Array[Byte], v : Int32) -> Unit {
    buf.push((v & 0xFF).to_byte())
    buf.push(((v >> 8) & 0xFF).to_byte())
  }
  let u32 = fn(buf : Array[Byte], v : Int32) -> Unit {
    u16(buf, v & 0xFFFF)
    u16(buf, (v >> 16) & 0xFFFF)
  }
  let tag4 = fn(buf : Array[Byte], text : String) -> Unit {
    for c in text {
      buf.push(c.to_int().to_byte())
    }
  }
  let out : Array[Byte] = []
  tag4(out, "RIFF")
  u32(out, 0)
  tag4(out, "WAVE")
  tag4(out, "fmt ")
  u32(out, 18 + extra.length())
  u16(out, tag)
  u16(out, channels)
  u32(out, rate)
  u32(out, byte_rate)
  u16(out, block_align)
  u16(out, bits)
  u16(out, extra.length())
  for b in extra {
    out.push(b)
  }
  match fact {
    Some(samples) => {
      tag4(out, "fact")
      u32(out, 4)
      u32(out, samples)
    }
    None => ()
  }
  tag4(out, "data")
  u32(out, data_size)
  for _ in 0..<data_size {
    out.push(data_byte)
  }
  Bytes::from_array(out)
}

///|
test "ADPCM WAV: header facts of the four codecs" {
  let ms = adpcm_test_wav(
    0x0002,
    1,
    44100,
    1024,
    22179,
    4,
    Bytes::make(32, b'\x00'),
    Some(44100),
    22528,
    b'\x00',
  )
  guard probe_adpcm_wav_info(ms) is Some(info) else {
    fail("MS ADPCM WAV not recognised")
  }
  assert_eq(info.codec, "adpcm_ms")
  assert_eq(info.sample_rate, 44100)
  assert_eq(info.channels, 1)
  assert_eq(info.block_align, 1024)
  assert_eq(info.bits, 4)
  assert_eq(info.bit_rate, 177432L)
  assert_eq(info.extradata_size, 32)
  assert_eq(info.data_at, 90)
  assert_eq(info.data_size, 22528)
  assert_eq(info.sample_count, 44100L)
  assert_eq(probe_adpcm_wav_sample_fmt(info.codec), "s16")
  // stereo restates the same average bit rate
  let ms_st = adpcm_test_wav(
    0x0002,
    2,
    44100,
    1024,
    44622,
    4,
    Bytes::make(32, b'\x00'),
    Some(44100),
    45056,
    b'\x00',
  )
  guard probe_adpcm_wav_info(ms_st) is Some(st) else {
    fail("stereo MS ADPCM WAV not recognised")
  }
  assert_eq(st.bit_rate, 356976L)
  assert_eq(st.sample_count, 44100L) // the count is not divided by channels
  // IMA WAV: planar 16-bit samples, 2 extradata bytes (block samples)
  let ima = adpcm_test_wav(
    0x0011,
    1,
    44100,
    1024,
    22125,
    4,
    Bytes::make(2, b'\x00'),
    Some(44100),
    22528,
    b'\x00',
  )
  guard probe_adpcm_wav_info(ima) is Some(ima_info) else {
    fail("IMA WAV not recognised")
  }
  assert_eq(ima_info.codec, "adpcm_ima_wav")
  assert_eq(probe_adpcm_wav_sample_fmt(ima_info.codec), "s16p")
  assert_eq(ima_info.extradata_size, 2)
  assert_eq(ima_info.bit_rate, 177000L)
  assert_eq(ima_info.sample_count, 44100L)
  // Yamaha: the exact bits per sample restate the count from the payload
  // even when the fact chunk gives one
  let yamaha = adpcm_test_wav(
    0x0020,
    1,
    44100,
    1024,
    16000,
    4,
    b"",
    Some(44100),
    22528,
    b'\x00',
  )
  guard probe_adpcm_wav_info(yamaha) is Some(ya) else {
    fail("Yamaha ADPCM WAV not recognised")
  }
  assert_eq(ya.codec, "adpcm_yamaha")
  assert_eq(ya.bit_rate, 128000L)
  assert_eq(ya.sample_count, 45056L)
  assert_eq(ya.extradata_size, 0)
  // Shockwave Flash: an odd block align of 2051 keeps the fact count
  let swf = adpcm_test_wav(
    0x5346,
    1,
    44100,
    2051,
    16000,
    4,
    b"",
    Some(44100),
    22561,
    b'\x00',
  )
  guard probe_adpcm_wav_info(swf) is Some(sw) else {
    fail("SWF ADPCM WAV not recognised")
  }
  assert_eq(sw.codec, "adpcm_swf")
  assert_eq(sw.bit_rate, 128000L)
  assert_eq(sw.sample_count, 44100L)
  // tags this probe does not read, and non-WAVE inputs
  let other = adpcm_test_wav(
    0x1234,
    1,
    8000,
    256,
    4000,
    4,
    b"",
    Some(1000),
    2048,
    b'\x00',
  )
  assert_eq(probe_adpcm_wav_info(other), None)
  assert_eq(probe_adpcm_wav_info(b"RIFFxxxxWAVEjunk"), None)
  assert_eq(probe_adpcm_wav_info(b""), None)
}

///|
test "ADPCM WAV: envelope of an MS ADPCM WAV" {
  let ms = adpcm_test_wav(
    0x0002,
    1,
    44100,
    1024,
    22179,
    4,
    Bytes::make(32, b'\x00'),
    Some(44100),
    2048,
    b'\x00',
  )
  guard probe_media(ms) is Some(env) else {
    fail("probe_media rejected an MS ADPCM WAV")
  }
  let text = env.stringify()
  assert_true(text.contains("\"codec_name\":\"adpcm_ms\""))
  assert_true(text.contains("\"format_name\":\"wav\""))
  assert_true(text.contains("\"sample_rate\":44100"))
  assert_true(text.contains("\"channels\":1"))
  assert_true(text.contains("\"duration\":1"))
}

///|
test "ADPCM WAV: packet durations and decoder frames" {
  // MS mono, block align 1024: (1024 - 6) * 2 = 2036 samples per block,
  // 2 +(1024 - 7) * 2 = 2036 samples of packet duration per block
  assert_eq(
    probe_adpcm_wav_packet_duration("adpcm_ms", 2048, 1024, 1, 4),
    4072L,
  )
  assert_eq(probe_adpcm_wav_packet_duration("adpcm_ms", 2048, 256, 1, 4), 4000L)
  // MS stereo, block align 1024: (1024 - 12) samples per block
  assert_eq(
    probe_adpcm_wav_packet_duration("adpcm_ms", 4096, 1024, 2, 4),
    4048L,
  )
  let zeros = Bytes::make(4096, b'\x00')
  assert_eq(
    probe_adpcm_wav_frame("adpcm_ms", zeros, 0, 2048, 1024, 1, 4),
    (1024, 2036),
  )
  assert_eq(
    probe_adpcm_wav_frame("adpcm_ms", zeros, 0, 4096, 1024, 2, 4),
    (1024, 1012),
  )
  assert_eq(
    probe_adpcm_wav_frame("adpcm_ms", zeros, 0, 256, 256, 1, 4),
    (256, 500),
  )
  // IMA WAV mono: 1 + (1024 - 4) / 4 * 8 = 2041 samples per block
  assert_eq(
    probe_adpcm_wav_packet_duration("adpcm_ima_wav", 2048, 1024, 1, 4),
    4082L,
  )
  assert_eq(
    probe_adpcm_wav_frame("adpcm_ima_wav", zeros, 0, 2048, 1024, 1, 4),
    (1024, 2041),
  )
  // Yamaha: the early 4-bit formula, one frame over the whole packet
  assert_eq(
    probe_adpcm_wav_packet_duration("adpcm_yamaha", 2048, 1024, 1, 4),
    4096L,
  )
  assert_eq(
    probe_adpcm_wav_frame("adpcm_yamaha", zeros, 0, 2048, 1024, 1, 4),
    (2048, 4096),
  )
  // SWF: no packet duration; the sample count comes from the block header
  assert_eq(probe_adpcm_wav_packet_duration("adpcm_swf", 2051, 2051, 1, 4), 0L)
  let swf = Bytes::make(2051, b'\x80') // nbits = 2 + 2 = 4
  assert_eq(
    probe_adpcm_wav_frame("adpcm_swf", swf, 0, 2051, 2051, 1, 4),
    (2051, 4096),
  )
  let swf2 = Bytes::make(2051, b'\x00') // nbits = 2
  assert_eq(
    probe_adpcm_wav_frame("adpcm_swf", swf2, 0, 2051, 2051, 1, 4),
    (2051, 8183),
  )
}

///|
test "ADPCM WAV: packet index cuts by the default packet size" {
  // MS mono: 2048-byte packets (two blocks), each 4072 samples long
  let ms = adpcm_test_wav(
    0x0002,
    1,
    44100,
    1024,
    22179,
    4,
    Bytes::make(32, b'\x00'),
    Some(44100),
    6144,
    b'\x00',
  )
  guard probe_packets(ms) is Some(index) else {
    fail("MS ADPCM WAV has no packet index")
  }
  assert_eq(index.packets.length(), 3)
  assert_eq(index.bit_rates, [177432L])
  assert_eq(index.extradata_sizes, [32])
  let first = index.packets[0]
  assert_eq(first.size, 2048)
  assert_eq(first.pts, 0L)
  assert_eq(first.duration, 4072L)
  assert_eq(first.pos, 90L)
  let second = index.packets[1]
  assert_eq(second.pts, 4072L)
  assert_eq(second.dts, 4072L)
  assert_eq(second.pos, 90L + 2048L)
  // Yamaha: 2048-byte packets of 4096 samples
  let yamaha = adpcm_test_wav(
    0x0020,
    1,
    44100,
    1024,
    16000,
    4,
    b"",
    Some(44100),
    4096,
    b'\x00',
  )
  guard probe_packets(yamaha) is Some(ya) else {
    fail("Yamaha ADPCM WAV has no packet index")
  }
  assert_eq(ya.packets.length(), 2)
  assert_eq(ya.packets[0].duration, 4096L)
  assert_eq(ya.packets[1].pts, 4096L)
  // SWF: 2051-byte packets with no timestamps at all
  let swf = adpcm_test_wav(
    0x5346,
    1,
    44100,
    2051,
    16000,
    4,
    b"",
    Some(44100),
    4102,
    b'\x80',
  )
  guard probe_packets(swf) is Some(sw) else {
    fail("SWF ADPCM WAV has no packet index")
  }
  assert_eq(sw.packets.length(), 2)
  assert_eq(sw.packets[0].size, 2051)
  assert_eq(sw.packets[0].pts, PROBE_NOPTS)
  assert_eq(sw.packets[0].duration, PROBE_NOPTS)
  assert_eq(sw.bit_rates, [128000L])
  assert_eq(sw.extradata_sizes, [0])
}
