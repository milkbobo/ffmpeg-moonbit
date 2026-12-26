// Moved to the restricted audio_decode package on 2026-12-08.
///|
/// WMA Lossless tile, predictor and channel reconstruction.

///|
///
/// Copyright (c) 2007 Baptiste Coudurier, Benjamin Larsson, Ulion
/// Copyright (c) 2008 - 2011 Sascha Sommer, Benjamin Larsson
/// Copyright (c) 2011 Andreas Öman
/// Copyright (c) 2011 - 2012 Mashiat Sarker Shakkhar
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
fn WmaLosslessDecoder::decode_subframe_length(
  self : WmaLosslessDecoder,
  offset : Int32,
) -> Result[Int32, String] {
  if offset == self.samples_per_frame - self.min_samples_per_subframe {
    return Ok(self.min_samples_per_subframe)
  }
  let ratio = self.gb.read(self.subframe_len_bits).reinterpret_as_int()
  let length = self.min_samples_per_subframe * (ratio + 1)
  if length < self.min_samples_per_subframe || length > self.samples_per_frame {
    return Err("wmalossless: broken subframe length")
  }
  Ok(length)
}

///|
fn WmaLosslessDecoder::decode_tilehdr(
  self : WmaLosslessDecoder,
) -> Result[Unit, String] {
  let num_samples = Array::make(wmall_max_channels, 0)
  let contains = Array::make(wmall_max_channels, false)
  let mut channels_for_cur_subframe = self.nb_channels
  let mut min_channel_len = 0
  for c in 0..<self.nb_channels {
    self.channel[c].num_subframes = 0
  }
  let tile_aligned = self.gb.read1() == 1U
  let fixed_layout = self.max_num_subframes == 1 || tile_aligned
  while true {
    let mut in_use = false
    for c in 0..<self.nb_channels {
      if num_samples[c] == min_channel_len {
        contains[c] = fixed_layout ||
          channels_for_cur_subframe == 1 ||
          min_channel_len ==
          self.samples_per_frame - self.min_samples_per_subframe ||
          self.gb.read1() == 1U
        in_use = in_use || contains[c]
      } else {
        contains[c] = false
      }
    }
    if !in_use {
      return Err("wmalossless: empty subframe")
    }
    let subframe_len = match self.decode_subframe_length(min_channel_len) {
      Ok(value) => value
      Err(error) => return Err(error)
    }
    min_channel_len += subframe_len
    for c in 0..<self.nb_channels {
      let channel = self.channel[c]
      if contains[c] {
        if channel.num_subframes >= wmall_max_subframes {
          return Err("wmalossless: too many subframes")
        }
        channel.subframe_len[channel.num_subframes] = subframe_len
        num_samples[c] += subframe_len
        channel.num_subframes += 1
        if num_samples[c] > self.samples_per_frame {
          return Err("wmalossless: channel sample count exceeds frame")
        }
      } else if num_samples[c] <= min_channel_len {
        if num_samples[c] < min_channel_len {
          channels_for_cur_subframe = 0
          min_channel_len = num_samples[c]
        }
        channels_for_cur_subframe += 1
      }
    }
    if min_channel_len >= self.samples_per_frame {
      break
    }
  }
  for c in 0..<self.nb_channels {
    let mut offset = 0
    for i in 0..<self.channel[c].num_subframes {
      self.channel[c].subframe_offsets[i] = offset
      offset += self.channel[c].subframe_len[i]
    }
  }
  Ok(())
}

///|
fn WmaLosslessDecoder::decode_ac_filter(self : WmaLosslessDecoder) -> Unit {
  self.acfilter_order = self.gb.read(4).reinterpret_as_int() + 1
  self.acfilter_scaling = self.gb.read(4).reinterpret_as_int()
  for i in 0..<self.acfilter_order {
    self.acfilter_coeffs[i] = wmall_i16(
      self.gb.read(self.acfilter_scaling).reinterpret_as_int() + 1,
    )
  }
}

