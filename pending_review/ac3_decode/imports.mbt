///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub using @ac3_shared {
  type Ac3Header,
  ac3_find_syncword,
  ac3_parse_header,
}

///|
using @ac3_shared {
  ac3_chmode_mono,
  ac3_chmode_stereo,
  ac3_parse_header_bits,
  ac3_critical_bands,
  ac3_max_coefs,
  ac3_bit_alloc_calc_psd,
  ac3_calc_lowcomp1,
  ac3_calc_lowcomp,
  ac3_bit_alloc_calc_bap,
  ac3_rematrix_band_tab,
  ac3_default_cpl_band_struct,
  ac3_slow_decay_tab,
  ac3_fast_decay_tab,
  ac3_slow_gain_tab,
  ac3_db_per_bit_tab,
  ac3_floor_tab,
  ac3_fast_gain_tab,
  ac3_bin_to_band_tab,
  ac3_hearing_threshold_tab,
  ac3_dec_channel_map,
  ac3_bap1_mantissas,
  ac3_bap2_mantissas,
  ac3_bap4_mantissas,
  ac3_bap3_mantissas,
  ac3_bap5_mantissas,
  ac3_quantization_tab,
  eac3_frm_expstr,
  ac3_ungroup_3_in_7_bits_tab,
}

///|
using @shared {
  type BitReader,
  type Ac3Lfg,
  ac3_lfg_new,
}
