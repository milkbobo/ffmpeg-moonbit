// Moved to the restricted audio_decode package on 2026-12-08.
///|
/// WMA Lossless bit reservoir, frame decoding and packet state machine.

///|
///
/// Copyright (c) 2007 Baptiste Coudurier, Benjamin Larsson, Ulion
/// Copyright (c) 2008 - 2011 Sascha Sommer, Benjamin Larsson
/// Copyright (c) 2011 Andreas Öman
/// Copyright (c) 2011 - 2012 Mashiat Sarker Shakkhar
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.
fn WmaLosslessDecoder::save_bits(
  self : WmaLosslessDecoder,
  len0 : Int32,
  append : Bool,
) -> Unit {
  let mut len = len0
  let buflen = if !append {
    self.frame_offset = self.pgb.index & 7
    self.num_saved_bits = self.frame_offset
    self.pb_pos = 0
    (self.num_saved_bits + len + 8) >> 3
  } else {
    (self.pb_pos + len + 7) >> 3
  }
  if len <= 0 || buflen > self.frame_data.length() {
    self.packet_loss = true
    self.num_saved_bits = 0
    self.pb_pos = 0
    return
  }
  self.num_saved_bits += len
  let source = self.pgb.bytes
  if !append {
    wmapro_copy_bits(
      self.frame_data,
      self.pb_pos,
      source,
      self.pgb.index >> 3 << 3,
      self.num_saved_bits,
    )
    self.pb_pos += self.num_saved_bits
  } else {
    let mut align = 8 - (self.pgb.index & 7)
    if align > len {
      align = len
    }
    let head = self.pgb.read(align)
    for i in 0..<align {
      wmapro_set_bit(
        self.frame_data,
        self.pb_pos + i,
        ((head >> (align - 1 - i)) & 1U).reinterpret_as_int(),
      )
    }
    self.pb_pos += align
    len -= align
    wmapro_copy_bits(
      self.frame_data,
      self.pb_pos,
      source,
      self.pgb.index >> 3 << 3,
      len,
    )
    self.pb_pos += len
  }
  self.pgb.skip_long(len)
  let flushed = (self.pb_pos + 7) & -8
  for bit in self.pb_pos..<flushed {
    wmapro_set_bit(self.frame_data, bit, 0)
  }
  self.gb = WmaproBits::new(self.frame_data, self.num_saved_bits)
  self.gb.skip(self.frame_offset)
}

///|
fn WmaLosslessDecoder::decode_frame(
  self : WmaLosslessDecoder,
) -> Result[(Bool, WmallAudio?), String] {
  let mut len = 0
  if self.len_prefix {
    len = self.gb.read(self.log2_frame_size).reinterpret_as_int()
  }
  match self.decode_tilehdr() {
    Ok(_) => ()
    Err(error) => {
      self.packet_loss = true
      return Err(error)
    }
  }
  if self.dynamic_range_compression {
    self.drc_gain = self.gb.read(8).reinterpret_as_int()
  }
  let mut nb_samples = self.samples_per_frame
  if self.gb.read1() == 1U {
    if self.gb.read1() == 1U {
      let _ = self.gb.read(wma_log2(self.samples_per_frame * 2))
    }
    if self.gb.read1() == 1U {
      let skip = self.gb
        .read(wma_log2(self.samples_per_frame * 2))
        .reinterpret_as_int()
      nb_samples -= skip
      if nb_samples <= 0 {
        return Err("wmalossless: invalid end trim")
      }
    }
  }
  self.parsed_all_subframes = false
  for channel in 0..<self.nb_channels {
    self.channel[channel].decoded_samples = 0
    self.channel[channel].cur_subframe = 0
  }
  let output = Array::makei(self.nb_channels, _ => {
    Array::make(self.samples_per_frame, 0)
  })
  let counts = Array::make(self.nb_channels, 0)
  while !self.parsed_all_subframes {
    let decoded_samples = self.channel[0].decoded_samples
    match self.decode_subframe(output, counts) {
      Ok(true) => ()
      Ok(false) => {
        self.packet_loss = true
        if decoded_samples > 0 {
          nb_samples = decoded_samples
        } else {
          return Ok((false, None))
        }
        break
      }
      Err(error) => {
        self.packet_loss = true
        if decoded_samples > 0 {
          nb_samples = decoded_samples
          break
        }
        return Err(error)
      }
    }
  }
  if self.len_prefix && !self.packet_loss {
    let consumed = self.gb.index - self.frame_offset
    if len != consumed + 2 {
      self.packet_loss = true
      return Ok((false, None))
    }
    self.gb.skip_long(len - consumed - 1)
  }
  let more_frames = if self.packet_loss { false } else { self.gb.read1() == 1U }
  if !self.packet_loss {
    self.frame_num += 1
  }
  let samples = Array::make(nb_samples * self.nb_channels, 0)
  for i in 0..<nb_samples {
    for channel in 0..<self.nb_channels {
      samples[i * self.nb_channels + channel] = output[channel][i]
    }
  }
  Ok(
    (
      more_frames,
      Some({
        sample_rate: self.sample_rate,
        channels: self.nb_channels,
        bits: self.bits_per_sample,
        samples,
      }),
    ),
  )
}

