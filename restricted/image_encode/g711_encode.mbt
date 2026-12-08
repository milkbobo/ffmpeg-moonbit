// Moved to the restricted image_encode package on 2026-12-08.

///|
/// `build_xlaw_table`: FFmpeg's 16384-entry linear→A/µ-law conversion table.
fn g711_build_xlaw_table(mask : Int32, alaw : Bool) -> FixedArray[Byte] {
  let table = FixedArray::make(16384, b'\x00')
  let mut j = 1
  table[8192] = mask.to_byte()
  for i = 0; i < 127; i = i + 1 {
    let v1 = if alaw {
      @image_decode.g711_alaw_to_linear(i ^ mask)
    } else {
      @image_decode.g711_ulaw_to_linear(i ^ mask)
    }
    let v2 = if alaw {
      @image_decode.g711_alaw_to_linear((i + 1) ^ mask)
    } else {
      @image_decode.g711_ulaw_to_linear((i + 1) ^ mask)
    }
    let v = (v1 + v2 + 4) >> 3
    while j < v {
      table[8192 - j] = (i ^ (mask ^ 0x80)).to_byte()
      table[8192 + j] = (i ^ mask).to_byte()
      j = j + 1
    }
  }
  while j < 8192 {
    table[8192 - j] = (127 ^ (mask ^ 0x80)).to_byte()
    table[8192 + j] = (127 ^ mask).to_byte()
    j = j + 1
  }
  table[0] = table[1]
  table
}

///|
/// Encode signed 16-bit samples to A-law (`linear_to_alaw`).
pub fn pcm_alaw_encode(samples : ArrayView[Int32]) -> Bytes {
  let table = g711_build_xlaw_table(0xd5, true)
  let out : Array[Byte] = []
  for sample in samples {
    let v = if sample < -32768 {
      -32768
    } else if sample > 32767 {
      32767
    } else {
      sample
    }
    out.push(table[(v + 32768) >> 2])
  }
  Bytes::from_array(out)
}

///|
/// Encode signed 16-bit samples to µ-law (`linear_to_ulaw`).
pub fn pcm_mulaw_encode(samples : ArrayView[Int32]) -> Bytes {
  let table = g711_build_xlaw_table(0xff, false)
  let out : Array[Byte] = []
  for sample in samples {
    let v = if sample < -32768 {
      -32768
    } else if sample > 32767 {
      32767
    } else {
      sample
    }
    out.push(table[(v + 32768) >> 2])
  }
  Bytes::from_array(out)
}
