// Moved to the restricted audio_encode package on 2026-12-08.
///|
/// SBC and mSBC encoder from FFmpeg 9.0.3 `sbcenc.c`, `sbcdsp.c` and
/// `sbc.c` (LGPL-2.1-or-later). Only the portable C analysis filter is
/// ported; FFmpeg's checkasm requires its SSE2 variant to match this code
/// bit for bit, so encoded frames equal the x86 build's.
/// Copyright (C) 2017 Aurelien Jacobs <aurel@gnuage.org>
/// Copyright (C) 2012-2013 Intel Corporation
/// Copyright (C) 2008-2010 Nokia Corporation
/// Copyright (C) 2004-2010 Marcel Holtmann <marcel@holtmann.org>
/// Copyright (C) 2004-2005 Henryk Ploetz <henryk@ploetzli.ch>
/// Copyright (C) 2005-2008 Brad Midgley <bmidgley@xmission.com>
/// Copyright (C) 2005-2006 Brad Midgley <bmidgley@xmission.com>
pub struct SbcEncoder {
  msbc : Bool
  frequency : Int32
  mode : Int32
  channels : Int32
  subbands : Int32
  blocks : Int32
  bitpool : Int32
  x : FixedArray[FixedArray[Int32]]
  sb_sample : FixedArray[Int32]
  scale_factor : FixedArray[Int32]
  mut position : Int32
  mut odd_next : Bool
}

///|
/// Configure an encoder the way `sbc_encode_init` derives its frame layout.
/// `bit_rate` in bits per second and `max_delay` in microseconds select the
/// channel mode, subband count and block count; `bitpool` overrides the
/// derived pool when greater than zero (FFmpeg's `-q:a`). mSBC is fixed to
/// 16 kHz mono.
///
/// ```mbt check
/// test {
///   let enc = @audio_encode.SbcEncoder::new(48000, 2).unwrap()
///   assert_eq((enc.frame_samples(), enc.frame_bytes()), (128, 43))
///   assert_true(
///     @audio_encode.SbcEncoder::new(16000, 2, msbc=true)
///     is Err("sbc: mSBC require mono channel."),
///   )
/// }
/// ```
pub fn SbcEncoder::new(
  sample_rate : Int32,
  channels : Int32,
  msbc~ : Bool = false,
  bit_rate~ : Int32 = 128000,
  max_delay~ : Int32 = 13000,
  bitpool~ : Int32 = 0,
) -> Result[SbcEncoder, String] {
  let frequency = match sample_rate {
    16000 => 0
    32000 => 1
    44100 => 2
    48000 => 3
    _ =>
      return Err(
        "sbc: supported sample rates are 16000, 32000, 44100 and 48000",
      )
  }
  if channels != 1 && channels != 2 {
    return Err("sbc: only mono and stereo can be encoded")
  }
  let mut mode = 0
  let mut subbands = 8
  let mut blocks = 15
  let mut pool = 26
  if msbc {
    if channels != 1 {
      return Err("sbc: mSBC require mono channel.")
    }
    if sample_rate != 16000 {
      return Err("sbc: mSBC require 16 kHz samplerate.")
    }
  } else {
    if bitpool > 255 {
      return Err("sbc: bitpool > 255 is not allowed.")
    }
    if channels == 1 {
      subbands = if max_delay <= 3000 || bit_rate > 270000 { 4 } else { 8 }
    } else {
      mode = if bit_rate < 180000 || bit_rate > 420000 { 3 } else { 2 }
      subbands = if max_delay <= 4000 || bit_rate > 420000 { 4 } else { 8 }
    }
    // sbc algorithmic delay is ((blocks + 10) * subbands - 2) / sample_rate
    let span = (max_delay.to_int64() * sample_rate.to_int64() + 2L) /
      (1000000L * subbands.to_int64())
    blocks = (span - 10L).to_int().clamp(min=4, max=16) & -4
    let budget = (bit_rate.to_int64() *
    subbands.to_int64() *
    blocks.to_int64() /
    sample_rate.to_int64()).to_int()
    pool = (
        budget -
        4 * subbands * channels -
        (if mode == 3 { subbands } else { 0 }) -
        32 +
        blocks / 2
      ) /
      blocks
    if bitpool > 0 {
      pool = bitpool
    }
  }
  let limit = subbands << (4 + (if mode == 2 || mode == 3 { 1 } else { 0 }))
  if pool < 0 || pool > limit {
    return Err("sbc: Invalid parameter combination")
  }
  Ok({
    msbc,
    frequency,
    mode,
    channels,
    subbands,
    blocks,
    bitpool: pool,
    x: FixedArray::makei(2, _ => FixedArray::make(328, 0)),
    sb_sample: FixedArray::make(256, 0),
    scale_factor: FixedArray::make(16, 0),
    position: (328 - subbands * 9) & -8,
    odd_next: true,
  })
}