///|
fn WmaLosslessDecoder::decode_mclms(self : WmaLosslessDecoder) -> Unit {
  self.mclms_order = (self.gb.read(4).reinterpret_as_int() + 1) * 2
  self.mclms_scaling = self.gb.read(4).reinterpret_as_int()
  if self.gb.read1() == 1U {
    let cbits = wmall_ceil_log2(self.mclms_scaling + 1)
    let send_coef_bits = self.gb.read(cbits).reinterpret_as_int() + 2
    let count = self.mclms_order * self.nb_channels * self.nb_channels
    for i in 0..<count {
      self.mclms_coeffs[i] = wmall_i16(
        self.gb.read(send_coef_bits).reinterpret_as_int(),
      )
    }
    for i in 0..<self.nb_channels {
      for c in 0..<i {
        self.mclms_coeffs_cur[i * self.nb_channels + c] = wmall_i16(
          self.gb.read(send_coef_bits).reinterpret_as_int(),
        )
      }
    }
  }
}

///|
fn WmaLosslessDecoder::decode_cdlms(
  self : WmaLosslessDecoder,
) -> Result[Unit, String] {
  let send_coef = self.gb.read1() == 1U
  for c in 0..<self.nb_channels {
    self.cdlms_ttl[c] = self.gb.read(3).reinterpret_as_int() + 1
    for i in 0..<self.cdlms_ttl[c] {
      let order = (self.gb.read(7).reinterpret_as_int() + 1) * 8
      if order > wmall_max_order {
        self.cdlms[0][0].order = 0
        return Err("wmalossless: CDLMS order exceeds 256")
      }
      self.cdlms[c][i].order = order
    }
    for i in 0..<self.cdlms_ttl[c] {
      self.cdlms[c][i].scaling = self.gb.read(4).reinterpret_as_int()
    }
    if send_coef {
      for i in 0..<self.cdlms_ttl[c] {
        let cdlms = self.cdlms[c][i]
        let cbits = wmall_ceil_log2(cdlms.order)
        cdlms.coefsend = self.gb.read(cbits).reinterpret_as_int() + 1
        let cbits = wmall_ceil_log2(cdlms.scaling + 1)
        cdlms.bitsend = self.gb.read(cbits).reinterpret_as_int() + 2
        let shift_l = 32 - cdlms.bitsend
        let shift_r = 32 - cdlms.scaling - 2
        for j in 0..<cdlms.coefsend {
          let value = self.gb.read(cdlms.bitsend) << shift_l >> shift_r
          cdlms.coefs[j] = wmall_i16(value.reinterpret_as_int())
        }
      }
    }
    for i in 0..<self.cdlms_ttl[c] {
      let cdlms = self.cdlms[c][i]
      for j in cdlms.order..<(cdlms.order + 8) {
        cdlms.coefs[j] = 0
      }
    }
  }
  Ok(())
}

///|
fn WmaLosslessDecoder::clear_codec_buffers(self : WmaLosslessDecoder) -> Unit {
  for i in 0..<self.acfilter_coeffs.length() {
    self.acfilter_coeffs[i] = 0
  }
  for c in 0..<self.nb_channels {
    for i in 0..<16 {
      self.acfilter_prevvalues[c][i] = 0
    }
  }
  for i in 0..<self.mclms_coeffs.length() {
    self.mclms_coeffs[i] = 0
  }
  for i in 0..<self.mclms_coeffs_cur.length() {
    self.mclms_coeffs_cur[i] = 0
  }
  for i in 0..<self.mclms_prevvalues.length() {
    self.mclms_prevvalues[i] = 0
  }
  for i in 0..<self.mclms_updates.length() {
    self.mclms_updates[i] = 0
  }
  for c in 0..<self.nb_channels {
    for i in 0..<self.cdlms_ttl[c] {
      let cdlms = self.cdlms[c][i]
      for j in 0..<cdlms.coefs.length() {
        cdlms.coefs[j] = 0
      }
      for j in 0..<cdlms.lms_prevvalues.length() {
        cdlms.lms_prevvalues[j] = 0
      }
      for j in 0..<cdlms.lms_updates.length() {
        cdlms.lms_updates[j] = 0
      }
    }
    self.ave_sum[c] = 0U
  }
}

