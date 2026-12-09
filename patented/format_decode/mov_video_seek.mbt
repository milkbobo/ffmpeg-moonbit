// AVC and HEVC seek helpers from FFmpeg libavformat/mov.c.
// Copyright (c) 2001 Fabrice Bellard and (c) 2009 Baptiste Coudurier.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
/// Estimate AVC reorder depth over the decode timestamps and composition runs.
pub fn mov_avc_reorder_delay(
  sample_count : Int32,
  dts_at : (Int32) -> Int64,
  offsets : Array[(Int32, Int32)],
) -> Int32 {
  let pts_buf : FixedArray[Int64] = FixedArray::make(
    17,
    -9223372036854775807L - 1L,
  )
  let mut buf_start = 0
  let mut ctts_ind = 0
  let mut ctts_sample = 0
  let mut delay = 0
  let mut ind = 0
  while ind < sample_count && ctts_ind < offsets.length() {
    let mut j = buf_start
    buf_start = (buf_start + 1) % 17
    let (count, offset) = offsets[ctts_ind]
    pts_buf[j] = dts_at(ind) + offset.to_int64()
    let mut swaps = 0
    while j != buf_start {
      let r = if j == 0 { 16 } else { j - 1 }
      if pts_buf[j] >= pts_buf[r] {
        break
      }
      let prev = pts_buf[r]
      pts_buf[r] = pts_buf[j]
      pts_buf[j] = prev
      swaps += 1
      j = r
    }
    delay = delay.max(swaps)
    ctts_sample += 1
    if ctts_sample == count {
      ctts_ind += 1
      ctts_sample = 0
    }
    ind += 1
  }
  delay
}

///|
/// Find the HEVC CRA samples described by the MOV sync sample groups.
pub fn mov_hevc_cra_samples(
  nal_types : Array[UInt32],
  groups : Array[(UInt32, UInt32)],
) -> Array[Int32]? {
  let mut cra_index = 0U
  for i, nal_type in nal_types {
    if nal_type == 21U {
      cra_index = (i + 1).reinterpret_as_uint()
      break
    }
  }
  guard cra_index != 0U else { return None }
  let samples : Array[Int32] = []
  let mut sample_id = 0
  for group in groups {
    let (count, index) = group
    let count = count.reinterpret_as_int()
    if index == cra_index {
      for j in 0..<count {
        samples.push(sample_id + j)
      }
    }
    sample_id += count
  }
  Some(samples)
}

///|
/// Check whether a HEVC open-GOP sample is safe for a seek request.
pub fn mov_hevc_can_seek(
  cra_samples : Array[Int32],
  sample : Int32,
  sample_pts : Int64,
  requested_pts : Int64,
) -> Bool {
  if sample_pts <= requested_pts {
    return true
  }
  for candidate in cra_samples {
    if candidate == sample {
      return false
    }
    if candidate > sample {
      break
    }
  }
  true
}
