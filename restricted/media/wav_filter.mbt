///|
/// Audio filter chains for the restricted package. Applies a comma-separated
/// chain of selected FFmpeg audio filters to integer PCM WAV input and writes
/// a WAV with the input bit depth (channel count, sample rate and frame count
/// may change for some filters). The kernels are the
/// restricted copies in `audio_filters.mbt`, `audio_sample_edits.mbt`,
/// `audio_fades.mbt`, `audio_reverse_loop.mbt`, `audio_dcshift.mbt`,
/// `audio_softclip.mbt`, `audio_modulation.mbt`, `audio_stereo_width.mbt`,
/// `audio_echo.mbt`, `audio_pass_filter.mbt`, `audio_dynamics.mbt`,
/// `audio_limiter.mbt`, `audio_silence_remove.mbt`, `audio_compand.mbt`,
/// `audio_mcompand.mbt`, `audio_dynaudnorm.mbt`, `audio_speechnorm.mbt`,
/// `audio_crystalizer.mbt`, `audio_acontrast.mbt`, `audio_adenorm.mbt`,
/// `audio_aderivative.mbt`, `audio_aemphasis.mbt`, `audio_compensationdelay.mbt`,
/// `audio_earwax.mbt`, `audio_virtualbass.mbt`, `audio_asubboost.mbt`,
/// `audio_aexciter.mbt`, `audio_afreqshift.mbt`, `audio_adynamicsmooth.mbt`,
/// `audio_acrusher.mbt`, `audio_atilt.mbt`, `audio_adecorrelate.mbt`,
/// `audio_asupercut.mbt`, `audio_apulsator.mbt`,
/// `audio_adynamicequalizer.mbt`, `audio_delay_effects.mbt`,
/// `audio_stereo_tools.mbt`, `audio_deesser.mbt`, `audio_afwtdn.mbt`,
/// `audio_anlmdn.mbt`, `audio_anequalizer.mbt`, `audio_aiir.mbt`,
/// `audio_anlms.mbt`, `audio_aap.mbt`, `audio_arls.mbt`, `audio_asdr.mbt`,
/// `audio_axcorrelate.mbt`, `audio_afir.mbt`, `audio_headphone.mbt`,
/// `audio_acrossover.mbt`, `audio_arnndn.mbt`, `audio_hdcd.mbt`,
/// `audio_pan.mbt`, `audio_channelmap.mbt`,
/// `audio_remap.mbt`, `audio_merge.mbt`, `audio_channelsplit.mbt`,
/// `audio_adrc.mbt`, `audio_apsyclip.mbt`, `audio_superequalizer.mbt`,
/// `audio_dialoguenhance.mbt`, `audio_declick.mbt`, `audio_tx_float.mbt`,
/// `audio_tx_double.mbt`, `audio_glibc_math.mbt`,
/// `audio_glibc_math_f32.mbt`, `audio_glibc_math_tables.mbt`,
/// `audio_glibc_math_f32_tables.mbt`, `audio_afftdn.mbt`, `audio_afftfilt.mbt`,
/// `audio_firequalizer.mbt`, `audio_surround.mbt`, `audio_aeval.mbt`,
/// `audio_tempo.mbt`, `audio_swresample.mbt`, `audio_swresample_convert.mbt`,
/// `audio_loudness.mbt`, `audio_loudnorm.mbt`, `audio_loudnorm_peak.mbt`,
/// `audio_loudnorm_meter.mbt`, `audio_loudnorm_dynamic.mbt` and
/// `window_func.mbt`.

///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
priv enum AwfFormat {
  AwfU8
  AwfS16
  AwfS32
  AwfFloat
  AwfDouble
}

///|
priv enum AwfVolumePrecision {
  AwfVolumeFixed
  AwfVolumeFloat
  AwfVolumeDouble
}

///|
priv enum AwfTrimEnd {
  AwfEndAt(Int64)
  AwfDuration(Int64)
}

///|
priv struct AwfDynaudnormOptions {
  frame_length : Int
  gaussian_size : Int
  peak : Double
  max_gain : Double
  target_rms : Double
  coupling : Bool
  dc_correction : Bool
  alt_boundary : Bool
  compress : Double
  threshold : Double
  overlap : Double
}

///|
priv struct AwfStereoToolsOptions {
  mode : AudioStereoMode
  balance_mode_in : AudioBalanceMode
  balance_mode_out : AudioBalanceMode
  level_in : Double
  level_out : Double
  balance_in : Double
  balance_out : Double
  slev : Double
  sbal : Double
  mlev : Double
  mpan : Double
  base : Double
  delay : Double
  sclevel : Double
  phase : Double
  softclip : Bool
  mutel : Bool
  muter : Bool
  phasel : Bool
  phaser : Bool
}

///|
priv struct AwfDynEqOptions {
  threshold : Double
  dfrequency : Double
  dqfactor : Double
  tfrequency : Double
  tqfactor : Double
  attack : Double
  release : Double
  ratio : Double
  makeup : Double
  range : Double
  mode : AudioDynEqMode
  dftype : Int
  tftype : Int
  detection : AudioDynEqDetection
  precision : AudioBiquadPrecision?
}

///|
priv struct AwfSpeechNormOptions {
  peak : Double
  expansion : Double
  compression : Double
  threshold : Double
  raise_amount : Double
  fall : Double
  invert : Bool
  link : Bool
  rms : Double
}

///|
priv enum AwfOp {
  AwfNull
  AwfVolume(Double, AwfVolumePrecision)
  AwfTrim(Int64?, AwfTrimEnd?)
  AwfDelay(Array[Int64], Bool)
  AwfPad(Int64, Bool)
  AwfReverse
  AwfLoop(Int64, Int64, Int64)
  AwfFade(
    FadeDirection,
    Int64,
    Int64,
    Int64?,
    Int64?,
    FadeCurve,
    Double,
    Double,
  )
  AwfDcShift(Double, Double)
  AwfSoftClip(SoftClipCurve, Double, Double, Double, Int32)
  AwfTremolo(Double, Double)
  AwfVibrato(Double, Double)
  AwfExtraStereo(Float, Bool)
  AwfStereoWiden(Float, Float, Float, Float)
  AwfEcho(Array[(Float, Float)], Float, Float)
  AwfBiquad(
    AudioBiquadKind,
    Double,
    Double,
    AudioPassWidth,
    Double,
    Bool,
    AudioBiquadPrecision?,
    AudioBiquadTransform,
    Int,
  )
  AwfDynamics(AudioDynamics)
  AwfLimiter(AudioLimiter)
  AwfSilenceRemove(SilenceRemoval)
  AwfCompand(
    Array[(Double, Double)],
    Array[Double],
    Array[Double],
    Double,
    Double,
    Double,
    Double,
  )
  AwfMCompand(Array[AudioMCompandBand])
  AwfDynaudnorm(AwfDynaudnormOptions)
  AwfSpeechNorm(AwfSpeechNormOptions)
  AwfCrystalizer(Float, Bool)
  AwfAContrast(Float)
  AwfADenorm(Double, AudioAdenormKind)
  AwfADerivative
  AwfAIntegral
  AwfEarwax
  AwfVirtualBass(Double, Double)
  AwfCompensationDelay(Int, Int, Int, Double, Double, Int)
  AwfACrusher(
    Double,
    Double,
    Double,
    Double,
    AudioCrusherMode,
    Double,
    Double,
    Double,
    Bool,
    Double,
    Double,
  )
  AwfATilt(Double, Double, Double, Int, Double)
  AwfAEmphasis(Double, Double, Bool, AudioEmphasisType)
  AwfADecorrelate(Int, Int64)
  AwfASuperCut(AudioSuperCutKind, Double, Int, Double, Double)
  AwfAPulsator(
    Double,
    Double,
    AudioPulsatorMode,
    Double,
    Double,
    Double,
    Double,
    AudioPulsatorTiming,
    Double,
  )
  AwfASubBoost(Double, Double, Double, Double, Double, Double, Double, Double)
  AwfAExciter(Double, Double, Double, Double, Double, Double, Double, Bool)
  AwfAFreqShift(Double, Double, Int, Bool)
  AwfADynamicsSmooth(Double, Double)
  AwfADynEq(AwfDynEqOptions)
  AwfChorus(Array[AudioChorusTap], Float, Float)
  AwfFlanger(
    Double,
    Double,
    Double,
    Double,
    Double,
    AudioWaveShape,
    Double,
    AudioDelayInterp,
  )
  AwfPhaser(Double, Double, Double, Double, Double, AudioWaveShape)
  AwfHaas(
    AudioHaasSource,
    AudioHaasSide,
    AudioHaasSide,
    Double,
    Double,
    Double,
    Bool,
  )
  AwfStereoTools(AwfStereoToolsOptions)
  AwfCrossfeed(Double, Double, Double, Double, Double)
  AwfDeesser(Double, Double, Double, AudioDeesserMode)
  AwfAFwtdn(
    Double,
    Int,
    AfwtdnWavelet,
    Double,
    Bool,
    Bool,
    Int,
    Double,
  )
  AwfANlmdn(Double, Int64, Int64, Double, AnlmdnOutput)
  AwfANEqualizer(Array[ANEqualizerBand])
  AwfAIir(AudioIirOptions)
  AwfHdcd(Bool, Int, Bool, HdcdAnalyzeMode, Int)
  AwfPan(AwfPanOptions)
  AwfChannelMap(String, UInt32)
  AwfADrc(String, Double, Double, UInt32)
  AwfApsyClip(Double, Double, Double, Bool, Double, Int, Bool)
  AwfSuperEqualizer(Array[Float])
  AwfDialogEnhance(Double, Double, Double)
  AwfADeclick(
    Bool,
    Double,
    Double,
    Double,
    Double,
    Double,
    Int,
    DeclickOverlap,
  )
  AwfFftDn(AwfFftDnOptions)
  AwfFftFilt(String, String, Int, WindowFunc, Float)
  AwfFireq(AwfFireqOptions)
  AwfSurround(AudioSurroundOptions)
  AwfAeval(String, String)
  AwfTempo(Double)
  AwfSetSamples(Int64, Bool)
  AwfSetRate(Int32)
  AwfResample(Int32)
  AwfAFormat(AwfAFormatOptions)
  AwfLoudnorm(AwfLoudnormOptions)
  AwfVolumeDetect
  AwfDrMeter(Double)
  AwfReplayGain
  AwfAShowInfo
  AwfAStats(AwfAStatsOptions)
  AwfASpectralStats(AwfASpectralStatsOptions)
  AwfSilenceDetect(Double, Int64, Bool)
  AwfSidechainDynamics(AudioDynamics, Double)
  AwfAcrossFade(Int, Int64, Int64?, Bool, FadeCurve, FadeCurve)
  AwfAMultiply
  AwfMerge(Int, AudioMergeLayout)
  AwfJoin(Int, UInt32, Array[AudioJoinMap])
  AwfAnlms(Int, Double, Double, Double, AudioNLMSOutput, Bool)
  AwfAap(Int, Int, Double, Double, AudioNLMSOutput, AudioBiquadPrecision?)
  AwfArls(Int, Double, Double, AudioNLMSOutput, AudioBiquadPrecision?)
  AwfSdr(AudioSdrMeasure)
  AwfAXCorrelate(Int, AudioXCorrelateAlgo)
  AwfAFir(AwfAFirOptions)
  AwfHeadphone(AudioHeadphoneOptions)
  AwfChannelSplit(UInt32, Array[Int], Array[Int])
  AwfACrossover(ACrossoverOptions)
  AwfArnndn(Float)
}

///|
priv struct AwfSidechain {
  rate : Int32
  mask : UInt32
  samples : Array[Array[Double]]
  model : String?
}

///|
fn awf_clip_int64(value : Int64, low : Int64, high : Int64) -> Int64 {
  if value < low {
    low
  } else if value > high {
    high
  } else {
    value
  }
}

///|
fn awf_scaled_round(scaled : Double, low : Int64, high : Int64) -> Int64 {
  if scaled != scaled {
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
  awf_clip_int64(rounded.to_int64(), low, high)
}

///|
fn awf_format_from_bits(bits : Int32) -> AwfFormat raise {
  match bits {
    8 => AwfU8
    16 => AwfS16
    24 | 32 => AwfS32
    _ => fail("restricted: audio filters need 8-, 16-, 24- or 32-bit integer PCM WAV")
  }
}

///|
fn awf_convert_format(
  samples : Array[Array[Double]],
  from : AwfFormat,
  target : AwfFormat,
) -> Array[Array[Double]] {
  match target {
    AwfU8 =>
      match from {
        AwfU8 => samples
        AwfS16 =>
          samples.map(plane =>
            plane.map(value => {
              let raw = awf_scaled_round(value * 32768.0, -32768L, 32767L)
              let byte = (raw >> 8) + 128L
              (byte.to_double() - 128.0) / 128.0
            })
          )
        AwfS32 =>
          samples.map(plane =>
            plane.map(value => {
              let raw = awf_scaled_round(
                value * 2147483648.0, -2147483648L, 2147483647L,
              )
              let byte = (raw >> 24) + 128L
              (byte.to_double() - 128.0) / 128.0
            })
          )
        AwfFloat | AwfDouble =>
          samples.map(plane =>
            plane.map(value => {
              let rounded = awf_scaled_round(
                value * 128.0, -2147483648L, 2147483647L,
              )
              let byte = awf_clip_int64(rounded + 128L, 0L, 255L)
              (byte.to_double() - 128.0) / 128.0
            })
          )
      }
    AwfS16 =>
      match from {
        AwfU8 | AwfS16 => samples
        AwfS32 =>
          samples.map(plane =>
            plane.map(value => {
              let raw = awf_scaled_round(
                value * 2147483648.0, -2147483648L, 2147483647L,
              )
              (raw >> 16).to_double() / 32768.0
            })
          )
        AwfFloat | AwfDouble =>
          samples.map(plane =>
            plane.map(value => {
              let raw = awf_scaled_round(value * 32768.0, -32768L, 32767L)
              raw.to_double() / 32768.0
            })
          )
      }
    AwfS32 =>
      match from {
        AwfU8 | AwfS16 | AwfS32 => samples
        AwfFloat | AwfDouble =>
          samples.map(plane =>
            plane.map(value => {
              let raw = awf_scaled_round(
                value * 2147483648.0, -2147483648L, 2147483647L,
              )
              raw.to_double() / 2147483648.0
            })
          )
      }
    AwfFloat =>
      samples.map(plane =>
        plane.map(value => Float::from_double(value).to_double())
      )
    AwfDouble => samples
  }
}

///|
fn awf_read_wav(
  data : Bytes,
) -> (Int32, Int32, Array[Array[Double]]) raise {
  let wave = require(@wav.pcm_wav_read(data))
  let bits = wave.bits_per_sample
  let width = (bits / 8).to_int()
  guard bits == 8 || bits == 16 || bits == 24 || bits == 32 else {
    fail("restricted: audio filters need 8-, 16-, 24- or 32-bit integer PCM WAV")
  }
  let channels = wave.channels.to_int()
  let rate = wave.sample_rate
  guard channels >= 1 && channels <= 8 else {
    fail("restricted: audio filters support one to eight channels")
  }
  guard rate > 0 else {
    fail("restricted: audio filters need a positive sample rate")
  }
  let samples = wave.samples
  let frame_bytes = width * channels
  guard frame_bytes > 0 && frame_bytes <= samples.length() else {
    if samples.length() == 0 {
      return (rate, channels, Array::makei(channels, _ => Array::new()))
    }
    fail("restricted: truncated WAV sample data")
  }
  let frames = samples.length() / frame_bytes
  let planes = Array::makei(channels, _ => Array::make(frames, 0.0))
  for frame in 0..<frames {
    for channel in 0..<channels {
      let pos = frame * frame_bytes + channel * width
      let value = if width == 1 {
        ((samples[pos].to_int() & 0xFF) - 128).to_double() / 128.0
      } else if width == 2 {
        let v = (samples[pos].to_int() & 0xFF) |
          ((samples[pos + 1].to_int() & 0xFF) << 8)
        let signed = (v << 16) >> 16
        signed.to_double() / 32768.0
      } else if width == 3 {
        let v = (samples[pos].to_int() & 0xFF) |
          ((samples[pos + 1].to_int() & 0xFF) << 8) |
          ((samples[pos + 2].to_int() & 0xFF) << 16)
        let signed = (v << 8) >> 8
        signed.to_double() / 8388608.0
      } else {
        let v = (samples[pos].to_int() & 0xFF) |
          ((samples[pos + 1].to_int() & 0xFF) << 8) |
          ((samples[pos + 2].to_int() & 0xFF) << 16) |
          ((samples[pos + 3].to_int() & 0xFF) << 24)
        v.to_double() / 2147483648.0
      }
      planes[channel][frame] = value
    }
  }
  (rate, channels, planes)
}

///|
fn awf_write_wav(
  rate : Int32,
  channels : Int32,
  bits : Int32,
  samples : Array[Array[Double]],
) -> Bytes raise {
  guard !samples.is_empty() else {
    fail("restricted: audio filters produced no channels")
  }
  let frames = samples[0].length()
  guard samples.all(plane => plane.length() == frames) else {
    fail("restricted: audio filter planes differ in length")
  }
  let width = (bits / 8).to_int()
  let out : Array[Byte] = []
  for frame in 0..<frames {
    for channel in 0..<samples.length() {
      let value = samples[channel][frame]
      if width == 1 {
        let raw = awf_scaled_round(value * 128.0, -2147483648L, 2147483647L)
        out.push(awf_clip_int64(raw + 128L, 0L, 255L).to_byte())
      } else if width == 2 {
        let raw = awf_scaled_round(value * 32768.0, -32768L, 32767L)
        out.push((raw & 0xFFL).to_byte())
        out.push(((raw >> 8) & 0xFFL).to_byte())
      } else if width == 3 {
        let raw = awf_scaled_round(value * 8388608.0, -8388608L, 8388607L)
        out.push((raw & 0xFFL).to_byte())
        out.push(((raw >> 8) & 0xFFL).to_byte())
        out.push(((raw >> 16) & 0xFFL).to_byte())
      } else {
        let raw = awf_scaled_round(
          value * 2147483648.0, -2147483648L, 2147483647L,
        )
        for i in 0..<4 {
          out.push(((raw >> (8 * i)) & 0xFFL).to_byte())
        }
      }
    }
  }
  let wave : @shared.PcmWave = {
    channels,
    sample_rate: rate,
    bits_per_sample: bits,
    samples: Bytes::from_array(out)[:],
  }
  require(@wav_encoder.pcm_wav_write(wave))
}

///|
fn awf_filter_option(option : String) -> (String, String) {
  match option.find("=") {
    Some(at) => (option[:at].to_owned(), option[at + 1:].to_owned())
    None => ("", option)
  }
}

///|
fn awf_effect_options(
  filter : String,
  options : String,
  keys : ArrayView[String],
) -> Array[(String, String)] raise {
  let pairs = []
  let mut position = 0
  if options != "" {
    for option in options.split(":") {
      let (key, value) = awf_filter_option(option.to_owned())
      if key == "" {
        guard keys.get(position) is Some(key) else {
          fail("restricted: unexpected \{filter} argument \{option}")
        }
        pairs.push((key, value))
        position += 1
      } else {
        pairs.push((key, value))
        position = keys.length()
      }
    }
  }
  pairs
}

///|
fn awf_number(
  filter : String,
  key : String,
  text : String,
  min : Double,
  max : Double,
) -> Double raise {
  let value = @string.parse_double(text) catch {
    _ => fail("restricted: \{filter} \{key} expects a number, got \{text}")
  }
  guard value.is_finite() && value >= min && value <= max else {
    fail("restricted: \{filter} \{key} must be between \{min} and \{max}")
  }
  value
}

///|
fn awf_gain(value : String) -> Double raise {
  let gain = @string.parse_double(value) catch {
    _ => fail("restricted: invalid gain \{value}")
  }
  guard gain.is_finite() && gain >= 0.0 && gain <= 1.0 else {
    fail("restricted: gain must be from 0 to 1")
  }
  gain
}

///|
fn awf_count(text : String) -> Int64 raise {
  let value = @string.parse_int64(text) catch {
    _ => fail("restricted: invalid nonnegative sample count \{text}")
  }
  guard value >= 0L else { fail("restricted: negative sample count \{text}") }
  value
}

///|
fn awf_micros(text : String) -> Int64 raise {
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
    _ => fail("restricted: invalid decimal seconds \{text}")
  }
  guard whole != "" || fraction != "" else {
    fail("restricted: empty duration")
  }
  for char in whole + fraction {
    if char < '0' || char > '9' {
      fail("restricted: invalid nonnegative decimal seconds \{text}")
    }
  }
  let seconds = if whole == "" { 0L } else { awf_count(whole) }
  let padded = fraction + "000000"
  let micros = awf_count(padded[:6].to_owned()) * scale / 1000000L
  guard seconds <= (0x7fffffffffffffffL - micros) / scale else {
    fail("restricted: duration is too large")
  }
  seconds * scale + micros
}

///|
fn awf_seconds_samples(text : String, rate : Int32) -> Int64 raise {
  let micros = awf_micros(text)
  guard micros <= 0x7fffffffffffffffL / rate.to_int64() else {
    fail("restricted: duration is too large")
  }
  (micros * rate.to_int64() + 500000L) / 1000000L
}

///|
fn awf_delay_samples(text : String, rate : Int32) -> Int64 raise {
  if text.has_suffix("S") {
    return awf_count(text[:text.length() - 1].to_owned())
  }
  if text.has_suffix("s") {
    let whole = awf_count(text[:text.length() - 1].to_owned())
    let scaled = Float::from_double(whole.to_double()) *
      Float::from_double(rate.to_double())
    let count = scaled.to_double()
    guard count < 9223372036854775808.0 else {
      fail("restricted: channel delay is too large")
    }
    return count.to_int64()
  }
  let numeric = if text.has_suffix("ms") {
    text[:text.length() - 2].to_owned()
  } else {
    text
  }
  let value = @string.parse_double(numeric) catch {
    _ => fail("restricted: invalid channel delay \{text}")
  }
  guard value.is_finite() && value >= 0.0 else {
    fail("restricted: channel delay must be finite and nonnegative")
  }
  let scaled = Float::from_double(value) *
    Float::from_double(rate.to_double()) / (1000.0 : Float)
  let count = scaled.to_double()
  guard count < 9223372036854775808.0 else {
    fail("restricted: channel delay is too large")
  }
  count.to_int64()
}

///|
fn awf_split_chain(value : String) -> Array[String] {
  let chars : Array[Char] = []
  for char in value {
    chars.push(char)
  }
  let out : Array[String] = []
  let mut buf : Array[Char] = []
  let mut i = 0
  while i < chars.length() {
    if chars[i] == '\\' && i + 1 < chars.length() && chars[i + 1] == ',' {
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
fn awf_parse_trim(options : String, rate : Int32) -> AwfOp raise {
  let mut start : Int64? = None
  let mut end : AwfTrimEnd? = None
  if options != "" {
    for option in options.split(":") {
      let (key, value) = awf_filter_option(option.to_owned())
      match key {
        "start" | "start_sample" => {
          guard start is None else {
            fail("restricted: atrim needs one start bound")
          }
          start = Some(
            if key == "start" {
              awf_seconds_samples(value, rate)
            } else {
              awf_count(value)
            },
          )
        }
        "end" | "end_sample" | "duration" => {
          guard end is None else {
            fail("restricted: atrim needs one end bound or duration")
          }
          end = Some(
            match key {
              "end" => AwfEndAt(awf_seconds_samples(value, rate))
              "end_sample" => AwfEndAt(awf_count(value))
              _ => AwfDuration(awf_seconds_samples(value, rate))
            },
          )
        }
        _ => fail("restricted: unsupported atrim option \{option}")
      }
    }
  }
  AwfTrim(start, end)
}

///|
fn awf_parse_delay(options : String, rate : Int32) -> AwfOp raise {
  let mut delays : Array[String]? = None
  let mut repeat : Bool? = None
  for option in options.split(":") {
    let (key, value) = awf_filter_option(option.to_owned())
    match key {
      "" | "delays" if delays is None =>
        delays = Some(value.split("|").map(item => item.to_owned()).collect())
      "all" if repeat is None =>
        repeat = Some(
          match value {
            "1" | "true" => true
            "0" | "false" => false
            _ => fail("restricted: adelay all expects 0 or 1")
          },
        )
      _ => fail("restricted: invalid or duplicate adelay option \{option}")
    }
  }
  guard delays is Some(values) else {
    fail("restricted: adelay needs a list of delays")
  }
  let amounts = []
  for value in values {
    amounts.push(awf_delay_samples(value, rate))
  }
  AwfDelay(amounts, match repeat { Some(v) => v; None => false })
}

///|
fn awf_parse_padding(options : String, rate : Int32) -> AwfOp raise {
  let (name, value) = awf_filter_option(options)
  match name {
    "pad_len" => AwfPad(awf_count(value), false)
    "whole_len" => AwfPad(awf_count(value), true)
    "pad_dur" => AwfPad(awf_seconds_samples(value, rate), false)
    "whole_dur" => AwfPad(awf_seconds_samples(value, rate), true)
    _ =>
      fail(
        "restricted: apad needs one of pad_len, whole_len, pad_dur or whole_dur",
      )
  }
}

///|
fn awf_parse_loop(options : String) -> AwfOp raise {
  let keys = ["loop", "size", "start"]
  let values : Array[Int64] = [0L, 0L, 0L]
  let mut positional = 0
  if options != "" {
    for option in options.split(":") {
      let (key, value) = awf_filter_option(option.to_owned())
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
          _ => fail("restricted: unsupported aloop option \{option}")
        }
      }
      if index == 0 && value == "-1" {
        fail("restricted: aloop requires a finite loop count")
      }
      values[index] = awf_count(value)
    }
  }
  guard values[0] <= 0x7fffffffL && values[1] <= 0x7fffffffL else {
    fail("restricted: aloop loop and size must each fit in a 32-bit integer")
  }
  AwfLoop(values[0], values[1], values[2])
}

///|
fn awf_parse_fade(options : String, rate : Int32) -> AwfOp raise {
  let mut direction : FadeDirection = FadeIn
  let mut start = 0L
  let mut duration = 44100L
  let mut start_time : Int64? = None
  let mut duration_time : Int64? = None
  let mut curve : FadeCurve = Linear
  let mut silence = 0.0
  let mut unity = 1.0
  for
    pair in awf_effect_options("afade", options, [
      "type", "start_sample", "nb_samples", "start_time", "duration", "curve", "silence",
      "unity",
    ]) {
    let (key, value) = pair
    match key {
      "type" | "t" =>
        direction = match value {
          "in" | "0" => FadeIn
          "out" | "1" => FadeOut
          _ => fail("restricted: afade type must be in or out")
        }
      "start_sample" | "ss" => start = awf_count(value)
      "nb_samples" | "ns" => duration = awf_count(value)
      "start_time" | "st" => start_time = Some(awf_seconds_samples(value, rate))
      "duration" | "d" => duration_time = Some(awf_seconds_samples(value, rate))
      "curve" | "c" => {
        guard FadeCurve::from_name(value) is Some(selected) else {
          fail("restricted: unsupported afade curve \{value}")
        }
        curve = selected
      }
      "silence" => silence = awf_gain(value)
      "unity" => unity = awf_gain(value)
      _ => fail("restricted: unsupported afade option \{key}")
    }
  }
  guard duration > 0L else {
    fail("restricted: afade needs a positive duration")
  }
  AwfFade(direction, start, duration, start_time, duration_time, curve, silence, unity)
}

///|
fn awf_parse_echo(options : String) -> AwfOp raise {
  let mut in_gain : Float = 0.6
  let mut out_gain : Float = 0.3
  let mut delays = "1000"
  let mut decays = "0.5"
  for
    pair in awf_effect_options("aecho", options, [
      "in_gain", "out_gain", "delays", "decays",
    ]) {
    let (key, value) = pair
    match key {
      "in_gain" => in_gain = Float::from_double(awf_gain(value))
      "out_gain" => out_gain = Float::from_double(awf_gain(value))
      "delays" => delays = value
      "decays" => decays = value
      _ => fail("restricted: unsupported aecho option \{key}")
    }
  }
  let times = delays.split("|").map(value => value.to_owned()).collect()
  let gains = decays.split("|").map(value => value.to_owned()).collect()
  guard times.length() == gains.length() else {
    fail("restricted: aecho needs one decay per delay")
  }
  let taps = []
  for i in 0..<times.length() {
    let time = @string.parse_double(times[i]) catch {
      _ => fail("restricted: invalid aecho delay \{times[i]}")
    }
    let gain = awf_gain(gains[i])
    taps.push((Float::from_double(time), Float::from_double(gain)))
  }
  AwfEcho(taps, in_gain, out_gain)
}

///|
fn awf_parse_dcshift(options : String) -> AwfOp raise {
  let mut shift = 0.0
  let mut limiter_gain = 0.0
  for pair in awf_effect_options("dcshift", options, ["shift", "limitergain"]) {
    let (key, value) = pair
    match key {
      "shift" => shift = awf_number("dcshift", key, value, -1.0, 1.0)
      "limitergain" => limiter_gain = awf_gain(value)
      _ => fail("restricted: unsupported dcshift option \{key}")
    }
  }
  AwfDcShift(shift, limiter_gain)
}

///|
fn awf_parse_softclip(options : String) -> AwfOp raise {
  let mut curve : SoftClipCurve = Tanh
  let mut threshold = 1.0
  let mut output = 1.0
  let mut param = 1.0
  let mut oversample = 1
  for
    pair in awf_effect_options("asoftclip", options, [
      "type", "threshold", "output", "param", "oversample",
    ]) {
    let (key, value) = pair
    match key {
      "type" =>
        curve = match value {
          "hard" | "-1" => Hard
          "tanh" | "0" => Tanh
          "atan" | "1" => Atan
          "cubic" | "2" => Cubic
          "exp" | "3" => Exponential
          "alg" | "4" => Algebraic
          "quintic" | "5" => Quintic
          "sin" | "6" => Sine
          "erf" | "7" => Erf
          _ => fail("restricted: unsupported asoftclip curve \{value}")
        }
      "threshold" =>
        threshold = awf_number("asoftclip", key, value, 0.000001, 1.0)
      "output" => output = awf_number("asoftclip", key, value, 0.000001, 16.0)
      "param" => param = awf_number("asoftclip", key, value, 0.01, 3.0)
      "oversample" => {
        oversample = @string.parse_int(value) catch {
          _ => fail("restricted: asoftclip oversample expects an integer")
        }
        guard oversample >= 1 && oversample <= 64 else {
          fail("restricted: asoftclip oversample must be between 1 and 64")
        }
      }
      _ => fail("restricted: unsupported asoftclip option \{key}")
    }
  }
  AwfSoftClip(curve, threshold, output, param, oversample)
}

///|
fn awf_parse_biquad(filter : String, options : String) -> AwfOp raise {
  let (default_frequency, default_width) = match filter {
    "lowpass" => (500.0, 0.707)
    "highpass" => (3000.0, 0.707)
    "equalizer" => (0.0, 1.0)
    "bass" | "lowshelf" => (100.0, 0.5)
    "allpass" => (3000.0, 0.707)
    "tiltshelf" => (3000.0, 0.5)
    "biquad" => (0.0, 0.0)
    _ => (3000.0, 0.5)
  }
  let raw_biquad = filter == "biquad"
  let shelf = filter == "bass" ||
    filter == "treble" ||
    filter == "lowshelf" ||
    filter == "highshelf" ||
    filter == "tiltshelf"
  let has_poles = shelf || filter == "lowpass" || filter == "highpass"
  let has_gain = shelf || filter == "equalizer"
  let bandpass = filter == "bandpass"
  let allpass = filter == "allpass"
  let mut frequency = default_frequency
  let mut poles = 2
  let mut gain = 0.0
  let mut width = default_width
  let mut width_type : AudioPassWidth = QFactor
  let mut mix = 1.0
  let mut normalize = false
  let mut precision : AudioBiquadPrecision? = None
  let mut transform : AudioBiquadTransform = DirectFormI
  let mut block_size = 0
  let mut constant_skirt_gain = false
  let mut a0 = 1.0
  let mut a1 = 0.0
  let mut a2 = 0.0
  let mut b0 = 0.0
  let mut b1 = 0.0
  let mut b2 = 0.0
  let keys : Array[String] = if raw_biquad {
    [
      "a0", "a1", "a2", "b0", "b1", "b2", "mix", "channels",
      "normalize", "transform", "precision", "blocksize",
    ]
  } else {
    let keys = ["frequency", "width_type", "width"]
    if has_gain {
      keys.push("gain")
    }
    if has_poles {
      keys.push("poles")
    }
    if bandpass {
      keys.push("csg")
    }
    for key in ["mix", "channels", "normalize"] {
      keys.push(key)
    }
    if allpass {
      keys.push("order")
    }
    keys.push("transform")
    keys.push("precision")
    if !allpass {
      keys.push("blocksize")
    }
    keys
  }
  for pair in awf_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "a0" if raw_biquad =>
        a0 = awf_number(filter, key, value, -2147483648.0, 2147483647.0)
      "a1" if raw_biquad =>
        a1 = awf_number(filter, key, value, -2147483648.0, 2147483647.0)
      "a2" if raw_biquad =>
        a2 = awf_number(filter, key, value, -2147483648.0, 2147483647.0)
      "b0" if raw_biquad =>
        b0 = awf_number(filter, key, value, -2147483648.0, 2147483647.0)
      "b1" if raw_biquad =>
        b1 = awf_number(filter, key, value, -2147483648.0, 2147483647.0)
      "b2" if raw_biquad =>
        b2 = awf_number(filter, key, value, -2147483648.0, 2147483647.0)
      "f" | "frequency" =>
        frequency = awf_number(filter, key, value, 0.0, 999999.0)
      "w" | "width" =>
        width = awf_number(filter, key, value, 0.0, 99999.0)
      "g" | "gain" if has_gain =>
        gain = awf_number(filter, key, value, -900.0, 900.0)
      "t" | "width_type" =>
        width_type = match value {
          "h" | "1" => Hertz
          "o" | "2" => Octave
          "q" | "3" => QFactor
          "s" | "4" => Slope
          "k" | "5" => Kilohertz
          _ => fail("restricted: unsupported \{filter} width type \{value}")
        }
      "p" | "poles" if has_poles =>
        poles = match value {
          "1" => 1
          "2" => 2
          _ => fail("restricted: \{filter} poles must be 1 or 2")
        }
      "o" | "order" if allpass =>
        poles = match value {
          "1" => 1
          "2" => 2
          _ => fail("restricted: allpass order must be 1 or 2")
        }
      "csg" if bandpass =>
        constant_skirt_gain = match value {
          "1" | "true" | "yes" | "on" => true
          "0" | "false" | "no" | "off" => false
          _ => fail("restricted: bandpass csg expects 0 or 1")
        }
      "m" | "mix" => mix = awf_gain(value)
      "n" | "normalize" =>
        normalize = match value {
          "1" | "true" => true
          "0" | "false" => false
          _ => fail("restricted: \{filter} normalize expects 0 or 1")
        }
      "c" | "channels" if value == "all" => ()
      "a" | "transform" =>
        transform = match value {
          "di" | "0" => DirectFormI
          "dii" | "1" => DirectFormII
          "tdi" | "2" => TransposedDirectFormI
          "tdii" | "3" => TransposedDirectFormII
          "latt" | "4" => Lattice
          "svf" | "5" => StateVariable
          "zdf" | "6" => ZeroDelay
          _ => fail("restricted: unsupported \{filter} transform \{value}")
        }
      "r" | "precision" =>
        precision = match value {
          "auto" | "-1" => None
          "s16" | "i16" | "0" => Some(Int16)
          "s32" | "i32" | "1" => Some(Int32)
          "f32" | "2" => Some(Float)
          "f64" | "3" => Some(Double)
          _ => fail("restricted: unsupported \{filter} precision \{value}")
        }
      "b" | "blocksize" if !allpass => {
        block_size = @string.parse_int(value) catch {
          _ => fail("restricted: \{filter} blocksize expects a sample count, got \{value}")
        }
        guard block_size >= 0 && block_size <= 32768 else {
          fail(
            "restricted: \{filter} blocksize must be between 0 and 32768, got \{block_size}",
          )
        }
      }
      _ => fail("restricted: unsupported \{filter} option \{key}=\{value}")
    }
  }
  let kind : AudioBiquadKind = match filter {
    "lowpass" => LowPass(poles)
    "highpass" => HighPass(poles)
    "equalizer" => Peaking(gain)
    "bass" => Bass(poles, gain)
    "treble" => Treble(poles, gain)
    "lowshelf" => LowShelf(poles, gain)
    "highshelf" => HighShelf(poles, gain)
    "tiltshelf" => TiltShelf(poles, gain)
    "biquad" => Biquad(a0~, a1~, a2~, b0~, b1~, b2~)
    "bandpass" => BandPass(constant_skirt_gain~)
    "allpass" => AllPass(poles)
    _ => BandReject
  }
  AwfBiquad(
    kind,
    frequency,
    width,
    width_type,
    mix,
    normalize,
    precision,
    transform,
    block_size,
  )
}

