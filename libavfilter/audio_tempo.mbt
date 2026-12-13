// Tempo scaling (WSOLA) from FFmpeg libavfilter/af_atempo.c
// Copyright (c) 2012 Pavel Koshevoy
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.

///|
/// The sample format the filter runs in, as FFmpeg negotiates it: the
/// fragment blending rounds to this format after every overlap.
pub(all) enum TempoFormat {
  Uint8
  Int16
  Int32
  Float
}

///|
fn TempoFormat::store(self : TempoFormat, sample : Double) -> Float {
  match self {
    Uint8 => Float::from_double(sample * 128.0 + 128.0)
    Int16 => Float::from_double(sample * 32768.0)
    Int32 => Float::from_double(sample * 2147483648.0)
    Float => Float::from_double(sample)
  }
}

///|
fn TempoFormat::load(self : TempoFormat, value : Float) -> Double {
  match self {
    Uint8 => (value.to_double() - 128.0) / 128.0
    Int16 => value.to_double() / 32768.0
    Int32 => value.to_double() / 2147483648.0
    Float => value.to_double()
  }
}

///|
/// `yae_blend`: one float blend, cast back to the sample format.
fn TempoFormat::blend(
  self : TempoFormat,
  a : Float,
  b : Float,
  w0 : Float,
  w1 : Float,
) -> Float {
  let mixed = a * w0 + b * w1
  match self {
    Float => mixed
    Int32 => Float::from_int(mixed.to_int())
    Int16 => {
      let bits = mixed.to_int() & 0xFFFF
      Float::from_int(if bits >= 0x8000 { bits - 0x10000 } else { bits })
    }
    Uint8 => Float::from_int(mixed.to_int() & 0xFF)
  }
}

///|
priv struct Tempo {
  // 0: input sample position, 1: output sample position
  mut position0 : Int
  mut position1 : Int
  // Ring-buffer house keeping.
  mut size : Int
  mut head : Int
  mut tail : Int
  mut nfrag : Int
  // The input and output position when the tempo was last set.
  origin : Array[Int]
  // [fragment][0: input position, 1: output position]
  frag_position : Array[Array[Int]]
  frag_nsamples : Array[Int]
  // Packed fragment samples, [sample * channels + channel].
  frag_data : Array[Array[Float]]
  // The real input of the forward transform (2 * (window + 1) floats)
  // and the interleaved real/imaginary spectrum.
  frag_xdat_in : Array[Array[Float]]
  frag_xdat : Array[Array[Float]]
  hann : Array[Float]
  cos_table : Array[Double]
  sin_table : Array[Double]
  ring : Array[Float]
  input : Array[Float]
  output : Array[Float]
  // The transforms run in double precision: the alignment only reads the
  // correlation's largest sample, so rounding there never moves a peak.
  fft_re : Array[Double]
  fft_im : Array[Double]
  correlation : Array[Float]
  window : Int
  ring_capacity : Int
  channels : Int
  tempo : Double
  format : TempoFormat
}

///|
/// `yae_reset`: the window is `sample_rate / 24`, rounded up to a power
/// of two.
fn tempo_window(sample_rate : Int32) -> Int {
  let target = (sample_rate.to_int() / 24).max(1)
  let mut power = 1
  while power * 2 <= target {
    power = power * 2
  }
  if power < target {
    power = power * 2
  }
  power
}

