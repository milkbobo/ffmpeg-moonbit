///|
/// SRT and WebVTT against FFmpeg 9.0.3. The reference files are in
/// scratch/sub_ref/gen.sh: an SRT file with two-line events, a positioned
/// event, a period as the millisecond separator, text lines that look like
/// event numbers, an event out of order, a duplicate and a missing final blank
/// line; the same with CRLF line ends and with a byte order mark; and a WebVTT
/// file with header text, STYLE, NOTE and REGION blocks, identifiers and cue
/// settings. The `out_` files are FFmpeg's `-c:s copy` of each; the (pts,
/// duration) rows are its `ffprobe -show_packets`.

///|
let sub_ref_ref_srt_b64 = b"MQowMDowMDowMSwwMDAgLS0+IDAwOjAwOjAzLDUwMApGaXJzdCBldmVudCwKdHdvIGxpbmVzLgoKMgowMDowMDowNCwwMDAgLS0+IDAwOjAwOjA1LDI1MCAgWDE6MTIgWDI6MzQwIFkxOjMwIFkyOjgwClBvc2l0aW9uZWQgZXZlbnQKCiAgICAzCjAwOjAwOjA2LjUwMCAtLT4gMDA6MDA6MDcsMjUwCkEgcGVyaW9kIGFzIHRoZSBtaWxsaXNlY29uZCBzZXBhcmF0b3IKCjQKMDA6MDA6MDgsMDAwIC0tPiAwMDowMDowOSwwMDAKMTk2OSB3YXMgYSB5ZWFyCjE5NjkKCjUKMDA6MDA6MDMsNTAwIC0tPiAwMDowMDowNCwwMDAKT3V0IG9mIG9yZGVyIGluIHRoZSBmaWxlCgo2CjAwOjAwOjEwLDAwMCAtLT4gMDA6MDA6MTEsMDAwCkRyb3BwZWQ6IGEgZHVwbGljYXRlCgo2CjAwOjAwOjEwLDAwMCAtLT4gMDA6MDA6MTEsMDAwCkRyb3BwZWQ6IGEgZHVwbGljYXRlCgo3CjAwOjAwOjEyLDAwMCAtLT4gMDA6MDA6MTMsMDAwCuS4reaWh+Wtl+W5le+8muS9oOWlve+8jOS4lueVjAo8aT5pdGFsaWM8L2k+ICYgPGI+Ym9sZDwvYj4KCjgKMDA6MDE6MDAsMDAwIC0tPiAwMDowMTowMiwwMDAKVGhpcyBldmVudCBoYXMgbm8gY2xvc2luZyBibGFuayBsaW5lCg=="

let sub_ref_ref_vtt_b64 = b"V0VCVlRUIC0gc29tZSBoZWFkZXIgdGV4dApLaW5kOiBjYXB0aW9ucwpMYW5ndWFnZTogemgKClNUWUxFCjo6Y3VlIHsgY29sb3I6IHJlZCB9CgpOT1RFCkEgY29tbWVudApzcGFubmluZyB0d28gbGluZXMuCgpSRUdJT04KaWQ6ZnJlZCB3aWR0aDo1MCUKCmludHJvCjAwOjAxLjAwMCAtLT4gMDA6MDMuNTAwIGFsaWduOnN0YXJ0IHBvc2l0aW9uOjAlCkhlbGxvICYgd2VsY29tZSwKc2Vjb25kIGxpbmUuCgowMDowMDowNC4wMDAgLS0+IDAwOjA1LjI1MCBsaW5lOjAlCldpdGhvdXQgYW4gaWRlbnRpZmllciwgYSBsb25nZXIgdGltZQoKemgKMDE6MDA6MDIuMjUwIC0tPiAwMTowMDowMy4wMDAK5Lit5paH5a2X5bmVCjx2IFJvZ2VyPuivtOivneS6ujwvdj4KCk5PVEUgb25lIGxpbmUK"

