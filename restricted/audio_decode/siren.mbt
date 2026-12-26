// Moved to the restricted audio_decode package on 2026-12-08.
///|
/// Microsoft Siren14/16 decoder, ported from FFmpeg 9.0.3 `siren.c`.
/// Copyright (c) 2012 Youness Alaoui <kakaroto@kakaroto.homelinux.net>
/// Copyright (c) 2018 Paul B Mahol
/// Copyright (c) 2019 Lynne <dev@lynne.ee>
/// Original FFmpeg code is LGPL-2.1-or-later.

///|
let siren_frame_size : Int32 = 320

///|
let siren_region_size : Int32 = 20

///|
let siren_max_regions : Int32 = 14

///|
fn siren_add(a : Double, b : Double) -> Double {
  siren_f32(a + b)
}

///|
fn siren_sub(a : Double, b : Double) -> Double {
  siren_f32(a - b)
}

///|
fn siren_mul(a : Double, b : Double) -> Double {
  siren_f32(a * b)
}

///|
pub struct SirenDecoder {
  microsoft : Bool
  sample_rate : Int32
  bits_per_frame : Int32
  sample_rate_bits : Int32
  checksum_bits : Int32
  esf_adjustment : Int32
  scale_factor : Int32
  mut gb : BitReader
  mut dw1 : Int32
  mut dw2 : Int32
  mut dw3 : Int32
  mut dw4 : Int32
  absolute_region_power_index : Array[Int32]
  decoder_standard_deviation : Array[Double]
  power_categories : Array[Int32]
  category_balance : Array[Int32]
  mut vector_error : Bool
  standard_deviation : Array[Double]
  backup_frame : Array[Double]
  imdct_in : Array[Double]
  mut imdct_out : Array[Double]
  mut imdct_prev : Array[Double]
  window : Array[Double]
  tx_scale : Double
}

///|
pub fn SirenDecoder::new(
  microsoft : Bool,
  sample_rate : Int32,
) -> Result[SirenDecoder, String] {
  if sample_rate <= 0 {
    return Err("siren: invalid sample rate")
  }
  let bits_per_frame = if microsoft { sample_rate / 50 } else { 0 }
  if microsoft && bits_per_frame <= 0 {
    return Err("siren: invalid Microsoft Siren frame size")
  }
  let standard_deviation = siren_standard_deviation.copy()
  let window = siren_window.copy()
  Ok({
    microsoft,
    sample_rate,
    bits_per_frame,
    sample_rate_bits: if microsoft {
      2
    } else {
      0
    },
    checksum_bits: if microsoft {
      4
    } else {
      0
    },
    esf_adjustment: if microsoft {
      -2
    } else {
      7
    },
    scale_factor: if microsoft {
      1
    } else {
      22
    },
    gb: BitReader::new(b""),
    dw1: 1,
    dw2: 1,
    dw3: 1,
    dw4: 1,
    absolute_region_power_index: Array::make(32, 0),
    decoder_standard_deviation: Array::make(32, 0.0),
    power_categories: Array::make(32, 0),
    category_balance: Array::make(32, 0),
    vector_error: false,
    standard_deviation,
    backup_frame: Array::make(siren_frame_size, 0.0),
    imdct_in: Array::make(siren_frame_size, 0.0),
    imdct_out: Array::make(siren_frame_size, 0.0),
    imdct_prev: Array::make(siren_frame_size, 0.0),
    window,
    tx_scale: siren_f32(1.0 / (22.0 * 32768.0)),
  })
}

///|
/// Bytes consumed per Microsoft Siren frame, or zero for whole-packet Siren.
pub fn SirenDecoder::frame_bytes(self : SirenDecoder) -> Int32 {
  if self.microsoft {
    self.bits_per_frame / 8
  } else {
    0
  }
}

///|
pub fn SirenDecoder::decode_packet(
  self : SirenDecoder,
  data : Bytes,
) -> Result[(Int32, Array[Double]?), String] {
  if self.microsoft {
    let bytes_per_frame = self.bits_per_frame / 8
    if data.length() < bytes_per_frame {
      return Err("siren: input packet too small")
    }
    self.gb = BitReader::with_size(data, self.bits_per_frame)
  } else {
    self.gb = BitReader::new(data)
  }
  self.gb.skip(self.sample_rate_bits)
  match self.decode_envelope() {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  let rate_control = self.gb.read(4).reinterpret_as_int()
  match self.categorize_regions(self.gb.bits_left() - self.checksum_bits) {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  for i in 0..<rate_control {
    let region = self.category_balance[i]
    self.power_categories[region] += 1
  }
  let _ = self.decode_coefficients()
  if self.vector_error && !self.microsoft {
    return Err("siren: invalid vector data")
  }
  let mut frame_error = self.vector_error
  if self.gb.bits_left() - self.checksum_bits > 0 {
    while self.gb.bits_left() - self.checksum_bits > 0 {
      if self.gb.read1() == 0U {
        frame_error = true
      }
    }
  } else if self.gb.bits_left() - self.checksum_bits < 0 &&
    rate_control + 1 < 16 {
    frame_error = true
  }
  for i in 0..<siren_max_regions {
    let power = self.absolute_region_power_index[i]
    if power > 33 || power < -31 {
      frame_error = true
    }
  }
  if frame_error {
    for i in 0..<(siren_max_regions * siren_region_size) {
      self.imdct_in[i] = self.backup_frame[i]
      self.backup_frame[i] = 0.0
    }
  } else {
    for i in 0..<(siren_max_regions * siren_region_size) {
      self.backup_frame[i] = self.imdct_in[i]
    }
  }
  for i in 0..<siren_frame_size {
    if (i & 1) == 0 {
      self.imdct_in[i] = siren_f32(-self.imdct_in[i])
    }
  }
  let samples = self.synthesize()
  let previous = self.imdct_out
  self.imdct_out = self.imdct_prev
  self.imdct_prev = previous
  let consumed = if self.microsoft {
    self.bits_per_frame / 8
  } else {
    data.length()
  }
  Ok((consumed, Some(samples)))
}

///|
pub fn SirenDecoder::flush(self : SirenDecoder) -> Unit {
  for i in 0..<siren_frame_size {
    self.backup_frame[i] = 0.0
    self.imdct_prev[i] = 0.0
    self.imdct_out[i] = 0.0
  }
  self.dw1 = 1
  self.dw2 = 1
  self.dw3 = 1
  self.dw4 = 1
}
