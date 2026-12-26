// Moved to the restricted audio_decode package on 2026-12-08.
///|
/// Frame parameters and LMS synthesis for QOA, following FFmpeg qoadec.c.
/// Upstream libavcodec/qoadec.c carries no copyright line (LGPL-2.1-or-later only).
/// LGPL-2.1-or-later.
pub struct QoaHeader {
  channels : Int32
  sample_rate : Int32
  samples : Int32
  frame_bytes : Int32
}

///|
fn qoa_u16(data : BytesView, pos : Int32) -> Int32 {
  (data[pos].to_int() << 8) | data[pos + 1].to_int()
}

///|
/// Read a QOA frame header and check that its declared size fits the LMS
/// state and all slices. The caller checks that the payload is present.
///
/// ```mbt check
/// test {
///   assert_true(@audio_decode.parse_qoa_header(b""[:]) is Err(_))
/// }
/// ```
pub fn parse_qoa_header(data : BytesView) -> Result[QoaHeader, String] {
  if data.length() < 8 {
    return Err("qoa: truncated frame header")
  }
  let channels = data[0].to_int()
  let sample_rate = (data[1].to_int() << 16) | qoa_u16(data, 2)
  let samples = qoa_u16(data, 4)
  let frame_bytes = qoa_u16(data, 6)
  if channels == 0 || sample_rate == 0 || samples == 0 {
    return Err("qoa: invalid frame parameters")
  }
  let required = 8 + channels * (16 + 8 * ((samples + 19) / 20))
  if frame_bytes < required {
    return Err("qoa: frame size too small for slices")
  }
  Ok({ channels, sample_rate, samples, frame_bytes, })
}

///|
/// Decode a self-contained QOA frame to interleaved signed 16-bit PCM.
///
/// ```mbt check
/// test {
///   assert_true(@audio_decode.decode_qoa_frame(b"") is Err(_))
/// }
/// ```
pub fn decode_qoa_frame(
  data : Bytes,
) -> Result[(QoaHeader, Array[Int32]), String] {
  let src = data[:]
  let h = match parse_qoa_header(src) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if data.length() != h.frame_bytes {
    return Err("qoa: incorrect packet size")
  }
  let history = FixedArray::makei(h.channels * 4, i => {
    qoa_u16(src, 8 + i / 4 * 16 + i % 4 * 2) << 16 >> 16
  })
  let weights = FixedArray::makei(h.channels * 4, i => {
    qoa_u16(src, 16 + i / 4 * 16 + i % 4 * 2) << 16 >> 16
  })
  let pcm = Array::make(h.samples * h.channels, 0)
  let slices = (h.samples + 19) / 20
  let mut pos = 8 + h.channels * 16
  for slice_index in 0..<slices {
    let start = slice_index * 20
    let end = (start + 20).min(h.samples)
    for ch in 0..<h.channels {
      let mut slice = 0UL
      for byte in data[pos:pos + 8] {
        slice = (slice << 8) | byte.to_uint().to_uint64()
      }
      pos += 8
      let scale = (slice >> 60).to_int() * 4
      let base = ch * 4
      for i in start..<end {
        let prediction = qoa_predict(history, weights, base)
        let code = ((slice >> 57) & 7UL).to_int()
        let magnitude = qoa_dequant[scale + (code >> 1)]
        let residual = if (code & 1) == 0 { magnitude } else { -magnitude }
        let sample = clip_int16(prediction + residual)
        pcm[i * h.channels + ch] = sample
        slice = slice << 3
        qoa_update(history, weights, base, sample, residual)
      }
    }
  }
  Ok((h, pcm))
}
