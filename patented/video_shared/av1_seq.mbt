// Moved to patented/video_shared on 2026-12-09: the AV1 sequence-header
// parser is a read-only bitstream parse used by the raw demuxers, the
// decoder and the encoder alike.

///|
///
/// Copyright (c) 2018 James Almer <jamrial@gmail.com>
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
pub struct Av1SequenceParameters {
  mut profile : Int32
  /// `seq_level_idx[0]`.
  mut level : Int32
  mut tier : Int32
  mut bitdepth : Int32
  mut monochrome : Bool
  mut chroma_subsampling_x : Bool
  mut chroma_subsampling_y : Bool
  mut chroma_sample_position : Int32
  mut color_description_present_flag : Bool
  mut color_primaries : Int32
  mut transfer_characteristics : Int32
  mut matrix_coefficients : Int32
  mut color_range : Int32
  /// `max_frame_width_minus_1 + 1` (0 for `av1C` records).
  mut width : Int32
  mut height : Int32
  /// `frame_width_bits_minus_1 + 1` / `frame_height_bits_minus_1 + 1`:
  /// bit counts used by explicit per-frame sizes (0 for `av1C` records).
  mut frame_width_bits : Int32
  mut frame_height_bits : Int32
  mut reduced_still_picture_header : Bool
  mut frame_id_numbers_present : Bool
  mut delta_frame_id_length : Int32
  mut additional_frame_id_length : Int32
  mut enable_order_hint : Bool
  mut order_hint_bits : Int32
  mut enable_interintra : Bool
  mut enable_masked_compound : Bool
  mut enable_warped_motion : Bool
  mut enable_dual_filter : Bool
  mut enable_jnt_comp : Bool
  mut enable_ref_frame_mvs : Bool
  /// 0 = off, 1 = on, 2 = choose per frame.
  mut seq_force_screen_content_tools : Int32
  mut seq_force_integer_mv : Int32
  mut enable_superres : Bool
  mut enable_cdef : Bool
  mut enable_restoration : Bool
  mut use_128x128_superblock : Bool
  mut separate_uv_delta_q : Bool
  mut film_grain_params_present : Bool
  /// `enable_filter_intra` (FILTER_PRED availability).
  mut enable_filter_intra : Bool
  /// `enable_intra_edge_filter` (intra edge filter/upsample availability).
  mut enable_intra_edge_filter : Bool
}

///|
pub fn av1_leb128(data : BytesView, pos : Ref[Int32]) -> Int32 {
  let mut value : UInt32 = 0
  let mut shift = 0
  for ;; {
    if pos.val >= data.length() || shift > 28 {
      return -1
    }
    let b = data[pos.val].to_int()
    pos.val = pos.val + 1
    if shift == 28 && (b & 0xf8) != 0 {
      return -1
    }
    value = value | ((b & 0x7F).reinterpret_as_uint() << shift)
    if (b & 0x80) == 0 {
      break
    }
    shift = shift + 7
  }
  value.reinterpret_as_int()
}

///|
/// `ff_ctz` for a non-zero byte. */
fn av1_ctz8(v : Int32) -> Int32 {
  let mut n = 0
  while ((v >> n) & 1) == 0 {
    n = n + 1
  }
  n
}

///|
/// `get_obu_bit_length`: strip trailing zero bytes and trailing_one_bit. */
fn av1_obu_bit_length(data : BytesView, start : Int32, size : Int32) -> Int32 {
  let mut n = size
  while n > 0 && data[start + n - 1] == b'\x00' {
    n = n - 1
  }
  if n == 0 {
    return 0
  }
  let last = data[start + n - 1].to_int()
  let bits = n * 8
  if last != 0 {
    bits - av1_ctz8(last) - 1
  } else {
    bits
  }
}