///|
fn WmaLosslessDecoder::reset_codec(self : WmaLosslessDecoder) -> Unit {
  self.mclms_recent = self.mclms_order * self.nb_channels
  for c in 0..<self.nb_channels {
    for i in 0..<self.cdlms_ttl[c] {
      self.cdlms[c][i].recent = self.cdlms[c][i].order
    }
    self.channel[c].transient_counter = self.samples_per_frame
    self.transient[c] = true
    self.transient_pos[c] = 0
  }
}

///|
fn WmaLosslessDecoder::use_update_speed(
  self : WmaLosslessDecoder,
  channel : Int32,
  high : Bool,
) -> Unit {
  let speed = if high { 16 } else { 8 }
  if self.update_speed[channel] == speed {
    return
  }
  for i in 0..<self.cdlms_ttl[channel] {
    let cdlms = self.cdlms[channel][i]
    for j in 0..<cdlms.order {
      let index = if self.bV3RTM { cdlms.recent + j } else { j }
      cdlms.lms_updates[index] = if high {
        wmall_i16(cdlms.lms_updates[index] * 2)
      } else {
        wmall_i16(cdlms.lms_updates[index] / 2)
      }
    }
  }
  self.update_speed[channel] = speed
}

///|
fn WmaLosslessDecoder::lms_update(
  self : WmaLosslessDecoder,
  cdlms : WmallCdlms,
  input : Int32,
  channel : Int32,
) -> Unit {
  let order = cdlms.order
  let mut recent = cdlms.recent
  if recent > 0 {
    recent -= 1
  } else {
    for i in 0..<order {
      cdlms.lms_prevvalues[order + i] = cdlms.lms_prevvalues[i]
      cdlms.lms_updates[order + i] = cdlms.lms_updates[i]
    }
    recent = order - 1
  }
  let range = 1 << (self.bits_per_sample - 1)
  cdlms.lms_prevvalues[recent] = input.clamp(min=-range, max=range - 1)
  if self.bits_per_sample == 16 {
    cdlms.lms_prevvalues[recent] = wmall_i16(cdlms.lms_prevvalues[recent])
  }
  cdlms.lms_updates[recent] = wmall_i16(
    wmall_sign(input) * self.update_speed[channel],
  )
  cdlms.lms_updates[recent + (order >> 4)] = wmall_i16(
    cdlms.lms_updates[recent + (order >> 4)] >> 2,
  )
  cdlms.lms_updates[recent + (order >> 3)] = wmall_i16(
    cdlms.lms_updates[recent + (order >> 3)] >> 1,
  )
  for i in (recent + order)..<cdlms.lms_updates.length() {
    cdlms.lms_updates[i] = 0
  }
  cdlms.recent = recent
}

///|
fn WmaLosslessDecoder::revert_cdlms(
  self : WmaLosslessDecoder,
  channel : Int32,
  coef_begin : Int32,
  coef_end : Int32,
) -> Unit {
  let count = self.cdlms_ttl[channel]
  for ilms = count - 1; ilms >= 0; ilms = ilms - 1 {
    let cdlms = self.cdlms[channel][ilms]
    if cdlms.order <= 0 {
      continue
    }
    let aligned = if self.bits_per_sample == 16 {
      (cdlms.order + 15) & -16
    } else {
      (cdlms.order + 7) & -8
    }
    for icoef in coef_begin..<coef_end {
      let residue = self.channel_residues[channel][icoef]
      let sign = wmall_sign(residue)
      let dot = self.cdlms_dot(cdlms, aligned, sign)
      let pred = ((1 << cdlms.scaling >> 1).reinterpret_as_uint() +
      dot.reinterpret_as_uint()).reinterpret_as_int()
      let input = residue.reinterpret_as_uint() +
        (pred >> cdlms.scaling).reinterpret_as_uint()
      let input = input.reinterpret_as_int()
      self.lms_update(cdlms, input, channel)
      self.channel_residues[channel][icoef] = input
    }
  }
}