let sub_ref_crlf_srt_b64 = b"MQ0KMDA6MDA6MDEsMDAwIC0tPiAwMDowMDowMyw1MDANCkZpcnN0IGV2ZW50LA0KdHdvIGxpbmVzLg0KDQoyDQowMDowMDowNCwwMDAgLS0+IDAwOjAwOjA1LDI1MCAgWDE6MTIgWDI6MzQwIFkxOjMwIFkyOjgwDQpQb3NpdGlvbmVkIGV2ZW50DQoNCiAgICAzDQowMDowMDowNi41MDAgLS0+IDAwOjAwOjA3LDI1MA0KQSBwZXJpb2QgYXMgdGhlIG1pbGxpc2Vjb25kIHNlcGFyYXRvcg0KDQo0DQowMDowMDowOCwwMDAgLS0+IDAwOjAwOjA5LDAwMA0KMTk2OSB3YXMgYSB5ZWFyDQoxOTY5DQoNCjUNCjAwOjAwOjAzLDUwMCAtLT4gMDA6MDA6MDQsMDAwDQpPdXQgb2Ygb3JkZXIgaW4gdGhlIGZpbGUNCg0KNg0KMDA6MDA6MTAsMDAwIC0tPiAwMDowMDoxMSwwMDANCkRyb3BwZWQ6IGEgZHVwbGljYXRlDQoNCjYNCjAwOjAwOjEwLDAwMCAtLT4gMDA6MDA6MTEsMDAwDQpEcm9wcGVkOiBhIGR1cGxpY2F0ZQ0KDQo3DQowMDowMDoxMiwwMDAgLS0+IDAwOjAwOjEzLDAwMA0K5Lit5paH5a2X5bmV77ya5L2g5aW977yM5LiW55WMDQo8aT5pdGFsaWM8L2k+ICYgPGI+Ym9sZDwvYj4NCg0KOA0KMDA6MDE6MDAsMDAwIC0tPiAwMDowMTowMiwwMDANClRoaXMgZXZlbnQgaGFzIG5vIGNsb3NpbmcgYmxhbmsgbGluZQ0K"

let sub_ref_bom_srt_b64 = b"77u/MQowMDowMDowMSwwMDAgLS0+IDAwOjAwOjAzLDUwMApGaXJzdCBldmVudCwKdHdvIGxpbmVzLgoKMgowMDowMDowNCwwMDAgLS0+IDAwOjAwOjA1LDI1MCAgWDE6MTIgWDI6MzQwIFkxOjMwIFkyOjgwClBvc2l0aW9uZWQgZXZlbnQKCiAgICAzCjAwOjAwOjA2LjUwMCAtLT4gMDA6MDA6MDcsMjUwCkEgcGVyaW9kIGFzIHRoZSBtaWxsaXNlY29uZCBzZXBhcmF0b3IKCjQKMDA6MDA6MDgsMDAwIC0tPiAwMDowMDowOSwwMDAKMTk2OSB3YXMgYSB5ZWFyCjE5NjkKCjUKMDA6MDA6MDMsNTAwIC0tPiAwMDowMDowNCwwMDAKT3V0IG9mIG9yZGVyIGluIHRoZSBmaWxlCgo2CjAwOjAwOjEwLDAwMCAtLT4gMDA6MDA6MTEsMDAwCkRyb3BwZWQ6IGEgZHVwbGljYXRlCgo2CjAwOjAwOjEwLDAwMCAtLT4gMDA6MDA6MTEsMDAwCkRyb3BwZWQ6IGEgZHVwbGljYXRlCgo3CjAwOjAwOjEyLDAwMCAtLT4gMDA6MDA6MTMsMDAwCuS4reaWh+Wtl+W5le+8muS9oOWlve+8jOS4lueVjAo8aT5pdGFsaWM8L2k+ICYgPGI+Ym9sZDwvYj4KCjgKMDA6MDE6MDAsMDAwIC0tPiAwMDowMTowMiwwMDAKVGhpcyBldmVudCBoYXMgbm8gY2xvc2luZyBibGFuayBsaW5lCg=="

let sub_ref_out_srt_srt_b64 = b"MQowMDowMDowMSwwMDAgLS0+IDAwOjAwOjAzLDUwMApGaXJzdCBldmVudCwKdHdvIGxpbmVzLgoKMgowMDowMDowMyw1MDAgLS0+IDAwOjAwOjA0LDAwMApPdXQgb2Ygb3JkZXIgaW4gdGhlIGZpbGUKCjMKMDA6MDA6MDQsMDAwIC0tPiAwMDowMDowNSwyNTAgIFgxOjAxMiBYMjozNDAgWTE6MDMwIFkyOjA4MApQb3NpdGlvbmVkIGV2ZW50Cgo0CjAwOjAwOjA2LDUwMCAtLT4gMDA6MDA6MDcsMjUwCkEgcGVyaW9kIGFzIHRoZSBtaWxsaXNlY29uZCBzZXBhcmF0b3IKCjUKMDA6MDA6MDgsMDAwIC0tPiAwMDowMDowOSwwMDAKMTk2OSB3YXMgYSB5ZWFyCjE5NjkKCjYKMDA6MDA6MTAsMDAwIC0tPiAwMDowMDoxMSwwMDAKRHJvcHBlZDogYSBkdXBsaWNhdGUKCjcKMDA6MDA6MTIsMDAwIC0tPiAwMDowMDoxMywwMDAK5Lit5paH5a2X5bmV77ya5L2g5aW977yM5LiW55WMCjxpPml0YWxpYzwvaT4gJiA8Yj5ib2xkPC9iPgoKOAowMDowMTowMCwwMDAgLS0+IDAwOjAxOjAyLDAwMApUaGlzIGV2ZW50IGhhcyBubyBjbG9zaW5nIGJsYW5rIGxpbmUKCg=="

