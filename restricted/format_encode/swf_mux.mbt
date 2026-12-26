// Moved to the restricted format_encode package on 2026-12-08.
///|
/// Flash SWF audio-only muxer ported from FFmpeg 9.0.3 `libavformat/swfenc.c`.
/// Copyright (c) 2000 Fabrice Bellard
/// Copyright (c) 2003 Tinic Uro
///
/// Writes uncompressed `FWS` (v4 for `swf`, v9 with `FileAttributes` for
/// `avm2`) containing `SoundStreamHead2` + per-packet `SoundStreamBlock` +
/// `ShowFrame` + `End` tags for MP3 audio streams, matching FFmpeg's `swf`
/// muxer wire layout.
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
fn swf_mux_u16le(out : Array[Byte], v : Int32) -> Unit {
  out.push((v & 0xff).to_byte())
  out.push(((v >> 8) & 0xff).to_byte())
}

///|
fn swf_mux_u32le(out : Array[Byte], v : UInt32) -> Unit {
  out.push((v & 0xffU).to_byte())
  out.push(((v >> 8) & 0xffU).to_byte())
  out.push(((v >> 16) & 0xffU).to_byte())
  out.push(((v >> 24) & 0xffU).to_byte())
}

///|
fn swf_mux_max_nbits(cur : Int32, val : Int32) -> Int32 {
  if val == 0 {
    return cur
  }
  let mut v = if val < 0 { -val } else { val }
  let mut n = 1
  while v != 0 {
    n += 1
    v = v >> 1
  }
  if n > cur {
    n
  } else {
    cur
  }
}

///|
fn swf_mux_put_rect(
  out : Array[Byte],
  xmin : Int32,
  xmax : Int32,
  ymin : Int32,
  ymax : Int32,
) -> Unit {
  let mut nbits = 0
  nbits = swf_mux_max_nbits(nbits, xmin)
  nbits = swf_mux_max_nbits(nbits, xmax)
  nbits = swf_mux_max_nbits(nbits, ymin)
  nbits = swf_mux_max_nbits(nbits, ymax)
  let mask = (1 << nbits) - 1
  let mut bit_buf = 0U
  let mut bit_cnt = 0
  let push_bits = fn(val : Int32, n : Int32) -> Unit {
    for i = n - 1; i >= 0; i = i - 1 {
      bit_buf = (bit_buf << 1) | ((val >> i) & 1).reinterpret_as_uint()
      bit_cnt += 1
      if bit_cnt == 8 {
        out.push((bit_buf & 0xffU).to_byte())
        bit_buf = 0U
        bit_cnt = 0
      }
    }
  }
  push_bits(nbits, 5)
  push_bits(xmin & mask, nbits)
  push_bits(xmax & mask, nbits)
  push_bits(ymin & mask, nbits)
  push_bits(ymax & mask, nbits)
  if bit_cnt > 0 {
    out.push(((bit_buf << (8 - bit_cnt)) & 0xffU).to_byte())
  }
}

///|
fn swf_mux_mp3_frame_samples(pkt : Bytes) -> Int32 {
  if pkt.length() >= 4 && pkt[0] == b'\xff' && (pkt[1].to_int() & 0xe0) == 0xe0 {
    let ver = (pkt[1].to_int() >> 3) & 3
    let layer = (pkt[1].to_int() >> 1) & 3
    if layer == 3 {
      return 384
    } else if layer == 2 {
      return 1152
    } else if layer == 1 {
      return if ver == 3 { 1152 } else { 576 }
    }
  }
  1152
}

