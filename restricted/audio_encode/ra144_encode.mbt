// Ported from FFmpeg libavcodec/ra144enc.c and libavcodec/ra144.c:
// Copyright (c) 2010 Francesco Lavra <francescolavra@interfree.it>
// Copyright (c) 2003 The FFmpeg project
// RealAudio 1.0 (14.4 kb/s) encoder, ported from FFmpeg 9.0.3 ra144enc.c
// and the shared ra144.c helpers (copyright 2010 Francesco Lavra).
// LGPL-2.1-or-later.

///|
let ra144_enc_widths : FixedArray[Int32] = [6, 5, 5, 4, 4, 3, 3, 3, 3, 2]

///|
pub struct Ra144Encoder {
  mut old_energy : UInt32
  mut lpc0 : FixedArray[Int32]
  mut lpc1 : FixedArray[Int32]
  mut lpc_refl_rms0 : UInt32
  mut lpc_refl_rms1 : UInt32
  curr_sblock : FixedArray[Int32]
  adapt_cb : FixedArray[Int32]
  buffer_a : FixedArray[Int32]
}

///|
pub fn Ra144Encoder::new() -> Ra144Encoder {
  {
    old_energy: 0U,
    lpc0: FixedArray::make(10, 0),
    lpc1: FixedArray::make(10, 0),
    lpc_refl_rms0: 0U,
    lpc_refl_rms1: 0U,
    curr_sblock: FixedArray::make(50, 0),
    adapt_cb: FixedArray::make(148, 0),
    buffer_a: FixedArray::make(48, 0),
  }
}

///|
fn ra144_enc_quantize(value : Int32, table : FixedArray[Int32]) -> Int32 {
  let mut low = 0
  let mut high = table.length() - 1
  for ;; {
    let index = (low + high) >> 1
    let error = table[index] - value
    if index == low {
      return if table[high] + error > value { low } else { high }
    }
    if error > 0 {
      high = index
    } else {
      low = index
    }
  }
  0
}

///|
fn ra144_enc_filterf(
  work : FixedArray[Double],
  out_off : Int32,
  coefs : Array[Double],
  input : FixedArray[Double],
  len : Int32,
) -> Unit {
  for n in 0..<len {
    let mut v = input[n]
    for i in 1..<11 {
      v = v - coefs[i - 1] * work[out_off + n - i]
    }
    work[out_off + n] = v
  }
}

///|
fn ra144_enc_orthogonalize(
  work : FixedArray[Double],
  off : Int32,
  u : FixedArray[Double],
) -> Unit {
  let mut num = 0.0
  let mut den = 0.0
  for i in 0..<40 {
    num = num + work[off + i] * u[i]
    den = den + u[i] * u[i]
  }
  if den != 0.0 {
    let ratio = num / den
    for i in 0..<40 {
      work[off + i] = work[off + i] - ratio * u[i]
    }
  }
}

///|
fn ra144_enc_match_score(
  work : FixedArray[Double],
  coefs : Array[Double],
  vect : FixedArray[Double],
  ortho1 : FixedArray[Double]?,
  ortho2 : FixedArray[Double]?,
  data : FixedArray[Double],
) -> (Double, Double) {
  ra144_enc_filterf(work, 10, coefs, vect, 40)
  match ortho1 {
    Some(u) => ra144_enc_orthogonalize(work, 10, u)
    None => ()
  }
  match ortho2 {
    Some(u) => ra144_enc_orthogonalize(work, 10, u)
    None => ()
  }
  let mut c = 0.0
  let mut g = 0.0
  for i in 0..<40 {
    let w = work[10 + i]
    g = g + w * w
    c = c + data[i] * w
  }
  if c <= 0.0 {
    (0.0, 0.0)
  } else {
    let gain = c / g
    (gain * c, gain)
  }
}

///|
fn ra144_enc_create_adapt_vect(
  vect : FixedArray[Double],
  cb : FixedArray[Int32],
  lag : Int32,
) -> Unit {
  let start = 146 - lag
  let n = if lag < 40 { lag } else { 40 }
  for i in 0..<n {
    vect[i] = cb[start + i].to_double()
  }
  if lag < 40 {
    for i in 0..<(40 - lag) {
      vect[lag + i] = cb[start + i].to_double()
    }
  }
}