///|
fn WmaLosslessDecoder::mclms_predict(
  self : WmaLosslessDecoder,
  icoef : Int32,
  pred : Array[Int32],
) -> Unit {
  for channel in 0..<self.nb_channels {
    pred[channel] = 0
    if !self.is_channel_coded[channel] {
      continue
    }
    let mut sum = 0U
    for i in 0..<(self.mclms_order * self.nb_channels) {
      sum = sum +
        self.mclms_prevvalues[i + self.mclms_recent].reinterpret_as_uint() *
        self.mclms_coeffs[i + self.mclms_order * self.nb_channels * channel].reinterpret_as_uint()
    }
    for i in 0..<channel {
      sum = sum +
        self.channel_residues[i][icoef].reinterpret_as_uint() *
        self.mclms_coeffs_cur[i + self.nb_channels * channel].reinterpret_as_uint()
    }
    sum = sum + (1U << self.mclms_scaling >> 1)
    let value = (sum.reinterpret_as_int() >> self.mclms_scaling).reinterpret_as_uint()
    self.channel_residues[channel][icoef] = (self.channel_residues[channel][icoef].reinterpret_as_uint() +
    value).reinterpret_as_int()
    pred[channel] = value.reinterpret_as_int()
  }
}

///|
fn WmaLosslessDecoder::mclms_update(
  self : WmaLosslessDecoder,
  icoef : Int32,
  pred : Array[Int32],
) -> Unit {
  let order = self.mclms_order
  let channels = self.nb_channels
  for channel in 0..<channels {
    let error = (self.channel_residues[channel][icoef].reinterpret_as_uint() -
    pred[channel].reinterpret_as_uint()).reinterpret_as_int()
    if error > 0 {
      for i in 0..<(order * channels) {
        let at = i + channel * order * channels
        self.mclms_coeffs[at] = wmall_i16(
          self.mclms_coeffs[at] + self.mclms_updates[self.mclms_recent + i],
        )
      }
      for j in 0..<channel {
        let at = channel * channels + j
        self.mclms_coeffs_cur[at] = wmall_i16(
          self.mclms_coeffs_cur[at] +
          wmall_sign(self.channel_residues[j][icoef]),
        )
      }
    } else if error < 0 {
      for i in 0..<(order * channels) {
        let at = i + channel * order * channels
        self.mclms_coeffs[at] = wmall_i16(
          self.mclms_coeffs[at] - self.mclms_updates[self.mclms_recent + i],
        )
      }
      for j in 0..<channel {
        let at = channel * channels + j
        self.mclms_coeffs_cur[at] = wmall_i16(
          self.mclms_coeffs_cur[at] -
          wmall_sign(self.channel_residues[j][icoef]),
        )
      }
    }
  }
  for channel = channels - 1; channel >= 0; channel = channel - 1 {
    self.mclms_recent -= 1
    let range = 1 << (self.bits_per_sample - 1)
    self.mclms_prevvalues[self.mclms_recent] = self.channel_residues[channel][icoef].clamp(
      min=-range,
      max=range - 1,
    )
    self.mclms_updates[self.mclms_recent] = wmall_sign(
      self.channel_residues[channel][icoef],
    )
  }
  if self.mclms_recent == 0 {
    for i in 0..<(order * channels) {
      self.mclms_prevvalues[order * channels + i] = self.mclms_prevvalues[i]
      self.mclms_updates[order * channels + i] = self.mclms_updates[i]
    }
    self.mclms_recent = order * channels
  }
}

///|
fn WmaLosslessDecoder::revert_mclms(
  self : WmaLosslessDecoder,
  tile_size : Int32,
) -> Unit {
  let pred = Array::make(wmall_max_channels, 0)
  for icoef in 0..<tile_size {
    self.mclms_predict(icoef, pred)
    self.mclms_update(icoef, pred)
  }
}

///|
fn WmaLosslessDecoder::revert_inter_ch_decorr(
  self : WmaLosslessDecoder,
  tile_size : Int32,
) -> Unit {
  if self.nb_channels != 2 {
    return
  }
  if self.is_channel_coded[0] || self.is_channel_coded[1] {
    for i in 0..<tile_size {
      self.channel_residues[0][i] = (self.channel_residues[0][i].reinterpret_as_uint() -
      (self.channel_residues[1][i] >> 1).reinterpret_as_uint()).reinterpret_as_int()
      self.channel_residues[1][i] = (self.channel_residues[1][i].reinterpret_as_uint() +
      self.channel_residues[0][i].reinterpret_as_uint()).reinterpret_as_int()
    }
  }
}

