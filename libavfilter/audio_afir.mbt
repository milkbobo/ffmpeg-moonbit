// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavfilter/af_afir.c and
// libavfilter/afir_template.c.
// Copyright (c) 2017 Paul B Mahol
// MoonBit port by the project contributors, 2026-12-15: partitioned-block
// convolution with the reference's real DFT (`AvTxFloat` on float planes,
// `AvTxDouble` on double planes), in the C operation order. One impulse
// response is applied, as the CLI has one side input. The complex
// multiply-accumulate of the float path is the reference's AVX2 FMA3
// kernel (`af_afir.asm`).
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR THE PURPOSE.

///|
#derive(Eq, Debug)
pub(all) enum AFirFormat {
  AFirMono
  AFirInput
}

///|
priv struct AFirLaneF {
  coeff : Array[Float]
  blockout : Array[Float]
  tempin : Array[Float]
  tempout : Array[Float]
  buffer : Array[Float]
  input : Array[Float]
  output : Array[Float]
  sumin : Array[Float]
  sumout : Array[Float]
  ctx : @libavutil.AvTxFloat
  tx : @libavutil.AvTxFloat
  itx : @libavutil.AvTxFloat
  mut output_offset : Int32
  mut part_index : Int32
}

///|
priv struct AFirLaneD {
  coeff : Array[Double]
  blockout : Array[Double]
  tempin : Array[Double]
  tempout : Array[Double]
  buffer : Array[Double]
  input : Array[Double]
  output : Array[Double]
  sumin : Array[Double]
  sumout : Array[Double]
  ctx : @libavutil.AvTxDouble
  tx : @libavutil.AvTxDouble
  itx : @libavutil.AvTxDouble
  mut output_offset : Int32
  mut part_index : Int32
}

///|
priv struct AFirSegment {
  nb_partitions : Int32
  part_size : Int32
  block_size : Int32
  fft_length : Int32
  coeff_size : Int32
  input_size : Int32
  input_offset : Int32
  lanes_f : Array[AFirLaneF]
  lanes_d : Array[AFirLaneD]
}

///|
priv struct AFirStateF {
  segments : Array[AFirSegment]
  min_part_size : Int32
  dry_gain : Float
  wet_gain : Float
}

///|
priv struct AFirStateD {
  segments : Array[AFirSegment]
  min_part_size : Int32
  dry_gain : Double
  wet_gain : Double
}

///|
/// The alignments of `av_cpu_max_align()` on the reference host; they only
/// space the buffers.
let afir_align : Int32 = 32

///|
fn afir_align_up(value : Int32, align : Int32) -> Int32 {
  (value + align - 1) / align * align
}

///|
fn afir_log2(value : Int32) -> Int32 {
  let mut log = 0
  let mut v = value
  while v > 1 {
    log += 1
    v = v / 2
  }
  log
}