///|
fn ra144_enc_adaptive_search(
  adapt_cb : FixedArray[Int32],
  work : FixedArray[Double],
  coefs : Array[Double],
  data : FixedArray[Double],
) -> Int32 {
  let exc = FixedArray::make(40, 0.0)
  let mut best_score = 0.0
  let mut best_vect = 0
  let mut best_gain = 0.0
  for lag in 20..<147 {
    ra144_enc_create_adapt_vect(exc, adapt_cb, lag)
    let (score, gain) = ra144_enc_match_score(
      work, coefs, exc, None, None, data,
    )
    if score > best_score {
      best_score = score
      best_vect = lag
      best_gain = gain
    }
  }
  if best_score <= 0.0 {
    return 0
  }
  ra144_enc_create_adapt_vect(exc, adapt_cb, best_vect)
  ra144_enc_filterf(work, 10, coefs, exc, 40)
  for i in 0..<40 {
    data[i] = data[i] - best_gain * work[10 + i]
  }
  best_vect - 20 + 1
}

///|
fn ra144_enc_find_best(
  work : FixedArray[Double],
  coefs : Array[Double],
  cb : FixedArray[Int32],
  ortho1 : FixedArray[Double]?,
  ortho2 : FixedArray[Double]?,
  data : FixedArray[Double],
) -> (Int32, Double) {
  let vect = FixedArray::make(40, 0.0)
  let mut idx = 0
  let mut best_gain = 0.0
  let mut best_score = 0.0
  for i in 0..<128 {
    for j in 0..<40 {
      vect[j] = cb[i * 40 + j].to_double()
    }
    let (score, gain) = ra144_enc_match_score(
      work, coefs, vect, ortho1, ortho2, data,
    )
    if score > best_score {
      best_score = score
      idx = i
      best_gain = gain
    }
  }
  (idx, best_gain)
}

///|
fn ra144_enc_fixed_search(
  work : FixedArray[Double],
  coefs : Array[Double],
  data : FixedArray[Double],
  cba_idx : Int32,
) -> (Int32, Int32) {
  let cba_vect = FixedArray::make(40, 0.0)
  if cba_idx != 0 {
    for i in 0..<40 {
      cba_vect[i] = work[10 + i]
    }
  }
  let cba_opt : FixedArray[Double]? = if cba_idx != 0 {
    Some(cba_vect)
  } else {
    None
  }
  let (cb1_idx, gain) = ra144_enc_find_best(
    work, coefs, @audio_decode.ra144_cb1_vects, cba_opt, None, data,
  )
  let cb1_vect = FixedArray::make(40, 0.0)
  let mut ortho_cb1 = false
  if gain != 0.0 {
    let vect = FixedArray::make(40, 0.0)
    for i in 0..<40 {
      vect[i] = @audio_decode.ra144_cb1_vects[cb1_idx * 40 + i].to_double()
    }
    ra144_enc_filterf(work, 10, coefs, vect, 40)
    if cba_idx != 0 {
      ra144_enc_orthogonalize(work, 10, cba_vect)
    }
    for i in 0..<40 {
      data[i] = data[i] - gain * work[10 + i]
    }
    for i in 0..<40 {
      cb1_vect[i] = work[10 + i]
    }
    ortho_cb1 = true
  }
  let cb1_opt : FixedArray[Double]? = if ortho_cb1 {
    Some(cb1_vect)
  } else {
    None
  }
  let (cb2_idx, _) = ra144_enc_find_best(
    work, coefs, @audio_decode.ra144_cb2_vects, cba_opt, cb1_opt, data,
  )
  (cb1_idx, cb2_idx)
}

///|
fn ra144_enc_copy_and_dup(
  target : FixedArray[Int32],
  source : FixedArray[Int32],
  offset : Int32,
) -> Unit {
  let start = 146 - offset
  let n = if offset < 40 { offset } else { 40 }
  for i in 0..<n {
    target[i] = source[start + i]
  }
  if offset < 40 {
    for i in 0..<(40 - offset) {
      target[offset + i] = source[start + i]
    }
  }
}