///|
fn WmaLosslessDecoder::revert_acfilter(
  self : WmaLosslessDecoder,
  tile_size : Int32,
) -> Unit {
  for channel in 0..<self.nb_channels {
    let previous = self.acfilter_prevvalues[channel]
    for i in 0..<self.acfilter_order {
      let mut pred = 0
      for j in 0..<self.acfilter_order {
        let value = if i <= j {
          self.acfilter_coeffs[j].reinterpret_as_uint() *
          previous[j - i].reinterpret_as_uint()
        } else {
          self.channel_residues[channel][i - j - 1].reinterpret_as_uint() *
          self.acfilter_coeffs[j].reinterpret_as_uint()
        }
        pred = (pred.reinterpret_as_uint() + value).reinterpret_as_int()
      }
      let value = (pred >> self.acfilter_scaling).reinterpret_as_uint()
      self.channel_residues[channel][i] = (self.channel_residues[channel][i].reinterpret_as_uint() +
      value).reinterpret_as_int()
    }
    for i in self.acfilter_order..<tile_size {
      let mut pred = 0
      for j in 0..<self.acfilter_order {
        let value = self.channel_residues[channel][i - j - 1].reinterpret_as_uint() *
          self.acfilter_coeffs[j].reinterpret_as_uint()
        pred = (pred.reinterpret_as_uint() + value).reinterpret_as_int()
      }
      let value = (pred >> self.acfilter_scaling).reinterpret_as_uint()
      self.channel_residues[channel][i] = (self.channel_residues[channel][i].reinterpret_as_uint() +
      value).reinterpret_as_int()
    }
    for j = self.acfilter_order - 1; j >= 0; j = j - 1 {
      if tile_size <= j {
        previous[j] = previous[j - tile_size]
      } else {
        previous[j] = self.channel_residues[channel][tile_size - j - 1]
      }
    }
  }
}

///|
fn WmaLosslessDecoder::decode_channel_residues(
  self : WmaLosslessDecoder,
  channel : Int32,
  tile_size : Int32,
) -> Unit {
  self.transient[channel] = self.gb.read1() == 1U
  if self.transient[channel] {
    self.transient_pos[channel] = self.gb
      .read(wma_log2(tile_size))
      .reinterpret_as_int()
    if self.transient_pos[channel] != 0 {
      self.transient[channel] = false
    }
    self.channel[channel].transient_counter = self.channel[channel].transient_counter.max(
      self.samples_per_frame / 2,
    )
  } else if self.channel[channel].transient_counter != 0 {
    self.transient[channel] = true
  }
  if self.seekable_tile {
    let mean = self.gb.read(self.bits_per_sample)
    self.ave_sum[channel] = mean << (self.movave_scaling + 1)
  }
  let mut i = 0
  if self.seekable_tile {
    let bits = self.bits_per_sample +
      (if self.do_inter_ch_decorr { 1 } else { 0 })
    self.channel_residues[channel][0] = self.gb.read_signed(bits)
    i = 1
  }
  while i < tile_size {
    let mut quo = 0U
    while self.gb.read1() == 1U {
      quo += 1U
      if self.gb.size_bits - self.gb.index <= 0 {
        return
      }
    }
    if quo >= 32U {
      quo += self.gb.read_long(self.gb.read(5).reinterpret_as_int() + 1)
    }
    let mean = (self.ave_sum[channel] + (1U << self.movave_scaling)) >>
      (self.movave_scaling + 1)
    let residue = if mean <= 1U {
      quo
    } else {
      let bits = wmall_ceil_log2(mean.reinterpret_as_int())
      let rem = self.gb.read_long(bits)
      (quo << bits) + rem
    }
    self.ave_sum[channel] = residue +
      self.ave_sum[channel] -
      (self.ave_sum[channel] >> self.movave_scaling)
    self.channel_residues[channel][i] = ((residue >> 1) ^ (0U - (residue & 1U))).reinterpret_as_int()
    i += 1
  }
}