///|
fn afir_new_segment(
  nb_channels : Int32,
  offset : Int32,
  nb_partitions : Int32,
  part_size : Int32,
  min_part_size : Int32,
  single : Bool,
) -> AFirSegment {
  let fft_length = (part_size + 1) * 2
  let coeff_size = afir_align_up(part_size + 1, afir_align)
  let block_size0 = coeff_size * 2
  let block_size = if block_size0 > afir_align_up(fft_length, afir_align) {
    block_size0
  } else {
    afir_align_up(fft_length, afir_align)
  }
  let lanes_f = if single {
    Array::makei(nb_channels, _ => {
      // 1 / sqrt(2 * part_size), once for each direction.
      let scale = Float::from_double(1.0) /
        (Float::from_double(2.0) * Float::from_int(part_size)).sqrt()
      (
        {
          coeff: Array::make(
            nb_partitions * coeff_size * 2,
            Float::from_double(0.0),
          ),
          blockout: Array::make(
            block_size * nb_partitions,
            Float::from_double(0.0),
          ),
          tempin: Array::make(block_size, Float::from_double(0.0)),
          tempout: Array::make(block_size, Float::from_double(0.0)),
          buffer: Array::make(part_size, Float::from_double(0.0)),
          input: Array::make(offset + min_part_size, Float::from_double(0.0)),
          output: Array::make(part_size * 5, Float::from_double(0.0)),
          sumin: Array::make(fft_length, Float::from_double(0.0)),
          sumout: Array::make(fft_length, Float::from_double(0.0)),
          ctx: @libavutil.AvTxFloat::init(
            kind=AvTxRDFT,
            inv=false,
            len=2 * part_size,
            scale=Float::from_double(1.0),
          ).unwrap(),
          tx: @libavutil.AvTxFloat::init(
            kind=AvTxRDFT,
            inv=false,
            len=2 * part_size,
            scale~,
          ).unwrap(),
          itx: @libavutil.AvTxFloat::init(
            kind=AvTxRDFT,
            inv=true,
            len=2 * part_size,
            scale~,
          ).unwrap(),
          output_offset: 0,
          part_index: 0,
        } : AFirLaneF)
    })
  } else {
    []
  }
  let lanes_d = if single {
    []
  } else {
    Array::makei(nb_channels, _ => {
      let scale = 1.0 / (2.0 * part_size.to_double()).sqrt()
      (
        {
          coeff: Array::make(nb_partitions * coeff_size * 2, 0.0),
          blockout: Array::make(block_size * nb_partitions, 0.0),
          tempin: Array::make(block_size, 0.0),
          tempout: Array::make(block_size, 0.0),
          buffer: Array::make(part_size, 0.0),
          input: Array::make(offset + min_part_size, 0.0),
          output: Array::make(part_size * 5, 0.0),
          sumin: Array::make(fft_length, 0.0),
          sumout: Array::make(fft_length, 0.0),
          ctx: @libavutil.AvTxDouble::init(
            kind=AvTxDoubleRDFT,
            inv=false,
            len=2 * part_size,
            scale=1.0,
          ).unwrap(),
          tx: @libavutil.AvTxDouble::init(
            kind=AvTxDoubleRDFT,
            inv=false,
            len=2 * part_size,
            scale~,
          ).unwrap(),
          itx: @libavutil.AvTxDouble::init(
            kind=AvTxDoubleRDFT,
            inv=true,
            len=2 * part_size,
            scale~,
          ).unwrap(),
          output_offset: 0,
          part_index: 0,
        } : AFirLaneD)
    })
  }
  {
    nb_partitions,
    part_size,
    block_size,
    fft_length,
    coeff_size,
    input_size: offset + min_part_size,
    input_offset: offset,
    lanes_f,
    lanes_d,
  }
}

///|
/// The float values of a plane, narrowed once.
fn afir_narrow(plane : Array[Double]) -> Array[Float] {
  plane.map(Float::from_double)
}

///|
/// `convert_channel` of the float path.
fn afir_convert_channel_f(
  segment : AFirSegment,
  lane : AFirLaneF,
  coeff_partition : Int32,
  time : Array[Float],
  nb_taps : Int32,
) -> Unit {
  let remaining = nb_taps -
    (segment.input_offset + coeff_partition * segment.part_size)
  let size = if remaining >= segment.part_size {
    segment.part_size
  } else {
    remaining
  }
  let part_size = segment.part_size
  for i in size..<segment.block_size {
    lane.tempin[i] = Float::from_double(0.0)
  }
  for i in 0..<size {
    lane.tempin[i] = time[segment.input_offset + coeff_partition * part_size + i]
  }
  lane.ctx.run(lane.tempout, lane.tempin)
  let coffset = coeff_partition * segment.coeff_size * 2
  for i in 0..<(segment.coeff_size * 2) {
    lane.coeff[coffset + i] = lane.tempout[i]
  }
}

///|
/// `convert_channel` of the double path.
fn afir_convert_channel_d(
  segment : AFirSegment,
  lane : AFirLaneD,
  coeff_partition : Int32,
  time : Array[Double],
  nb_taps : Int32,
) -> Unit {
  let remaining = nb_taps -
    (segment.input_offset + coeff_partition * segment.part_size)
  let size = if remaining >= segment.part_size {
    segment.part_size
  } else {
    remaining
  }
  let part_size = segment.part_size
  for i in size..<segment.block_size {
    lane.tempin[i] = 0.0
  }
  for i in 0..<size {
    lane.tempin[i] = time[segment.input_offset + coeff_partition * part_size + i]
  }
  lane.ctx.run(lane.tempout, lane.tempin)
  let coffset = coeff_partition * segment.coeff_size * 2
  for i in 0..<(segment.coeff_size * 2) {
    lane.coeff[coffset + i] = lane.tempout[i]
  }
}