///|
fn ra144_enc_irms(data : FixedArray[Int32]) -> UInt32 {
  let sum = @audio_decode.ra144_energy40(data)
  if sum == 0U {
    return 0U
  }
  0x20000000U / (@audio_decode.ra144_scaled_sqrt(sum) >> 8)
}

///|
fn ra144_enc_add_wav(
  dest : FixedArray[Int32],
  dest_off : Int32,
  gain_n : Int32,
  has_cba : Bool,
  m : FixedArray[UInt32],
  s1 : FixedArray[Int32]?,
  s2 : FixedArray[Int32],
  s2_off : Int32,
  s3 : FixedArray[Int32],
  s3_off : Int32,
) -> Unit {
  let exp = @audio_decode.ra144_gain_exp_tab[gain_n]
  let mut v0 = 0U
  let mut v1 = 0U
  let mut v2 = 0U
  if has_cba {
    v0 = (@audio_decode.ra144_gain_val_tab[gain_n * 3].reinterpret_as_uint() *
      m[0]) >>
      exp
  }
  v1 = (@audio_decode.ra144_gain_val_tab[gain_n * 3 + 1].reinterpret_as_uint() *
    m[1]) >>
    exp
  v2 = (@audio_decode.ra144_gain_val_tab[gain_n * 3 + 2].reinterpret_as_uint() *
    m[2]) >>
    exp
  let v0i = v0.reinterpret_as_int()
  let v1i = v1.reinterpret_as_int()
  let v2i = v2.reinterpret_as_int()
  for i in 0..<40 {
    let mut sum = 0
    if has_cba && v0 != 0U {
      match s1 {
        Some(src) => sum = src[i] * v0i
        None => ()
      }
    }
    sum = sum + s2[s2_off + i] * v1i + s3[s3_off + i] * v2i
    let value = sum >> 12
    dest[dest_off + i] = value << 16 >> 16
  }
}

///|
fn ra144_enc_subblock_synthesis(
  self : Ra144Encoder,
  lpc_coefs : FixedArray[Int32],
  cba_idx_in : Int32,
  cb1_idx : Int32,
  cb2_idx : Int32,
  gval : UInt32,
  gain_n : Int32,
) -> Unit {
  let m = FixedArray::make(3, 0U)
  let mut cba_idx = cba_idx_in
  if cba_idx != 0 {
    cba_idx = cba_idx + 19
    ra144_enc_copy_and_dup(self.buffer_a, self.adapt_cb, cba_idx)
    m[0] = (ra144_enc_irms(self.buffer_a) * gval) >> 12
  }
  m[1] = (@audio_decode.ra144_cb1_base[cb1_idx].reinterpret_as_uint() * gval) >>
    8
  m[2] = (@audio_decode.ra144_cb2_base[cb2_idx].reinterpret_as_uint() * gval) >>
    8
  for i in 0..<106 {
    self.adapt_cb[i] = self.adapt_cb[i + 40]
  }
  let has_cba = cba_idx != 0
  let s1 : FixedArray[Int32]? = if has_cba { Some(self.buffer_a) } else { None }
  ra144_enc_add_wav(
    self.adapt_cb,
    106,
    gain_n,
    has_cba,
    m,
    s1,
    @audio_decode.ra144_cb1_vects,
    cb1_idx * 40,
    @audio_decode.ra144_cb2_vects,
    cb2_idx * 40,
  )
  for i in 0..<10 {
    self.curr_sblock[i] = self.curr_sblock[40 + i]
  }
  let mut overflow = false
  for n in 0..<40 {
    let mut sum = 0xfff
    for i in 1..<11 {
      sum = sum - lpc_coefs[i - 1] * self.curr_sblock[10 + n - i]
    }
    let sum1 = (sum >> 12) + self.adapt_cb[106 + n]
    if sum1 < -32768 || sum1 > 32767 {
      overflow = true
      break
    }
    self.curr_sblock[10 + n] = sum1
  }
  if overflow {
    for i in 0..<50 {
      self.curr_sblock[i] = 0
    }
  }
}

