// Header serialization for PCM containers split on 2026-12-09.
// IRCAM follows FFmpeg n9.0.3 libavformat/ircamenc.c (2012 Paul B Mahol).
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
