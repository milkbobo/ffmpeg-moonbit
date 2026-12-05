///|
/// Black-box tests for the FFmpeg ffconcat script demuxer.

///|
fn concat_le16(out : Array[Byte], value : Int32) -> Unit {
  out.push(value.to_byte())
  out.push((value >> 8).to_byte())
}

///|
fn concat_le32(out : Array[Byte], value : Int32) -> Unit {
  concat_le16(out, value & 0xFFFF)
  concat_le16(out, (value >> 16) & 0xFFFF)
}

///|
fn concat_wav(samples : Array[Int16]) -> Bytes {
  let out : Array[Byte] = []
  for c in "RIFF" {
    out.push(c.to_int().to_byte())
  }
  concat_le32(out, 36 + samples.length() * 2)
  for c in "WAVEfmt " {
    out.push(c.to_int().to_byte())
  }
  concat_le32(out, 16)
  concat_le16(out, 1)
  concat_le16(out, 1)
  concat_le32(out, 44100)
  concat_le32(out, 88200)
  concat_le16(out, 2)
  concat_le16(out, 16)
  for c in "data" {
    out.push(c.to_int().to_byte())
  }
  concat_le32(out, samples.length() * 2)
  for sample in samples {
    concat_le16(out, sample.to_int())
  }
  Bytes::from_array(out)
}

///|
fn concat_fetch(a : Bytes, b : Bytes) -> MediaFetch {
  media_fetch_from_map({ "a.wav": a, "b.wav": b })
}

///|
test "concat: joins WAV packets and applies file-relative duration" {
  let script = "ffconcat version 1.0\nfile a.wav\nduration 0.5\nfile b.wav\nduration 0.5\n"
  let demux = av_concat_open(
    @utf8.encode(script),
    filename="list.ffconcat",
    fetch=concat_fetch(
      concat_wav(Array::makei(4410, _ => (100 : Int16))),
      concat_wav(Array::makei(4410, _ => (200 : Int16))),
    ),
  ).unwrap()
  assert_eq(demux.streams().length(), 1)
  assert_eq(demux.streams()[0].codec_id, "pcm_s16le")
  assert_eq(demux.duration_seconds(), Some(1.0))
  assert_eq(demux.next_packet().unwrap().pts, 0L)
  assert_eq(demux.next_packet().unwrap().pts, 4096L)
  assert_eq(demux.next_packet().unwrap().pts, 22050L)
  assert_eq(demux.next_packet().unwrap().pts, 26146L)
  assert_true(demux.next_packet() is None)
  assert_true(demux.seek(0.55))
  assert_eq(demux.next_packet().unwrap().pts, 26146L)
}

///|
test "concat: inpoint/outpoint trim and unsafe paths are rejected" {
  let resources = concat_fetch(
    concat_wav(Array::makei(44100, _ => (1 : Int16))),
    concat_wav([2]),
  )
  let script = "ffconcat version 1.0\nfile a.wav\ninpoint 0.25\noutpoint 0.75\n"
  let demux = av_concat_open(
    @utf8.encode(script),
    filename="list.ffconcat",
    fetch=resources,
  ).unwrap()
  assert_eq(demux.duration_seconds(), Some(0.5))
  assert_eq(demux.next_packet().unwrap().pts, 1263L)
  for _ in 0..<5 {
    assert_true(demux.next_packet() is Some(_))
  }
  assert_true(demux.next_packet() is None)
  assert_true(
    av_concat_open(
      @utf8.encode("ffconcat version 1.0\nfile ../a.wav\n"),
      filename="list.ffconcat",
      fetch=resources,
    )
    is Err(_),
  )
}

///|
test "concat: probe and unified playback use the resource callback" {
  let script = "ffconcat version 1.0\nfile a.wav\nfile b.wav\n"
  let resources = concat_fetch(concat_wav([1, 2]), concat_wav([3, 4]))
  let (format, score) = av_probe_input_format(
    ProbeData::new(@utf8.encode(script), filename="list.ffconcat"),
  )
  assert_true(
    match format {
      Some(FormatId::Concat) => true
      _ => false
    },
  )
  assert_eq(score, probe_score_max)
  let media = MediaFile::open(
    @utf8.encode(script),
    filename="list.ffconcat",
    fetch=Some(resources),
  )
  assert_eq(media.format_name(), "concat")
  assert_eq(media.streams()[0].sample_rate, 44100)
  assert_eq(
    media.next_packet().unwrap().data,
    concat_wav([1, 2])[44:].to_owned(),
  )
  assert_eq(
    media.next_packet().unwrap().data,
    concat_wav([3, 4])[44:].to_owned(),
  )
}