///|
fn awf_parse_volume(options : String) -> AwfOp raise {
  guard options != "" else { fail("restricted: volume needs a value") }
  let mut expression : String? = None
  let mut precision = AwfVolumeFloat
  let mut volume_set = false
  let mut precision_set = false
  for option in options.split(":") {
    let (name, value) = awf_filter_option(option.to_owned())
    let key = if name != "" {
      name
    } else if !volume_set {
      volume_set = true
      "volume"
    } else if !precision_set {
      precision_set = true
      "precision"
    } else {
      fail("restricted: unsupported volume option \{option}")
    }
    match key {
      "volume" => {
        volume_set = true
        expression = Some(value)
      }
      "precision" => {
        precision_set = true
        precision = match value {
          "fixed" | "0" => AwfVolumeFixed
          "float" | "1" => AwfVolumeFloat
          "double" | "2" => AwfVolumeDouble
          _ => fail("restricted: unsupported volume precision \{value}")
        }
      }
      _ => fail("restricted: unsupported volume option \{option}")
    }
  }
  let value = match expression {
    Some(text) => text
    None => "1.0"
  }
  let factor = if value.has_suffix("dB") {
    let level = @string.parse_double(value[:value.length() - 2].to_owned()) catch {
      _ => fail("restricted: unsupported volume expression \{value}")
    }
    @math.pow(10.0, level / 20.0)
  } else {
    @string.parse_double(value) catch {
      _ => fail("restricted: unsupported volume expression \{value}")
    }
  }
  guard factor.is_finite() else {
    fail("restricted: volume must be a finite number")
  }
  AwfVolume(factor, precision)
}

///|
fn awf_effect_flag(filter : String, key : String, value : String) -> Bool raise {
  match value {
    "1" | "true" | "on" | "yes" => true
    "0" | "false" | "off" | "no" => false
    _ => fail("restricted: \{filter} \{key} expects 0 or 1")
  }
}

///|
fn awf_filter_integer(
  filter : String,
  key : String,
  text : String,
  min : Int,
  max : Int,
) -> Int raise {
  let value = @string.parse_int(text) catch {
    _ => fail("restricted: \{filter} \{key} expects an integer, got \{text}")
  }
  guard value >= min && value <= max else {
    fail("restricted: \{filter} \{key} must be between \{min} and \{max}")
  }
  value
}

///|
fn awf_dynamics_number(key : String, text : String) -> Double raise {
  let decibels = match key {
    "level_in"
    | "level_out"
    | "limit"
    | "threshold"
    | "makeup"
    | "range"
    | "level_sc"
    | "start_threshold"
    | "stop_threshold" => text.has_suffix("dB")
    _ => false
  }
  let number = if decibels { text[:text.length() - 2].to_owned() } else { text }
  let value = @string.parse_double(number) catch {
    _ => fail("restricted: \{key} expects a number, got \{text}")
  }
  guard value.is_finite() else {
    fail("restricted: \{key} expects a finite value")
  }
  if decibels {
    av_pow(10.0, value / 20.0)
  } else {
    value
  }
}

///|
fn awf_extended_number(filter : String, key : String, text : String) -> Double raise {
  match text.to_lower() {
    "inf" | "+inf" | "infinity" | "+infinity" => return 1.0 / 0.0
    "-inf" | "-infinity" => return -1.0 / 0.0
    "nan" => return 0.0 / 0.0
    _ => ()
  }
  let value = @string.parse_double(text) catch {
    _ => fail("restricted: \{filter} \{key} expects a number, got \{text}")
  }
  guard value >= -1.7976931348623157e308 && value <= 1.7976931348623157e308 else {
    fail("restricted: \{filter} \{key} is out of range")
  }
  value
}

///|
fn awf_seconds_samples_limit(
  text : String,
  rate : Int32,
  max_micros : Int64,
) -> Int64 raise {
  let micros = awf_micros(text)
  guard micros <= max_micros else {
    fail("restricted: silenceremove duration out of range")
  }
  guard micros <= 0x7fffffffffffffffL / rate.to_int64() else {
    fail("restricted: duration is too large")
  }
  (micros * rate.to_int64() + 500000L) / 1000000L
}

///|
fn awf_silence_samples(
  key : String,
  text : String,
  rate : Int32,
  max_micros : Int64,
  max_samples : Int64,
) -> Int32 raise {
  let samples = awf_seconds_samples_limit(text, rate, max_micros)
  guard samples <= max_samples else {
    fail("restricted: silenceremove \{key} out of range")
  }
  samples.to_int()
}

///|
fn awf_silence_mode(value : String) -> Bool raise {
  match value {
    "any" | "0" => false
    "all" | "1" => true
    _ => fail("restricted: silenceremove channel mode expects any or all")
  }
}

///|
fn awf_parse_dynamics(filter : String, options : String) -> AwfOp raise {
  let compressor = filter == "acompressor" || filter == "sidechaincompress"
  let sidechain = filter == "sidechaincompress" || filter == "sidechaingate"
  let mut detector_gain = 1.0
  let effect = AudioDynamics::new(if compressor { Compressor } else { Gate })
  let keys = if compressor {
    [
      "level_in", "mode", "threshold", "ratio", "attack", "release", "makeup", "knee",
      "link", "detection", "level_sc", "mix",
    ]
  } else {
    [
      "level_in", "mode", "range", "threshold", "ratio", "attack", "release", "makeup",
      "knee", "detection", "link", "level_sc",
    ]
  }
  for pair in awf_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "level_in" => effect.level_in = awf_dynamics_number(key, value)
      "threshold" => effect.threshold = awf_dynamics_number(key, value)
      "ratio" => effect.ratio = awf_dynamics_number(key, value)
      "attack" => effect.attack = awf_dynamics_number(key, value)
      "release" => effect.release = awf_dynamics_number(key, value)
      "makeup" => effect.makeup = awf_dynamics_number(key, value)
      "knee" => effect.knee = awf_dynamics_number(key, value)
      "mix" if compressor => effect.mix = awf_gain(value)
      "range" if !compressor => effect.range = awf_dynamics_number(key, value)
      "mode" =>
        effect.upward = match value {
          "upward" | "1" => true
          "downward" | "0" => false
          _ => fail("restricted: \{filter} mode expects downward or upward")
        }
      "detection" =>
        effect.rms = match value {
          "rms" | "1" => true
          "peak" | "0" => false
          _ => fail("restricted: \{filter} detection expects peak or rms")
        }
      "link" =>
        effect.maximum = match value {
          "maximum" | "1" => true
          "average" | "0" => false
          _ => fail("restricted: \{filter} link expects average or maximum")
        }
      "level_sc" => {
        let gain = awf_dynamics_number(key, value)
        guard gain >= 0.015625 && gain <= 64.0 else {
          fail("restricted: level_sc must be between 0.015625 and 64")
        }
        detector_gain = gain
      }
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  if sidechain {
    AwfSidechainDynamics(effect, detector_gain)
  } else {
    AwfDynamics(effect)
  }
}

///|
fn awf_parse_limiter(options : String) -> AwfOp raise {
  let limiter = AudioLimiter::new()
  for
    pair in awf_effect_options("alimiter", options, [
      "level_in", "level_out", "limit", "attack", "release", "asc", "asc_level",
      "level", "latency",
    ]) {
    let (key, value) = pair
    match key {
      "level_in" => limiter.level_in = awf_dynamics_number(key, value)
      "level_out" => limiter.level_out = awf_dynamics_number(key, value)
      "limit" => limiter.limit = awf_dynamics_number(key, value)
      "attack" => limiter.attack = awf_number("alimiter", key, value, 0.1, 80.0)
      "release" => limiter.release = awf_number("alimiter", key, value, 1.0, 8000.0)
      "asc_level" => limiter.asc_level = awf_gain(value)
      "asc" => limiter.asc = awf_effect_flag("alimiter", key, value)
      "level" => limiter.level = awf_effect_flag("alimiter", key, value)
      "latency" => limiter.latency = awf_effect_flag("alimiter", key, value)
      _ => fail("restricted: unsupported alimiter option \{key}")
    }
  }
  AwfLimiter(limiter)
}

///|
fn awf_parse_silence(options : String, rate : Int32) -> AwfOp raise {
  let config = SilenceRemoval::new()
  config.window = awf_silence_samples("window", "0.02", rate, 100000000L, 0x7fffffffL)
  for
    pair in awf_effect_options("silenceremove", options, [
      "start_periods", "start_duration", "start_threshold", "start_silence", "start_mode",
      "stop_periods", "stop_duration", "stop_threshold", "stop_silence", "stop_mode",
      "detection", "window", "timestamp",
    ]) {
    let (key, value) = pair
    match key {
      "start_periods" | "stop_periods" => {
        let periods = @string.parse_int(value) catch {
          _ => fail("restricted: silenceremove \{key} must be an integer")
        }
        if key == "start_periods" {
          config.start_periods = periods
        } else {
          config.stop_periods = periods
        }
      }
      "start_duration" =>
        config.start_duration = awf_silence_samples(
          key, value, rate, 0x7fffffffL, 0x7fffffffL,
        )
      "start_silence" =>
        config.start_silence = awf_silence_samples(
          key, value, rate, 0x7fffffffL, 0x3fffffffL - 1L,
        )
      "stop_duration" =>
        config.stop_duration = awf_silence_samples(
          key, value, rate, 0x7fffffffL, 0x7fffffffL,
        )
      "stop_silence" =>
        config.stop_silence = awf_silence_samples(
          key, value, rate, 0x7fffffffL, 0x7fffffffL,
        )
      "window" =>
        config.window = awf_silence_samples(
          key, value, rate, 100000000L, 0x7fffffffL,
        )
      "start_threshold" => config.start_threshold = awf_dynamics_number(key, value)
      "stop_threshold" => config.stop_threshold = awf_dynamics_number(key, value)
      "start_mode" => config.start_all = awf_silence_mode(value)
      "stop_mode" => config.stop_all = awf_silence_mode(value)
      "detection" =>
        config.detection = match value {
          "avg" | "0" => Average
          "rms" | "1" => Rms
          "peak" | "2" => Peak
          _ =>
            fail(
              "restricted: silenceremove supports avg, rms, and peak detection",
            )
        }
      "timestamp" if value == "write" || value == "0" => ()
      _ => fail("restricted: unsupported silenceremove option \{key}=\{value}")
    }
  }
  AwfSilenceRemove(config)
}

///|
fn awf_compand_items(list : String) -> Array[String] {
  let found : Array[String] = []
  let mut current = ""
  for char in list {
    if char == ' ' || char == '|' {
      if current != "" {
        found.push(current)
        current = ""
      }
    } else {
      current += char.to_string()
    }
  }
  if current != "" {
    found.push(current)
  }
  found
}

///|
fn awf_items(delimiter : Char, list : String) -> Array[String] {
  let found : Array[String] = []
  let mut current = ""
  for char in list {
    if char == delimiter {
      if current != "" {
        found.push(current)
        current = ""
      }
    } else {
      current += char.to_string()
    }
  }
  if current != "" {
    found.push(current)
  }
  found
}

///|
fn awf_parse_compand(options : String) -> AwfOp raise {
  let mut attacks = "0"
  let mut decays = "0.8"
  let mut points = "-70/-70|-60/-20|1/0"
  let mut soft_knee = 0.01
  let mut gain = 0.0
  let mut volume = 0.0
  let mut delay = 0.0
  for
    pair in awf_effect_options("compand", options, [
      "attacks", "decays", "points", "soft-knee", "gain", "volume", "delay",
    ]) {
    let (key, value) = pair
    match key {
      "attacks" => attacks = value
      "decays" => decays = value
      "points" => points = value
      "soft-knee" =>
        soft_knee = awf_number("compand", key, value, 0.01, 900.0)
      "gain" => gain = awf_number("compand", key, value, -900.0, 900.0)
      "volume" => volume = awf_number("compand", key, value, -900.0, 0.0)
      "delay" => delay = awf_number("compand", key, value, 0.0, 20.0)
      _ => fail("restricted: unsupported compand option \{key}")
    }
  }
  let attack_values : Array[Double] = []
  for item in awf_compand_items(attacks) {
    attack_values.push(awf_extended_number("compand", "attacks", item))
  }
  let decay_values : Array[Double] = []
  for item in awf_compand_items(decays) {
    decay_values.push(awf_extended_number("compand", "decays", item))
  }
  let curve : Array[(Double, Double)] = []
  for item in awf_compand_items(points) {
    let halves = item.split("/").map(part => part.to_owned()).collect()
    guard halves.length() == 2 else {
      fail("restricted: invalid compand point \{item}")
    }
    curve.push((
      awf_extended_number("compand", "points", halves[0]),
      awf_extended_number("compand", "points", halves[1]),
    ))
  }
  AwfCompand(curve, attack_values, decay_values, soft_knee, gain, volume, delay)
}

///|
const AWF_MCOMPAND_DEFAULT = "0.005;0.1 6 -47/-40;-34/-34;-17/-33 100|0.003;0.05 6 -47/-40;-34/-34;-17/-33 400|0.000625;0.0125 6 -47/-40;-34/-34;-15/-33 1600|0.0001;0.025 6 -47/-40;-34/-34;-31/-31;-0/-30 6400|0;0.025 6 -38/-31;-28/-28;-0/-25 22000"

///|
fn awf_parse_mcompand(options : String) -> AwfOp raise {
  let filter = "mcompand"
  let raw_args : String = if options == "" {
    AWF_MCOMPAND_DEFAULT
  } else if options.has_prefix("args=") {
    options[5:].to_owned()
  } else {
    options
  }
  let args = raw_args
    .split(";")
    .map(part => part.to_owned())
    .collect()
    .join(",")
  let bands : Array[AudioMCompandBand] = []
  for band_text in awf_items('|', args) {
    let parts = awf_items(' ', band_text)
    guard parts.length() >= 4 else {
      fail(
        "restricted: mcompand band \{band_text} needs attack/decay rates, a curve, points and a top frequency",
      )
    }
    let rates = parts[0].split(",").map(item => item.to_owned()).collect()
    guard rates.length() % 2 == 0 && rates.length() > 0 else {
      fail(
        "restricted: mcompand needs as many attacks as decays in \{parts[0]}",
      )
    }
    let attacks : Array[Double] = []
    let decays : Array[Double] = []
    for i in 0..<rates.length() {
      if i % 2 == 0 {
        attacks.push(awf_extended_number(filter, "attacks", rates[i]))
      } else {
        decays.push(awf_extended_number(filter, "decays", rates[i]))
      }
    }
    let points : Array[(Double, Double)] = []
    for
      point in parts[2].split(",").map(item => item.to_owned()).collect() {
      let halves = point.split("/").map(item => item.to_owned()).collect()
      guard halves.length() == 2 else {
        fail("restricted: invalid mcompand point \{point}")
      }
      points.push((
        awf_extended_number(filter, "points", halves[0]),
        awf_extended_number(filter, "points", halves[1]),
      ))
    }
    let band : AudioMCompandBand = {
      attacks,
      decays,
      points,
      curve: awf_extended_number(filter, "curve", parts[1]),
      topfreq: awf_extended_number(filter, "crossover_frequency", parts[3]),
      delay: if parts.length() > 4 {
        awf_extended_number(filter, "delay", parts[4])
      } else {
        0.0
      },
      volume: if parts.length() > 5 {
        Some(awf_extended_number(filter, "volume", parts[5]))
      } else {
        None
      },
    }
    bands.push(band)
  }
  AwfMCompand(bands)
}

///|
fn awf_parse_dynaudnorm(options : String) -> AwfOp raise {
  let filter = "dynaudnorm"
  let keys = [
    "framelen", "gausssize", "peak", "maxgain", "targetrms", "coupling",
    "correctdc", "altboundary", "compress", "threshold", "overlap",
  ]
  let mut frame_length = 500
  let mut gaussian_size = 31
  let mut peak = 0.95
  let mut max_gain = 10.0
  let mut target_rms = 0.0
  let mut coupling = true
  let mut dc_correction = false
  let mut alt_boundary = false
  let mut compress = 0.0
  let mut threshold = 0.0
  let mut overlap = 0.0
  for pair in awf_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "framelen" | "f" =>
        frame_length = awf_filter_integer(filter, key, value, 10, 8000)
      "gausssize" | "g" =>
        gaussian_size = awf_filter_integer(filter, key, value, 3, 301)
      "peak" | "p" => peak = awf_number(filter, key, value, 0.0, 1.0)
      "maxgain" | "m" =>
        max_gain = awf_number(filter, key, value, 1.0, 100.0)
      "targetrms" | "r" =>
        target_rms = awf_number(filter, key, value, 0.0, 1.0)
      "coupling" | "n" => coupling = awf_effect_flag(filter, key, value)
      "correctdc" | "c" => dc_correction = awf_effect_flag(filter, key, value)
      "altboundary" | "b" => alt_boundary = awf_effect_flag(filter, key, value)
      "compress" | "s" =>
        compress = awf_number(filter, key, value, 0.0, 30.0)
      "threshold" | "t" =>
        threshold = awf_number(filter, key, value, 0.0, 1.0)
      "overlap" | "o" => overlap = awf_number(filter, key, value, 0.0, 1.0)
      "channels" | "h" => {
        guard value == "all" else {
          fail("restricted: dynaudnorm only supports channels=all")
        }
      }
      "curve" | "v" => fail("restricted: dynaudnorm curve is not supported")
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  let settings : AwfDynaudnormOptions = {
    frame_length,
    gaussian_size,
    peak,
    max_gain,
    target_rms,
    coupling,
    dc_correction,
    alt_boundary,
    compress,
    threshold,
    overlap,
  }
  AwfDynaudnorm(settings)
}

///|
fn awf_parse_speechnorm(options : String) -> AwfOp raise {
  let filter = "speechnorm"
  let keys = [
    "peak", "expansion", "compression", "threshold", "raise_amount", "fall", "invert",
    "link", "rms",
  ]
  let values = [0.95, 2.0, 2.0, 0.0, 0.001, 0.001, 0.0]
  let mut invert = false
  let mut link = false
  let mut rms = 0.0
  for pair in awf_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "peak" | "p" => values[0] = awf_number(filter, key, value, 0.0, 1.0)
      "expansion" | "e" =>
        values[1] = awf_number(filter, key, value, 1.0, 50.0)
      "compression" | "c" =>
        values[2] = awf_number(filter, key, value, 1.0, 50.0)
      "threshold" | "t" =>
        values[3] = awf_number(filter, key, value, 0.0, 1.0)
      "raise_amount" | "r" =>
        values[4] = awf_number(filter, key, value, 0.0, 1.0)
      "fall" | "f" => values[5] = awf_number(filter, key, value, 0.0, 1.0)
      "invert" | "i" => invert = awf_effect_flag(filter, key, value)
      "link" | "l" => link = awf_effect_flag(filter, key, value)
      "rms" | "m" => rms = awf_number(filter, key, value, 0.0, 1.0)
      "channels" | "h" => {
        guard value == "all" else {
          fail("restricted: speechnorm only supports channels=all")
        }
      }
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  let settings : AwfSpeechNormOptions = {
    peak: values[0],
    expansion: values[1],
    compression: values[2],
    threshold: values[3],
    raise_amount: values[4],
    fall: values[5],
    invert,
    link,
    rms,
  }
  AwfSpeechNorm(settings)
}