///|
/// `fir_fadd` of the float path: the vector and the scalar loops agree.
fn afir_fadd_f(
  dst : Array[Float],
  doff : Int32,
  src : Array[Float],
  soff : Int32,
  n : Int32,
) -> Unit {
  for i in 0..<n {
    dst[doff + i] = dst[doff + i] + src[soff + i]
  }
}

///|
fn afir_fadd_d(
  dst : Array[Double],
  doff : Int32,
  src : Array[Double],
  soff : Int32,
  n : Int32,
) -> Unit {
  for i in 0..<n {
    dst[doff + i] = dst[doff + i] + src[soff + i]
  }
}

///|
/// `ff_fcmul_add_fma3`: the product of two floats is exact in double, so
/// the fused multiply-add rounds once.
fn afir_fcmul_add_f(
  sum : Array[Float],
  t : Array[Float],
  toff : Int32,
  c : Array[Float],
  coff : Int32,
  len : Int32,
) -> Unit {
  let exact = fn(x : Double) -> Double { x }
  for n in 0..<len {
    let tre = t[toff + 2 * n]
    let tim = t[toff + 2 * n + 1]
    let cre = c[coff + 2 * n]
    let cim = c[coff + 2 * n + 1]
    sum[2 * n] = sum[2 * n] +
      Float::from_double(
        anlms_fma_float(
          tre.to_double(),
          cre.to_double(),
          -(cim * tim).to_double(),
          exact,
        ),
      )
    sum[2 * n + 1] = sum[2 * n + 1] +
      Float::from_double(
        anlms_fma_float(
          tim.to_double(),
          cre.to_double(),
          (cim * tre).to_double(),
          exact,
        ),
      )
  }
  sum[2 * len] = sum[2 * len] + t[toff + 2 * len] * c[coff + 2 * len]
}

///|
/// `dcmul_add_c`.
fn afir_dcmul_add(
  sum : Array[Double],
  t : Array[Double],
  toff : Int32,
  c : Array[Double],
  coff : Int32,
  len : Int32,
) -> Unit {
  for n in 0..<len {
    let cre = c[coff + 2 * n]
    let cim = c[coff + 2 * n + 1]
    let tre = t[toff + 2 * n]
    let tim = t[toff + 2 * n + 1]
    sum[2 * n] += tre * cre - tim * cim
    sum[2 * n + 1] += tre * cim + tim * cre
  }
  sum[2 * len] += t[toff + 2 * len] * c[coff + 2 * len]
}

