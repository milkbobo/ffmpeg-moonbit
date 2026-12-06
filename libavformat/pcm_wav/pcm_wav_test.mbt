///|
test "PCM WAV writes an odd data chunk with a RIFF pad byte" {
  let samples = b"\x80\xff\x00"
  let pcm : @pcm_wav.PcmWave = {
    channels: 1,
    sample_rate: 8000,
    bits_per_sample: 8,
    samples: samples[:],
  }
  let data = pcm.write().unwrap()
  let expected = b"RIFF\x28\x00\x00\x00WAVEfmt \x10\x00\x00\x00\x01\x00\x01\x00\x40\x1f\x00\x00\x40\x1f\x00\x00\x01\x00\x08\x00data\x03\x00\x00\x00\x80\xff\x00\x00"
  assert_eq(data, expected)
  let read = @pcm_wav.pcm_wav_read(data).unwrap()
  assert_eq(read.channels, 1)
  assert_eq(read.sample_rate, 8000)
  assert_eq(read.bits_per_sample, 8)
  assert_eq(read.samples.to_owned(), samples)
  assert_true(
    @pcm_wav.pcm_wav_read(data[:data.length() - 1].to_owned()) is Err(_),
  )
}

///|
test "PCM WAV rejects compressed tags, invalid alignment and partial frames" {
  let source = b"RIFF\x28\x00\x00\x00WAVEfmt \x10\x00\x00\x00\x01\x00\x02\x00\x40\x1f\x00\x00\x00\x7d\x00\x00\x04\x00\x10\x00data\x04\x00\x00\x00\x01\x02\x03\x04"
  let pcm = @pcm_wav.pcm_wav_read(source).unwrap()
  assert_eq(pcm.channels, 2)
  assert_eq(pcm.bits_per_sample, 16)
  assert_eq(pcm.write(), Ok(source))
  let bad = source.to_array()
  bad[20] = 0xff
  assert_true(@pcm_wav.pcm_wav_read(Bytes::from_array(bad)) is Err(_))
  bad[20] = 1
  bad[32] = 2
  assert_true(@pcm_wav.pcm_wav_read(Bytes::from_array(bad)) is Err(_))
  let samples = b"\x01\x02"
  let partial : @pcm_wav.PcmWave = { ..pcm, samples: samples[:], }
  assert_true(partial.write() is Err(_))
}
