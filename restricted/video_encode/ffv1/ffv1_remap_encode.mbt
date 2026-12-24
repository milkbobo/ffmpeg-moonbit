/// FFV1 v4 floating-point remap. The FFmpeg 9.0.3
/// libavcodec/ffv1enc.c remap format is by Michael Niedermayer
/// <michaelni@gmx.at>, Copyright (c) 2003-2016, LGPL-2.1-or-later.
/// Distributed without warranty. See LICENSE.md.

///|
/// Write an exact sparse histogram. Multiplier zero selects unit spacing.
/// This handles 32-bit IEEE payloads without scanning the entire value range.
fn write_remap_histogram(
  coder : @dec.RangeCoder,
  values : Array[UInt],
  limit : Int64,
) -> Unit {
  let header = FixedArray::make(@dec.CONTEXT_SIZE, 128)
  @dec.put_symbol(coder, header, 0, 0, false)
  let states = FixedArray::make(@dec.CONTEXT_SIZE * 2, 128)
  let mut position = 0L
  let mut index = 0
  let mut consecutive = false
  while position <= limit {
    if consecutive {
      let start = index
      while index < values.length() && values[index].to_int64() == position {
        index += 1
        position += 1L
      }
      @dec.put_symbol(coder, states, @dec.CONTEXT_SIZE, index - start, false)
      position += 1L
      consecutive = index > start
    } else {
      let next = if index < values.length() { values[index].to_int64() } else { limit + 1L }
      let gap = next - position
      @dec.put_symbol(coder, states, 0, gap.to_int(), false)
      position = next + 1L
      index += 1
      consecutive = gap == 0L
    }
  }
}

///|
fn Ffv1Encoder::write_float_maps(
  self : Ffv1Encoder,
  slice : EncSlice,
  picture : Ffv1Picture,
  x : Int,
  y : Int,
  width : Int,
  height : Int,
) -> (Array[FixedArray[Int]], FixedArray[Int]) {
  let planes : Array[FixedArray[Int]] = []
  let counts = FixedArray::make(4, 1)
  let limit = (1L << self.bits_per_raw_sample) - 1L
  let mask = limit.to_int().reinterpret_as_uint()
  let base_planes = if self.colorspace == 0 { 1 } else { 3 }
  for p in 0..<(base_planes + (if self.transparency { 1 } else { 0 })) {
    let source = picture.planes[p]
    let samples = FixedArray::makei(width * height, fn(i) {
      source[(y + i / width) * self.width + x + i % width].reinterpret_as_uint() & mask
    })
    let indices : Map[UInt, Int] = {}
    let values : Array[UInt] = []
    for sample in samples {
      if !indices.contains(sample) {
        indices[sample] = 0
        values.push(sample)
      }
    }
    values.sort()
    for index, sample in values {
      indices[sample] = index
    }
    write_remap_histogram(slice.rac, values, limit)
    planes.push(FixedArray::makei(samples.length(), fn(i) { indices[samples[i]] }))
    counts[p] = values.length()
  }
  (planes, counts)
}