///|
/// `parse_color_config` from libavformat/av1.c. */
fn av1_parse_color_config(seq : Av1SequenceParameters, br : BitReader) -> Unit {
  let high_bitdepth = br.read(1).reinterpret_as_int()
  let mut twelve_bit = 0
  if seq.profile == 2 && high_bitdepth != 0 {
    twelve_bit = br.read(1).reinterpret_as_int()
  }
  seq.bitdepth = 8 + high_bitdepth * 2 + twelve_bit * 2
  seq.monochrome = if seq.profile == 1 { false } else { br.read(1) != 0 }
  seq.color_description_present_flag = br.read(1) != 0
  if seq.color_description_present_flag {
    seq.color_primaries = br.read(8).reinterpret_as_int()
    seq.transfer_characteristics = br.read(8).reinterpret_as_int()
    seq.matrix_coefficients = br.read(8).reinterpret_as_int()
  } else {
    seq.color_primaries = 2 // AVCOL_PRI_UNSPECIFIED
    seq.transfer_characteristics = 2 // AVCOL_TRC_UNSPECIFIED
    seq.matrix_coefficients = 2 // AVCOL_SPC_UNSPECIFIED
  }
  if seq.monochrome {
    seq.color_range = br.read(1).reinterpret_as_int()
    seq.chroma_subsampling_x = true
    seq.chroma_subsampling_y = true
    seq.chroma_sample_position = 0
    return
  }
  if seq.color_primaries == 1 &&
    seq.transfer_characteristics == 13 &&
    seq.matrix_coefficients == 0 {
    // BT.709 / sRGB / identity: RGB.
    seq.chroma_subsampling_x = false
    seq.chroma_subsampling_y = false
  } else {
    seq.color_range = br.read(1).reinterpret_as_int()
    if seq.profile == 0 {
      seq.chroma_subsampling_x = true
      seq.chroma_subsampling_y = true
    } else if seq.profile == 1 {
      seq.chroma_subsampling_x = false
      seq.chroma_subsampling_y = false
    } else if twelve_bit != 0 {
      seq.chroma_subsampling_x = br.read(1) != 0
      seq.chroma_subsampling_y = if seq.chroma_subsampling_x {
        br.read(1) != 0
      } else {
        false
      }
    } else {
      seq.chroma_subsampling_x = true
      seq.chroma_subsampling_y = false
    }
    if seq.chroma_subsampling_x && seq.chroma_subsampling_y {
      seq.chroma_sample_position = br.read(2).reinterpret_as_int()
    }
  }
  seq.separate_uv_delta_q = br.read(1) != 0
}

///|
/// `uvlc`: skip a universal variable-length code (exp-Golomb). */
fn av1_skip_uvlc(br : BitReader) -> Unit {
  let mut leading_zeros = 0
  while leading_zeros < 32 {
    if br.bits_left() < 1 || br.read(1) != 0 {
      break
    }
    leading_zeros = leading_zeros + 1
  }
  if leading_zeros < 32 {
    br.skip(leading_zeros)
  }
}