///|
fn ra144_enc_interp(
  self : Ra144Encoder,
  out : FixedArray[Int32],
  a : Int32,
  copy_old : Int32,
  energy : UInt32,
) -> UInt32 {
  let b = 4 - a
  for i in 0..<10 {
    let value = (a * self.lpc0[i] + b * self.lpc1[i]) >> 2
    out[i] = value << 16 >> 16
  }
  match @audio_decode.ra144_eval_refl(out) {
    Some(refl) =>
      (@audio_decode.ra144_refl_rms(refl) * energy) >> 10
    None => {
      let src = if copy_old == 0 { self.lpc0 } else { self.lpc1 }
      for i in 0..<10 {
        out[i] = src[i]
      }
      let rms = if copy_old == 0 {
        self.lpc_refl_rms0
      } else {
        self.lpc_refl_rms1
      }
      (rms * energy) >> 10
    }
  }
}

///|
fn ra144_enc_subblock(
  self : Ra144Encoder,
  qframe : FixedArray[Int32],
  sblock_off : Int32,
  lpc_coefs : FixedArray[Int32],
  rms : UInt32,
  writer : BitWriter,
) -> Unit {
  let coefs = Array::make(10, 0.0)
  for i in 0..<10 {
    coefs[i] = lpc_coefs[i].to_double() / 4096.0
  }
  let work = FixedArray::make(50, 0.0)
  for i in 0..<10 {
    work[i] = self.curr_sblock[40 + i].to_double()
  }
  let zero_input = FixedArray::make(40, 0.0)
  ra144_enc_filterf(work, 10, coefs, zero_input, 40)
  let zero = FixedArray::make(40, 0.0)
  let data = FixedArray::make(40, 0.0)
  for i in 0..<40 {
    zero[i] = work[10 + i]
    data[i] = qframe[sblock_off + i].to_double() - zero[i]
  }
  for i in 0..<10 {
    work[i] = 0.0
  }
  let cba_idx = ra144_enc_adaptive_search(self.adapt_cb, work, coefs, data)
  let cba_vect = FixedArray::make(40, 0.0)
  let m = FixedArray::make(3, 0U)
  if cba_idx != 0 {
    for i in 0..<40 {
      cba_vect[i] = work[10 + i]
    }
    ra144_enc_copy_and_dup(self.buffer_a, self.adapt_cb, cba_idx + 19)
    m[0] = (ra144_enc_irms(self.buffer_a) * rms) >> 12
  }
  let (cb1_idx, cb2_idx) = ra144_enc_fixed_search(work, coefs, data, cba_idx)
  let cb1_raw = FixedArray::make(40, 0.0)
  let cb2_raw = FixedArray::make(40, 0.0)
  for i in 0..<40 {
    cb1_raw[i] = @audio_decode.ra144_cb1_vects[cb1_idx * 40 + i].to_double()
    cb2_raw[i] = @audio_decode.ra144_cb2_vects[cb2_idx * 40 + i].to_double()
  }
  ra144_enc_filterf(work, 10, coefs, cb1_raw, 40)
  let cb1 = FixedArray::make(40, 0.0)
  for i in 0..<40 {
    cb1[i] = work[10 + i]
  }
  m[1] = (@audio_decode.ra144_cb1_base[cb1_idx].reinterpret_as_uint() * rms) >> 8
  ra144_enc_filterf(work, 10, coefs, cb2_raw, 40)
  let cb2 = FixedArray::make(40, 0.0)
  for i in 0..<40 {
    cb2[i] = work[10 + i]
  }
  m[2] = (@audio_decode.ra144_cb2_base[cb2_idx].reinterpret_as_uint() * rms) >> 8
  let mut best_error = 3.402823466e38
  let mut gain = 0
  for n in 0..<256 {
    let exp = @audio_decode.ra144_gain_exp_tab[n]
    let g1 = (((@audio_decode.ra144_gain_val_tab[n * 3 + 1].reinterpret_as_uint() *
      m[1]) >>
      exp).reinterpret_as_int().to_double()) /
      4096.0
    let g2 = (((@audio_decode.ra144_gain_val_tab[n * 3 + 2].reinterpret_as_uint() *
      m[2]) >>
      exp).reinterpret_as_int().to_double()) /
      4096.0
    let g0 = if cba_idx != 0 {
      (((@audio_decode.ra144_gain_val_tab[n * 3].reinterpret_as_uint() * m[0]) >>
        exp).reinterpret_as_int().to_double()) /
        4096.0
    } else {
      0.0
    }
    let mut error = 0.0
    for i in 0..<40 {
      let mut value = zero[i] + g1 * cb1[i] + g2 * cb2[i]
      if cba_idx != 0 {
        value = value + g0 * cba_vect[i]
      }
      let diff = value - qframe[sblock_off + i].to_double()
      error = error + diff * diff
    }
    if error < best_error {
      best_error = error
      gain = n
    }
  }
  writer.put(cba_idx.reinterpret_as_uint(), 7)
  writer.put(gain.reinterpret_as_uint(), 8)
  writer.put(cb1_idx.reinterpret_as_uint(), 7)
  writer.put(cb2_idx.reinterpret_as_uint(), 7)
  ra144_enc_subblock_synthesis(
    self, lpc_coefs, cba_idx, cb1_idx, cb2_idx, rms, gain,
  )
}