///|
/// Mux an audio-only MP3 stream into an uncompressed Flash SWF (`FWS`) container,
/// matching FFmpeg 9.0.3 `swfenc.c`.
pub fn av_swf_mux(
  sample_rate : Int32,
  channels : Int32,
  mp3_packets : Array[Bytes],
  frame_durations~ : Array[Int32] = [],
  avm2~ : Bool = false,
) -> Result[Bytes, String] {
  let sr_bits = match sample_rate {
    11025 => 1 << 2
    22050 => 2 << 2
    44100 => 3 << 2
    _ =>
      return Err(
        "swf: unsupported sample rate (choose from 44100, 22050, 11025)",
      )
  }
  if channels != 1 && channels != 2 {
    return Err("swf: only mono or stereo is supported")
  }
  if mp3_packets.is_empty() {
    return Err("swf: no MP3 packets to mux")
  }

  let out : Array[Byte] = Array(capacity=256)
  // Header: "FWS" + version + dummy file size (matches swfenc.c audio-only)
  out.push(b'F')
  out.push(b'W')
  out.push(b'S')
  out.push(if avm2 { (9 : Byte) } else { (4 : Byte) })
  swf_mux_u32le(out, 100U * 1024U * 1024U) // DUMMY_FILE_SIZE

  // Audio-only defaults: 320x200 twips (6400x4000), rate 10 fps, dummy 600s
  swf_mux_put_rect(out, 0, 320 * 20, 0, 200 * 20)
  swf_mux_u16le(out, 10 * 256) // frame rate (8.8 fixed)
  swf_mux_u16le(out, 600 * 10) // DUMMY_DURATION * rate

  if avm2 {
    // TAG_FILEATTRIBUTES (69), length 4, ActionScript v3 bit (1 << 3)
    swf_mux_u16le(out, (69 << 6) | 4)
    swf_mux_u32le(out, 8U)
  }

  // TAG_STREAMHEAD2 (45), length 6
  let mut v = sr_bits | 0x02 // 16-bit playback
  if channels == 2 {
    v = v | 0x01
  }
  swf_mux_u16le(out, (45 << 6) | 6)
  out.push(v.to_byte())
  out.push((v | 0x20).to_byte()) // MP3 compressed
  swf_mux_u16le(out, sample_rate / 10) // avg samples per frame
  swf_mux_u16le(out, 0)

  // Emit each MP3 packet inside TAG_STREAMBLOCK (19 | TAG_LONG) + TAG_SHOWFRAME (1)
  for idx = 0; idx < mp3_packets.length(); idx = idx + 1 {
    let pkt = mp3_packets[idx]
    let samples = if idx < frame_durations.length() && frame_durations[idx] > 0 {
      frame_durations[idx]
    } else {
      swf_mux_mp3_frame_samples(pkt)
    }
    swf_mux_u16le(out, (19 << 6) | 0x3f)
    swf_mux_u32le(out, (pkt.length() + 4).reinterpret_as_uint())
    swf_mux_u16le(out, samples)
    swf_mux_u16le(out, 0) // seek samples
    for b in pkt {
      out.push(b)
    }
    // TAG_SHOWFRAME (1), length 0
    swf_mux_u16le(out, 1 << 6)
  }

  // TAG_END (0), length 0
  swf_mux_u16le(out, 0)

  Ok(Bytes::from_array(out))
}
///|
/// Mux 4-bit Flash ADPCM packets (from `encode_swf_adpcm`, one 4096-sample
/// block per packet) into an audio-only uncompressed Flash SWF (`FWS`).
/// The `SoundStreamHead2` tag advertises ADPCM (format 1) and each
/// `SoundStreamBlock` carries one raw ADPCM packet (no MP3 block header).
pub fn av_swf_mux_adpcm(
  sample_rate : Int32,
  channels : Int32,
  packets : Array[Bytes],
  avm2~ : Bool = false,
) -> Result[Bytes, String] {
  let sr_bits = match sample_rate {
    11025 => 1 << 2
    22050 => 2 << 2
    44100 => 3 << 2
    _ =>
      return Err(
        "swf: unsupported sample rate (choose from 44100, 22050, 11025)",
      )
  }
  if channels != 1 && channels != 2 {
    return Err("swf: only mono or stereo is supported")
  }
  if packets.is_empty() {
    return Err("swf: no ADPCM packets to mux")
  }

  let out : Array[Byte] = Array(capacity=256)
  out.push(b'F')
  out.push(b'W')
  out.push(b'S')
  out.push(if avm2 { (9 : Byte) } else { (4 : Byte) })
  swf_mux_u32le(out, 100U * 1024U * 1024U)
  swf_mux_put_rect(out, 0, 320 * 20, 0, 200 * 20)
  swf_mux_u16le(out, 10 * 256)
  swf_mux_u16le(out, 600 * 10)

  if avm2 {
    swf_mux_u16le(out, (69 << 6) | 4)
    swf_mux_u32le(out, 8U)
  }

  // TAG_STREAMHEAD2 (45), length 6: ADPCM format nibble = 1.
  let mut v = sr_bits | 0x02
  if channels == 2 {
    v = v | 0x01
  }
  swf_mux_u16le(out, (45 << 6) | 6)
  out.push(v.to_byte())
  out.push((v | 0x10).to_byte())
  swf_mux_u16le(out, 4096) // samples per ADPCM block
  swf_mux_u16le(out, 0)

  // TAG_STREAMBLOCK (19 | long): raw ADPCM packet, then TAG_SHOWFRAME.
  for pkt in packets {
    swf_mux_u16le(out, (19 << 6) | 0x3f)
    swf_mux_u32le(out, pkt.length().reinterpret_as_uint())
    for b in pkt {
      out.push(b)
    }
    swf_mux_u16le(out, 1 << 6)
  }
  swf_mux_u16le(out, 0)

  Ok(Bytes::from_array(out))
}
