// Moved to pending_review/audio_decode on 2026-12-08.
///|
/// aptX HD decoder (6-byte blocks: 2 channels × 24-bit codewords).
/// Pending global patent review (Qualcomm commercial pool vs Wattenberg FREE
/// conflict; see `doc/FORMAT_DISTRIBUTION.md` §2 & §4).
///
/// Original FFmpeg code (`libavcodec/aptx.c`, `aptxdec.c`) is LGPL-2.1-or-later.
/// Copyright (C) 2017 Aurelien Jacobs <aurel@gnuage.org>

///|
fn aptx_hd_qmf_polyphase_synthesis(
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
fn aptx_hd_decode_channel(
  channel : @shared.AptxChannel,
  samples : FixedArray[Int32],
) -> Unit {
  let subband_samples : FixedArray[Int32] = FixedArray::make(4, 0)
  for subband = 0; subband < 4; subband = subband + 1 {
    subband_samples[subband] = channel.prediction[subband].previous_reconstructed_sample
  }
  let intermediate : FixedArray[Int32] = FixedArray::make(4, 0)
  for i = 0; i < 2; i = i + 1 {
    aptx_hd_qmf_polyphase_synthesis(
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
    aptx_hd_qmf_polyphase_synthesis(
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
/// Stateful aptX HD decoder (6-byte blocks).
pub struct AptxHdDecoder {
  mut sync_idx : Int32
  priv channels : Array[@shared.AptxChannel]
}

///|
pub fn AptxHdDecoder::new() -> AptxHdDecoder {
  {
    sync_idx: 0,
    channels: [@shared.aptx_channel_new(), @shared.aptx_channel_new()],
  }
}

///|
fn AptxHdDecoder::decode_block(
  self : AptxHdDecoder,
  block : BytesView,
) -> Result[Array[Int32], String] {
  let samples : Array[FixedArray[Int32]] = [
    FixedArray::make(4, 0),
    FixedArray::make(4, 0),
  ]
  for ch = 0; ch < 2; ch = ch + 1 {
    let channel = self.channels[ch]
    @shared.aptx_generate_dither(channel)
    let cw = (block[3 * ch].to_int() << 16) |
      (block[3 * ch + 1].to_int() << 8) |
      block[3 * ch + 2].to_int()
    channel.quantize[0].quantized_sample = @shared.aptx_sign_extend(cw >> 0, 9)
    channel.quantize[1].quantized_sample = @shared.aptx_sign_extend(cw >> 9, 6)
    channel.quantize[2].quantized_sample = @shared.aptx_sign_extend(cw >> 15, 4)
    channel.quantize[3].quantized_sample = @shared.aptx_sign_extend(cw >> 19, 5)
    channel.quantize[3].quantized_sample = (
        channel.quantize[3].quantized_sample & -2
      ) |
      @shared.aptx_quantized_parity(channel)
    @pending_shared.aptx_hd_invert_quantize_and_prediction(channel)
  }
  let parity = @shared.aptx_stereo_parity(self.channels)
  let eighth = self.sync_idx == 7
  self.sync_idx = (self.sync_idx + 1) & 7
  if (parity ^ (if eighth { 1 } else { 0 })) != 0 {
    return Err("aptx: synchronization error")
  }
  for ch = 0; ch < 2; ch = ch + 1 {
    aptx_hd_decode_channel(self.channels[ch], samples[ch])
  }
  let out : Array[Int32] = []
  for i = 0; i < 4; i = i + 1 {
    out.push(samples[0][i] * 256)
    out.push(samples[1][i] * 256)
  }
  Ok(out)
}

///|
pub fn AptxHdDecoder::decode_packet(
  self : AptxHdDecoder,
  data : BytesView,
) -> Result[@shared.AptxAudio, String] {
  guard data.length() % 6 == 0 else { return Err("aptx: incomplete block") }
  let out : Array[Int32] = []
  for pos = 0; pos < data.length(); pos = pos + 6 {
    let samples = match self.decode_block(data[pos:pos + 6]) {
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
pub fn ff_aptx_hd_decode(data : Bytes) -> Result[@shared.AptxAudio, String] {
  let end = data.length() / 6 * 6
  AptxHdDecoder::new().decode_packet(data[:end])
}
