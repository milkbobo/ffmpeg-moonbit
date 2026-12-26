// Moved to the restricted audio_decode package on 2026-12-08.
///|
/// Windows Media Audio Voice decoder, ported from FFmpeg 9.0.3 `wmavoice.c`.
/// Copyright (c) 2009 Ronald S. Bultje
/// Original FFmpeg code is LGPL-2.1-or-later. All signal state is `Float`
/// (binary32) and every operation keeps the C evaluation order, so the
/// output matches the reference decoder bit for bit.

///|
let wmavoice_max_blocks : Int32 = 8

///|
let wmavoice_max_lsps : Int32 = 16

///|
let wmavoice_max_frames : Int32 = 3

///|
let wmavoice_frame_size : Int32 = 160

///|
let wmavoice_superframe_size : Int32 = 480

///|
let wmavoice_signal_history : Int32 = 416

///|
let wmavoice_cache_size : Int32 = 256

///|
let wmavoice_acb_none : Int32 = 0

///|
let wmavoice_acb_asymmetric : Int32 = 1

///|
let wmavoice_acb_hamming : Int32 = 2

///|
let wmavoice_fcb_silence : Int32 = 0

///|
let wmavoice_fcb_hardcoded : Int32 = 1

///|
let wmavoice_fcb_aw_pulses : Int32 = 2

///|
let wmavoice_fcb_exc_pulses : Int32 = 3

///|
priv struct WmavoiceFrameDesc {
  n_blocks : Int32
  log_n_blocks : Int32
  acb_type : Int32
  fcb_type : Int32
  dbl_pulses : Int32
}

///|
let wmavoice_frame_descs : FixedArray[WmavoiceFrameDesc] = [
  { n_blocks: 1, log_n_blocks: 0, acb_type: 0, fcb_type: 0, dbl_pulses: 0, },
  { n_blocks: 2, log_n_blocks: 1, acb_type: 0, fcb_type: 1, dbl_pulses: 0, },
  { n_blocks: 2, log_n_blocks: 1, acb_type: 1, fcb_type: 2, dbl_pulses: 0, },
  { n_blocks: 2, log_n_blocks: 1, acb_type: 1, fcb_type: 3, dbl_pulses: 2, },
  { n_blocks: 2, log_n_blocks: 1, acb_type: 1, fcb_type: 3, dbl_pulses: 5, },
  { n_blocks: 4, log_n_blocks: 2, acb_type: 1, fcb_type: 3, dbl_pulses: 0, },
  { n_blocks: 4, log_n_blocks: 2, acb_type: 1, fcb_type: 3, dbl_pulses: 2, },
  { n_blocks: 4, log_n_blocks: 2, acb_type: 1, fcb_type: 3, dbl_pulses: 5, },
  { n_blocks: 2, log_n_blocks: 1, acb_type: 2, fcb_type: 3, dbl_pulses: 0, },
  { n_blocks: 2, log_n_blocks: 1, acb_type: 2, fcb_type: 3, dbl_pulses: 2, },
  { n_blocks: 2, log_n_blocks: 1, acb_type: 2, fcb_type: 3, dbl_pulses: 5, },
  { n_blocks: 4, log_n_blocks: 2, acb_type: 2, fcb_type: 3, dbl_pulses: 0, },
  { n_blocks: 4, log_n_blocks: 2, acb_type: 2, fcb_type: 3, dbl_pulses: 2, },
  { n_blocks: 4, log_n_blocks: 2, acb_type: 2, fcb_type: 3, dbl_pulses: 5, },
  { n_blocks: 8, log_n_blocks: 3, acb_type: 2, fcb_type: 3, dbl_pulses: 0, },
  { n_blocks: 8, log_n_blocks: 3, acb_type: 2, fcb_type: 3, dbl_pulses: 2, },
  { n_blocks: 8, log_n_blocks: 3, acb_type: 2, fcb_type: 3, dbl_pulses: 5, },
]