///|
/// Input samples per channel in one frame.
pub fn SbcEncoder::frame_samples(self : SbcEncoder) -> Int32 {
  self.subbands * self.blocks
}

///|
/// Encoded size of one frame, including its four header bytes. The encoder
/// never selects dual channel mode, so the pool is shared per block.
pub fn SbcEncoder::frame_bytes(self : SbcEncoder) -> Int32 {
  let joint = if self.mode == 3 { 1 } else { 0 }
  4 +
  4 * self.subbands * self.channels / 8 +
  (self.blocks * self.bitpool + joint * self.subbands + 7) / 8
}

///|
/// `sbc_enc_process_input_4s`: reorder interleaved PCM into the history
/// buffer, which grows towards lower indices.
fn SbcEncoder::process_input_4s(
  self : SbcEncoder,
  pcm : ArrayView[Int32],
  nsamples : Int32,
) -> Int32 {
  let n = self.channels
  let mut pos = self.position
  if pos < nsamples {
    for c in 0..<n {
      for i in 0..<36 {
        self.x[c][328 - 40 + i] = self.x[c][pos + i]
      }
    }
    pos = 328 - 40
  }
  let mut frame = 0
  let mut left = nsamples
  while left >= 8 {
    pos -= 8
    for c in 0..<n {
      let x = self.x[c]
      x[pos] = pcm[(frame + 7) * n + c]
      x[pos + 1] = pcm[(frame + 3) * n + c]
      x[pos + 2] = pcm[(frame + 6) * n + c]
      x[pos + 3] = pcm[(frame + 4) * n + c]
      x[pos + 4] = pcm[(frame + 0) * n + c]
      x[pos + 5] = pcm[(frame + 2) * n + c]
      x[pos + 6] = pcm[(frame + 1) * n + c]
      x[pos + 7] = pcm[(frame + 5) * n + c]
    }
    left -= 8
    frame += 8
  }
  pos
}

