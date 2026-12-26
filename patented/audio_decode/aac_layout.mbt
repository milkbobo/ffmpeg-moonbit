///|
/// `skip_data_stream_element`, with the instance tag already consumed.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
fn aac_skip_data_element(gb : BitReader) -> Result[Unit, String] {
  if gb.bits_left() < 9 {
    return Err("data_stream_element overruns the frame")
  }
  let align = gb.read1() != 0
  let mut count = gb.read(8).reinterpret_as_int()
  if count == 255 {
    if gb.bits_left() < 8 {
      return Err("data_stream_element overruns the frame")
    }
    count = count + gb.read(8).reinterpret_as_int()
  }
  if align {
    gb.skip((0 - gb.count()) & 7)
  }
  if gb.bits_left() < 8 * count {
    return Err("data_stream_element overruns the frame")
  }
  gb.skip(8 * count)
  Ok(())
}
