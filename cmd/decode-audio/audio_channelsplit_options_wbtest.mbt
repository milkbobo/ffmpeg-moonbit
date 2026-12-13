///|
test "channelsplit options select channels of the layout" {
  assert_true(decode_audio_parse_edits("channelsplit")[:] is [ChannelSplit(0x3U, [0, 1], [0, 1])])
  assert_true(
    decode_audio_parse_edits("channelsplit=channel_layout=5.1:channels=FL+FR+FC")[:] is [ChannelSplit(0x3fU, [0, 1, 2], [0, 1, 2])],
  )
  // The positional values fill `channel_layout`, then `channels`.
  assert_true(
    decode_audio_parse_edits("channelsplit=5.1:channels=FC")[:] is [
      ChannelSplit(0x3fU, [2], [2]),
    ],
  )
  // FR+FL asks for the right channel first.
  assert_true(
    decode_audio_parse_edits("channelsplit=channels=FR+FL")[:] is [
      ChannelSplit(0x3U, [1, 0], [1, 0]),
    ],
  )
  assert_true(
    decode_audio_parse_edits("channelsplit=channel_layout=quad")[:] is [
      ChannelSplit(0x33U, [0, 1, 2, 3], [0, 1, 4, 5]),
    ],
  )
  assert_true(decode_audio_parse_edits("channelsplit=channels=FR")[:] is [ChannelSplit(0x3U, [1], [1])])
  assert_true(
    decode_audio_parse_edits("channelsplit=channel_layout=FR+FL:channels=all")[:] is [ChannelSplit(0x3U, [0, 1], [0, 1])],
  )
}

///|
test "channelsplit options reject what the reference rejects" {
  for chain in [
      "channelsplit=channels=FC",
      "channelsplit=channels=FR+FR",
      "channelsplit=channels=xyz",
      "channelsplit=channel_layout=xyz",
      "channelsplit=channels=0",
      "channelsplit=channels=",
      "channelsplit=channels=fr+fl",
      "channelsplit=bogus=1",
      "channelsplit=channels=FR,volume=2",
      "channelsplit,ashowinfo",
    ] {
    let invalid = try {
      ignore(decode_audio_parse_edits(chain))
      false
    } catch {
      _ => true
    }
    assert_true(invalid)
  }
}

///|
test "channelsplit output files carry the channel name" {
  assert_eq(pcm_split_output_path("out.wav", "FL"), "out_FL.wav")
  assert_eq(pcm_split_output_path("dir.d/out", "FR"), "dir.d/out_FR")
  assert_eq(pcm_split_output_path("dir.d\\out.wav", "LFE"), "dir.d\\out_LFE.wav")
}