///|
fn WmaLosslessDecoder::skip_lpc(self : WmaLosslessDecoder) -> Unit {
  let order = self.gb.read(5).reinterpret_as_int() + 1
  let scaling = self.gb.read(4).reinterpret_as_int()
  let integer_bits = self.gb.read(3).reinterpret_as_int() + 1
  let bits = scaling + integer_bits
  for _channel in 0..<self.nb_channels {
    for _i in 0..<order {
      let _ = self.gb.read_signed(bits)
    }
  }
}

///|
fn WmaLosslessDecoder::decode_subframe(
  self : WmaLosslessDecoder,
  output : Array[Array[Int32]],
  output_counts : Array[Int32],
) -> Result[Bool, String] {
  let mut offset = self.samples_per_frame
  let mut subframe_len = self.samples_per_frame
  let mut total_samples = self.samples_per_frame * self.nb_channels
  for i in 0..<self.nb_channels {
    if offset > self.channel[i].decoded_samples {
      offset = self.channel[i].decoded_samples
      subframe_len = self.channel[i].subframe_len[self.channel[i].cur_subframe]
    }
  }
  self.channels_for_cur_subframe = 0
  for i in 0..<self.nb_channels {
    let channel = self.channel[i]
    total_samples -= channel.decoded_samples
    if offset == channel.decoded_samples &&
      subframe_len == channel.subframe_len[channel.cur_subframe] {
      total_samples -= channel.subframe_len[channel.cur_subframe]
      channel.decoded_samples += channel.subframe_len[channel.cur_subframe]
      self.channel_indexes_for_cur_subframe[self.channels_for_cur_subframe] = i
      self.channels_for_cur_subframe += 1
    }
  }
  if total_samples == 0 {
    self.parsed_all_subframes = true
  }
  self.subframe_offset = self.gb.index
  self.seekable_tile = self.gb.read1() == 1U
  if self.seekable_tile {
    self.clear_codec_buffers()
    self.do_arith_coding = self.gb.read1() == 1U
    if self.do_arith_coding {
      return Err("wmalossless: arithmetic coding is not supported")
    }
    self.do_ac_filter = self.gb.read1() == 1U
    self.do_inter_ch_decorr = self.gb.read1() == 1U
    self.do_mclms = self.gb.read1() == 1U
    if self.do_ac_filter {
      self.decode_ac_filter()
    }
    if self.do_mclms {
      self.decode_mclms()
    }
    match self.decode_cdlms() {
      Ok(_) => ()
      Err(error) => return Err(error)
    }
    self.movave_scaling = self.gb.read(3).reinterpret_as_int()
    self.quant_stepsize = self.gb.read(8).reinterpret_as_int() + 1
    self.reset_codec()
  }
  let rawpcm_tile = self.gb.read1() == 1U
  if !rawpcm_tile && self.cdlms[0][0].order == 0 {
    return Ok(false)
  }
  for i in 0..<self.nb_channels {
    self.is_channel_coded[i] = true
  }
  if !rawpcm_tile {
    for i in 0..<self.nb_channels {
      self.is_channel_coded[i] = self.gb.read1() == 1U
    }
    if self.bV3RTM && self.gb.read1() == 1U {
      self.skip_lpc()
    }
  }
  if self.gb.size_bits - self.gb.index < 1 {
    return Err("wmalossless: truncated subframe")
  }
  let padding_zeroes = if self.gb.read1() == 1U {
    self.gb.read(5).reinterpret_as_int()
  } else {
    0
  }
  if rawpcm_tile {
    let bits = self.bits_per_sample - padding_zeroes
    if bits <= 0 {
      return Err("wmalossless: invalid raw PCM padding")
    }
    for channel in 0..<self.nb_channels {
      for i in 0..<subframe_len {
        self.channel_residues[channel][i] = self.gb.read_signed(bits)
      }
    }
  } else {
    if self.bits_per_sample < padding_zeroes {
      return Err("wmalossless: invalid padding")
    }
    for channel in 0..<self.nb_channels {
      if self.is_channel_coded[channel] {
        self.decode_channel_residues(channel, subframe_len)
        self.use_update_speed(channel, self.seekable_tile)
        self.revert_cdlms(channel, 0, subframe_len)
      } else {
        for i in 0..<subframe_len {
          self.channel_residues[channel][i] = 0
        }
      }
    }
    if self.do_mclms {
      self.revert_mclms(subframe_len)
    }
    if self.do_inter_ch_decorr {
      self.revert_inter_ch_decorr(subframe_len)
    }
    if self.do_ac_filter {
      self.revert_acfilter(subframe_len)
    }
    if self.quant_stepsize != 1 {
      for channel in 0..<self.nb_channels {
        for i in 0..<subframe_len {
          self.channel_residues[channel][i] = (self.channel_residues[channel][i].reinterpret_as_uint() *
          self.quant_stepsize.reinterpret_as_uint()).reinterpret_as_int()
        }
      }
    }
  }
  for i in 0..<self.channels_for_cur_subframe {
    let channel = self.channel_indexes_for_cur_subframe[i]
    let length = self.channel[channel].subframe_len[self.channel[channel].cur_subframe]
    for j in 0..<length {
      let value = if self.bits_per_sample == 16 {
        wmall_i16(self.channel_residues[channel][j] * (1 << padding_zeroes))
      } else {
        (self.channel_residues[channel][j].reinterpret_as_uint() *
        (256U << padding_zeroes)).reinterpret_as_int()
      }
      output[channel][output_counts[channel]] = value
      output_counts[channel] += 1
    }
  }
  for i in 0..<self.channels_for_cur_subframe {
    let channel = self.channel_indexes_for_cur_subframe[i]
    self.channel[channel].cur_subframe += 1
  }
  Ok(true)
}

