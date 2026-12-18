// Moved to the restricted image_decode package on 2026-12-08.
///|
/// RoQ audio from FFmpeg 9.0.3 `dpcm.c` and `roqaudioenc.c`.
/// Copyright (c) 2003 The FFmpeg project and (c) 2005 Eric Lasota.
/// This port is LGPL-2.1-or-later.
pub fn decode_roq_dpcm(
  packet : BytesView,
  channels : Int32,
) -> Result[Array[Int32], String] {
  guard channels == 1 || channels == 2 else {
    return Err("roq: expected mono or stereo")
  }
  guard packet.length() >= 8 &&
    packet[0].to_int() == 0x1f + channels &&
    packet[1] == b'\x10' else {
    return Err("roq: invalid audio chunk header")
  }
  let length = packet.length() - 8
  let declared = packet[2].to_uint() |
    (packet[3].to_uint() << 8) |
    (packet[4].to_uint() << 16) |
    (packet[5].to_uint() << 24)
  guard declared == length.reinterpret_as_uint() && length % channels == 0 else {
    return Err("roq: invalid audio chunk length")
  }
  let low = packet[6].to_int()
  let high = packet[7].to_int()
  let predictors : FixedArray[Int32] = if channels == 2 {
    [high << 24 >> 16, low << 24 >> 16]
  } else {
    [((high << 8) | low) << 16 >> 16]
  }
  Ok(
    Array::makei(length, i => {
      let code = packet[i + 8].to_int()
      let magnitude = code & 0x7f
      let delta = magnitude * magnitude
      let channel = i % channels
      let sample = predictors[channel] +
        (if code < 128 { delta } else { -delta })
      let sample = sample.clamp(min=-32768, max=32767)
      predictors[channel] = sample
      sample
    }),
  )
}
