///|
priv enum PcmEditAmount {
  Samples(Int64)
  Microseconds(Int64)
  DelayTime(Float, seconds~ : Bool)
}

///|
priv enum PcmTrimEnd {
  EndAt(PcmEditAmount)
  KeepDuration(PcmEditAmount)
}

///|
/// `volume`'s `precision` option: `fixed` (8-bit fixed point on integer
/// PCM), `float` (32-bit, the default) or `double` (64-bit).
priv enum PcmVolumePrecision {
  VolumeFixed
  VolumeFloat
  VolumeDouble
}

///|
priv enum PcmEdit {
  Null
  SetSamples(count~ : Int64, pad~ : Bool)
  Trim(PcmEditAmount?, PcmTrimEnd?)
  Delay(Array[PcmEditAmount], repeat_last~ : Bool)
  Pad(PcmEditAmount, minimum~ : Bool)
  Reverse
  Loop(Int64, Int64, Int64)
  Fade(PcmFade)
  AcrossFade(
    inputs~ : Int,
    nb_samples~ : Int64,
    duration~ : PcmEditAmount?,
    overlap~ : Bool,
    curve1~ : @avfilter.FadeCurve,
    curve2~ : @avfilter.FadeCurve,
  )
  SilenceDetect(
    noise~ : Double,
    duration~ : PcmEditAmount,
    mono~ : Bool,
  )
  Echo(Array[(Float, Float)], in_gain~ : Float, out_gain~ : Float)
  Biquad(PcmBiquad)
  Dynamics(@avfilter.AudioDynamics)
  SidechainDynamics(@avfilter.AudioDynamics, Double)
  Loudnorm(PcmLoudnorm)
  Limit(@avfilter.AudioLimiter)
  RemoveSilence(PcmSilenceRemove)
  Pan(PcmPan)
  DcShift(shift~ : Double, limiter_gain~ : Double)
  SoftClip(@avfilter.SoftClipCurve, threshold~ : Double, output~ : Double, param~ : Double, oversample~ : Int)
  Tremolo(Double, Double)
  Vibrato(Double, Double)
  ExtraStereo(Float, clip~ : Bool)
  StereoWiden(delay~ : Float, feedback~ : Float, crossfeed~ : Float, drymix~ : Float)
  StereoTools(PcmStereoTools)
  Deesser(Double, Double, Double, @avfilter.AudioDeesserMode)
  SpeechNorm(PcmSpeechNorm)
  Dynaudnorm(PcmDynaudnorm)
  Crystalizer(mult~ : Float, clip~ : Bool, double_precision~ : Bool)
  AContrast(contrast~ : Float, double_precision~ : Bool)
  ADenorm(level~ : Double, kind~ : @avfilter.AudioAdenormKind, double_precision~ : Bool)
  ADerivative(@avfilter.AudioDerivativePrecision?)
  AIntegral(double_precision~ : Bool)
  Earwax
  VirtualBass(cutoff~ : Double, strength~ : Double)
  CompensationDelay(
    mm~ : Int,
    cm~ : Int,
    m~ : Int,
    dry~ : Double,
    wet~ : Double,
    temp~ : Int,
  )
  ACrusher(
    level_in~ : Double,
    level_out~ : Double,
    bits~ : Double,
    mix~ : Double,
    mode~ : @avfilter.AudioCrusherMode,
    dc~ : Double,
    aa~ : Double,
    reduction~ : Double,
    lfo~ : Bool,
    lforange~ : Double,
    lforate~ : Double,
  )
  ATilt(
    freq~ : Double,
    slope~ : Double,
    width~ : Double,
    order~ : Int,
    level~ : Double,
    double_precision~ : Bool,
  )
  AEmphasis(
    level_in~ : Double,
    level_out~ : Double,
    production~ : Bool,
    kind~ : @avfilter.AudioEmphasisType,
  )
  ADecorrelate(stages~ : Int, seed~ : Int64)
  ASuperCut(
    kind~ : @avfilter.AudioSuperCutKind,
    cutoff~ : Double,
    order~ : Int,
    level~ : Double,
    qfactor~ : Double,
    double_precision~ : Bool,
  )
  APulsator(
    level_in~ : Double,
    level_out~ : Double,
    mode~ : @avfilter.AudioPulsatorMode,
    amount~ : Double,
    offset_l~ : Double,
    offset_r~ : Double,
    width~ : Double,
    timing~ : @avfilter.AudioPulsatorTiming,
    freq~ : Double,
  )
  ASubBoost(
    dry~ : Double,
    wet~ : Double,
    boost~ : Double,
    decay~ : Double,
    feedback~ : Double,
    cutoff~ : Double,
    slope~ : Double,
    delay~ : Double,
    channels~ : UInt32,
  )
  AExciter(
    level_in~ : Double,
    level_out~ : Double,
    amount~ : Double,
    drive~ : Double,
    blend~ : Double,
    freq~ : Double,
    ceil~ : Double,
    listen~ : Bool,
  )
  AFreqShift(
    shift~ : Double,
    level~ : Double,
    order~ : Int,
    phase_only~ : Bool,
    double_precision~ : Bool,
  )
  ADynamicsSmooth(sensitivity~ : Double, basefreq~ : Double)
  AFwtdn(
    sigma~ : Double,
    levels~ : Int,
    wavelet~ : @avfilter.AfwtdnWavelet,
    percent~ : Double,
    profile~ : Bool,
    adaptive~ : Bool,
    nb_samples~ : Int,
    softness~ : Double,
  )
  ANEqualizer(Array[@avfilter.ANEqualizerBand])
  ANlmdn(
    strength~ : Double,
    patch~ : Int64,
    research~ : Int64,
    smooth~ : Double,
    output~ : @avfilter.AnlmdnOutput,
  )
  ADeclick(
    declip~ : Bool,
    window~ : Double,
    overlap~ : Double,
    ar~ : Double,
    threshold~ : Double,
    burst~ : Double,
    histogram~ : Int32,
    overlap_mode~ : @avfilter.DeclickOverlap,
  )
  AFir(
    dry_gain~ : Double,
    wet_gain~ : Double,
    length~ : Double,
    ir_norm~ : Double,
    ir_link~ : Bool,
    ir_gain~ : Double,
    ir_format~ : @avfilter.AFirFormat,
    max_ir_len~ : Double,
    minp~ : Int32,
    maxp~ : Int32,
    precision~ : @avfilter.AudioBiquadPrecision?,
  )
  AFftDn(
    noise_reduction~ : Double,
    noise_floor~ : Double,
    noise_type~ : @avfilter.FftDnNoiseType,
    band_noise~ : String,
    residual_floor~ : Double,
    track_noise~ : Bool,
    track_residual~ : Bool,
    output_mode~ : @avfilter.FftDnOutputMode,
    ratio~ : Double,
    floor_offset~ : Double,
    noise_floor_link~ : @avfilter.FftDnNoiseLink,
    band_multiplier~ : Double,
    sample_noise_mode~ : @avfilter.FftDnSampleNoise,
    gain_smooth~ : Int32,
  )
  AFftFilt(
    real~ : String,
    imag~ : String,
    win_size~ : Int32,
    win_func~ : @avfilter.WindowFunc,
    overlap~ : Float,
  )
  ADrc(
    transfer~ : String,
    attack~ : Double,
    release~ : Double,
    channels~ : UInt32,
  )
  SuperEqualizer(gains~ : Array[Float])
  ApsyClip(
    level_in~ : Double,
    level_out~ : Double,
    clip~ : Double,
    diff_only~ : Bool,
    adaptive~ : Double,
    iterations~ : Int32,
    auto_level~ : Bool,
  )
  AspectralStats(
    win_size~ : Int32,
    win_func~ : @avfilter.WindowFunc,
    overlap~ : Float,
    measure~ : UInt64,
  )
  Firequalizer(
    gain~ : String,
    gain_entry~ : String,
    delay~ : Double,
    accuracy~ : Double,
    wfunc~ : @avfilter.FirequalizerWindow,
    multi~ : Bool,
    scale~ : @avfilter.FirequalizerScale,
    fft2~ : Bool,
    min_phase~ : Bool,
  )
  Surround(@avfilter.AudioSurroundOptions)
  Headphone(@avfilter.AudioHeadphoneOptions)
  ARnndn(model~ : String, mix~ : Float)
  Aeval(exprs~ : String, channel_layout~ : String)
  DialogueEnhance(
    original~ : Double,
    enhance~ : Double,
    voice~ : Double,
  )
  ADynEq(
    threshold~ : Double,
    dfrequency~ : Double,
    dqfactor~ : Double,
    tfrequency~ : Double,
    tqfactor~ : Double,
    attack~ : Double,
    release~ : Double,
    ratio~ : Double,
    makeup~ : Double,
    range~ : Double,
    mode~ : @avfilter.AudioDynEqMode,
    dftype~ : Int,
    tftype~ : Int,
    detection~ : @avfilter.AudioDynEqDetection,
    precision~ : @avfilter.AudioBiquadPrecision?,
  )
  MCompand(Array[@avfilter.AudioMCompandBand])
  ANLMS(
    order~ : Int,
    mu~ : Double,
    eps~ : Double,
    leakage~ : Double,
    output~ : @avfilter.AudioNLMSOutput,
    fourth~ : Bool,
  )
  AIir(@avfilter.AudioIirOptions)
  AAP(
    order~ : Int,
    projection~ : Int,
    mu~ : Double,
    delta~ : Double,
    output~ : @avfilter.AudioNLMSOutput,
    precision~ : @avfilter.AudioBiquadPrecision?,
  )
  ARLS(
    order~ : Int,
    lambda~ : Double,
    delta~ : Double,
    output~ : @avfilter.AudioNLMSOutput,
    precision~ : @avfilter.AudioBiquadPrecision?,
  )
  Hdcd(
    process_stereo~ : Bool,
    cdt_ms~ : Int,
    force_pe~ : Bool,
    analyze_mode~ : @avfilter.HdcdAnalyzeMode,
    bits_per_sample~ : Int,
  )
  AMultiply
  VolumeDetect
  Sdr(@avfilter.AudioSdrMeasure)
  DrMeter(length~ : Double)
  AStats(length~ : Double, perchannel~ : UInt64, overall~ : UInt64)
  AShowInfo
  ReplayGain
  AXCorrelate(
    size~ : Int,
    algo~ : @avfilter.AudioXCorrelateAlgo,
  )
  Crossfeed(
    strength~ : Double,
    range~ : Double,
    slope~ : Double,
    level_in~ : Double,
    level_out~ : Double,
  )
  Chorus(Array[@avfilter.AudioChorusTap], in_gain~ : Float, out_gain~ : Float)
  Flanger(
    delay~ : Double,
    depth~ : Double,
    regen~ : Double,
    width~ : Double,
    speed~ : Double,
    shape~ : @avfilter.AudioWaveShape,
    channel_phase~ : Double,
    interpolation~ : @avfilter.AudioDelayInterp,
  )
  Phaser(
    in_gain~ : Double,
    out_gain~ : Double,
    delay~ : Double,
    decay~ : Double,
    speed~ : Double,
    shape~ : @avfilter.AudioWaveShape,
  )
  Haas(
    @avfilter.AudioHaasSource,
    @avfilter.AudioHaasSide,
    @avfilter.AudioHaasSide,
    level_in~ : Double,
    level_out~ : Double,
    side_gain~ : Double,
    middle_phase~ : Bool,
  )
  Compand(
    Array[Double],
    Array[Double],
    Array[(Double, Double)],
    soft_knee~ : Double,
    gain~ : Double,
    volume~ : Double,
    delay~ : Double,
  )
  Merge(Int32, @avfilter.AudioMergeLayout)
  Join(Int32, UInt32, Array[@avfilter.AudioJoinMap])
  ChannelMap(String, UInt32)
  ChannelSplit(UInt32, Array[Int], Array[Int])
  ACrossover(@avfilter.ACrossoverOptions)
  Volume(Double, PcmVolumePrecision)
  AFormat(
    formats~ : Array[PcmSampleFormat]?,
    rates~ : Array[Int32]?,
    layout~ : UInt32?,
  )
  SetRate(Int32)
  Tempo(Double)
  Remap(UInt32)
  Resample(Int32)
}

///|
/// The sample format FFmpeg's decoder yields for the stream; the rest of
/// the chain negotiates its arithmetic from it.
priv enum PcmDomain {
  Unsigned8
  Signed16
  Signed32
  Floating
}