///|
/// `fir_quantum` of the float path: one block of at most `min_part_size`
/// samples of one channel.
fn afir_quantum_f(
  state : AFirStateF,
  ch : Int32,
  input : Array[Float],
  ioffset : Int32,
  input_samples : Int32,
  out : Array[Float],
  offset : Int32,
) -> Unit {
  let min_part_size = state.min_part_size
  let nb_samples = if min_part_size < input_samples - ioffset {
    min_part_size
  } else {
    input_samples - ioffset
  }
  let dry_gain = state.dry_gain
  let wet_gain = state.wet_gain
  for segment in state.segments {
    let lane = segment.lanes_f[ch]
    let src = lane.input
    let input_offset = segment.input_offset
    let part_size = segment.part_size
    let nb_partitions = segment.nb_partitions
    lane.part_index = lane.part_index % nb_partitions
    if dry_gain == Float::from_double(1.0) {
      for n in 0..<nb_samples {
        src[input_offset + n] = input[ioffset + n]
      }
    } else if min_part_size >= 8 {
      // The vector loop covers a multiple of four samples.
      let count = afir_align_up(nb_samples, 4)
      for n in 0..<count {
        let value = if n < nb_samples {
          input[ioffset + n]
        } else {
          Float::from_double(0.0)
        }
        src[input_offset + n] = value * dry_gain
      }
    } else {
      for n in 0..<nb_samples {
        src[input_offset + n] = input[ioffset + n] * dry_gain
      }
    }
    lane.output_offset += min_part_size
    let mut skip = false
    if lane.output_offset >= part_size {
      lane.output_offset = 0
    } else {
      let keep = segment.input_size - min_part_size
      for n in 0..<keep {
        src[n] = src[n + min_part_size]
      }
      afir_fadd_f(out, offset, lane.output, lane.output_offset, nb_samples)
      skip = true
    }
    if !skip {
      let block_size = segment.block_size
      for i in 0..<segment.fft_length {
        lane.sumin[i] = Float::from_double(0.0)
      }
      for i in part_size..<block_size {
        lane.tempin[i] = Float::from_double(0.0)
      }
      for i in 0..<part_size {
        lane.tempin[i] = src[i]
      }
      let bout = lane.part_index * block_size
      lane.tx.run(lane.tempout, lane.tempin)
      for k in 0..<segment.fft_length {
        lane.blockout[bout + k] = lane.tempout[k]
      }
      let mut j = lane.part_index
      for i in 0..<nb_partitions {
        let coffset = i * segment.coeff_size * 2
        let input_partition = j
        if j == 0 {
          j = nb_partitions
        }
        j -= 1
        afir_fcmul_add_f(
          lane.sumin,
          lane.blockout,
          input_partition * block_size,
          lane.coeff,
          coffset,
          part_size,
        )
      }
      lane.itx.run(lane.sumout, lane.sumin)
      afir_fadd_f(lane.buffer, 0, lane.sumout, 0, part_size)
      for i in 0..<part_size {
        lane.output[lane.output_offset + i] = lane.buffer[i]
      }
      for i in 0..<part_size {
        lane.buffer[i] = lane.sumout[part_size + i]
      }
      afir_fadd_f(out, offset, lane.output, lane.output_offset, nb_samples)
      if part_size != min_part_size {
        let keep = segment.input_size - min_part_size
        for n in 0..<keep {
          src[n] = src[n + min_part_size]
        }
      }
      lane.part_index = (lane.part_index + 1) % nb_partitions
    }
  }
  if wet_gain != Float::from_double(1.0) {
    if min_part_size >= 8 {
      let count = afir_align_up(nb_samples, 4)
      for n in 0..<count {
        if n < nb_samples {
          out[offset + n] = out[offset + n] * wet_gain
        }
      }
    } else {
      for n in 0..<nb_samples {
        out[offset + n] = out[offset + n] * wet_gain
      }
    }
  }
}

///|
/// `fir_quantum` of the double path.
fn afir_quantum_d(
  state : AFirStateD,
  ch : Int32,
  input : Array[Double],
  ioffset : Int32,
  input_samples : Int32,
  out : Array[Double],
  offset : Int32,
) -> Unit {
  let min_part_size = state.min_part_size
  let nb_samples = if min_part_size < input_samples - ioffset {
    min_part_size
  } else {
    input_samples - ioffset
  }
  let dry_gain = state.dry_gain
  let wet_gain = state.wet_gain
  for segment in state.segments {
    let lane = segment.lanes_d[ch]
    let src = lane.input
    let input_offset = segment.input_offset
    let part_size = segment.part_size
    let nb_partitions = segment.nb_partitions
    lane.part_index = lane.part_index % nb_partitions
    if dry_gain == 1.0 {
      for n in 0..<nb_samples {
        src[input_offset + n] = input[ioffset + n]
      }
    } else {
      for n in 0..<nb_samples {
        src[input_offset + n] = input[ioffset + n] * dry_gain
      }
    }
    lane.output_offset += min_part_size
    let mut skip = false
    if lane.output_offset >= part_size {
      lane.output_offset = 0
    } else {
      let keep = segment.input_size - min_part_size
      for n in 0..<keep {
        src[n] = src[n + min_part_size]
      }
      afir_fadd_d(out, offset, lane.output, lane.output_offset, nb_samples)
      skip = true
    }
    if !skip {
      let block_size = segment.block_size
      for i in 0..<segment.fft_length {
        lane.sumin[i] = 0.0
      }
      for i in part_size..<block_size {
        lane.tempin[i] = 0.0
      }
      for i in 0..<part_size {
        lane.tempin[i] = src[i]
      }
      let bout = lane.part_index * block_size
      lane.tx.run(lane.tempout, lane.tempin)
      for k in 0..<segment.fft_length {
        lane.blockout[bout + k] = lane.tempout[k]
      }
      let mut j = lane.part_index
      for i in 0..<nb_partitions {
        let coffset = i * segment.coeff_size * 2
        let input_partition = j
        if j == 0 {
          j = nb_partitions
        }
        j -= 1
        afir_dcmul_add(
          lane.sumin,
          lane.blockout,
          input_partition * block_size,
          lane.coeff,
          coffset,
          part_size,
        )
      }
      lane.itx.run(lane.sumout, lane.sumin)
      afir_fadd_d(lane.buffer, 0, lane.sumout, 0, part_size)
      for i in 0..<part_size {
        lane.output[lane.output_offset + i] = lane.buffer[i]
      }
      for i in 0..<part_size {
        lane.buffer[i] = lane.sumout[part_size + i]
      }
      afir_fadd_d(out, offset, lane.output, lane.output_offset, nb_samples)
      if part_size != min_part_size {
        let keep = segment.input_size - min_part_size
        for n in 0..<keep {
          src[n] = src[n + min_part_size]
        }
      }
      lane.part_index = (lane.part_index + 1) % nb_partitions
    }
  }
  if wet_gain != 1.0 {
    for n in 0..<nb_samples {
      out[offset + n] = out[offset + n] * wet_gain
    }
  }
}