///|
fn WmaLosslessDecoder::packet_bits_left(self : WmaLosslessDecoder) -> Int32 {
  self.buf_bit_size - self.pgb.index
}

///|
fn wmall_packet_bytes(data : Bytes) -> Array[Byte] {
  Array::makei(data.length(), i => data[i])
}

///|
/// Decode one step of a demuxer packet. The returned count is the number of
/// input bytes consumed; call again with the remaining bytes when it is
/// shorter than the packet.
pub fn WmaLosslessDecoder::decode_packet(
  self : WmaLosslessDecoder,
  data : Bytes,
) -> Result[(Int32, WmallAudio?), String] {
  let buf_size = data.length()
  let mut got_frame : WmallAudio? = None
  if buf_size == 0 {
    self.packet_done = false
    if self.num_saved_bits <= self.gb.index {
      return Ok((0, None))
    }
    let (more, audio) = match self.decode_frame() {
      Ok(value) => value
      Err(_) => {
        self.packet_loss = true
        (false, None)
      }
    }
    if !more {
      self.num_saved_bits = 0
    }
    got_frame = audio
  } else if self.packet_done || self.packet_loss {
    self.packet_done = false
    self.next_packet_start = buf_size - self.block_align.min(buf_size)
    let header_size = self.block_align.min(buf_size)
    self.buf_bit_size = header_size << 3
    self.pgb = WmaproBits::new(wmall_packet_bytes(data), self.buf_bit_size)
    let sequence = self.pgb.read(4).reinterpret_as_int()
    self.pgb.skip(1)
    let _ = self.pgb.read1()
    let mut num_bits_prev_frame = self.pgb
      .read(self.log2_frame_size)
      .reinterpret_as_int()
    if !self.packet_loss &&
      ((self.packet_sequence_number + 1) & 0xF) != sequence {
      self.packet_loss = true
    }
    self.packet_sequence_number = sequence
    if num_bits_prev_frame > 0 {
      let remaining = self.buf_bit_size - self.pgb.index
      if num_bits_prev_frame >= remaining {
        num_bits_prev_frame = remaining
        self.packet_done = true
      }
      self.save_bits(num_bits_prev_frame, true)
      if num_bits_prev_frame < remaining && !self.packet_loss {
        let (_, audio) = match self.decode_frame() {
          Ok(value) => value
          Err(_) => {
            self.packet_loss = true
            (false, None)
          }
        }
        got_frame = audio
      }
    }
    if self.packet_loss {
      self.num_saved_bits = 0
      self.pb_pos = 0
      self.packet_loss = false
    }
  } else {
    self.buf_bit_size = (buf_size - self.next_packet_start) << 3
    self.pgb = WmaproBits::new(wmall_packet_bytes(data), self.buf_bit_size)
    self.pgb.skip(self.packet_offset)
    if self.len_prefix && self.packet_bits_left() > self.log2_frame_size {
      let frame_size = self.pgb.show(self.log2_frame_size).reinterpret_as_int()
      if frame_size != 0 && frame_size <= self.packet_bits_left() {
        self.save_bits(frame_size, false)
        if !self.packet_loss {
          let (more, audio) = match self.decode_frame() {
            Ok(value) => value
            Err(_) => {
              self.packet_loss = true
              (false, None)
            }
          }
          got_frame = audio
          self.packet_done = !more
        }
      } else {
        self.packet_done = true
      }
    } else if !self.len_prefix && self.num_saved_bits > self.gb.index {
      let (more, audio) = match self.decode_frame() {
        Ok(value) => value
        Err(_) => {
          self.packet_loss = true
          (false, None)
        }
      }
      got_frame = audio
      self.packet_done = !more
    } else {
      self.packet_done = true
    }
  }
  if self.packet_bits_left() < 0 {
    self.packet_loss = true
  }
  if self.packet_done && !self.packet_loss && self.packet_bits_left() > 0 {
    self.save_bits(self.packet_bits_left(), false)
  }
  self.packet_offset = self.pgb.index & 7
  if self.packet_loss {
    return Ok((buf_size, None))
  }
  let used = if buf_size == 0 { 0 } else { self.pgb.index >> 3 }
  Ok((used, got_frame))
}

///|
/// Drain frames delayed across the final packet.
pub fn WmaLosslessDecoder::flush(
  self : WmaLosslessDecoder,
) -> Result[Array[WmallAudio], String] {
  let frames : Array[WmallAudio] = []
  while true {
    let result = self.decode_packet(b"")
    let (_, audio) = match result {
      Ok(value) => value
      Err(error) => return Err(error)
    }
    match audio {
      Some(frame) => frames.push(frame)
      None => break
    }
  }
  self.packet_loss = true
  self.packet_done = false
  self.num_saved_bits = 0
  self.pb_pos = 0
  self.frame_offset = 0
  self.next_packet_start = 0
  self.cdlms[0][0].order = 0
  Ok(frames)
}