///|
/// Decoders that produce float samples; every other decoder is treated as
/// 8-, 16- or 32-bit integer PCM by name.
fn pcm_source_domain(codec : String) -> PcmDomain {
  let floating = [
    "aac", "aac_latm", "mp1", "mp2", "mp3", "ac3", "ac-3", "dnet", "eac3",
    "ec-3", "dts", "vorbis", "opus", "cook", "atrac3", "wmav1", "wmav2",
    "wmapro", "fl32", "fl64",
  ]
  if codec.has_prefix("pcm_f") || floating.contains(codec) {
    Floating
  } else if codec.has_prefix("pcm_u8") {
    Unsigned8
  } else if codec.has_prefix("pcm_s24") ||
    codec.has_prefix("pcm_s32") ||
    codec == "mlp" ||
    codec == "truehd" ||
    codec == "wavpack" {
    Signed32
  } else {
    Signed16
  }
}

///|
fn PcmDomain::tempo_format(self : PcmDomain) -> @avfilter.TempoFormat {
  match self {
    Unsigned8 => Uint8
    Signed16 => Int16
    Signed32 => Int32
    Floating => Float
  }
}

///|
fn PcmDomain::rematrix_domain(self : PcmDomain) -> @avfilter.RematrixDomain {
  match self {
    Unsigned8 | Signed16 => Int16
    Signed32 => Int32
    Floating => Float
  }
}

///|
/// The integer unit `aphaser` truncates its output to; 0 for float PCM.
fn PcmDomain::phaser_scale(self : PcmDomain) -> Double {
  match self {
    Unsigned8 | Signed16 => 32768.0
    Signed32 => 2147483648.0
    Floating => 0.0
  }
}

///|
/// The arithmetic format a `PcmDomain` stands for, used as the reference
/// when `aformat` has to choose one of its sample formats without the
/// negotiation result.
fn pcm_domain_sample_format(domain : PcmDomain) -> PcmSampleFormat {
  match domain {
    Unsigned8 => U8
    Signed16 => S16
    Signed32 => S32
    Floating => Flt
  }
}

///|
fn pcm_clip_int64(value : Int64, low : Int64, high : Int64) -> Int64 {
  if value < low {
    low
  } else if value > high {
    high
  } else {
    value
  }
}

///|
/// Round to nearest, halves to even, then clip into `[low, high]`:
/// `lrintf`/`lrint` followed by the upstream clip. `scaled` is a value
/// already multiplied by the target scale.
fn pcm_scaled_round(scaled : Double, low : Int64, high : Int64) -> Int64 {
  if scaled.is_nan() {
    return 0L
  }
  if scaled <= low.to_double() {
    return low
  }
  if scaled >= high.to_double() {
    return high
  }
  let floor = scaled.floor()
  let frac = scaled - floor
  let rounded = if frac > 0.5 {
    floor + 1.0
  } else if frac < 0.5 {
    floor
  } else if (floor % 2.0) == 0.0 {
    floor
  } else {
    floor + 1.0
  }
  pcm_clip_int64(rounded.to_int64(), low, high)
}

///|
/// Convert planar normalized samples from one sample-format domain to
/// another, following `audioconvert.c`'s integer conversions (shifts for
/// integer narrowing, rounding for float narrowing).
fn pcm_convert_samples_format(
  samples : Array[Array[Double]],
  from : PcmDomain,
  target : PcmSampleFormat,
) -> Array[Array[Double]] raise {
  match target {
    U8 | U8P =>
      match from {
        Unsigned8 => samples
        Signed16 =>
          samples.map(plane =>
            plane.map(value => {
              let raw = pcm_scaled_round(value * 32768.0, -32768L, 32767L)
              let byte = (raw >> 8) + 128L
              (byte.to_double() - 128.0) / 128.0
            })
          )
        Signed32 =>
          samples.map(plane =>
            plane.map(value => {
              let raw = pcm_scaled_round(
                value * 2147483648.0,
                -2147483648L,
                2147483647L,
              )
              let byte = (raw >> 24) + 128L
              (byte.to_double() - 128.0) / 128.0
            })
          )
        Floating =>
          samples.map(plane =>
            plane.map(value => {
              let rounded = pcm_scaled_round(
                value * 128.0,
                -2147483648L,
                2147483647L,
              )
              let byte = pcm_clip_int64(rounded + 128L, 0L, 255L)
              (byte.to_double() - 128.0) / 128.0
            })
          )
      }
    S16 | S16P =>
      match from {
        Unsigned8 | Signed16 => samples
        Signed32 =>
          samples.map(plane =>
            plane.map(value => {
              let raw = pcm_scaled_round(
                value * 2147483648.0,
                -2147483648L,
                2147483647L,
              )
              (raw >> 16).to_double() / 32768.0
            })
          )
        Floating =>
          samples.map(plane =>
            plane.map(value => {
              let raw = pcm_scaled_round(value * 32768.0, -32768L, 32767L)
              raw.to_double() / 32768.0
            })
          )
      }
    S32 | S32P =>
      match from {
        Unsigned8 | Signed16 | Signed32 => samples
        Floating =>
          samples.map(plane =>
            plane.map(value => {
              let raw = pcm_scaled_round(
                value * 2147483648.0,
                -2147483648L,
                2147483647L,
              )
              raw.to_double() / 2147483648.0
            })
          )
      }
    Flt | FltP =>
      samples.map(plane =>
        plane.map(value => Float::from_double(value).to_double())
      )
    Dbl | DblP => samples
    S64 | S64P =>
      fail("decode-audio: aformat sample format s64 is not supported")
  }
}

///|
fn pcm_sample_format_domain(target : PcmSampleFormat) -> PcmDomain raise {
  match target {
    U8 | U8P => Unsigned8
    S16 | S16P => Signed16
    S32 | S32P => Signed32
    Flt | FltP | Dbl | DblP => Floating
    S64 | S64P =>
      fail("decode-audio: aformat sample format s64 is not supported")
  }
}

///|
fn pcm_pick_format(
  candidates : Array[PcmSampleFormat],
  reference : PcmSampleFormat,
) -> PcmSampleFormat {
  let mut best = candidates[0]
  for candidate in candidates {
    if pcm_format_score(candidate, reference) <
      pcm_format_score(best, reference) {
      best = candidate
    }
  }
  best
}

///|
/// Filters that leave a layout remap in floating-point arithmetic, used to
/// decide the domain `aformat=channel_layouts` mixes in.
fn pcm_edit_keeps_float(edit : PcmEdit) -> Bool {
  (edit is Volume(_, precision) && !(precision is VolumeFixed)) ||
  edit is Biquad(_) ||
  edit is Dynamics(_) ||
  edit is SidechainDynamics(_, _) ||
  edit is Loudnorm(_) ||
  edit is Limit(_) ||
  edit is ExtraStereo(_, ..) ||
  edit is StereoWiden(..) ||
  edit is SoftClip(_, ..) ||
  edit is Tremolo(_, _) ||
  edit is Vibrato(_, _) ||
  edit is Chorus(_, ..) ||
  edit is Compand(_, _, _, ..) ||
  edit is Haas(_, _, _, ..) ||
  edit is StereoTools(_) ||
  edit is Crossfeed(..) ||
  edit is SpeechNorm(_) ||
  edit is Dynaudnorm(_) ||
  edit is Deesser(_, _, _, _) ||
  edit is Crystalizer(..) ||
  edit is AContrast(_) ||
  edit is ADenorm(..) ||
  edit is AIntegral(_) ||
  edit is VirtualBass(..) ||
  edit is CompensationDelay(..) ||
  edit is ACrusher(..) ||
  edit is ATilt(..) ||
  edit is AEmphasis(..) ||
  edit is ADecorrelate(..) ||
  edit is ASuperCut(..) ||
  edit is APulsator(..) ||
  edit is ASubBoost(..) ||
  edit is AExciter(..) ||
  edit is AFreqShift(..) ||
  edit is ADynamicsSmooth(..) ||
  edit is AFwtdn(..) ||
  edit is ANlmdn(..) ||
  edit is ADeclick(..) ||
  edit is AFftDn(..) ||
  edit is AFftFilt(..) ||
  edit is ADrc(..) ||
  edit is SuperEqualizer(..) ||
  edit is ApsyClip(..) ||
  edit is AspectralStats(..) ||
  edit is Firequalizer(..) ||
  edit is Surround(_) ||
  edit is Headphone(_) ||
  edit is ARnndn(..) ||
  edit is Aeval(..) ||
  edit is DialogueEnhance(..) ||
  edit is ANEqualizer(_) ||
  edit is ADynEq(..) ||
  edit is MCompand(_) ||
  edit is ANLMS(..)
}

///|
fn pcm_filter_option(option : String) -> (String, String) {
  match option.find("=") {
    Some(at) => (option[:at].to_owned(), option[at + 1:].to_owned())
    None => ("", option)
  }
}

///|
fn pcm_count(text : String) -> Int64 raise {
  let value = @string.parse_int64(text) catch {
    _ => fail("decode-audio: invalid nonnegative sample count \{text}")
  }
  guard value >= 0L else { fail("decode-audio: negative sample count \{text}") }
  value
}

///|
fn pcm_edit_seconds(text : String) -> PcmEditAmount raise {
  let (decimal, scale) = if text.has_suffix("ms") {
    (text[:text.length() - 2].to_owned(), 1000L)
  } else if text.has_suffix("us") {
    (text[:text.length() - 2].to_owned(), 1L)
  } else if text.has_suffix("s") {
    (text[:text.length() - 1].to_owned(), 1000000L)
  } else {
    (text, 1000000L)
  }
  let parts = decimal.split(".").map(part => part.to_owned()).collect()
  let (whole, fraction) = match parts {
    [whole] => (whole, "")
    [whole, fraction] => (whole, fraction)
    _ => fail("decode-audio: invalid decimal seconds \{text}")
  }
  guard whole != "" || fraction != "" else {
    fail("decode-audio: empty duration")
  }
  for char in whole + fraction {
    if char < '0' || char > '9' {
      fail("decode-audio: invalid nonnegative decimal seconds \{text}")
    }
  }
  let seconds = if whole == "" { 0L } else { pcm_count(whole) }
  let padded = fraction + "000000"
  let micros = pcm_count(padded[:6].to_owned()) * scale / 1000000L
  guard seconds <= (0x7fffffffffffffffL - micros) / scale else {
    fail("decode-audio: duration is too large")
  }
  Microseconds(seconds * scale + micros)
}

///|
fn pcm_delay_amount(text : String) -> PcmEditAmount raise {
  if text.has_suffix("S") {
    return Samples(pcm_count(text[:text.length() - 1].to_owned()))
  }
  let numeric = if text.has_suffix("ms") {
    text[:text.length() - 2].to_owned()
  } else if text.has_suffix("s") {
    let whole = pcm_count(text[:text.length() - 1].to_owned())
    return DelayTime(Float::from_double(whole.to_double()), seconds=true)
  } else {
    text
  }
  let value = @string.parse_double(numeric) catch {
    _ => fail("decode-audio: invalid channel delay \{text}")
  }
  guard value >= 0.0 && value.is_finite() else {
    fail("decode-audio: channel delay must be finite and nonnegative")
  }
  // FFmpeg evaluates numeric adelay arguments in float, then truncates.
  DelayTime(Float::from_double(value), seconds=false)
}

///|
fn PcmEditAmount::samples(self : PcmEditAmount, rate : Int32) -> Int64 raise {
  match self {
    Samples(count) => count
    Microseconds(time) => {
      let count = @avu.av_rescale(time, rate.to_int64(), 1000000L)
      if count < 0L {
        fail("decode-audio: audio edit duration is too large")
      }
      count
    }
    DelayTime(value, seconds~) => {
      let scaled = value *
        Float::from_double(rate.to_double()) /
        (if seconds { (1.0 : Float) } else { (1000.0 : Float) })
      let count = scaled.to_double()
      guard count < 9223372036854775808.0 else {
        fail("decode-audio: channel delay is too large")
      }
      count.to_int64()
    }
  }
}

///|
fn pcm_parse_trim(options : String) -> PcmEdit raise {
  let mut start = None
  let mut end = None
  if options != "" {
    for option in options.split(":") {
      let (key, value) = pcm_filter_option(option.to_owned())
      match key {
        "start" | "start_sample" => {
          guard start is None else {
            fail("decode-audio: atrim needs one start bound")
          }
          start = Some(
            if key == "start" {
              pcm_edit_seconds(value)
            } else {
              Samples(pcm_count(value))
            },
          )
        }
        "end" | "end_sample" | "duration" => {
          guard end is None else {
            fail("decode-audio: atrim needs one end bound or duration")
          }
          end = Some(
            match key {
              "end" => EndAt(pcm_edit_seconds(value))
              "end_sample" => EndAt(Samples(pcm_count(value)))
              _ => KeepDuration(pcm_edit_seconds(value))
            },
          )
        }
        _ => fail("decode-audio: unsupported atrim option \{option}")
      }
    }
  }
  Trim(start, end)
}

