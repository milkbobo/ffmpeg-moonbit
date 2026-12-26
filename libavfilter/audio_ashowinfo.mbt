// Adapted from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_ashowinfo.c,
// libavutil/adler32.c and libavutil/channel_layout.c.
// Copyright (c) 2011 Stefano Sabatini
// Copyright (C) 1995 Mark Adler
// Copyright (c) 2006 Michael Niedermayer <michaelni@gmx.at>
// MoonBit port by the project contributors, 2026-12-13.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
/// The sample format of the filter's input link, as its bytes are
/// checksummed.
pub(all) enum AshowInfoFormat {
  U8
  S16
  S32
  S64
  Flt
  Dbl
}

///|
pub(all) struct AshowInfoFrame {
  pts : Int64
  nb_samples : Int
  checksum : UInt
  plane_checksums : Array[UInt]
}

///|
pub fn AshowInfoFormat::bytes(self : AshowInfoFormat) -> Int {
  match self {
    U8 => 1
    S16 => 2
    S32 | Flt => 4
    S64 | Dbl => 8
  }
}

///|
pub fn AshowInfoFormat::name(self : AshowInfoFormat, planar : Bool) -> String {
  let base = match self {
    U8 => "u8"
    S16 => "s16"
    S32 => "s32"
    S64 => "s64"
    Flt => "flt"
    Dbl => "dbl"
  }
  if planar { "\{base}p" } else { base }
}

///|
/// One sample in the little-endian bytes of `format`.
fn ashowinfo_encode(
  out : Array[Byte],
  value : Double,
  format : AshowInfoFormat,
) -> Unit {
  let (count, low, high) : (Int, UInt64, UInt64) = match format {
    U8 =>
      (1, (astats_llrint(value * 128.0) + 128L).reinterpret_as_uint64(), 0UL)
    S16 =>
      (2, astats_llrint(value * 32768.0).reinterpret_as_uint64(), 0UL)
    S32 =>
      (4, astats_llrint(value * 2147483648.0).reinterpret_as_uint64(), 0UL)
    S64 => {
      let raw = astats_llrint(value * 9223372036854775808.0).reinterpret_as_uint64()
      (8, raw & 0xffffffffUL, raw >> 32)
    }
    Flt => {
      let bits = Float::from_double(value).reinterpret_as_int().reinterpret_as_uint()
      (4, bits.to_uint64(), 0UL)
    }
    Dbl => {
      let bits = value.reinterpret_as_uint64()
      (8, bits & 0xffffffffUL, bits >> 32)
    }
  }
  let words = [low, high]
  for i in 0..<count {
    let byte = (words[i / 4] >> (8 * (i % 4))) & 0xffUL
    out.push(byte.to_byte())
  }
}

///|
/// The zlib checksum of `data`, starting from `crc`.
pub fn av_adler32(crc : UInt, data : ArrayView[Byte]) -> UInt {
  let mut s1 = crc & 0xffffU
  let mut s2 = (crc >> 16) & 0xffffU
  let mut i = 0
  while i < data.length() {
    // Summing this many bytes cannot pass 2^32.
    let end = if data.length() - i < 5552 { data.length() } else { i + 5552 }
    while i < end {
      s1 += data[i].to_uint()
      s2 += s1
      i += 1
    }
    s1 = s1 % 65521U
    s2 = s2 % 65521U
  }
  (s2 << 16) | s1
}

///|
/// The frames `ashowinfo` describes in `samples`, normalized planes of
/// one signal, split every `frame_samples` samples; the last one is
/// shorter. Each plane is checksummed in the bytes of `format`, and
/// the frame checksum is theirs joined in order.
pub fn audio_ashowinfo(
  samples : Array[Array[Double]],
  format : AshowInfoFormat,
  planar~ : Bool,
  frame_samples~ : Int,
) -> Array[AshowInfoFrame] {
  let frames = []
  let total = if samples.length() > 0 { samples[0].length() } else { 0 }
  let bytes : Array[Byte] = []
  let mut start = 0
  while start < total {
    let count = if total - start < frame_samples { total - start } else { frame_samples }
    let end = start + count
    let plane_checksums = []
    let mut checksum = 0U
    let planes = if planar { samples.length() } else { 1 }
    for plane in 0..<planes {
      bytes.clear()
      if planar {
        for value in samples[plane][start:end] {
          ashowinfo_encode(bytes, value, format)
        }
      } else {
        for n in start..<end {
          for channel in samples {
            ashowinfo_encode(bytes, channel[n], format)
          }
        }
      }
      let sum = av_adler32(0U, bytes)
      plane_checksums.push(sum)
      checksum = if plane == 0 { sum } else { av_adler32(checksum, bytes) }
    }
    frames.push({ pts: start.to_int64(), nb_samples: count, checksum, plane_checksums })
    start = end
  }
  frames
}

