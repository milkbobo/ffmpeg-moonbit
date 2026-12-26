// Moved to the restricted audio_decode package on 2026-12-08.
///|
/// Siren envelope, rate-control and vector entropy decoding.

///|
///
/// Copyright (c) 2012 Youness Alaoui <kakaroto@kakaroto.homelinux.net>
/// Copyright (c) 2018 Paul B Mahol
/// Copyright (c) 2019 Lynne <dev@lynne.ee>
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
fn SirenDecoder::decode_envelope(self : SirenDecoder) -> Result[Unit, String] {
  let mut power = self.gb.read(5).reinterpret_as_int() - self.esf_adjustment
  power = power.clamp(min=-24, max=39)
  self.absolute_region_power_index[0] = power
  self.decoder_standard_deviation[0] = self.standard_deviation[power + 24]
  for i in 1..<siren_max_regions {
    let mut index = 0
    while true {
      if self.gb.bits_left() < 4 + siren_max_regions - i + self.checksum_bits {
        return Err("siren: truncated envelope")
      }
      let bit = self.gb.read1().reinterpret_as_int()
      let pair = siren_differential_tree[i - 1][index]
      index = if bit == 0 { pair.0 } else { pair.1 }
      if index <= 0 {
        break
      }
    }
    power = (self.absolute_region_power_index[i - 1] - index - 12).clamp(
      min=-24,
      max=39,
    )
    self.absolute_region_power_index[i] = power
    self.decoder_standard_deviation[i] = self.standard_deviation[power + 24]
  }
  Ok(())
}

///|
fn SirenDecoder::categorize_regions(
  self : SirenDecoder,
  available_bits : Int32,
) -> Result[Unit, String] {
  let max_categories = Array::make(28, 0)
  let min_categories = Array::make(28, 0)
  // The final balance spans the max writes below index 16 and min writes above it.
  let balances = Array::make(64, 0)
  let mut offset = -32
  let mut delta = 32
  while delta > 0 {
    let mut expected_bits = 0
    for region in 0..<siren_max_regions {
      let category = ((
        delta + offset - self.absolute_region_power_index[region]
      ) >>
      1).clamp(min=0, max=7)
      self.power_categories[region] = category
      expected_bits += siren_expected_bits[category]
    }
    if expected_bits >= available_bits - 32 {
      offset += delta
    }
    delta /= 2
  }
  let mut expected_bits = 0
  for region in 0..<siren_max_regions {
    let category = ((offset - self.absolute_region_power_index[region]) >> 1).clamp(
      min=0,
      max=7,
    )
    max_categories[region] = category
    min_categories[region] = category
    self.power_categories[region] = category
    expected_bits += siren_expected_bits[category]
  }
  let mut min_bits = expected_bits
  let mut max_bits = expected_bits
  let mut min_pos = 16
  let mut max_pos = 16
  let mut raw_min_index = 0
  let mut raw_max_index = 0
  for _ in 0..<15 {
    if min_bits + max_bits > available_bits * 2 {
      let mut raw_value = -99
      for region = siren_max_regions - 1; region >= 0; region = region - 1 {
        if min_categories[region] < 7 {
          let value = offset -
            self.absolute_region_power_index[region] -
            2 * min_categories[region]
          if value > raw_value {
            raw_value = value
            raw_min_index = region
          }
        }
      }
      if raw_value == -99 {
        return Err("siren: invalid minimum rate categories")
      }
      balances[min_pos] = raw_min_index
      min_pos += 1
      let category = min_categories[raw_min_index]
      min_bits += siren_expected_bits[category + 1] -
        siren_expected_bits[category]
      min_categories[raw_min_index] += 1
    } else {
      let mut raw_value = 99
      for region in 0..<siren_max_regions {
        if max_categories[region] > 0 {
          let value = offset -
            self.absolute_region_power_index[region] -
            2 * max_categories[region]
          if value < raw_value {
            raw_value = value
            raw_max_index = region
          }
        }
      }
      if raw_value == 99 {
        return Err("siren: invalid maximum rate categories")
      }
      max_pos -= 1
      balances[max_pos] = raw_max_index
      let category = max_categories[raw_max_index]
      max_bits += siren_expected_bits[category - 1] -
        siren_expected_bits[category]
      max_categories[raw_max_index] -= 1
    }
  }
  for region in 0..<siren_max_regions {
    self.power_categories[region] = max_categories[region]
  }
  for i in 0..<15 {
    self.category_balance[i] = balances[max_pos + i]
  }
  Ok(())
}

