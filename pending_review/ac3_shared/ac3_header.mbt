// Shared AC-3 and E-AC-3 frame header parsing, split from the decoder on 2026-12-09.
// Based on FFmpeg n9.0.3 libavcodec/ac3_parser.c and libavcodec/ac3dec.c.
// Copyright (c) 2003 Fabrice Bellard and (c) 2003 Michael Niedermayer.
// Copyright (c) 2006 Kartikey Mahendra BHATT, (c) 2007-2008 Bartlomiej Wolowiec,
// and (c) 2007 Justin Ruggles.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
using @shared {
  type BitReader,
}

///|
pub let ac3_chmode_mono : Int32 = 1

///|
pub let ac3_chmode_stereo : Int32 = 2

///|
pub let ac3_chmode_2f2r : Int32 = 6

///|
/// `AC3HeaderInfo` subset the decoder and the raw demuxer need. */
pub struct Ac3Header {
  sample_rate : Int32
  bit_rate : Int32
  channels : Int32
  frame_size : Int32
  channel_mode : Int32
  lfe_on : Bool
  bitstream_id : Int32
  sr_code : Int32
  sr_shift : Int32
  bitstream_mode : Int32
  num_blocks : Int32
  frame_type : Int32
  substreamid : Int32
  channel_map_present : Bool
  channel_map : Int32
  center_mix_level : Int32
  surround_mix_level : Int32
  center_mix_level_ltrt : Int32
  surround_mix_level_ltrt : Int32
  preferred_downmix : Int32
  lfe_mix_level_exists : Bool
  lfe_mix_level : Int32
  dolby_surround_mode : Int32
  dolby_surround_ex_mode : Int32
  dolby_headphone_mode : Int32
  eac3_extension_type_a : Int32
  dialog_normalization : FixedArray[Int32]
  compression_exists : FixedArray[Bool]
  heavy_dynamic_range : FixedArray[Int32]
}

///|
/// `eac3_blocks`: number of audio blocks for the two-bit E-AC-3 code. */
let ac3_eac3_blocks_tab : FixedArray[Int32] = [1, 2, 3, 6]

///|
/// `center_levels` / `surround_levels` mix-level code tables. */
let ac3_center_levels : FixedArray[Int32] = [4, 5, 6, 5]

///|
let ac3_surround_levels : FixedArray[Int32] = [4, 6, 7, 6]

///|
/// `ff_ac3_find_syncword`: offset of the 0x0B77 syncword, or `-1`. */
pub fn ac3_find_syncword(buf : Bytes) -> Int32 {
  let size = buf.length()
  let mut i = 1
  while i < size {
    let b = buf[i].to_int()
    if b == 0x77 || b == 0x0B {
      if (b ^ buf[i - 1].to_int()) == (0x77 ^ 0x0B) {
        i = i - 1
        break
      } else if i + 1 < size && (b ^ buf[i + 1].to_int()) == (0x77 ^ 0x0B) {
        break
      }
    }
    i = i + 2
  }
  if i >= size {
    -1
  } else {
    i
  }
}