///|
fn pcm_parse_delay(options : String) -> PcmEdit raise {
  let mut delays = None
  let mut repeat = None
  for option in options.split(":") {
    let (key, value) = pcm_filter_option(option.to_owned())
    match key {
      "" | "delays" if delays is None =>
        delays = Some(value.split("|").map(item => item.to_owned()).collect())
      "all" if repeat is None =>
        repeat = Some(
          match value {
            "1" | "true" => true
            "0" | "false" => false
            _ => fail("decode-audio: adelay all expects 0 or 1")
          },
        )
      _ => fail("decode-audio: invalid or duplicate adelay option \{option}")
    }
  }
  guard delays is Some(values) else {
    fail("decode-audio: adelay needs a list of delays")
  }
  let amounts = []
  for value in values {
    amounts.push(pcm_delay_amount(value))
  }
  Delay(amounts, repeat_last=repeat.unwrap_or(false))
}

///|
fn pcm_parse_padding(options : String) -> PcmEdit raise {
  let (name, value) = pcm_filter_option(options)
  match name {
    "pad_len" => Pad(Samples(pcm_count(value)), minimum=false)
    "whole_len" => Pad(Samples(pcm_count(value)), minimum=true)
    "pad_dur" => Pad(pcm_edit_seconds(value), minimum=false)
    "whole_dur" => Pad(pcm_edit_seconds(value), minimum=true)
    _ =>
      fail(
        "decode-audio: apad needs one of pad_len, whole_len, pad_dur or whole_dur",
      )
  }
}

///|
fn pcm_filter_rate(text : String, filter : String) -> Int32 raise {
  let rate = @string.parse_int(text) catch {
    _ => fail("decode-audio: \{filter} expects a sample rate, got \{text}")
  }
  guard rate > 0 else {
    fail("decode-audio: \{filter} sample rate must be positive")
  }
  rate
}

///|
/// The only option of a filter, given by position or by `key=value`.
fn pcm_filter_single_option(
  options : String,
  filter : String,
  key : String,
) -> String raise {
  if options == "" {
    fail("decode-audio: \{filter} needs a value")
  }
  let (name, value) = pcm_filter_option(options)
  if name == "" || (key == "" || name == key) {
    value
  } else {
    fail("decode-audio: unsupported \{filter} option \{options}")
  }
}

///|
fn pcm_parse_volume_precision(text : String) -> PcmVolumePrecision raise {
  match text {
    "fixed" | "0" => VolumeFixed
    "float" | "1" => VolumeFloat
    "double" | "2" => VolumeDouble
    _ => fail("decode-audio: unsupported volume precision \{text}")
  }
}

///|
/// `volume` takes a factor (or a level with the `dB` suffix), an optional
/// `precision=fixed|float|double`, and the positional order volume,
/// precision.
fn pcm_parse_volume(options : String) -> PcmEdit raise {
  guard options != "" else { fail("decode-audio: volume needs a value") }
  let mut expression : String? = None
  let mut precision = VolumeFloat
  let mut volume_set = false
  let mut precision_set = false
  for option in options.split(":") {
    let (name, value) = pcm_filter_option(option.to_owned())
    let key = if name != "" {
      name
    } else if !volume_set {
      volume_set = true
      "volume"
    } else if !precision_set {
      precision_set = true
      "precision"
    } else {
      fail("decode-audio: unsupported volume option \{option}")
    }
    match key {
      "volume" => {
        volume_set = true
        expression = Some(value)
      }
      "precision" => {
        precision_set = true
        precision = pcm_parse_volume_precision(value)
      }
      _ => fail("decode-audio: unsupported volume option \{option}")
    }
  }
  let value = match expression {
    Some(text) => text
    None => "1.0"
  }
  let factor = if value.has_suffix("dB") {
    let level = @string.parse_double(value[:value.length() - 2].to_owned()) catch {
      _ => fail("decode-audio: unsupported volume expression \{value}")
    }
    @avu.av_pow(10.0, level / 20.0)
  } else {
    @string.parse_double(value) catch {
      _ => fail("decode-audio: unsupported volume expression \{value}")
    }
  }
  guard factor.is_finite() else {
    fail("decode-audio: volume must be a finite number")
  }
  Volume(factor, precision)
}

///|
fn pcm_aformat_sample_format(text : String) -> PcmSampleFormat raise {
  match text {
    "u8" => U8
    "s16" => S16
    "s32" => S32
    "flt" => Flt
    "dbl" => Dbl
    "u8p" => U8P
    "s16p" => S16P
    "s32p" => S32P
    "fltp" => FltP
    "dblp" => DblP
    "s64" => S64
    "s64p" => S64P
    _ => fail("decode-audio: unsupported aformat sample format \{text}")
  }
}

///|
fn pcm_parse_aformat_sample_formats(
  value : String,
) -> Array[PcmSampleFormat] raise {
  guard value != "" else { fail("decode-audio: aformat sample_fmts is empty") }
  let formats : Array[PcmSampleFormat] = []
  for item in value.split("|") {
    formats.push(pcm_aformat_sample_format(item.to_owned()))
  }
  formats
}

///|
fn pcm_parse_aformat_sample_rates(value : String) -> Array[Int32] raise {
  guard value != "" else { fail("decode-audio: aformat sample_rates is empty") }
  let rates : Array[Int32] = []
  for item in value.split("|") {
    let text = item.to_owned()
    let rate = @string.parse_int(text) catch {
      _ => fail("decode-audio: aformat expects a sample rate, got \{text}")
    }
    guard rate > 0 else {
      fail("decode-audio: aformat sample rate must be positive")
    }
    rates.push(rate)
  }
  rates
}

///|
fn pcm_parse_aformat_layouts(value : String) -> UInt32 raise {
  let items = value.split("|").collect()
  guard !items.is_empty() else {
    fail("decode-audio: aformat needs a channel layout")
  }
  let mut chosen : UInt32? = None
  for item in items {
    let text = item.to_owned()
    guard @avfilter.av_channel_layout_from_name(text) is Some(mask) else {
      fail("decode-audio: unsupported aformat channel layout \{text}")
    }
    if chosen is None {
      chosen = Some(mask)
    }
  }
  match chosen {
    Some(mask) => mask
    None => fail("decode-audio: aformat needs a channel layout")
  }
}

///|
/// `aformat` carries up to three array options: `sample_fmts`/`f`,
/// `sample_rates`/`r` and `channel_layouts`/`cl`, in that positional order.
/// A layout-only filter still lowers to the `Remap` edit the rest of the
/// pipeline already understands.
fn pcm_parse_layouts(options : String) -> PcmEdit raise {
  let mut formats : Array[PcmSampleFormat]? = None
  let mut rates : Array[Int32]? = None
  let mut layout : UInt32? = None
  let mut positional = 0
  let keys = ["sample_fmts", "sample_rates", "channel_layouts"]
  for option in options.split(":") {
    let (name, value) = pcm_filter_option(option.to_owned())
    let key = if name != "" {
      name
    } else if positional < keys.length() {
      let key = keys[positional]
      positional += 1
      key
    } else {
      fail("decode-audio: unsupported aformat option \{option}")
    }
    match key {
      "sample_fmts" | "f" => formats = Some(pcm_parse_aformat_sample_formats(value))
      "sample_rates" | "r" => rates = Some(pcm_parse_aformat_sample_rates(value))
      "channel_layouts" | "cl" =>
        layout = Some(pcm_parse_aformat_layouts(value))
      _ => fail("decode-audio: unsupported aformat option \{option}")
    }
  }
  match (formats, rates, layout) {
    (None, None, Some(mask)) => Remap(mask)
    (None, None, None) => fail("decode-audio: aformat needs channel_layouts")
    _ => AFormat(formats~, rates~, layout~)
  }
}

///|
/// A bare `aresample` keeps the rate.
fn pcm_parse_resample(options : String) -> PcmEdit raise {
  for option in options.split(":") {
    if option == "" {
      continue
    }
    let (name, value) = pcm_filter_option(option.to_owned())
    match name {
      "" | "sample_rate" | "r" => return Resample(pcm_filter_rate(value, "aresample"))
      _ => fail("decode-audio: unsupported aresample option \{option}")
    }
  }
  Resample(0)
}

///|
fn pcm_parse_tempo(options : String) -> PcmEdit raise {
  let value = pcm_filter_single_option(options, "atempo", "tempo")
  let tempo = @string.parse_double(value) catch {
    _ => fail("decode-audio: atempo expects a number, got \{value}")
  }
  guard tempo >= 0.5 && tempo <= 100.0 else {
    fail("decode-audio: atempo tempo must be between 0.5 and 100")
  }
  Tempo(tempo)
}

///|
fn pcm_parse_loop(options : String) -> PcmEdit raise {
  let keys = ["loop", "size", "start"]
  let values : Array[Int64] = [0L, 0L, 0L]
  let mut positional = 0
  if options != "" {
    for option in options.split(":") {
      let (key, value) = pcm_filter_option(option.to_owned())
      let index = if key == "" && positional < keys.length() {
        let index = positional
        positional += 1
        index
      } else {
        positional = keys.length()
        match key {
          "loop" => 0
          "size" => 1
          "start" => 2
          _ => fail("decode-audio: unsupported aloop option \{option}")
        }
      }
      if index == 0 && value == "-1" {
        fail("decode-audio: aloop requires a finite loop count")
      }
      values[index] = pcm_count(value)
    }
  }
  guard values[0] <= 0x7fffffffL && values[1] <= 0x7fffffffL else {
    fail("decode-audio: aloop loop and size must each fit in a 32-bit integer")
  }
  Loop(values[0], values[1], values[2])
}

///|
/// Split the `--af` chain on commas, with `\,` standing for a comma inside an
/// option value (as FFmpeg's filtergraph escaping does for expressions).
fn pcm_split_filter_chain(value : String) -> Array[String] {
  let chars : Array[Char] = []
  for char in value {
    chars.push(char)
  }
  let out : Array[String] = []
  let mut buf : Array[Char] = []
  let mut i = 0
  while i < chars.length() {
    if chars[i] == '\\' &&
      i + 1 < chars.length() &&
      chars[i + 1] == ',' {
      buf.push(',')
      i += 2
    } else if chars[i] == ',' {
      out.push(String::from_array(buf))
      buf = []
      i += 1
    } else {
      buf.push(chars[i])
      i += 1
    }
  }
  out.push(String::from_array(buf))
  out
}