///|
/// `parse_sequence_header` over an OBU payload. */
fn av1_parse_sequence_payload(
  seq : Av1SequenceParameters,
  data : Bytes,
  size : Int32,
) -> Result[Unit, String] {
  let bits = av1_obu_bit_length(data, 0, size)
  if bits <= 0 {
    return Err("av1: empty sequence header")
  }
  let br = BitReader::with_size(data, bits)
  seq.profile = br.read(3).reinterpret_as_int()
  ignore(br.read(1)) // still_picture
  let reduced = br.read(1) != 0
  seq.reduced_still_picture_header = reduced
  if reduced {
    seq.level = br.read(5).reinterpret_as_int()
    seq.tier = 0
  } else {
    let mut decoder_model_info_present = false
    let mut buffer_delay_length_minus_1 = 0
    if br.read(1) != 0 {
      // timing_info_present_flag
      br.skip(64) // num_units_in_display_tick + time_scale
      if br.read(1) != 0 {
        av1_skip_uvlc(br) // num_ticks_per_picture_minus_1
      }
      decoder_model_info_present = br.read(1) != 0
      if decoder_model_info_present {
        buffer_delay_length_minus_1 = br.read(5).reinterpret_as_int()
        br.skip(32 + 10 + 5) // num_units_in_decoding_tick, lengths
      }
    }
    let initial_display_delay_present = br.read(1) != 0
    let operating_points = br.read(5).reinterpret_as_int()
    for i in 0..<=operating_points {
      br.skip(12) // operating_point_idc
      let level = br.read(5).reinterpret_as_int()
      let tier = if level > 7 { br.read(1).reinterpret_as_int() } else { 0 }
      if decoder_model_info_present && br.read(1) != 0 {
        br.skip(buffer_delay_length_minus_1 + 1)
        br.skip(buffer_delay_length_minus_1 + 1)
        ignore(br.read(1))
      }
      if initial_display_delay_present && br.read(1) != 0 {
        br.skip(4)
      }
      if i == 0 {
        seq.level = level
        seq.tier = tier
      }
    }
  }
  let width_bits = br.read(4).reinterpret_as_int() + 1
  let height_bits = br.read(4).reinterpret_as_int() + 1
  seq.frame_width_bits = width_bits
  seq.frame_height_bits = height_bits
  seq.width = br.read(width_bits).reinterpret_as_int() + 1
  seq.height = br.read(height_bits).reinterpret_as_int() + 1
  if !reduced {
    seq.frame_id_numbers_present = br.read(1) != 0
    if seq.frame_id_numbers_present {
      seq.delta_frame_id_length = br.read(4).reinterpret_as_int() + 2
      seq.additional_frame_id_length = br.read(3).reinterpret_as_int() + 1
    }
  }
  seq.use_128x128_superblock = br.read(1) != 0
  seq.enable_filter_intra = br.read(1) != 0
  seq.enable_intra_edge_filter = br.read(1) != 0
  if !reduced {
    seq.enable_interintra = br.read(1) != 0
    seq.enable_masked_compound = br.read(1) != 0
    seq.enable_warped_motion = br.read(1) != 0
    seq.enable_dual_filter = br.read(1) != 0
    seq.enable_order_hint = br.read(1) != 0
    if seq.enable_order_hint {
      seq.enable_jnt_comp = br.read(1) != 0
      seq.enable_ref_frame_mvs = br.read(1) != 0
    }
    let choose_sct = br.read(1) != 0
    if choose_sct {
      seq.seq_force_screen_content_tools = 2
    } else {
      seq.seq_force_screen_content_tools = br.read(1).reinterpret_as_int()
    }
    if seq.seq_force_screen_content_tools != 0 {
      let choose_mv = br.read(1) != 0
      if choose_mv {
        seq.seq_force_integer_mv = 2
      } else {
        seq.seq_force_integer_mv = br.read(1).reinterpret_as_int()
      }
    }
    if seq.enable_order_hint {
      seq.order_hint_bits = br.read(3).reinterpret_as_int() + 1
    }
  }
  seq.enable_superres = br.read(1) != 0
  seq.enable_cdef = br.read(1) != 0
  seq.enable_restoration = br.read(1) != 0
  av1_parse_color_config(seq, br)
  seq.film_grain_params_present = br.read(1) != 0
  Ok(())
}

