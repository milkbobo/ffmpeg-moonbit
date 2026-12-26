///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
using @shared {
  type BitReader,
  type AdpcmChannel,
  adpcm_channel_new,
  adpcm_clip_int16,
  adpcm_ima_expand,
  adpcm_ima_expand_multiply,
  adpcm_sign16,
  clip_int16,
}

///|
using @pending_shared {
  adx_coefficients,
  nelly_band_sizes,
  nelly_delta_table,
  nelly_dequant_table,
  nelly_get_sample_bits,
  nelly_init_table,
  nelly_sine_128,
}