///|
fn decode_audio_parse_edits(value : String) -> Array[PcmEdit] raise {
  let edits = []
  for filter in pcm_split_filter_chain(value) {
    let name = filter
    let (name, options) = if name == "atrim" ||
      name == "aresample" ||
      name == "areverse" ||
      name == "aloop" ||
      name == "afade" ||
     name == "acrossfade" ||
     name == "silencedetect" ||
      name == "aecho" ||
      name == "highpass" ||
      name == "lowpass" ||
      name == "equalizer" ||
      name == "bandreject" ||
      name == "bandpass" ||
      name == "allpass" ||
      name == "bass" ||
      name == "treble" ||
      name == "lowshelf" ||
      name == "highshelf" ||
     name == "tiltshelf" ||
     name == "biquad" ||
      name == "acompressor" ||
      name == "agate" ||
      name == "sidechaincompress" ||
      name == "sidechaingate" ||
      name == "loudnorm" ||
      name == "alimiter" ||
      name == "silenceremove" ||
      name == "dcshift" ||
      name == "asoftclip" ||
      name == "tremolo" ||
      name == "vibrato" ||
      name == "extrastereo" ||
      name == "stereowiden" ||
      name == "chorus" ||
      name == "flanger" ||
      name == "aphaser" ||
      name == "haas" ||
      name == "compand" ||
      name == "amerge" ||
      name == "join" ||
      name == "stereotools" ||
      name == "crossfeed" ||
      name == "deesser" ||
      name == "speechnorm" ||
      name == "dynaudnorm" ||
      name == "crystalizer" ||
      name == "acontrast" ||
      name == "adenorm" ||
      name == "aderivative" ||
      name == "aintegral" ||
      name == "earwax" ||
      name == "virtualbass" ||
      name == "compensationdelay" ||
      name == "acrusher" ||
      name == "atilt" ||
      name == "aemphasis" ||
      name == "adecorrelate" ||
      name == "asupercut" ||
      name == "asubcut" ||
      name == "asuperpass" ||
      name == "asuperstop" ||
      name == "apulsator" ||
      name == "asubboost" ||
      name == "aexciter" ||
      name == "afreqshift" ||
      name == "aphaseshift" ||
      name == "adynamicsmooth" ||
      name == "afwtdn" ||
      name == "adynamicequalizer" ||
      name == "mcompand" ||
      name == "anlms" ||
      name == "anlmdn" ||
      name == "adeclick" ||
      name == "afftdn" ||
      name == "afftfilt" ||
      name == "adrc" ||
      name == "superequalizer" ||
      name == "apsyclip" ||
      name == "aspectralstats" ||
      name == "firequalizer" ||
      name == "surround" ||
      name == "headphone" ||
     name == "arnndn" ||
     name == "aeval" ||
      name == "dialoguenhance" ||
      name == "afir" ||
      name == "adeclip" ||
      name == "anequalizer" ||
      name == "anlmf" ||
      name == "aiir" ||
      name == "aap" ||
      name == "arls" ||
      name == "hdcd" ||
      name == "volumedetect" ||
      name == "asdr" ||
      name == "drmeter" ||
      name == "astats" ||
      name == "ashowinfo" ||
      name == "replaygain" ||
      name == "channelsplit" ||
      name == "acrossover" ||
      name == "asisdr" ||
      name == "apsnr" ||
      name == "amultiply" ||
      name == "axcorrelate" ||
      name == "anull" ||
      name == "acopy" ||
      name == "asetnsamples" {
      (name, "")
    } else {
      pcm_filter_option(name)
    }
    let edit = match name {
      "atrim" => pcm_parse_trim(options)
      "adelay" => pcm_parse_delay(options)
      "apad" => pcm_parse_padding(options)
      "areverse" if options == "" => Reverse
      "aloop" => pcm_parse_loop(options)
      "afade" => pcm_parse_fade(options)
     "acrossfade" => pcm_parse_acrossfade(options)
     "silencedetect" => pcm_parse_silencedetect(options)
      "aecho" => pcm_parse_echo(options)
      "acompressor" | "agate" | "sidechaincompress" | "sidechaingate" =>
        pcm_parse_dynamics(name, options)
      "loudnorm" => pcm_parse_loudnorm(options)
      "alimiter" => pcm_parse_limiter(options)
      "silenceremove" => pcm_parse_silence_remove(options)
      "pan" => pcm_parse_pan(options)
      "dcshift" => pcm_parse_dcshift(options)
      "asoftclip" => pcm_parse_softclip(options)
      "tremolo" | "vibrato" => pcm_parse_modulation(name, options)
      "extrastereo" => pcm_parse_extra_stereo(options)
      "stereowiden" => pcm_parse_stereo_widen(options)
      "stereotools" => pcm_parse_stereo_tools(options)
      "crossfeed" => pcm_parse_crossfeed(options)
      "deesser" => pcm_parse_deesser(options)
      "speechnorm" => pcm_parse_speechnorm(options)
      "dynaudnorm" => pcm_parse_dynaudnorm(options)
      "crystalizer" => pcm_parse_crystalizer(options)
      "acontrast" => pcm_parse_acontrast(options)
      "adenorm" => pcm_parse_adenorm(options)
      "aderivative" if options == "" => ADerivative(None)
      "aintegral" if options == "" => AIntegral(double_precision=false)
      "earwax" if options == "" => Earwax
      "virtualbass" => pcm_parse_virtualbass(options)
      "compensationdelay" => pcm_parse_compensationdelay(options)
      "acrusher" => pcm_parse_acrusher(options)
      "atilt" => pcm_parse_atilt(options)
      "aemphasis" => pcm_parse_aemphasis(options)
      "adecorrelate" => pcm_parse_adecorrelate(options)
      "asupercut" | "asubcut" | "asuperpass" | "asuperstop" =>
        pcm_parse_asupercut(name, options)
      "apulsator" => pcm_parse_apulsator(options)
      "asubboost" => pcm_parse_asubboost(options)
      "aexciter" => pcm_parse_aexciter(options)
      "afreqshift" | "aphaseshift" => pcm_parse_afreqshift(name, options)
      "adynamicsmooth" => pcm_parse_adynamicsmooth(options)
      "afwtdn" => pcm_parse_afwtdn(options)
      "adynamicequalizer" => pcm_parse_adynamicequalizer(options)
      "mcompand" => pcm_parse_mcompand(options)
      "anlms" | "anlmf" => pcm_parse_anlms(name, options)
      "anlmdn" => pcm_parse_anlmdn(options)
      "adeclick" | "adeclip" => pcm_parse_adeclick(name, options)
      "afftdn" => pcm_parse_afftdn(options)
      "afftfilt" => pcm_parse_afftfilt(options)
      "adrc" => pcm_parse_adrc(options)
      "superequalizer" => pcm_parse_superequalizer(options)
      "apsyclip" => pcm_parse_apsyclip(options)
      "aspectralstats" => pcm_parse_aspectralstats(options)
      "firequalizer" => pcm_parse_firequalizer(options)
      "surround" => pcm_parse_surround(options)
      "headphone" => pcm_parse_headphone(options)
     "arnndn" => pcm_parse_arnndn(options)
     "aeval" => pcm_parse_aeval(options)
      "dialoguenhance" => pcm_parse_dialoguenhance(options)
      "afir" => pcm_parse_afir(options)
      "anequalizer" => pcm_parse_anequalizer(options)
      "aiir" => pcm_parse_aiir(options)
      "aap" => pcm_parse_aap(options)
      "arls" => pcm_parse_arls(options)
      "hdcd" => pcm_parse_hdcd(options)
      "volumedetect" => pcm_parse_volumedetect(name, options)
      "asdr" | "asisdr" | "apsnr" => pcm_parse_sdr(name, options)
      "drmeter" => pcm_parse_drmeter(options)
      "astats" => pcm_parse_astats(options)
      "ashowinfo" => pcm_parse_ashowinfo(name, options)
      "replaygain" => pcm_parse_replaygain(name, options)
      "amultiply" => pcm_parse_amultiply(name, options)
      "axcorrelate" => pcm_parse_axcorrelate(options)
      "anull" | "acopy" => {
        guard options == "" else {
          fail("decode-audio: \{name} takes no options")
        }
        Null
      }
      "asetnsamples" => pcm_parse_set_samples(options)
      "chorus" => pcm_parse_chorus(options)
      "flanger" => pcm_parse_flanger(options)
      "aphaser" => pcm_parse_phaser(options)
      "haas" => pcm_parse_haas(options)
      "compand" => pcm_parse_compand(options)
      "amerge" | "join" => pcm_parse_merge(name, options)
      "channelmap" => pcm_parse_channelmap(options)
      "channelsplit" => pcm_parse_channelsplit(options)
      "acrossover" => pcm_parse_acrossover(options)
      "highpass" | "lowpass" | "equalizer" | "bandreject" | "bandpass" | "allpass" | "bass" | "treble" | "lowshelf" | "highshelf" | "tiltshelf" | "biquad" =>
        pcm_parse_biquad(name, options)
      "volume" => pcm_parse_volume(options)
      "asetrate" =>
        SetRate(
          pcm_filter_rate(
            pcm_filter_single_option(options, "asetrate", ""),
            "asetrate",
          ),
        )
      "atempo" => pcm_parse_tempo(options)
      "aformat" => pcm_parse_layouts(options)
      "aresample" => pcm_parse_resample(options)
      _ => fail("decode-audio: unsupported audio filter \{filter}")
    }
    if edit is Earwax {
      // earwax negotiates s16 stereo at 44100 Hz only; the reference's
      // aresample runs both conversions ahead of it.
      edits.push(Resample(44100))
      edits.push(Remap(@avfilter.AV_CH_LAYOUT_STEREO))
    }
    if edit is ARnndn(..) {
      // arnndn accepts 48000 Hz only; the reference's aresample runs the
      // rate conversion ahead of it.
      edits.push(Resample(48000))
    }
   if edit is VirtualBass(..) || edit is APulsator(..) || edit is DialogueEnhance(..) {
      // virtualbass, apulsator and dialoguenhance negotiate stereo input only.
      edits.push(Remap(@avfilter.AV_CH_LAYOUT_STEREO))
    }
    if edit is ExtraStereo(_, ..) ||
      edit is StereoWiden(..) ||
      edit is StereoTools(_) ||
      edit is Crossfeed(..) ||
      edit is Haas(_, _, _, ..) {
      edits.push(Remap(@avfilter.AV_CH_LAYOUT_STEREO))
    }
    edits.push(edit)
  }
  // The two filters with several outputs end the chain: nothing follows.
  let multi = fn(edit : PcmEdit) { edit is ChannelSplit(_, _, _) || edit is ACrossover(_) }
  if edits.any(edit => multi(edit)) &&
    !multi(edits[edits.length() - 1]) {
    fail(
      "decode-audio: channelsplit and acrossover have several outputs and must be the last filter",
    )
  }
  edits
}

///|
/// The `aformat` the reference inserts for a layout change.
  // The layout change converts to the sample format the chain
  // ends in: float while a float-only filter follows, otherwise
  // the output's. An integer output normalizes the mix. A chain
  // that already went through a rate change is float (swr's
  // internal FLTP), so the mix itself runs in float.
fn pcm_remap_layout(
  samples : Array[Array[Double]],
  source : UInt32,
  target : UInt32,
  domain : PcmDomain,
  integer_output : Bool,
  float_after~ : Bool,
) -> Result[Array[Array[Double]], String] {
  guard source != 0U else {
    Err("aformat needs a channel layout for the \{samples.length()} input channels")
  }
  if source == target {
    return Ok(samples)
  }
  let normalize = integer_output && !float_after
  let kind : @avfilter.RematrixDomain = if domain is Floating ||
    !normalize {
    Float
  } else {
    domain.rematrix_domain()
  }
  @avfilter.audio_remap(
    samples,
    in_mask=source,
    out_mask=target,
    domain=kind,
    normalize~,
  )
}

///|
/// Handle the exceptional samples before the normal s16 WAV writer rounds
/// and clips. FFmpeg's x86 float converter processes blocks of 16 frames
/// for mono and stereo, using INT32_MIN for an invalid `cvtps2dq` result.
/// Its scalar tail and double converter narrow the result of `lrint` to int.
fn pcm_acrossover_prepare_wav_s16(
  band : Array[Array[Double]],
  precision : @avfilter.AudioBiquadPrecision,
) -> Unit {
  let simd = precision is Float && band.length() <= 2
  for plane in band {
    let vector_end = if simd { plane.length() & -16 } else { 0 }
    for i in 0..<plane.length() {
      let scaled = plane[i] * 32768.0
      if scaled >= -2147483648.0 && scaled < 2147483647.5 {
        continue
      }
      plane[i] = if i < vector_end {
        -1.0
      } else if scaled >= -9223372036854775808.0 &&
        scaled < 9223372036854775808.0 {
        let floor = scaled.floor()
        let base = floor.to_int64()
        let fraction = scaled - floor
        let rounded = if fraction > 0.5 ||
          (fraction == 0.5 && (base & 1L) != 0L) {
          base + 1L
        } else {
          base
        }
        rounded.to_int().to_double() / 32768.0
      } else {
        0.0
      }
    }
  }
}