///|
pub struct WmaVoiceDecoder {
  block_align : Int32
  spillover_bitsize : Int32
  do_apf : Bool
  denoise_strength : Int32
  denoise_tilt_corr : Bool
  dc_level : Int32
  lsps : Int32
  lsp_q_mode : Bool
  lsp_def_mode : Bool
  min_pitch_val : Int32
  max_pitch_val : Int32
  pitch_nbits : Int32
  history_nsamples : Int32
  block_pitch_nbits : Int32
  block_pitch_range : Int32
  block_delta_pitch_nbits : Int32
  block_delta_pitch_hrange : Int32
  block_conv_table : FixedArray[Int32]
  vbm_tree : Array[Int32]
  frame_type_codes : Array[(Int32, Int32, Int32)]
  mut spillover_nbits : Int32
  mut has_residual_lsps : Bool
  mut skip_bits_next : Int32
  mut nb_superframes : Int32
  sframe_cache : Array[Byte]
  mut sframe_cache_size : Int32
  prev_lsps : Array[Double]
  mut last_pitch_val : Int32
  mut last_acb_type : Int32
  mut pitch_diff_sh16 : Int32
  mut silence_gain : Float
  mut aw_idx_is_ext : Bool
  mut aw_pulse_range : Int32
  aw_n_pulses : Array[Int32]
  aw_first_pulse_off : Array[Int32]
  mut aw_next_pulse_off_cache : Int32
  mut frame_cntr : Int32
  gain_pred_err : Array[Float]
  excitation_history : Array[Float]
  synth_history : Array[Float]
  sin_table : Array[Float]
  cos_table : Array[Float]
  mut postfilter_agc : Float
  dcf_mem : Array[Float]
  zero_exc_pf : Array[Float]
  denoise_filter_cache : Array[Float]
  mut denoise_filter_cache_size : Int32
  synth_filter_out_buf : Array[Float]
  tilted_lpcs_pf : Array[Float]
  denoise_coeffs_pf : Array[Float]
}

///|
fn wmavoice_ceil_log2(value : Int32) -> Int32 {
  let bits = wma_log2(value)
  if 1 << bits < value {
    bits + 1
  } else {
    bits
  }
}

///|
/// The frame type VLC of `wmavoice_init_static_data`: canonical codes over
/// the 22 lengths `(2, 4, 6, 8, 10, 12, 14) x 3`, sorted by length.
fn wmavoice_frame_type_codes() -> Array[(Int32, Int32, Int32)] {
  let lengths = [
    2, 2, 2, 4, 4, 4, 6, 6, 6, 8, 8, 8, 10, 10, 10, 12, 12, 12, 14, 14, 14, 14,
  ]
  let codes : Array[(Int32, Int32, Int32)] = []
  let mut code = 0
  let mut prev = lengths[0]
  for symbol in 0..<lengths.length() {
    let len = lengths[symbol]
    if symbol > 0 {
      if len > prev {
        code = (code + 1) << (len - prev)
      } else {
        code += 1
      }
    }
    codes.push((len, code, symbol))
    prev = len
  }
  codes
}

///|
fn WmaVoiceDecoder::wmavoice_reset(self : WmaVoiceDecoder) -> Unit {
  self.postfilter_agc = 0.0
  self.sframe_cache_size = 0
  self.skip_bits_next = 0
  self.spillover_nbits = 0
  self.nb_superframes = 0
  for i in 0..<self.lsps {
    self.prev_lsps[i] = wmavoice_pi *
      (i + 1).to_double() /
      (self.lsps + 1).to_double()
  }
  for i in 0..<wmavoice_signal_history {
    self.excitation_history[i] = 0.0
  }
  for i in 0..<wmavoice_max_lsps {
    self.synth_history[i] = 0.0
  }
  for i in 0..<6 {
    self.gain_pred_err[i] = 0.0
  }
  if self.do_apf {
    for i in 0..<self.lsps {
      self.synth_filter_out_buf[i] = 0.0
    }
    self.dcf_mem[0] = 0.0
    self.dcf_mem[1] = 0.0
    for i in 0..<self.history_nsamples {
      self.zero_exc_pf[i] = 0.0
    }
    for i in 0..<wmavoice_frame_size {
      self.denoise_filter_cache[i] = 0.0
    }
    self.denoise_filter_cache_size = 0
  }
}