///|
fn awf_parse_crystalizer(options : String) -> AwfOp raise {
  let filter = "crystalizer"
  let mut mult : Float = 2.0
  let mut clip = true
  for pair in awf_effect_options(filter, options, ["i", "c"]) {
    let (key, value) = pair
    match key {
      "i" => mult = Float::from_double(awf_number(filter, key, value, -10.0, 10.0))
      "c" => clip = awf_effect_flag(filter, key, value)
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  AwfCrystalizer(mult, clip)
}

///|
fn awf_parse_acontrast(options : String) -> AwfOp raise {
  let filter = "acontrast"
  let mut contrast : Float = 33.0
  for pair in awf_effect_options(filter, options, ["contrast"]) {
    let (key, value) = pair
    match key {
      "contrast" =>
        contrast = Float::from_double(
          awf_number(filter, key, value, 0.0, 100.0),
        )
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  AwfAContrast(contrast)
}

///|
fn awf_parse_adenorm(options : String) -> AwfOp raise {
  let filter = "adenorm"
  let mut level = -351.0
  let mut kind : AudioAdenormKind = Dc
  for pair in awf_effect_options(filter, options, ["level", "type"]) {
    let (key, value) = pair
    match key {
      "level" => level = awf_number(filter, key, value, -451.0, -90.0)
      "type" =>
        kind = match value {
          "dc" => Dc
          "ac" => Ac
          "square" => Square
          "pulse" => Pulse
          _ => fail("restricted: adenorm type must be dc, ac, square or pulse")
        }
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  AwfADenorm(level, kind)
}

///|
fn awf_parse_virtualbass(options : String) -> AwfOp raise {
  let filter = "virtualbass"
  let mut cutoff = 250.0
  let mut strength = 3.0
  for pair in awf_effect_options(filter, options, ["cutoff", "strength"]) {
    let (key, value) = pair
    match key {
      "cutoff" => cutoff = awf_number(filter, key, value, 100.0, 500.0)
      "strength" => strength = awf_number(filter, key, value, 0.5, 3.0)
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  AwfVirtualBass(cutoff, strength)
}

///|
fn awf_parse_compensationdelay(options : String) -> AwfOp raise {
  let filter = "compensationdelay"
  let mut mm = 0
  let mut cm = 0
  let mut m = 0
  let mut dry = 0.0
  let mut wet = 1.0
  let mut temp = 20
  for
    pair in awf_effect_options(filter, options, [
      "mm", "cm", "m", "dry", "wet", "temp",
    ]) {
    let (key, value) = pair
    match key {
      "mm" => mm = awf_filter_integer(filter, key, value, 0, 10)
      "cm" => cm = awf_filter_integer(filter, key, value, 0, 100)
      "m" => m = awf_filter_integer(filter, key, value, 0, 100)
      "dry" => dry = awf_gain(value)
      "wet" => wet = awf_gain(value)
      "temp" => temp = awf_filter_integer(filter, key, value, -50, 50)
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  AwfCompensationDelay(mm, cm, m, dry, wet, temp)
}

///|
fn awf_parse_acrusher(options : String) -> AwfOp raise {
  let filter = "acrusher"
  let mut level_in = 1.0
  let mut level_out = 1.0
  let mut bits = 8.0
  let mut mix = 0.5
  let mut mode : AudioCrusherMode = Linear
  let mut dc = 1.0
  let mut aa = 0.5
  let mut reduction = 1.0
  let mut lfo = false
  let mut lforange = 20.0
  let mut lforate = 0.3
  for
    pair in awf_effect_options(filter, options, [
      "level_in", "level_out", "bits", "mix", "mode", "dc", "aa", "samples", "lfo",
      "lforange", "lforate",
    ]) {
    let (key, value) = pair
    match key {
      "level_in" =>
        level_in = awf_number(filter, key, value, 0.015625, 64.0)
      "level_out" =>
        level_out = awf_number(filter, key, value, 0.015625, 64.0)
      "bits" => bits = awf_number(filter, key, value, 1.0, 64.0)
      "mix" => mix = awf_number(filter, key, value, 0.0, 1.0)
      "mode" =>
        mode = match value {
          "lin" => Linear
          "log" => Logarithmic
          _ => fail("restricted: acrusher mode must be lin or log")
        }
      "dc" => dc = awf_number(filter, key, value, 0.25, 4.0)
      "aa" => aa = awf_number(filter, key, value, 0.0, 1.0)
      "samples" => reduction = awf_number(filter, key, value, 1.0, 250.0)
      "lfo" => lfo = awf_effect_flag(filter, key, value)
      "lforange" => lforange = awf_number(filter, key, value, 1.0, 250.0)
      "lforate" => lforate = awf_number(filter, key, value, 0.01, 200.0)
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  AwfACrusher(
    level_in,
    level_out,
    bits,
    mix,
    mode,
    dc,
    aa,
    reduction,
    lfo,
    lforange,
    lforate,
  )
}

///|
fn awf_parse_atilt(options : String) -> AwfOp raise {
  let filter = "atilt"
  let mut freq = 10000.0
  let mut slope = 0.0
  let mut width = 1000.0
  let mut order = 5
  let mut level = 1.0
  for
    pair in awf_effect_options(filter, options, [
      "freq", "slope", "width", "order", "level",
    ]) {
    let (key, value) = pair
    match key {
      "freq" => freq = awf_number(filter, key, value, 20.0, 192000.0)
      "slope" => slope = awf_number(filter, key, value, -1.0, 1.0)
      "width" => width = awf_number(filter, key, value, 100.0, 10000.0)
      "order" => order = awf_filter_integer(filter, key, value, 2, 30)
      "level" => level = awf_number(filter, key, value, 0.0, 4.0)
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  AwfATilt(freq, slope, width, order, level)
}

///|
fn awf_parse_aemphasis(options : String) -> AwfOp raise {
  let filter = "aemphasis"
  let mut level_in = 1.0
  let mut level_out = 1.0
  let mut production = false
  let mut kind : AudioEmphasisType = Cd
  for
    pair in awf_effect_options(filter, options, [
      "level_in", "level_out", "mode", "type",
    ]) {
    let (key, value) = pair
    match key {
      "level_in" => level_in = awf_number(filter, key, value, 0.0, 64.0)
      "level_out" => level_out = awf_number(filter, key, value, 0.0, 64.0)
      "mode" =>
        production = match value {
          "reproduction" | "0" => false
          "production" | "1" => true
          _ =>
            fail("restricted: aemphasis mode must be reproduction or production")
        }
      "type" =>
        kind = match value {
          "col" | "Columbia" | "0" => Columbia
          "emi" | "EMI" | "1" => Emi
          "bsi" | "BSI (78RPM)" | "2" => Bsi78
          "riaa" | "RIAA" | "3" => Riaa
          "cd" | "Compact Disc (CD)" | "4" => Cd
          "50fm" | "50µs (FM)" | "5" => Fm50
          "75fm" | "75µs (FM)" | "6" => Fm75
          "50kf" | "50µs (FM-KF)" | "7" => FmKF50
          "75kf" | "75µs (FM-KF)" | "8" => FmKF75
          _ => fail("restricted: unsupported aemphasis type \{value}")
        }
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  AwfAEmphasis(level_in, level_out, production, kind)
}

///|
fn awf_parse_adecorrelate(options : String) -> AwfOp raise {
  let filter = "adecorrelate"
  let mut stages = 6
  let mut seed : Int64 = -1L
  for pair in awf_effect_options(filter, options, ["stages", "seed"]) {
    let (key, value) = pair
    match key {
      "stages" => stages = awf_filter_integer(filter, key, value, 1, 16)
      "seed" =>
        seed = @string.parse_int64(value) catch {
          _ => fail("restricted: \{filter} \{key} expects an integer, got \{value}")
        }
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  AwfADecorrelate(stages, seed)
}

///|
fn awf_parse_asupercut(name : String, options : String) -> AwfOp raise {
  let kind : AudioSuperCutKind = match name {
    "asupercut" => SuperCut
    "asubcut" => SubCut
    "asuperpass" => SuperPass
    _ => SuperStop
  }
  let defaults : (Double, Int, Double, Double) = match name {
    "asupercut" => (20000.0, 10, 1.0, 1.0)
    "asubcut" => (20.0, 10, 1.0, 1.0)
    _ => (1000.0, 4, 1.0, 1.0)
  }
  let cutoff_range : (Double, Double) = match name {
    "asupercut" => (20000.0, 192000.0)
    "asubcut" => (2.0, 200.0)
    _ => (2.0, 999999.0)
  }
  let order_range : (Int, Int) = match name {
    "asupercut" | "asubcut" => (3, 20)
    _ => (4, 20)
  }
  let level_range : (Double, Double) = match name {
    "asupercut" | "asubcut" => (0.0, 1.0)
    _ => (0.0, 2.0)
  }
  let mut cutoff = defaults.0
  let mut order = defaults.1
  let mut level = defaults.2
  let mut qfactor = defaults.3
  for
    pair in awf_effect_options(name, options, [
      "cutoff", "order", "level", "qfactor",
    ]) {
    let (key, value) = pair
    match key {
      "cutoff" | "centerf" =>
        cutoff = awf_number(name, key, value, cutoff_range.0, cutoff_range.1)
      "order" =>
        order = awf_filter_integer(name, key, value, order_range.0, order_range.1)
      "level" => level = awf_number(name, key, value, level_range.0, level_range.1)
      "qfactor" => qfactor = awf_number(name, key, value, 0.01, 100.0)
      _ => fail("restricted: unsupported \{name} option \{key}")
    }
  }
  AwfASuperCut(kind, cutoff, order, level, qfactor)
}

///|
fn awf_parse_apulsator(options : String) -> AwfOp raise {
  let filter = "apulsator"
  let mut level_in = 1.0
  let mut level_out = 1.0
  let mut mode : AudioPulsatorMode = Sine
  let mut amount = 1.0
  let mut offset_l = 0.0
  let mut offset_r = 0.5
  let mut width = 1.0
  let mut timing : AudioPulsatorTiming = Hz
  let mut bpm = 120.0
  let mut ms = 500
  let mut hz = 2.0
  let keys = [
    "level_in", "level_out", "mode", "amount", "offset_l", "offset_r", "width",
    "timing", "bpm", "ms", "hz",
  ]
  for pair in awf_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "level_in" =>
        level_in = awf_number(filter, key, value, 0.015625, 64.0)
      "level_out" =>
        level_out = awf_number(filter, key, value, 0.015625, 64.0)
      "mode" =>
        mode = match value {
          "sine" | "0" => Sine
          "triangle" | "1" => Triangle
          "square" | "2" => Square
          "sawup" | "3" => SawUp
          "sawdown" | "4" => SawDown
          _ => fail("restricted: unsupported apulsator mode \{value}")
        }
      "amount" => amount = awf_number(filter, key, value, 0.0, 1.0)
      "offset_l" => offset_l = awf_number(filter, key, value, 0.0, 1.0)
      "offset_r" => offset_r = awf_number(filter, key, value, 0.0, 1.0)
      "width" => width = awf_number(filter, key, value, 0.0, 2.0)
      "timing" =>
        timing = match value {
          "bpm" | "0" => Bpm
          "ms" | "1" => Ms
          "hz" | "2" => Hz
          _ => fail("restricted: unsupported apulsator timing \{value}")
        }
      "bpm" => bpm = awf_number(filter, key, value, 30.0, 300.0)
      "ms" => {
        let parsed = awf_number(filter, key, value, 10.0, 2000.0)
        // FFmpeg's AVOption parser range-checks the double and then stores
        // the integer with lrint (round half to even).
        let rounded = parsed.round()
        let nearest = rounded.to_int()
        ms = if nearest % 2 != 0 && parsed == rounded - 0.5 {
          nearest - 1
        } else {
          nearest
        }
      }
      "hz" => hz = awf_number(filter, key, value, 0.01, 100.0)
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  let freq = match timing {
    Bpm => bpm / 60.0
    Ms => 1000.0 / ms.to_double()
    Hz => hz
  }
  AwfAPulsator(
    level_in, level_out, mode, amount, offset_l, offset_r, width, Hz, freq,
  )
}

///|
fn awf_parse_asubboost(options : String) -> AwfOp raise {
  let filter = "asubboost"
  let mut dry = 1.0
  let mut wet = 1.0
  let mut boost = 2.0
  let mut decay = 0.0
  let mut feedback = 0.9
  let mut cutoff = 100.0
  let mut slope = 0.5
  let mut delay = 20.0
  let keys = [
    "dry", "wet", "boost", "decay", "feedback", "cutoff", "slope", "delay",
    "channels",
  ]
  for pair in awf_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "dry" => dry = awf_number(filter, key, value, 0.0, 1.0)
      "wet" => wet = awf_number(filter, key, value, 0.0, 1.0)
      "boost" => boost = awf_number(filter, key, value, 1.0, 12.0)
      "decay" => decay = awf_number(filter, key, value, 0.0, 1.0)
      "feedback" => feedback = awf_number(filter, key, value, 0.0, 1.0)
      "cutoff" => cutoff = awf_number(filter, key, value, 50.0, 900.0)
      "slope" => slope = awf_number(filter, key, value, 0.0001, 1.0)
      "delay" => delay = awf_number(filter, key, value, 1.0, 100.0)
      "channels" => {
        guard value == "all" else {
          fail("restricted: unsupported asubboost channels \{value}")
        }
      }
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  AwfASubBoost(dry, wet, boost, decay, feedback, cutoff, slope, delay)
}

///|
fn awf_parse_aexciter(options : String) -> AwfOp raise {
  let filter = "aexciter"
  let mut level_in = 1.0
  let mut level_out = 1.0
  let mut amount = 1.0
  let mut drive = 8.5
  let mut blend = 0.0
  let mut freq = 7500.0
  let mut ceil = 9999.0
  let mut listen = false
  for
    pair in awf_effect_options(filter, options, [
      "level_in", "level_out", "amount", "drive", "blend", "freq", "ceil",
      "listen",
    ]) {
    let (key, value) = pair
    match key {
      "level_in" => level_in = awf_number(filter, key, value, 0.0, 64.0)
      "level_out" => level_out = awf_number(filter, key, value, 0.0, 64.0)
      "amount" => amount = awf_number(filter, key, value, 0.0, 64.0)
      "drive" => drive = awf_number(filter, key, value, 0.1, 10.0)
      "blend" => blend = awf_number(filter, key, value, -10.0, 10.0)
      "freq" => freq = awf_number(filter, key, value, 2000.0, 12000.0)
      "ceil" => ceil = awf_number(filter, key, value, 9999.0, 20000.0)
      "listen" => listen = awf_effect_flag(filter, key, value)
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  AwfAExciter(
    level_in, level_out, amount, drive, blend, freq, ceil, listen,
  )
}

///|
fn awf_parse_afreqshift(name : String, options : String) -> AwfOp raise {
  let phase_only = name == "aphaseshift"
  let shift_range : (Double, Double) = if phase_only {
    (-1.0, 1.0)
  } else {
    (-2147483647.0, 2147483647.0)
  }
  let mut shift = 0.0
  let mut level = 1.0
  let mut order = 8
  for pair in awf_effect_options(name, options, ["shift", "level", "order"]) {
    let (key, value) = pair
    match key {
      "shift" =>
        shift = awf_number(name, key, value, shift_range.0, shift_range.1)
      "level" => level = awf_number(name, key, value, 0.0, 1.0)
      "order" => order = awf_filter_integer(name, key, value, 1, 16)
      _ => fail("restricted: unsupported \{name} option \{key}")
    }
  }
  AwfAFreqShift(shift, level, order, phase_only)
}

///|
fn awf_parse_adynamicsmooth(options : String) -> AwfOp raise {
  let filter = "adynamicsmooth"
  let mut sensitivity = 2.0
  let mut basefreq = 22050.0
  for
    pair in awf_effect_options(filter, options, [
      "sensitivity", "basefreq",
    ]) {
    let (key, value) = pair
    match key {
      "sensitivity" =>
        sensitivity = awf_number(filter, key, value, 0.0, 1000000.0)
      "basefreq" => basefreq = awf_number(filter, key, value, 2.0, 1000000.0)
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  AwfADynamicsSmooth(sensitivity, basefreq)
}

///|
fn awf_parse_adynamicequalizer(options : String) -> AwfOp raise {
  let filter = "adynamicequalizer"
  let mut threshold = 0.0
  let mut dfrequency = 1000.0
  let mut dqfactor = 1.0
  let mut tfrequency = 1000.0
  let mut tqfactor = 1.0
  let mut attack = 20.0
  let mut release = 200.0
  let mut ratio = 1.0
  let mut makeup = 0.0
  let mut range = 50.0
  let mut mode : AudioDynEqMode = CutBelow
  let mut dftype = 0
  let mut tftype = 0
  let mut detection : AudioDynEqDetection = Off
  let mut precision : AudioBiquadPrecision? = None
  let keys = [
    "threshold", "dfrequency", "dqfactor", "tfrequency", "tqfactor", "attack",
    "release", "ratio", "makeup", "range", "mode", "dftype", "tftype", "auto",
    "precision",
  ]
  for pair in awf_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "threshold" => threshold = awf_number(filter, key, value, 0.0, 100.0)
      "dfrequency" =>
        dfrequency = awf_number(filter, key, value, 2.0, 1000000.0)
      "dqfactor" => dqfactor = awf_number(filter, key, value, 0.001, 1000.0)
      "tfrequency" =>
        tfrequency = awf_number(filter, key, value, 2.0, 1000000.0)
      "tqfactor" => tqfactor = awf_number(filter, key, value, 0.001, 1000.0)
      "attack" => attack = awf_number(filter, key, value, 0.01, 2000.0)
      "release" => release = awf_number(filter, key, value, 0.01, 2000.0)
      "ratio" => ratio = awf_number(filter, key, value, 0.0, 30.0)
      "makeup" => makeup = awf_number(filter, key, value, 0.0, 1000.0)
      "range" => range = awf_number(filter, key, value, 1.0, 2000.0)
      "mode" =>
        mode = match value {
          "listen" => Listen
          "cutbelow" => CutBelow
          "cutabove" => CutAbove
          "boostbelow" => BoostBelow
          "boostabove" => BoostAbove
          _ => fail("restricted: unsupported adynamicequalizer mode \{value}")
        }
      "dftype" =>
        dftype = match value {
          "bandpass" => 0
          "lowpass" => 1
          "highpass" => 2
          "peak" => 3
          _ => fail("restricted: unsupported adynamicequalizer dftype \{value}")
        }
      "tftype" =>
        tftype = match value {
          "bell" => 0
          "lowshelf" => 1
          "highshelf" => 2
          _ => fail("restricted: unsupported adynamicequalizer tftype \{value}")
        }
      "auto" =>
        detection = match value {
          "disabled" => Disabled
          "off" => Off
          "on" => On
          "adaptive" => Adaptive
          _ => fail("restricted: unsupported adynamicequalizer auto \{value}")
        }
      "precision" =>
        precision = match value {
          "auto" => None
          "float" => Some(Float)
          "double" => Some(Double)
          _ =>
            fail("restricted: unsupported adynamicequalizer precision \{value}")
        }
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  let settings : AwfDynEqOptions = {
    threshold,
    dfrequency,
    dqfactor,
    tfrequency,
    tqfactor,
    attack,
    release,
    ratio,
    makeup,
    range,
    mode,
    dftype,
    tftype,
    detection,
    precision,
  }
  AwfADynEq(settings)
}

///|
fn awf_parse_float_list(
  filter : String,
  key : String,
  value : String,
) -> Array[Float] raise {
  let items = value.split("|").map(item => item.to_owned()).collect()
  let parsed : Array[Float] = []
  for item in items {
    parsed.push(
      Float::from_double(
        awf_number(
          filter, key, item, -3.4028234663852886e38, 3.4028234663852886e38,
        ),
      ),
    )
  }
  parsed
}

///|
fn awf_parse_bool(filter : String, value : String) -> Bool raise {
  match value {
    "1" | "true" | "on" | "yes" => true
    "0" | "false" | "off" | "no" => false
    _ => fail("restricted: \{filter} expects 0 or 1")
  }
}

///|
fn awf_parse_wave_shape(filter : String, value : String) -> AudioWaveShape raise {
  match value {
    "t" | "triangular" => Triangular
    "s" | "sinusoidal" => Sinusoidal
    _ => fail("restricted: unsupported \{filter} wave shape \{value}")
  }
}

///|
fn awf_parse_chorus(options : String) -> AwfOp raise {
  let mut in_gain : Float = 0.4
  let mut out_gain : Float = 0.4
  let lists : Array[Array[Float]] = [[], [], [], []]
  let seen = [false, false, false, false]
  for
    pair in awf_effect_options("chorus", options, [
      "in_gain", "out_gain", "delays", "decays", "speeds", "depths",
    ]) {
    let (key, value) = pair
    match key {
      "in_gain" => in_gain = Float::from_double(awf_gain(value))
      "out_gain" => out_gain = Float::from_double(awf_gain(value))
      "delays" | "decays" | "speeds" | "depths" => {
        let index = match key {
          "delays" => 0
          "decays" => 1
          "speeds" => 2
          _ => 3
        }
        lists[index] = awf_parse_float_list("chorus", key, value)
        seen[index] = true
      }
      _ => fail("restricted: unsupported chorus option \{key}")
    }
  }
  guard seen.all(item => item) else {
    fail("restricted: chorus needs delays, decays, speeds and depths")
  }
  let count = lists[0].length()
  guard count >= 1 && lists.all(list => list.length() == count) else {
    fail(
      "restricted: chorus needs the same number of delays, decays, speeds and depths",
    )
  }
  guard lists[2].all(speed => speed > 0.0) else {
    fail("restricted: chorus speeds must be positive")
  }
  let taps : Array[AudioChorusTap] = []
  for i in 0..<count {
    let tap : AudioChorusTap = {
      delay: lists[0][i],
      decay: lists[1][i],
      speed: lists[2][i],
      depth: lists[3][i],
    }
    taps.push(tap)
  }
  AwfChorus(taps, in_gain, out_gain)
}

///|
fn awf_parse_flanger(options : String) -> AwfOp raise {
  let mut delay = 0.0
  let mut depth = 2.0
  let mut regen = 0.0
  let mut width = 71.0
  let mut speed = 0.5
  let mut shape : AudioWaveShape = Sinusoidal
  let mut phase = 25.0
  let mut interp : AudioDelayInterp = Linear
  for
    pair in awf_effect_options("flanger", options, [
      "delay", "depth", "regen", "width", "speed", "shape", "phase", "interp",
    ]) {
    let (key, value) = pair
    match key {
      "delay" => delay = awf_number("flanger", key, value, 0.0, 30.0)
      "depth" => depth = awf_number("flanger", key, value, 0.0, 10.0)
      "regen" => regen = awf_number("flanger", key, value, -95.0, 95.0)
      "width" => width = awf_number("flanger", key, value, 0.0, 100.0)
      "speed" => speed = awf_number("flanger", key, value, 0.1, 10.0)
      "shape" => shape = awf_parse_wave_shape("flanger", value)
      "phase" => phase = awf_number("flanger", key, value, 0.0, 100.0)
      "interp" =>
        interp = match value {
          "linear" => Linear
          "quadratic" => Quadratic
          _ => fail("restricted: unsupported flanger interp \{value}")
        }
      _ => fail("restricted: unsupported flanger option \{key}")
    }
  }
  AwfFlanger(delay, depth, regen, width, speed, shape, phase, interp)
}

///|
fn awf_parse_phaser(options : String) -> AwfOp raise {
  let mut in_gain = 0.4
  let mut out_gain = 0.74
  let mut delay = 3.0
  let mut decay = 0.4
  let mut speed = 0.5
  let mut shape : AudioWaveShape = Triangular
  for
    pair in awf_effect_options("aphaser", options, [
      "in_gain", "out_gain", "delay", "decay", "speed", "type",
    ]) {
    let (key, value) = pair
    match key {
      "in_gain" => in_gain = awf_number("aphaser", key, value, 0.0, 1.0)
      "out_gain" =>
        out_gain = awf_number("aphaser", key, value, 0.0, 1.0e9)
      "delay" => delay = awf_number("aphaser", key, value, 0.0, 5.0)
      "decay" => decay = awf_number("aphaser", key, value, 0.0, 0.99)
      "speed" => speed = awf_number("aphaser", key, value, 0.1, 2.0)
      "type" => shape = awf_parse_wave_shape("aphaser", value)
      _ => fail("restricted: unsupported aphaser option \{key}")
    }
  }
  AwfPhaser(in_gain, out_gain, delay, decay, speed, shape)
}

///|
fn awf_parse_haas(options : String) -> AwfOp raise {
  let levels = [1.0, 1.0, 1.0]
  let mut source : AudioHaasSource = Mid
  let mut middle_phase = false
  let sides : Array[AudioHaasSide] = [
    { delay: 2.05, balance: -1.0, gain: 1.0, inverted: false },
    { delay: 2.12, balance: 1.0, gain: 1.0, inverted: true },
  ]
  for
    pair in awf_effect_options("haas", options, [
      "level_in", "level_out", "side_gain", "middle_source", "middle_phase", "left_delay",
      "left_balance", "left_gain", "left_phase", "right_delay", "right_balance",
      "right_gain", "right_phase",
    ]) {
    let (key, value) = pair
    let side = if key.has_prefix("right_") { 1 } else { 0 }
    let current = sides[side]
    match key {
      "level_in" =>
        levels[0] = awf_number("haas", key, value, 0.015625, 64.0)
      "level_out" =>
        levels[1] = awf_number("haas", key, value, 0.015625, 64.0)
      "side_gain" =>
        levels[2] = awf_number("haas", key, value, 0.015625, 64.0)
      "middle_source" =>
        source = match value {
          "left" => Left
          "right" => Right
          "mid" => Mid
          "side" => Side
          _ => fail("restricted: unsupported haas middle_source \{value}")
        }
      "middle_phase" => middle_phase = awf_parse_bool("haas middle_phase", value)
      "left_delay" | "right_delay" =>
        sides[side] = {
          ..current,
          delay: awf_number("haas", key, value, 0.0, 40.0),
        }
      "left_balance" | "right_balance" =>
        sides[side] = {
          ..current,
          balance: awf_number("haas", key, value, -1.0, 1.0),
        }
      "left_gain" | "right_gain" =>
        sides[side] = {
          ..current,
          gain: awf_number("haas", key, value, 0.015625, 64.0),
        }
      "left_phase" | "right_phase" =>
        sides[side] = {
          ..current,
          inverted: awf_parse_bool("haas " + key, value),
        }
      _ => fail("restricted: unsupported haas option \{key}")
    }
  }
  AwfHaas(
    source,
    sides[0],
    sides[1],
    levels[0],
    levels[1],
    levels[2],
    middle_phase,
  )
}

///|
fn awf_parse_stereo_tools(options : String) -> AwfOp raise {
  let filter = "stereotools"
  let mut mode : AudioStereoMode = LrToLr
  let mut balance_mode_in : AudioBalanceMode = Balance
  let mut balance_mode_out : AudioBalanceMode = Balance
  let mut level_in = 1.0
  let mut level_out = 1.0
  let mut balance_in = 0.0
  let mut balance_out = 0.0
  let mut slev = 1.0
  let mut sbal = 0.0
  let mut mlev = 1.0
  let mut mpan = 0.0
  let mut base = 0.0
  let mut delay = 0.0
  let mut sclevel = 1.0
  let mut phase = 0.0
  let mut softclip = false
  let mut mutel = false
  let mut muter = false
  let mut phasel = false
  let mut phaser = false
  for
    pair in awf_effect_options(filter, options, [
      "level_in", "level_out", "balance_in", "balance_out", "softclip", "mutel",
      "muter", "phasel", "phaser", "mode", "slev", "sbal", "mlev", "mpan", "base",
      "delay", "sclevel", "phase", "bmode_in", "bmode_out",
    ]) {
    let (key, value) = pair
    match key {
      "level_in" =>
        level_in = awf_number(filter, key, value, 0.015625, 64.0)
      "level_out" =>
        level_out = awf_number(filter, key, value, 0.015625, 64.0)
      "slev" => slev = awf_number(filter, key, value, 0.015625, 64.0)
      "mlev" => mlev = awf_number(filter, key, value, 0.015625, 64.0)
      "balance_in" =>
        balance_in = awf_number(filter, key, value, -1.0, 1.0)
      "balance_out" =>
        balance_out = awf_number(filter, key, value, -1.0, 1.0)
      "sbal" => sbal = awf_number(filter, key, value, -1.0, 1.0)
      "mpan" => mpan = awf_number(filter, key, value, -1.0, 1.0)
      "base" => base = awf_number(filter, key, value, -1.0, 1.0)
      "softclip" => softclip = awf_effect_flag(filter, key, value)
      "mutel" => mutel = awf_effect_flag(filter, key, value)
      "muter" => muter = awf_effect_flag(filter, key, value)
      "phasel" => phasel = awf_effect_flag(filter, key, value)
      "phaser" => phaser = awf_effect_flag(filter, key, value)
      "mode" => {
        guard AudioStereoMode::from_name(value) is Some(selected) else {
          fail("restricted: unsupported stereotools mode \{value}")
        }
        mode = selected
      }
      "bmode_in" | "bmode_out" => {
        guard AudioBalanceMode::from_name(value) is Some(selected) else {
          fail("restricted: unsupported stereotools balance mode \{value}")
        }
        if key == "bmode_in" {
          balance_mode_in = selected
        } else {
          balance_mode_out = selected
        }
      }
      "delay" => delay = awf_number(filter, key, value, -20.0, 20.0)
      "sclevel" => sclevel = awf_number(filter, key, value, 1.0, 100.0)
      "phase" => phase = awf_number(filter, key, value, 0.0, 360.0)
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  let settings : AwfStereoToolsOptions = {
    mode,
    balance_mode_in,
    balance_mode_out,
    level_in,
    level_out,
    balance_in,
    balance_out,
    slev,
    sbal,
    mlev,
    mpan,
    base,
    delay,
    sclevel,
    phase,
    softclip,
    mutel,
    muter,
    phasel,
    phaser,
  }
  AwfStereoTools(settings)
}

///|
fn awf_parse_crossfeed(options : String) -> AwfOp raise {
  let filter = "crossfeed"
  let mut strength = 0.2
  let mut range = 0.5
  let mut slope = 0.5
  let mut level_in = 0.9
  let mut level_out = 1.0
  for
    pair in awf_effect_options(filter, options, [
      "strength", "range", "slope", "level_in", "level_out", "block_size",
    ]) {
    let (key, value) = pair
    match key {
      "strength" => strength = awf_number(filter, key, value, 0.0, 1.0)
      "range" => range = awf_number(filter, key, value, 0.0, 1.0)
      "slope" => slope = awf_number(filter, key, value, 0.01, 1.0)
      "level_in" => level_in = awf_gain(value)
      "level_out" => level_out = awf_gain(value)
      "block_size" if value == "0" => ()
      _ => fail("restricted: unsupported \{filter} option \{key}=\{value}")
    }
  }
  AwfCrossfeed(strength, range, slope, level_in, level_out)
}

///|
fn awf_parse_deesser(options : String) -> AwfOp raise {
  let filter = "deesser"
  let mut intensity = 0.0
  let mut max = 0.5
  let mut frequency = 0.5
  let mut mode : AudioDeesserMode = Output
  for pair in awf_effect_options(filter, options, ["i", "m", "f", "s"]) {
    let (key, value) = pair
    match key {
      "i" => intensity = awf_number(filter, key, value, 0.0, 1.0)
      "m" => max = awf_number(filter, key, value, 0.0, 1.0)
      "f" => frequency = awf_number(filter, key, value, 0.0, 1.0)
      "s" => {
        guard AudioDeesserMode::from_name(value) is Some(selected) else {
          fail("restricted: unsupported deesser mode \{value}")
        }
        mode = selected
      }
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  AwfDeesser(intensity, max, frequency, mode)
}

///|
fn awf_parse_op(filter : String, rate : Int32) -> AwfOp raise {
  let (name, options) = match filter.find("=") {
    Some(at) => (filter[:at].to_owned(), filter[at + 1:].to_owned())
    None => (filter, "")
  }
  match name {
    "atrim" => awf_parse_trim(options, rate)
    "adelay" => awf_parse_delay(options, rate)
    "apad" => awf_parse_padding(options, rate)
    "areverse" => {
      guard options == "" else { fail("restricted: areverse takes no options") }
      AwfReverse
    }
    "aloop" => awf_parse_loop(options)
    "afade" => awf_parse_fade(options, rate)
    "aecho" => awf_parse_echo(options)
    "dcshift" => awf_parse_dcshift(options)
    "lowpass" | "highpass" | "equalizer" | "bass" | "treble" |
    "lowshelf" | "highshelf" | "tiltshelf" | "biquad" | "bandpass" |
    "allpass" | "bandreject" => awf_parse_biquad(name, options)
    "asoftclip" => awf_parse_softclip(options)
    "tremolo" | "vibrato" => {
      let mut frequency = 5.0
      let mut depth = 0.5
      for pair in awf_effect_options(name, options, ["f", "d"]) {
        let (key, value) = pair
        match key {
          "f" => frequency = awf_number(name, key, value, 0.1, 20000.0)
          "d" => depth = awf_number(name, key, value, 0.0, 1.0)
          _ => fail("restricted: unsupported \{name} option \{key}")
        }
      }
      if name == "tremolo" {
        AwfTremolo(frequency, depth)
      } else {
        AwfVibrato(frequency, depth)
      }
    }
    "extrastereo" => {
      let mut multiplier : Float = 2.5
      let mut clip = true
      for pair in awf_effect_options("extrastereo", options, ["m", "c"]) {
        let (key, value) = pair
        match key {
          "m" =>
            multiplier = Float::from_double(
              awf_number("extrastereo", key, value, -10.0, 10.0),
            )
          "c" =>
            clip = match value {
              "1" | "true" | "on" | "yes" => true
              "0" | "false" | "off" | "no" => false
              _ => fail("restricted: extrastereo c expects 0 or 1")
            }
          _ => fail("restricted: unsupported extrastereo option \{key}")
        }
      }
      AwfExtraStereo(multiplier, clip)
    }
    "stereowiden" => {
      let mut delay : Float = 20.0
      let mut feedback : Float = 0.3
      let mut crossfeed : Float = 0.3
      let mut drymix : Float = 0.8
      for
        pair in awf_effect_options("stereowiden", options, [
          "delay", "feedback", "crossfeed", "drymix",
        ]) {
        let (key, value) = pair
        match key {
          "delay" =>
            delay = Float::from_double(
              awf_number("stereowiden", key, value, 1.0, 100.0),
            )
          "feedback" =>
            feedback = Float::from_double(
              awf_number("stereowiden", key, value, 0.0, 0.9),
            )
          "crossfeed" =>
            crossfeed = Float::from_double(
              awf_number("stereowiden", key, value, 0.0, 0.8),
            )
          "drymix" => drymix = Float::from_double(awf_gain(value))
          _ => fail("restricted: unsupported stereowiden option \{key}")
        }
      }
      AwfStereoWiden(delay, feedback, crossfeed, drymix)
    }
    "acompressor" | "agate" | "sidechaincompress" | "sidechaingate" =>
     awf_parse_dynamics(name, options)
   "acrossfade" => awf_parse_acrossfade(options)
   "amultiply" => awf_parse_amultiply(options)
   "amerge" | "join" => awf_parse_merge(name, options)
   "anlms" | "anlmf" => awf_parse_anlms(name, options)
   "aap" => awf_parse_aap(options)
   "arls" => awf_parse_arls(options)
   "asdr" | "asisdr" | "apsnr" => awf_parse_sdr(name, options)
   "axcorrelate" => awf_parse_axcorrelate(options)
   "afir" => awf_parse_afir(options)
   "headphone" => awf_parse_headphone(options)
   "channelsplit" => awf_parse_channelsplit(options)
   "acrossover" => awf_parse_acrossover(options)
   "arnndn" => awf_parse_arnndn(options)
    "alimiter" => awf_parse_limiter(options)
    "silenceremove" => awf_parse_silence(options, rate)
    "compand" => awf_parse_compand(options)
    "mcompand" => awf_parse_mcompand(options)
    "dynaudnorm" => awf_parse_dynaudnorm(options)
    "speechnorm" => awf_parse_speechnorm(options)
    "crystalizer" => awf_parse_crystalizer(options)
    "acontrast" => awf_parse_acontrast(options)
    "adenorm" => awf_parse_adenorm(options)
    "aderivative" => {
      guard options == "" else { fail("restricted: aderivative takes no options") }
      AwfADerivative
    }
    "aintegral" => {
      guard options == "" else { fail("restricted: aintegral takes no options") }
      AwfAIntegral
    }
    "earwax" => {
      guard options == "" else { fail("restricted: earwax takes no options") }
      AwfEarwax
    }
    "virtualbass" => awf_parse_virtualbass(options)
    "compensationdelay" => awf_parse_compensationdelay(options)
    "acrusher" => awf_parse_acrusher(options)
    "atilt" => awf_parse_atilt(options)
    "aemphasis" => awf_parse_aemphasis(options)
    "adecorrelate" => awf_parse_adecorrelate(options)
    "asupercut" | "asubcut" | "asuperpass" | "asuperstop" =>
      awf_parse_asupercut(name, options)
    "apulsator" => awf_parse_apulsator(options)
    "asubboost" => awf_parse_asubboost(options)
    "aexciter" => awf_parse_aexciter(options)
    "afreqshift" | "aphaseshift" => awf_parse_afreqshift(name, options)
    "adynamicsmooth" => awf_parse_adynamicsmooth(options)
    "adynamicequalizer" => awf_parse_adynamicequalizer(options)
    "chorus" => awf_parse_chorus(options)
    "flanger" => awf_parse_flanger(options)
    "aphaser" => awf_parse_phaser(options)
    "haas" => awf_parse_haas(options)
    "stereotools" => awf_parse_stereo_tools(options)
    "crossfeed" => awf_parse_crossfeed(options)
    "deesser" => awf_parse_deesser(options)
    "afwtdn" => awf_parse_afwtdn(options)
    "anlmdn" => awf_parse_anlmdn(options)
    "anequalizer" => awf_parse_anequalizer(options)
    "aiir" => awf_parse_aiir(options)
    "hdcd" => awf_parse_hdcd(options)
    "pan" => awf_parse_pan(options)
    "channelmap" => awf_parse_channelmap(options)
    "adrc" => awf_parse_adrc(options)
    "apsyclip" => awf_parse_apsyclip(options)
    "superequalizer" => awf_parse_superequalizer(options)
    "dialoguenhance" => awf_parse_dialoguenhance(options)
    "adeclick" | "adeclip" => awf_parse_adeclick(name, options)
    "afftdn" => awf_parse_afftdn(options)
    "afftfilt" => awf_parse_afftfilt(options)
    "firequalizer" => awf_parse_firequalizer(options)
    "surround" => awf_parse_surround(options)
    "aeval" => awf_parse_aeval(options)
    "atempo" => awf_parse_tempo(options)
   "asetnsamples" => awf_parse_set_samples(options)
   "asetrate" => awf_parse_set_rate(options)
   "aresample" => awf_parse_resample(options)
   "aformat" => awf_parse_aformat(options)
   "loudnorm" => awf_parse_loudnorm(options)
    "volumedetect" => awf_parse_volumedetect(options)
    "drmeter" => awf_parse_drmeter(options)
    "replaygain" => awf_parse_replaygain(options)
    "ashowinfo" => awf_parse_ashowinfo(options)
    "astats" => awf_parse_astats(options)
    "aspectralstats" => awf_parse_aspectralstats(options)
    "silencedetect" => awf_parse_silencedetect(options)
    "volume" => awf_parse_volume(options)
    "anull" | "acopy" => {
      guard options == "" else { fail("restricted: \{name} takes no options") }
      AwfNull
    }
    _ => fail("restricted: unsupported audio filter \{name}")
  }
}

///|
fn awf_parse_chain(value : String, rate : Int32) -> Array[AwfOp] raise {
  let ops = []
  for filter in awf_split_chain(value) {
    ops.push(awf_parse_op(filter, rate))
  }
  for i in 0..<ops.length() {
    if awf_is_multi_output(ops[i]) && i + 1 < ops.length() {
      fail(
        "restricted: channelsplit and acrossover have several outputs and must be the last filter",
      )
    }
  }
  ops
}

///|
fn awf_apply(
  samples : Array[Array[Double]],
  ops : Array[AwfOp],
  rate_in : Int32,
  bits : Int32,
  sidechains : Array[AwfSidechain],
) -> (Int32, Array[(String, Array[Array[Double]])], Array[Json]) raise {
  let mut current = samples
  let mut channel_mask = awf_default_mask(current.length())
  let mut domain = awf_format_from_bits(bits)
  let mut auto_precision : AudioBiquadPrecision = if bits <= 16 { Int16 } else { Int32 }
  let mut rate = rate_in
  let analysis : Array[Json] = []
  let mut multi_outputs : Array[(String, Array[Array[Double]])]? = None
  for op in ops {
    match op {
      AwfNull => ()
      AwfVolume(gain, precision) => {
        match precision {
          AwfVolumeFixed => {
            let target = match domain {
              AwfU8 => AwfU8
              AwfS16 => AwfS16
              AwfS32 => AwfS32
              AwfFloat | AwfDouble => AwfS16
            }
            let converted = awf_convert_format(current, domain, target)
            let volume_format : AudioVolumeFormat = match target {
              AwfU8 => UInt8
              AwfS16 => Int16
              AwfS32 => Int32
              AwfFloat | AwfDouble => Int16
            }
            audio_volume_fixed(converted, gain, volume_format)
            current = converted
            domain = target
            auto_precision = match target {
              AwfS32 => Int32
              _ => Int16
            }
          }
          AwfVolumeFloat => {
            audio_volume(current, gain)
            domain = AwfFloat
            auto_precision = Float
          }
          AwfVolumeDouble => {
            audio_volume_double(current, gain)
            domain = AwfFloat
            auto_precision = Double
          }
        }
      }
      AwfTrim(start_opt, end_opt) => {
        let start = match start_opt {
          Some(value) => value
          None => 0L
        }
        let end = match end_opt {
          Some(AwfEndAt(value)) => Some(value)
          Some(AwfDuration(count)) =>
            Some((start + count).min(0x7fffffffffffffffL))
          None => None
        }
        current = require(audio_trim(current, start~, end?))
      }
      AwfDelay(amounts, repeat_last) => {
        current = require(audio_delay(current, amounts, repeat_last~))
      }
      AwfPad(amount, minimum) => {
        let padding = if minimum {
          MinimumSamples(amount)
        } else {
          AddSamples(amount)
        }
        current = require(audio_pad(current, padding))
      }
      AwfReverse => current = require(audio_reverse(current))
      AwfLoop(count, size, start) => {
        current = require(audio_loop(current, count~, size~, start~))
      }
      AwfFade(
        direction,
        start0,
        duration0,
        start_time,
        duration_time,
        curve,
        silence,
        unity,
      ) => {
        let start = match start_time {
          Some(time) if time != 0L => time
          _ => start0
        }
        let duration = match duration_time {
          Some(time) if time != 0L => time
          _ => duration0
        }
        guard start >= 0L &&
          duration > 0L &&
          start <= 0x7fffffffL &&
          duration <= 0x7fffffffL else {
          fail("restricted: fade start and duration must fit in 32 bits")
        }
        let output = current.map(plane => plane.copy())
        ignore(
          require(
            audio_fade_curve(
              output,
              direction,
              start=start.to_int(),
              duration=duration.to_int(),
              curve~,
              silence~,
              unity~,
            ),
          ),
        )
        match domain {
          AwfU8 | AwfS16 | AwfS32 => {
            let scale = if domain is AwfS32 { 2147483648.0 } else { 32768.0 }
            for plane in output {
              for i in 0..<plane.length() {
                let value = plane[i] * scale
                plane[i] = (if value >= 0.0 {
                  value.floor()
                } else {
                  value.ceil()
                }) /
                scale
              }
            }
          }
          AwfFloat => {
            for plane in output {
              for i in 0..<plane.length() {
                plane[i] = Float::from_double(plane[i]).to_double()
              }
            }
          }
          AwfDouble => ()
        }
        current = output
      }
      AwfDcShift(shift, limiter_gain) => {
        current = require(audio_dcshift(current, shift~, limiter_gain~))
        domain = AwfS32
        auto_precision = Int32
      }
      AwfSoftClip(curve, threshold, output, param, oversample) => {
        let double_precision = (domain is AwfFloat || domain is AwfDouble) &&
          auto_precision is Double
        current = require(
          audio_softclip(
            current,
            curve,
            sample_rate=rate,
            threshold~,
            output~,
            param~,
            oversample~,
            double_precision~,
          ),
        )
        domain = AwfFloat
        auto_precision = if double_precision { Double } else { Float }
      }
      AwfTremolo(frequency, depth) => {
        current = require(
          audio_tremolo(current, sample_rate=rate, frequency~, depth~),
        )
        domain = AwfFloat
        auto_precision = Double
      }
      AwfVibrato(frequency, depth) => {
        current = require(
          audio_vibrato(current, sample_rate=rate, frequency~, depth~),
        )
        domain = AwfFloat
        auto_precision = Double
      }
      AwfExtraStereo(multiplier, clip) => {
        current = require(audio_extra_stereo(current, multiplier~, clip~))
        domain = AwfFloat
        auto_precision = Float
      }
      AwfStereoWiden(delay, feedback, crossfeed, drymix) => {
        current = require(
          audio_stereo_widen(
            current,
            sample_rate=rate,
            delay~,
            feedback~,
            crossfeed~,
            drymix~,
          ),
        )
        domain = AwfFloat
        auto_precision = Float
      }
      AwfEcho(taps, in_gain, out_gain) => {
        current = require(
          audio_echo(current, taps, sample_rate=rate, in_gain~, out_gain~),
        )
        domain = AwfFloat
      }
      AwfBiquad(
        kind,
        frequency,
        width,
        width_type,
        mix,
        normalize,
        precision,
        transform,
        block_size,
      ) => {
        let chosen = match precision {
          Some(value) => value
          None => auto_precision
        }
        let input = if chosen is Int16 && domain is AwfS32 {
          current.map(plane =>
            plane.map(value => {
              let shifted = awf_biquad_shift_s32(value) >> 16
              shifted.to_double() / 32768.0
            })
          )
        } else {
          current
        }
        current = require(
          audio_biquad_filter(
            input,
            kind,
            sample_rate=rate,
            frequency~,
            width=width,
            width_type~,
            mix~,
            normalize~,
            precision=chosen,
            transform~,
            block_size~,
          ),
        )
        domain = match chosen {
          Int16 => AwfS16
          Int32 => AwfS32
          _ => AwfFloat
        }
        auto_precision = chosen
      }
      AwfDynamics(effect) => {
        current = require(effect.apply(current, sample_rate=rate))
        domain = AwfFloat
        auto_precision = Double
      }
      AwfLimiter(limiter) => {
        current = require(limiter.apply(current, sample_rate=rate))
        domain = AwfFloat
        auto_precision = Double
      }
      AwfSilenceRemove(config) => {
        current = require(config.apply(current))
        domain = AwfFloat
        auto_precision = if auto_precision is Double { Double } else { Float }
      }
      AwfCompand(
        points,
        attacks,
        decays,
        soft_knee,
        gain,
        volume,
        delay,
      ) => {
        current = require(
          audio_compand(
            current,
            points,
            sample_rate=rate,
            attacks=attacks,
            decays=decays,
            soft_knee~,
            gain~,
            volume~,
            delay~,
          ),
        )
        domain = AwfFloat
        auto_precision = Double
      }
      AwfMCompand(bands) => {
        current = require(
          audio_mcompand(current, bands~, sample_rate=rate),
        )
        domain = AwfFloat
        auto_precision = Double
      }
      AwfDynaudnorm(settings) => {
        current = require(
          audio_dynaudnorm(
            current,
            sample_rate=rate,
            frame_length=settings.frame_length,
            gaussian_size=settings.gaussian_size,
            peak=settings.peak,
            max_gain=settings.max_gain,
            target_rms=settings.target_rms,
            coupling=settings.coupling,
            dc_correction=settings.dc_correction,
            alt_boundary=settings.alt_boundary,
            compress=settings.compress,
            threshold=settings.threshold,
            overlap=settings.overlap,
          ),
        )
        domain = AwfFloat
        auto_precision = Double
      }
      AwfSpeechNorm(settings) => {
        let double_precision = auto_precision is Double
        current = require(
          audio_speechnorm(
            current,
            sample_rate=rate,
            peak=settings.peak,
            expansion=settings.expansion,
            compression=settings.compression,
            threshold=settings.threshold,
            raise_amount=settings.raise_amount,
            fall=settings.fall,
            invert=settings.invert,
            link=settings.link,
            rms=settings.rms,
            double_precision~,
          ),
        )
        domain = AwfFloat
        auto_precision = if double_precision { Double } else { Float }
      }
      AwfCrystalizer(mult, clip) => {
        let double_precision = auto_precision is Double
        current = require(
          audio_crystalizer(current, mult~, clip~, double_precision~),
        )
        domain = AwfFloat
        auto_precision = if double_precision { Double } else { Float }
      }
      AwfAContrast(contrast) => {
        let double_precision = auto_precision is Double
        current = require(
          audio_acontrast(current, contrast~, double_precision~),
        )
        domain = AwfFloat
        auto_precision = if double_precision { Double } else { Float }
      }
      AwfADenorm(level, kind) => {
        let double_precision = auto_precision is Double
        current = require(
          audio_adenorm(current, level~, kind~, double_precision~),
        )
        domain = AwfFloat
        auto_precision = if double_precision { Double } else { Float }
      }
      AwfADerivative => {
        let precision : AudioDerivativePrecision = match auto_precision {
          Int16 => DerivativeInt16
          Int32 => DerivativeInt32
          Double => DerivativeDouble
          _ => DerivativeFloat
        }
        current = require(audio_aderivative(current, precision~))
      }
      AwfAIntegral => {
        let double_precision = auto_precision is Double
        current = require(audio_aintegral(current, double_precision~))
        domain = AwfFloat
        auto_precision = if double_precision { Double } else { Float }
      }
      AwfEarwax => {
        let input = match domain {
          AwfFloat | AwfDouble =>
            current.map(plane =>
              plane.map(value =>
                awf_scaled_round(
                  value * 32768.0, -32768L, 32767L,
                ).to_double() /
                32768.0
              )
            )
          AwfS32 =>
            current.map(plane =>
              plane.map(value => {
                let shifted = awf_biquad_shift_s32(value) >> 16
                shifted.to_double() / 32768.0
              })
            )
          _ => current
        }
        current = require(audio_earwax(input))
        domain = AwfS16
        auto_precision = Int16
      }
      AwfVirtualBass(cutoff, strength) => {
        current = require(
          audio_virtualbass(current, cutoff~, strength~, sample_rate=rate),
        )
        domain = AwfFloat
        auto_precision = Double
      }
      AwfCompensationDelay(mm, cm, m, dry, wet, temp) => {
        current = require(
          audio_compensationdelay(
            current,
            mm~,
            cm~,
            m~,
            dry~,
            wet~,
            temp~,
            sample_rate=rate,
          ),
        )
        domain = AwfFloat
        auto_precision = Double
      }
      AwfACrusher(
        level_in,
        level_out,
        bits,
        mix,
        mode,
        dc,
        aa,
        reduction,
        lfo,
        lforange,
        lforate,
      ) => {
        current = require(
          audio_acrusher(
            current,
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
          ),
        )
        domain = AwfFloat
        auto_precision = Double
      }
      AwfATilt(freq, slope, width, order, level) => {
        let double_precision = auto_precision is Double
        current = require(
          audio_atilt(
            current,
            freq~,
            slope~,
            width~,
            order~,
            level~,
            sample_rate=rate,
            double_precision~,
          ),
        )
        domain = AwfFloat
        auto_precision = if double_precision { Double } else { Float }
      }
      AwfAEmphasis(level_in, level_out, production, kind) => {
        current = require(
          audio_aemphasis(
            current,
            level_in~,
            level_out~,
            production~,
            kind~,
            sample_rate=rate,
          ),
        )
        domain = AwfFloat
        auto_precision = Double
      }
      AwfADecorrelate(stages, seed) => {
        let resolved = if seed < 0L {
          0x1234ABCDU
        } else {
          (seed & 0xFFFFFFFFL).to_uint()
        }
        current = require(
          audio_adecorrelate(
            current, stages~, seed=resolved, sample_rate=rate,
          ),
        )
        domain = AwfFloat
        auto_precision = Double
      }
      AwfASuperCut(kind, cutoff, order, level, qfactor) => {
        let double_precision = auto_precision is Double
        current = require(
          audio_asupercut(
            current,
            kind~,
            cutoff~,
            order~,
            level~,
            qfactor~,
            sample_rate=rate,
            double_precision~,
          ),
        )
        domain = AwfFloat
        auto_precision = if double_precision { Double } else { Float }
      }
      AwfAPulsator(
        level_in,
        level_out,
        mode,
        amount,
        offset_l,
        offset_r,
        width,
        timing,
        freq,
      ) => {
        current = require(
          audio_apulsator(
            current,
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
          ),
        )
        domain = AwfFloat
        auto_precision = Double
      }
      AwfASubBoost(dry, wet, boost, decay, feedback, cutoff, slope, delay) => {
        current = require(
          audio_asubboost(
            current,
            dry~,
            wet~,
            boost~,
            decay~,
            feedback~,
            cutoff~,
            slope~,
            delay~,
            channels=0U,
            channel_mask=0xFFFFFFFFU,
            sample_rate=rate,
          ),
        )
        domain = AwfFloat
        auto_precision = Double
      }
      AwfAExciter(
        level_in,
        level_out,
        amount,
        drive,
        blend,
        freq,
        ceil,
        listen,
      ) => {
        current = require(
          audio_aexciter(
            current,
            level_in~,
            level_out~,
            amount~,
            drive~,
            blend~,
            freq~,
            ceil~,
            listen~,
            sample_rate=rate,
          ),
        )
        domain = AwfFloat
        auto_precision = Double
      }
      AwfAFreqShift(shift, level, order, phase_only) => {
        let double_precision = auto_precision is Double
        current = require(
          audio_afreqshift(
            current,
            shift~,
            level~,
            order~,
            phase_only~,
            sample_rate=rate,
            double_precision~,
          ),
        )
        domain = AwfFloat
        auto_precision = if double_precision { Double } else { Float }
      }
      AwfADynamicsSmooth(sensitivity, basefreq) => {
        current = require(
          audio_adynamicsmooth(
            current, sensitivity~, basefreq~, sample_rate=rate,
          ),
        )
        domain = AwfFloat
        auto_precision = Double
      }
      AwfADynEq(settings) => {
        let double_precision = match settings.precision {
          Some(value) => value is Double
          None => auto_precision is Double
        }
        current = require(
          audio_adynamicequalizer(
            current,
            threshold=settings.threshold,
            dfrequency=settings.dfrequency,
            dqfactor=settings.dqfactor,
            tfrequency=settings.tfrequency,
            tqfactor=settings.tqfactor,
            attack=settings.attack,
            release=settings.release,
            ratio=settings.ratio,
            makeup=settings.makeup,
            range=settings.range,
            mode=settings.mode,
            dftype=settings.dftype,
            tftype=settings.tftype,
            detection=settings.detection,
            sample_rate=rate,
            double_precision~,
          ),
        )
        domain = AwfFloat
        auto_precision = if double_precision { Double } else { Float }
      }
      AwfChorus(taps, in_gain, out_gain) => {
        current = require(
          audio_chorus(current, taps, sample_rate=rate, in_gain~, out_gain~),
        )
        domain = AwfFloat
        auto_precision = if auto_precision is Int32 { Int32 } else { Float }
      }
      AwfFlanger(
        delay,
        depth,
        regen,
        width,
        speed,
        shape,
        phase,
        interp,
      ) => {
        current = require(
          audio_flanger(
            current,
            sample_rate=rate,
            delay~,
            depth~,
            regen~,
            width~,
            speed~,
            shape~,
            channel_phase=phase,
            interpolation=interp,
          ),
        )
        domain = AwfFloat
        auto_precision = Double
      }
      AwfPhaser(in_gain, out_gain, delay, decay, speed, shape) => {
        let integer_scale = match domain {
          AwfU8 | AwfS16 => 32768.0
          AwfS32 => 2147483648.0
          AwfFloat | AwfDouble => 0.0
        }
        current = require(
          audio_phaser(
            current,
            sample_rate=rate,
            in_gain~,
            out_gain~,
            delay~,
            decay~,
            speed~,
            shape~,
            integer_scale~,
          ),
        )
        domain = AwfFloat
      }
      AwfHaas(
        source,
        left,
        right,
        level_in,
        level_out,
        side_gain,
        middle_phase,
      ) => {
        current = require(
          audio_haas(
            current,
            sample_rate=rate,
            level_in~,
            level_out~,
            side_gain~,
            middle_source=source,
            middle_phase~,
            left~,
            right~,
          ),
        )
        domain = AwfFloat
        auto_precision = Double
      }
      AwfStereoTools(settings) => {
        current = require(
          audio_stereotools(
            current,
            sample_rate=rate,
            mode=settings.mode,
            level_in=settings.level_in,
            level_out=settings.level_out,
            balance_in=settings.balance_in,
            balance_out=settings.balance_out,
            balance_mode_in=settings.balance_mode_in,
            balance_mode_out=settings.balance_mode_out,
            softclip=settings.softclip,
            mute_left=settings.mutel,
            mute_right=settings.muter,
            phase_left=settings.phasel,
            phase_right=settings.phaser,
            slev=settings.slev,
            sbal=settings.sbal,
            mlev=settings.mlev,
            mpan=settings.mpan,
            base=settings.base,
            delay=settings.delay,
            sclevel=settings.sclevel,
            phase=settings.phase,
          ),
        )
        domain = AwfFloat
        auto_precision = Double
      }
      AwfCrossfeed(strength, range, slope, level_in, level_out) => {
        current = require(
          audio_crossfeed(
            current,
            sample_rate=rate,
            strength~,
            range~,
            slope~,
            level_in~,
            level_out~,
          ),
        )
        domain = AwfFloat
        auto_precision = Double
      }
      AwfDeesser(intensity, max, frequency, mode) => {
        current = require(
          audio_deesser(
            current,
            sample_rate=rate,
            intensity~,
            max~,
            frequency~,
            mode~,
          ),
        )
        domain = AwfFloat
        auto_precision = Double
      }
      AwfAFwtdn(
        sigma,
        levels,
        wavelet,
        percent,
        profile,
        adaptive,
        nb_samples,
        softness,
      ) => {
        current = require(
          audio_afwtdn(
            current,
            sample_rate=rate,
            sigma~,
            levels~,
            wavelet~,
            percent~,
            profile~,
            adaptive~,
            nb_samples~,
            softness~,
          ),
        )
        domain = AwfFloat
        auto_precision = Double
      }
      AwfANlmdn(strength, patch, research, smooth, output) => {
        current = require(
          audio_anlmdn(
            current,
            strength~,
            patch~,
            research~,
            smooth~,
            output~,
            sample_rate=rate,
          ),
        )
        domain = AwfFloat
        auto_precision = Double
      }
      AwfANEqualizer(bands) => {
        current = require(audio_anequalizer(current, bands~, sample_rate=rate))
        domain = AwfFloat
        auto_precision = Double
      }
      AwfAIir(options) => {
        let input = if options.precision is I16 && domain is AwfS32 {
          current.map(plane =>
            plane.map(value => {
              let shifted = awf_biquad_shift_s32(value) >> 16
              shifted.to_double() / 32768.0
            })
          )
        } else {
          current
        }
        current = require(audio_aiir(input, options~))
        domain = match options.precision {
          I32 => AwfS32
          I16 => AwfS16
          _ => AwfFloat
        }
        auto_precision = match options.precision {
          I32 => Int32
          I16 => Int16
          Dbl => Double
          Flt => Float
        }
      }
      AwfHdcd(
        process_stereo,
        cdt_ms,
        force_pe,
        analyze_mode,
        bits_per_sample,
      ) => {
        let input_bits = match domain {
          AwfS16 => 16
          AwfS32 => 32
          _ => fail("restricted: hdcd needs 16-bit or 32-bit integer input")
        }
        current = require(
          audio_hdcd(
            current,
            sample_rate=rate,
            input_bits~,
            process_stereo~,
            cdt_ms~,
            force_pe~,
            analyze_mode~,
            bits_per_sample~,
          ),
        )
        domain = AwfS32
        auto_precision = Int32
      }
      AwfPan(pan) => {
        guard !pan.named || channel_mask != 0U else {
          fail("restricted: pan needs a known input layout for named channels")
        }
        let inputs = current.length()
        let bits = awf_pan_bits(channel_mask)
        let gains = pan.terms.map(terms => {
          let row = Array::make(inputs, 0.0)
          for term in terms {
            let (channel, gain) = term
            let index = if pan.named {
              let mut found = -1
              for i in 0..<bits.length() {
                if bits[i] == channel {
                  found = i
                  break
                }
              }
              found
            } else {
              channel
            }
            if index >= 0 && index < inputs {
              row[index] = gain
            }
          }
          row
        })
        let kind : RematrixDomain = match domain {
          AwfU8 | AwfS16 => Int16
          AwfS32 | AwfFloat | AwfDouble => Float
        }
        current = require(
          audio_pan(
            current,
            gains,
            pan.normalize,
            domain=kind,
            in_mask=channel_mask,
            out_mask=pan.out_mask,
          ),
        )
        channel_mask = pan.out_mask
      }
      AwfChannelMap(map, out_mask) => {
        let in_mask = channel_mask
        match audio_channelmap(current, in_mask~, out_mask~, map~) {
          Ok((mapped, new_mask)) => {
            current = mapped
            channel_mask = new_mask
          }
          Err(error) => fail("restricted: \{error}")
        }
      }
      AwfADrc(transfer, attack, release, channels) => {
        current = require(
          audio_adrc(
            current,
            transfer~,
            attack~,
            release~,
            channels~,
            channel_mask=channel_mask,
            sample_rate=rate,
          ),
        )
        domain = AwfFloat
        auto_precision = Double
      }
      AwfApsyClip(
        level_in,
        level_out,
        clip,
        diff_only,
        adaptive,
        iterations,
        auto_level,
      ) => {
        current = require(
          audio_apsyclip(
            current,
            level_in~,
            level_out~,
            clip~,
            diff_only~,
            adaptive~,
            iterations~,
            auto_level~,
            sample_rate=rate,
          ),
        )
        domain = AwfFloat
        auto_precision = Double
      }
      AwfSuperEqualizer(gains) => {
        current = require(
          audio_superequalizer(current, gains~, sample_rate=rate),
        )
        domain = AwfFloat
        auto_precision = Double
      }
      AwfDialogEnhance(original, enhance, voice) => {
        let single_precision = !(auto_precision is Double)
        current = require(
          audio_dialoguenhance(
            current,
            original~,
            enhance~,
            voice~,
            single_precision~,
            sample_rate=rate,
          ),
        )
        channel_mask = AV_CH_LAYOUT_3POINT0
        domain = AwfFloat
        auto_precision = if single_precision { Float } else { Double }
      }
      AwfADeclick(
        declip,
        window,
        overlap,
        ar,
        threshold,
        burst,
        histogram,
        overlap_mode,
      ) => {
        let result = require(
          audio_declick(
            current,
            declip~,
            window~,
            overlap~,
            ar~,
            threshold~,
            burst~,
            histogram~,
            overlap_mode~,
            sample_rate=rate,
          ),
        )
        current = result.pcm
        domain = AwfFloat
        auto_precision = Double
      }
      AwfFftDn(settings) => {
        let single_precision = !(auto_precision is Double)
        let result = require(
          audio_afftdn(
            current,
            single_precision~,
            noise_reduction=settings.noise_reduction,
            noise_floor=settings.noise_floor,
            noise_type=settings.noise_type,
            band_noise=settings.band_noise,
            residual_floor=settings.residual_floor,
            track_noise=settings.track_noise,
            track_residual=settings.track_residual,
            output_mode=settings.output_mode,
            ratio=settings.ratio,
            gain_smooth=settings.gain_smooth,
            band_multiplier=settings.band_multiplier,
            floor_offset=settings.floor_offset,
            noise_floor_link=settings.noise_floor_link,
            sample_noise_mode=settings.sample_noise_mode,
            sample_rate=rate,
          ),
        )
        current = result.pcm
        domain = AwfFloat
        auto_precision = if single_precision { Float } else { Double }
      }
      AwfFftFilt(real, imag, win_size, win_func, overlap) => {
        current = require(
          audio_afftfilt(
            current,
            real~,
            imag~,
            win_size~,
            win_func~,
            overlap~,
            sample_rate=rate,
          ),
        )
        domain = AwfFloat
        auto_precision = Double
      }
      AwfFireq(settings) => {
        current = require(
          audio_firequalizer(
            current,
            gain=settings.gain,
            gain_entry=settings.gain_entry,
            delay=settings.delay,
            accuracy=settings.accuracy,
            wfunc=settings.wfunc,
            multi=settings.multi,
            scale=settings.scale,
            fft2=settings.fft2,
            min_phase=settings.min_phase,
            channel_mask=channel_mask,
            sample_rate=rate,
          ),
        )
        domain = AwfFloat
        auto_precision = Double
      }
      AwfSurround(options) => {
        current = require(audio_surround(current, options~, sample_rate=rate))
        channel_mask = options.chl_out
        domain = AwfFloat
        auto_precision = Double
      }
      AwfAeval(exprs, channel_layout) => {
        let input_mask = channel_mask
        let (pcm, out_mask) = require(
          audio_aeval(
            current,
            exprs~,
            channel_layout~,
            input_mask~,
            sample_rate=rate,
          ),
        )
        current = pcm
        channel_mask = out_mask
        domain = AwfFloat
        auto_precision = Double
      }
      AwfTempo(tempo) => {
        let format : TempoFormat = match domain {
          AwfU8 => Uint8
          AwfS16 => Int16
          AwfS32 => Int32
          AwfFloat | AwfDouble => Float
        }
        current = require(
          audio_tempo(current, tempo~, format~, sample_rate=rate),
        )
      }
      AwfSetSamples(count, pad) => {
        let length = current[0].length().to_int64()
        let missing = if pad && count > 0L {
          (count - length % count) % count
        } else {
          0L
        }
        if missing > 0L {
          let extra = missing.to_int()
          current = current.map(plane => {
            let extended : Array[Double] = Array::make(plane.length() + extra, 0.0)
            for i in 0..<plane.length() {
              extended[i] = plane[i]
            }
            extended
          })
        }
      }
      AwfSetRate(next) => rate = next
      AwfResample(next) => {
        let target = if next == 0 { rate } else { next }
        if target != rate {
          current = awf_resample_samples(current, rate, target)
          rate = target
          domain = AwfFloat
          auto_precision = Double
        }
      }
      AwfAFormat(options) => {
        let mut next = current
        let mut next_domain = domain
        match options.formats {
          Some(candidates) => {
            let chosen = awf_aformat_pick_format(candidates, next_domain)
            next = awf_convert_format(next, next_domain, chosen.format)
            next_domain = chosen.format
          }
          None => ()
        }
        match options.rates {
          Some(candidates) => {
            let chosen = awf_aformat_pick_rate(candidates, rate)
            if chosen != rate {
              next = awf_resample_samples(next, rate, chosen)
              rate = chosen
              next_domain = AwfFloat
            }
          }
          None => ()
        }
        match options.layout {
          Some(mask_next) => {
            if mask_next != channel_mask {
              let kind : RematrixDomain = match next_domain {
                AwfU8 | AwfS16 => Int16
                AwfS32 => Int32
                AwfFloat | AwfDouble => Float
              }
              next = match
                audio_remap(
                  next,
                  in_mask=channel_mask,
                  out_mask=mask_next,
                  domain=kind,
                  normalize=true,
                ) {
                Ok(value) => value
                Err(error) => fail("restricted: \{error}")
              }
              channel_mask = mask_next
            }
          }
          None => ()
        }
        current = next
        domain = next_domain
        auto_precision = awf_precision_for_format(next_domain)
      }
      AwfLoudnorm(options) => {
        let (out_rate, output) = awf_loudnorm_apply(current, rate, options)
        current = output
        rate = out_rate
        domain = AwfFloat
        auto_precision = Double
      }
      AwfVolumeDetect => {
        let entry : Json = match audio_volumedetect(current) {
          Some(stats) => {
            let histogram : Array[Json] = stats.histogram.map(level => {
              let (db, count) = level
              let row : Json = {
                "db": awf_json_i32(db),
                "count": awf_json_int64(count),
              }
              row
            })
            {
              "filter": "volumedetect",
              "n_samples": awf_json_int64(stats.n_samples),
              "mean_db": awf_json_number(stats.mean_db),
              "max_db": awf_json_number(stats.max_db),
              "histogram": Json::array(histogram),
            }
          }
          None => { "filter": "volumedetect" }
        }
        analysis.push(entry)
      }
      AwfDrMeter(length) => {
        let exact = length * rate.to_double()
        let tc_samples = if exact == (exact / 2.0).floor() * 2.0 + 0.5 {
          let below = exact.floor().to_int()
          if below % 2 == 0 { below } else { below + 1 }
        } else {
          exact.round().to_int()
        }
        let entry : Json = match audio_drmeter(current, tc_samples) {
          None => {
            let empty : Array[Json] = []
            {
              "filter": "drmeter",
              "length": awf_json_number(length),
              "measurable": false,
              "channels": Json::array(empty),
              "overall": null,
            }
          }
          Some(result) => {
            let (channels, overall) = result
            let values : Array[Json] = channels.map(value => awf_json_float32(value))
            {
              "filter": "drmeter",
              "length": awf_json_number(length),
              "measurable": true,
              "channels": Json::array(values),
              "overall": awf_json_float32(overall),
            }
          }
        }
        analysis.push(entry)
      }
      AwfReplayGain => {
        let stereo = if current.length() == 2 {
          current
        } else {
          match
            audio_remap(
              current,
              in_mask=channel_mask,
              out_mask=AV_CH_LAYOUT_STEREO,
              domain=Float,
            ) {
            Ok(value) => value
            Err(error) => fail("restricted: \{error}")
          }
        }
        match audio_replaygain(stereo, rate) {
          Some(result) => {
            let (gain, peak) = result
            let entry : Json = {
              "filter": "replaygain",
              "track_gain_db": awf_json_float32(gain),
              "track_peak": awf_json_float32(peak),
            }
            analysis.push(entry)
          }
          None =>
            fail(
              "restricted: replaygain has no coefficients for \{rate} Hz; resample first",
            )
        }
      }
      AwfAShowInfo => {
        let (format, planar) = awf_ashowinfo_format(domain)
        let mut power = 1
        while power * 2 <= rate / 10 {
          power = power * 2
        }
        let frames = audio_ashowinfo(current, format, planar~, frame_samples=power)
        let layout = av_channel_layout_describe(channel_mask, current.length())
        let frame_jsons : Array[Json] = Array::makei(frames.length(), n => {
          let frame = frames[n]
          let checks : Array[Json] = frame.plane_checksums.map(sum =>
            Json(awf_hex8(sum))
          )
          let row : Json = {
            "n": awf_json_i32(n),
            "pts": awf_json_int64(frame.pts),
            "pts_time": awf_json_number(
              frame.pts.to_double() / rate.to_double(),
            ),
            "nb_samples": awf_json_i32(frame.nb_samples),
            "checksum": awf_hex8(frame.checksum),
            "plane_checksums": Json::array(checks),
          }
          row
        })
        let entry : Json = {
          "filter": "ashowinfo",
          "format": format.name(planar),
          "planar": planar,
          "channels": awf_json_i32(current.length()),
          "chlayout": layout,
          "rate": awf_json_i32(rate),
          "frames": Json::array(frame_jsons),
        }
        analysis.push(entry)
      }
      AwfAStats(settings) => {
        let format = awf_astats_format(domain)
        let lines = audio_astats(
          current,
          format,
          rate,
          length=settings.length,
          measure_perchannel=settings.perchannel,
          measure_overall=settings.overall,
        )
        let json_lines : Array[Json] = lines.map(line => {
          let value : Json = match line.value {
            None => null
            Some(Fixed(v)) => awf_json_number(v)
            Some(Count(n)) => awf_json_int64(n)
            Some(Depth(a, b, c, d)) => {
              let depth : Array[Json] = [
                awf_json_i32(a),
                awf_json_i32(b),
                awf_json_i32(c),
                awf_json_i32(d),
              ]
              Json::array(depth)
            }
          }
          let row : Json = { "text": line.text, "value": value }
          row
        })
        let entry : Json = {
          "filter": "astats",
          "length": awf_json_number(settings.length),
          "lines": Json::array(json_lines),
        }
        analysis.push(entry)
      }
      AwfASpectralStats(settings) => {
        match
          audio_aspectralstats(
            current,
            win_size=settings.win_size,
            win_func=settings.win_func,
            overlap=settings.overlap,
            measure=settings.measure,
            sample_rate=rate,
          ) {
          Ok(frames) => {
            let frame_jsons : Array[Json] = Array::makei(
              frames.length(),
              n => {
                let channels = frames[n]
                let ch_jsons : Array[Json] = channels.map(st => {
                  let row : Json = {
                    "mean": awf_json_float32(st.mean),
                    "variance": awf_json_float32(st.variance),
                    "centroid": awf_json_float32(st.centroid),
                    "spread": awf_json_float32(st.spread),
                    "skewness": awf_json_float32(st.skewness),
                    "kurtosis": awf_json_float32(st.kurtosis),
                    "entropy": awf_json_float32(st.entropy),
                    "flatness": awf_json_float32(st.flatness),
                    "crest": awf_json_float32(st.crest),
                    "flux": awf_json_float32(st.flux),
                    "slope": awf_json_float32(st.slope),
                    "decrease": awf_json_float32(st.decrease),
                    "rolloff": awf_json_float32(st.rolloff),
                  }
                  row
                })
                let row : Json = {
                  "frame": awf_json_i32(n),
                  "channels": Json::array(ch_jsons),
                }
                row
              },
            )
            let entry : Json = {
              "filter": "aspectralstats",
              "win_size": awf_json_i32(settings.win_size),
              "win_func": settings.win_func.name(),
              "overlap": awf_json_float32(settings.overlap),
              "frames": Json::array(frame_jsons),
            }
            analysis.push(entry)
            current = current.map(plane =>
              plane.map(value => Float::from_double(value).to_double())
            )
            domain = AwfFloat
            auto_precision = Double
          }
          Err(error) => fail("restricted: \{error}")
        }
      }
      AwfSilenceDetect(noise, micros, mono) => {
        let minimum_samples = if micros <= 0L {
          0L
        } else {
          (micros * rate.to_int64() + 500000L) / 1000000L
        }
        match
          audio_detect_silence(
            current,
            minimum_samples~,
            noise~,
            per_channel=mono,
          ) {
          Ok(intervals) => {
            let entries : Array[Json] = intervals.map(interval => {
              let channel : Json = match interval.channel {
                Some(index) => awf_json_i32(index)
                None => null
              }
              let start = interval.start_sample
              let end = interval.end_sample
              let row : Json = {
                "channel": channel,
                "start_sample": awf_json_int64(start),
                "end_sample": awf_json_int64(end),
                "start_seconds": awf_json_number(
                  start.to_double() / rate.to_double(),
                ),
                "end_seconds": awf_json_number(
                  end.to_double() / rate.to_double(),
                ),
                "duration_seconds": awf_json_number(
                  (end - start).to_double() / rate.to_double(),
                ),
              }
              row
            })
            let entry : Json = {
              "filter": "silencedetect",
              "noise": awf_json_number(noise),
              "duration_seconds": awf_json_number(
                micros.to_double() / 1000000.0,
              ),
              "mono": mono,
              "intervals": Json::array(entries),
            }
            analysis.push(entry)
          }
          Err(error) => fail("restricted: \{error}")
        }
      }
      AwfSidechainDynamics(effect, detector_gain) => {
        guard sidechains.length() == 1 else {
          fail("restricted: sidechain filters require one sidechain WAV")
        }
        let side = sidechains[0]
        let detector = awf_resample_samples(side.samples, side.rate, rate)
        current = require(
          effect.apply_sidechain(
            current,
            detector,
            sample_rate=rate,
            detector_gain~,
          ),
        )
        domain = AwfFloat
        auto_precision = Double
      }
      AwfAcrossFade(inputs, nb_samples, duration_micros, overlap, curve1, curve2) => {
        let required = inputs - 1
        guard sidechains.length() == required else {
          fail("restricted: acrossfade requires \{required} sidechain input(s)")
        }
        let planes : Array[Array[Array[Double]]] = [current]
        let main_mask = channel_mask
        for side in sidechains {
          let track = awf_resample_samples(side.samples, side.rate, rate)
          guard track.length() == current.length() else {
            fail("restricted: acrossfade inputs need matching channel counts")
          }
          guard side.mask == 0U || main_mask == 0U || side.mask == main_mask else {
            fail("restricted: acrossfade inputs need matching channel layouts")
          }
          planes.push(track)
        }
        let duration = match duration_micros {
          Some(micros) if micros != 0L => {
            guard micros <= 0x7fffffffffffffffL / rate.to_int64() else {
              fail("restricted: acrossfade duration is too large")
            }
            (micros * rate.to_int64() + 500000L) / 1000000L
          }
          _ => nb_samples
        }
        guard duration >= 1L && duration <= 0x7fffffffL else {
          fail("restricted: acrossfade duration must be a positive sample count")
        }
        current = require(
          audio_acrossfade(
            planes,
            duration=duration.to_int(),
            overlap~,
            out_curve=curve1,
            in_curve=curve2,
          ),
        )
      }
      AwfAMultiply => {
        guard sidechains.length() == 1 else {
          fail("restricted: amultiply requires one sidechain WAV")
        }
        let side = sidechains[0]
        let detector = awf_resample_samples(side.samples, side.rate, rate)
        guard detector.length() == current.length() else {
          fail("restricted: amultiply needs matching channel counts")
        }
        let single = !(domain is AwfDouble)
        let main_length = current[0].length()
        let side_length = detector[0].length()
        let length = main_length.min(side_length)
        let main_trimmed = current.map(plane => plane[:length].to_owned())
        let side_trimmed = detector.map(plane => plane[:length].to_owned())
        current = require(
          audio_amultiply(
            main_trimmed,
            side_trimmed,
            single_precision=single,
          ),
        )
        domain = AwfFloat
        auto_precision = if single { Float } else { Double }
      }
      AwfMerge(inputs, mode) => {
        guard sidechains.length() == inputs - 1 else {
          fail("restricted: amerge inputs must match the main file and sidechain files")
        }
        let input_planes : Array[Array[Array[Double]]] = [current]
        let masks : Array[UInt32] = [channel_mask]
        for side in sidechains {
          input_planes.push(awf_resample_samples(side.samples, side.rate, rate))
          masks.push(side.mask)
        }
        let (merged, out_mask) = require(
          audio_merge(input_planes, masks~, layout=mode),
        )
        current = merged
        channel_mask = out_mask
      }
      AwfJoin(inputs, out_mask, map) => {
        guard sidechains.length() == inputs - 1 else {
          fail("restricted: join inputs must match the main file and sidechain files")
        }
        let input_planes : Array[Array[Array[Double]]] = [current]
        let masks : Array[UInt32] = [channel_mask]
        for side in sidechains {
          input_planes.push(awf_resample_samples(side.samples, side.rate, rate))
          masks.push(side.mask)
        }
        let (joined, mask) = require(
          audio_join(input_planes, masks~, out_mask~, map~),
        )
        current = joined
        channel_mask = mask
      }
      AwfAnlms(order, mu, eps, leakage, output, fourth) => {
        guard sidechains.length() == 1 else {
          fail("restricted: anlms and anlmf require one sidechain WAV")
        }
        let side = sidechains[0]
        let desired = awf_resample_samples(side.samples, side.rate, rate)
        let frames = current[0].length()
        guard desired.length() == current.length() &&
          desired.all(plane => plane.length() == frames) else {
          fail(
            "restricted: anlms and anlmf need matching channel counts and lengths",
          )
        }
        current = require(
          audio_anlms(
            current,
            desired,
            order~,
            mu~,
            eps~,
            leakage~,
            output~,
            fourth~,
            double_precision=false,
          ),
        )
        domain = AwfFloat
        auto_precision = Float
      }
      AwfAap(order, projection, mu, delta, output, precision) => {
        guard sidechains.length() == 1 else {
          fail("restricted: aap requires one sidechain WAV")
        }
        let side = sidechains[0]
        let desired = awf_resample_samples(side.samples, side.rate, rate)
        let frames = current[0].length()
        guard desired.length() == current.length() &&
          desired.all(plane => plane.length() == frames) else {
          fail("restricted: aap needs matching channel counts and lengths")
        }
        let double_precision = match precision {
          Some(Double) => true
          Some(Float) => false
          _ => auto_precision is Double
        }
        current = require(
          audio_aap(
            current,
            desired,
            order~,
            projection~,
            mu~,
            delta~,
            output~,
            double_precision~,
          ),
        )
        domain = AwfFloat
        auto_precision = if double_precision { Double } else { Float }
      }
      AwfArls(order, lambda, delta, output, precision) => {
        guard sidechains.length() == 1 else {
          fail("restricted: arls requires one sidechain WAV")
        }
        let side = sidechains[0]
        let desired = awf_resample_samples(side.samples, side.rate, rate)
        let frames = current[0].length()
        guard desired.length() == current.length() &&
          desired.all(plane => plane.length() == frames) else {
          fail("restricted: arls needs matching channel counts and lengths")
        }
        let double_precision = match precision {
          Some(Double) => true
          Some(Float) => false
          _ => auto_precision is Double
        }
        current = require(
          audio_arls(
            current,
            desired,
            order~,
            lambda~,
            delta~,
            output~,
            double_precision~,
          ),
        )
        domain = AwfFloat
        auto_precision = if double_precision { Double } else { Float }
      }
      AwfSdr(measure) => {
        guard sidechains.length() == 1 else {
          fail("restricted: \{awf_sdr_name(measure)} requires one sidechain WAV")
        }
        let side = sidechains[0]
        let other = awf_resample_samples(side.samples, side.rate, rate)
        let single = !(auto_precision is Double)
        let values = audio_sdr(current, other, measure~, single_precision=single)
        let encoded : Array[Json] = values.map(value => awf_json_number(value))
        let entry : Json = {
          "filter": awf_sdr_name(measure),
          "values": Json::array(encoded),
        }
        analysis.push(entry)
      }
      AwfAXCorrelate(size, algo) => {
        guard sidechains.length() == 1 else {
          fail("restricted: axcorrelate requires one sidechain WAV")
        }
        let side = sidechains[0]
        let other = awf_resample_samples(side.samples, side.rate, rate)
        let frames = current[0].length()
        guard other.length() == current.length() &&
          other.all(plane => plane.length() == frames) else {
          fail(
            "restricted: axcorrelate needs matching channel counts and lengths",
          )
        }
        let single = !(auto_precision is Double)
        current = require(
          audio_axcorrelate(
            current,
            other,
            size~,
            algo~,
            single_precision=single,
          ),
        )
        domain = AwfFloat
        auto_precision = if single { Float } else { Double }
      }
      AwfAFir(options) => {
        guard sidechains.length() == 1 else {
          fail("restricted: afir requires one sidechain WAV")
        }
        let side = sidechains[0]
        let main_mask = channel_mask
        let spread = if options.ir_format is AFirInput &&
          side.samples.length() == 1 && current.length() > 1 {
          match
            audio_remap(
              side.samples,
              in_mask=AV_CH_LAYOUT_MONO,
              out_mask=main_mask,
              domain=Float,
            ) {
            Ok(value) => value
            Err(error) => fail("restricted: \{error}")
          }
        } else {
          side.samples
        }
        let ir = awf_resample_samples(spread, side.rate, rate)
        let double_precision = match options.precision {
          Some(Double) => true
          Some(Float) => false
          _ => auto_precision is Double
        }
        current = require(
          audio_afir(
            current,
            ir,
            double_precision~,
            dry_gain=options.dry_gain,
            wet_gain=options.wet_gain,
            length=options.length,
            ir_norm=options.ir_norm,
            ir_link=options.ir_link,
            ir_gain=options.ir_gain,
            ir_format=options.ir_format,
            max_ir_len=options.max_ir_len,
            minp=options.minp,
            maxp=options.maxp,
            sample_rate=rate,
          ),
        )
        domain = AwfFloat
        auto_precision = if double_precision { Double } else { Float }
      }
      AwfHeadphone(options) => {
        let hrirs : Array[Array[Array[Double]]] = []
        for side in sidechains {
          let track = awf_resample_samples(side.samples, side.rate, rate)
          hrirs.push(track)
        }
        let result = require(
          audio_headphone(current, hrirs, options~, channel_mask~),
        )
        current = result.pcm
        channel_mask = AV_CH_LAYOUT_STEREO
        domain = AwfFloat
        auto_precision = Float
      }
      AwfArnndn(mix) => {
        guard sidechains.length() == 1 else {
          fail("restricted: arnndn requires one model sidechain input")
        }
        let model = match sidechains[0].model {
          Some(text) => text
          None => fail("restricted: arnndn requires a model sidechain input")
        }
        if rate != 48000 {
          current = awf_resample_samples(current, rate, 48000)
          rate = 48000
          domain = AwfFloat
          auto_precision = Double
        }
        current = require(
          audio_arnndn(current, model~, mix~, sample_rate=48000),
        )
        domain = AwfFloat
        auto_precision = Float
      }
      AwfChannelSplit(layout, map, output_bits) => {
        let converted = if channel_mask == layout {
          current
        } else {
          let kind : RematrixDomain = match domain {
            AwfU8 | AwfS16 => Int16
            AwfS32 => Int32
            AwfFloat | AwfDouble => Float
          }
          require(
            audio_remap(
              current,
              in_mask=channel_mask,
              out_mask=layout,
              domain=kind,
              normalize=true,
            ),
          )
        }
        let split = require(audio_channelsplit(converted, map~))
        let items : Array[(String, Array[Array[Double]])] = []
        for i in 0..<split.length() {
          items.push((av_channel_name(output_bits[i]), [split[i]]))
        }
        multi_outputs = Some(items)
      }
      AwfACrossover(options) => {
        let precision : AudioBiquadPrecision = match options.precision {
          Some(value) => value
          None => if auto_precision is Double { Double } else { Float }
        }
        let bands = require(
          audio_acrossover(current, options~, precision~, sample_rate=rate),
        )
        let items : Array[(String, Array[Array[Double]])] = []
        for i in 0..<bands.length() {
          items.push((i.to_string(), bands[i]))
        }
        multi_outputs = Some(items)
        domain = AwfFloat
        auto_precision = if precision is Double { Double } else { Float }
      }
    }
  }
  let target = awf_format_from_bits(bits)
  let outputs : Array[(String, Array[Array[Double]])] = match multi_outputs {
    Some(items) =>
      items.map(pair => {
        let (name, planes) = pair
        (name, awf_convert_format(planes, domain, target))
      })
    None => [("", awf_convert_format(current, domain, target))]
  }
  (rate, outputs, analysis)
}

///|
fn awf_biquad_shift_s32(value : Double) -> Int64 {
  let magic = 6755399441055744.0
  ((value * 2147483648.0 + magic) - magic).to_int64()
}

///|
/// Apply a comma-separated audio filter chain to an 8/16/24/32-bit integer
/// PCM WAV file. Supported filters are `volume`, `atrim`, `adelay`, `apad`,
/// `areverse`, `aloop`, `afade`, `aecho`, `dcshift`, `asoftclip`, `tremolo`,
/// `vibrato`, `extrastereo`, `stereowiden`, `lowpass`, `highpass`,
/// `equalizer`, `bass`, `treble`, `lowshelf`, `highshelf`, `tiltshelf`,
/// `bandpass`, `bandreject`, `allpass`, `biquad`, `acompressor`, `agate`,
/// `alimiter`, `silenceremove`, `compand`, `mcompand`, `dynaudnorm`,
/// `speechnorm`, `crystalizer`, `acontrast`, `adenorm`, `aderivative`,
/// `aintegral`, `earwax`, `virtualbass`, `compensationdelay`, `acrusher`,
/// `atilt`, `aemphasis`, `adecorrelate`, `asupercut`, `asubcut`, `asuperpass`,
/// `asuperstop`, `apulsator`, `asubboost`, `aexciter`, `afreqshift`,
/// `aphaseshift`, `adynamicsmooth`, `adynamicequalizer`, `chorus`, `flanger`,
/// `aphaser`, `haas`, `stereotools`, `crossfeed`, `deesser`, `afwtdn`,
/// `anlmdn`, `anequalizer`, `aiir`, `hdcd`, `pan`, `channelmap`, `adrc`,
/// `apsyclip`, `superequalizer`, `dialoguenhance`, `adeclick`/`adeclip`,
/// `afftdn`, `afftfilt`, `firequalizer`, `surround`, `aeval`, `atempo` and
/// `anull`/`acopy`. Returns metadata and a WAV with the input sample rate and
/// depth; channel count may change with filters such as `virtualbass`, `pan`,
/// `channelmap`, `dialoguenhance`, `surround` and `aeval`.
pub fn filter_wav(data : Bytes, filters : String) -> (Json, Bytes) raise {
  filter_wav_with_sidechains(data, filters, [])
}

///|
/// Apply a chain that may end in a multi-output filter. Each return entry
/// carries the output name (`FL`, `0`, ...), empty for a single-output
/// chain, and the encoded WAV bytes.
pub fn filter_wav_multi(
  data : Bytes,
  filters : String,
  sidechains : Array[Bytes],
) -> (Json, Array[(String, Bytes)]) raise {
  let wave = require(@wav.pcm_wav_read(data))
  let bits = wave.bits_per_sample
  let (rate, _input_channels, samples) = awf_read_wav(data)
  let ops = awf_parse_chain(filters, rate)
  let uses_arnndn = ops.any(op => awf_is_arnndn(op))
  let decoded : Array[AwfSidechain] = []
  if uses_arnndn {
    for side in sidechains {
      let text = @utf8.decode(side) catch {
        _ => fail("restricted: arnndn model sidechain is not valid UTF-8")
      }
      decoded.push({ rate: 0, mask: 0U, samples: [], model: Some(text) })
    }
  } else {
    for side in sidechains {
      let (side_rate, side_channels, side_samples) = awf_read_wav(side)
      decoded.push({
        rate: side_rate,
        mask: awf_default_mask(side_channels),
        samples: side_samples,
        model: None,
      })
    }
  }
  awf_check_sidechains(ops, decoded)
  let (out_rate, filtered_outputs, analysis) = awf_apply(
    samples, ops, rate, bits, decoded,
  )
  let multi = filtered_outputs.any(pair => pair.0 != "")
  let channels = if filtered_outputs.is_empty() {
    0
  } else {
    filtered_outputs[0].1.length()
  }
  let frames = if filtered_outputs.is_empty() || channels == 0 {
    0
  } else {
    filtered_outputs[0].1[0].length()
  }
  let encoded : Array[(String, Bytes)] = []
  let names_json : Array[Json] = []
  for pair in filtered_outputs {
    let (name, planes) = pair
    encoded.push((name, awf_write_wav(out_rate, planes.length(), bits, planes)))
    names_json.push(Json::string(name))
  }
  let info : Json = if multi {
    if analysis.is_empty() {
      {
        "format": "wav",
        "sample_rate": out_rate,
        "channels": channels,
        "bits_per_sample": bits,
        "frames": frames,
        "filters": filters,
        "outputs": Json::array(names_json),
      }
    } else {
      {
        "format": "wav",
        "sample_rate": out_rate,
        "channels": channels,
        "bits_per_sample": bits,
        "frames": frames,
        "filters": filters,
        "outputs": Json::array(names_json),
        "analysis": Json::array(analysis),
      }
    }
  } else if analysis.is_empty() {
    {
      "format": "wav",
      "sample_rate": out_rate,
      "channels": channels,
      "bits_per_sample": bits,
      "frames": frames,
      "filters": filters,
    }
  } else {
    {
      "format": "wav",
      "sample_rate": out_rate,
      "channels": channels,
      "bits_per_sample": bits,
      "frames": frames,
      "filters": filters,
      "analysis": Json::array(analysis),
    }
  }
  (info, encoded)
}

///|
/// Apply a chain that may include multi-input filters. Each entry of
/// `sidechains` is an integer PCM WAV supplying the detector, the extra
/// `acrossfade` input or the merge/join input, or the model text for
/// `arnndn`.
pub fn filter_wav_with_sidechains(
  data : Bytes,
  filters : String,
  sidechains : Array[Bytes],
) -> (Json, Bytes) raise {
  let (info, outputs) = filter_wav_multi(data, filters, sidechains)
  guard outputs.length() == 1 && outputs[0].0 == "" else {
    fail(
      "restricted: channelsplit and acrossover write multiple outputs; use filter_wav_multi",
    )
  }
  (info, outputs[0].1)
}
///|
priv struct AwfPanOptions {
  out_mask : UInt32
  terms : Array[Array[(Int, Double)]]
  normalize : Array[Bool]
  named : Bool
}

///|
fn awf_default_mask(channels : Int) -> UInt32 {
  match channels {
    1 => AV_CH_LAYOUT_MONO
    2 => AV_CH_LAYOUT_STEREO
    3 => AV_CH_LAYOUT_2POINT1
    4 => AV_CH_LAYOUT_4POINT0
    5 => AV_CH_LAYOUT_5POINT0_BACK
    6 => AV_CH_LAYOUT_5POINT1_BACK
    7 => AV_CH_LAYOUT_6POINT1
    8 => AV_CH_LAYOUT_7POINT1
    _ => 0U
  }
}

///|
fn awf_parse_afwtdn(options : String) -> AwfOp raise {
  let filter = "afwtdn"
  let mut sigma = 0.0
  let mut levels = 10
  let mut wavelet : AfwtdnWavelet = Sym10
  let mut percent = 85.0
  let mut profile = false
  let mut adaptive = false
  let mut nb_samples = 8192
  let mut softness = 1.0
  let keys = [
    "sigma", "levels", "wavet", "percent", "profile", "adaptive", "samples",
    "softness",
  ]
  for pair in awf_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "sigma" => sigma = awf_number(filter, key, value, 0.0, 1.0)
      "levels" => levels = awf_filter_integer(filter, key, value, 1, 12)
      "wavet" =>
        match AfwtdnWavelet::from_name(value) {
          Some(found) => wavelet = found
          None => fail("restricted: unsupported \{filter} wavet \{value}")
        }
      "percent" => percent = awf_number(filter, key, value, 0.0, 100.0)
      "profile" => profile = awf_effect_flag(filter, key, value)
      "adaptive" => adaptive = awf_effect_flag(filter, key, value)
      "samples" =>
        nb_samples = awf_filter_integer(filter, key, value, 512, 65536)
      "softness" => softness = awf_number(filter, key, value, 0.0, 10.0)
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  AwfAFwtdn(
    sigma, levels, wavelet, percent, profile, adaptive, nb_samples, softness,
  )
}

///|
fn awf_anlmdn_duration(
  filter : String,
  key : String,
  value : String,
  min : Int64,
  max : Int64,
) -> Int64 raise {
  let micros = awf_micros(value)
  guard micros >= min && micros <= max else {
    fail(
      "restricted: \{filter} \{key} must be between \{min} and \{max} microseconds",
    )
  }
  micros
}

///|
fn awf_parse_anlmdn(options : String) -> AwfOp raise {
  let filter = "anlmdn"
  let mut strength = 0.00001
  let mut patch = 2000L
  let mut research = 6000L
  let mut output : AnlmdnOutput = Output
  let mut smooth = 11.0
  let keys = ["strength", "patch", "research", "output", "smooth"]
  for pair in awf_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "strength" | "s" =>
        strength = awf_number(filter, key, value, 0.00001, 10000.0)
      "patch" | "p" =>
        patch = awf_anlmdn_duration(filter, key, value, 1000L, 100000L)
      "research" | "r" =>
        research = awf_anlmdn_duration(filter, key, value, 2000L, 300000L)
      "output" | "o" =>
        output = match value {
          "i" => Input
          "o" => Output
          "n" => Noise
          _ =>
            match awf_filter_integer(filter, key, value, 0, 2) {
              0 => Input
              1 => Output
              _ => Noise
            }
        }
      "smooth" | "m" => smooth = awf_number(filter, key, value, 1.0, 1000.0)
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  AwfANlmdn(strength, patch, research, smooth, output)
}

///|
fn awf_parse_hdcd(options : String) -> AwfOp raise {
  let filter = "hdcd"
  let mut process_stereo = true
  let mut cdt_ms = 2000
  let mut force_pe = false
  let mut analyze_mode : HdcdAnalyzeMode = Off
  let mut bits_per_sample = 16
  let keys = [
    "process_stereo", "cdt_ms", "force_pe", "analyze_mode", "bits_per_sample",
    "disable_autoconvert",
  ]
  for pair in awf_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "process_stereo" => process_stereo = awf_effect_flag(filter, key, value)
      "cdt_ms" => cdt_ms = awf_filter_integer(filter, key, value, 100, 60000)
      "force_pe" => force_pe = awf_effect_flag(filter, key, value)
      "analyze_mode" =>
        analyze_mode = match value {
          "off" | "0" => Off
          "lle" | "1" => Lle
          "pe" | "2" => Pe
          "cdt" | "3" => Cdt
          "tgm" | "4" => Tgm
          _ => fail("restricted: unsupported \{filter} analyze_mode \{value}")
        }
      "bits_per_sample" =>
        bits_per_sample = match value {
          "16" => 16
          "20" => 20
          "24" => 24
          _ => fail("restricted: unsupported \{filter} bits_per_sample \{value}")
        }
      "disable_autoconvert" =>
        ignore(awf_effect_flag(filter, key, value))
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  AwfHdcd(process_stereo, cdt_ms, force_pe, analyze_mode, bits_per_sample)
}

///|
fn awf_parse_aiir(options : String) -> AwfOp raise {
  let filter = "aiir"
  let mut zeros = "1+0i 1-0i"
  let mut poles = "1+0i 1-0i"
  let mut gains = "1|1"
  let mut dry = 1.0
  let mut wet = 1.0
  let mut format : AudioIirFormat = ZPole
  let mut process : AudioIirProcess = Serial
  let mut precision : AudioIirPrecision = Dbl
  let mut normalize = true
  let mut mix = 1.0
  let keys = [
    "zeros", "poles", "gains", "dry", "wet", "format", "process",
    "precision", "normalize", "mix",
  ]
  for pair in awf_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "zeros" | "z" => zeros = value
      "poles" | "p" => poles = value
      "gains" | "k" => gains = value
      "dry" => dry = awf_number(filter, key, value, 0.0, 1.0)
      "wet" => wet = awf_number(filter, key, value, 0.0, 1.0)
      "format" | "f" =>
        format = match value {
          "ll" => LatticeLadder
          "sf" => AnalogTransfer
          "tf" => Transfer
          "zp" => ZPole
          "pr" => PoleRadians
          "pd" => PoleDegrees
          "sp" => SPlane
          "-2" => LatticeLadder
          "-1" => AnalogTransfer
          "0" => Transfer
          "1" => ZPole
          "2" => PoleRadians
          "3" => PoleDegrees
          "4" => SPlane
          _ => fail("restricted: unsupported \{filter} format \{value}")
        }
      "process" | "r" =>
        process = match value {
          "d" => Direct
          "s" => Serial
          "p" => Parallel
          "0" => Direct
          "1" => Serial
          "2" => Parallel
          _ => fail("restricted: unsupported \{filter} process \{value}")
        }
      "precision" | "e" =>
        precision = match value {
          "dbl" => Dbl
          "flt" => Flt
          "i32" => I32
          "i16" => I16
          "0" => Dbl
          "1" => Flt
          "2" => I32
          "3" => I16
          _ => fail("restricted: unsupported \{filter} precision \{value}")
        }
      "normalize" | "n" => normalize = awf_effect_flag(filter, key, value)
      "mix" => mix = awf_number(filter, key, value, 0.0, 1.0)
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  AwfAIir({
    zeros,
    poles,
    gains,
    dry,
    wet,
    format,
    process,
    precision,
    normalize,
    mix,
  })
}

///|
fn awf_aneq_skip_spaces(text : String, from : Int) -> Int {
  let mut at = from
  while at < text.length() && (text[at] == ' ' || text[at] == '\t') {
    at += 1
  }
  at
}

///|
fn awf_aneq_scan_int(text : String, from : Int) -> (Int, Int)? {
  let at = awf_aneq_skip_spaces(text, from)
  let mut sign = 1
  let mut digits = at
  if digits < text.length() && (text[digits] == '-' || text[digits] == '+') {
    if text[digits] == '-' {
      sign = -1
    }
    digits += 1
  }
  let start = digits
  let mut value = 0
  while digits < text.length() && text[digits] >= '0' && text[digits] <= '9' {
    value = value * 10 + (text[digits].to_int() - '0'.to_int())
    digits += 1
  }
  if digits == start {
    return None
  }
  Some((sign * value, digits))
}

///|
fn awf_aneq_scan_double(text : String, from : Int) -> (Double, Int)? {
  let at = awf_aneq_skip_spaces(text, from)
  let mut end = at
  if end < text.length() && (text[end] == '-' || text[end] == '+') {
    end += 1
  }
  let digits_start = end
  while end < text.length() && text[end] >= '0' && text[end] <= '9' {
    end += 1
  }
  let mut digits = end > digits_start
  if end < text.length() && text[end] == '.' {
    end += 1
    let dot_start = end
    while end < text.length() && text[end] >= '0' && text[end] <= '9' {
      end += 1
    }
    digits = digits || end > dot_start
  }
  if !digits {
    return None
  }
  let mut number_end = end
  if end < text.length() && (text[end] == 'e' || text[end] == 'E') {
    let mut exp = end + 1
    if exp < text.length() && (text[exp] == '-' || text[exp] == '+') {
      exp += 1
    }
    let exp_start = exp
    while exp < text.length() && text[exp] >= '0' && text[exp] <= '9' {
      exp += 1
    }
    if exp > exp_start {
      number_end = exp
    }
  }
  let value = @string.parse_double(text[at:number_end].to_owned()) catch {
    _ => return None
  }
  Some((value, number_end))
}

///|
fn awf_aneq_scan_band(arg : String) -> ANEqualizerBand raise {
  let at0 = awf_aneq_skip_spaces(arg, 0)
  guard at0 < arg.length() && arg[at0] == 'c' else {
    fail("restricted: anequalizer expects 'c<channel> f=<hz> w=<hz> g=<db> [t=<type>]', got \{arg}")
  }
  let (channel, start) = match awf_aneq_scan_int(arg, at0 + 1) {
    Some(found) => found
    None =>
      fail("restricted: anequalizer expects 'c<channel> f=<hz> w=<hz> g=<db> [t=<type>]', got \{arg}")
  }
  let mut at = start
  let values : Array[Double] = []
  let keys : Array[Char] = ['f', 'w', 'g']
  for key in keys {
    at = awf_aneq_skip_spaces(arg, at)
    guard at < arg.length() && arg[at].to_int() == key.to_int() else {
      fail("restricted: anequalizer expects 'c<channel> f=<hz> w=<hz> g=<db> [t=<type>]', got \{arg}")
    }
    at = awf_aneq_skip_spaces(arg, at + 1)
    guard at < arg.length() && arg[at] == '=' else {
      fail("restricted: anequalizer expects 'c<channel> f=<hz> w=<hz> g=<db> [t=<type>]', got \{arg}")
    }
    let (value, next) = match awf_aneq_scan_double(arg, at + 1) {
      Some(found) => found
      None =>
        fail("restricted: anequalizer expects 'c<channel> f=<hz> w=<hz> g=<db> [t=<type>]', got \{arg}")
    }
    values.push(value)
    at = next
  }
  let mut kind : ANEqualizerType = Butterworth
  let probe = awf_aneq_skip_spaces(arg, at)
  if probe < arg.length() && arg[probe] == 't' {
    let after = awf_aneq_skip_spaces(arg, probe + 1)
    if after < arg.length() && arg[after] == '=' {
      if awf_aneq_scan_int(arg, after + 1) is Some((t, _)) {
        kind = if t <= 0 {
          Butterworth
        } else if t == 1 {
          Chebyshev1
        } else {
          Chebyshev2
        }
      }
    }
  }
  { channel, freq: values[0], width: values[1], gain: values[2], kind }
}

///|
fn awf_parse_anequalizer(options : String) -> AwfOp raise {
  let filter = "anequalizer"
  let mut params = ""
  let mut bare = ""
  if options != "" {
    for piece in options.split(":") {
      let piece = piece.to_owned()
      if piece.has_prefix("params=") {
        params = piece[7:].to_owned()
      } else if piece.has_prefix("curves=") {
        guard !awf_effect_flag(filter, "curves", piece[7:].to_owned()) else {
          fail(
            "restricted: anequalizer curves need the video output, which is not supported",
          )
        }
      } else if piece.has_prefix("size=") || piece.has_prefix("mgain=") ||
        piece.has_prefix("fscale=") || piece.has_prefix("colors=") {
        ignore(piece)
      } else {
        bare = if bare == "" { piece } else { bare + ":" + piece }
      }
    }
    if params == "" {
      params = bare
    }
  }
  let bands : Array[ANEqualizerBand] = []
  if params != "" {
    for arg in params.split("|") {
      bands.push(awf_aneq_scan_band(arg.to_owned()))
    }
  }
  AwfANEqualizer(bands)
}

///|
fn awf_pan_layout(name : String) -> UInt32 raise {
  let mask = match name {
    "3.0(back)" => Some(0x103U)
    "4.1" => Some(0x10FU)
    "5.0" | "5c" => Some(AV_CH_LAYOUT_5POINT0_BACK)
    "5.0(side)" => Some(AV_CH_LAYOUT_5POINT0)
    "5.1" | "6c" => Some(AV_CH_LAYOUT_5POINT1_BACK)
    "5.1(side)" => Some(AV_CH_LAYOUT_5POINT1)
    "1c" | "2c" | "3c" | "4c" | "7c" | "8c" =>
      Some(
        awf_default_mask(
          @string.parse_int(name[:1].to_owned()) catch {
            _ => fail("restricted: unsupported pan output layout \{name}")
          },
        ),
      )
    _ => av_channel_layout_from_name(name)
  }
  match mask {
    Some(mask) => mask
    None => fail("restricted: unsupported pan output layout \{name}")
  }
}

///|
fn awf_pan_bits(mask : UInt32) -> Array[Int] {
  let bits : Array[Int] = []
  for i in 0..<32 {
    if ((mask >> i) & 1U) != 0U {
      bits.push(i)
    }
  }
  bits
}

///|
fn awf_pan_index(bits : Array[Int], channel : Int) -> Int? {
  for i in 0..<bits.length() {
    if bits[i] == channel {
      return Some(i)
    }
  }
  None
}

///|
fn awf_pan_channel(text : String) -> (Bool, Int) raise {
  if text.has_prefix("c") {
    let channel = @string.parse_int(text[1:].to_owned()) catch {
      _ => fail("restricted: invalid pan channel \{text}")
    }
    guard channel >= 0 && channel < 64 else {
      fail("restricted: pan channel number must be between 0 and 63")
    }
    return (false, channel)
  }
  let channel = match text {
    "FL" => 0
    "FR" => 1
    "FC" => 2
    "LFE" => 3
    "BL" => 4
    "BR" => 5
    "FLC" => 6
    "FRC" => 7
    "BC" => 8
    "SL" => 9
    "SR" => 10
    _ => fail("restricted: unsupported pan channel \{text}")
  }
  (true, channel)
}

///|
fn awf_pan_term(term : ArrayView[Char]) -> (Bool, Int, Double) raise {
  guard term.get(0) is Some(first) else {
    fail("restricted: empty pan term")
  }
  let sign = if first == '-' { -1.0 } else { 1.0 }
  let body = String::from_array(
    if first == '-' || first == '+' { term[1:] } else { term },
  )
  let (gain, channel) = match body.find("*") {
    Some(at) => {
      let value = @string.parse_double(body[:at].to_owned()) catch {
        _ => fail("restricted: invalid pan coefficient \{body}")
      }
      guard value.is_finite() else {
        fail("restricted: pan gain must be finite")
      }
      (value * sign, body[at + 1:].to_owned())
    }
    None => (sign, body)
  }
  let (named, index) = awf_pan_channel(channel)
  (named, index, gain)
}

///|
fn awf_pan_terms(expression : String) -> Array[(Bool, Int, Double)] raise {
  let chars = expression.to_array()
  let terms : Array[(Bool, Int, Double)] = []
  let mut start = 0
  for i in 1..<chars.length() {
    let exponent = i >= 2 &&
      (chars[i - 1] == 'e' || chars[i - 1] == 'E') &&
      (chars[i - 2] == '.' || (chars[i - 2] >= '0' && chars[i - 2] <= '9'))
    if (chars[i] == '+' || chars[i] == '-') && !exponent {
      terms.push(awf_pan_term(chars[start:i]))
      start = i
    }
  }
  terms.push(awf_pan_term(chars[start:]))
  terms
}

///|
fn awf_parse_pan(options : String) -> AwfOp raise {
  let parts = options.split("|").map(part => part.to_owned()).collect()
  guard parts.get(0) is Some(layout) else {
    fail("restricted: pan requires an output layout")
  }
  let mask = awf_pan_layout(layout.trim().to_owned())
  let output_bits = awf_pan_bits(mask)
  let rows : Array[Array[(Int, Double)]] = Array::makei(
    output_bits.length(),
    _ => [],
  )
  let normalize = Array::make(rows.length(), false)
  let mut input_named : Bool? = None
  for part in parts[1:] {
    let chars : Array[Char] = []
    for ch in part {
      if ch != ' ' && ch != '\t' && ch != '\n' && ch != '\r' {
        chars.push(ch)
      }
    }
    let spec = String::from_array(chars)
    let (separator, renormalize) = match spec.find("=") {
      Some(at) => (Some(at), false)
      None => (spec.find("<"), true)
    }
    guard separator is Some(at) else {
      fail("restricted: pan expected a channel assignment in \{part}")
    }
    let (named, channel) = awf_pan_channel(spec[:at].to_owned())
    let output = if named {
      match awf_pan_index(output_bits, channel) {
        Some(index) => index
        None =>
          fail("restricted: pan output channel is absent from the layout")
      }
    } else {
      channel
    }
    guard output < rows.length() && rows[output].is_empty() else {
      fail("restricted: invalid or repeated pan output channel \{channel}")
    }
    normalize[output] = renormalize
    let used = Array::make(64, false)
    for term in awf_pan_terms(spec[at + 1:].to_owned()) {
      let (named, channel, gain) = term
      guard input_named.unwrap_or(named) == named else {
        fail("restricted: pan cannot mix named and numbered input channels")
      }
      guard channel >= 0 && channel < 64 else {
        fail("restricted: invalid pan input channel \{channel}")
      }
      guard !used[channel] else {
        fail("restricted: repeated pan input channel \{channel}")
      }
      used[channel] = true
      input_named = Some(named)
      rows[output].push((channel, gain))
    }
  }
  AwfPan({
    out_mask: mask,
    terms: rows,
    normalize,
    named: input_named.unwrap_or(false),
  })
}

///|
fn awf_channel_bit(filter : String, name : String) -> Int raise {
  let names = [
    "FL", "FR", "FC", "LFE", "BL", "BR", "FLC", "FRC", "BC", "SL", "SR",
    "TC", "TFL", "TFC", "TFR", "TBL", "TBC", "TBR",
  ]
  let position = names.search(name.to_upper())
  match position {
    Some(bit) => bit
    None => fail("restricted: unsupported \{filter} channel \{name}")
  }
}

///|
fn awf_parse_channel_mask(filter : String, value : String) -> UInt32 raise {
  if av_channel_layout_from_name(value) is Some(mask) {
    mask
  } else {
    let mut mask = 0U
    for name in value.split("+") {
      let bit = 1U << awf_channel_bit(filter, name.to_owned())
      guard (mask & bit) == 0U else {
        fail("restricted: duplicate \{filter} channel \{name}")
      }
      mask = mask | bit
    }
    mask
  }
}

///|
fn awf_parse_channelmap(options : String) -> AwfOp raise {
  let mut map = ""
  let mut mask = 0U
  for pair in awf_effect_options("channelmap", options, ["map", "channel_layout"]) {
    let (key, value) = pair
    match key {
      "map" => map = value
      "channel_layout" =>
        mask = awf_parse_channel_mask("channelmap", value)
      _ => fail("restricted: unsupported channelmap option \{key}")
    }
  }
  guard map != "" || mask != 0U else {
    fail("restricted: channelmap requires map or channel_layout")
  }
  AwfChannelMap(map, mask)
}
///|
fn awf_parse_adrc(options : String) -> AwfOp raise {
  let filter = "adrc"
  let mut transfer = "p"
  let mut attack = 50.0
  let mut release = 100.0
  let mut channels = 0U
  let keys = ["transfer", "attack", "release", "channels"]
  for pair in awf_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "transfer" => transfer = value
      "attack" => attack = awf_number(filter, key, value, 1.0, 1000.0)
      "release" => release = awf_number(filter, key, value, 5.0, 2000.0)
      "channels" =>
        if value == "all" {
          channels = 0U
        } else {
          guard av_channel_list_from_string(value) is Some(bits) else {
            fail("restricted: unsupported \{filter} channels \{value}")
          }
          let mut mask = 0U
          for bit in bits {
            mask = mask | (1U << bit)
          }
          channels = mask
        }
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  AwfADrc(transfer, attack, release, channels)
}

///|
fn awf_parse_apsyclip(options : String) -> AwfOp raise {
  let filter = "apsyclip"
  let mut level_in = 1.0
  let mut level_out = 1.0
  let mut clip = 1.0
  let mut diff_only = false
  let mut adaptive = 0.5
  let mut iterations = 10
  let mut auto_level = false
  let keys = [
    "level_in", "level_out", "clip", "diff", "adaptive", "iterations", "level",
  ]
  for pair in awf_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "level_in" =>
        level_in = awf_number(filter, key, value, 0.015625, 64.0)
      "level_out" =>
        level_out = awf_number(filter, key, value, 0.015625, 64.0)
      "clip" => clip = awf_number(filter, key, value, 0.015625, 1.0)
      "diff" => diff_only = awf_effect_flag(filter, key, value)
      "adaptive" => adaptive = awf_number(filter, key, value, 0.0, 1.0)
      "iterations" =>
        iterations = awf_filter_integer(filter, key, value, 1, 20)
      "level" => auto_level = awf_effect_flag(filter, key, value)
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  AwfApsyClip(
    level_in, level_out, clip, diff_only, adaptive, iterations, auto_level,
  )
}

///|
fn awf_parse_superequalizer(options : String) -> AwfOp raise {
  let filter = "superequalizer"
  let gains = Array::make(18, Float::from_double(1.0))
  let keys : Array[String] = [
    "1b", "2b", "3b", "4b", "5b", "6b", "7b", "8b", "9b", "10b", "11b",
    "12b", "13b", "14b", "15b", "16b", "17b", "18b",
  ]
  for pair in awf_effect_options(filter, options, keys) {
    let (key, value) = pair
    match keys.search(key) {
      Some(index) =>
        gains[index] = Float::from_double(
          awf_number(filter, key, value, 0.0, 20.0),
        )
      None => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  AwfSuperEqualizer(gains)
}

///|
fn awf_parse_dialoguenhance(options : String) -> AwfOp raise {
  let filter = "dialoguenhance"
  let mut original = 1.0
  let mut enhance = 1.0
  let mut voice = 2.0
  let keys = ["original", "enhance", "voice"]
  for pair in awf_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "original" => original = awf_number(filter, key, value, 0.0, 1.0)
      "enhance" => enhance = awf_number(filter, key, value, 0.0, 3.0)
      "voice" => voice = awf_number(filter, key, value, 2.0, 32.0)
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  AwfDialogEnhance(original, enhance, voice)
}

///|
fn awf_parse_adeclick(name : String, options : String) -> AwfOp raise {
  let filter = name
  let declip = name == "adeclip"
  let mut window = 55.0
  let mut overlap = 75.0
  let mut ar = if declip { 8.0 } else { 2.0 }
  let mut threshold = if declip { 10.0 } else { 2.0 }
  let mut burst = 2.0
  let mut histogram = 1000
  let mut overlap_mode : DeclickOverlap = Add
  let keys : Array[String] = if declip {
    ["window", "overlap", "arorder", "threshold", "hsize", "method"]
  } else {
    ["window", "overlap", "arorder", "threshold", "burst", "method"]
  }
  for pair in awf_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "window" | "w" =>
        window = awf_number(filter, key, value, 10.0, 100.0)
      "overlap" | "o" =>
        overlap = awf_number(filter, key, value, 50.0, 95.0)
      "arorder" | "a" => ar = awf_number(filter, key, value, 0.0, 25.0)
      "threshold" | "t" =>
        threshold = awf_number(filter, key, value, 1.0, 100.0)
      "burst" | "b" => {
        guard !declip else {
          fail("restricted: unsupported \{filter} option \{key}")
        }
        burst = awf_number(filter, key, value, 0.0, 10.0)
      }
      "hsize" | "n" => {
        guard declip else {
          fail("restricted: unsupported \{filter} option \{key}")
        }
        histogram = awf_filter_integer(filter, key, value, 100, 9999)
      }
      "method" | "m" =>
        overlap_mode = match value {
          "add" | "a" | "0" => Add
          "save" | "s" | "1" => Save
          _ => fail("restricted: unsupported \{filter} method \{value}")
        }
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  AwfADeclick(
    declip, window, overlap, ar, threshold, burst, histogram, overlap_mode,
  )
}
///|
priv struct AwfFftDnOptions {
  noise_reduction : Double
  noise_floor : Double
  noise_type : FftDnNoiseType
  band_noise : String
  residual_floor : Double
  track_noise : Bool
  track_residual : Bool
  output_mode : FftDnOutputMode
  ratio : Double
  gain_smooth : Int
  band_multiplier : Double
  floor_offset : Double
  noise_floor_link : FftDnNoiseLink
  sample_noise_mode : FftDnSampleNoise
}

///|
priv struct AwfFireqOptions {
  gain : String
  gain_entry : String
  delay : Double
  accuracy : Double
  wfunc : FirequalizerWindow
  multi : Bool
  scale : FirequalizerScale
  fft2 : Bool
  min_phase : Bool
}

///|
priv struct AwfAFormatCandidate {
  format : AwfFormat
  planar : Bool
  bytes : Int
}

///|
priv struct AwfAFormatOptions {
  formats : Array[AwfAFormatCandidate]?
  rates : Array[Int32]?
  layout : UInt32?
}

///|
priv struct AwfLoudnormMeasurements {
  integrated : Double
  range : Double
  true_peak : Double
  threshold : Double
}

///|
priv struct AwfLoudnormOptions {
  target_i : Double
  target_lra : Double
  target_tp : Double
  measured : AwfLoudnormMeasurements?
  linear : Bool
  offset : Double
  dual_mono : Bool
}

///|
fn awf_float_number(
  filter : String,
  key : String,
  value : String,
  min : Double,
  max : Double,
) -> Double raise {
  Float::from_double(awf_number(filter, key, value, min, max)).to_double()
}

///|
fn awf_parse_afftdn(options : String) -> AwfOp raise {
  let filter = "afftdn"
  let mut noise_reduction = 12.0
  let mut noise_floor = -50.0
  let mut noise_type : FftDnNoiseType = FftDnWhite
  let mut band_noise = ""
  let mut residual_floor = -38.0
  let mut track_noise = false
  let mut track_residual = false
  let mut output_mode : FftDnOutputMode = FftDnOut
  let mut ratio = 0.5
  let mut floor_offset = 1.0
  let mut noise_floor_link : FftDnNoiseLink = FftDnLinkMin
  let mut band_multiplier = 1.25
  let mut sample_noise_mode : FftDnSampleNoise = FftDnSampleNone
  let mut gain_smooth = 0
  let keys = [
    "noise_reduction", "noise_floor", "noise_type", "band_noise", "residual_floor",
    "track_noise", "track_residual", "output_mode", "adaptivity", "floor_offset",
    "noise_link", "band_multiplier", "sample_noise", "gain_smooth",
  ]
  for pair in awf_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "noise_reduction" | "nr" =>
        noise_reduction = awf_float_number(filter, key, value, 0.01, 97.0)
      "noise_floor" | "nf" =>
        noise_floor = awf_float_number(filter, key, value, -80.0, -20.0)
      "noise_type" | "nt" =>
        noise_type = match value {
          "white" | "w" => FftDnWhite
          "vinyl" | "v" => FftDnVinyl
          "shellac" | "s" => FftDnShellac
          "custom" | "c" => FftDnCustom
          _ =>
            match awf_filter_integer(filter, key, value, 0, 3) {
              0 => FftDnWhite
              1 => FftDnVinyl
              2 => FftDnShellac
              _ => FftDnCustom
            }
        }
      "band_noise" | "bn" => band_noise = value
      "residual_floor" | "rf" =>
        residual_floor = awf_float_number(filter, key, value, -80.0, -20.0)
      "track_noise" | "tn" => track_noise = awf_effect_flag(filter, key, value)
      "track_residual" | "tr" =>
        track_residual = awf_effect_flag(filter, key, value)
      "output_mode" | "om" =>
        output_mode = match value {
          "input" | "i" => FftDnIn
          "output" | "o" => FftDnOut
          "noise" | "n" => FftDnNoise
          _ =>
            match awf_filter_integer(filter, key, value, 0, 2) {
              0 => FftDnIn
              1 => FftDnOut
              _ => FftDnNoise
            }
        }
      "adaptivity" | "ad" =>
        ratio = awf_float_number(filter, key, value, 0.0, 1.0)
      "floor_offset" | "fo" =>
        floor_offset = awf_float_number(filter, key, value, -2.0, 2.0)
      "noise_link" | "nl" =>
        noise_floor_link = match value {
          "none" => FftDnLinkNone
          "min" => FftDnLinkMin
          "max" => FftDnLinkMax
          "average" => FftDnLinkAverage
          _ =>
            match awf_filter_integer(filter, key, value, 0, 3) {
              0 => FftDnLinkNone
              1 => FftDnLinkMin
              2 => FftDnLinkMax
              _ => FftDnLinkAverage
            }
        }
      "band_multiplier" | "bm" =>
        band_multiplier = awf_float_number(filter, key, value, 0.2, 5.0)
      "sample_noise" | "sn" =>
        sample_noise_mode = match value {
          "none" => FftDnSampleNone
          "start" | "begin" => FftDnSampleStart
          "stop" | "end" => FftDnSampleStop
          _ =>
            match awf_filter_integer(filter, key, value, 0, 2) {
              0 => FftDnSampleNone
              1 => FftDnSampleStart
              _ => FftDnSampleStop
            }
        }
      "gain_smooth" | "gs" =>
        gain_smooth = awf_filter_integer(filter, key, value, 0, 50)
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  AwfFftDn({
    noise_reduction,
    noise_floor,
    noise_type,
    band_noise,
    residual_floor,
    track_noise,
    track_residual,
    output_mode,
    ratio,
    gain_smooth,
    band_multiplier,
    floor_offset,
    noise_floor_link,
    sample_noise_mode,
  })
}

///|
fn awf_parse_window_func(
  filter : String,
  key : String,
  value : String,
) -> WindowFunc raise {
  match value {
    "rect" => WFUNC_RECT
    "hann" | "hanning" => WFUNC_HANNING
    "hamming" => WFUNC_HAMMING
    "blackman" => WFUNC_BLACKMAN
    "bartlett" => WFUNC_BARTLETT
    "welch" => WFUNC_WELCH
    "flattop" => WFUNC_FLATTOP
    "bharris" => WFUNC_BHARRIS
    "bnuttall" => WFUNC_BNUTTALL
    "sine" => WFUNC_SINE
    "nuttall" => WFUNC_NUTTALL
    "bhann" => WFUNC_BHANN
    "lanczos" => WFUNC_LANCZOS
    "gauss" => WFUNC_GAUSS
    "tukey" => WFUNC_TUKEY
    "dolph" => WFUNC_DOLPH
    "cauchy" => WFUNC_CAUCHY
    "parzen" => WFUNC_PARZEN
    "poisson" => WFUNC_POISSON
    "bohman" => WFUNC_BOHMAN
    "kaiser" => WFUNC_KAISER
    _ =>
      match awf_filter_integer(filter, key, value, 0, 20) {
        0 => WFUNC_RECT
        1 => WFUNC_HANNING
        2 => WFUNC_HAMMING
        3 => WFUNC_BLACKMAN
        4 => WFUNC_BARTLETT
        5 => WFUNC_WELCH
        6 => WFUNC_FLATTOP
        7 => WFUNC_BHARRIS
        8 => WFUNC_BNUTTALL
        9 => WFUNC_SINE
        10 => WFUNC_NUTTALL
        11 => WFUNC_BHANN
        12 => WFUNC_LANCZOS
        13 => WFUNC_GAUSS
        14 => WFUNC_TUKEY
        15 => WFUNC_DOLPH
        16 => WFUNC_CAUCHY
        17 => WFUNC_PARZEN
        18 => WFUNC_POISSON
        19 => WFUNC_BOHMAN
        _ => WFUNC_KAISER
      }
  }
}

///|
fn awf_parse_afftfilt(options : String) -> AwfOp raise {
  let filter = "afftfilt"
  let mut real = "re"
  let mut imag = "im"
  let mut win_size = 4096
  let mut win_func : WindowFunc = WFUNC_HANNING
  let mut overlap = Float::from_double(0.75)
  let keys = ["real", "imag", "win_size", "win_func", "overlap"]
  for pair in awf_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "real" => real = value
      "imag" => imag = value
      "win_size" => win_size = awf_filter_integer(filter, key, value, 16, 131072)
      "win_func" => win_func = awf_parse_window_func(filter, key, value)
      "overlap" =>
        overlap = Float::from_double(
          awf_float_number(filter, key, value, 0.0, 1.0),
        )
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  AwfFftFilt(real, imag, win_size, win_func, overlap)
}

///|
fn awf_fireq_window(
  filter : String,
  key : String,
  value : String,
) -> FirequalizerWindow raise {
  match value {
    "rectangular" => FQ_WFUNC_RECTANGULAR
    "hann" => FQ_WFUNC_HANN
    "hamming" => FQ_WFUNC_HAMMING
    "blackman" => FQ_WFUNC_BLACKMAN
    "nuttall3" => FQ_WFUNC_NUTTALL3
    "mnuttall3" => FQ_WFUNC_MNUTTALL3
    "nuttall" => FQ_WFUNC_NUTTALL
    "bnuttall" => FQ_WFUNC_BNUTTALL
    "bharris" => FQ_WFUNC_BHARRIS
    "tukey" => FQ_WFUNC_TUKEY
    _ =>
      match awf_filter_integer(filter, key, value, 0, 9) {
        0 => FQ_WFUNC_RECTANGULAR
        1 => FQ_WFUNC_HANN
        2 => FQ_WFUNC_HAMMING
        3 => FQ_WFUNC_BLACKMAN
        4 => FQ_WFUNC_NUTTALL3
        5 => FQ_WFUNC_MNUTTALL3
        6 => FQ_WFUNC_NUTTALL
        7 => FQ_WFUNC_BNUTTALL
        8 => FQ_WFUNC_BHARRIS
        _ => FQ_WFUNC_TUKEY
      }
  }
}

///|
fn awf_fireq_scale(
  filter : String,
  key : String,
  value : String,
) -> FirequalizerScale raise {
  match value {
    "linlin" => FQ_SCALE_LINLIN
    "linlog" => FQ_SCALE_LINLOG
    "loglin" => FQ_SCALE_LOGLIN
    "loglog" => FQ_SCALE_LOGLOG
    _ =>
      match awf_filter_integer(filter, key, value, 0, 3) {
        0 => FQ_SCALE_LINLIN
        1 => FQ_SCALE_LINLOG
        2 => FQ_SCALE_LOGLIN
        _ => FQ_SCALE_LOGLOG
      }
  }
}

///|
fn awf_parse_firequalizer(options : String) -> AwfOp raise {
  let filter = "firequalizer"
  let mut gain = "gain_interpolate(f)"
  let mut gain_entry = ""
  let mut delay = 0.01
  let mut accuracy = 5.0
  let mut wfunc : FirequalizerWindow = FQ_WFUNC_HANN
  let mut multi = false
  let mut scale : FirequalizerScale = FQ_SCALE_LINLOG
  let mut fft2 = false
  let mut min_phase = false
  let keys = [
    "gain", "gain_entry", "delay", "accuracy", "wfunc", "fixed", "multi",
    "zero_phase", "scale", "dumpfile", "dumpscale", "fft2", "min_phase",
  ]
  for pair in awf_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "gain" => gain = value
      "gain_entry" => gain_entry = value
      "delay" => delay = awf_number(filter, key, value, 0.0, 1.0e10)
      "accuracy" => accuracy = awf_number(filter, key, value, 0.0, 1.0e10)
      "wfunc" => wfunc = awf_fireq_window(filter, key, value)
      "fixed" | "zero_phase" =>
        ignore(awf_effect_flag(filter, key, value))
      "multi" => multi = awf_effect_flag(filter, key, value)
      "scale" => scale = awf_fireq_scale(filter, key, value)
      "dumpfile" => ignore(value)
      "dumpscale" => ignore(awf_fireq_scale(filter, key, value))
      "fft2" => fft2 = awf_effect_flag(filter, key, value)
      "min_phase" => min_phase = awf_effect_flag(filter, key, value)
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  AwfFireq({
    gain,
    gain_entry,
    delay,
    accuracy,
    wfunc,
    multi,
    scale,
    fft2,
    min_phase,
  })
}

///|
fn awf_surround_layout(
  filter : String,
  key : String,
  value : String,
) -> UInt32 raise {
  guard av_channel_list_from_string(value) is Some(bits) else {
    fail(
      "restricted: unable to parse \{filter} \"\{key}\" option value \"\{value}\" as channel layout",
    )
  }
  let mut mask = 0U
  for bit in bits {
    let flag = 1U << bit
    guard (mask & flag) == 0U else {
      fail(
        "restricted: duplicate \{filter} \"\{key}\" channel in layout \"\{value}\"",
      )
    }
    mask = mask | flag
  }
  guard mask != 0U else {
    fail("restricted: \{filter} \"\{key}\" needs a nonempty channel layout")
  }
  mask
}

///|
fn awf_surround_float(
  filter : String,
  key : String,
  value : String,
  min : Double,
  max : Double,
) -> Float raise {
  Float::from_double(awf_number(filter, key, value, min, max))
}

///|
fn awf_parse_surround(options : String) -> AwfOp raise {
  let filter = "surround"
  let mut chl_out = 0x3FU
  let mut chl_in = 0x3U
  let mut level_in = Float::from_double(1.0)
  let mut level_out = Float::from_double(1.0)
  let mut lfe = true
  let mut lfe_low = 128
  let mut lfe_high = 256
  let mut lfe_mode = 0
  let mut smooth = Float::from_double(0.0)
  let mut angle = Float::from_double(90.0)
  let mut focus = Float::from_double(0.0)
  let f_i = Array::make(9, Float::from_double(1.0))
  let f_o = Array::make(9, Float::from_double(1.0))
  let mut all_x = Float::from_double(-1.0)
  let mut all_y = Float::from_double(-1.0)
  let f_x = Array::make(9, Float::from_double(0.5))
  let f_y = Array::make(9, Float::from_double(0.5))
  let mut win_size = 4096
  let mut win_func : WindowFunc = WFUNC_HANNING
  let mut overlap = Float::from_double(0.5)
  let keys = [
    "chl_out", "chl_in", "level_in", "level_out", "lfe", "lfe_low", "lfe_high",
    "lfe_mode", "smooth", "angle", "focus", "fc_in", "fc_out", "fl_in",
    "fl_out", "fr_in", "fr_out", "sl_in", "sl_out", "sr_in", "sr_out",
    "bl_in", "bl_out", "br_in", "br_out", "bc_in", "bc_out", "lfe_in",
    "lfe_out", "allx", "ally", "fcx", "flx", "frx", "blx", "brx", "slx",
    "srx", "bcx", "fcy", "fly", "fry", "bly", "bry", "sly", "sry", "bcy",
    "win_size", "win_func", "overlap",
  ]
  for pair in awf_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "chl_out" => chl_out = awf_surround_layout(filter, key, value)
      "chl_in" => chl_in = awf_surround_layout(filter, key, value)
      "level_in" => level_in = awf_surround_float(filter, key, value, 0.0, 10.0)
      "level_out" =>
        level_out = awf_surround_float(filter, key, value, 0.0, 10.0)
      "lfe" => lfe = awf_effect_flag(filter, key, value)
      "lfe_low" => lfe_low = awf_filter_integer(filter, key, value, 0, 256)
      "lfe_high" => lfe_high = awf_filter_integer(filter, key, value, 0, 512)
      "lfe_mode" =>
        lfe_mode = match value {
          "add" | "0" => 0
          "sub" | "1" => 1
          _ => fail("restricted: unsupported \{filter} lfe_mode \{value}")
        }
      "smooth" => smooth = awf_surround_float(filter, key, value, 0.0, 1.0)
      "angle" => angle = awf_surround_float(filter, key, value, 0.0, 360.0)
      "focus" => focus = awf_surround_float(filter, key, value, -1.0, 1.0)
      "fc_in" => f_i[2] = awf_surround_float(filter, key, value, 0.0, 10.0)
      "fc_out" => f_o[2] = awf_surround_float(filter, key, value, 0.0, 10.0)
      "fl_in" => f_i[0] = awf_surround_float(filter, key, value, 0.0, 10.0)
      "fl_out" => f_o[0] = awf_surround_float(filter, key, value, 0.0, 10.0)
      "fr_in" => f_i[1] = awf_surround_float(filter, key, value, 0.0, 10.0)
      "fr_out" => f_o[1] = awf_surround_float(filter, key, value, 0.0, 10.0)
      "sl_in" => f_i[7] = awf_surround_float(filter, key, value, 0.0, 10.0)
      "sl_out" => f_o[7] = awf_surround_float(filter, key, value, 0.0, 10.0)
      "sr_in" => f_i[8] = awf_surround_float(filter, key, value, 0.0, 10.0)
      "sr_out" => f_o[8] = awf_surround_float(filter, key, value, 0.0, 10.0)
      "bl_in" => f_i[4] = awf_surround_float(filter, key, value, 0.0, 10.0)
      "bl_out" => f_o[4] = awf_surround_float(filter, key, value, 0.0, 10.0)
      "br_in" => f_i[5] = awf_surround_float(filter, key, value, 0.0, 10.0)
      "br_out" => f_o[5] = awf_surround_float(filter, key, value, 0.0, 10.0)
      "bc_in" => f_i[6] = awf_surround_float(filter, key, value, 0.0, 10.0)
      "bc_out" => f_o[6] = awf_surround_float(filter, key, value, 0.0, 10.0)
      "lfe_in" => f_i[3] = awf_surround_float(filter, key, value, 0.0, 10.0)
      "lfe_out" => f_o[3] = awf_surround_float(filter, key, value, 0.0, 10.0)
      "allx" => all_x = awf_surround_float(filter, key, value, -1.0, 15.0)
      "ally" => all_y = awf_surround_float(filter, key, value, -1.0, 15.0)
      "fcx" => f_x[2] = awf_surround_float(filter, key, value, 0.06, 15.0)
      "flx" => f_x[0] = awf_surround_float(filter, key, value, 0.06, 15.0)
      "frx" => f_x[1] = awf_surround_float(filter, key, value, 0.06, 15.0)
      "blx" => f_x[4] = awf_surround_float(filter, key, value, 0.06, 15.0)
      "brx" => f_x[5] = awf_surround_float(filter, key, value, 0.06, 15.0)
      "slx" => f_x[7] = awf_surround_float(filter, key, value, 0.06, 15.0)
      "srx" => f_x[8] = awf_surround_float(filter, key, value, 0.06, 15.0)
      "bcx" => f_x[6] = awf_surround_float(filter, key, value, 0.06, 15.0)
      "fcy" => f_y[2] = awf_surround_float(filter, key, value, 0.06, 15.0)
      "fly" => f_y[0] = awf_surround_float(filter, key, value, 0.06, 15.0)
      "fry" => f_y[1] = awf_surround_float(filter, key, value, 0.06, 15.0)
      "bly" => f_y[4] = awf_surround_float(filter, key, value, 0.06, 15.0)
      "bry" => f_y[5] = awf_surround_float(filter, key, value, 0.06, 15.0)
      "sly" => f_y[7] = awf_surround_float(filter, key, value, 0.06, 15.0)
      "sry" => f_y[8] = awf_surround_float(filter, key, value, 0.06, 15.0)
      "bcy" => f_y[6] = awf_surround_float(filter, key, value, 0.06, 15.0)
      "win_size" =>
        win_size = awf_filter_integer(filter, key, value, 1024, 65536)
      "win_func" => win_func = awf_parse_window_func(filter, key, value)
      "overlap" => overlap = awf_surround_float(filter, key, value, 0.0, 1.0)
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  AwfSurround({
    chl_out,
    chl_in,
    level_in,
    level_out,
    lfe,
    lfe_low,
    lfe_high,
    lfe_mode,
    smooth,
    angle,
    focus,
    f_i,
    f_o,
    all_x,
    all_y,
    f_x,
    f_y,
    win_size,
    win_func,
    overlap,
  })
}

///|
fn awf_parse_aeval(options : String) -> AwfOp raise {
  let filter = "aeval"
  let mut exprs = ""
  let mut channel_layout = ""
  let keys = ["exprs", "channel_layout"]
  for pair in awf_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "exprs" => exprs = value
      "channel_layout" | "c" => channel_layout = value
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  guard exprs != "" else { fail("restricted: aeval requires exprs") }
  AwfAeval(exprs, channel_layout)
}

///|
fn awf_parse_tempo(options : String) -> AwfOp raise {
  guard options != "" else { fail("restricted: atempo needs a value") }
  let (name, value) = awf_filter_option(options)
  guard name == "" || name == "tempo" else {
    fail("restricted: unsupported atempo option \{options}")
  }
  let tempo = @string.parse_double(value) catch {
    _ => fail("restricted: atempo expects a number, got \{value}")
  }
  guard tempo >= 0.5 && tempo <= 100.0 else {
    fail("restricted: atempo tempo must be between 0.5 and 100")
  }
  AwfTempo(tempo)
}
///|
fn awf_format_of_domain(domain : AwfFormat) -> AwfAFormatCandidate {
  let bytes = match domain {
    AwfU8 => 1
    AwfS16 => 2
    AwfS32 | AwfFloat => 4
    AwfDouble => 8
  }
  { format: domain, planar: false, bytes }
}

///|
fn awf_aformat_score(
  dst : AwfAFormatCandidate,
  src : AwfAFormatCandidate,
) -> Int {
  let mut value = if dst.planar != src.planar { 1 } else { 0 }
  if dst.bytes < src.bytes {
    value += 100 * (src.bytes - dst.bytes)
  } else {
    value += 10 * (dst.bytes - src.bytes)
  }
  if dst.format is AwfS32 &&
    (src.format is AwfFloat || src.format is AwfDouble) {
    value += 20
  }
  if (dst.format is AwfFloat || dst.format is AwfDouble) &&
    src.format is AwfS32 {
    value += 2
  }
  value
}

///|
fn awf_aformat_pick_format(
  candidates : Array[AwfAFormatCandidate],
  domain : AwfFormat,
) -> AwfAFormatCandidate {
  let reference = awf_format_of_domain(domain)
  let mut best = candidates[0]
  for candidate in candidates {
    if awf_aformat_score(candidate, reference) <
      awf_aformat_score(best, reference) {
      best = candidate
    }
  }
  best
}

///|
fn awf_aformat_pick_rate(candidates : Array[Int32], rate : Int32) -> Int32 {
  let mut chosen = candidates[0]
  let mut best_diff = 2147483647
  let mut found = false
  for candidate in candidates {
    let diff = (candidate - rate).abs()
    if !found || diff < best_diff {
      found = true
      best_diff = diff
      chosen = candidate
    }
  }
  chosen
}

///|
fn awf_precision_for_format(format : AwfFormat) -> AudioBiquadPrecision {
  match format {
    AwfU8 => Int16
    AwfS16 => Int16
    AwfS32 => Int32
    AwfFloat => Float
    AwfDouble => Double
  }
}

///|
fn awf_resample_samples(
  samples : Array[Array[Double]],
  in_rate : Int32,
  out_rate : Int32,
) -> Array[Array[Double]] raise {
  guard out_rate >= 8000 && out_rate <= 192000 else {
    fail("restricted: resample target rate must be in 8000..192000")
  }
  if in_rate == out_rate {
    return samples
  }
  let resampler = SwrResampler::new(
    in_rate=in_rate,
    out_rate=out_rate,
    channels=samples.length(),
  ) catch {
    InvalidResampleConfig(message) => fail("restricted: \{message}")
  }
  let per_channel : Array[Array[Double]] = Array::makei(
    samples.length(),
    _ => [],
  )
  let processed = resampler.process(samples) catch {
    InvalidResampleConfig(message) => fail("restricted: \{message}")
  }
  for call in [processed, resampler.flush()] {
    for ci in 0..<call.length() {
      for value in call[ci] {
        per_channel[ci].push(value)
      }
    }
  }
  per_channel
}

///|
fn awf_loudness_peak(
  samples : Array[Array[Double]],
  rate : Int32,
) -> Double? raise {
  let mut peak = audio_sample_peak(samples)
  let length = if samples.is_empty() { 0 } else { samples[0].length() }
  if peak > 0.0 && rate < 192000 {
    let resampler = SwrResampler::new(
      in_rate=rate,
      out_rate=192000,
      channels=samples.length(),
    ) catch {
      InvalidResampleConfig(message) => fail("restricted: \{message}")
    }
    let mut start = 0
    while start < length {
      let end = (start + 4096).min(length)
      let chunk = samples.map(plane => plane[start:end].to_owned())
      let processed = resampler.process(chunk) catch {
        InvalidResampleConfig(message) => fail("restricted: \{message}")
      }
      peak = peak.max(audio_sample_peak(processed))
      start += 4096
    }
    peak = peak.max(audio_sample_peak(resampler.flush()))
  }
  if peak > 0.0 && peak.is_finite() {
    Some(20.0 * av_log10(peak))
  } else {
    None
  }
}

///|
fn awf_loudnorm_apply(
  samples : Array[Array[Double]],
  rate : Int32,
  options : AwfLoudnormOptions,
) -> (Int32, Array[Array[Double]]) raise {
  let mut current = samples
  let mut output_rate = rate
  let mut done_linear = false
  if options.linear {
    let mut measured : AwfLoudnormMeasurements? = None
    match options.measured {
      Some(value) => {
        if value.integrated != 0.0 &&
          value.true_peak != 99.0 &&
          value.threshold != -70.0 &&
          value.range != 0.0 {
          measured = Some(value)
        }
      }
      None => {
        match audio_loudness_stats(current, rate, dual_mono=options.dual_mono) {
          Ok(stats) => {
            match stats.integrated_lufs {
              Some(integrated) => {
                match awf_loudness_peak(current, rate) {
                  Some(true_peak) => {
                    measured = Some({
                      integrated,
                      range: stats.range_lu,
                      true_peak,
                      threshold: stats.threshold_lufs,
                    })
                  }
                  None => ()
                }
              }
              None => ()
            }
          }
          Err(_) => ()
        }
      }
    }
    match measured {
      Some(value) => {
        match
          audio_loudnorm_linear(
            current,
            measured_i=value.integrated,
            measured_tp=value.true_peak,
            measured_lra=value.range,
            target_i=options.target_i,
            target_tp=options.target_tp,
            target_lra=options.target_lra,
          ) {
          Ok(result) => {
            current = result
            done_linear = true
          }
          Err(_) => ()
        }
      }
      None => ()
    }
  }
  if !done_linear {
    guard current.length() <= 2 else {
      fail("restricted: loudnorm dynamic requires mono or stereo PCM")
    }
    let measured_i = match options.measured {
      Some(value) => value.integrated
      None => 0.0
    }
    let measured_threshold = match options.measured {
      Some(value) => value.threshold
      None => -70.0
    }
    let input = if rate == 192000 {
      current
    } else {
      awf_resample_samples(current, rate, 192000)
    }
    current = match
      audio_loudnorm_dynamic(
        input,
        target_i=options.target_i,
        target_tp=options.target_tp,
        target_lra=options.target_lra,
        measured_i~,
        measured_threshold~,
        offset=options.offset,
        dual_mono=options.dual_mono,
      ) {
      Ok(result) => result
      Err(message) => fail("restricted: \{message}")
    }
    output_rate = 192000
  }
  (output_rate, current)
}

///|
fn awf_parse_set_samples(options : String) -> AwfOp raise {
  let filter = "asetnsamples"
  let mut count = 1024L
  let mut pad = true
  for pair in awf_effect_options(filter, options, ["n", "p"]) {
    let (key, value) = pair
    match key {
      "n" | "nb_samples" | "nb_out_samples" =>
        count = awf_count(value) catch {
          _ =>
            fail(
              "restricted: \{filter} \{key} expects a sample count, got \{value}",
            )
        }
      "p" | "pad" => pad = awf_effect_flag(filter, key, value)
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  guard count > 0L else { fail("restricted: \{filter} n must be positive") }
  AwfSetSamples(count, pad)
}

///|
fn awf_parse_set_rate(options : String) -> AwfOp raise {
  guard options != "" else { fail("restricted: asetrate needs a sample rate") }
  let (name, value) = awf_filter_option(options)
  guard name == "" || name == "sample_rate" || name == "r" else {
    fail("restricted: unsupported asetrate option \{options}")
  }
  let rate = @string.parse_int(value) catch {
    _ => fail("restricted: asetrate expects a sample rate, got \{value}")
  }
  guard rate > 0 else { fail("restricted: asetrate sample rate must be positive") }
  AwfSetRate(rate)
}

///|
fn awf_parse_resample(options : String) -> AwfOp raise {
  if options != "" {
    for option in options.split(":") {
      if option == "" {
        continue
      }
      let (name, value) = awf_filter_option(option.to_owned())
      match name {
        "" | "sample_rate" | "r" => {
          let rate = @string.parse_int(value) catch {
            _ =>
              fail("restricted: aresample expects a sample rate, got \{value}")
          }
          guard rate > 0 else {
            fail("restricted: aresample sample rate must be positive")
          }
          return AwfResample(rate)
        }
        _ => fail("restricted: unsupported aresample option \{option}")
      }
    }
  }
  AwfResample(0)
}

///|
fn awf_aformat_format(text : String) -> AwfAFormatCandidate raise {
  match text {
    "u8" => { format: AwfU8, planar: false, bytes: 1 }
    "u8p" => { format: AwfU8, planar: true, bytes: 1 }
    "s16" => { format: AwfS16, planar: false, bytes: 2 }
    "s16p" => { format: AwfS16, planar: true, bytes: 2 }
    "s32" => { format: AwfS32, planar: false, bytes: 4 }
    "s32p" => { format: AwfS32, planar: true, bytes: 4 }
    "flt" => { format: AwfFloat, planar: false, bytes: 4 }
    "fltp" => { format: AwfFloat, planar: true, bytes: 4 }
    "dbl" => { format: AwfDouble, planar: false, bytes: 8 }
    "dblp" => { format: AwfDouble, planar: true, bytes: 8 }
    "s64" | "s64p" =>
      fail("restricted: aformat sample format s64 is not supported")
    _ => fail("restricted: unsupported aformat sample format \{text}")
  }
}

///|
fn awf_parse_aformat(options : String) -> AwfOp raise {
  guard options != "" else {
    fail(
      "restricted: aformat needs sample_fmts, sample_rates or channel_layouts",
    )
  }
  let mut formats : Array[AwfAFormatCandidate]? = None
  let mut rates : Array[Int32]? = None
  let mut layout : UInt32? = None
  let keys = ["sample_fmts", "sample_rates", "channel_layouts"]
  let mut positional = 0
  for option in options.split(":") {
    let (name, value) = awf_filter_option(option.to_owned())
    let key = if name != "" {
      name
    } else if positional < keys.length() {
      let chosen = keys[positional]
      positional += 1
      chosen
    } else {
      fail("restricted: unsupported aformat option \{option}")
    }
    match key {
      "sample_fmts" | "f" => {
        guard value != "" else {
          fail("restricted: aformat sample_fmts is empty")
        }
        let list : Array[AwfAFormatCandidate] = []
        for item in value.split("|") {
          list.push(awf_aformat_format(item.to_owned()))
        }
        formats = Some(list)
      }
      "sample_rates" | "r" => {
        guard value != "" else {
          fail("restricted: aformat sample_rates is empty")
        }
        let list : Array[Int32] = []
        for item in value.split("|") {
          let text = item.to_owned()
          let rate = @string.parse_int(text) catch {
            _ => fail("restricted: aformat expects a sample rate, got \{text}")
          }
          guard rate > 0 else {
            fail("restricted: aformat sample rate must be positive")
          }
          list.push(rate)
        }
        rates = Some(list)
      }
      "channel_layouts" | "cl" => {
        guard value != "" else {
          fail("restricted: aformat needs a channel layout")
        }
        let mut chosen : UInt32? = None
        for item in value.split("|") {
          let text = item.to_owned()
          guard av_channel_layout_from_name(text) is Some(mask) else {
            fail("restricted: unsupported aformat channel layout \{text}")
          }
          if chosen is None {
            chosen = Some(mask)
          }
        }
        guard chosen is Some(mask) else {
          fail("restricted: aformat needs a channel layout")
        }
        layout = Some(mask)
      }
      _ => fail("restricted: unsupported aformat option \{option}")
    }
  }
  match (formats, rates, layout) {
    (None, None, None) =>
      fail(
        "restricted: aformat needs sample_fmts, sample_rates or channel_layouts",
      )
    _ => AwfAFormat({ formats, rates, layout })
  }
}

///|
fn awf_loudnorm_boolean(key : String, value : String) -> Bool raise {
  match value {
    "1" | "true" | "yes" | "on" => true
    "0" | "false" | "no" | "off" => false
    _ => fail("restricted: loudnorm \{key} expects a boolean")
  }
}

///|
fn awf_parse_loudnorm(options : String) -> AwfOp raise {
  let filter = "loudnorm"
  let mut target_i = -24.0
  let mut target_lra = 7.0
  let mut target_tp = -2.0
  let mut integrated : Double? = None
  let mut range : Double? = None
  let mut true_peak : Double? = None
  let mut threshold : Double? = None
  let mut dual_mono = false
  let mut linear = true
  let mut offset = 0.0
  let keys = [
    "i", "lra", "tp", "measured_i", "measured_lra", "measured_tp",
    "measured_thresh", "offset", "linear", "dual_mono",
  ]
  for pair in awf_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key.to_lower() {
      "i" => target_i = awf_number(filter, key, value, -70.0, -5.0)
      "lra" => target_lra = awf_number(filter, key, value, 1.0, 50.0)
      "tp" => target_tp = awf_number(filter, key, value, -9.0, 0.0)
      "measured_i" =>
        integrated = Some(awf_number(filter, key, value, -99.0, 0.0))
      "measured_lra" =>
        range = Some(awf_number(filter, key, value, 0.0, 99.0))
      "measured_tp" =>
        true_peak = Some(awf_number(filter, key, value, -99.0, 99.0))
      "measured_thresh" =>
        threshold = Some(awf_number(filter, key, value, -99.0, 0.0))
      "offset" => offset = awf_number(filter, key, value, -99.0, 99.0)
      "linear" => linear = awf_loudnorm_boolean(key, value)
      "dual_mono" => dual_mono = awf_loudnorm_boolean(key, value)
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  let measured = match (integrated, range, true_peak, threshold) {
    (None, None, None, None) => None
    (Some(a), Some(b), Some(c), Some(d)) =>
      Some({ integrated: a, range: b, true_peak: c, threshold: d })
    _ if !linear =>
      Some({
        integrated: integrated.unwrap_or(0.0),
        range: range.unwrap_or(0.0),
        true_peak: true_peak.unwrap_or(99.0),
        threshold: threshold.unwrap_or(-70.0),
      })
    _ => fail("restricted: loudnorm needs all four measurements or none")
  }
  AwfLoudnorm({
    target_i,
    target_lra,
    target_tp,
    measured,
    linear,
    offset,
    dual_mono,
  })
}
///|
priv struct AwfAStatsOptions {
  length : Double
  perchannel : UInt64
  overall : UInt64
}

///|
priv struct AwfASpectralStatsOptions {
  win_size : Int32
  win_func : WindowFunc
  overlap : Float
  measure : UInt64
}

///|
fn awf_json_number(value : Double) -> Json {
  if value != value || !value.is_finite() {
    Json::null()
  } else {
    Json::number(value)
  }
}

///|
fn awf_json_float32(value : Float) -> Json {
  awf_json_number(value.to_double())
}

///|
fn awf_json_i32(value : Int32) -> Json {
  Json::number(value.to_double(), repr=value.to_string())
}

///|
fn awf_json_int64(value : Int64) -> Json {
  Json::number(value.to_double(), repr=value.to_string())
}

///|
fn awf_hex8(value : UInt) -> String {
  let digits = "0123456789ABCDEF".to_array()
  let mut text = ""
  let mut shift = 28
  while shift >= 0 {
    text = "\{text}\{digits[((value >> shift) & 0xfU).reinterpret_as_int()]}"
    shift -= 4
  }
  text
}

///|
fn awf_ashowinfo_format(domain : AwfFormat) -> (AshowInfoFormat, Bool) {
  match domain {
    AwfU8 => (U8, false)
    AwfS16 => (S16, false)
    AwfS32 => (S32, false)
    AwfFloat => (Flt, false)
    AwfDouble => (Dbl, false)
  }
}

///|
fn awf_astats_format(domain : AwfFormat) -> AStatsFormat {
  match domain {
    AwfU8 | AwfS16 => S16
    AwfS32 => S32
    AwfFloat => Flt
    AwfDouble => Dbl
  }
}

///|
fn awf_astats_flags(
  filter : String,
  key : String,
  text : String,
  names : Array[String],
  default : UInt64,
) -> UInt64 raise {
  let bits_of = fn(name : String) -> UInt64 raise {
    match name {
      "none" => 0UL
      "all" => 0xffffffffffffffffUL
      _ =>
        match astats_measure(name) {
          Some(bit) => bit
          None =>
            if names.contains(name) {
              fail("restricted: \{filter} \{key} got \{name}")
            } else {
              fail("restricted: unsupported \{filter} \{key} name \{name}")
            }
        }
    }
  }
  let mut value = default
  let mut sign = ""
  let mut name = ""
  let mut first = true
  let term = fn(name : String) -> Unit raise {
    guard name != "" else {
      fail("restricted: \{filter} \{key} got an empty flag")
    }
    let bits = bits_of(name)
    if first {
      if sign == "" {
        value = 0UL
      }
      first = false
    }
    if sign == "-" {
      value = value & (bits ^ 0xffffffffffffffffUL)
    } else {
      value = value | bits
    }
  }
  for ch in text {
    if ch == '+' || ch == '-' {
      if !(first && name == "") {
        term(name)
      }
      sign = ch.to_string()
      name = ""
    } else {
      name = name + ch.to_string()
    }
  }
  term(name)
  value
}

///|
fn awf_aspectral_stats_flags(
  filter : String,
  key : String,
  text : String,
) -> UInt64 raise {
  let bits_of = fn(name : String) -> UInt64 raise {
    match name {
      "none" => 0UL
      "all" => 0xffffffffffffffffUL
      "mean" => 1UL << 0
      "variance" => 1UL << 1
      "centroid" => 1UL << 2
      "spread" => 1UL << 3
      "skewness" => 1UL << 4
      "kurtosis" => 1UL << 5
      "entropy" => 1UL << 6
      "flatness" => 1UL << 7
      "crest" => 1UL << 8
      "flux" => 1UL << 9
      "slope" => 1UL << 10
      "decrease" => 1UL << 11
      "rolloff" => 1UL << 12
      _ => fail("restricted: unsupported \{filter} \{key} name \{name}")
    }
  }
  let mut value = 0xffffffffffffffffUL
  let mut sign = ""
  let mut name = ""
  let mut first = true
  let term = fn(name : String) -> Unit raise {
    guard name != "" else {
      fail("restricted: \{filter} \{key} got an empty flag")
    }
    let bits = bits_of(name)
    if first {
      if sign == "" {
        value = 0UL
      }
      first = false
    }
    if sign == "-" {
      value = value & (bits ^ 0xffffffffffffffffUL)
    } else {
      value = value | bits
    }
  }
  for ch in text {
    if ch == '+' || ch == '-' {
      if !(first && name == "") {
        term(name)
      }
      sign = ch.to_string()
      name = ""
    } else {
      name = name + ch.to_string()
    }
  }
  term(name)
  value
}

///|
fn awf_parse_volumedetect(options : String) -> AwfOp raise {
  guard options == "" else {
    fail("restricted: volumedetect takes no options")
  }
  AwfVolumeDetect
}

///|
fn awf_parse_replaygain(options : String) -> AwfOp raise {
  guard options == "" else { fail("restricted: replaygain takes no options") }
  AwfReplayGain
}

///|
fn awf_parse_ashowinfo(options : String) -> AwfOp raise {
  guard options == "" else { fail("restricted: ashowinfo takes no options") }
  AwfAShowInfo
}

///|
fn awf_parse_drmeter(options : String) -> AwfOp raise {
  let filter = "drmeter"
  let mut length = 3.0
  for pair in awf_effect_options(filter, options, ["length"]) {
    let (key, value) = pair
    match key {
      "length" => length = awf_number(filter, key, value, 0.01, 10.0)
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  AwfDrMeter(length)
}

///|
fn awf_parse_silencedetect(options : String) -> AwfOp raise {
  let filter = "silencedetect"
  let mut noise = 0.001
  let mut micros = 2000000L
  let mut mono = false
  let keys = ["noise", "duration", "mono"]
  for pair in awf_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "n" | "noise" => noise = awf_number(filter, key, value, 0.0, 1.0e308)
      "d" | "duration" => {
        micros = awf_micros(value) catch {
          _ => fail("restricted: silencedetect invalid duration \{value}")
        }
        guard micros >= 0L && micros <= 86400000000L else {
          fail(
            "restricted: silencedetect duration must be between 0 and 86400 seconds",
          )
        }
      }
      "mono" | "m" => mono = awf_effect_flag(filter, key, value)
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  AwfSilenceDetect(noise, micros, mono)
}

///|
fn awf_parse_aspectralstats(options : String) -> AwfOp raise {
  let filter = "aspectralstats"
  let mut win_size = 2048
  let mut win_func : WindowFunc = WFUNC_HANNING
  let mut overlap = Float::from_double(0.5)
  let mut measure = 0xffffffffffffffffUL
  let keys = ["win_size", "win_func", "overlap", "measure"]
  for pair in awf_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "win_size" =>
        win_size = awf_filter_integer(filter, key, value, 32, 65536)
      "win_func" => win_func = awf_parse_window_func(filter, key, value)
      "overlap" =>
        overlap = Float::from_double(
          awf_number(filter, key, value, 0.0, 1.0),
        )
      "measure" => measure = awf_aspectral_stats_flags(filter, key, value)
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  AwfASpectralStats({
    win_size,
    win_func,
    overlap,
    measure,
  })
}

///|
fn awf_parse_astats(options : String) -> AwfOp raise {
  let filter = "astats"
  let names = [
    "none", "all", "Bit_depth", "Crest_factor", "DC_offset", "Dynamic_range",
    "Entropy", "Flat_factor", "Max_difference", "Max_level", "Mean_difference",
    "Min_difference", "Min_level", "Noise_floor", "Noise_floor_count",
    "Number_of_Infs", "Number_of_NaNs", "Number_of_denormals",
    "Number_of_samples", "Peak_count", "Peak_level", "RMS_difference",
    "RMS_level", "RMS_peak", "RMS_trough", "Zero_crossings",
    "Zero_crossings_rate", "Abs_Peak_count",
  ]
  let mut length = 0.05
  let mut perchannel = 0xffffffffffffffffUL
  let mut overall = 0xffffffffffffffffUL
  for pair in awf_effect_options(filter, options, ["length"]) {
    let (key, value) = pair
    match key {
      "length" => length = awf_number(filter, key, value, 0.0, 10.0)
      "measure_perchannel" =>
        perchannel = awf_astats_flags(filter, key, value, names, perchannel)
      "measure_overall" =>
        overall = awf_astats_flags(filter, key, value, names, overall)
      "metadata" =>
        if !(value == "0" || value == "false") {
          fail(
            "restricted: astats metadata=1 needs frames to attach metadata to",
          )
        }
      "reset" =>
        if value != "0" {
          fail("restricted: astats reset counts frames")
        }
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  AwfAStats({ length, perchannel, overall })
}
///|
fn awf_parse_crossfade_curve(value : String) -> FadeCurve raise {
  if FadeCurve::from_name(value) is Some(curve) {
    return curve
  }
  let index = awf_filter_integer("acrossfade", "curve", value, -1, 22)
  match index {
    -1 => NoFade
    0 => Linear
    1 => QuarterSine
    2 => ExponentialSine
    3 => HalfSine
    4 => Logarithmic
    5 => InvertedParabola
    6 => Quadratic
    7 => Cubic
    8 => SquareRoot
    9 => CubeRoot
    10 => Parabola
    11 => Exponential
    12 => InvertedQuarterSine
    13 => InvertedHalfSine
    14 => DoubleExponentialSeat
    15 => DoubleExponentialSigmoid
    16 => LogisticSigmoid
    17 => Sinc
    18 => InvertedSinc
    19 => Quartic
    20 => QuarticRoot
    21 => SquaredQuarterSine
    _ => SquaredHalfSine
  }
}

///|
fn awf_parse_acrossfade(options : String) -> AwfOp raise {
  let filter = "acrossfade"
  let mut inputs = 2
  let mut nb_samples = 44100L
  let mut duration : Int64? = None
  let mut overlap = true
  let mut curve1 : FadeCurve = Linear
  let mut curve2 : FadeCurve = Linear
  let keys = ["inputs", "nb_samples", "duration", "overlap", "curve1", "curve2"]
  for pair in awf_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "inputs" | "n" =>
        inputs = awf_filter_integer(filter, key, value, 1, 2147483647)
      "nb_samples" | "ns" =>
        nb_samples = awf_filter_integer(
          filter,
          key,
          value,
          1,
          214748364,
        ).to_int64()
      "duration" | "d" => {
        let micros = awf_micros(value) catch {
          _ => fail("restricted: acrossfade invalid duration \{value}")
        }
        guard micros >= 0L && micros <= 60000000L else {
          fail(
            "restricted: acrossfade duration must be between 0 and 60000000 microseconds",
          )
        }
        duration = Some(micros)
      }
      "overlap" | "o" => overlap = awf_effect_flag(filter, key, value)
      "curve1" | "c1" => curve1 = awf_parse_crossfade_curve(value)
      "curve2" | "c2" => curve2 = awf_parse_crossfade_curve(value)
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  AwfAcrossFade(inputs, nb_samples, duration, overlap, curve1, curve2)
}

///|
fn awf_parse_amultiply(options : String) -> AwfOp raise {
  guard options == "" else { fail("restricted: amultiply takes no options") }
  AwfAMultiply
}

///|
fn awf_parse_join_map(value : String) -> Array[AudioJoinMap] raise {
  let mappings : Array[AudioJoinMap] = []
  for entry in value.split("|") {
    let item = entry.to_owned()
    if item.is_empty() {
      continue
    }
    guard item.split_once("-") is Some((source, output)) else {
      fail("restricted: join map needs input_channel-output_channel, got \{item}")
    }
    let source_text = source.to_owned()
    guard source_text.rev_split_once(".") is Some((stream, channel)) else {
      fail(
        "restricted: join map needs input_stream.input_channel, got \{source_text}",
      )
    }
    let stream_text = stream.to_owned()
    guard stream_text.length() > 0 &&
      stream_text.all(char => char >= '0' && char <= '9') else {
      fail("restricted: invalid join input stream \{stream_text}")
    }
    let input = awf_count(stream_text)
    guard input < 64L else {
      fail("restricted: invalid join input stream \{stream_text}")
    }
    mappings.push({
      input: input.to_int(),
      channel: channel.to_owned(),
      output: output.to_owned(),
    })
  }
  mappings
}

///|
fn awf_parse_merge(filter : String, options : String) -> AwfOp raise {
  let mut inputs = 2
  let mut mode = "legacy"
  let mut layout = ""
  let mut map = ""
  let keys = if filter == "amerge" {
    ["inputs", "layout_mode"]
  } else {
    ["inputs", "channel_layout", "map"]
  }
  for pair in awf_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "inputs" => {
        let count = awf_count(value)
        guard count >= 1L && count <= 64L else {
          fail("restricted: \{filter} inputs must be from 1 to 64")
        }
        inputs = count.to_int()
      }
      "layout_mode" if filter == "amerge" => mode = value
      "channel_layout" if filter == "join" => layout = value
      "map" if filter == "join" => map = value
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  if filter == "amerge" {
    let layout_mode : AudioMergeLayout = match mode {
      "legacy" | "0" => Legacy
      "reset" | "1" => Reset
      "normal" | "2" => Normal
      _ => fail("restricted: unsupported amerge layout_mode \{mode}")
    }
    AwfMerge(inputs, layout_mode)
  } else {
    let mask = if layout == "" {
      AV_CH_LAYOUT_STEREO
    } else {
      awf_parse_channel_mask(filter, layout)
    }
    AwfJoin(inputs, mask, awf_parse_join_map(map))
  }
}

///|
fn awf_check_sidechains(
  ops : Array[AwfOp],
  sidechains : Array[AwfSidechain],
) -> Unit raise {
  let mut acrossfade_count = 0
  let mut acrossfade_required = 0
  let mut merge_required : Int? = None
  let mut merge_name = ""
  let mut single = false
  let mut arnndn = false
  let headphone_required : Array[Int] = []
  let mut index = 0
  for op in ops {
    match op {
      AwfMerge(inputs, _) => {
        guard index == 0 else {
          fail("restricted: amerge and join must be the first filter")
        }
        merge_required = Some(inputs - 1)
        merge_name = "amerge"
      }
      AwfJoin(inputs, _, _) => {
        guard index == 0 else {
          fail("restricted: amerge and join must be the first filter")
        }
        merge_required = Some(inputs - 1)
        merge_name = "join"
      }
      AwfAcrossFade(inputs, _, _, _, _, _) => {
        acrossfade_count += 1
        acrossfade_required = inputs - 1
      }
      AwfSidechainDynamics(_, _) => single = true
      AwfAMultiply => single = true
      AwfAnlms(_, _, _, _, _, _) => single = true
      AwfAap(_, _, _, _, _, _) => single = true
      AwfArls(_, _, _, _, _) => single = true
      AwfSdr(_) => single = true
      AwfAXCorrelate(_, _) => single = true
      AwfAFir(_) => single = true
      AwfArnndn(_) => arnndn = true
      AwfHeadphone(options) => {
        let needed = if options.hrir_format is HrirStereo {
          headphone_parse_map(options.map).nb_irs
        } else {
          1
        }
        headphone_required.push(needed)
      }
      _ => ()
    }
    index += 1
  }
  if acrossfade_count > 1 {
    fail("restricted: at most one acrossfade may appear")
  }
  let uses_merge = match merge_required {
    Some(_) => true
    None => false
  }
  let uses_acrossfade = acrossfade_count > 0
  let uses_headphone = !headphone_required.is_empty()
  if arnndn && (single || uses_acrossfade || uses_merge || uses_headphone) {
    fail(
      "restricted: arnndn cannot share sidechain inputs with other multi-input filters",
    )
  }
  if arnndn {
    if sidechains.length() != 1 {
      fail("restricted: arnndn requires one model sidechain input")
    }
    return
  }
  if uses_merge && (single || uses_acrossfade || uses_headphone) {
    fail(
      "restricted: amerge and join cannot share sidechain inputs with other multi-input filters",
    )
  }
  if uses_acrossfade && (single || uses_headphone) {
    fail(
      "restricted: acrossfade cannot share sidechain inputs with other multi-input filters",
    )
  }
  if uses_headphone && single {
    fail(
      "restricted: headphone cannot share sidechain inputs with other multi-input filters",
    )
  }
  if uses_headphone {
    if sidechains.is_empty() {
      fail("restricted: headphone requires HRIR sidechain WAVs")
    }
    for needed in headphone_required {
      if sidechains.length() != needed {
        fail("restricted: headphone requires \{needed} HRIR sidechain WAV(s)")
      }
    }
    return
  }
  let required = match merge_required {
    Some(count) => count
    None =>
      if uses_acrossfade {
        acrossfade_required
      } else if single {
        1
      } else {
        0
      }
  }
  if required == 0 && !sidechains.is_empty() {
    fail("restricted: sidechain inputs require a multi-input filter")
  }
  if sidechains.length() != required {
    if uses_merge {
      fail(
        "restricted: \{merge_name} inputs must match the main file and sidechain files",
      )
    } else if uses_acrossfade {
      fail("restricted: acrossfade requires \{required} sidechain input(s)")
    } else {
      fail(
        "restricted: sidechain inputs expected 1 sidechain WAV, got \{sidechains.length()}",
      )
    }
  }
}
///|
fn awf_sdr_name(measure : AudioSdrMeasure) -> String {
  match measure {
    Sdr => "asdr"
    SiSdr => "asisdr"
    Psnr => "apsnr"
  }
}

///|
fn awf_parse_nlms_output(
  filter : String,
  key : String,
  value : String,
) -> AudioNLMSOutput raise {
  match value {
    "i" => Input
    "d" => Desired
    "o" => Output
    "n" => Noise
    "e" => Error
    _ => fail("restricted: unsupported \{filter} \{key} \{value}")
  }
}

///|
fn awf_parse_adaptive_precision(
  filter : String,
  key : String,
  value : String,
) -> AudioBiquadPrecision? raise {
  match value {
    "auto" => None
    "float" => Some(Float)
    "double" => Some(Double)
    _ => fail("restricted: unsupported \{filter} \{key} \{value}")
  }
}

///|
fn awf_parse_anlms(name : String, options : String) -> AwfOp raise {
  let filter = name
  let mut order = 256
  let mut mu = 0.75
  let mut eps = 1.0
  let mut leakage = 0.0
  let mut output : AudioNLMSOutput = Output
  let keys = ["order", "mu", "eps", "leakage", "out_mode", "precision"]
  for pair in awf_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "order" => order = awf_filter_integer(filter, key, value, 1, 32767)
      "mu" => mu = awf_number(filter, key, value, 0.0, 2.0)
      "eps" => eps = awf_number(filter, key, value, 0.0, 1.0)
      "leakage" => leakage = awf_number(filter, key, value, 0.0, 1.0)
      "out_mode" => output = awf_parse_nlms_output(filter, key, value)
      "precision" => ignore(awf_parse_adaptive_precision(filter, key, value))
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  AwfAnlms(order, mu, eps, leakage, output, name == "anlmf")
}

///|
fn awf_parse_aap(options : String) -> AwfOp raise {
  let filter = "aap"
  let mut order = 16
  let mut projection = 2
  let mut mu = 0.0001
  let mut delta = 0.001
  let mut output : AudioNLMSOutput = Output
  let mut precision : AudioBiquadPrecision? = None
  let keys = [
    "order", "projection", "mu", "delta", "out_mode", "precision",
  ]
  for pair in awf_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "order" => order = awf_filter_integer(filter, key, value, 1, 32767)
      "projection" =>
        projection = awf_filter_integer(filter, key, value, 1, 256)
      "mu" => mu = awf_number(filter, key, value, 0.0, 1.0)
      "delta" => delta = awf_number(filter, key, value, 0.0, 1.0)
      "out_mode" => output = awf_parse_nlms_output(filter, key, value)
      "precision" =>
        precision = awf_parse_adaptive_precision(filter, key, value)
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  AwfAap(order, projection, mu, delta, output, precision)
}

///|
fn awf_parse_arls(options : String) -> AwfOp raise {
  let filter = "arls"
  let mut order = 16
  let mut lambda = 1.0
  let mut delta = 2.0
  let mut output : AudioNLMSOutput = Output
  let mut precision : AudioBiquadPrecision? = None
  let keys = ["order", "lambda", "delta", "out_mode", "precision"]
  for pair in awf_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "order" => order = awf_filter_integer(filter, key, value, 1, 32767)
      "lambda" => lambda = awf_number(filter, key, value, 0.0, 1.0)
      "delta" => delta = awf_number(filter, key, value, 0.0, 32767.0)
      "out_mode" => output = awf_parse_nlms_output(filter, key, value)
      "precision" =>
        precision = awf_parse_adaptive_precision(filter, key, value)
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  AwfArls(order, lambda, delta, output, precision)
}

///|
fn awf_parse_sdr(name : String, options : String) -> AwfOp raise {
  guard options == "" else { fail("restricted: \{name} takes no options") }
  AwfSdr(match name {
    "asdr" => Sdr
    "asisdr" => SiSdr
    _ => Psnr
  })
}

///|
fn awf_parse_axcorrelate(options : String) -> AwfOp raise {
  let filter = "axcorrelate"
  let mut size = 256
  let mut algo : AudioXCorrelateAlgo = Best
  for pair in awf_effect_options(filter, options, ["size", "algo"]) {
    let (key, value) = pair
    match key {
      "size" => size = awf_filter_integer(filter, key, value, 2, 131072)
      "algo" =>
        algo = match value {
          "slow" | "0" => Slow
          "fast" | "1" => Fast
          "best" | "2" => Best
          _ => fail("restricted: unsupported \{filter} algo \{value}")
        }
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  AwfAXCorrelate(size, algo)
}
///|
priv struct AwfAFirOptions {
  dry_gain : Double
  wet_gain : Double
  length : Double
  ir_norm : Double
  ir_link : Bool
  ir_gain : Double
  ir_format : AFirFormat
  max_ir_len : Double
  minp : Int32
  maxp : Int32
  precision : AudioBiquadPrecision?
}

///|
fn awf_parse_afir(options : String) -> AwfOp raise {
  let filter = "afir"
  let mut dry_gain = 1.0
  let mut wet_gain = 1.0
  let mut length = 1.0
  let mut ir_norm = 1.0
  let mut ir_link = true
  let mut ir_gain = 1.0
  let mut ir_format : AFirFormat = AFirInput
  let mut max_ir_len = 30.0
  let mut minp = 8192
  let mut maxp = 8192
  let mut precision : AudioBiquadPrecision? = None
  let keys = [
    "dry", "wet", "length", "gtype", "irnorm", "irlink", "irgain", "irfmt",
    "maxir", "response", "channel", "size", "rate", "minp", "maxp", "nbirs",
    "ir", "precision", "irload",
  ]
  for pair in awf_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "dry" => dry_gain = awf_float_number(filter, key, value, 0.0, 10.0)
      "wet" => wet_gain = awf_float_number(filter, key, value, 0.0, 10.0)
      "length" => length = awf_float_number(filter, key, value, 0.0, 1.0)
      "gtype" => ignore(awf_filter_integer(filter, key, value, -1, 4))
      "irnorm" => ir_norm = awf_float_number(filter, key, value, -1.0, 2.0)
      "irlink" => ir_link = awf_effect_flag(filter, key, value)
      "irgain" => ir_gain = awf_float_number(filter, key, value, 0.0, 1.0)
      "irfmt" =>
        ir_format = match value {
          "mono" | "0" => AFirMono
          "input" | "1" => AFirInput
          _ => fail("restricted: unsupported \{filter} irfmt \{value}")
        }
      "maxir" =>
        max_ir_len = awf_float_number(filter, key, value, 0.1, 60.0)
      "response" => ignore(awf_effect_flag(filter, key, value))
      "channel" => ignore(awf_filter_integer(filter, key, value, 0, 1024))
      "size" | "rate" => {
        guard value != "" else {
          fail("restricted: \{filter} \{key} needs a value")
        }
      }
      "minp" => minp = awf_filter_integer(filter, key, value, 1, 65536)
      "maxp" => maxp = awf_filter_integer(filter, key, value, 8, 65536)
      "nbirs" => {
        guard awf_filter_integer(filter, key, value, 1, 32) == 1 else {
          fail("restricted: afir supports nbirs=1 only")
        }
      }
      "ir" => {
        guard awf_filter_integer(filter, key, value, 0, 31) == 0 else {
          fail("restricted: afir supports ir=0 only")
        }
      }
      "precision" =>
        precision = match value {
          "auto" | "0" => None
          "float" | "1" => Some(Float)
          "double" | "2" => Some(Double)
          _ => fail("restricted: unsupported \{filter} precision \{value}")
        }
      "irload" => {
        guard value == "init" ||
          value == "access" ||
          value == "0" ||
          value == "1" else {
          fail("restricted: unsupported \{filter} irload \{value}")
        }
      }
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  AwfAFir({
    dry_gain,
    wet_gain,
    length,
    ir_norm,
    ir_link,
    ir_gain,
    ir_format,
    max_ir_len,
    minp,
    maxp,
    precision,
  })
}

///|
fn awf_parse_headphone(options : String) -> AwfOp raise {
  let filter = "headphone"
  let mut map = ""
  let mut map_set = false
  let mut gain = Float::from_double(0.0)
  let mut lfe_gain = Float::from_double(0.0)
  let mut kind : HeadphoneType = HeadphoneFrequency
  let mut size = 1024
  let mut hrir_format : HeadphoneHrirFormat = HrirStereo
  let keys = ["map", "gain", "lfe", "type", "size", "hrir"]
  for pair in awf_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "map" => {
        map = value
        map_set = true
      }
      "gain" =>
        gain = Float::from_double(
          awf_number(filter, key, value, -20.0, 40.0),
        )
      "lfe" =>
        lfe_gain = Float::from_double(
          awf_number(filter, key, value, -20.0, 40.0),
        )
      "type" =>
        kind = match value {
          "time" | "0" => HeadphoneTime
          "freq" | "1" => HeadphoneFrequency
          _ => fail("restricted: unsupported \{filter} type \{value}")
        }
      "size" => size = awf_filter_integer(filter, key, value, 1024, 96000)
      "hrir" =>
        hrir_format = match value {
          "stereo" | "0" => HrirStereo
          "multich" | "1" => HrirMultiChannel
          _ => fail("restricted: unsupported \{filter} hrir \{value}")
        }
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  guard map_set && map != "" else {
    fail("restricted: headphone requires map")
  }
  AwfHeadphone({ map, gain, lfe_gain, kind, size, hrir_format })
}
///|
fn awf_is_multi_output(op : AwfOp) -> Bool {
  match op {
    AwfChannelSplit(_, _, _) | AwfACrossover(_) => true
    _ => false
  }
}

///|
fn awf_is_arnndn(op : AwfOp) -> Bool {
  match op {
    AwfArnndn(_) => true
    _ => false
  }
}

///|
fn awf_layout_bits(layout : UInt32) -> Array[Int] {
  let bits = []
  for bit in 0..<32 {
    if ((layout >> bit) & 1U) == 1U {
      bits.push(bit)
    }
  }
  bits
}

///|
fn awf_parse_channelsplit(options : String) -> AwfOp raise {
  let filter = "channelsplit"
  let mut layout = AV_CH_LAYOUT_STEREO
  let mut channels = "all"
  for pair in awf_effect_options(filter, options, ["channel_layout", "channels"]) {
    let (key, value) = pair
    match key {
      "channel_layout" =>
        match av_channel_list_from_string(value) {
          Some(bits) => {
            let mut mask = 0U
            for bit in bits {
              mask = mask | (1U << bit)
            }
            layout = mask
          }
          None =>
            fail(
              "restricted: unable to parse channelsplit \"channel_layout\" option value \"\{value}\" as channel layout",
            )
        }
      "channels" => channels = value
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  let requested = if channels == "all" {
    None
  } else {
    match av_channel_list_from_string(channels) {
      Some(bits) => Some(bits)
      None =>
        fail(
          "restricted: unable to parse channelsplit \"channels\" option value \"\{channels}\" as channel layout",
        )
    }
  }
  let layout_bits = awf_layout_bits(layout)
  let map = match requested {
    Some(bits) =>
      match av_channelsplit_map(layout, bits) {
        Ok(value) => value
        Err(error) => fail("restricted: channelsplit: \{error}")
      }
    None => Array::makei(layout_bits.length(), i => i)
  }
  let outputs = Array::makei(map.length(), i => layout_bits[map[i]])
  for i in 0..<outputs.length() {
    guard outputs.search(outputs[i]) is Some(first) && first == i else {
      fail(
        "restricted: channelsplit: \{av_channel_name(outputs[i])} is requested more than once; the output files would collide",
      )
    }
  }
  AwfChannelSplit(layout, map, outputs)
}

///|
fn awf_is_space(char : UInt16) -> Bool {
  char == ' ' ||
  char == '\t' ||
  char == '\n' ||
  char == '\r' ||
  char.to_uint() == 0x0bU ||
  char.to_uint() == 0x0cU
}

///|
fn awf_trim_start(text : String) -> String {
  let mut start = 0
  while start < text.length() && awf_is_space(text[start]) {
    start += 1
  }
  text[start:].to_owned()
}

///|
fn awf_leading_float(text : String) -> (Double, String)? {
  let trimmed = awf_trim_start(text)
  let mut end = trimmed.length()
  while end > 0 {
    let parsed = Ok(@string.parse_double(trimmed[:end].to_owned())) catch {
      error => Err(error)
    }
    match parsed {
      Ok(value) => return Some((value, trimmed[end:].to_owned()))
      Err(_) => end -= 1
    }
  }
  None
}

///|
fn awf_split_tokens(text : String) -> Array[String] {
  let tokens = []
  let mut token = ""
  for char in text {
    if char == ' ' || char == '|' {
      if token != "" {
        tokens.push(token)
        token = ""
      }
    } else {
      token = token + char.to_string()
    }
  }
  if token != "" {
    tokens.push(token)
  }
  tokens
}

///|
fn awf_parse_acrossover(options : String) -> AwfOp raise {
  let filter = "acrossover"
  let mut split = "500"
  let mut order = 1
  let mut level = 1.0
  let mut gain = "1.f"
  let mut precision : AudioBiquadPrecision? = None
  for
    pair in awf_effect_options(filter, options, [
      "split", "order", "level", "gain", "precision",
    ]) {
    let (key, value) = pair
    match key {
      "split" => split = value
      "order" =>
        order = match value {
          "2nd" => 0
          "4th" => 1
          "6th" => 2
          "8th" => 3
          "10th" => 4
          "12th" => 5
          "14th" => 6
          "16th" => 7
          "18th" => 8
          "20th" => 9
          _ => awf_filter_integer(filter, key, value, 0, 9)
        }
      "level" => level = awf_number(filter, key, value, 0.0, 1.0)
      "gain" => gain = value
      "precision" =>
        precision = match value {
          "auto" | "0" => None
          "float" | "1" => Some(Float)
          "double" | "2" => Some(Double)
          _ =>
            fail(
              "restricted: acrossover precision expects auto, float or double",
            )
        }
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  let splits : Array[Double] = []
  for arg in awf_split_tokens(split) {
    if splits.length() == 16 {
      break
    }
    let value = match awf_leading_float(arg) {
      Some(found) => found.0
      None =>
        fail(
          "restricted: acrossover: Invalid syntax for frequency[\{splits.length()}].",
        )
    }
    let value = Float::from_double(value).to_double()
    guard value > 0.0 && value.is_finite() else {
      fail(
        "restricted: acrossover: Frequency \{value} must be a positive finite number.",
      )
    }
    if splits.length() > 0 && value <= splits[splits.length() - 1] {
      fail(
        "restricted: acrossover: Frequency \{value} must be in increasing order.",
      )
    }
    splits.push(value)
  }
  let raw_gains : Array[Float] = []
  for arg in awf_split_tokens(gain) {
    if raw_gains.length() == 17 {
      break
    }
    let (value, rest) = match awf_leading_float(arg) {
      Some(found) => found
      None =>
        fail(
          "restricted: acrossover: Invalid syntax for gain[\{raw_gains.length()}].",
        )
    }
    let gain_value = Float::from_double(value)
    let gain_value = if awf_trim_start(rest).has_prefix("dB") {
      av_expf(
        Float::from_double(gain_value.to_double() * 2.302585092994046 / 20.0),
      )
    } else {
      gain_value
    }
    guard gain_value.to_double().is_finite() else {
      fail("restricted: acrossover: Gain \{value} must be finite.")
    }
    raw_gains.push(gain_value)
  }
  let bands = splits.length() + 1
  let gains = Array::makei(bands, i => {
    match raw_gains.get(i) {
      Some(value) => value
      None => Float::from_double(1.0)
    }
  })
  AwfACrossover({
    splits,
    order,
    level_in: Float::from_double(level),
    gains,
    precision,
  })
}

///|
fn awf_parse_arnndn(options : String) -> AwfOp raise {
  let filter = "arnndn"
  let mut mix = Float::from_double(1.0)
  for pair in awf_effect_options(filter, options, ["mix"]) {
    let (key, value) = pair
    match key {
      "mix" =>
        mix = Float::from_double(awf_number(filter, key, value, -1.0, 1.0))
      "model" | "m" =>
        fail(
          "restricted: arnndn takes its model from the sidechain input, not the model option",
        )
      _ => fail("restricted: unsupported \{filter} option \{key}")
    }
  }
  AwfArnndn(mix)
}
