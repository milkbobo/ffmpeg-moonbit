///|
/// A 44.1 kHz stereo 16-bit WAVE header followed by `samples` frames.
fn probe_packets_test_wav(rate : Int, channels : Int, samples : Int) -> Bytes {
  let bytes : Array[Byte] = []
  let push16 = fn(value : Int) -> Unit {
    bytes.push((value & 0xFF).to_byte())
    bytes.push(((value >> 8) & 0xFF).to_byte())
  }
  let push32 = fn(value : Int) -> Unit {
    push16(value & 0xFFFF)
    push16((value >> 16) & 0xFFFF)
  }
  let data = samples * channels * 2
  for c in "RIFF" {
    bytes.push(c.to_int().to_byte())
  }
  push32(36 + data)
  for c in "WAVEfmt " {
    bytes.push(c.to_int().to_byte())
  }
  push32(16)
  push16(1)
  push16(channels)
  push32(rate)
  push32(rate * channels * 2)
  push16(channels * 2)
  push16(16)
  for c in "data" {
    bytes.push(c.to_int().to_byte())
  }
  push32(data)
  while bytes.length() < 44 + data {
    bytes.push(0)
  }
  Bytes::from_array(bytes)
}

///|
test "packets: PCM WAVE packets of a tenth of a second, rounded to a power of two" {
  // 44.1 kHz stereo: 22050 bytes per 100 ms, 16384 stays
  let index = probe_packets(probe_packets_test_wav(44100, 2, 100000))
  guard index is Some(index) else { fail("no packet index") }
  inspect(index.time_bases, content="[(1, 44100)]")
  inspect(index.packets.length(), content="25")
  inspect(index.packets[0].size, content="16384")
  inspect(index.packets[0].duration, content="4096")
  inspect(index.packets[0].pos, content="44")
  inspect(index.packets[1].pts, content="4096")
  // the last packet holds what is left: 100000 - 24 * 4096 frames
  inspect(index.packets[24].size, content="6784")
  inspect(index.packets[24].duration, content="1696")
  // 8 kHz mono: 800 blocks per 100 ms, 512 stay
  let small = probe_packets(probe_packets_test_wav(8000, 1, 4000))
  guard small is Some(small) else { fail("no packet index") }
  inspect(small.packets[0].size, content="1024")
  inspect(small.packets.length(), content="8")
}

///|
test "packets: an input without a packet index" {
  assert_true(probe_packets(b"not a media file at all") is None)
  assert_true(probe_packets(b"") is None)
}