///|
/// `ff_av1_parse_seq_header`: accept either an `av1C` record or OBUs.
pub fn av1_parse_sequence_header(
  data : Bytes,
) -> Result[Av1SequenceParameters, String] {
  let seq : Av1SequenceParameters = {
    profile: 0,
    level: 0,
    tier: 0,
    bitdepth: 8,
    monochrome: false,
    chroma_subsampling_x: true,
    chroma_subsampling_y: true,
    chroma_sample_position: 0,
    color_description_present_flag: false,
    color_primaries: 2,
    transfer_characteristics: 2,
    matrix_coefficients: 2,
    color_range: 0,
    width: 0,
    height: 0,
    frame_width_bits: 0,
    frame_height_bits: 0,
    reduced_still_picture_header: false,
    frame_id_numbers_present: false,
    delta_frame_id_length: 0,
    additional_frame_id_length: 0,
    enable_order_hint: false,
    order_hint_bits: 0,
    enable_interintra: false,
    enable_masked_compound: false,
    enable_warped_motion: false,
    enable_dual_filter: false,
    enable_jnt_comp: false,
    enable_ref_frame_mvs: false,
    seq_force_screen_content_tools: 0,
    seq_force_integer_mv: 0,
    enable_superres: false,
    enable_cdef: false,
    enable_restoration: false,
    use_128x128_superblock: false,
    separate_uv_delta_q: false,
    film_grain_params_present: false,
    enable_filter_intra: false,
    enable_intra_edge_filter: false,
  }
  if data.length() == 0 {
    return Err("av1: empty input")
  }
  if (data[0].to_int() & 0x80) != 0 {
    // av1C record (AV1CodecConfigurationRecord).
    if (data[0].to_int() & 0x7F) != 1 || data.length() < 4 {
      return Err("av1: invalid av1C record")
    }
    let br = BitReader::with_size(data, 32)
    br.skip(8)
    seq.profile = br.read(3).reinterpret_as_int()
    seq.level = br.read(5).reinterpret_as_int()
    seq.tier = br.read(1).reinterpret_as_int()
    let high = br.read(1).reinterpret_as_int()
    let twelve = br.read(1).reinterpret_as_int()
    seq.bitdepth = 8 + high * 2 + twelve * 2
    seq.monochrome = br.read(1) != 0
    seq.chroma_subsampling_x = br.read(1) != 0
    seq.chroma_subsampling_y = br.read(1) != 0
    seq.chroma_sample_position = br.read(2).reinterpret_as_int()
    return Ok(seq)
  }
  let mut pos = 0
  while pos < data.length() {
    let header = data[pos].to_int()
    if (header & 0x80) != 0 {
      return Err("av1: OBU forbidden bit set")
    }
    let obu_type = (header >> 3) & 0x0F
    let extension = (header & 0x04) != 0
    let has_size = (header & 0x02) != 0
    let p_ref = Ref(pos + 1)
    if extension {
      p_ref.val = p_ref.val + 1
    }
    if !has_size {
      return Err("av1: OBU without size")
    }
    let size = av1_leb128(data, p_ref)
    let p = p_ref.val
    if size < 0 || p + size > data.length() {
      return Err("av1: bad OBU size")
    }
    if obu_type == 1 {
      match av1_parse_sequence_payload(seq, data[p:p + size].to_owned(), size) {
        Ok(_) => return Ok(seq)
        Err(e) => return Err(e)
      }
    }
    pos = p + size
  }
  Err("av1: no sequence header OBU")
}

///|
/// True when the first frame header OBU (type 3 or 6) of `data` opens a
/// random-access point. The container readers only need the first two fields
/// of `uncompressed_header`, so this stays in the shared package instead of
/// pulling the AV1 codec into a read-only closure: a reduced still-picture
/// sequence has no inter frames at all, `show_existing_frame` re-displays a
/// reference slot (the codec parser reports those as frame type 0), and
/// otherwise `frame_type == KEY_FRAME` decides.
pub fn av1_frame_is_keyframe(
  data : Bytes,
  seq : Av1SequenceParameters,
) -> Bool {
  if seq.reduced_still_picture_header {
    return true
  }
  let mut pos = 0
  while pos < data.length() {
    let header = data[pos].to_int()
    if (header & 0x80) != 0 {
      return false
    }
    let obu_type = (header >> 3) & 0x0F
    let extension = (header & 0x04) != 0
    let has_size = (header & 0x02) != 0
    let p_ref = Ref(pos + 1)
    if extension {
      p_ref.val = p_ref.val + 1
    }
    if !has_size {
      return false
    }
    let size = av1_leb128(data, p_ref)
    let p = p_ref.val
    if size < 0 || p + size > data.length() {
      return false
    }
    if obu_type == 3 || obu_type == 6 {
      if size < 1 {
        return false
      }
      let br = BitReader::with_size(data[p:p + size].to_owned(), size * 8)
      if br.read(1) != 0 {
        return true
      }
      return br.read(2) == 0
    }
    pos = p + size
  }
  false
}