///|
fn tempo_new(
  input : Array[Float],
  channels : Int,
  sample_rate : Int32,
  tempo : Double,
  format : TempoFormat,
) -> Tempo {
  let window = tempo_window(sample_rate)
  let fft_len = window * 2
  let half = fft_len / 2
  let turns = 2.0 * @math.PI / fft_len.to_double()
  let zero = (0.0 : Float)
  {
    position0: 0,
    position1: 0,
    size: 0,
    head: 0,
    tail: 0,
    nfrag: 0,
    origin: [0, 0],
    // The first fragment starts half a window before the input, so the
    // left half of the first blend needs no renormalization.
    frag_position: [[-window / 2, -window / 2], [0, 0]],
    frag_nsamples: [0, 0],
    frag_data: Array::makei(2, fn(_) { Array::make(window * channels, zero) }),
    frag_xdat_in: Array::makei(2, fn(_) { Array::make(fft_len + 2, zero) }),
    frag_xdat: Array::makei(2, fn(_) { Array::make(fft_len + 2, zero) }),
    hann: Array::makei(window, i => {
      let t = i.to_double() / (window - 1).to_double()
      Float::from_double(0.5 * (1.0 - @libavutil.av_cos(2.0 * @math.PI * t)))
    }),
    cos_table: Array::makei(half, i => @libavutil.av_cos(turns * i.to_double())),
    sin_table: Array::makei(half, i => @libavutil.av_sin(turns * i.to_double())),
    ring: Array::make(window * 3 * channels, zero),
    input,
    output: [],
    fft_re: Array::make(fft_len, 0.0),
    fft_im: Array::make(fft_len, 0.0),
    correlation: Array::make(window, zero),
    window,
    ring_capacity: window * 3,
    channels,
    tempo,
    format,
  }
}

///|
/// Radix-2 fast Fourier transform in place, `Double` arithmetic. The
/// forward transform uses `e^(-2*pi*i*k*n/N)`, the inverse the conjugate
/// sign and a `1/N` scale.
fn tempo_fft(st : Tempo, inverse : Bool) -> Unit {
  let re = st.fft_re
  let im = st.fft_im
  let n = re.length()
  let mut j = 0
  for i in 1..<n {
    let mut bit = n >> 1
    while (j & bit) != 0 {
      j = j ^ bit
      bit = bit >> 1
    }
    j = j | bit
    if i < j {
      let tr = re[i]
      re[i] = re[j]
      re[j] = tr
      let ti = im[i]
      im[i] = im[j]
      im[j] = ti
    }
  }
  let mut size = 2
  while size <= n {
    let stride = size >> 1
    let step = n / size
    let mut start = 0
    while start < n {
      for k in 0..<stride {
        let index = k * step
        let wr = st.cos_table[index]
        let wi = if inverse {
          st.sin_table[index]
        } else {
          -(st.sin_table[index])
        }
        let a = start + k
        let b = a + stride
        let tr = re[b] * wr - im[b] * wi
        let ti = re[b] * wi + im[b] * wr
        re[b] = re[a] - tr
        im[b] = im[a] - ti
        re[a] = re[a] + tr
        im[a] = im[a] + ti
      }
      start = start + size
    }
    size = size << 1
  }
  if inverse {
    let scale = 1.0 / n.to_double()
    for i in 0..<n {
      re[i] = re[i] * scale
      im[i] = im[i] * scale
    }
  }
}

///|
/// `yae_load_data`: copy input into the ring buffer up to `stop_here`.
/// Returns false when the input runs out first.
fn tempo_load_data(st : Tempo, stop_here : Int) -> Bool {
  if stop_here <= st.position0 {
    return true
  }
  let channels = st.channels
  let capacity = st.ring_capacity
  let total = st.input.length() / channels
  while st.position0 < stop_here && st.position0 < total {
    for c in 0..<channels {
      st.ring[st.tail * channels + c] = st.input[st.position0 * channels + c]
    }
    st.position0 = st.position0 + 1
    st.size = (st.size + 1).min(capacity)
    st.tail = (st.tail + 1) % capacity
    st.head = if st.size < capacity { st.tail - st.size } else { st.tail }
  }
  st.position0 == stop_here
}