///|
/// `ff_ac3_parse_header` for plain AC-3 (`bsid <= 10`).  The reader is left
/// after the bit stream information, ready for the audio blocks.
pub fn ac3_parse_header_bits(gb : BitReader) -> Result[Ac3Header, String] {
  let sync = gb.read(16)
  if sync != 0x0B77U {
    return Err("ac3: frame sync error")
  }
  let bitstream_id = (gb.show(29) & 0x1FU).reinterpret_as_int()
  if bitstream_id > 16 {
    return Err("ac3: invalid bitstream id")
  }
  let dialog_normalization = FixedArray::make(2, 0)
  let compression_exists = FixedArray::make(2, false)
  let heavy_dynamic_range = FixedArray::make(2, 0)
  if bitstream_id <= 10 {
    let _crc1 = gb.read(16)
    let sr_code = gb.read(2).reinterpret_as_int()
    if sr_code == 3 {
      return Err("ac3: invalid sample rate")
    }
    let frame_size_code = gb.read(6).reinterpret_as_int()
    if frame_size_code > 37 {
      return Err("ac3: invalid frame size")
    }
    let _ = gb.read(5) // bsid, already read ahead
    let bitstream_mode = gb.read(3).reinterpret_as_int()
    let channel_mode = gb.read(3).reinterpret_as_int()
    let mut center_mix_level = 5
    let mut surround_mix_level = 6
    let mut dolby_surround_mode = 0
    if channel_mode == ac3_chmode_stereo {
      dolby_surround_mode = gb.read(2).reinterpret_as_int()
    } else {
      if (channel_mode & 1) != 0 && channel_mode != ac3_chmode_mono {
        center_mix_level = ac3_center_levels[gb.read(2).reinterpret_as_int()]
      }
      if (channel_mode & 4) != 0 {
        surround_mix_level = ac3_surround_levels[gb.read(2).reinterpret_as_int()]
      }
    }
    let lfe_on = gb.read1() != 0
    let sr_shift = if bitstream_id > 8 { bitstream_id - 8 } else { 0 }
    let sample_rate = ac3_sample_rate_tab[sr_code] >> sr_shift
    let bit_rate = (ac3_bitrate_tab[frame_size_code >> 1] * 1000) >> sr_shift
    let channels = ac3_channels_tab[channel_mode] + (if lfe_on { 1 } else { 0 })
    let frame_size = ac3_frame_size_tab[frame_size_code][sr_code] * 2
    // ac3_parse_header: the dual-mono BSI block is read twice.
    let n_bsi = if channel_mode != 0 { 1 } else { 2 }
    for i = 0; i < n_bsi; i = i + 1 {
      dialog_normalization[i] = -gb.read(5).reinterpret_as_int()
      compression_exists[i] = gb.read1() != 0
      if compression_exists[i] {
        heavy_dynamic_range[i] = gb.read(8).reinterpret_as_int()
      }
      if gb.read1() != 0 {
        let _ = gb.read(8) // language code
      }
      if gb.read1() != 0 {
        let _ = gb.read(7) // audio production info
      }
    }
    let _ = gb.read(2) // copyright / original bitstream
    if bitstream_id != 6 {
      if gb.read1() != 0 {
        let _ = gb.read(14) // timecode 1
      }
      if gb.read1() != 0 {
        let _ = gb.read(14) // timecode 2
      }
    } else {
      // Alternate Bit Stream Syntax.
      if gb.read1() != 0 {
        let _ = gb.read(2) // preferred downmix
        let _ = gb.read(3) // Lt/Rt center mix level
        let _ = gb.read(3).reinterpret_as_int().max(3).min(7)
        center_mix_level = gb.read(3).reinterpret_as_int()
        surround_mix_level = gb.read(3).reinterpret_as_int().max(3).min(7)
      }
      if gb.read1() != 0 {
        let _ = gb.read(2) // Dolby Surround EX mode
        let _ = gb.read(2) // Dolby Headphone mode
        let _ = gb.read(10)
      }
    }
    if gb.read1() != 0 {
      let i = gb.read(6).reinterpret_as_int()
      for k = 0; k <= i; k = k + 1 {
        let _ = gb.read(8)
      }
    }
    return Ok({
      sample_rate,
      bit_rate,
      channels,
      frame_size,
      channel_mode,
      lfe_on,
      bitstream_id,
      sr_code,
      sr_shift,
      bitstream_mode,
      num_blocks: 6,
      frame_type: 2,
      substreamid: 0,
      channel_map_present: false,
      channel_map: 0,
      center_mix_level,
      surround_mix_level,
      center_mix_level_ltrt: 4,
      surround_mix_level_ltrt: 4,
      preferred_downmix: 0,
      lfe_mix_level_exists: false,
      lfe_mix_level: 0,
      dolby_surround_mode,
      dolby_surround_ex_mode: 0,
      dolby_headphone_mode: 0,
      eac3_extension_type_a: 0,
      dialog_normalization,
      compression_exists,
      heavy_dynamic_range,
    })
  }
  // Enhanced AC-3 (eac3_parse_header in ac3_parser.c).
  let frame_type = gb.read(2).reinterpret_as_int()
  if frame_type == 3 {
    return Err("eac3: reserved frame type")
  }
  let substreamid = gb.read(3).reinterpret_as_int()
  let frame_size = (gb.read(11).reinterpret_as_int() + 1) << 1
  if frame_size < 7 {
    return Err("eac3: invalid frame size")
  }
  let sr_code = gb.read(2).reinterpret_as_int()
  let mut sample_rate = 0
  let mut sr_shift = 0
  let mut num_blocks = 6
  if sr_code == 3 {
    let sr_code2 = gb.read(2).reinterpret_as_int()
    if sr_code2 == 3 {
      return Err("eac3: invalid sample rate")
    }
    sample_rate = ac3_sample_rate_tab[sr_code2] / 2
    sr_shift = 1
  } else {
    num_blocks = ac3_eac3_blocks_tab[gb.read(2).reinterpret_as_int()]
    sample_rate = ac3_sample_rate_tab[sr_code]
  }
  let channel_mode = gb.read(3).reinterpret_as_int()
  let lfe_on = gb.read1() != 0
  let bit_rate = 8 * frame_size * sample_rate / (num_blocks * 256)
  let channels = ac3_channels_tab[channel_mode] + (if lfe_on { 1 } else { 0 })
  let _ = gb.read(5) // bsid, already read ahead
  let mut bitstream_mode = 0
  let mut center_mix_level = 5
  let mut surround_mix_level = 6
  let mut center_mix_level_ltrt = 0
  let mut surround_mix_level_ltrt = 0
  let mut preferred_downmix = 0
  let mut lfe_mix_level_exists = false
  let mut lfe_mix_level = 0
  let mut dolby_surround_mode = 0
  let mut dolby_surround_ex_mode = 0
  let mut dolby_headphone_mode = 0
  let mut channel_map_present = false
  let mut channel_map = 0
  let mut eac3_extension_type_a = 0
  let n_bsi = if channel_mode != 0 { 1 } else { 2 }
  for i = 0; i < n_bsi; i = i + 1 {
    dialog_normalization[i] = -gb.read(5).reinterpret_as_int()
    compression_exists[i] = gb.read1() != 0
    if compression_exists[i] {
      heavy_dynamic_range[i] = gb.read(8).reinterpret_as_int()
    }
  }
  if frame_type == 1 {
    channel_map_present = gb.read1() != 0
    if channel_map_present {
      channel_map = gb.read(16).reinterpret_as_int()
    }
  }
  if gb.read1() != 0 {
    // mixing metadata
    if channel_mode > ac3_chmode_stereo {
      preferred_downmix = gb.read(2).reinterpret_as_int()
      if (channel_mode & 1) != 0 {
        center_mix_level_ltrt = gb.read(3).reinterpret_as_int()
        center_mix_level = gb.read(3).reinterpret_as_int()
      }
      if (channel_mode & 4) != 0 {
        surround_mix_level_ltrt = gb.read(3).reinterpret_as_int().max(3).min(7)
        surround_mix_level = gb.read(3).reinterpret_as_int().max(3).min(7)
      }
    }
    if lfe_on {
      lfe_mix_level_exists = gb.read1() != 0
      if lfe_mix_level_exists {
        lfe_mix_level = gb.read(5).reinterpret_as_int()
      }
    }
    if frame_type == 0 {
      for _i = 0; _i < n_bsi; _i = _i + 1 {
        if gb.read1() != 0 {
          let _ = gb.read(6) // program scale factor
        }
      }
      if gb.read1() != 0 {
        let _ = gb.read(6) // external program scale factor
      }
      let mix = gb.read(2).reinterpret_as_int()
      if mix == 1 {
        let _ = gb.read(5)
      } else if mix == 2 {
        let _ = gb.read(12)
      } else if mix == 3 {
        let n = (gb.read(5).reinterpret_as_int() + 2) << 3
        gb.skip(n)
      }
      if channel_mode < ac3_chmode_stereo {
        for _i = 0; _i < n_bsi; _i = _i + 1 {
          if gb.read1() != 0 {
            let _ = gb.read(8) // pan mean direction
            let _ = gb.read(6) // pan info
          }
        }
      }
      if gb.read1() != 0 {
        for _i = 0; _i < num_blocks; _i = _i + 1 {
          if num_blocks == 1 || gb.read1() != 0 {
            let _ = gb.read(5)
          }
        }
      }
    }
  }
  if gb.read1() != 0 {
    // informational metadata
    bitstream_mode = gb.read(3).reinterpret_as_int()
    let _ = gb.read(2) // copyright / original
    if channel_mode == ac3_chmode_stereo {
      dolby_surround_mode = gb.read(2).reinterpret_as_int()
      dolby_headphone_mode = gb.read(2).reinterpret_as_int()
    }
    if channel_mode >= ac3_chmode_2f2r {
      dolby_surround_ex_mode = gb.read(2).reinterpret_as_int()
    }
    for _i = 0; _i < n_bsi; _i = _i + 1 {
      if gb.read1() != 0 {
        let _ = gb.read(8) // mix level / room type / A/D converter
      }
    }
    if sr_code != 3 {
      let _ = gb.read1() // source sample rate code
    }
  }
  if frame_type == 0 && num_blocks != 6 {
    let _ = gb.read1() // converter synchronization flag
  }
  if frame_type == 2 && (num_blocks == 6 || gb.read1() != 0) {
    let _ = gb.read(6) // original frame size code
  }
  if gb.read1() != 0 {
    let addbsil = gb.read(6).reinterpret_as_int()
    let mut i = 0
    while i < addbsil + 1 {
      if i == 0 {
        let _ = gb.read(7)
        eac3_extension_type_a = gb.read1().reinterpret_as_int()
        if eac3_extension_type_a != 0 {
          let _ = gb.read(8) // complexity index type A
          i = i + 1
        }
      } else {
        let _ = gb.read(8)
      }
      i = i + 1
    }
  }
  Ok({
    sample_rate,
    bit_rate,
    channels,
    frame_size,
    channel_mode,
    lfe_on,
    bitstream_id,
    sr_code,
    sr_shift,
    bitstream_mode,
    num_blocks,
    frame_type,
    substreamid,
    channel_map_present,
    channel_map,
    center_mix_level,
    surround_mix_level,
    center_mix_level_ltrt,
    surround_mix_level_ltrt,
    preferred_downmix,
    lfe_mix_level_exists,
    lfe_mix_level,
    dolby_surround_mode,
    dolby_surround_ex_mode,
    dolby_headphone_mode,
    eac3_extension_type_a,
    dialog_normalization,
    compression_exists,
    heavy_dynamic_range,
  })
}

///|
/// Parse one AC-3 or E-AC-3 frame header.
pub fn ac3_parse_header(data : Bytes) -> Result[Ac3Header, String] {
  ac3_parse_header_bits(BitReader::new(data))
}

///|
/// AC-3 acmod to native speaker mask, in the decoder's sample order
/// (`ff_ac3_channel_layouts` mapping used by the container writers).
pub fn ac3_channel_mask(header : Ac3Header) -> UInt32 {
  let base = match header.channel_mode {
    1 => 4U
    3 => 7U
    4 => 0x103U
    5 => 0x107U
    6 => 0x603U
    7 => 0x607U
    _ => 3U
  }
  base | (if header.lfe_on { 8U } else { 0U })
}