///|
fn ra144_enc_quantize_lpc(
  lpc_in : Array[Double],
  order : Int32,
  precision : Int32,
  min_shift : Int32,
  max_shift : Int32,
  zero_shift : Int32,
) -> (FixedArray[Int32], Int32) {
  let lpc = lpc_in.copy()
  let out = FixedArray::make(order, 0)
  let qmax = (1 << (precision - 1)) - 1
  let mut cmax = 0.0
  for i in 0..<order {
    let a = if lpc[i] < 0.0 { -lpc[i] } else { lpc[i] }
    if a > cmax {
      cmax = a
    }
  }
  if cmax * (1 << max_shift).to_double() < 1.0 {
    return (out, zero_shift)
  }
  let mut sh = max_shift
  while cmax * (1 << sh).to_double() > qmax.to_double() && sh > min_shift {
    sh = sh - 1
  }
  if sh == 0 && cmax > qmax.to_double() {
    let scale = qmax.to_double() / cmax
    for i in 0..<order {
      lpc[i] = lpc[i] * scale
    }
  }
  let mut error = 0.0
  for i in 0..<order {
    error = error - lpc[i] * (1 << sh).to_double()
    let q = @math.floor(error + 0.5).to_int().clamp(min=-qmax, max=qmax)
    out[i] = q
    error = error - q.to_double()
  }
  (out, sh)
}

///|
/// FFmpeg's `lpc_apply_welch_window_c` (the even-length form) plus
/// `lpc_compute_autocorr_c`, with the same +1.0 seed on every lag.
fn ra144_enc_autocorr(samples : Array[Int64]) -> Array[Double] {
  let n = samples.length()
  let n2 = n >> 1
  let c = 2.0 / (n - 1).to_double()
  let windowed = Array::make(n, 0.0)
  for i in 0..<n2 {
    let mut w = c - n2.to_double() + i.to_double()
    w = 1.0 - w * w
    let left = n2 - i - 1
    windowed[left] = samples[left].to_double() * w
    let right = n2 + i
    windowed[right] = samples[right].to_double() * w
  }
  let autoc = Array::make(11, 1.0)
  for j in 0..<11 {
    let mut sum = 1.0
    for i = j; i < n; i = i + 1 {
      sum = sum + windowed[i] * windowed[i - j]
    }
    autoc[j] = sum
  }
  autoc
}

///|
/// Encode PCM samples as RealAudio 14.4 packets (20 bytes per 160 samples).
pub fn ra144_encode(samples : Array[Int32]) -> Bytes {
  let enc = Ra144Encoder::new()
  let out : Array[Byte] = []
  let n = samples.length()
  let frames = (n + 159) / 160
  for f in 0..<frames {
    let frame = FixedArray::make(160, 0)
    let ahead = FixedArray::make(60, 0)
    let base = f * 160
    for i in 0..<160 {
      let idx = base + i
      if idx < n {
        frame[i] = samples[idx]
      }
    }
    for i in 0..<60 {
      let idx = base + 160 + i
      if idx < n {
        ahead[i] = samples[idx]
      }
    }
    let packet = enc.encode_frame(frame, ahead)
    for b in packet {
      out.push(b)
    }
  }
  Bytes::from_array(out)
}

