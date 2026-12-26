// Moved to the restricted audio_decode package on 2026-12-08.
///|
/// Windows Media Audio Lossless decoder, ported from FFmpeg 9.0.3.
/// Copyright (c) 2007 Baptiste Coudurier, Benjamin Larsson, Ulion
/// Copyright (c) 2008 - 2011 Sascha Sommer, Benjamin Larsson
/// Copyright (c) 2011 Andreas Öman
/// Copyright (c) 2011 - 2012 Mashiat Sarker Shakkhar
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
let wmall_max_channels : Int32 = 2

///|
let wmall_max_subframes : Int32 = 32

///|
let wmall_block_max_size : Int32 = 16384

///|
let wmall_max_order : Int32 = 256

///|
struct WmallChannelCtx {
  mut num_subframes : Int32
  subframe_len : Array[Int32]
  subframe_offsets : Array[Int32]
  mut cur_subframe : Int32
  mut decoded_samples : Int32
  mut transient_counter : Int32
}

///|
fn WmallChannelCtx::new() -> WmallChannelCtx {
  {
    num_subframes: 0,
    subframe_len: Array::make(wmall_max_subframes, 0),
    subframe_offsets: Array::make(wmall_max_subframes, 0),
    cur_subframe: 0,
    decoded_samples: 0,
    transient_counter: 0,
  }
}

///|
struct WmallCdlms {
  mut order : Int32
  mut scaling : Int32
  mut coefsend : Int32
  mut bitsend : Int32
  coefs : Array[Int32]
  lms_prevvalues : Array[Int32]
  lms_updates : Array[Int32]
  mut recent : Int32
}

///|
fn WmallCdlms::new() -> WmallCdlms {
  {
    order: 0,
    scaling: 0,
    coefsend: 0,
    bitsend: 0,
    coefs: Array::make(wmall_max_order + 8, 0),
    lms_prevvalues: Array::make(2 * wmall_max_order + 8, 0),
    lms_updates: Array::make(2 * wmall_max_order + 8, 0),
    recent: 0,
  }
}

///|
pub struct WmallAudio {
  sample_rate : Int32
  channels : Int32
  bits : Int32
  samples : Array[Int32]
}

///|
pub struct WmaLosslessDecoder {
  sample_rate : Int32
  block_align : Int32
  decode_flags : Int32
  len_prefix : Bool
  dynamic_range_compression : Bool
  bits_per_sample : Int32
  samples_per_frame : Int32
  log2_frame_size : Int32
  nb_channels : Int32
  max_num_subframes : Int32
  subframe_len_bits : Int32
  min_samples_per_subframe : Int32
  bV3RTM : Bool
  mut pgb : WmaproBits
  mut next_packet_start : Int32
  mut packet_offset : Int32
  mut packet_sequence_number : Int32
  mut num_saved_bits : Int32
  mut frame_offset : Int32
  mut subframe_offset : Int32
  mut packet_loss : Bool
  mut packet_done : Bool
  mut buf_bit_size : Int32
  frame_data : Array[Byte]
  mut pb_pos : Int32
  mut gb : WmaproBits
  mut frame_num : Int32
  mut drc_gain : Int32
  mut parsed_all_subframes : Bool
  subframe_len : Int32
  mut channels_for_cur_subframe : Int32
  channel_indexes_for_cur_subframe : Array[Int32]
  channel : Array[WmallChannelCtx]
  mut do_arith_coding : Bool
  mut do_ac_filter : Bool
  mut do_inter_ch_decorr : Bool
  mut do_mclms : Bool
  mut acfilter_order : Int32
  mut acfilter_scaling : Int32
  acfilter_coeffs : Array[Int32]
  acfilter_prevvalues : Array[Array[Int32]]
  mut mclms_order : Int32
  mut mclms_scaling : Int32
  mclms_coeffs : Array[Int32]
  mclms_coeffs_cur : Array[Int32]
  mclms_prevvalues : Array[Int32]
  mclms_updates : Array[Int32]
  mut mclms_recent : Int32
  cdlms : Array[Array[WmallCdlms]]
  cdlms_ttl : Array[Int32]
  is_channel_coded : Array[Bool]
  update_speed : Array[Int32]
  transient : Array[Bool]
  transient_pos : Array[Int32]
  mut seekable_tile : Bool
  ave_sum : Array[UInt32]
  mut movave_scaling : Int32
  mut quant_stepsize : Int32
  channel_residues : Array[Array[Int32]]
}

///|
fn wmall_rl16(data : Bytes, off : Int32) -> Int32 {
  data[off].to_int() | (data[off + 1].to_int() << 8)
}

///|
fn wmall_rl32(data : Bytes, off : Int32) -> UInt32 {
  data[off].to_uint() |
  (data[off + 1].to_uint() << 8) |
  (data[off + 2].to_uint() << 16) |
  (data[off + 3].to_uint() << 24)
}

///|
fn wmall_i16(value : Int32) -> Int32 {
  let low = value & 0xFFFF
  if low >= 0x8000 {
    low - 0x10000
  } else {
    low
  }
}