///|
fn decode_audio_apply_edits(
  audio : @avf.DecodedAudio,
  edits : Array[PcmEdit],
  integer_output~ : Bool,
  source_domain~ : PcmDomain? = None,
  sidechain~ : @avf.DecodedAudio? = None,
  sidechains~ : Array[@avf.DecodedAudio] = [],
  bands~ : Array[Array[Array[Array[Double]]]] = [],
  crossover_wav_s16~ : Bool = false,
) -> @avf.DecodedAudio raise {
  if edits.is_empty() {
    return audio
  }
  let rate = audio.sample_rate()
  guard rate > 0 else {
    fail("decode-audio: audio filters need a positive sample rate")
  }
  let mut samples = audio.samples()
  // The format, rate and layout the chain is at, as FFmpeg negotiates them.
  let mut domain = source_domain.unwrap_or(pcm_source_domain(audio.codec_id()))
  let mut rate = audio.sample_rate()
  let mut mask = audio.channel_mask()
  // A source without a layout is mixed as the default layout of its count.
  let mut int32_biquad = false
  // Double PCM input stays double through the filters that accept it.
  let source_double = audio.codec_id().has_prefix("pcm_f64")
  // The format reaching each edit, as the graph's negotiation settles it.
  // Only a biquad with `precision=auto` reads it.
  let source_format : PcmSampleFormat = match domain {
    Unsigned8 => U8
    Signed16 => S16
    Signed32 => S32
    _ => if source_double { Dbl } else { Flt }
  }
  let auto_formats = if edits.any(edit =>
    (edit is Biquad(filter) && filter.precision is None) ||
    (edit is Volume(_, precision) && precision is VolumeFixed) ||
    (edit is AFormat(formats~, ..) && formats is Some(_)) ||
    edit is AMultiply ||
    edit is AXCorrelate(..) ||
    edit is AAP(..) ||
    edit is ARLS(..) ||
    edit is AFftDn(..) ||
    edit is AFftFilt(..) ||
    edit is ADrc(..) ||
    edit is SuperEqualizer(..) ||
    edit is ApsyClip(..) ||
    edit is AspectralStats(..) ||
    edit is Firequalizer(..) ||
    edit is Surround(_) ||
    edit is Headphone(_) ||
    edit is ARnndn(..) ||
    edit is DialogueEnhance(..) ||
    edit is AFir(..) ||
    edit is Sdr(_) ||
    edit is AStats(..) ||
    edit is AShowInfo ||
    (edit is ACrossover(options) && options.precision is None)) {
    pcm_negotiate_formats(edits, source=source_format)
  } else {
    []
  }
  let aux_tracks : Array[@avf.DecodedAudio] = if !sidechains.is_empty() {
    sidechains
  } else if sidechain is Some(track) {
    [track]
  } else {
    []
  }
  let single_sidechain : @avf.DecodedAudio? = if aux_tracks.length() == 1 {
    Some(aux_tracks[0])
  } else {
    None
  }
  for index in 0..<edits.length() {
    let edit = edits[index]
    let previous_rate = rate
    let assumed = @avfilter.av_channel_layout_default(samples.length())
    // Upstream's `precision=auto` is settled by the format negotiation of
    // the whole graph: the filter runs in the format of its input link.
    let mut biquad_precision : @avfilter.AudioBiquadPrecision = Double
    match edit {
      Biquad(filter) => {
        biquad_precision = match filter.precision {
          Some(precision) => precision
          None =>
            match auto_formats[index] {
              Some(S16P) => Int16
              Some(S32P) => Int32
              Some(FltP) => Float
              _ => Double
            }
        }
      }
      _ => ()
    }
    // Only a biquad, aiir or fade that just ran in s32 leaves a value the
    // output shifts.
    int32_biquad = (edit is Biquad(_) && biquad_precision is Int32) ||
      (edit is AIir(options) && options.precision is I32) ||
      (edit is Fade(_) && domain is Signed32)
    // `acrossover` in `precision=auto` runs in the format of its input.
    let mut crossover_precision : @avfilter.AudioBiquadPrecision = Float
    if edit is ACrossover(options) {
      crossover_precision = match options.precision {
        Some(precision) => precision
        None => if auto_formats[index] is Some(DblP) { Double } else { Float }
      }
    }
    let result = match edit {
      Null => Ok(samples)
      VolumeDetect => {
        // The statistics go to stderr once the whole signal is through.
        match @avfilter.audio_volumedetect(samples) {
          None => ()
          Some(stats) => {
            pcm_stat_log("volumedetect", "n_samples: \{stats.n_samples}")
            // Upstream stops after the count when nothing is above zero.
            if stats.histogram.length() > 0 {
              pcm_stat_log(
                "volumedetect",
                "mean_volume: \{pcm_fixed(stats.mean_db, 1)} dB",
              )
              pcm_stat_log(
                "volumedetect",
                "max_volume: \{pcm_fixed(stats.max_db, 1)} dB",
              )
              for level in stats.histogram {
                let (db, count) = level
                pcm_stat_log("volumedetect", "histogram_\{db}db: \{count}")
              }
            }
          }
        }
        Ok(samples)
      }
      SetSamples(count~, pad~) => {
        // Whole PCM is one stretch here, so only padding to full frames shows.
        let length = samples[0].length().to_int64()
        let missing = if pad && count > 0L {
          (count - length % count) % count
        } else {
          0L
        }
        if missing > 0L {
          let padded = []
          for plane in samples {
            let extended = Array::makei(plane.length() + missing.to_int(), i => {
              if i < plane.length() {
                plane[i]
              } else {
                0.0
              }
            })
            padded.push(extended)
          }
          Ok(padded)
        } else {
          Ok(samples)
        }
      }
      Trim(from, until) => {
        let start = match from {
          Some(amount) => amount.samples(rate)
          None => 0L
        }
        let end = match until {
          Some(EndAt(amount)) => Some(amount.samples(rate))
          Some(KeepDuration(amount)) => {
            let count = amount.samples(rate)
            if count == 0L {
              None
            } else {
              Some(start + count.min(0x7fffffffffffffffL - start))
            }
          }
          None => None
        }
        @avfilter.audio_trim(samples, start~, end?)
      }
      Delay(amounts, repeat_last~) => {
        let delays = []
        for amount in amounts {
          delays.push(amount.samples(rate))
        }
        @avfilter.audio_delay(samples, delays, repeat_last~)
      }
      Pad(amount, minimum~) => {
        let count = amount.samples(rate)
        @avfilter.audio_pad(
          samples,
          if minimum {
            MinimumSamples(count)
          } else {
            AddSamples(count)
          },
        )
      }
      Reverse => @avfilter.audio_reverse(samples)
      Loop(count, size, start) =>
        @avfilter.audio_loop(samples, count~, size~, start~)
      // `volume` takes float from a double source, so the chain is float
      // from there on.
      Fade(fade) =>
        fade.apply(
          samples,
          rate,
          domain~,
          double=source_double &&
            !edits[:index].any(edit =>
                edit is Volume(_, precision) && !(precision is VolumeDouble)
              ),
        )
      AcrossFade(inputs~, nb_samples~, duration~, overlap~, curve1~, curve2~) => {
        guard aux_tracks.length() == inputs - 1 else {
          fail(
            "decode-audio: acrossfade needs \{inputs - 1} --sidechain input(s)",
          )
        }
        let current_mask = if mask != 0U { mask } else { assumed }
        let planes : Array[Array[Array[Double]]] = [samples]
        for track in aux_tracks {
          let resampled = track.resample_to(rate) catch {
            error => fail("decode-audio: acrossfade input: \{error.message()}")
          }
          guard resampled.channels() == samples.length() else {
            fail("decode-audio: acrossfade inputs need matching channel counts")
          }
          let track_mask = resampled.channel_mask()
          guard track_mask == 0U || current_mask == 0U ||
            track_mask == current_mask else {
            fail("decode-audio: acrossfade inputs need matching channel layouts")
          }
          planes.push(resampled.samples())
        }
        let samples_count : Int64 = match duration {
          Some(Microseconds(time)) if time != 0L =>
            @avu.av_rescale(time, rate.to_int64(), 1000000L)
          _ => nb_samples
        }
        guard samples_count >= 1L && samples_count <= 2147483647L else {
          fail("decode-audio: acrossfade duration must be a positive sample count")
        }
        match
          @avfilter.audio_acrossfade(
            planes,
            duration=samples_count.to_int(),
            overlap~,
            out_curve=curve1,
            in_curve=curve2,
          ) {
          Ok(pcm) => Ok(pcm)
          Err(error) => Err(error)
        }
      }
      SilenceDetect(noise~, duration~, mono~) => {
        decode_audio_silencedetect_apply(samples, rate, noise, duration, mono)
        Ok(samples)
      }
      Echo(taps, in_gain~, out_gain~) =>
        @avfilter.audio_echo(samples, taps, sample_rate=rate, in_gain~, out_gain~)
      Dynamics(effect) => effect.apply(samples, sample_rate=rate)
      Loudnorm(options) => {
        let input = audio.with_pcm_layout(samples, sample_rate=rate, channel_mask=mask)
        match options.apply(input) {
          Ok((output, output_rate)) => {
            rate = output_rate
            Ok(output)
          }
          Err(error) => Err(error)
        }
      }
      SidechainDynamics(effect, detector_gain) => {
        guard single_sidechain is Some(track) else {
          fail("decode-audio: sidechaincompress and sidechaingate require --sidechain FILE")
        }
        let detector = track.resample_to(rate)
        effect.apply_sidechain(
          samples, detector.samples(), sample_rate=rate, detector_gain~,
        )
      }
      Limit(limiter) => limiter.apply(samples, sample_rate=rate)
      RemoveSilence(edit) => edit.apply(samples, rate)
      DcShift(shift~, limiter_gain~) => @avfilter.audio_dcshift(samples, shift~, limiter_gain~)
      SoftClip(curve, threshold~, output~, param~, oversample~) =>
        @avfilter.audio_softclip(
          samples,
          curve,
          sample_rate=rate,
          threshold~,
          output~,
          param~,
          oversample~,
          double_precision=domain is Floating &&
            pcm_small_fx_double(edits, index, source_double~),
        )
      Tremolo(frequency, depth) => @avfilter.audio_tremolo(samples, sample_rate=rate, frequency~, depth~)
      Vibrato(frequency, depth) => @avfilter.audio_vibrato(samples, sample_rate=rate, frequency~, depth~)
      Pan(pan) => {
        let source = if mask == 0U { assumed } else { mask }
        let kind : @avfilter.RematrixDomain = match domain {
          Unsigned8 | Signed16 => Int16
          Signed32 | Floating => Float
        }
        pan.apply(samples, source, kind)
      }
      Chorus(taps, in_gain~, out_gain~) =>
        @avfilter.audio_chorus(samples, taps, sample_rate=rate, in_gain~, out_gain~)
      Flanger(delay~, depth~, regen~, width~, speed~, shape~, channel_phase~, interpolation~) =>
        @avfilter.audio_flanger(
          samples,
          sample_rate=rate,
          delay~,
          depth~,
          regen~,
          width~,
          speed~,
          shape~,
          channel_phase~,
          interpolation~,
        )
      Phaser(in_gain~, out_gain~, delay~, decay~, speed~, shape~) =>
        @avfilter.audio_phaser(
          samples,
          sample_rate=rate,
          in_gain~,
          out_gain~,
          delay~,
          decay~,
          speed~,
          shape~,
          integer_scale=domain.phaser_scale(),
        )
      Haas(source, left, right, level_in~, level_out~, side_gain~, middle_phase~) =>
        @avfilter.audio_haas(
          samples,
          sample_rate=rate,
          level_in~,
          level_out~,
          side_gain~,
          middle_source=source,
          middle_phase~,
          left~,
          right~,
        )
      // The inputs were combined before the chain ran.
      Merge(_, _) | Join(_, _, _) => Ok(samples)
      // The reference converts the layout right before the split; the
      // planes that leave are one mono stream per requested channel, in
      // the order they were requested.
      ChannelSplit(layout, map, _) =>
        match
          pcm_remap_layout(
            samples,
            if mask == 0U { assumed } else { mask },
            layout,
            domain,
            integer_output,
            float_after=false,
          ) {
          Ok(converted) => @avfilter.audio_channelsplit(converted, map~)
          Err(error) => Err(error)
        }
      // The bands leave as one stream each; the caller writes them out.
      ACrossover(options) =>
        match
          @avfilter.audio_acrossover(
            samples,
            options~,
            precision=crossover_precision,
            sample_rate=rate,
          ) {
          Ok(split) => {
            if crossover_wav_s16 {
              for band in split {
                pcm_acrossover_prepare_wav_s16(band, crossover_precision)
              }
            }
            bands.push(split)
            Ok(samples)
          }
          Err(error) => Err(error)
        }
      ChannelMap(map, out_mask) => {
        let in_mask = if mask == 0U { assumed } else { mask }
        match @avfilter.audio_channelmap(samples, in_mask~, out_mask~, map~) {
          Ok((mapped, new_mask)) => {
            mask = new_mask
            Ok(mapped)
          }
          Err(error) => Err(error)
        }
      }
      Compand(attacks, decays, points, soft_knee~, gain~, volume~, delay~) =>
        @avfilter.audio_compand(
          samples,
          points,
          sample_rate=rate,
          attacks~,
          decays~,
          soft_knee~,
          gain~,
          volume~,
          delay~,
        )
      ExtraStereo(multiplier, clip~) =>
        @avfilter.audio_extra_stereo(samples, multiplier~, clip~)
      StereoWiden(delay~, feedback~, crossfeed~, drymix~) =>
        @avfilter.audio_stereo_widen(samples, sample_rate=rate, delay~, feedback~, crossfeed~, drymix~)
      Deesser(intensity, max, frequency, mode) =>
        @avfilter.audio_deesser(
          samples,
          sample_rate=rate,
          intensity~,
          max~,
          frequency~,
          mode~,
        )
      StereoTools(tools) =>
        @avfilter.audio_stereotools(
          samples,
          sample_rate=rate,
          mode=tools.mode,
          level_in=tools.level_in,
          level_out=tools.level_out,
          balance_in=tools.balance_in,
          balance_out=tools.balance_out,
          balance_mode_in=tools.balance_mode_in,
          balance_mode_out=tools.balance_mode_out,
          softclip=tools.softclip,
          mute_left=tools.mutel,
          mute_right=tools.muter,
          phase_left=tools.phasel,
          phase_right=tools.phaser,
          slev=tools.slev,
          sbal=tools.sbal,
          mlev=tools.mlev,
          mpan=tools.mpan,
          base=tools.base,
          delay=tools.delay,
          sclevel=tools.sclevel,
          phase=tools.phase,
        )
      APulsator(level_in~, level_out~, mode~, amount~, offset_l~, offset_r~, width~, timing~, freq~) =>
        @avfilter.audio_apulsator(
          samples,
          level_in~,
          level_out~,
          mode~,
          amount~,
          offset_l~,
          offset_r~,
          width~,
          timing~,
          freq~,
          sample_rate=rate,
        )
      ASubBoost(dry~, wet~, boost~, decay~, feedback~, cutoff~, slope~, delay~, channels~) =>
        @avfilter.audio_asubboost(
          samples,
          dry~,
          wet~,
          boost~,
          decay~,
          feedback~,
          cutoff~,
          slope~,
          delay~,
          channels~,
          channel_mask=if mask != 0U { mask } else { assumed },
          sample_rate=rate,
        )
      AExciter(level_in~, level_out~, amount~, drive~, blend~, freq~, ceil~, listen~) =>
        @avfilter.audio_aexciter(
          samples,
          level_in~,
          level_out~,
          amount~,
          drive~,
          blend~,
          freq~,
          ceil~,
          listen~,
          sample_rate=rate,
        )
      AFreqShift(shift~, level~, order~, phase_only~, double_precision~) =>
        @avfilter.audio_afreqshift(
          samples,
          shift~,
          level~,
          order~,
          phase_only~,
          sample_rate=rate,
          double_precision=double_precision ||
            (domain is Floating &&
              pcm_small_fx_double(edits, index, source_double~, biquads=false)),
        )
      ADynamicsSmooth(sensitivity~, basefreq~) =>
        @avfilter.audio_adynamicsmooth(
          samples,
          sensitivity~,
          basefreq~,
          sample_rate=rate,
        )
      AFwtdn(
        sigma~,
        levels~,
        wavelet~,
        percent~,
        profile~,
        adaptive~,
        nb_samples~,
        softness~,
      ) =>
        @avfilter.audio_afwtdn(
          samples,
          sample_rate=rate,
          sigma~,
          levels~,
          wavelet~,
          percent~,
          profile~,
          adaptive~,
          nb_samples~,
          softness~,
        )
      ANEqualizer(bands) =>
        @avfilter.audio_anequalizer(samples, bands~, sample_rate=rate)
      ANlmdn(strength~, patch~, research~, smooth~, output~) =>
        @avfilter.audio_anlmdn(
          samples,
          strength~,
          patch~,
          research~,
          smooth~,
          output~,
          sample_rate=rate,
        )
      ADeclick(
        declip~,
        window~,
        overlap~,
        ar~,
        threshold~,
        burst~,
        histogram~,
        overlap_mode~,
      ) =>
        match @avfilter.audio_declick(
          samples,
          declip~,
          window~,
          overlap~,
          ar~,
          threshold~,
          burst~,
          histogram~,
          overlap_mode~,
          sample_rate=rate,
        ) {
          Ok(result) => {
            // Upstream reports once the whole signal is through.
            if result.total > 0L {
              pcm_stat_log(
                if declip { "adeclip" } else { "adeclick" },
                "Detected \{if declip { "clips" } else { "clicks" }} in \{result.detected} of \{result.total} samples (\{pcm_general(100.0 * result.detected.to_double() / result.total.to_double())}%).",
              )
            }
            Ok(result.pcm)
          }
          Err(error) => Err(error)
        }
      AFftDn(
        noise_reduction~,
        noise_floor~,
        noise_type~,
        band_noise~,
        residual_floor~,
        track_noise~,
        track_residual~,
        output_mode~,
        ratio~,
        floor_offset~,
        noise_floor_link~,
        band_multiplier~,
        sample_noise_mode~,
        gain_smooth~,
      ) => {
        // The negotiated link format picks the arithmetic: float planes
        // or double planes.
        let single = match auto_formats.get(index) {
          Some(Some(FltP)) => true
          _ => false
        }
        match @avfilter.audio_afftdn(
          samples,
          single_precision=single,
          noise_reduction~,
          noise_floor~,
          noise_type~,
          band_noise~,
          residual_floor~,
          track_noise~,
          track_residual~,
          output_mode~,
          ratio~,
          gain_smooth~,
          band_multiplier~,
          floor_offset~,
          noise_floor_link~,
          sample_noise_mode~,
          sample_rate=rate,
        ) {
          Ok(result) => {
            for line in result.log {
              pcm_stat_log("afftdn", line)
            }
            // Upstream logs a fitted noise profile one message per piece.
            for profile in result.profiles {
              if profile.length() > 0 {
                let mut text = ""
                for value in profile {
                  text = "\{text}\{pcm_fixed_any(value, 6)} "
                }
                pcm_stat_log("afftdn", "bn=")
                pcm_stat_log("afftdn", text)
                pcm_stat_log("afftdn", "")
              }
            }
            Ok(result.pcm)
          }
          Err(error) => Err(error)
        }
      }
      AFftFilt(real~, imag~, win_size~, win_func~, overlap~) =>
        @avfilter.audio_afftfilt(
          samples,
          real~,
          imag~,
          win_size~,
          win_func~,
          overlap~,
          sample_rate=rate,
        )
      ADrc(transfer~, attack~, release~, channels~) =>
        @avfilter.audio_adrc(
          samples,
          transfer~,
          attack~,
          release~,
          channels~,
          channel_mask=if mask != 0U { mask } else { assumed },
          sample_rate=rate,
        )
      SuperEqualizer(gains~) =>
        @avfilter.audio_superequalizer(samples, gains~, sample_rate=rate)
      ApsyClip(
        level_in~,
        level_out~,
        clip~,
        diff_only~,
        adaptive~,
        iterations~,
        auto_level~,
      ) =>
        @avfilter.audio_apsyclip(
          samples,
          level_in~,
          level_out~,
          clip~,
          diff_only~,
          adaptive~,
          iterations~,
          auto_level~,
          sample_rate=rate,
        )
      AspectralStats(win_size~, win_func~, overlap~, measure~) =>
        match @avfilter.audio_aspectralstats(
          samples,
          win_size~,
          win_func~,
          overlap~,
          measure~,
          sample_rate=rate,
        ) {
          Ok(_) =>
            Ok(
              samples.map(plane =>
                plane.map(value => Float::from_double(value).to_double())
              ),
            )
          Err(error) => Err(error)
        }
      Firequalizer(
        gain~,
        gain_entry~,
        delay~,
        accuracy~,
        wfunc~,
        multi~,
        scale~,
        fft2~,
        min_phase~,
      ) =>
        @avfilter.audio_firequalizer(
          samples,
          gain~,
          gain_entry~,
          delay~,
          accuracy~,
          wfunc~,
          multi~,
          scale~,
          fft2~,
          min_phase~,
          channel_mask=if mask != 0U { mask } else { assumed },
          sample_rate=rate,
        )
      Surround(options) =>
        @avfilter.audio_surround(samples, options~, sample_rate=rate)
      Headphone(options) => {
        let input_mask = if mask != 0U { mask } else { assumed }
        let hrirs : Array[Array[Array[Double]]] = []
        for track in aux_tracks {
          let resampled = track.resample_to(rate)
          hrirs.push(resampled.samples())
        }
        match
          @avfilter.audio_headphone(
            samples,
            hrirs,
            options~,
            channel_mask=input_mask,
          ) {
          Ok(result) => {
            for warning in result.warnings {
              pcm_stat_log("headphone", warning)
            }
            Ok(result.pcm)
          }
          Err(error) => Err(error)
        }
      }
      Aeval(exprs~, channel_layout~) => {
       let input_mask = if mask != 0U { mask } else { assumed }
       match
         @avfilter.audio_aeval(
           samples,
           exprs~,
           channel_layout~,
           input_mask~,
           sample_rate=rate,
         ) {
         Ok(result) => {
           let (pcm, out_mask) = result
           mask = out_mask
           Ok(pcm)
         }
         Err(error) => Err(error)
       }
     }
     ARnndn(model~, mix~) => {
        let model_text = @fs.read_file_to_string(model) catch {
          _ => fail("decode-audio: arnndn failed to open model file: \{model}")
        }
        @avfilter.audio_arnndn(
          samples,
          model=model_text,
          mix~,
          sample_rate=rate,
        )
      }
     DialogueEnhance(original~, enhance~, voice~) => {
        let single = match auto_formats.get(index) {
          Some(Some(FltP)) => true
          _ => false
        }
        @avfilter.audio_dialoguenhance(
          samples,
          original~,
          enhance~,
          voice~,
          single_precision=single,
          sample_rate=rate,
        )
      }
      ADynEq(
        threshold~,
        dfrequency~,
        dqfactor~,
        tfrequency~,
        tqfactor~,
        attack~,
        release~,
        ratio~,
        makeup~,
        range~,
        mode~,
        dftype~,
        tftype~,
        detection~,
        precision~,
      ) =>
        @avfilter.audio_adynamicequalizer(
          samples,
          threshold~,
          dfrequency~,
          dqfactor~,
          tfrequency~,
          tqfactor~,
          attack~,
          release~,
          ratio~,
          makeup~,
          range~,
          mode~,
          dftype~,
          tftype~,
          detection~,
          sample_rate=rate,
          double_precision=match precision {
            Some(Float) => false
            Some(Double) => true
            _ =>
              source_double ||
              (domain is Floating &&
                pcm_small_fx_double(edits, index, source_double~, biquads=false))
          },
        )
      ANLMS(order~, mu~, eps~, leakage~, output~, fourth~) => {
        guard single_sidechain is Some(track) else {
          fail("decode-audio: anlms and anlmf require --sidechain FILE")
        }
        let detector = track.resample_to(rate)
        // Single precision, as the n9.0.3 reference runs it for every
        // `precision`, double input included.
        let out = @avfilter.audio_anlms(
          samples,
          detector.samples(),
          order~,
          mu~,
          eps~,
          leakage~,
          output~,
          fourth~,
        )
        out
      }
      AIir(options) => {
        // s32 PCM entering the s16 path is shifted down, which rounds to
        // minus infinity, not to the nearest sample.
        let input = if options.precision is I16 && domain is Signed32 {
          samples.map(plane =>
            plane.map(value => {
              let shifted = biquad_shift_s32(value) >> 16
              shifted.to_double() / 32768.0
            })
          )
        } else {
          samples
        }
        @avfilter.audio_aiir(input, options~)
      }
      AAP(order~, projection~, mu~, delta~, output~, precision~) => {
        guard single_sidechain is Some(track) else {
          fail("decode-audio: aap requires --sidechain FILE")
        }
        let detector = track.resample_to(rate)
        // `auto` takes the format the graph negotiation settles, like a
        // biquad without `r=`.
        let double_precision = match precision {
          Some(Double) => true
          Some(Float) => false
          _ =>
            match auto_formats.get(index) {
              Some(Some(DblP)) => true
              _ => false
            }
        }
        @avfilter.audio_aap(
          samples,
          detector.samples(),
          order~,
          projection~,
          mu~,
          delta~,
          output~,
          double_precision~,
        )
      }
      Hdcd(process_stereo~, cdt_ms~, force_pe~, analyze_mode~, bits_per_sample~) => {
        // The decoder reads the code stream from the least significant
        // bit of 16- or 32-bit PCM.
        let input_bits = match domain {
          Signed16 => 16
          Signed32 => 32
          _ => fail("decode-audio: hdcd needs 16-bit or 32-bit integer input")
        }
        let out = @avfilter.audio_hdcd(
          samples,
          sample_rate=rate,
          input_bits~,
          process_stereo~,
          cdt_ms~,
          force_pe~,
          analyze_mode~,
          bits_per_sample~,
        )
        domain = Signed32
        out
      }
      ARLS(order~, lambda~, delta~, output~, precision~) => {
        guard single_sidechain is Some(track) else {
          fail("decode-audio: arls requires --sidechain FILE")
        }
        let detector = track.resample_to(rate)
        // `auto` takes the format the graph negotiation settles, like a
        // biquad without `r=`.
        let double_precision = match precision {
          Some(Double) => true
          Some(Float) => false
          _ =>
            match auto_formats.get(index) {
              Some(Some(DblP)) => true
              _ => false
            }
        }
        @avfilter.audio_arls(
          samples,
          detector.samples(),
          order~,
          lambda~,
          delta~,
          output~,
          double_precision~,
        )
      }
      DrMeter(length~) => {
        // lrint: half-way cases go to even, unlike `round`.
        let exact = length * rate.to_double()
        let tc_samples = if exact == (exact / 2.0).floor() * 2.0 + 0.5 {
          // Never met in practice; fall back to the even neighbour.
          let below = exact.floor().to_int()
          if below % 2 == 0 { below } else { below + 1 }
        } else {
          exact.round().to_int()
        }
        // Fewer than three blocks leave `last` at zero, so 0/0: x86-64
        // hands printf a NaN with its sign bit set, spelled `-nan`.
        let show = (value : Float) =>
          if value != value { "-nan" } else { pcm_general(value.to_double()) }
        match @avfilter.audio_drmeter(samples, tc_samples) {
          None =>
            pcm_stat_log("drmeter", "No data, dynamic range not measurable")
          Some((channels, overall)) => {
            for ch in 0..<channels.length() {
              pcm_stat_log(
                "drmeter",
                "Channel \{ch + 1}: DR: \{show(channels[ch])}",
              )
            }
            pcm_stat_log("drmeter", "Overall DR: \{show(overall)}")
          }
        }
        Ok(samples)
      }
      ReplayGain => {
        // The scan reads stereo; the graph converts any other layout
        // with the default remix before it.
        let in_mask = if mask == 0U {
          @avfilter.av_channel_layout_default(samples.length())
        } else {
          mask
        }
        let stereo = if samples.length() == 2 {
          samples
        } else {
          @avfilter.audio_remap(
            samples,
            in_mask~,
            out_mask=0x3U,
            domain=Float,
          )
          .unwrap()
        }
        guard @avfilter.audio_replaygain(stereo, rate) is Some((gain, peak)) else {
          fail(
            "decode-audio: replaygain has no coefficients for \{rate} Hz; resample first",
          )
        }
        let sign = if gain < Float::from_double(0.0) { "" } else { "+" }
        pcm_stat_log(
          "replaygain",
          "track_gain = \{sign}\{pcm_fixed(gain.to_double(), 2)} dB",
        )
        pcm_stat_log("replaygain", "track_peak = \{pcm_fixed(peak.to_double(), 6)}")
        Ok(samples)
      }
      AShowInfo => {
        // Frames are the demuxer's packets, so only a PCM source has a
        // size to model.
        let codec = audio.codec_id()
        guard codec.has_prefix("pcm_") else {
          fail(
            "decode-audio: ashowinfo needs a PCM source; the frames of decoded \{codec} come from its decoder",
          )
        }
        let (format, planar) : (@avfilter.AshowInfoFormat, Bool) = match auto_formats.get(index) {
          Some(Some(U8)) => (@avfilter.U8, false)
          Some(Some(U8P)) => (@avfilter.U8, true)
          Some(Some(S16)) => (@avfilter.S16, false)
          Some(Some(S16P)) => (@avfilter.S16, true)
          Some(Some(S32)) => (@avfilter.S32, false)
          Some(Some(S32P)) => (@avfilter.S32, true)
          Some(Some(S64)) => (@avfilter.S64, false)
          Some(Some(S64P)) => (@avfilter.S64, true)
          Some(Some(Flt)) => (@avfilter.Flt, false)
          Some(Some(FltP)) => (@avfilter.Flt, true)
          Some(Some(Dbl)) => (@avfilter.Dbl, false)
          Some(Some(DblP)) => (@avfilter.Dbl, true)
          _ => fail("decode-audio: ashowinfo: undetermined input format")
        }
        let container = audio.format_name()
        guard
          pcm_ashowinfo_frame_samples(
            container,
            rate,
            format.bytes() * samples.length(),
          )
          is Some(frame_samples) else {
          fail(
            "decode-audio: ashowinfo has no frame model for the \{container} container",
          )
        }
        let layout = @avfilter.av_channel_layout_describe(mask, samples.length())
        let frames = @avfilter.audio_ashowinfo(
          samples,
          format,
          planar~,
          frame_samples~,
        )
        for n in 0..<frames.length() {
          let frame = frames[n]
          let planes = frame.plane_checksums.map(pcm_hex8).join(" ")
          pcm_stat_log(
            "ashowinfo",
            "n:\{n} pts:\{frame.pts} pts_time:\{pcm_ts_time(frame.pts, rate)} fmt:\{format.name(planar)} channels:\{samples.length()} chlayout:\{layout} rate:\{rate} nb_samples:\{frame.nb_samples} checksum:\{pcm_hex8(frame.checksum)} plane_checksums: [ \{planes} ]",
          )
        }
        Ok(samples)
      }
      AStats(length~, perchannel~, overall~) => {
        // The measurements depend on the format of the filter's input
        // link, as the graph negotiation settles it.
        let format : @avfilter.AStatsFormat = match auto_formats.get(index) {
          Some(Some(S16)) | Some(Some(S16P)) => S16
          Some(Some(S32)) | Some(Some(S32P)) => S32
          Some(Some(S64)) | Some(Some(S64P)) => S64
          Some(Some(Flt)) | Some(Some(FltP)) => Flt
          Some(Some(Dbl)) | Some(Some(DblP)) => Dbl
          _ => fail("decode-audio: astats: undetermined input format")
        }
        let lines = @avfilter.audio_astats(
          samples,
          format,
          rate,
          length~,
          measure_perchannel=perchannel,
          measure_overall=overall,
        )
        for line in lines {
          let text = match line.value {
            None => line.text
            Some(@avfilter.Fixed(v)) => "\{line.text}\{pcm_fixed_any(v, 6)}"
            Some(@avfilter.Count(n)) => "\{line.text}\{n}"
            Some(@avfilter.Depth(a, b, c, d)) =>
              "\{line.text}\{a}/\{b}/\{c}/\{d}"
          }
          pcm_stat_log("astats", text)
        }
        Ok(samples)
      }
      Sdr(measure) => {
        guard single_sidechain is Some(track) else {
          fail("decode-audio: \{pcm_sdr_name(measure)} requires --sidechain FILE")
        }
        let other = track.resample_to(rate)
        let single = match auto_formats.get(index) {
          Some(Some(DblP)) => false
          _ => true
        }
        let values = @avfilter.audio_sdr(
          samples,
          other.samples(),
          measure~,
          single_precision=single,
        )
        for ch in 0..<values.length() {
          pcm_stat_log(
            pcm_sdr_name(measure),
            "\{pcm_sdr_label(measure)} ch\{ch}: \{pcm_general(values[ch])} dB",
          )
        }
        Ok(samples)
      }
      AMultiply => {
        guard single_sidechain is Some(track) else {
          fail("decode-audio: amultiply requires --sidechain FILE")
        }
        let detector = track.resample_to(rate)
        // The negotiated link format picks the arithmetic; float narrows
        // both inputs and the products.
        let single = match auto_formats.get(index) {
          Some(Some(Flt)) | Some(Some(FltP)) => true
          _ => false
        }
        @avfilter.audio_amultiply(samples, detector.samples(), single_precision=single)
      }
      AFir(
        dry_gain~,
        wet_gain~,
        length~,
        ir_norm~,
        ir_link~,
        ir_gain~,
        ir_format~,
        max_ir_len~,
        minp~,
        maxp~,
        precision~,
      ) => {
        guard single_sidechain is Some(track) else {
          fail("decode-audio: afir requires --sidechain FILE")
        }
        // With `irfmt=input` the reference's auto-inserted aresample spreads
        // a mono impulse response over the main layout (each side at -3 dB)
        // before afir sees it; `irfmt=mono` keeps the link mono. It remixes
        // in float planes, double planes only for an f64 source, and it
        // remixes before it resamples when the rates differ.
        let main_mask = if mask == 0U { assumed } else { mask }
        let spread = if ir_format is AFirInput &&
          track.samples().length() == 1 &&
          samples.length() > 1 {
          let upmixed = @avfilter
            .audio_remap(
              track.samples(),
              in_mask=0x4U,
              out_mask=main_mask,
              domain=
                if track.codec_id().has_prefix("pcm_f64") {
                  @avfilter.Double
                } else {
                  @avfilter.Float
                },
            )
            .unwrap()
          track.with_pcm_layout(
            upmixed,
            sample_rate=track.sample_rate(),
            channel_mask=main_mask,
          )
        } else {
          track
        }
        let ir_planes = spread.resample_to(rate).samples()
        // `auto` takes the format the graph negotiation settles, like a
        // biquad without `r`.
        let double_precision = match precision {
          Some(Double) => true
          Some(Float) => false
          _ =>
            match auto_formats.get(index) {
              Some(Some(DblP)) => true
              _ => false
            }
        }
        @avfilter.audio_afir(
          samples,
          ir_planes,
          double_precision~,
          dry_gain~,
          wet_gain~,
          length~,
          ir_norm~,
          ir_link~,
          ir_gain~,
          ir_format~,
          max_ir_len~,
          minp~,
          maxp~,
          sample_rate=rate,
        )
      }
      AXCorrelate(size~, algo~) => {
        guard single_sidechain is Some(track) else {
          fail("decode-audio: axcorrelate requires --sidechain FILE")
        }
        let detector = track.resample_to(rate)
        let single = match auto_formats.get(index) {
          Some(Some(FltP)) => true
          _ => false
        }
        @avfilter.audio_axcorrelate(
          samples,
          detector.samples(),
          size~,
          algo~,
          single_precision=single,
        )
      }
      MCompand(bands) =>
        @avfilter.audio_mcompand(samples, bands~, sample_rate=rate)
      Crossfeed(strength~, range~, slope~, level_in~, level_out~) =>
        @avfilter.audio_crossfeed(
          samples,
          sample_rate=rate,
          strength~,
          range~,
          slope~,
          level_in~,
          level_out~,
        )
      SpeechNorm(norm) =>
        @avfilter.audio_speechnorm(
          samples,
          sample_rate=rate,
          peak=norm.peak,
          expansion=norm.expansion,
          compression=norm.compression,
          threshold=norm.threshold,
          raise_amount=norm.raise_amount,
          fall=norm.fall,
          invert=norm.invert,
          link=norm.link,
          rms=norm.rms,
          double_precision=pcm_speechnorm_double(edits, index),
        )
      Dynaudnorm(norm) =>
        @avfilter.audio_dynaudnorm(
          samples,
          sample_rate=rate,
          frame_length=norm.frame_length,
          gaussian_size=norm.gaussian_size,
          peak=norm.peak,
          max_gain=norm.max_gain,
          target_rms=norm.target_rms,
          coupling=norm.coupling,
          dc_correction=norm.dc_correction,
          alt_boundary=norm.alt_boundary,
          compress=norm.compress,
          threshold=norm.threshold,
          overlap=norm.overlap,
        )
      Crystalizer(mult~, clip~, double_precision~) =>
        @avfilter.audio_crystalizer(
          samples,
          mult~,
          clip~,
          double_precision=double_precision ||
            (domain is Floating && pcm_small_fx_double(edits, index)),
        )
      AContrast(contrast~, double_precision~) =>
        @avfilter.audio_acontrast(
          samples,
          contrast~,
          double_precision=double_precision ||
            (domain is Floating && pcm_small_fx_double(edits, index)),
        )
      ADenorm(level~, kind~, double_precision~) =>
        @avfilter.audio_adenorm(
          samples,
          level~,
          kind~,
          double_precision=double_precision ||
            (domain is Floating && pcm_small_fx_double(edits, index)),
        )
      ADerivative(precision) =>
        // Upstream negotiates s16, float, s32 or double from the input
        // depth, in that order of preference.
        @avfilter.audio_aderivative(
          samples,
          precision=precision.unwrap_or(match domain {
            Unsigned8 | Signed16 => DerivativeInt16
            Signed32 => DerivativeInt32
            Floating =>
              if pcm_small_fx_double(edits, index) {
                DerivativeDouble
              } else {
                DerivativeFloat
              }
          }),
        )
      AIntegral(double_precision~) =>
        @avfilter.audio_aintegral(
          samples,
          double_precision=double_precision ||
            (domain is Floating && pcm_small_fx_double(edits, index)),
        )
      Earwax => {
        // The filter negotiates s16 only; convert a float or s32 chain to
        // the s16 samples it reads, as swr does.
        let converted = match domain {
          Floating =>
            samples.map(plane =>
              plane.map(value => @swr.swr_flt_to_s16(value).to_double() / 32768.0),
            )
          Signed32 =>
            samples.map(plane =>
              plane.map(value => {
                let shifted = biquad_shift_s32(value) >> 16
                shifted.to_double() / 32768.0
              })
            )
          _ => samples
        }
        @avfilter.audio_earwax(converted)
      }
      VirtualBass(cutoff~, strength~) =>
        @avfilter.audio_virtualbass(samples, cutoff~, strength~, sample_rate=rate)
      CompensationDelay(mm~, cm~, m~, dry~, wet~, temp~) =>
        @avfilter.audio_compensationdelay(
          samples,
          mm~,
          cm~,
          m~,
          dry~,
          wet~,
          temp~,
          sample_rate=rate,
        )
      ACrusher(
        level_in~,
        level_out~,
        bits~,
        mix~,
        mode~,
        dc~,
        aa~,
        reduction~,
        lfo~,
        lforange~,
        lforate~,
      ) =>
        @avfilter.audio_acrusher(
          samples,
          level_in~,
          level_out~,
          bits~,
          mix~,
          mode~,
          dc~,
          aa~,
          reduction~,
          lfo~,
          lforange~,
          lforate~,
          sample_rate=rate,
        )
      ATilt(freq~, slope~, width~, order~, level~, double_precision~) =>
        @avfilter.audio_atilt(
          samples,
          freq~,
          slope~,
          width~,
          order~,
          level~,
          sample_rate=rate,
          double_precision=double_precision ||
            (domain is Floating && pcm_small_fx_double(edits, index)),
        )
      AEmphasis(level_in~, level_out~, production~, kind~) =>
        @avfilter.audio_aemphasis(
          samples,
          level_in~,
          level_out~,
          production~,
          kind~,
          sample_rate=rate,
        )
      ADecorrelate(stages~, seed~) =>
        @avfilter.audio_adecorrelate(
          samples,
          stages~,
          seed=if seed < 0L {
            0x1234ABCDU
          } else {
            (seed & 0xFFFFFFFFL).to_uint()
          },
          sample_rate=rate,
        )
      ASuperCut(kind~, cutoff~, order~, level~, qfactor~, double_precision~) =>
        @avfilter.audio_asupercut(
          samples,
          kind~,
          cutoff~,
          order~,
          level~,
          qfactor~,
          sample_rate=rate,
          double_precision=double_precision ||
            (domain is Floating && pcm_small_fx_double(edits, index)),
        )
      Biquad(filter) => {
        // s32 PCM entering the s16 path is shifted down, which rounds to
        // minus infinity, not to the nearest sample.
        let input = if biquad_precision is Int16 && domain is Signed32 {
          samples.map(plane =>
            plane.map(value => {
              let shifted = biquad_shift_s32(value) >> 16
              shifted.to_double() / 32768.0
            })
          )
        } else {
          samples
        }
        @avfilter.audio_biquad_filter(
          input,
          filter.kind,
          sample_rate=rate,
          frequency=filter.frequency,
          width=filter.width,
          width_type=filter.width_type,
          mix=filter.mix,
          normalize=filter.normalize,
          precision=biquad_precision,
          transform=filter.transform,
          block_size=filter.block_size,
        )
      }
      Volume(gain, precision) =>
        match precision {
          VolumeFixed => {
            let volume_format : @avfilter.AudioVolumeFormat = match auto_formats[index] {
              Some(S16P) | Some(S16) => @avfilter.Int16
              Some(S32P) | Some(S32) => @avfilter.Int32
              Some(U8P) | Some(U8) => @avfilter.UInt8
              _ =>
                match domain {
                  Unsigned8 => @avfilter.UInt8
                  Signed16 => @avfilter.Int16
                  Signed32 => @avfilter.Int32
                  Floating => @avfilter.Int16
                }
            }
            let target : PcmSampleFormat = match volume_format {
              @avfilter.UInt8 => U8
              @avfilter.Int16 => S16
              @avfilter.Int32 => S32
            }
            let converted = if pcm_domain_sample_format(domain) == target {
              samples
            } else {
              pcm_convert_samples_format(samples, domain, target)
            }
            @avfilter.audio_volume_fixed(converted, gain, volume_format)
            domain = match volume_format {
              @avfilter.UInt8 => Unsigned8
              @avfilter.Int16 => Signed16
              @avfilter.Int32 => Signed32
            }
            Ok(converted)
          }
          VolumeFloat => {
            @avfilter.audio_volume(samples, gain)
            Ok(samples)
          }
          VolumeDouble => {
            @avfilter.audio_volume_double(samples, gain)
            Ok(samples)
          }
        }
      SetRate(_) => Ok(samples)
      Tempo(tempo) =>
        @avfilter.audio_tempo(
          samples,
          tempo~,
          format=domain.tempo_format(),
          sample_rate=rate,
        )
      Remap(mask_next) => {
        let float_after = edits[index + 1:].any(pcm_edit_keeps_float)
        pcm_remap_layout(
          samples,
          if mask == 0U { assumed } else { mask },
          mask_next,
          domain,
          integer_output,
          float_after~,
        )
      }
      AFormat(formats~, rates~, layout~) => {
        let mut next = samples
        let mut next_domain = domain
        let chosen_format : PcmSampleFormat? = match formats {
          Some(list) =>
            match auto_formats[index] {
              Some(format) => Some(format)
              None => Some(pcm_pick_format(list, pcm_domain_sample_format(domain)))
            }
          None => None
        }
        if chosen_format is Some(target) {
          next = pcm_convert_samples_format(next, domain, target)
          next_domain = pcm_sample_format_domain(target)
        }
        if rates is Some(list) {
          let mut chosen = rate
          let mut best_diff = 2147483647
          let mut found = false
          for candidate in list {
            let diff = (candidate - rate).abs()
            if !found || diff < best_diff {
              found = true
              best_diff = diff
              chosen = candidate
            }
          }
          if chosen != rate {
            let resampled = audio
              .with_pcm_layout(next, sample_rate=rate, channel_mask=mask)
              .resample_to(chosen)
            next = resampled.samples()
            rate = chosen
            next_domain = Floating
          }
        }
        if layout is Some(mask_next) && mask != mask_next {
          let float_after = next_domain is Floating ||
            edits[index + 1:].any(pcm_edit_keeps_float)
          match pcm_remap_layout(
            next,
            if mask == 0U { assumed } else { mask },
            mask_next,
            next_domain,
            integer_output,
            float_after~,
          ) {
            Ok(value) => next = value
            Err(error) => fail("decode-audio: \{error}")
          }
          mask = mask_next
        }
        domain = next_domain
        Ok(next)
      }
      Resample(next) => {
        let target = if next == 0 { rate } else { next }
        if target == rate {
          Ok(samples)
        } else {
          let resampled = audio
            .with_pcm_layout(samples, sample_rate=rate, channel_mask=mask)
            .resample_to(target)
          rate = target
          Ok(resampled.samples())
        }
      }
    }
    samples = match result {
      Ok(samples) => samples
      Err(error) => fail("decode-audio: \{error}")
    }
    match edit {
      // These filters use floating-point PCM, as does a real rate change.
      // A biquad leaves the PCM in the format it ran in.
      Biquad(_) =>
        domain = match biquad_precision {
          Int16 => Signed16
          Int32 => Signed32
          _ => Floating
        }
      Volume(_, precision) =>
        if !(precision is VolumeFixed) {
          domain = Floating
        }
      Dynamics(_) | SidechainDynamics(_, _) | Loudnorm(_) | Limit(_) | ExtraStereo(_, ..) | StereoWiden(..) | StereoTools(_) | Crossfeed(..) | Deesser(_, _, _, _) | SpeechNorm(_) | Dynaudnorm(_) | SoftClip(_, ..)
      | Tremolo(_, _) | Vibrato(_, _) | Chorus(_, ..) | Compand(_, _, _, ..) =>
        domain = Floating
      Crystalizer(..) | AContrast(_) | ADenorm(..) | AIntegral(_) | CompensationDelay(..) | ACrusher(..) | ATilt(..) | AEmphasis(..) | ADecorrelate(..) | ASuperCut(..)
      | APulsator(..) | ASubBoost(..) | AExciter(..) | AFreqShift(..)
      | ADynamicsSmooth(..) | AFwtdn(..) | ANlmdn(..) | ADeclick(..) | AFftDn(..) | AFftFilt(..) | ADrc(..) | SuperEqualizer(..) | ApsyClip(..) | AspectralStats(..) | Firequalizer(..) | ANEqualizer(_) | ADynEq(..) | MCompand(_) | ANLMS(..) | ARLS(..) | AFir(..) | ARnndn(..) =>
        domain = Floating
      // aiir forces the sample format of its links to its precision.
      AIir(options) =>
        domain = match options.precision {
          I32 => Signed32
          I16 => Signed16
          _ => Floating
        }
      AMultiply | AXCorrelate(..) | AAP(..) | ACrossover(_) => domain = Floating
      VirtualBass(..) => {
        domain = Floating
        mask = @avfilter.AV_CH_LAYOUT_2POINT1
      }
      DialogueEnhance(..) => {
        domain = Floating
        mask = @avfilter.AV_CH_LAYOUT_3POINT0
      }
      Surround(options) => {
        domain = Floating
        mask = options.chl_out
      }
      Headphone(_) => {
        domain = Floating
        mask = @avfilter.AV_CH_LAYOUT_STEREO
      }
      Aeval(..) => domain = Floating
      Earwax => domain = Signed16
      DcShift(..) => domain = Signed32
      Resample(next) => if next != 0 && next != previous_rate { domain = Floating }
      SetRate(next) => rate = next
      Remap(mask_next) => if mask != mask_next { mask = mask_next }
      Pan(pan) => mask = pan.out_mask
      _ => ()
    }
  }
  // A biquad that ran in s32 drops the low 16 bits on the way to s16, as
  // swresample shifts it; it is not rounded.
  if integer_output && int32_biquad {
    samples = samples.map(plane =>
      plane.map(value => {
        let shifted = biquad_shift_s32(value) >> 16
        shifted.to_double() / 32768.0
      })
    )
  }
  let result = audio.with_pcm_layout(samples, sample_rate=rate, channel_mask=mask)
  let mut read_error = result.read_error()
  for track in aux_tracks {
    if track.read_error() != "" {
      let message = "sidechain: " + track.read_error()
      read_error = if read_error == "" {
        message
      } else {
        read_error + "\n" + message
      }
    }
  }
  if read_error != result.read_error() {
    result.with_pcm_samples(samples, read_error~)
  } else {
    result
  }
}