///|
/// `yae_load_frag`: fill the current fragment from the ring buffer,
/// pulling input first when `from_input` is set. Returns false when more
/// input is required.
fn tempo_load_frag(st : Tempo, from_input : Bool) -> Bool {
  let curr = st.nfrag % 2
  let stop_here = st.frag_position[curr][0] + st.window
  if from_input && !tempo_load_data(st, stop_here) {
    return false
  }
  let missing = (stop_here - st.position0).max(0)
  let nsamples = if missing < st.window { st.window - missing } else { 0 }
  st.frag_nsamples[curr] = nsamples
  let start = st.position0 - st.size
  // What we don't have we substitute with zeros.
  let zeros = if st.frag_position[curr][0] < start {
    (start - st.frag_position[curr][0]).min(nsamples)
  } else {
    0
  }
  if zeros == nsamples {
    return true
  }
  let data = st.frag_data[curr]
  let channels = st.channels
  let capacity = st.ring_capacity
  let first = st.head + st.frag_position[curr][0] + zeros - start
  for i in 0..<(nsamples - zeros) {
    let ring_index = (first + i) % capacity
    for c in 0..<channels {
      data[(zeros + i) * channels + c] = st.ring[ring_index * channels + c]
    }
  }
  true
}

///|
/// `yae_downmix` and the real-to-complex transform: the loudest channel
/// of each sample becomes the mono waveform the alignment correlates.
fn tempo_forward(st : Tempo, curr : Int) -> Unit {
  let window = st.window
  let channels = st.channels
  let data = st.frag_data[curr]
  let xdat_in = st.frag_xdat_in[curr]
  let limit = Float::from_double(
    match st.format {
      Uint8 => 127.0
      Int16 => 32767.0
      Int32 => 2147483647.0
      Float => 1.0
    },
  )
  for i in 0..<xdat_in.length() {
    xdat_in[i] = 0.0
  }
  for n in 0..<st.frag_nsamples[curr] {
    let base = n * channels
    let mut peak = data[base]
    let mut magnitude = limit.min(peak.abs())
    for c in 1..<channels {
      let sample = data[base + c]
      let candidate = limit.min(sample.abs())
      if magnitude < candidate {
        magnitude = candidate
        peak = sample
      }
    }
    xdat_in[n] = peak
  }
  let re = st.fft_re
  let im = st.fft_im
  for i in 0..<re.length() {
    re[i] = if i < window { xdat_in[i].to_double() } else { 0.0 }
    im[i] = 0.0
  }
  tempo_fft(st, false)
  let xdat = st.frag_xdat[curr]
  for k in 0..=window {
    xdat[2 * k] = Float::from_double(re[k])
    xdat[2 * k + 1] = Float::from_double(im[k])
  }
}

///|
/// `yae_xcorr_via_rdft`: correlate the previous and the current
/// fragment: the spectrum product is `prev` times the conjugate of
/// `frag`, so `correlation[i]` scores the fragment at `i - window / 2`
/// samples from its nominal position.
fn tempo_correlate(st : Tempo, prev : Int, curr : Int) -> Unit {
  let a = st.frag_xdat[prev]
  let b = st.frag_xdat[curr]
  let re = st.fft_re
  let im = st.fft_im
  let n = re.length()
  for k in 0..=st.window {
    let ar = a[2 * k]
    let ai = a[2 * k + 1]
    let br = b[2 * k]
    let bi = b[2 * k + 1]
    re[k] = ar.to_double() * br.to_double() + ai.to_double() * bi.to_double()
    im[k] =
      ai.to_double() * br.to_double() - ar.to_double() * bi.to_double()
    // (The C multiplies `prev` by the conjugate of `frag`, so lag i is
    // the match of a fragment starting at its nominal position plus i.)
  }
  // The spectrum of a real signal is Hermitian.
  for k in (st.window + 1)..<n {
    re[k] = re[n - k]
    im[k] = -(im[n - k])
  }
  tempo_fft(st, true)
  for i in 0..<st.window {
    st.correlation[i] = Float::from_double(re[i])
  }
}