///|
fn wmall_sign(value : Int32) -> Int32 {
  (value > 0).to_int() - (value < 0).to_int()
}

///|
fn wmall_ceil_log2(value : Int32) -> Int32 {
  let bits = wma_log2(value)
  if 1 << bits < value {
    bits + 1
  } else {
    bits
  }
}

///|
/// Create a WMA Lossless decoder from WAVEFORMATEX private data.
pub fn wmalossless_decoder_new(
  extradata : Bytes,
  sample_rate : Int32,
  channels : Int32,
  block_align : Int32,
) -> Result[WmaLosslessDecoder, String] {
  if block_align <= 0 || block_align > 1 << 21 {
    return Err("wmalossless: block_align is not set or invalid")
  }
  if extradata.length() < 18 {
    return Err("wmalossless: unsupported extradata size")
  }
  if sample_rate <= 0 {
    return Err("wmalossless: invalid sample rate")
  }
  let decode_flags = wmall_rl16(extradata, 14)
  let channel_mask = wmall_rl32(extradata, 2)
  let bits_per_sample = wmall_rl16(extradata, 0)
  if bits_per_sample != 16 && bits_per_sample != 24 {
    return Err("wmalossless: unknown bit-depth \{bits_per_sample}")
  }
  let nb_channels = if channel_mask != 0U {
    wmapro_popcount(channel_mask)
  } else {
    channels
  }
  if nb_channels < 1 || nb_channels > wmall_max_channels {
    return Err("wmalossless: only mono and stereo are supported")
  }
  let log2_frame_size = wma_log2(block_align) + 4
  if log2_frame_size > 25 {
    return Err("wmalossless: large block align")
  }
  let samples_per_frame = 1 << wmapro_frame_len_bits(sample_rate, decode_flags)
  if samples_per_frame > wmall_block_max_size {
    return Err("wmalossless: invalid frame size")
  }
  let log2_max_num_subframes = (decode_flags >> 3) & 7
  let max_num_subframes = 1 << log2_max_num_subframes
  if max_num_subframes > wmall_max_subframes {
    return Err("wmalossless: invalid number of subframes")
  }
  let bV3RTM = (decode_flags & 0x100) != 0
  let empty_bits = WmaproBits::new([], 0)
  Ok({
    sample_rate,
    block_align,
    decode_flags,
    len_prefix: (decode_flags & 0x40) != 0,
    dynamic_range_compression: (decode_flags & 0x80) != 0,
    bits_per_sample,
    samples_per_frame,
    log2_frame_size,
    nb_channels,
    max_num_subframes,
    subframe_len_bits: wma_log2(max_num_subframes - 1) + 1,
    min_samples_per_subframe: samples_per_frame / max_num_subframes,
    bV3RTM,
    pgb: empty_bits,
    next_packet_start: 0,
    packet_offset: 0,
    packet_sequence_number: 0,
    num_saved_bits: 0,
    frame_offset: 0,
    subframe_offset: 0,
    packet_loss: true,
    packet_done: false,
    buf_bit_size: 0,
    frame_data: Array::make(32768 * nb_channels, b'\x00'),
    pb_pos: 0,
    gb: empty_bits,
    frame_num: 0,
    drc_gain: 0,
    parsed_all_subframes: false,
    subframe_len: 0,
    channels_for_cur_subframe: 0,
    channel_indexes_for_cur_subframe: Array::make(wmall_max_channels, 0),
    channel: Array::makei(wmall_max_channels, _ => WmallChannelCtx::new()),
    do_arith_coding: false,
    do_ac_filter: false,
    do_inter_ch_decorr: false,
    do_mclms: false,
    acfilter_order: 0,
    acfilter_scaling: 0,
    acfilter_coeffs: Array::make(16, 0),
    acfilter_prevvalues: Array::makei(wmall_max_channels, _ => {
      Array::make(16, 0)
    }),
    mclms_order: 0,
    mclms_scaling: 0,
    mclms_coeffs: Array::make(32 * wmall_max_channels * wmall_max_channels, 0),
    mclms_coeffs_cur: Array::make(wmall_max_channels * wmall_max_channels, 0),
    mclms_prevvalues: Array::make(2 * 32 * wmall_max_channels, 0),
    mclms_updates: Array::make(2 * 32 * wmall_max_channels, 0),
    mclms_recent: 0,
    cdlms: Array::makei(wmall_max_channels, _ => {
      Array::makei(9, _ => WmallCdlms::new())
    }),
    cdlms_ttl: Array::make(wmall_max_channels, 0),
    is_channel_coded: Array::make(wmall_max_channels, true),
    update_speed: Array::make(wmall_max_channels, 8),
    transient: Array::make(wmall_max_channels, false),
    transient_pos: Array::make(wmall_max_channels, 0),
    seekable_tile: false,
    ave_sum: Array::make(wmall_max_channels, 0U),
    movave_scaling: 0,
    quant_stepsize: 1,
    channel_residues: Array::makei(wmall_max_channels, _ => {
      Array::make(wmall_block_max_size, 0)
    }),
  })
}