///|
/// `sbc_enc_process_input_8s`. mSBC input (a multiple of eight samples that
/// is not a multiple of sixteen) alternates between two partial layouts.
fn SbcEncoder::process_input_8s(
  self : SbcEncoder,
  pcm : ArrayView[Int32],
  nsamples : Int32,
) -> Int32 {
  let n = self.channels
  let mut pos = self.position
  if pos < nsamples {
    for c in 0..<n {
      for i in 0..<72 {
        self.x[c][328 - 72 + i] = self.x[c][pos + i]
      }
    }
    pos = 328 - 72
  }
  let mut frame = 0
  let mut left = nsamples
  if pos % 16 == 8 {
    pos -= 8
    left -= 8
    for c in 0..<n {
      let x = self.x[c]
      // x[1] keeps the last sample of the previous block.
      x[pos] = pcm[(frame + 7) * n + c]
      x[pos + 2] = pcm[(frame + 6) * n + c]
      x[pos + 3] = pcm[(frame + 0) * n + c]
      x[pos + 4] = pcm[(frame + 5) * n + c]
      x[pos + 5] = pcm[(frame + 1) * n + c]
      x[pos + 6] = pcm[(frame + 4) * n + c]
      x[pos + 7] = pcm[(frame + 2) * n + c]
      x[pos + 8] = pcm[(frame + 3) * n + c]
    }
    frame += 8
  }
  while left >= 16 {
    pos -= 16
    for c in 0..<n {
      let x = self.x[c]
      x[pos] = pcm[(frame + 15) * n + c]
      x[pos + 1] = pcm[(frame + 7) * n + c]
      x[pos + 2] = pcm[(frame + 14) * n + c]
      x[pos + 3] = pcm[(frame + 8) * n + c]
      x[pos + 4] = pcm[(frame + 13) * n + c]
      x[pos + 5] = pcm[(frame + 9) * n + c]
      x[pos + 6] = pcm[(frame + 12) * n + c]
      x[pos + 7] = pcm[(frame + 10) * n + c]
      x[pos + 8] = pcm[(frame + 11) * n + c]
      x[pos + 9] = pcm[(frame + 3) * n + c]
      x[pos + 10] = pcm[(frame + 6) * n + c]
      x[pos + 11] = pcm[(frame + 0) * n + c]
      x[pos + 12] = pcm[(frame + 5) * n + c]
      x[pos + 13] = pcm[(frame + 1) * n + c]
      x[pos + 14] = pcm[(frame + 4) * n + c]
      x[pos + 15] = pcm[(frame + 2) * n + c]
    }
    left -= 16
    frame += 16
  }
  if left == 8 {
    pos -= 8
    for c in 0..<n {
      let x = self.x[c]
      // x[pos] is never read: its prototype coefficient is zero.
      x[pos - 7] = pcm[(frame + 7) * n + c]
      x[pos + 1] = pcm[(frame + 3) * n + c]
      x[pos + 2] = pcm[(frame + 6) * n + c]
      x[pos + 3] = pcm[(frame + 0) * n + c]
      x[pos + 4] = pcm[(frame + 5) * n + c]
      x[pos + 5] = pcm[(frame + 1) * n + c]
      x[pos + 6] = pcm[(frame + 4) * n + c]
      x[pos + 7] = pcm[(frame + 2) * n + c]
    }
  }
  pos
}

///|
/// `sbc_analyze_simd`: a polyphase window with ten taps per subband
/// followed by a cosine transform, in 32-bit fixed point. Native/wasm run
/// the SIMD port (`sbcdsp_v128`, upstream `x86/sbcdsp.asm`).
#cfg(any(target="native", target="wasm"))
fn sbc_enc_analyze(
  x : FixedArray[Int32],
  base : Int32,
  consts : FixedArray[Int32],
  subbands : Int32,
  out : FixedArray[Int32],
  out_base : Int32,
) -> Unit {
  @sbcdsp_v128.sbc_analyze_v128(x, base, consts, subbands, out, out_base)
}

///|
#cfg(not(any(target="native", target="wasm")))
fn sbc_enc_analyze(
  x : FixedArray[Int32],
  base : Int32,
  consts : FixedArray[Int32],
  subbands : Int32,
  out : FixedArray[Int32],
  out_base : Int32,
) -> Unit {
  let t1 = FixedArray::make(8, 0)
  let t2 = FixedArray::make(8, 0)
  for i in 0..<subbands {
    t1[i] = 0x8000
  }
  let mut hop = 0
  while hop < 10 * subbands {
    for i in 0..<(2 * subbands) {
      t1[i / 2] += x[base + hop + i] * consts[hop + i]
    }
    hop += 2 * subbands
  }
  for i in 0..<subbands {
    // The C keeps the shifted accumulator in an int16_t array.
    t2[i] = t1[i] >> 16 << 16 >> 16
  }
  for i in 0..<8 {
    t1[i] = 0
  }
  for i in 0..<(subbands / 2) {
    for j in 0..<(2 * subbands) {
      t1[j / 2] += t2[i * 2 + (j & 1)] *
        consts[10 * subbands + i * 2 * subbands + j]
    }
  }
  for i in 0..<subbands {
    out[out_base + i] = t1[i]
  }
}

