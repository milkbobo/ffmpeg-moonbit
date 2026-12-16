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

///|
fn pcm_parse_silencedetect(options : String) -> PcmEdit raise {
  let filter = "silencedetect"
  let mut noise = 0.001
  let mut duration : PcmEditAmount = Microseconds(2000000L)
  let mut mono = false
  let keys = ["noise", "duration", "mono"]
  for pair in pcm_effect_options(filter, options, keys) {
    let (key, value) = pair
    match key {
      "n" | "noise" =>
        noise = pcm_filter_number(filter, key, value, 0.0, 1.0e308)
      "d" | "duration" => {
        let amount = pcm_edit_seconds(value)
        match amount {
          Microseconds(time) =>
            if time < 0L || time > 86400000000L {
              fail(
                "decode-audio: silencedetect duration must be between 0 and 86400000000 microseconds",
              )
            }
          _ => ()
        }
        duration = amount
      }
      "mono" | "m" => mono = pcm_parse_bool(filter, value)
      _ => fail("decode-audio: unsupported \{filter} option \{key}")
    }
  }
  SilenceDetect(noise~, duration~, mono~)
}

///|
fn decode_audio_silencedetect_apply(
  samples : Array[Array[Double]],
  rate : Int32,
  noise : Double,
  duration : PcmEditAmount,
  mono : Bool,
) -> Unit raise {
  guard rate > 0 else {
    fail("decode-audio: silencedetect needs a positive sample rate")
  }
  let minimum_samples = duration.samples(rate)
  let intervals = match
    @avfilter.audio_detect_silence(
      samples,
      minimum_samples~,
      noise~,
      per_channel=mono,
    ) {
    Ok(value) => value
    Err(error) => fail("decode-audio: \{error}")
  }
  let effective_minimum = if minimum_samples > 0L { minimum_samples } else { 1L }
  let events : Array[(Int64, Int32, String)] = []
  for interval in intervals {
    let channel = match interval.channel {
      Some(index) => index
      None => 0
    }
    let prefix = match interval.channel {
      Some(index) => "channel: \{index} | "
      None => ""
    }
    let start_frame = interval.start_sample + effective_minimum - 1L
    events.push((
      start_frame,
      channel,
      prefix + "silence_start: " +
      pcm_ts_time(interval.start_sample, rate),
    ))
    events.push((
      interval.end_sample,
      channel,
      prefix + "silence_end: " + pcm_ts_time(interval.end_sample, rate) +
      " | silence_duration: " +
      pcm_ts_time(interval.end_sample - interval.start_sample, rate),
    ))
  }
  events.sort_by((a, b) => {
    if a.0 != b.0 {
      a.0.compare(b.0)
    } else {
      a.1.compare(b.1)
    }
  })
  for event in events {
    pcm_stat_log("silencedetect", event.2)
  }
}
