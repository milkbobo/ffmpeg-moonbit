// Moved to the restricted shared package on 2026-12-08.
///|
/// SBC / mSBC header, CRC-8 and bit-allocation primitives shared by both
/// decoder and encoder, ported from FFmpeg 9.0.3 `libavcodec/sbc.c`
/// (LGPL-2.1-or-later).
/// Copyright (C) 2017 Aurelien Jacobs <aurel@gnuage.org>
/// Copyright (C) 2012-2013 Intel Corporation
/// Copyright (C) 2008-2010 Nokia Corporation
/// Copyright (C) 2004-2010 Marcel Holtmann <marcel@holtmann.org>
/// Copyright (C) 2004-2005 Henryk Ploetz <henryk@ploetzli.ch>
/// Copyright (C) 2005-2008 Brad Midgley <bmidgley@xmission.com>
pub(all) struct SbcHeader {
  sample_rate : Int32
  channels : Int32
  subbands : Int32
  blocks : Int32
  frame_bytes : Int32
  msbc : Bool
  frequency_index : Int32
  mode : Int32
  snr : Bool
  bitpool : Int32
}

///|
pub fn sbc_header_crc(data : BytesView, protected_bits : Int32) -> Int32 {
  let mut crc = 0x0f
  for i in 8..<(32 + protected_bits) {
    // The CRC byte itself is excluded.
    if i >= 24 && i < 32 {
      continue
    }
    let bit = (data[i >> 3].to_int() >> (7 - (i & 7))) & 1
    let top = (crc >> 7) ^ bit
    crc = ((crc << 1) & 255) ^ (top * 0x1d)
  }
  crc
}

///|
let sbc_loudness_offsets4 : FixedArray[Int32] = [
  -1, 0, 0, 0, -2, 0, 0, 1, -2, 0, 0, 1, -2, 0, 0, 1,
]

///|
let sbc_loudness_offsets8 : FixedArray[Int32] = [
  -2, 0, 0, 0, 0, 0, 0, 1, -3, 0, 0, 0, 0, 0, 1, 2, -4, 0, 0, 0, 0, 0, 1, 2, -4,
  0, 0, 0, 0, 0, 1, 2,
]

///|
fn sbc_allocate_pool(
  needs : FixedArray[Int32],
  pool : Int32,
) -> FixedArray[Int32] {
  let mut slice = needs.fold(init=0, (max, need) => max.max(need)) + 1
  let mut used = 0
  let mut pending = 0
  for ;; {
    slice -= 1
    used += pending
    pending = 0
    for need in needs {
      let delta = need - slice
      if delta == 1 {
        pending += 2
      } else if delta > 1 && delta < 16 {
        pending += 1
      }
    }
    if used + pending >= pool {
      break
    }
  }
  if used + pending == pool {
    used += pending
    slice -= 1
  }
  let bits = FixedArray::makei(needs.length(), i => {
    let delta = needs[i] - slice
    if delta < 2 {
      0
    } else {
      delta.min(16)
    }
  })
  for i in 0..<bits.length() {
    if used >= pool {
      break
    }
    if bits[i] >= 2 && bits[i] < 16 {
      bits[i] += 1
      used += 1
    } else if needs[i] == slice + 1 && pool - used >= 2 {
      bits[i] = 2
      used += 2
    }
  }
  for i in 0..<bits.length() {
    if used >= pool {
      break
    }
    if bits[i] < 16 {
      bits[i] += 1
      used += 1
    }
  }
  bits
}

///|
pub fn sbc_allocate_bits(
  h : SbcHeader,
  scale : FixedArray[Int32],
) -> FixedArray[Int32] {
  let bands = h.subbands
  let offsets = if bands == 4 {
    sbc_loudness_offsets4
  } else {
    sbc_loudness_offsets8
  }
  let needs = FixedArray::makei(scale.length(), i => {
    let factor = scale[i]
    if h.snr {
      factor
    } else if factor == 0 {
      -5
    } else {
      let loudness = factor - offsets[h.frequency_index * bands + i % bands]
      if loudness > 0 {
        loudness / 2
      } else {
        loudness
      }
    }
  })
  let widths = FixedArray::make(scale.length(), 0)
  if h.mode < 2 {
    for ch in 0..<h.channels {
      let pool = sbc_allocate_pool(
        FixedArray::makei(bands, sb => needs[ch * bands + sb]),
        h.bitpool,
      )
      for sb in 0..<bands {
        widths[ch * bands + sb] = pool[sb]
      }
    }
  } else {
    let pool = sbc_allocate_pool(
      FixedArray::makei(needs.length(), i => needs[i % 2 * bands + i / 2]),
      h.bitpool,
    )
    for i in 0..<pool.length() {
      widths[i % 2 * bands + i / 2] = pool[i]
    }
  }
  widths
}