///|
/// `sbc_analyze_audio`: filter the new blocks of one channel.
fn SbcEncoder::analyze_channel(self : SbcEncoder, ch : Int32) -> Unit {
  let odd = if self.subbands == 4 {
    sbc_analysis_consts4_simd_odd
  } else {
    sbc_analysis_consts8_simd_odd
  }
  let even = if self.subbands == 4 {
    sbc_analysis_consts4_simd_even
  } else {
    sbc_analysis_consts8_simd_even
  }
  let history = self.x[ch]
  let out = self.sb_sample
  let bands = self.subbands
  if self.msbc {
    // One block per call. The input layout alternates with every block
    // and so does the table, across frame boundaries: 15 blocks make an
    // odd count, so consecutive frames start with different tables.
    let mut x = self.position - 8 + self.blocks * 8
    for blk in 0..<self.blocks {
      sbc_enc_analyze(
        history,
        x,
        if self.odd_next {
          odd
        } else {
          even
        },
        bands,
        out,
        blk * 16 + ch * 8,
      )
      self.odd_next = !self.odd_next
      x -= 8
    }
  } else {
    let lead = if bands == 4 { 12 } else { 24 }
    let mut x = self.position - bands * 4 + self.blocks * bands
    let mut blk = 0
    while blk < self.blocks {
      sbc_enc_analyze(history, x + lead, odd, bands, out, blk * 16 + ch * 8)
      sbc_enc_analyze(
        history,
        x + lead - bands,
        even,
        bands,
        out,
        (blk + 1) * 16 + ch * 8,
      )
      sbc_enc_analyze(
        history,
        x + lead - 2 * bands,
        odd,
        bands,
        out,
        (blk + 2) * 16 + ch * 8,
      )
      sbc_enc_analyze(
        history,
        x + lead - 3 * bands,
        even,
        bands,
        out,
        (blk + 3) * 16 + ch * 8,
      )
      x -= bands * 4
      blk += 4
    }
  }
}

///|
fn sbc_enc_abs(value : Int32) -> Int32 {
  if value < 0 {
    -value
  } else {
    value
  }
}

///|
/// Largest scale factor that keeps every sample below the top of the
/// encoder's 16-bit output range.
fn sbc_enc_scale_of(or_bits : Int32) -> Int32 {
  16 - or_bits.clz()
}

///|
/// `sbc_calc_scalefactors`: each channel and subband gets its own factor.
fn SbcEncoder::scale_factors(self : SbcEncoder) -> Unit {
  if self.scale_factors_simd() {
    return
  }
  self.scale_factors_scalar()
}

///|
/// `sbc_calc_scalefactors` through the SIMD port (`sbcdsp_v128`, upstream
/// `x86/sbcdsp.asm`); returns `true` when it ran.
#cfg(any(target="native", target="wasm"))
fn SbcEncoder::scale_factors_simd(self : SbcEncoder) -> Bool {
  for ch in 0..<self.channels {
    @sbcdsp_v128.sbc_calc_scalefactors_v128(
      self.sb_sample,
      ch * 8,
      self.blocks,
      self.subbands,
      self.scale_factor,
      ch * 8,
    )
  }
  true
}

///|
#cfg(not(any(target="native", target="wasm")))
fn SbcEncoder::scale_factors_simd(self : SbcEncoder) -> Bool {
  ignore(self)
  false
}

///|
fn SbcEncoder::scale_factors_scalar(self : SbcEncoder) -> Unit {
  for ch in 0..<self.channels {
    for sb in 0..<self.subbands {
      let mut bits = 0x8000
      for blk in 0..<self.blocks {
        let value = sbc_enc_abs(self.sb_sample[blk * 16 + ch * 8 + sb])
        if value != 0 {
          bits = bits | (value - 1)
        }
      }
      self.scale_factor[ch * 8 + sb] = sbc_enc_scale_of(bits)
    }
  }
}

