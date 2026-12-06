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
priv enum PcmEdit {
  Trim(PcmEditAmount?, PcmTrimEnd?)
  Delay(Array[PcmEditAmount], repeat_last~ : Bool)
  Pad(PcmEditAmount, minimum~ : Bool)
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
fn decode_audio_parse_edits(value : String) -> Array[PcmEdit] raise {
  let edits = []
  for filter in value.split(",") {
    let name = filter.to_owned()
    let (name, options) = if name == "atrim" {
      (name, "")
    } else {
      pcm_filter_option(name)
    }
    let edit = match name {
      "atrim" => pcm_parse_trim(options)
      "adelay" => pcm_parse_delay(options)
      "apad" => pcm_parse_padding(options)
      _ => fail("decode-audio: unsupported audio filter \{filter}")
    }
    edits.push(edit)
  }
  edits
}

///|
fn decode_audio_apply_edits(
  audio : @avf.DecodedAudio,
  edits : Array[PcmEdit],
) -> @avf.DecodedAudio raise {
  if edits.is_empty() {
    return audio
  }
  let rate = audio.sample_rate()
  guard rate > 0 else {
    fail("decode-audio: audio filters need a positive sample rate")
  }
  let mut samples = audio.samples()
  for edit in edits {
    let result = match edit {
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
    }
    samples = match result {
      Ok(samples) => samples
      Err(error) => fail("decode-audio: \{error}")
    }
  }
  audio.with_pcm_samples(samples)
}
