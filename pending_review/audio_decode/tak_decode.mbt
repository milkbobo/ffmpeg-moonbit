// Moved to pending_review/audio_decode on 2026-12-08.
///|
/// TAK 16-bit mono/stereo decoder, ported from FFmpeg 9.0.3 `takdec.c`.
/// Copyright (c) 2012 Paul B Mahol
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
pub struct TakAudio {
  sample_rate : Int32
  channels : Int32
  bits : Int32
  samples : Array[Int32]
}

///|
pub struct TakDecoder {
  mut info : TakStreamInfo
  mut uval : Int32
  mut subframe_scale : Int32
  mut nb_samples : Int32
  predictors : Array[Int32]
  coding_mode : Array[Int32]
  filter : Array[Int32]
  residues : Array[Int32]
  lpc_mode : Array[Int32]
  sample_shift : Array[Int32]
}

///|
fn tak_copy_info(info : TakStreamInfo) -> TakStreamInfo {
  {
    flags: info.flags,
    codec: info.codec,
    data_type: info.data_type,
    sample_rate: info.sample_rate,
    channels: info.channels,
    bps: info.bps,
    frame_num: info.frame_num,
    frame_samples: info.frame_samples,
    last_frame_samples: info.last_frame_samples,
    samples: info.samples,
  }
}

///|
fn tak_validate_info(info : TakStreamInfo) -> Result[Unit, String] {
  if info.codec != 2 {
    return Err("tak: unsupported codec type \{info.codec}")
  }
  if info.data_type != 0 {
    return Err("tak: unsupported data type \{info.data_type}")
  }
  if info.channels < 1 || info.channels > 2 {
    return Err("tak: only mono and stereo are supported")
  }
  if info.bps != 16 {
    return Err("tak: only 16-bit samples are supported")
  }
  if info.sample_rate <= 0 || info.frame_samples <= 0 {
    return Err("tak: invalid stream parameters")
  }
  Ok(())
}

///|
fn tak_rate_params(rate : Int32) -> (Int32, Int32) {
  let shift = if rate < 11025 {
    3
  } else if rate < 22050 {
    2
  } else if rate < 44100 {
    1
  } else {
    0
  }
  let aligned = (((rate + 511) >> 9) + 3) & -4
  (aligned << shift, aligned << 1)
}

