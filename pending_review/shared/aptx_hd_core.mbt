// Moved to pending_review/shared on 2026-12-08.
///|
/// aptX HD sub-band tables and shared inverse-quantization/prediction loop.
/// aptX HD encode carries a 2023 AOSP Apache-2.0 conditional royalty-free
/// grant while aptX HD decode remains pending global patent review; keeping
/// this core in `pending_review/shared` lets `audio_decode` and `audio_encode`
/// stay mutually independent.

///|
///
/// Copyright (C) 2017 Aurelien Jacobs <aurel@gnuage.org>
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
pub fn aptx_hd_tables(subband : Int32) -> @restricted_shared.AptxTables {
  if subband == 0 {
    {
      intervals: aptx_hd_quantize_intervals_LF,
      invert_factors: aptx_hd_invert_quantize_dither_factors_LF,
      encode_factors: aptx_hd_encode_dither_lf,
      offsets: aptx_hd_quantize_factor_select_offset_LF,
      factor_max: 0x11FF,
      order: 24,
    }
  } else if subband == 1 {
    {
      intervals: aptx_hd_quantize_intervals_MLF,
      invert_factors: aptx_hd_invert_quantize_dither_factors_MLF,
      encode_factors: aptx_hd_encode_dither_mlf,
      offsets: aptx_hd_quantize_factor_select_offset_MLF,
      factor_max: 0x14FF,
      order: 12,
    }
  } else if subband == 2 {
    {
      intervals: aptx_hd_quantize_intervals_MHF,
      invert_factors: aptx_hd_invert_quantize_dither_factors_MHF,
      encode_factors: aptx_hd_encode_dither_mhf,
      offsets: aptx_hd_quantize_factor_select_offset_MHF,
      factor_max: 0x16FF,
      order: 6,
    }
  } else {
    {
      intervals: aptx_hd_quantize_intervals_HF,
      invert_factors: aptx_hd_invert_quantize_dither_factors_HF,
      encode_factors: aptx_hd_encode_dither_hf,
      offsets: aptx_hd_quantize_factor_select_offset_HF,
      factor_max: 0x15FF,
      order: 12,
    }
  }
}

///|
pub fn aptx_hd_invert_quantize_and_prediction(
  channel : @restricted_shared.AptxChannel,
) -> Unit {
  for subband = 0; subband < 4; subband = subband + 1 {
    @restricted_shared.aptx_process_subband(
      channel.invert[subband],
      channel.prediction[subband],
      channel.quantize[subband].quantized_sample,
      channel.dither[subband],
      aptx_hd_tables(subband),
    )
  }
}