///|
/// `wmavoice_decode_init`: `extradata` is the 46-byte WMA Voice extradata.
pub fn wmavoice_decoder_new(
  extradata : Bytes,
  sample_rate : Int32,
  block_align : Int32,
) -> Result[WmaVoiceDecoder, String] {
  if extradata.length() != 46 {
    return Err("wmavoice: invalid extradata size (expected 46)")
  }
  if block_align <= 0 || block_align > 1 << 22 {
    return Err("wmavoice: invalid block alignment")
  }
  let flags = wmapro_rl32(extradata, 18).reinterpret_as_int()
  let do_apf = (flags & 1) != 0
  let denoise_strength = (flags >> 2) & 0xF
  if denoise_strength >= 12 {
    return Err("wmavoice: invalid denoise filter strength")
  }
  let lsps = if (flags & 0x1000) != 0 { 16 } else { 10 }
  let block_conv = FixedArray::make(4, 0)
  let vbm_tree = Array::make(25, -1)
  let counts = Array::make(8, 0)
  let tree_data = Array::make(extradata.length() - 22, b'\x00')
  for i in 0..<tree_data.length() {
    tree_data[i] = extradata[22 + i]
  }
  let extra_bits = BitReader::with_size(
    Bytes::from_array(tree_data),
    (extradata.length() - 22) * 8,
  )
  for symbol in 0..<17 {
    let bucket = extra_bits.read(3).reinterpret_as_int()
    if counts[bucket] > 3 {
      return Err("wmavoice: invalid VBM tree")
    }
    vbm_tree[bucket * 3 + counts[bucket]] = symbol
    counts[bucket] += 1
  }
  if sample_rate <= 0 || sample_rate >= 2147483647 / (256 * 37) {
    return Err("wmavoice: unsupported sample rate")
  }
  let min_pitch = ((sample_rate << 8) / 400 + 50) >> 8
  let max_pitch = ((sample_rate << 8) * 37 / 2000 + 50) >> 8
  let pitch_range = max_pitch - min_pitch
  let history = max_pitch + 8
  if pitch_range <= 0 || min_pitch < 1 || history > wmavoice_signal_history {
    return Err("wmavoice: unsupported sample rate")
  }
  let delta_range = (pitch_range >> 3) & -16
  if delta_range <= 0 {
    return Err("wmavoice: invalid delta pitch range")
  }
  block_conv[0] = min_pitch
  block_conv[1] = (pitch_range * 25) >> 6
  block_conv[2] = (pitch_range * 44) >> 6
  block_conv[3] = max_pitch - 1
  let block_pitch_range = block_conv[2] +
    block_conv[3] +
    1 +
    2 * (block_conv[1] - 2 * min_pitch)
  let sin_table = Array::make(511, (0.0 : Float))
  let cos_table = Array::make(511, (0.0 : Float))
  if do_apf {
    // ff_sine_window_init(cos, 256): sinf((i + 0.5) * (PI / 512))
    let step = wmavoice_pi / 512.0
    for i in 0..<256 {
      cos_table[i] = wmavoice_sinf(
        Float::from_double((i.to_double() + 0.5) * step),
      )
    }
    for i in 0..<256 {
      sin_table[255 + i] = cos_table[i]
    }
    for i in 0..<255 {
      sin_table[i] = -sin_table[510 - i]
      cos_table[510 - i] = cos_table[i]
    }
  }
  let decoder : WmaVoiceDecoder = {
    block_align,
    spillover_bitsize: 3 + wmavoice_ceil_log2(block_align),
    do_apf,
    denoise_strength,
    denoise_tilt_corr: (flags & 0x40) != 0,
    dc_level: (flags >> 7) & 0xF,
    lsps,
    lsp_q_mode: (flags & 0x2000) != 0,
    lsp_def_mode: (flags & 0x4000) != 0,
    min_pitch_val: min_pitch,
    max_pitch_val: max_pitch,
    pitch_nbits: wmavoice_ceil_log2(pitch_range),
    history_nsamples: history,
    block_pitch_nbits: wmavoice_ceil_log2(block_pitch_range),
    block_pitch_range,
    block_delta_pitch_nbits: 1 + wmavoice_ceil_log2(delta_range),
    block_delta_pitch_hrange: delta_range,
    block_conv_table: block_conv,
    vbm_tree,
    frame_type_codes: wmavoice_frame_type_codes(),
    spillover_nbits: 0,
    has_residual_lsps: false,
    skip_bits_next: 0,
    nb_superframes: 0,
    sframe_cache: Array::make(wmavoice_cache_size + 8, b'\x00'),
    sframe_cache_size: 0,
    prev_lsps: Array::make(wmavoice_max_lsps, 0.0),
    last_pitch_val: 40,
    last_acb_type: wmavoice_acb_none,
    pitch_diff_sh16: 0,
    silence_gain: 0.0,
    aw_idx_is_ext: false,
    aw_pulse_range: 0,
    aw_n_pulses: Array::make(2, 0),
    aw_first_pulse_off: Array::make(2, 0),
    aw_next_pulse_off_cache: 0,
    frame_cntr: 0,
    gain_pred_err: Array::make(6, (0.0 : Float)),
    excitation_history: Array::make(wmavoice_signal_history, (0.0 : Float)),
    synth_history: Array::make(wmavoice_max_lsps, (0.0 : Float)),
    sin_table,
    cos_table,
    postfilter_agc: 0.0,
    dcf_mem: Array::make(2, (0.0 : Float)),
    zero_exc_pf: Array::make(
      wmavoice_signal_history + wmavoice_superframe_size,
      (0.0 : Float),
    ),
    denoise_filter_cache: Array::make(wmavoice_frame_size, (0.0 : Float)),
    denoise_filter_cache_size: 0,
    synth_filter_out_buf: Array::make(0x80 + 16, (0.0 : Float)),
    tilted_lpcs_pf: Array::make(0x82, (0.0 : Float)),
    denoise_coeffs_pf: Array::make(0x82, (0.0 : Float)),
  }
  decoder.wmavoice_reset()
  Ok(decoder)
}