///|
/// `asetnsamples`: only `p=1` changes the PCM here, by padding its end with
/// silence to a whole number of frames. Frame boundaries themselves do not
/// survive in the whole-PCM pipeline.
fn pcm_parse_set_samples(options : String) -> PcmEdit raise {
  let filter = "asetnsamples"
  let mut count = 1024L
  let mut pad = true
  for pair in pcm_effect_options(filter, options, ["n", "p"]) {
    let (key, value) = pair
    match key {
      "n" | "nb_samples" =>
        count = pcm_count(value) catch {
          _ => fail("decode-audio: \{filter} \{key} expects a sample count, got \{value}")
        }
      "p" | "pad" => pad = pcm_effect_flag(filter, key, value)
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  guard count > 0L else { fail("decode-audio: \{filter} n must be positive") }
  SetSamples(count~, pad~)
}

///|
/// The s32 sample a PCM value in [-1, 1) holds.
fn biquad_shift_s32(value : Double) -> Int64 {
  // 1.5 * 2^52: the sum stays in [2^52, 2^53), where a double holds
  // every integer, whichever sign the value has.
  let magic = 6755399441055744.0
  ((value * 2147483648.0 + magic) - magic).to_int64()
}


///|
/// Upstream's speechnorm takes the double path when the format negotiation
/// meets one of these filters, as measured against the reference: any of
/// them before, or the narrower set after it. Otherwise it takes the float
/// path.
fn pcm_speechnorm_double(edits : Array[PcmEdit], index : Int) -> Bool {
  edits[:index].any(edit =>
    pcm_speechnorm_double_neighbor(edit) ||
    edit is Limit(_) ||
    edit is Dynamics(_) ||
    edit is Tremolo(_, _) ||
    edit is StereoTools(_) ||
    edit is Crossfeed(..) ||
    edit is Haas(_, _, _, ..)) ||
  edits[index + 1:].any(edit => pcm_speechnorm_double_neighbor(edit))
}

///|
fn pcm_speechnorm_double_neighbor(edit : PcmEdit) -> Bool {
  edit is Biquad(_) ||
  edit is Vibrato(_, _) ||
  edit is Deesser(_, _, _, _) ||
  edit is Flanger(..) ||
  edit is Compand(_, _, _, ..) ||
  edit is Dynaudnorm(_) ||
  edit is AFwtdn(..)
}

///|
/// The small float-negotiating filters (crystalizer, acontrast, adenorm,
/// aderivative, aintegral) run in double when the chain arrives in double
/// precision. As measured against the reference, the same upstream filters
/// that push speechnorm onto its double path leave the chain in DBLP here;
/// afreqshift alone ignores a biquad ahead of it and stays float.
fn pcm_small_fx_double(
  edits : Array[PcmEdit],
  index : Int,
  source_double~ : Bool = false,
  biquads~ : Bool = true,
) -> Bool {
  if source_double {
    return true
  }
  for i in 0..<index {
    let edit = edits[i]
    if (biquads || !(edit is Biquad(_))) &&
      pcm_speechnorm_double_neighbor(edit) ||
      edit is Limit(_) ||
      edit is Dynamics(_) ||
      edit is Tremolo(_, _) ||
      edit is StereoTools(_) ||
      edit is Crossfeed(..) ||
      edit is Haas(_, _, _, ..) {
      return true
    }
    if edit is SpeechNorm(_) && pcm_speechnorm_double(edits, i) {
      return true
    }
  }
  false
}