///|
/// `sbc_calc_scalefactors_j`: try sum and difference halves in every
/// subband but the last and keep them where they need fewer bits. The
/// samples of the subbands that switch are replaced in place. Returns the
/// joint stereo bitmask.
fn SbcEncoder::scale_factors_joint(self : SbcEncoder) -> Int32 {
  let out = self.sb_sample
  let scale = self.scale_factor
  let blocks = self.blocks
  let joint = FixedArray::make(32, 0)
  let mut sb = self.subbands - 1
  let mut mask = 0
  while sb >= 0 {
    let mut left = 0x8000
    let mut right = 0x8000
    for blk in 0..<blocks {
      let a = out[blk * 16 + sb]
      let b = out[blk * 16 + 8 + sb]
      joint[blk * 2] = (a >> 1) + (b >> 1)
      joint[blk * 2 + 1] = (a >> 1) - (b >> 1)
      let (ea, eb) = (sbc_enc_abs(a), sbc_enc_abs(b))
      if ea != 0 {
        left = left | (ea - 1)
      }
      if eb != 0 {
        right = right | (eb - 1)
      }
    }
    let (own_left, own_right) = (
      sbc_enc_scale_of(left),
      sbc_enc_scale_of(right),
    )
    scale[sb] = own_left
    scale[8 + sb] = own_right
    if sb < self.subbands - 1 {
      left = 0x8000
      right = 0x8000
      for blk in 0..<blocks {
        let (ea, eb) = (
          sbc_enc_abs(joint[blk * 2]),
          sbc_enc_abs(joint[blk * 2 + 1]),
        )
        if ea != 0 {
          left = left | (ea - 1)
        }
        if eb != 0 {
          right = right | (eb - 1)
        }
      }
      let (join_left, join_right) = (
        sbc_enc_scale_of(left),
        sbc_enc_scale_of(right),
      )
      if own_left + own_right > join_left + join_right {
        mask = mask | (1 << (self.subbands - 1 - sb))
        scale[sb] = join_left
        scale[8 + sb] = join_right
        for blk in 0..<blocks {
          out[blk * 16 + sb] = joint[blk * 2]
          out[blk * 16 + 8 + sb] = joint[blk * 2 + 1]
        }
      }
    }
    sb -= 1
  }
  mask
}

///|
/// MSB-first bit writer for the payload that follows the frame header.
priv struct SbcBitWriter {
  bytes : Array[Byte]
  mut next : Int32
  mut acc : UInt32
  mut held : Int32
}

///|
fn SbcBitWriter::put(self : SbcBitWriter, value : UInt32, bits : Int32) -> Unit {
  self.acc = (self.acc << bits.to_int()) | value
  self.held += bits
  while self.held >= 8 {
    self.held -= 8
    self.bytes[self.next] = ((self.acc >> self.held.to_int()) & 0xffU).to_byte()
    self.next += 1
  }
}

///|
fn SbcBitWriter::flush(self : SbcBitWriter) -> Unit {
  if self.held > 0 {
    self.bytes[self.next] = ((self.acc << (8 - self.held).to_int()) & 0xffU).to_byte()
    self.next += 1
    self.held = 0
  }
}

///|
/// The bytes written so far, with pending bits zero padded on the right.
fn SbcBitWriter::padded_prefix(self : SbcBitWriter) -> Array[Byte] {
  let out = Array::makei(self.next, i => self.bytes[i])
  if self.held > 0 {
    out.push(((self.acc << (8 - self.held).to_int()) & 0xffU).to_byte())
  }
  out
}