// ---------------------------------------------------------------------------
// packet handling
// ---------------------------------------------------------------------------

///|
fn WmaVoiceDecoder::wmavoice_parse_packet_header(
  self : WmaVoiceDecoder,
  gb : BitReader,
) -> Result[Int32, String] {
  gb.skip(4)
  self.has_residual_lsps = gb.read1() == 1U
  let mut superframes = 0
  while true {
    if gb.bits_left() < 6 + self.spillover_bitsize {
      return Err("wmavoice: truncated packet header")
    }
    let value = gb.read(6).reinterpret_as_int()
    superframes += value
    if value != 0x3F {
      break
    }
  }
  self.spillover_nbits = gb.read(self.spillover_bitsize).reinterpret_as_int()
  if gb.bits_left() < 0 {
    return Err("wmavoice: truncated packet header")
  }
  Ok(superframes)
}

///|
fn WmaVoiceDecoder::wmavoice_frame_type(
  self : WmaVoiceDecoder,
  gb : BitReader,
) -> Result[Int32, String] {
  let mut code = 0
  for length in 1..<=14 {
    code = (code << 1) | gb.read1().reinterpret_as_int()
    for entry in self.frame_type_codes {
      if entry.0 == length && entry.1 == code {
        let index = self.vbm_tree[entry.2]
        if index < 0 {
          return Err("wmavoice: invalid frame type VLC")
        }
        return Ok(index)
      }
    }
  }
  Err("wmavoice: invalid frame type VLC")
}

///|
/// `copy_bits(pb, buf, size, gb, nbits)` into the superframe cache: the
/// cache writer persists across packets, so the bits are appended right
/// after the cached ones. Like the C, nothing is copied when the source has
/// fewer than `nbits` bits left or the 256-byte cache would overflow.
/// Returns the number of bits actually cached (`put_bits_count` in the C
/// since FFmpeg 9.0.3), which the callers record instead of `nbits`. Also
/// like the C, the bit reader only advances by the sub-byte remainder
/// (`rmn_bits`): the whole-byte tail is copied straight from the buffer.
fn WmaVoiceDecoder::wmavoice_copy_bits(
  self : WmaVoiceDecoder,
  gb : BitReader,
  data : Bytes,
  size : Int32,
  nbits : Int32,
) -> Int32 {
  let left = gb.bits_left()
  if left < nbits {
    return 0
  }
  if nbits > wmavoice_cache_size * 8 - self.sframe_cache_size {
    return 0
  }
  let rmn_bytes = left >> 3
  let rmn = (left & 7).min(nbits)
  let mut written = 0
  if rmn > 0 {
    let v = gb.read(rmn)
    for i in 0..<rmn {
      let bit = (v.reinterpret_as_int() >> (rmn - 1 - i)) & 1
      wmapro_set_bit(self.sframe_cache, self.sframe_cache_size + i, bit)
    }
    written = rmn
  }
  let byte_bits = (nbits - written).min(rmn_bytes << 3)
  let start = size - rmn_bytes
  for i in 0..<byte_bits {
    let byte = data[start + (i >> 3)].to_int()
    let bit = (byte >> (7 - i % 8)) & 1
    wmapro_set_bit(self.sframe_cache, self.sframe_cache_size + written + i, bit)
  }
  written + byte_bits
}