///|
fn Ra144Encoder::encode_frame(
  self : Ra144Encoder,
  frame : FixedArray[Int32],
  ahead : FixedArray[Int32],
) -> Bytes {
  let qframe = FixedArray::makei(160, i => frame[i] >> 2)
  let qahead = FixedArray::makei(60, i => ahead[i] >> 2)
  let lpc_data : Array[Int64] = Array::make(160, 0L)
  let mut energy_i : Int64 = 0L
  for i in 0..<100 {
    let v = qframe[60 + i]
    lpc_data[i] = v.to_int64()
    energy_i = energy_i + ((v.to_int64() * v.to_int64()) >> 4)
  }
  for i in 0..<60 {
    let v = qahead[i]
    lpc_data[100 + i] = v.to_int64()
    energy_i = energy_i + ((v.to_int64() * v.to_int64()) >> 4)
  }
  let energy_sqrt = @audio_decode.ra144_scaled_sqrt(
    (energy_i >> 5).to_int().reinterpret_as_uint(),
  ) >>
    10
  let energy_index = ra144_enc_quantize(
    energy_sqrt.reinterpret_as_int(),
    @audio_decode.ra144_energy_tab,
  )
  let energy = @audio_decode.ra144_energy_tab[energy_index].reinterpret_as_uint()

  let writer = BitWriter::new()
  let autoc = ra144_enc_autocorr(lpc_data)
  let orders = flac_lpc_levinson(autoc, 10)
  let (qcoefs, shift) = ra144_enc_quantize_lpc(orders[9], 10, 16, 0, 12, 0)
  let block3 = FixedArray::make(10, 0)
  for i in 0..<10 {
    let value = -qcoefs[i] * (1 << (12 - shift))
    block3[i] = value << 16 >> 16
  }
  let lpc_refl = FixedArray::make(10, 0)
  match @audio_decode.ra144_eval_refl(block3) {
    Some(refl) =>
      for i in 0..<10 {
        lpc_refl[i] = refl[i]
      }
    None => {
      for i in 0..<10 {
        block3[i] = self.lpc1[i]
      }
      match @audio_decode.ra144_eval_refl(block3) {
        Some(refl) =>
          for i in 0..<10 {
            lpc_refl[i] = refl[i]
          }
        None => ()
      }
    }
  }
  for i in 0..<10 {
    let idx = ra144_enc_quantize(
      lpc_refl[i],
      @audio_decode.ra144_refl_tables[i],
    )
    writer.put(idx.reinterpret_as_uint(), ra144_enc_widths[i])
    lpc_refl[i] = @audio_decode.ra144_refl_tables[i][idx]
  }
  self.lpc_refl_rms0 = @audio_decode.ra144_refl_rms(lpc_refl)
  @audio_decode.ra144_eval_lpc(self.lpc0, lpc_refl)

  let blocks : Array[FixedArray[Int32]] = []
  for _ in 0..<4 {
    blocks.push(FixedArray::make(10, 0))
  }
  let rms = FixedArray::make(4, 0U)
  rms[0] = ra144_enc_interp(self, blocks[0], 1, 1, self.old_energy)
  rms[1] = ra144_enc_interp(
    self,
    blocks[1],
    2,
    if energy <= self.old_energy { 1 } else { 0 },
    @audio_decode.ra144_scaled_sqrt(energy * self.old_energy) >> 12,
  )
  rms[2] = ra144_enc_interp(self, blocks[2], 3, 0, energy)
  rms[3] = (self.lpc_refl_rms0 * energy) >> 10
  for i in 0..<10 {
    blocks[3][i] = self.lpc0[i]
  }
  let energy_bits = ra144_enc_quantize(
    energy.reinterpret_as_int(),
    @audio_decode.ra144_energy_tab,
  )
  writer.put(energy_bits.reinterpret_as_uint(), 5)
  for i in 0..<4 {
    ra144_enc_subblock(self, qframe, i * 40, blocks[i], rms[i], writer)
  }
  let packet = writer.finish()
  self.old_energy = energy
  self.lpc_refl_rms1 = self.lpc_refl_rms0
  let tmp = self.lpc0
  self.lpc0 = self.lpc1
  self.lpc1 = tmp
  packet
}
