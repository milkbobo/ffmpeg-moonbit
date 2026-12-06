///|
fn decode_audio_input(
  path : String,
  g722_bits~ : Int32,
  g726_bits~ : Int32,
  aptx_rate~ : Int32,
  tta_verify_crc~ : Bool,
  seek~ : Double?,
) -> @avf.DecodedAudio raise {
  let data = @fs.read_file_to_bytes(path)
  let fetch = @avf.media_fetch_local(path, full => {
    try @fs.read_file_to_bytes(full) |> Ok catch {
      _ => Err("cannot read \{full}")
    }
  })
  @avf.decode_audio_file(
    data,
    filename=path,
    g726_bits~,
    g722_bits~,
    aptx_rate~,
    tta_verify_crc~,
    fetch=Some(fetch),
    seek_seconds=seek,
  ) catch {
    error => fail("decode-audio: \{path}: \{error.message()}")
  }
}

///|
fn decode_audio_fade_seconds(text : String) -> Double raise {
  let seconds = @string.parse_double(text) catch {
    _ => fail("decode-audio: invalid fade duration \{text}")
  }
  guard seconds.is_finite() && seconds > 0.0 else {
    fail("decode-audio: fade duration must be positive and finite")
  }
  seconds
}

///|
fn decode_audio_curve(name : String) -> @avfilter.FadeCurve raise {
  match @avfilter.FadeCurve::from_name(name) {
    Some(curve) => curve
    None => fail("decode-audio: unknown FFmpeg fade curve \{name}")
  }
}

///|
fn decode_audio_parse_fade(
  value : String,
) -> (Double, @avfilter.FadeCurve) raise {
  let parts = value.split(":").map(part => part.to_owned()).collect()
  match parts {
    [seconds] => (decode_audio_fade_seconds(seconds), Linear)
    [seconds, name] =>
      (decode_audio_fade_seconds(seconds), decode_audio_curve(name))
    _ => fail("decode-audio: fade expects SECONDS[:CURVE]")
  }
}

///|
fn decode_audio_parse_crossfade(
  value : String,
) -> (Double, @avfilter.FadeCurve, @avfilter.FadeCurve) raise {
  let parts = value.split(":").map(part => part.to_owned()).collect()
  match parts {
    [seconds] => (decode_audio_fade_seconds(seconds), Linear, Linear)
    [seconds, name] => {
      let curve = decode_audio_curve(name)
      (decode_audio_fade_seconds(seconds), curve, curve)
    }
    [seconds, out_name, in_name] =>
      (
        decode_audio_fade_seconds(seconds),
        decode_audio_curve(out_name),
        decode_audio_curve(in_name),
      )
    _ => fail("decode-audio: crossfade expects SECONDS[:OUT_CURVE[:IN_CURVE]]")
  }
}

///|
fn decode_audio_fade_samples(seconds : Double, rate : Int32) -> Int32 raise {
  let count = (seconds * rate.to_double() + 0.5).floor()
  guard count >= 1.0 && count <= 2147483647.0 else {
    fail("decode-audio: fade duration does not fit in a positive sample count")
  }
  count.to_int()
}

///|
fn decode_audio_join(
  first : @avf.DecodedAudio,
  second : @avf.DecodedAudio,
  transition : (Double, @avfilter.FadeCurve, @avfilter.FadeCurve),
  overlap : Bool,
) -> @avf.DecodedAudio raise {
  guard first.channels() == second.channels() &&
    (
      first.channel_mask == 0U ||
      second.channel_mask == 0U ||
      first.channel_mask == second.channel_mask
    ) else {
    fail("decode-audio: crossfade needs identical channel layouts")
  }
  let second = second.resample_to(first.sample_rate()) catch {
    error => fail("decode-audio: \{error.message()}")
  }
  let (seconds, out_curve, in_curve) = transition
  let duration = decode_audio_fade_samples(seconds, first.sample_rate())
  let samples = match
    @avfilter.audio_crossfade(
      first.samples(),
      second.samples(),
      duration~,
      out_curve~,
      in_curve~,
      overlap~,
    ) {
    Ok(samples) => samples
    Err(error) => fail("decode-audio: \{error}")
  }
  let read_error = match (first.read_error(), second.read_error()) {
    ("", message) | (message, "") => message
    (left, right) => "first input: \{left}\nsecond input: \{right}"
  }
  first.with_pcm_samples(samples, read_error~)
}

///|
fn decode_audio_apply_fades(
  audio : @avf.DecodedAudio,
  head : (Double, @avfilter.FadeCurve)?,
  tail : (Double, @avfilter.FadeCurve)?,
) -> @avf.DecodedAudio raise {
  if head is None && tail is None {
    return audio
  }
  let samples = audio.samples()
  guard samples.get(0) is Some(first) && first.length() > 0 else {
    return audio
  }
  let rate = audio.sample_rate()
  if head is Some((seconds, curve)) {
    let duration = decode_audio_fade_samples(seconds, rate)
    match
      @avfilter.audio_fade_curve(samples, FadeIn, start=0, duration~, curve~) {
      Ok(_) => ()
      Err(error) => fail("decode-audio: \{error}")
    }
  }
  if tail is Some((seconds, curve)) {
    let duration = decode_audio_fade_samples(seconds, rate).min(first.length())
    let start = first.length() - duration
    match
      @avfilter.audio_fade_curve(samples, FadeOut, start~, duration~, curve~) {
      Ok(_) => ()
      Err(error) => fail("decode-audio: \{error}")
    }
  }
  audio.with_pcm_samples(samples)
}
