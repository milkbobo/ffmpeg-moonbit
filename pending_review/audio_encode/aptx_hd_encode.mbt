// Moved to pending_review/audio_encode on 2026-12-08.
///|
/// aptX HD encoder (6-byte blocks: 2 channels × 24-bit codewords).
/// Qualcomm open-sourced the aptX HD encoder into AOSP under Apache-2.0 in
/// March 2023 (conditional royalty-free grant); separated physically from
/// `pending_review/audio_decode/aptx_hd.mbt` because aptX HD decoding remains
/// pending review (see `doc/FORMAT_DISTRIBUTION.md` §2 & §4).
///
/// Original FFmpeg code (`libavcodec/aptxenc.c`, Copyright (C) 2017 Aurelien Jacobs)
/// is LGPL-2.1-or-later.

///|
fn aptx_hd_qmf_analyze_pair(
  signals : Array[@shared.AptxFilterSignal],
  coeffs : FixedArray[FixedArray[Int32]],
  first : Int32,
  second : Int32,
) -> (Int32, Int32) {
  @shared.aptx_filter_signal_push(signals[0], second)
  @shared.aptx_filter_signal_push(signals[1], first)
  let a = @shared.aptx_filter_convolution(signals[0], coeffs[0], 23)
  let b = @shared.aptx_filter_convolution(signals[1], coeffs[1], 23)
  (@shared.aptx_clip_intp2(a + b, 23), @shared.aptx_clip_intp2(a - b, 23))
}

///|
fn aptx_hd_quantize_difference(
  quantize : @shared.AptxQuantize,
  difference : Int32,
  dither : Int32,
  factor : Int32,
  tables : @shared.AptxTables,
) -> Unit {
  let magnitude = difference.abs().min(0x7fffff)
  let intervals = tables.intervals
  let scaled = (magnitude >> 4).to_int64() << 24
  let mut index = 0
  for stride = intervals.length() >> 1; stride > 0; stride = stride >> 1 {
    if @shared.aptx_mul64(factor, intervals[index + stride]) <= scaled {
      index += stride
    }
  }
  let square_high = (@shared.aptx_mul64(dither, dither) >> 32).to_int()
  let d = @shared.aptx_clip_intp2(@shared.aptx_rshift32(square_high, 7), 23) -
    (1 << 23)
  let offset = @shared.aptx_rshift64(
    @shared.aptx_mul64(d, tables.encode_factors[index]),
    23,
  ).to_int()
  let lower = intervals[index]
  let upper = intervals[index + 1]
  let mean = (lower + upper) / 2
  let sign = @shared.aptx_signbit(difference)
  let interval = (upper - lower) * (sign | 1)
  let dithered = @shared.aptx_rshift64_clip24(
    @shared.aptx_mul64(dither, interval) +
    (@shared.aptx_clip_intp2(mean + offset, 23).to_int64() << 32),
    32,
  )
  let error = (magnitude.to_int64() << 20) - @shared.aptx_mul64(dithered, factor)
  quantize.error = @shared.aptx_rshift64(error, 23).to_int().abs()
  let (code, alternate) = if error < 0L {
    (index - 1, index)
  } else {
    (index, index - 1)
  }
  quantize.quantized_sample = code ^ sign
  quantize.parity_change = alternate ^ sign
}

///|
fn aptx_hd_encode_channel(
  channel : @shared.AptxChannel,
  pcm : ArrayView[Int32],
  offset : Int32,
) -> Unit {
  let samples = FixedArray::makei(4, i => {
    if offset + i < pcm.length() {
      pcm[offset + i] >> 8
    } else {
      0
    }
  })
  let (low0, high0) = aptx_hd_qmf_analyze_pair(
    channel.outer,
    @shared.aptx_qmf_outer_coeffs,
    samples[0],
    samples[1],
  )
  let (low1, high1) = aptx_hd_qmf_analyze_pair(
    channel.outer,
    @shared.aptx_qmf_outer_coeffs,
    samples[2],
    samples[3],
  )
  let (lf, mlf) = aptx_hd_qmf_analyze_pair(
    channel.inner[0],
    @shared.aptx_qmf_inner_coeffs,
    low0,
    low1,
  )
  let (mhf, hf) = aptx_hd_qmf_analyze_pair(
    channel.inner[1],
    @shared.aptx_qmf_inner_coeffs,
    high0,
    high1,
  )
  let subbands : FixedArray[Int32] = [lf, mlf, mhf, hf]
  @shared.aptx_generate_dither(channel)
  for i in 0..<4 {
    let diff = @shared.aptx_clip_intp2(
      subbands[i] - channel.prediction[i].predicted_sample,
      23,
    )
    aptx_hd_quantize_difference(
      channel.quantize[i],
      diff,
      channel.dither[i],
      channel.invert[i].quantization_factor,
      @pending_shared.aptx_hd_tables(i),
    )
  }
}

///|
fn aptx_hd_insert_sync(
  channels : Array[@shared.AptxChannel],
  sync_index : Int32,
) -> Unit {
  let expected = if sync_index == 7 { 1 } else { 0 }
  if @shared.aptx_stereo_parity(channels) != expected {
    let mut best = channels[1].quantize[1]
    for channel in [channels[1], channels[0]] {
      for i in [1, 2, 0, 3] {
        let candidate = channel.quantize[i]
        if candidate.error < best.error {
          best = candidate
        }
      }
    }
    best.quantized_sample = best.parity_change
  }
}

///|
fn aptx_hd_pack_channel(channel : @shared.AptxChannel) -> Int32 {
  let q = channel.quantize
  let hf = (q[3].quantized_sample & -2) | @shared.aptx_quantized_parity(channel)
  ((hf & 0x1f) << 19) |
  ((q[2].quantized_sample & 0xf) << 15) |
  ((q[1].quantized_sample & 0x3f) << 9) |
  (q[0].quantized_sample & 0x1ff)
}

///|
/// Encode stereo signed 32-bit planar PCM to raw aptX HD (6-byte blocks).
pub fn encode_aptx_hd(
  left : ArrayView[Int32],
  right : ArrayView[Int32],
) -> Result[Bytes, String] {
  guard left.length() == right.length() else {
    return Err("aptx: stereo planes must have the same length")
  }
  let channels = [@shared.aptx_channel_new(), @shared.aptx_channel_new()]
  let out : Array[Byte] = []
  let blocks = left.length() / 4 + (if left.length() % 4 == 0 { 0 } else { 1 })
  for block in 0..<blocks {
    let offset = block * 4
    aptx_hd_encode_channel(channels[0], left, offset)
    aptx_hd_encode_channel(channels[1], right, offset)
    aptx_hd_insert_sync(channels, block & 7)
    for channel in channels {
      @pending_shared.aptx_hd_invert_quantize_and_prediction(channel)
      let codeword = aptx_hd_pack_channel(channel)
      out.push((codeword >> 16).to_byte())
      out.push((codeword >> 8).to_byte())
      out.push(codeword.to_byte())
    }
  }
  Ok(Bytes::from_array(out))
}