///|
/// `yae_adjust_position`: shift the current fragment to where it best
/// matches the previous one. Returns the applied correction.
fn tempo_adjust_position(st : Tempo) -> Int {
  let prev = (st.nfrag + 1) % 2
  let curr = st.nfrag % 2
  let window = st.window
  let half = window / 2
  let prev_output_position =
    (st.frag_position[prev][1] - st.origin[1] + half).to_double() * st.tempo
  let ideal_output_position =
    (st.frag_position[prev][0] - st.origin[0] + half).to_double()
  let drift = (prev_output_position - ideal_output_position).to_int()
  tempo_correlate(st, prev, curr)
  let i0 = (half - half - drift).max(0).min(window)
  let i1 = (half + half - drift).min(window - window / 16).max(0)
  let mut best_offset = -drift
  let mut best_metric = (-3.4028234663852886e+38 : Float)
  for i in i0..<i1 {
    let drifti = Float::from_int(drift + i)
    let weight = drifti * Float::from_int(i - i0) * Float::from_int(i1 - i)
    let metric = st.correlation[i] * weight
    if metric > best_metric {
      best_metric = metric
      best_offset = i - half
    }
  }
  if best_offset != 0 {
    // Adjust the position; the fragment is reloaded by the caller.
    st.frag_position[curr][0] = st.frag_position[curr][0] - best_offset
    st.frag_nsamples[curr] = 0
  }
  best_offset
}

///|
/// `yae_overlap_add`: blend the overlap of the previous and the current
/// fragment into the output.
fn tempo_overlap_add(st : Tempo) -> Unit {
  let prev = (st.nfrag + 1) % 2
  let curr = st.nfrag % 2
  let start_here = st.position1.max(st.frag_position[curr][1])
  let stop_here = (st.frag_position[prev][1] + st.frag_nsamples[prev]).min(
    st.frag_position[curr][1] + st.frag_nsamples[curr],
  )
  let ia = start_here - st.frag_position[prev][1]
  let ib = start_here - st.frag_position[curr][1]
  let channels = st.channels
  let a_plane = st.frag_data[prev]
  let b_plane = st.frag_data[curr]
  for i in 0..<(stop_here - start_here) {
    let w0 = st.hann[ia + i]
    let w1 = st.hann[ib + i]
    // Samples before the start of the input pass through untouched.
    let passthrough = st.frag_position[curr][0] + i < 0
    for c in 0..<channels {
      let a = a_plane[(ia + i) * channels + c]
      let b = b_plane[(ib + i) * channels + c]
      st.output.push(if passthrough { a } else { st.format.blend(a, b, w0, w1) })
    }
    st.position1 = st.position1 + 1
  }
}

///|
/// `yae_advance_to_next_frag`.
fn tempo_advance(st : Tempo) -> Unit {
  let fragment_step = st.tempo * (st.window / 2).to_double()
  st.nfrag = st.nfrag + 1
  let prev = (st.nfrag + 1) % 2
  let curr = st.nfrag % 2
  st.frag_position[curr][0] =
    st.frag_position[prev][0] + fragment_step.to_int()
  st.frag_position[curr][1] =
    st.frag_position[prev][1] + st.window / 2
  st.frag_nsamples[curr] = 0
}

