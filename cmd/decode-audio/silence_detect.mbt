///|
fn decode_audio_silence_noise(text : String) -> Double raise {
  let decibels = text.to_lower().has_suffix("db")
  let numeric = if decibels {
    text[:text.length() - 2].to_owned()
  } else {
    text
  }
  let value = @string.parse_double(numeric) catch {
    _ => fail("decode-audio: invalid silence threshold \{text}")
  }
  guard value.is_finite() else {
    fail("decode-audio: silence threshold must be finite")
  }
  let noise = if decibels { @avu.av_pow(10.0, value / 20.0) } else { value }
  guard noise >= 0.0 && noise.is_finite() else {
    fail("decode-audio: silence tolerance must be finite and nonnegative")
  }
  noise
}

///|
fn decode_audio_parse_silence(value : String) -> (Double, Double) raise {
  let parts = value.split(":").map(part => part.to_owned()).collect()
  let (seconds, noise) = match parts {
    [seconds] => (seconds, 0.001)
    [seconds, noise] => (seconds, decode_audio_silence_noise(noise))
    _ => fail("decode-audio: --silencedetect expects SECONDS[:NOISE]")
  }
  let duration = @string.parse_double(seconds) catch {
    _ => fail("decode-audio: invalid silence duration \{seconds}")
  }
  guard duration >= 0.0 && duration <= 86400.0 else {
    fail("decode-audio: silence duration must be in 0..86400 seconds")
  }
  (duration, noise)
}

///|
fn decode_audio_silence_summary(
  audio : @avf.DecodedAudio,
  options : (Double, Double)?,
  per_channel : Bool,
) -> String raise {
  let base = audio.summary_json()
  guard options is Some((seconds, noise)) else { return base }
  let rate = audio.sample_rate()
  guard rate > 0 else {
    fail("decode-audio: silence detection needs a positive sample rate")
  }
  let minimum_samples = (seconds * rate.to_double() + 0.5).floor().to_int64()
  let intervals = match
    @avfilter.audio_detect_silence(
      audio.samples(),
      minimum_samples~,
      noise~,
      per_channel~,
    ) {
    Ok(intervals) => intervals
    Err(error) => fail("decode-audio: \{error}")
  }
  guard @json.parse(base) is Object(fields) else {
    fail("decode-audio: invalid audio summary")
  }
  let samples_per_second = rate.to_double()
  fields["silence_intervals"] = Json::array(
    intervals.map(interval => {
      let start = interval.start_sample
      let end = interval.end_sample
      let channel : Json = match interval.channel {
        Some(index) => Json::number(index.to_double())
        None => Json::null()
      }
      {
        "channel": channel,
        "start_sample": Json::number(start.to_double(), repr=start.to_string()),
        "end_sample": Json::number(end.to_double(), repr=end.to_string()),
        "start_seconds": Json::number(start.to_double() / samples_per_second),
        "end_seconds": Json::number(end.to_double() / samples_per_second),
        "duration_seconds": Json::number(
          (end - start).to_double() / samples_per_second,
        ),
      }
    }),
  )
  Json::object(fields).stringify(indent=2)
}
