// Moved to the restricted audio_decode package on 2026-12-08.
///|
/// White-box tests for the WMA Voice superframe cache. Since FFmpeg 9.0.3
/// `sframe_cache_size` is the number of bits actually cached
/// (`put_bits_count`), never the number requested: `copy_bits` writes
/// nothing when the source is short or the 256-byte cache would overflow.
/// Real-stream coverage lives in libavformat's `wmavoice_*_wbtest.mbt`.

///|
/// A minimal valid 46-byte extradata: no adaptive postfilter, denoise
/// strength 0, 10 LSPs, and a VBM tree whose 17 symbols cycle through the
/// eight buckets (three bits each), so no bucket holds more than three.
fn wmavoice_test_extradata() -> Bytes {
  let raw : Array[Byte] = Array::make(46, b'\x00')
  // 000 001 010 011 100 101 110 111, twice, then a zero bucket.
  for i in 0..<2 {
    raw[22 + 3 * i] = b'\x05'
    raw[23 + 3 * i] = b'\x39'
    raw[24 + 3 * i] = b'\x77'
  }
  Bytes::from_array(raw)
}

///|
test "wmavoice: a leftover larger than the cache is not recorded" {
  // block_align 300 makes the packet header 4 + 1 + 6 + 12 = 23 bits. A
  // packet declaring a single superframe therefore leaves 2377 bits, more
  // than the cache holds: nothing is cached and the size stays zero.
  let dec = wmavoice_decoder_new(wmavoice_test_extradata(), 8000, 300).unwrap()
  let packet : Array[Byte] = Array::make(300, b'\x00')
  packet[1] = b'\x20' // superframe count 1, spillover 0
  let (used, frame) = dec.decode_packet(Bytes::from_array(packet[:])).unwrap()
  assert_eq(used, 300)
  assert_true(frame is None)
  assert_eq(dec.sframe_cache_size, 0)
}

///|
test "wmavoice: the cache size only counts the bits actually copied" {
  let dec = wmavoice_decoder_new(wmavoice_test_extradata(), 8000, 40).unwrap()
  let data = Bytes::from_array(Array::make(20, b'\xA5'))
  // 2000 bits cached leaves room for 48; a request for 100 copies nothing.
  dec.sframe_cache_size = 2000
  let full = BitReader::with_size(data, 160)
  assert_eq(dec.wmavoice_copy_bits(full, data, 20, 100), 0)
  assert_eq(dec.sframe_cache_size, 2000)
  // A request that fits returns exactly its bit count.
  dec.sframe_cache_size = 100
  let fits = BitReader::with_size(data, 160)
  assert_eq(dec.wmavoice_copy_bits(fits, data, 20, 100), 100)
}
