///|
/// Common Blu-ray LPCM pieces of the MoonBit port.
/// FFmpeg libavcodec `pcm-bluray.c` and `pcm-blurayenc.c` are
/// LGPL-2.1-or-later; this port keeps the same license, distributed
/// without warranty. See LICENSE.md.
/// Copyright (c) 2009, 2013 Christian Schmidt
/// Moved to the restricted common package on 2026-12-08.

///|
pub let bluray_lpcm_channels : FixedArray[Int32] = [
  0, 1, 0, 2, 3, 3, 4, 4, 5, 6, 7, 8,
]

///|
pub let bluray_lpcm_masks : FixedArray[UInt32] = [
  0U, 0x4U, 0U, 0x3U, 0x7U, 0x103U, 0x107U, 0x603U, 0x607U, 0x60fU, 0x637U, 0x63fU,
]

///|
pub let bluray_lpcm_order_51 : FixedArray[Int32] = [0, 1, 2, 5, 3, 4]

///|
pub let bluray_lpcm_order_70 : FixedArray[Int32] = [0, 1, 2, 4, 5, 3, 6]

///|
pub let bluray_lpcm_order_71 : FixedArray[Int32] = [0, 1, 2, 7, 4, 5, 3, 6]

///|
/// The file slot of `channel` in a picture layout.
pub fn bluray_lpcm_slot(layout : Int32, channel : Int32) -> Int32 {
  match layout {
    9 => bluray_lpcm_order_51[channel]
    10 => bluray_lpcm_order_70[channel]
    11 => bluray_lpcm_order_71[channel]
    _ => channel
  }
}