///|
/// `av_channel_layout_describe` of a native mask: its name when it
/// has one, the mask in hex otherwise. The command line fills the
/// default layout in for a file without a mask.
pub fn av_channel_layout_describe(mask : UInt32, channels : Int) -> String {
  let mask = if mask == 0U { av_channel_layout_default(channels) } else { mask }
  let table : Array[(UInt32, String)] = [
    (0x3U, "stereo"), (0x7U, "3.0"), (0xbU, "2.1"), (0xfU, "3.1"),
    (0x33U, "quad"), (0x37U, "5.0"), (0x3fU, "5.1"), (0x103U, "3.0(back)"),
    (0x107U, "4.0"), (0x137U, "hexagonal"), (0x13fU, "6.1(back)"),
    (0x1c7U, "7.0(front)"), (0x1cfU, "6.1(front)"), (0x603U, "quad(side)"),
    (0x607U, "5.0(side)"), (0x60fU, "5.1(side)"), (0x6ffU, "7.1(wide-side)"),
    (0x707U, "6.0"), (0x70fU, "6.1"), (0x737U, "7.0"), (0x73fU, "octagonal"),
    (0xffU, "7.1(wide)"), (0x63fU, "7.1"),
  ]
  if mask == 0x4U {
    return "mono"
  }
  if mask == 0U {
    return if channels == 1 { "1 channel" } else { "\{channels} channels" }
  }
  for (bits, name) in table {
    if bits == mask {
      return name
    }
  }
  let digits = "0123456789ABCDEF".to_array()
  let mut text = ""
  let mut value = mask
  while value != 0U {
    text = digits[(value & 0xfU).reinterpret_as_int()].to_string() + text
    value = value >> 4
  }
  "0x\{text}"
}

///|
test "adler32 matches the zlib values" {
  // The empty input leaves the initial value; "Wikipedia" is the
  // worked example of the Adler-32 article.
  assert_eq(av_adler32(1U, []), 1U)
  let text = "Wikipedia".to_array().map(ch => ch.to_int().to_byte())
  assert_eq(av_adler32(1U, text), 0x11E60398U)
}

///|
test "ashowinfo checksums frames in the link format" {
  let frames = audio_ashowinfo(
    [[0.5, -0.5, 0.25, 0.0]],
    S16,
    planar=false,
    frame_samples=3,
  )
  assert_eq(frames.length(), 2)
  assert_eq(frames[0].pts, 0L)
  assert_eq(frames[0].nb_samples, 3)
  assert_eq(frames[1].pts, 3L)
  assert_eq(frames[1].nb_samples, 1)
  // 16384, -16384 and 8192 as little-endian 16-bit PCM.
  let plane : Array[Byte] = [0x00, 0x40, 0x00, 0xc0, 0x00, 0x20]
  assert_eq(frames[0].checksum, av_adler32(0U, plane))
  let zero : Array[Byte] = [0x00, 0x00]
  assert_eq(frames[1].checksum, av_adler32(0U, zero))
}

///|
test "channel layouts are named as upstream describes them" {
  assert_eq(av_channel_layout_describe(0x3U, 2), "stereo")
  assert_eq(av_channel_layout_describe(0x3fU, 6), "5.1")
  assert_eq(av_channel_layout_describe(0x70fU, 7), "6.1")
  assert_eq(av_channel_layout_describe(0xffU, 8), "7.1(wide)")
  assert_eq(av_channel_layout_describe(0x5U, 2), "0x5")
  // Without a mask the default layout of the count stands in.
  assert_eq(av_channel_layout_describe(0U, 3), "2.1")
  assert_eq(av_channel_layout_describe(0U, 9), "9 channels")
}