///|
/// Decode one ASF/codec packet. `data` is the not yet consumed rest of the
/// muxer packet; the returned size is the number of bytes consumed, and a
/// superframe (480 mono samples as `Float`) is returned when one was
/// completed. Superframes can span packet boundaries, so the caller keeps
/// calling with the remaining bytes until the packet is used up.
pub fn WmaVoiceDecoder::decode_packet(
  self : WmaVoiceDecoder,
  data : Bytes,
) -> Result[(Int32, Array[Float]?), String] {
  let packet_size = data.length()
  let mut size = packet_size
  while size > self.block_align {
    size -= self.block_align
  }
  let gb = if size == 0 {
    self.spillover_nbits = 0
    self.nb_superframes = 0
    BitReader::new(b"")
  } else {
    BitReader::with_size(data[:size].to_owned(), size * 8)
  }
  if size % self.block_align == 0 {
    // a new packet header
    if size != 0 {
      match self.wmavoice_parse_packet_header(gb) {
        Ok(value) => self.nb_superframes = value
        Err(error) => return Err(error)
      }
    }
    // If the packet header specifies a spillover_nbits, then we want to
    // push out all data of the previous packet (+ spillover) before
    // continuing to parse new superframes in the current packet.
    if self.sframe_cache_size > 0 {
      let cnt = gb.count()
      if cnt + self.spillover_nbits > packet_size * 8 {
        self.spillover_nbits = packet_size * 8 - cnt
      }
      // The cache holds whatever `copy_bits` could append; a short source or
      // a leftover larger than the cache is simply not cached (FFmpeg 9.0.3).
      let cached = self.wmavoice_copy_bits(gb, data, size, self.spillover_nbits)
      self.sframe_cache_size += cached
      let cached_reader = BitReader::with_size(
        Bytes::from_array(self.sframe_cache),
        self.sframe_cache_size,
      )
      match self.synth_superframe(cached_reader) {
        Ok(samples) => {
          let total = cnt + self.spillover_nbits
          self.skip_bits_next = total & 7
          return Ok((total >> 3, Some(samples)))
        }
        Err(_) =>
          // resync
          gb.skip(self.spillover_nbits - cnt + gb.count())
      }
    } else if self.spillover_nbits != 0 {
      gb.skip(self.spillover_nbits) // resync
    }
  } else if self.skip_bits_next != 0 {
    gb.skip(self.skip_bits_next)
  }
  // Try parsing superframes in current packet
  self.sframe_cache_size = 0
  self.skip_bits_next = 0
  let remaining = gb.bits_left()
  if self.nb_superframes == 0 {
    self.nb_superframes = -1
    return Ok((size, None))
  }
  self.nb_superframes -= 1
  if self.nb_superframes > 0 {
    match self.synth_superframe(gb) {
      Ok(samples) => {
        let cnt = gb.count()
        self.skip_bits_next = cnt & 7
        return Ok((cnt >> 3, Some(samples)))
      }
      Err(error) => return Err(error)
    }
  }
  // ... cache it for spillover in next packet
  if remaining > 0 {
    self.sframe_cache_size = self.wmavoice_copy_bits(gb, data, size, remaining)
  }
  Ok((size, None))
}

///|
pub fn WmaVoiceDecoder::flush(self : WmaVoiceDecoder) -> Unit {
  self.wmavoice_reset()
}
