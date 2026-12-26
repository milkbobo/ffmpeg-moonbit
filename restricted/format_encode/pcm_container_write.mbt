// Header serialization for PCM containers split on 2026-12-09.
// IRCAM follows FFmpeg n9.0.3 libavformat/ircamenc.c (2012 Paul B Mahol).
// Copyright (c) 2012 Paul B Mahol
// Copyright (c) 2009 Daniel Verkamp <daniel@drv.nu>
// Copyright (c) 2008 robs@users.sourceforge.net
// SoX follows libavformat/soxenc.c (2009 Daniel Verkamp), based on libSoX
// sox-fmt.c (2008 robs@users.sourceforge.net).
// SPHERE uses the fields in libavformat/nistspheredec.c (2012 Paul B Mahol).
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
pub fn ircam_write_header(
  out : Array[Byte],
  rate : Float,
  channels : Int32,
  tag : Int64,
) -> Unit {
  wav_mux_u32(out, 0x0001A364U)
  wav_mux_u32(out, rate.reinterpret_as_uint())
  wav_mux_u32(out, channels.reinterpret_as_uint())
  wav_mux_u32(out, tag.to_int().reinterpret_as_uint())
  for _ in 16..<@format_shared.ircam_header_size {
    out.push(0)
  }
}

///|
pub fn sox_write_header(
  out : Array[Byte],
  samples : Int64,
  sample_rate : Int32,
  channels : Int32,
  big_endian : Bool,
) -> Unit {
  wav_mux_tag(out, if big_endian { "XoS." } else { ".SoX" })
  wav_mux_w32(out, 28U, big_endian)
  let bits = sample_rate.to_double().reinterpret_as_uint64()
  if big_endian {
    caf_mux_u64be(out, samples.reinterpret_as_uint64())
    caf_mux_u64be(out, bits)
  } else {
    wav_mux_u64(out, samples)
    wav_mux_u64(out, bits.reinterpret_as_int64())
  }
  wav_mux_w32(out, channels.reinterpret_as_uint(), big_endian)
  wav_mux_w32(out, 0U, big_endian)
}

///|
pub fn sphere_write_header(
  out : Array[Byte],
  channels : Int32,
  frames : Int32,
  sample_rate : Int32,
  width : Int32,
  order~ : String,
  name~ : String,
) -> Unit {
  let header = "NIST_1A\n   1024\nchannel_count -i \{channels}\nsample_count -i \{frames}\nsample_rate -i \{sample_rate}\nsample_n_bytes -i \{width}\nsample_sig_bits -i \{width * 8}\nsample_byte_format -s\{order.length()} \{order}\nsample_coding -s\{name.length()} \{name}\nend_head\n"
  wav_mux_tag(out, header)
  for _ in header.length()..<1024 {
    out.push(b' ')
  }
}

///|
fn pcm_file_bytes(header : Array[Byte], payload : BytesView) -> Bytes {
  let prefix = header.length()
  Bytes::makei(prefix + payload.length(), i => {
    if i < prefix {
      header[i]
    } else {
      payload[i - prefix]
    }
  })
}

///|
/// Return the IRCAM tag and sample width for a little-endian output codec.
pub fn ircam_pcm_encoding(codec : String) -> (Int64, Int32)? {
  for (tag, little, _, width) in @format_shared.ircam_codecs {
    if codec == little {
      return Some((tag, width))
    }
  }
  None
}

///|
/// Wrap interleaved PCM or G.711 bytes in a little-endian IRCAM file.
pub fn ircam_write_pcm(
  payload : BytesView,
  sample_rate : Int32,
  channels : Int32,
  codec~ : String = "pcm_s16le",
) -> Result[Bytes, String] {
  guard ircam_pcm_encoding(codec) is Some((tag, width)) else {
    return Err("IRCAM export: " + codec)
  }
  let header_size = @format_shared.ircam_header_size
  let rate = Float::from_int(sample_rate)
  guard rate >= 1.0F &&
    rate.to_double() <= 2147483647.0 &&
    channels >= 1 &&
    channels <= 512 else {
    return Err("ircam: invalid sample rate or channel count")
  }
  guard payload.length() <= 0x7fffffff - header_size else {
    return Err("ircam: PCM exceeds output buffer limit")
  }
  guard payload.length() % (channels * width) == 0 else {
    return Err("ircam: partial PCM sample frame")
  }
  let out : Array[Byte] = Array(capacity=header_size)
  ircam_write_header(out, rate, channels, tag)
  Ok(pcm_file_bytes(out, payload))
}

///|
/// Wrap interleaved signed 32-bit PCM bytes in a native SoX file.
/// The payload must already use the requested byte order.
pub fn sox_write_pcm(
  payload : BytesView,
  sample_rate : Int32,
  channels : Int32,
  big_endian~ : Bool = false,
) -> Result[Bytes, String] {
  guard sample_rate > 0 &&
    channels >= 1 &&
    channels <= 65535 &&
    payload.length() > 0 else {
    return Err("sox: invalid stream parameters or no audio samples")
  }
  guard payload.length() <= 0x7fffffff - 32 else {
    return Err("sox: PCM exceeds output buffer limit")
  }
  guard payload.length() % (channels * 4) == 0 else {
    return Err("sox: partial PCM sample frame")
  }
  let out : Array[Byte] = Array(capacity=32)
  sox_write_header(
    out,
    (payload.length() / 4).to_int64(),
    sample_rate,
    channels,
    big_endian,
  )
  Ok(pcm_file_bytes(out, payload))
}

///|
/// Return the SPHERE coding name, byte order and sample width.
pub fn sphere_pcm_encoding(codec : String) -> (String, String, Int32, Bool)? {
  for (little, name, order, width, big) in @format_shared.sphere_encodings {
    if codec == little || codec == big {
      let be = codec != little
      return Some((name, if be { "10" } else { order }, width, be))
    }
  }
  None
}

///|
/// Wrap interleaved signed PCM or G.711 bytes in a NIST SPHERE file.
pub fn sphere_write_pcm(
  payload : BytesView,
  sample_rate : Int32,
  channels : Int32,
  codec~ : String = "pcm_s16le",
) -> Result[Bytes, String] {
  guard sphere_pcm_encoding(codec) is Some((name, order, width, _)) else {
    return Err("SPHERE export: " + codec)
  }
  guard channels > 0 && channels <= 512 && sample_rate > 0 else {
    return Err("sphere: invalid stream parameters")
  }
  guard payload.length() <= 0x7fffffff - 1024 else {
    return Err("sphere: PCM exceeds output buffer limit")
  }
  let align = channels * width
  guard payload.length() % align == 0 else {
    return Err("sphere: partial PCM sample frame")
  }
  let out : Array[Byte] = Array(capacity=1024)
  sphere_write_header(
    out,
    channels,
    payload.length() / align,
    sample_rate,
    width,
    order~,
    name~,
  )
  Ok(pcm_file_bytes(out, payload))
}