///|
fn SirenDecoder::get_dw(self : SirenDecoder) -> Int32 {
  let mut value = self.dw1 + self.dw4
  if (value & 0x8000) != 0 {
    value += 1
  }
  self.dw1 = self.dw2
  self.dw2 = self.dw3
  self.dw3 = self.dw4
  self.dw4 = value
  value
}

///|
fn SirenDecoder::decode_coefficients(self : SirenDecoder) -> Int32 {
  self.vector_error = false
  let mut error = false
  for region in 0..<siren_max_regions {
    let mut category = self.power_categories[region]
    let mut base = region * siren_region_size
    if category >= 0 && category < 7 {
      let tree = siren_decoder_trees[category]
      for _ in 0..<siren_number_of_vectors[category] {
        let mut index = 0
        while (index & 1) == 0 {
          if self.gb.bits_left() - self.checksum_bits <= 0 {
            error = true
            break
          }
          let bit = self.gb.read1().reinterpret_as_int()
          let next = index + bit
          if next >= tree.length() {
            error = true
            break
          }
          index = tree[next].to_int()
        }
        index = index >> 1
        if error {
          break
        }
        for _ in 0..<siren_vector_dimension[category] {
          let mask = (1 << siren_index_table[category]) - 1
          let mut decoded = siren_mlt_quant[category][index & mask]
          index = index >> siren_index_table[category]
          if decoded != 0.0 {
            if self.gb.bits_left() - self.checksum_bits <= 0 {
              error = true
              break
            }
            let deviation = self.decoder_standard_deviation[region]
            decoded = if self.gb.read1() == 0U {
              siren_mul(decoded, -deviation)
            } else {
              siren_mul(decoded, deviation)
            }
          }
          self.imdct_in[base] = siren_mul(
            decoded,
            self.scale_factor.to_double(),
          )
          base += 1
        }
        if error {
          break
        }
      }
      if error {
        for later in (region + 1)..<siren_max_regions {
          self.power_categories[later] = 7
        }
        category = 7
      }
    }
    let mut count = 0
    let mut noise = 0.0
    if category == 5 && self.microsoft {
      for j in 0..<siren_region_size {
        let value = self.imdct_in[region * siren_region_size + j]
        if value != 0.0 {
          count += 1
          if value.abs() >
            siren_mul(2.0, self.decoder_standard_deviation[region]) {
            count += 3
          }
        }
      }
      if count >= siren_noise_category5.length() {
        error = true
        break
      }
      noise = siren_mul(
        self.decoder_standard_deviation[region],
        siren_noise_category5[count],
      )
    } else if category == 5 || category == 6 {
      for j in 0..<siren_region_size {
        if self.imdct_in[region * siren_region_size + j] != 0.0 {
          count += 1
        }
      }
      let table = if category == 5 {
        siren_noise_category5
      } else {
        siren_noise_category6
      }
      noise = siren_mul(self.decoder_standard_deviation[region], table[count])
    } else if category == 7 {
      noise = siren_mul(self.decoder_standard_deviation[region], 0.70711)
    }
    if category == 5 || category == 6 || category == 7 {
      let mut dw1 = self.get_dw()
      let mut dw2 = self.get_dw()
      let mut at = region * siren_region_size
      for _ in 0..<10 {
        if category == 7 || self.imdct_in[at] == 0.0 {
          self.imdct_in[at] = if (dw1 & 1) != 0 { noise } else { -noise }
        }
        at += 1
        dw1 = dw1 >> 1
        if category == 7 || self.imdct_in[at] == 0.0 {
          self.imdct_in[at] = if (dw2 & 1) != 0 { noise } else { -noise }
        }
        at += 1
        dw2 = dw2 >> 1
      }
    }
  }
  self.vector_error = error
  if error {
    -1
  } else {
    self.gb.bits_left() - self.checksum_bits
  }
}