///|
/// `yae_flush`: emit what is left of the current fragment.
fn tempo_flush(st : Tempo) -> Unit {
  if st.nfrag == 0 {
    return
  }
  while true {
    let curr = st.nfrag % 2
    let position_in = st.frag_position[curr][0]
    let position_out = st.frag_position[curr][1]
    let nsamples = st.frag_nsamples[curr]
    // The current fragment is already flushed.
    if st.position0 == position_in + nsamples &&
      st.position1 == position_out + nsamples {
      return
    }
    // Finish loading the current (possibly partial) fragment.
    if position_in + nsamples < st.position0 {
      ignore(tempo_load_frag(st, false))
      tempo_forward(st, curr)
      if tempo_adjust_position(st) != 0 {
        ignore(tempo_load_frag(st, false))
      }
    }
    let overlap_end = st.frag_position[curr][1] +
      (st.window / 2).min(st.frag_nsamples[curr])
    while st.position1 < overlap_end {
      tempo_overlap_add(st)
    }
    // Not all of the input samples have been consumed.
    if st.frag_position[curr][0] + st.frag_nsamples[curr] < st.position0 {
      tempo_advance(st)
      continue
    }
    // The remainder of the current fragment.
    let start_here = st.position1.max(overlap_end)
    let stop_here = st.frag_position[curr][1] + st.frag_nsamples[curr]
    let offset = start_here - st.frag_position[curr][1]
    let count = stop_here - start_here
    let data = st.frag_data[curr]
    for i in 0..<count {
      for c in 0..<st.channels {
        st.output.push(data[(offset + i) * st.channels + c])
      }
    }
    st.position1 = st.position1 + count
    if st.position1 == stop_here {
      return
    }
  }
}

///|
/// `yae_apply` over the whole input. The output never depends on how a
/// caller splits the input, so the filter consumes it in one pass and
/// then flushes.
fn tempo_run(st : Tempo) -> Unit {
  while true {
    let curr = st.nfrag % 2
    if !tempo_load_frag(st, true) {
      break
    }
    tempo_forward(st, curr)
    // The second fragment must be loaded before alignment can start.
    if st.nfrag == 0 {
      tempo_advance(st)
      continue
    }
    if tempo_adjust_position(st) != 0 {
      // Reload the fragment at the corrected position.
      if !tempo_load_frag(st, true) {
        break
      }
      tempo_forward(st, curr)
    }
    tempo_overlap_add(st)
    tempo_advance(st)
  }
  tempo_flush(st)
}

///|
/// Change the tempo of planar PCM without changing the pitch, like
/// FFmpeg's `atempo` filter (WSOLA). `tempo` is the speed-up factor,
/// 0.5 to 100; the output has about `1 / tempo` times the input length
/// and keeps `sample_rate`. `format` is the sample format the filter
/// rounds its blends to, as FFmpeg negotiates it from the input.
///
/// ```mbt check
/// test {
///   let pcm = [[0.0, 0.25, 0.5, -0.5, -0.25, 0.0, 0.125, 0.375]]
///   let faster = @libavfilter.audio_tempo(
///     pcm,
///     tempo=2.0,
///     format=Float,
///     sample_rate=48000,
///   ).unwrap()
///   assert_eq(faster.length(), 1)
///   assert_true(faster[0].length() < pcm[0].length())
///   assert_true(
///     @libavfilter.audio_tempo(pcm, tempo=0.25, format=Float, sample_rate=48000)
///     is Err(_),
///   )
/// }
/// ```
pub fn audio_tempo(
  samples : Array[Array[Double]],
  tempo~ : Double,
  format~ : TempoFormat,
  sample_rate~ : Int32,
) -> Result[Array[Array[Double]], String] {
  if !(tempo >= 0.5 && tempo <= 100.0) {
    return Err("Tempo must be between 0.5 and 100")
  }
  guard samples.get(0) is Some(first) &&
    samples.all(plane => plane.length() == first.length()) else {
    return Err("Tempo requires equally sized PCM planes")
  }
  if tempo_window(sample_rate) < 16 {
    return Err("Tempo needs a sample rate of at least 384 Hz")
  }
  let channels = samples.length()
  let length = first.length()
  let input = Array::makei(length * channels, fn(index) {
    format.store(samples[index % channels][index / channels])
  })
  let st = tempo_new(input, channels, sample_rate, tempo, format)
  tempo_run(st)
  let out_length = st.output.length() / channels
  Ok(
    Array::makei(channels, fn(c) {
      Array::makei(out_length, fn(i) { format.load(st.output[i * channels + c]) })
    }),
  )
}