///|
/// `sbc_pack_frame`: header, CRC-8 over the header and scale factors, then
/// the quantized subband samples.
fn SbcEncoder::pack_frame(self : SbcEncoder, joint : Int32) -> Bytes {
  let bytes = Array::make(self.frame_bytes(), b'\x00')
  if self.msbc {
    bytes[0] = b'\xad'
  } else {
    bytes[0] = b'\x9c'
    bytes[1] = (((self.frequency & 3) << 6) |
    ((((self.blocks >> 2) - 1) & 3) << 4) |
    ((self.mode & 3) << 2) |
    (if self.subbands == 8 { 1 } else { 0 })).to_byte()
    bytes[2] = self.bitpool.to_byte()
  }
  let writer : SbcBitWriter = { bytes, next: 4, acc: 0U, held: 0, }
  let joint_bits = if self.mode == 3 { self.subbands } else { 0 }
  if self.mode == 3 {
    writer.put(joint.reinterpret_as_uint(), self.subbands)
  }
  for ch in 0..<self.channels {
    for sb in 0..<self.subbands {
      writer.put(self.scale_factor[ch * 8 + sb].reinterpret_as_uint(), 4)
    }
  }
  let protected_bits = joint_bits + 4 * self.channels * self.subbands
  // The CRC covers the header, the joint bits and the scale factors. The
  // audio bits continue in the same half byte, so nothing is flushed here.
  bytes[3] = sbc_header_crc(
    Bytes::from_array(writer.padded_prefix())[:],
    protected_bits,
  ).to_byte()
  let header : SbcHeader = {
    sample_rate: 0,
    channels: self.channels,
    subbands: self.subbands,
    blocks: self.blocks,
    frame_bytes: 0,
    msbc: self.msbc,
    frequency_index: self.frequency,
    mode: self.mode,
    snr: false,
    bitpool: self.bitpool,
  }
  let count = self.channels * self.subbands
  // The allocator indexes scale factors per subband, not per fixed slot.
  let compact = FixedArray::makei(count, i => {
    self.scale_factor[i / self.subbands * 8 + i % self.subbands]
  })
  let widths = sbc_allocate_bits(header, compact)
  // Per subband: quantizer levels, reconstruction step and bit count.
  let levels = FixedArray::make(count, 0U)
  let steps = FixedArray::make(count, 0U)
  for ch in 0..<self.channels {
    for sb in 0..<self.subbands {
      let i = ch * self.subbands + sb
      let factor = self.scale_factor[ch * 8 + sb]
      levels[i] = ((1U << widths[i].to_int()) - 1U) << (15 - factor).to_int()
      steps[i] = 1U << (factor + 16).to_int()
    }
  }
  for blk in 0..<self.blocks {
    for ch in 0..<self.channels {
      for sb in 0..<self.subbands {
        let i = ch * self.subbands + sb
        let bits = widths[i]
        if bits == 0 {
          continue
        }
        let sample = self.sb_sample[blk * 16 + ch * 8 + sb]
        let code = (
            levels[i].to_uint64() *
            (steps[i] + sample.reinterpret_as_uint()).to_uint64()
          ) >>
          32
        writer.put(code.to_uint(), bits)
      }
    }
  }
  writer.flush()
  Bytes::from_array(bytes)
}

///|
/// Encode one frame of interleaved signed 16-bit samples; `pcm` must hold
/// `frame_samples() * channels` samples. Frames must be fed in order.
pub fn SbcEncoder::encode_frame(
  self : SbcEncoder,
  pcm : ArrayView[Int32],
) -> Bytes {
  let nsamples = self.subbands * self.blocks
  self.position = if self.subbands == 8 {
    self.process_input_8s(pcm, nsamples)
  } else {
    self.process_input_4s(pcm, nsamples)
  }
  for ch in 0..<self.channels {
    self.analyze_channel(ch)
  }
  let joint = if self.mode == 3 {
    self.scale_factors_joint()
  } else {
    self.scale_factors()
    0
  }
  self.pack_frame(joint)
}

///|
/// Encode interleaved signed 16-bit PCM as a raw SBC or mSBC stream. Like
/// FFmpeg, only whole frames are written and an incomplete final frame is
/// dropped.
///
/// ```mbt check
/// test {
///   let pcm = Array::makei(300, i => i * 12289 % 65536 - 32768)
///   let data = @audio_encode.encode_sbc(pcm[:], 48000, 2).unwrap()
///   assert_eq(data.length(), 43)
///   assert_true(
///     @audio_encode.encode_sbc(pcm[:], 22050, 2)
///     is Err("sbc: supported sample rates are 16000, 32000, 44100 and 48000"),
///   )
/// }
/// ```
pub fn encode_sbc(
  pcm : ArrayView[Int32],
  sample_rate : Int32,
  channels : Int32,
  msbc~ : Bool = false,
  bit_rate~ : Int32 = 128000,
  max_delay~ : Int32 = 13000,
  bitpool~ : Int32 = 0,
) -> Result[Bytes, String] {
  let encoder = match
    SbcEncoder::new(
      sample_rate,
      channels,
      msbc=msbc,
      bit_rate=bit_rate,
      max_delay=max_delay,
      bitpool=bitpool,
    ) {
    Ok(encoder) => encoder
    Err(error) => return Err(error)
  }
  let per_frame = encoder.frame_samples() * channels
  let frame_bytes = encoder.frame_bytes()
  let frames = pcm.length() / per_frame
  let out = Array::make(frames * frame_bytes, b'\x00')
  let mut next = 0
  for i in 0..<frames {
    for byte in encoder.encode_frame(pcm[i * per_frame:(i + 1) * per_frame]) {
      out[next] = byte
      next += 1
    }
  }
  Ok(Bytes::from_array(out))
}
