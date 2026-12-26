// Moved to the restricted audio_decode package on 2026-12-08.
///|
/// Classic aptX decoder (4-byte blocks: 2 channels × 16-bit codewords),
/// ported from FFmpeg 9.0.3 `libavcodec/aptxdec.c` (LGPL-2.1-or-later).
/// Copyright (C) 2017 Aurelien Jacobs <aurel@gnuage.org>
///
/// aptX HD decoding is excluded from `restricted/` (pending global patent
/// review; see `doc/FORMAT_DISTRIBUTION.md`).

///|
fn aptx_qmf_polyphase_synthesis(
  signals : Array[@shared.AptxFilterSignal],
  coeffs : FixedArray[FixedArray[Int32]],
  shift : Int32,
  low : Int32,
  high : Int32,
  samples : FixedArray[Int32],
  offset : Int32,
) -> Unit {
  let sub0 = low + high
  let sub1 = low - high
  for i = 0; i < 2; i = i + 1 {
    @shared.aptx_filter_signal_push(signals[i], if i == 0 { sub1 } else { sub0 })
    samples[offset + i] = @shared.aptx_filter_convolution(
      signals[i],
      coeffs[i],
      shift,
    )
  }
}

///|
fn aptx_qmf_tree_synthesis(
  channel : @shared.AptxChannel,
  subband_samples : FixedArray[Int32],
  samples : FixedArray[Int32],
) -> Unit {
  let intermediate : FixedArray[Int32] = FixedArray::make(4, 0)
  for i = 0; i < 2; i = i + 1 {
    aptx_qmf_polyphase_synthesis(
      channel.inner[i],
      @shared.aptx_qmf_inner_coeffs,
      22,
      subband_samples[2 * i],
      subband_samples[2 * i + 1],
      intermediate,
      2 * i,
    )
  }
  for i = 0; i < 2; i = i + 1 {
    aptx_qmf_polyphase_synthesis(
      channel.outer,
      @shared.aptx_qmf_outer_coeffs,
      21,
      intermediate[0 + i],
      intermediate[2 + i],
      samples,
      2 * i,
    )
  }
}

///|
fn aptx_classic_decode_channel(
  channel : @shared.AptxChannel,
  samples : FixedArray[Int32],
) -> Unit {
  let subband_samples : FixedArray[Int32] = FixedArray::make(4, 0)
  for subband = 0; subband < 4; subband = subband + 1 {
    subband_samples[subband] = channel.prediction[subband].previous_reconstructed_sample
  }
  aptx_qmf_tree_synthesis(channel, subband_samples, samples)
}

///|
/// Classic aptX stateful decoder (4-byte blocks).
pub struct AptxClassicDecoder {
  mut sync_idx : Int32
  priv channels : Array[@shared.AptxChannel]
}

///|
pub fn AptxClassicDecoder::new() -> AptxClassicDecoder {
  {
    sync_idx: 0,
    channels: [@shared.aptx_channel_new(), @shared.aptx_channel_new()],
  }
}

///|
fn AptxClassicDecoder::decode_block(
  self : AptxClassicDecoder,
  block : BytesView,
) -> Result[Array[Int32], String] {
  let samples : Array[FixedArray[Int32]] = [
    FixedArray::make(4, 0),
    FixedArray::make(4, 0),
  ]
  for ch = 0; ch < 2; ch = ch + 1 {
    let channel = self.channels[ch]
    @shared.aptx_generate_dither(channel)
    let cw = (block[2 * ch].to_int() << 8) | block[2 * ch + 1].to_int()
    channel.quantize[0].quantized_sample = @shared.aptx_sign_extend(cw >> 0, 7)
    channel.quantize[1].quantized_sample = @shared.aptx_sign_extend(cw >> 7, 4)
    channel.quantize[2].quantized_sample = @shared.aptx_sign_extend(cw >> 11, 2)
    channel.quantize[3].quantized_sample = @shared.aptx_sign_extend(cw >> 13, 3)
    channel.quantize[3].quantized_sample = (
        channel.quantize[3].quantized_sample & -2
      ) |
      @shared.aptx_quantized_parity(channel)
    @shared.aptx_classic_invert_quantize_and_prediction(channel)
  }
  let parity = @shared.aptx_stereo_parity(self.channels)
  let eighth = self.sync_idx == 7
  self.sync_idx = (self.sync_idx + 1) & 7
  if (parity ^ (if eighth { 1 } else { 0 })) != 0 {
    return Err("aptx: synchronization error")
  }
  for ch = 0; ch < 2; ch = ch + 1 {
    aptx_classic_decode_channel(self.channels[ch], samples[ch])
  }
  let out : Array[Int32] = []
  for i = 0; i < 4; i = i + 1 {
    out.push(samples[0][i] * 256)
    out.push(samples[1][i] * 256)
  }
  Ok(out)
}

///|
/// Decode a whole number of Classic aptX 4-byte blocks to interleaved s32 PCM.
pub fn AptxClassicDecoder::decode_packet(
  self : AptxClassicDecoder,
  data : BytesView,
) -> Result[@shared.AptxAudio, String] {
  guard data.length() % 4 == 0 else { return Err("aptx: incomplete block") }
  let out : Array[Int32] = []
  for pos = 0; pos < data.length(); pos = pos + 4 {
    let samples = match self.decode_block(data[pos:pos + 4]) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    for s in samples {
      out.push(s)
    }
  }
  Ok({ samples: out, })
}

///|
/// Decode a raw Classic aptX stream (4-byte blocks). An incomplete trailing
/// block is ignored.
pub fn ff_aptx_classic_decode(data : Bytes) -> Result[@shared.AptxAudio, String] {
  let end = data.length() / 4 * 4
  AptxClassicDecoder::new().decode_packet(data[:end])
}