///|
/// Create a decoder from parsed STREAMINFO metadata.
pub fn TakDecoder::new(info : TakStreamInfo) -> Result[TakDecoder, String] {
  match tak_validate_info(info) {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  let (uval, subframe_scale) = tak_rate_params(info.sample_rate)
  Ok({
    info: tak_copy_info(info),
    uval,
    subframe_scale,
    nb_samples: 0,
    predictors: Array::make(256, 0),
    coding_mode: Array::make(128, 0),
    filter: Array::make(256, 0),
    residues: Array::make(544, 0),
    lpc_mode: Array::make(2, 0),
    sample_shift: Array::make(2, 0),
  })
}

///|
fn tak_decode_lpc(
  coeffs : Array[Int32],
  start : Int32,
  mode : Int32,
  length : Int32,
) -> Unit {
  if length < 2 {
    return
  }
  if mode == 1 {
    let mut a1 = coeffs[start].reinterpret_as_uint()
    let mut at = start + 1
    let mut i = 0
    while i < (length - 1) >> 1 {
      coeffs[at] = (coeffs[at].reinterpret_as_uint() + a1).reinterpret_as_int()
      coeffs[at + 1] = (coeffs[at + 1].reinterpret_as_uint() +
      coeffs[at].reinterpret_as_uint()).reinterpret_as_int()
      a1 = coeffs[at + 1].reinterpret_as_uint()
      at += 2
      i += 1
    }
    if ((length - 1) & 1) != 0 {
      coeffs[at] = (coeffs[at].reinterpret_as_uint() + a1).reinterpret_as_int()
    }
  } else if mode == 2 {
    let mut a1 = coeffs[start + 1].reinterpret_as_uint()
    let mut a2 = a1 + coeffs[start].reinterpret_as_uint()
    coeffs[start + 1] = a2.reinterpret_as_int()
    if length > 2 {
      let mut at = start + 2
      let mut i = 0
      while i < (length - 2) >> 1 {
        let a3 = coeffs[at].reinterpret_as_uint() + a1
        let a4 = a3 + a2
        coeffs[at] = a4.reinterpret_as_int()
        a1 = coeffs[at + 1].reinterpret_as_uint() + a3
        a2 = a1 + a4
        coeffs[at + 1] = a2.reinterpret_as_int()
        at += 2
        i += 1
      }
      if (length & 1) != 0 {
        coeffs[at] = (coeffs[at].reinterpret_as_uint() + a1 + a2).reinterpret_as_int()
      }
    }
  } else if mode == 3 {
    let a1 = coeffs[start + 1].reinterpret_as_uint()
    let a2 = a1 + coeffs[start].reinterpret_as_uint()
    coeffs[start + 1] = a2.reinterpret_as_int()
    if length > 2 {
      let mut a3 = coeffs[start + 2].reinterpret_as_uint()
      let mut a4 = a3 + a1
      let mut a5 = a4 + a2
      coeffs[start + 2] = a5.reinterpret_as_int()
      let mut at = start + 3
      for _ in 0..<(length - 3) {
        a3 += coeffs[at].reinterpret_as_uint()
        a4 += a3
        a5 += a4
        coeffs[at] = a5.reinterpret_as_int()
        at += 1
      }
    }
  }
}

///|
fn tak_decode_segment(
  bits : TakBits,
  mode : Int32,
  decoded : Array[Int32],
  off : Int32,
  length : Int32,
) -> Result[Unit, String] {
  if mode == 0 {
    for i in 0..<length {
      decoded[off + i] = 0
    }
    return Ok(())
  }
  if mode < 0 || mode > tak_xcodes.length() {
    return Err("tak: invalid entropy mode")
  }
  let code = tak_xcodes[mode - 1]
  for i in 0..<length {
    let mut x = bits.read(code.init)
    if x >= code.escape.reinterpret_as_uint() && bits.read1() == 1U {
      x = x | (1U << code.init)
      if x >= code.aescape.reinterpret_as_uint() {
        let scale = tak_unary_one(bits, 9)
        if scale == 9 {
          let mut scale_bits = bits.read(3).reinterpret_as_int()
          if scale_bits > 0 {
            if scale_bits == 7 {
              scale_bits += bits.read(5).reinterpret_as_int()
              if scale_bits > 29 {
                return Err("tak: invalid escape scale")
              }
            }
            let scale_value = bits.read(scale_bits) + 1U
            x += code.scale.reinterpret_as_uint() * scale_value
          }
          x += code.bias.reinterpret_as_uint()
        } else {
          x += code.scale.reinterpret_as_uint() * scale.reinterpret_as_uint() -
            code.escape.reinterpret_as_uint()
        }
      } else {
        x -= code.escape.reinterpret_as_uint()
      }
    }
    decoded[off + i] = ((x >> 1) ^ (0U - (x & 1U))).reinterpret_as_int()
  }
  if bits.failed {
    return Err("tak: truncated residual data")
  }
  Ok(())
}

///|
fn TakDecoder::decode_residues(
  self : TakDecoder,
  bits : TakBits,
  decoded : Array[Int32],
  off : Int32,
  length : Int32,
) -> Result[Unit, String] {
  if length > self.nb_samples || length < 0 {
    return Err("tak: invalid residual length")
  }
  if bits.read1() == 1U {
    let mut wlength = length / self.uval
    let mut rval = length - wlength * self.uval
    if rval < self.uval / 2 {
      rval += self.uval
    } else {
      wlength += 1
    }
    if wlength <= 1 || wlength > 128 {
      return Err("tak: invalid residual window count")
    }
    self.coding_mode[0] = bits.read(6).reinterpret_as_int()
    for i in 1..<wlength {
      let code = tak_unary_one(bits, 6)
      let mut mode = self.coding_mode[i - 1]
      if code == 6 {
        mode = bits.read(6).reinterpret_as_int()
      } else if code >= 3 && code <= 5 {
        let sign = bits.read1().reinterpret_as_int()
        mode += (-sign ^ (code - 1)) + sign
      } else if code == 2 {
        mode += 1
      } else if code == 1 {
        mode -= 1
      }
      self.coding_mode[i] = mode
    }
    let mut i = 0
    let mut cursor = off
    while i < wlength {
      let mut segment_length = 0
      let mode = self.coding_mode[i]
      while true {
        segment_length += if i >= wlength - 1 { rval } else { self.uval }
        i += 1
        if i == wlength || self.coding_mode[i] != mode {
          break
        }
      }
      match tak_decode_segment(bits, mode, decoded, cursor, segment_length) {
        Ok(_) => ()
        Err(error) => return Err(error)
      }
      cursor += segment_length
    }
  } else {
    let mode = bits.read(6).reinterpret_as_int()
    match tak_decode_segment(bits, mode, decoded, off, length) {
      Ok(_) => ()
      Err(error) => return Err(error)
    }
  }
  Ok(())
}

///|
fn TakDecoder::decode_subframe(
  self : TakDecoder,
  bits : TakBits,
  decoded : Array[Int32],
  off : Int32,
  subframe_size : Int32,
  prev_subframe_size : Int32,
) -> Result[Unit, String] {
  let first_bit = bits.read1()
  if first_bit == 0U {
    return self.decode_residues(bits, decoded, off, subframe_size)
  }
  let sizes : Array[Int32] = [
    4, 8, 12, 16, 24, 32, 48, 64, 80, 96, 128, 160, 192, 224, 256, 0,
  ]
  let order = sizes[bits.read(4).reinterpret_as_int()]
  let mut start = off
  let mut size = subframe_size
  if prev_subframe_size > 0 && bits.read1() == 1U {
    if order > prev_subframe_size || start < order {
      return Err("tak: invalid warm start")
    }
    start -= order
    size += order
  } else {
    if order <= 0 || order > size {
      return Err("tak: invalid predictor order")
    }
    let lpc_mode = bits.read(2).reinterpret_as_int()
    if lpc_mode > 2 {
      return Err("tak: invalid LPC mode")
    }
    match self.decode_residues(bits, decoded, start, order) {
      Ok(_) => ()
      Err(error) => return Err(error)
    }
    if lpc_mode != 0 {
      tak_decode_lpc(decoded, start, lpc_mode, order)
    }
  }
  let dshift = tak_get_esc4(bits)
  let coef_size = bits.read1().reinterpret_as_int() + 6
  let mut filter_quant = 10
  if bits.read1() == 1U {
    filter_quant -= bits.read(3).reinterpret_as_int() + 1
    if filter_quant < 3 {
      return Err("tak: invalid filter quantization")
    }
  }
  if bits.left() < 20 + 2 * coef_size {
    return Err("tak: truncated predictor data")
  }
  self.predictors[0] = bits.sbits(10)
  self.predictors[1] = bits.sbits(10)
  self.predictors[2] = bits.sbits(coef_size) * (1 << (10 - coef_size))
  self.predictors[3] = bits.sbits(coef_size) * (1 << (10 - coef_size))
  if order > 4 {
    let width_base = coef_size - bits.read1().reinterpret_as_int()
    let mut width = width_base
    for i in 4..<order {
      if (i & 3) == 0 {
        width = width_base - bits.read(2).reinterpret_as_int()
      }
      self.predictors[i] = bits.sbits(width) * (1 << (10 - coef_size))
    }
  }
  let tfilter = Array::make(256, 0)
  tfilter[0] = self.predictors[0] * 64
  for i in 1..<order {
    let mut p1 = 0
    let mut p2 = i - 1
    for _ in 0..<((i + 1) >> 1) {
      let product = self.predictors[i].reinterpret_as_uint() *
        tfilter[p2].reinterpret_as_uint() +
        256U
      let x = tak_add(tfilter[p1], product.reinterpret_as_int() >> 9)
      let product2 = self.predictors[i].reinterpret_as_uint() *
        tfilter[p1].reinterpret_as_uint() +
        256U
      tfilter[p2] = tak_add(tfilter[p2], product2.reinterpret_as_int() >> 9)
      tfilter[p1] = x
      p1 += 1
      p2 -= 1
    }
    tfilter[i] = self.predictors[i] * 64
  }
  let xbase = 1 << (32 - (15 - filter_quant))
  let ybase = 1 << (15 - filter_quant - 1)
  let mut i = 0
  let mut j = order - 1
  while i < order >> 1 {
    let a = ((tfilter[i].reinterpret_as_uint() + ybase.reinterpret_as_uint()) >>
    (15 - filter_quant)).reinterpret_as_int()
    let b = ((tfilter[j].reinterpret_as_uint() + ybase.reinterpret_as_uint()) >>
    (15 - filter_quant)).reinterpret_as_int()
    self.filter[j] = tak_i16(tak_sub(xbase, a))
    self.filter[i] = tak_i16(tak_sub(xbase, b))
    i += 1
    j -= 1
  }
  match self.decode_residues(bits, decoded, start + order, size - order) {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  for i in 0..<order {
    self.residues[i] = tak_i16(decoded[start + i] >> dshift)
  }
  let window = 544 - order
  let mut left = size - order
  let mut at = start + order
  while left > 0 {
    let count = left.min(window)
    for i in 0..<count {
      let mut sum = 0U
      let rounded = order & -16
      if rounded != 0 {
        sum = tak_scalar_signed(self.residues, self.filter, i, 0, rounded).reinterpret_as_uint()
      }
      let mut j = rounded
      while j < order {
        let r = tak_i16(self.residues[i + j]).reinterpret_as_uint()
        let f = tak_i16(self.filter[j]).reinterpret_as_uint()
        sum = sum + r * f
        j += 1
      }
      let v = tak_add(1 << (filter_quant - 1), sum.reinterpret_as_int())
      let prediction = tak_clip_intp2(v >> filter_quant, 13) * (1 << dshift)
      decoded[at] = tak_sub(prediction, decoded[at])
      self.residues[order + i] = tak_i16(decoded[at] >> dshift)
      at += 1
    }
    left -= count
    if left > 0 {
      for i in 0..<(2 * order) {
        let source = window + i
        self.residues[i] = if source < self.residues.length() {
          self.residues[source]
        } else {
          0
        }
      }
    }
  }
  if bits.failed {
    return Err("tak: truncated subframe")
  }
  Ok(())
}

///|
fn TakDecoder::decode_channel(
  self : TakDecoder,
  bits : TakBits,
  decoded : Array[Int32],
  channel : Int32,
) -> Result[Unit, String] {
  let samples = if self.info.last_frame_samples != 0 {
    self.info.last_frame_samples
  } else {
    self.info.frame_samples
  }
  self.sample_shift[channel] = tak_get_esc4(bits)
  if self.sample_shift[channel] >= self.info.bps {
    return Err("tak: invalid sample shift")
  }
  decoded[0] = bits.sbits(self.info.bps - self.sample_shift[channel])
  self.lpc_mode[channel] = bits.read(2).reinterpret_as_int()
  let subframes = bits.read(3).reinterpret_as_int() + 1
  let lengths = Array::make(8, 0)
  let mut left = samples - 1
  let mut previous = 0
  if subframes > 1 {
    if bits.left() < (subframes - 1) * 6 {
      return Err("tak: truncated subframe lengths")
    }
    for i in 0..<(subframes - 1) {
      let value = bits.read(6).reinterpret_as_int()
      lengths[i] = tak_i16((value - previous) * self.subframe_scale)
      if lengths[i] <= 0 {
        return Err("tak: invalid subframe length")
      }
      left -= lengths[i]
      previous = value
    }
    if left <= 0 {
      return Err("tak: invalid subframe lengths")
    }
  }
  lengths[subframes - 1] = left
  let mut at = 1
  previous = 0
  for i in 0..<subframes {
    match self.decode_subframe(bits, decoded, at, lengths[i], previous) {
      Ok(_) => ()
      Err(error) => return Err(error)
    }
    at += lengths[i]
    previous = lengths[i]
  }
  Ok(())
}

///|
fn TakDecoder::decorrelate_fir(
  self : TakDecoder,
  bits : TakBits,
  p1 : Array[Int32],
  p2 : Array[Int32],
  off : Int32,
  length : Int32,
) -> Result[Unit, String] {
  if length < 256 {
    return Err("tak: invalid FIR decorrelation length")
  }
  let dshift = tak_get_esc4(bits)
  let order = 8 << bits.read1().reinterpret_as_int()
  let dval1 = bits.read1().reinterpret_as_int()
  let dval2 = bits.read1().reinterpret_as_int()
  let mut code_size = 0
  for i in 0..<order {
    if (i & 3) == 0 {
      code_size = 14 - bits.read(3).reinterpret_as_int()
    }
    self.filter[i] = tak_i16(bits.sbits(code_size))
  }
  let half = order / 2
  let mut length2 = length - (order - 1)
  if dval1 != 0 {
    for i in 0..<half {
      p1[off + i] = tak_add(p1[off + i], p2[off + i])
    }
  }
  if dval2 != 0 {
    for i in (length2 + half)..<length {
      p1[off + i] = tak_add(p1[off + i], p2[off + i])
    }
  }
  for i in 0..<order {
    self.residues[i] = tak_i16(p2[off + i] >> dshift)
  }
  let window = 544 - order
  let mut p1_at = off + half
  let mut p2_at = off + order
  while length2 > 0 {
    let count = length2.min(window)
    let load = count - (if count == length2 { 1 } else { 0 })
    for i in 0..<load {
      self.residues[order + i] = tak_i16(p2[p2_at + i] >> dshift)
    }
    for i in 0..<count {
      let mut sum = 0
      if order == 16 {
        sum = tak_scalar_signed(self.residues, self.filter, i, 0, order)
      } else {
        for j in 0..<8 {
          sum = tak_add(
            sum,
            tak_i16(self.residues[i + j]) * tak_i16(self.filter[j]),
          )
        }
      }
      let v = tak_add(512, sum)
      let prediction = tak_clip_intp2(v >> 10, 13) * (1 << dshift)
      p1[p1_at + i] = tak_sub(prediction, p1[p1_at + i])
    }
    p1_at += count
    p2_at += load
    length2 -= count
    for i in 0..<(2 * order) {
      let source = count + i
      self.residues[i] = if source < self.residues.length() {
        self.residues[source]
      } else {
        0
      }
    }
  }
  if bits.failed {
    return Err("tak: truncated FIR decorrelation data")
  }
  Ok(())
}

///|
fn TakDecoder::decorrelate(
  self : TakDecoder,
  bits : TakBits,
  decoded : Array[Array[Int32]],
  length : Int32,
) -> Result[Unit, String] {
  let dmode = bits.read(3).reinterpret_as_int()
  let off = if dmode > 5 { 1 } else { 0 }
  let count = length + (if dmode < 6 { 1 } else { 0 })
  let mut p1 = decoded[0]
  let mut p2 = decoded[1]
  let mut bp1 = p1[off]
  let mut bp2 = p2[off]
  if dmode == 1 {
    tak_decorrelate_ls(p1, p2, off, count)
  } else if dmode == 2 {
    tak_decorrelate_sr(p1, p2, off, count)
  } else if dmode == 3 {
    tak_decorrelate_sm(p1, p2, off, count)
  } else if dmode == 4 || dmode == 5 {
    if dmode == 4 {
      let tmp = p1
      p1 = p2
      p2 = tmp
      let value = bp1
      bp1 = bp2
      bp2 = value
    }
    let dshift = tak_get_esc4(bits)
    let dfactor = bits.sbits(10)
    tak_decorrelate_sf(p1, p2, off, count, dshift, dfactor)
  } else if dmode == 6 || dmode == 7 {
    if dmode == 6 {
      let tmp = p1
      p1 = p2
      p2 = tmp
    }
    match self.decorrelate_fir(bits, p1, p2, off, count) {
      Ok(_) => ()
      Err(error) => return Err(error)
    }
  }
  if dmode > 0 && dmode < 6 {
    p1[off] = bp1
    p2[off] = bp2
  }
  Ok(())
}

///|
/// Decode one complete TAK frame. The returned samples are interleaved and
/// truncated to signed 16-bit, matching FFmpeg's S16 output.
pub fn TakDecoder::decode_frame(
  self : TakDecoder,
  frame : Bytes,
  verify_crc~ : Bool = false,
) -> Result[TakAudio, String] {
  if frame.length() < 8 {
    return Err("tak: frame too short")
  }
  let bits = TakBits::new(frame[:])
  let previous_rate = self.info.sample_rate
  let previous_channels = self.info.channels
  let previous_bps = self.info.bps
  let frame_info = self.info.copy()
  let header_size = match tak_parse_frame_header_bits(bits, frame_info) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  if previous_rate > 0 &&
    (
      previous_rate != frame_info.sample_rate ||
      previous_channels != frame_info.channels ||
      previous_bps != frame_info.bps
    ) {
    return Err("tak: changing stream parameters is not supported")
  }
  match tak_validate_info(frame_info) {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  if frame_info.sample_rate <= 0 || frame_info.frame_samples <= 0 {
    return Err("tak: invalid frame parameters")
  }
  self.info = frame_info
  let params = tak_rate_params(self.info.sample_rate)
  self.uval = params.0
  self.subframe_scale = params.1
  let samples = if self.info.last_frame_samples != 0 {
    self.info.last_frame_samples
  } else {
    self.info.frame_samples
  }
  if samples <= 0 || samples > 16384 {
    return Err("tak: invalid frame sample count")
  }
  self.nb_samples = samples
  if verify_crc && !tak_crc_valid(frame[:header_size]) {
    return Err("tak: frame header CRC mismatch")
  }
  let channels = self.info.channels
  let decoded : Array[Array[Int32]] = Array::make(channels, [])
  for channel in 0..<channels {
    decoded[channel] = Array::make(samples, 0)
  }
  if samples < 16 {
    for channel in 0..<channels {
      for i in 0..<samples {
        decoded[channel][i] = bits.sbits(self.info.bps)
      }
    }
  } else {
    for channel in 0..<channels {
      match self.decode_channel(bits, decoded[channel], channel) {
        Ok(_) => ()
        Err(error) => return Err(error)
      }
    }
    if channels == 2 {
      let subframes = bits.read1().reinterpret_as_int() + 1
      if subframes > 1 {
        bits.skip(6)
      }
      match self.decorrelate(bits, decoded, samples - 1) {
        Ok(_) => ()
        Err(error) => return Err(error)
      }
    }
    for channel in 0..<channels {
      if self.lpc_mode[channel] != 0 {
        tak_decode_lpc(decoded[channel], 0, self.lpc_mode[channel], samples)
      }
      let shift = self.sample_shift[channel]
      if shift > 0 {
        let factor = 1U << shift
        for i in 0..<samples {
          decoded[channel][i] = (decoded[channel][i].reinterpret_as_uint() *
          factor).reinterpret_as_int()
        }
      }
    }
  }
  bits.align()
  bits.skip(24)
  if verify_crc {
    let used = bits.pos / 8
    if used < header_size || used > frame.length() {
      return Err("tak: invalid payload size")
    }
    if !tak_crc_valid(frame[header_size:used]) {
      return Err("tak: frame payload CRC mismatch")
    }
  }
  if bits.failed {
    return Err("tak: truncated frame")
  }
  let pcm = Array::make(samples * channels, 0)
  for i in 0..<samples {
    for channel in 0..<channels {
      pcm[i * channels + channel] = tak_i16(decoded[channel][i])
    }
  }
  Ok({ sample_rate: self.info.sample_rate, channels, bits: 16, samples: pcm, })
}

///|
/// Decode a single complete TAK frame without an existing decoder state.
pub fn ff_tak_decode(
  frame : Bytes,
  verify_crc~ : Bool = false,
) -> Result[TakAudio, String] {
  let initial : TakStreamInfo = {
    flags: 0,
    codec: 0,
    data_type: 0,
    sample_rate: 0,
    channels: 0,
    bps: 0,
    frame_num: 0,
    frame_samples: 0,
    last_frame_samples: 0,
    samples: 0L,
  }
  let bits = TakBits::new(frame[:])
  match tak_parse_frame_header_bits(bits, initial) {
    Ok(_) => ()
    Err(error) => return Err(error)
  }
  let decoder = match TakDecoder::new(initial) {
    Ok(value) => value
    Err(error) => return Err(error)
  }
  decoder.decode_frame(frame, verify_crc~)
}