///|
/// The impulse response of one channel, truncated by `length` and scaled
/// by its norm, on float planes.
fn afir_norm_ir_f(
  time0 : Array[Double],
  nb_taps : Int32,
  length : Float,
  gain : Float,
  ir_gain : Float,
) -> Array[Float] {
  let time = Array::make(afir_align_up(nb_taps, 8), Float::from_double(0.0))
  for i in 0..<nb_taps {
    time[i] = Float::from_double(time0[i])
  }
  let keep = if Float::from_double(1.0) > length * Float::from_int(nb_taps) {
    1
  } else {
    (length * Float::from_int(nb_taps)).to_int()
  }
  for i in keep..<nb_taps {
    time[i] = Float::from_double(0.0)
  }
  // `ir_scale`: the gain is a float, and so is the product with `ir_gain`.
  let gain = if gain.is_finite() { gain } else { Float::from_double(1.0) }
  if gain != Float::from_double(1.0) || ir_gain != Float::from_double(1.0) {
    let scaled = gain * ir_gain
    for i in 0..<afir_align_up(nb_taps, 4) {
      time[i] = time[i] * scaled
    }
  }
  time
}

///|
/// `ir_gain` on float planes.
fn afir_ir_gain_f(
  taps : Array[Float],
  nb_taps : Int32,
  ir_norm : Float,
) -> Float {
  if ir_norm < Float::from_double(0.0) {
    return Float::from_double(1.0)
  }
  if ir_norm == 0.0 {
    let mut sum = Float::from_double(0.0)
    for i in 0..<nb_taps {
      sum = sum + taps[i]
    }
    return Float::from_double(1.0 / sum.to_double())
  }
  let mut sum = Float::from_double(0.0)
  for i in 0..<nb_taps {
    sum = sum + @libavutil.av_powf(taps[i].abs(), ir_norm)
  }
  let power = @libavutil.av_powf(
    sum,
    Float::from_double(1.0 / ir_norm.to_double()),
  )
  Float::from_double(1.0 / power.to_double())
}

///|
/// The float planes of one channel's impulse response.
fn afir_planes_f(
  ir : Array[Array[Double]],
  ch : Int32,
  one2many : Bool,
) -> Array[Float] {
  afir_narrow(ir[if one2many { 0 } else { ch }])
}