let sub_ref_out_vtt_vtt_b64 = b"V0VCVlRUCgppbnRybwowMDowMS4wMDAgLS0+IDAwOjAzLjUwMCBhbGlnbjpzdGFydCBwb3NpdGlvbjowJQpIZWxsbyAmIHdlbGNvbWUsCnNlY29uZCBsaW5lLgoKMDA6MDQuMDAwIC0tPiAwMDowNS4yNTAgbGluZTowJQpXaXRob3V0IGFuIGlkZW50aWZpZXIsIGEgbG9uZ2VyIHRpbWUKCnpoCjAxOjAwOjAyLjI1MCAtLT4gMDE6MDA6MDMuMDAwCuS4reaWh+Wtl+W5lQo8diBSb2dlcj7or7Tor53kuro8L3Y+Cg=="

let sub_ref_ref_srt_rows : Array[(Int64, Int64)] = [(1000L, 2500L), (3500L, 500L), (4000L, 1250L), (6500L, 750L), (8000L, 1000L), (10000L, 1000L), (12000L, 1000L), (60000L, 2000L)]

let sub_ref_ref_vtt_rows : Array[(Int64, Int64)] = [(1000L, 2500L), (4000L, 1250L), (3602250L, 750L)]





///|
fn sub_ref(name : String) -> Bytes raise {
  let b64 = match name {
    "ref.srt" => sub_ref_ref_srt_b64
    "ref.vtt" => sub_ref_ref_vtt_b64
    "crlf.srt" => sub_ref_crlf_srt_b64
    "bom.srt" => sub_ref_bom_srt_b64
    "out_srt.srt" => sub_ref_out_srt_srt_b64
    "out_vtt.vtt" => sub_ref_out_vtt_vtt_b64
    _ => fail("no such reference: \{name}")
  }
  @libavutil.av_base64_decode(b64, 65536).unwrap()
}

///|
fn sub_check_times(cues : Array[TextCue], rows : Array[(Int64, Int64)]) -> Unit raise {
  assert_eq(cues.length(), rows.length())
  for i, cue in cues {
    assert_eq(cue.pts, rows[i].0)
    assert_eq(cue.duration, rows[i].1)
  }
}

///|
test "srt: FFmpeg's file parses to its packet table and writes its output" {
  let data = sub_ref("ref.srt")
  assert_eq(av_srt_probe(data), probe_score_max)
  let cues = av_srt_parse(data).unwrap()
  sub_check_times(cues, sub_ref_ref_srt_rows)
  // the events are in time order whatever the file order
  assert_eq(cues[0].text, "First event,\ntwo lines.")
  assert_eq(cues[1].text, "Out of order in the file")
  assert_eq(cues[2].position, Some((12, 340, 30, 80)))
  assert_eq(cues[2].text, "Positioned event")
  assert_eq(cues[3].text, "A period as the millisecond separator")
  // a number in the text stays, the event number before the timing line goes
  assert_eq(cues[4].text, "1969 was a year\n1969")
  assert_eq(cues[5].text, "Dropped: a duplicate")
  assert_eq(cues[6].text, "中文字幕：你好，世界\n<i>italic</i> & <b>bold</b>")
  assert_eq(cues[7].text, "This event has no closing blank line")
  assert_eq(utf8_from_string(av_srt_write(cues)), sub_ref("out_srt.srt"))
  // CRLF line ends and a byte order mark give the same events and output
  for name in ["crlf.srt", "bom.srt"] {
    let other = sub_ref(name)
    assert_eq(av_srt_probe(other), probe_score_max)
    let parsed = av_srt_parse(other).unwrap()
    sub_check_times(parsed, sub_ref_ref_srt_rows)
    assert_eq(utf8_from_string(av_srt_write(parsed)), sub_ref("out_srt.srt"))
  }
}

///|
test "srt: what is not an SRT file" {
  assert_eq(av_srt_probe(sub_ref("ref.vtt")), 0)
  assert_eq(av_srt_probe(sub_ref("out_vtt.vtt")), 0)
  assert_eq(av_srt_probe(b""), 0)
  // a number alone is not enough
  assert_eq(av_srt_probe(b"1\n00:00:01,000\n"), 0)
  assert_eq(av_srt_parse(b"nothing here").unwrap().length(), 0)
  assert_eq(av_srt_parse(b"").unwrap().length(), 0)
  // no event before the text: nothing
  assert_eq(av_srt_parse(b"just text\n\nmore text\n").unwrap().length(), 0)
}

