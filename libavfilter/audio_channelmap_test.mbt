///|
test "channelmap maps by index or name" {
  let input = [[0.25, 0.5], [0.75, -0.5]]
  for
    map in ["1|0", "FR|FL|", "0-1|1-0", "0-FR|1-FL", "FL-1|FR-0", "FL-FR|FR-FL"] {
    let (output, mask) = @libavfilter.audio_channelmap(input, in_mask=3U, map~).unwrap()
    assert_eq(output, [[0.75, -0.5], [0.25, 0.5]])
    assert_eq(mask, 3U)
  }
  let (output, mask) = @libavfilter.audio_channelmap(input, out_mask=4U).unwrap()
  assert_eq(output, [[0.25, 0.5]])
  assert_eq(mask, 4U)
}

///|
test "channelmap duplicates a source with independent output planes" {
  let input = [[0.25]]
  let (output, mask) = @libavfilter.audio_channelmap(input, map="0|0").unwrap()
  output[0][0] = 1.0
  assert_eq(output, [[1.0], [0.25]])
  assert_eq(input, [[0.25]])
  assert_eq(mask, 3U)
}

///|
test "channelmap rejects inconsistent or invalid routes" {
  for map in ["0||1", "0|FR", "0-0|1-0", "0-FL|1-FL", "0-2", "4294967296", "SL"] {
    assert_true(
      @libavfilter.audio_channelmap([[0.25], [0.5]], in_mask=3U, map~) is Err(_),
    )
  }
  assert_true(
    @libavfilter.audio_channelmap([[0.25]], out_mask=3U, map="0") is Err(_),
  )
}