///|
/// `fir_frame`: the whole signal, one quantum of `min_part_size` samples
/// (the last one shorter) after the other.
fn afir_run_f(
  samples : Array[Array[Double]],
  ir : Array[Array[Double]],
  one2many : Bool,
  nb_taps : Int32,
  segments : Array[AFirSegment],
  min_part_size : Int32,
  dry_gain~ : Float,
  wet_gain~ : Float,
  length~ : Float,
  ir_norm~ : Float,
  ir_link~ : Bool,
  ir_gain~ : Float,
) -> Array[Array[Double]] {
  let nb_channels = samples.length()
  let ir_f = Array::makei(nb_channels, ch => afir_planes_f(ir, ch, one2many))
  let ch_gain = Array::makei(nb_channels, ch => {
    afir_ir_gain_f(ir_f[ch], nb_taps, ir_norm)
  })
  if ir_link {
    let mut gain = ch_gain[0]
    for g in ch_gain {
      if g < gain {
        gain = g
      }
    }
    for ch in 0..<nb_channels {
      ch_gain[ch] = gain
    }
  }
  let norm_f = Array::makei(nb_channels, ch => {
    afir_norm_ir_f(
      ir[if one2many { 0 } else { ch }],
      nb_taps,
      length,
      ch_gain[ch],
      ir_gain,
    )
  })
  for ch in 0..<nb_channels {
    for segment in segments {
      let lane = segment.lanes_f[ch]
      for i in 0..<segment.nb_partitions {
        afir_convert_channel_f(segment, lane, i, norm_f[ch], nb_taps)
      }
    }
  }
  let state : AFirStateF = { segments, min_part_size, dry_gain, wet_gain, }
  let in_f = samples.map(afir_narrow)
  let out_f = Array::makei(nb_channels, _ => {
    Array::make(samples[0].length(), Float::from_double(0.0))
  })
  let total = samples[0].length()
  let mut start = 0
  while start < total {
    let nb_samples = if total - start < min_part_size {
      total - start
    } else {
      min_part_size
    }
    for ch in 0..<nb_channels {
      afir_quantum_f(state, ch, in_f[ch], start, total, out_f[ch], start)
    }
    start += nb_samples
  }
  out_f.map(plane => plane.map(v => v.to_double()))
}

///|
/// `ir_gain` on double planes.
fn afir_ir_gain_d(
  taps : Array[Double],
  nb_taps : Int32,
  ir_norm : Double,
) -> Double {
  if ir_norm < 0.0 {
    return 1.0
  }
  if ir_norm == 0.0 {
    let mut sum = 0.0
    for i in 0..<nb_taps {
      sum = sum + taps[i]
    }
    return 1.0 / sum
  }
  let mut sum = 0.0
  for i in 0..<nb_taps {
    sum = sum + @libavutil.av_pow(taps[i].abs(), ir_norm)
  }
  1.0 / @libavutil.av_pow(sum, 1.0 / ir_norm)
}

///|
/// `fir_frame` on double planes.
fn afir_run_d(
  samples : Array[Array[Double]],
  ir : Array[Array[Double]],
  one2many : Bool,
  nb_taps : Int32,
  segments : Array[AFirSegment],
  min_part_size : Int32,
  dry_gain~ : Double,
  wet_gain~ : Double,
  length~ : Double,
  ir_norm~ : Double,
  ir_link~ : Bool,
  ir_gain~ : Double,
) -> Array[Array[Double]] {
  let nb_channels = samples.length()
  let ir_plane = fn(ch : Int32) -> Array[Double] {
    ir[if one2many { 0 } else { ch }]
  }
  let ch_gain = Array::makei(nb_channels, ch => {
    afir_ir_gain_d(ir_plane(ch), nb_taps, ir_norm)
  })
  if ir_link {
    let mut gain = ch_gain[0]
    for g in ch_gain {
      if g < gain {
        gain = g
      }
    }
    for ch in 0..<nb_channels {
      ch_gain[ch] = gain
    }
  }
  let norm = Array::makei(nb_channels, ch => {
    let time = Array::make(afir_align_up(nb_taps, 8), 0.0)
    for i in 0..<nb_taps {
      time[i] = ir_plane(ch)[i]
    }
    let keep = if 1.0 > length * nb_taps.to_double() {
      1
    } else {
      (length * nb_taps.to_double()).to_int()
    }
    for i in keep..<nb_taps {
      time[i] = 0.0
    }
    let gain = if ch_gain[ch].is_finite() { ch_gain[ch] } else { 1.0 }
    if gain != 1.0 || ir_gain != 1.0 {
      let scaled = gain * ir_gain
      for i in 0..<afir_align_up(nb_taps, 8) {
        time[i] = time[i] * scaled
      }
    }
    time
  })
  for ch in 0..<nb_channels {
    for segment in segments {
      let lane = segment.lanes_d[ch]
      for i in 0..<segment.nb_partitions {
        afir_convert_channel_d(segment, lane, i, norm[ch], nb_taps)
      }
    }
  }
  let state : AFirStateD = { segments, min_part_size, dry_gain, wet_gain, }
  let out = Array::makei(nb_channels, _ => Array::make(samples[0].length(), 0.0))
  let total = samples[0].length()
  let mut start = 0
  while start < total {
    let nb_samples = if total - start < min_part_size {
      total - start
    } else {
      min_part_size
    }
    for ch in 0..<nb_channels {
      afir_quantum_d(state, ch, samples[ch], start, total, out[ch], start)
    }
    start += nb_samples
  }
  out
}