///|
test "webvtt: FFmpeg's file parses to its packet table and writes its output" {
  let data = sub_ref("ref.vtt")
  assert_eq(av_webvtt_probe(data), probe_score_max)
  let cues = av_webvtt_parse(data).unwrap()
  sub_check_times(cues, sub_ref_ref_vtt_rows)
  assert_eq(cues[0].id, "intro")
  assert_eq(cues[0].settings, "align:start position:0%")
  assert_eq(cues[0].text, "Hello & welcome,\nsecond line.")
  assert_eq(cues[1].id, "")
  assert_eq(cues[1].settings, "line:0%")
  assert_eq(cues[1].text, "Without an identifier, a longer time")
  assert_eq(cues[2].id, "zh")
  assert_eq(cues[2].settings, "")
  assert_eq(cues[2].text, "中文字幕\n<v Roger>说话人</v>")
  assert_eq(cues[2].position, None)
  assert_eq(utf8_from_string(av_webvtt_write(cues)), sub_ref("out_vtt.vtt"))
  // the header, the blocks and the comment are not cues
  assert_eq(cues.length(), 3)
}

///|
test "webvtt: what is not a WebVTT file" {
  assert_eq(av_webvtt_probe(sub_ref("ref.srt")), 0)
  assert_eq(av_webvtt_probe(b"WEBVTTX\n"), 0)
  assert_eq(av_webvtt_probe(b"WEBVTT"), probe_score_max)
  // a byte order mark is allowed in front of the marker
  assert_eq(av_webvtt_probe(b"\xef\xbb\xbfWEBVTT\n"), probe_score_max)
  assert_eq(av_webvtt_parse(b"WEBVTT\n\n").unwrap().length(), 0)
  // a cue whose timing line cannot be read ends the file
  let short = av_webvtt_parse(
    b"WEBVTT\n\n00:01.000 --> 00:02.000\nok\n\nno times here\n\n00:05.000 --> 00:06.000\nlost\n",
  ).unwrap()
  assert_eq(short.length(), 1)
  assert_eq(short[0].text, "ok")
}

///|
test "srt: the writer numbers from one and lays the times out like FFmpeg" {
  let out = av_srt_write([
    text_cue_new(1000L, 3500L, "Hi\nthere"),
    text_cue_new(
      3723004L,
      3723005L,
      "x",
      position=Some((12, 340, 30, 80)),
    ),
  ])
  assert_eq(
    out,
    "1\n00:00:01,000 --> 00:00:03,500\nHi\nthere\n\n2\n01:02:03,004 --> 01:02:03,005  X1:012 X2:340 Y1:030 Y2:080\nx\n\n",
  )
  // a cue without a start time or duration is left out
  assert_eq(av_srt_write([text_cue_new(-1L, 5L, "a"), text_cue_new(5L, 4L, "b"), text_cue_new(0L, 5L, "c")]),
    "1\n00:00:00,000 --> 00:00:00,005\nc\n\n")
}

///|
test "srt and webvtt files open as one subtitle stream each" {
  let srt = MediaFile::open(sub_ref("ref.srt"))
  assert_eq(srt.format_name, "srt")
  assert_eq(srt.streams.length(), 1)
  assert_true(srt.streams[0].media_type == Subtitle)
  assert_eq(srt.streams[0].codec_id, "subrip")
  assert_eq(srt.duration_seconds(), Some(62.0))
  let mut count = 0
  while srt.next_packet() is Some(packet) {
    assert_eq(packet.pts, sub_ref_ref_srt_rows[count].0)
    assert_true(packet.keyframe)
    count = count + 1
  }
  assert_eq(count, sub_ref_ref_srt_rows.length())
  let vtt = MediaFile::open(sub_ref("ref.vtt"))
  assert_eq(vtt.format_name, "webvtt")
  assert_eq(vtt.streams[0].codec_id, "webvtt")
  assert_eq(vtt.duration_seconds(), Some(3603.0))
  let mf = MediaFile::open(sub_ref("ref.vtt"))
  let mut last = -1L
  let mut count = 0
  while mf.next_packet() is Some(packet) {
    // the events come in time order
    assert_true(packet.pts >= last)
    last = packet.pts
    count = count + 1
  }
  assert_eq(count, 3)
}

///|
test "webvtt: the writer drops the hours under one hour like FFmpeg" {
  let out = av_webvtt_write([
    text_cue_new(1000L, 3723005L, "Hi", id="intro", settings="align:start"),
    text_cue_new(3723004L, 3723005L, "x"),
  ])
  assert_eq(
    out,
    "WEBVTT\n\nintro\n00:01.000 --> 01:02:03.005 align:start\nHi\n\n01:02:03.004 --> 01:02:03.005\nx\n",
  )
}