///|
/// `scalarproduct_and_madd_int16/_int32` over one aligned-order CDLMS
/// filter: returns `Σ coef[i] * prev[i]` and adapts the coefficients by
/// `sign`. The SIMD port is `lossless_audiodsp_v128` (upstream
/// `x86/lossless_audiodsp.asm`); other targets keep the scalar loop.
#cfg(any(target="native", target="wasm"))
fn WmaLosslessDecoder::cdlms_dot(
  self : WmaLosslessDecoder,
  cdlms : WmallCdlms,
  aligned : Int32,
  sign : Int32,
) -> Int32 {
  let recent = cdlms.recent
  if self.bits_per_sample == 16 {
    @lossless_audiodsp_v128.wmall_sp_and_madd_i16_v128(
      cdlms.coefs,
      cdlms.lms_prevvalues,
      cdlms.lms_updates,
      recent,
      recent,
      aligned,
      sign,
    )
  } else {
    @lossless_audiodsp_v128.wmall_sp_and_madd_i32_v128(
      cdlms.coefs,
      cdlms.lms_prevvalues,
      cdlms.lms_updates,
      recent,
      recent,
      aligned,
      sign,
    )
  }
}

///|
#cfg(not(any(target="native", target="wasm")))
fn WmaLosslessDecoder::cdlms_dot(
  self : WmaLosslessDecoder,
  cdlms : WmallCdlms,
  aligned : Int32,
  sign : Int32,
) -> Int32 {
  let mut pred : Int32 = 0
  for i in 0..<aligned {
    let coef = wmall_i16(cdlms.coefs[i])
    let previous = if self.bits_per_sample == 16 {
      wmall_i16(cdlms.lms_prevvalues[cdlms.recent + i])
    } else {
      cdlms.lms_prevvalues[cdlms.recent + i]
    }
    let update = wmall_i16(cdlms.lms_updates[cdlms.recent + i])
    let product = if self.bits_per_sample == 16 {
      (coef * previous).reinterpret_as_uint()
    } else {
      coef.reinterpret_as_uint() * previous.reinterpret_as_uint()
    }
    pred = (pred.reinterpret_as_uint() + product).reinterpret_as_int()
    cdlms.coefs[i] = wmall_i16(coef + sign * update)
  }
  pred
}