///|
/// Apply a finite impulse response (`afir`) to planar PCM. `ir` is the
/// impulse response, on one channel or on as many as the input;
/// `double_precision` runs the reference's double planes, else its float
/// planes. The `*_gain`, `length`, `ir_norm` and `ir_gain` options are
/// upstream's float options. The output has the length of the input.
pub fn audio_afir(
  samples : Array[Array[Double]],
  ir : Array[Array[Double]],
  double_precision~ : Bool = false,
  dry_gain~ : Double = 1.0,
  wet_gain~ : Double = 1.0,
  length~ : Double = 1.0,
  ir_norm~ : Double = 1.0,
  ir_link~ : Bool = true,
  ir_gain~ : Double = 1.0,
  ir_format~ : AFirFormat = AFirInput,
  max_ir_len~ : Double = 30.0,
  minp~ : Int32 = 8192,
  maxp~ : Int32 = 8192,
  sample_rate~ : Int32,
) -> Result[Array[Array[Double]], String] {
  guard audio_plane_length(samples) is Some(_) else {
    return Err("afir requires equally sized PCM planes")
  }
  guard audio_plane_length(ir) is Some(nb_taps) else {
    return Err("afir requires an impulse response with equally sized channels")
  }
  let nb_channels = samples.length()
  let one2many = ir.length() == 1
  if ir_format is AFirMono {
    guard one2many else { return Err("afir needs a mono impulse response") }
  } else if !one2many {
    guard ir.length() == nb_channels else {
      return Err("afir needs an impulse response with the input's channels")
    }
  }
  guard nb_taps > 0 else { return Err("afir got an empty impulse response") }
  let max_nb_taps = (max_ir_len * sample_rate.to_double()).to_int()
  guard nb_taps <= max_nb_taps else {
    return Err("Too big number of coefficients: \{nb_taps} > \{max_nb_taps}.")
  }
  guard minp >= 1 &&
    minp <= 65536 &&
    maxp >= 8 &&
    maxp <= 65536 &&
    sample_rate > 0 else {
    return Err("afir options are outside the supported ranges")
  }
  let maxp = if minp > maxp { minp } else { maxp }
  let min_part_size = 1 << afir_log2(minp)
  let max_part_size = 1 << afir_log2(maxp)
  // A one-sample partition asks the transform for a length it rejects.
  guard min_part_size > 1 else { return Err("Invalid argument") }
  // `convert_coeffs`: the segments double their part size up to the
  // maximum; the first of a smaller size holds one partition.
  let segments = []
  let mut offset = 0
  let mut left = nb_taps
  let mut part_size = min_part_size
  let mut index = 0
  while left > 0 {
    let step = if part_size == max_part_size {
      2147483647
    } else if index == 0 {
      2
    } else {
      1
    }
    let partitions = (left + part_size - 1) / part_size
    let nb_partitions = if step < partitions { step } else { partitions }
    segments.push(
      afir_new_segment(
        nb_channels,
        offset,
        nb_partitions,
        part_size,
        min_part_size,
        !double_precision,
      ),
    )
    offset += nb_partitions * part_size
    left -= nb_partitions * part_size
    part_size = part_size * 2
    if part_size > max_part_size {
      part_size = max_part_size
    }
    index += 1
  }
  let f = Float::from_double
  if double_precision {
    Ok(
      afir_run_d(
        samples,
        ir,
        one2many,
        nb_taps,
        segments,
        min_part_size,
        dry_gain~,
        wet_gain~,
        length~,
        ir_norm~,
        ir_link~,
        ir_gain~,
      ),
    )
  } else {
    Ok(
      afir_run_f(
        samples,
        ir,
        one2many,
        nb_taps,
        segments,
        min_part_size,
        dry_gain=f(dry_gain),
        wet_gain=f(wet_gain),
        length=f(length),
        ir_norm=f(ir_norm),
        ir_link~,
        ir_gain=f(ir_gain),
      ),
    )
  }
}
