// Shared Ogg page fields and checksum for audio demuxers.

///|
pub fn ogg_u32(data : BytesView, off : Int32) -> UInt32 {
  data[off].to_uint() |
  (data[off + 1].to_uint() << 8) |
  (data[off + 2].to_uint() << 16) |
  (data[off + 3].to_uint() << 24)
}

///|
pub fn ogg_u64(data : BytesView, off : Int32) -> Int64 {
  let lo = ogg_u32(data, off).to_int64()
  let hi = ogg_u32(data, off + 4).to_int64()
  (hi << 32) | (lo & 0xFFFFFFFFL)
}

///|
pub fn ogg_crc_ok(data : Bytes, start : Int32, end : Int32) -> Bool {
  if end - start < 27 {
    return false
  }
  let mut crc = 0U
  for i in start..<end {
    let rel = i - start
    let b = if rel >= 22 && rel < 26 { 0 } else { data[i].to_int() }
    crc = crc ^ (b.reinterpret_as_uint() << 24)
    for _ in 0..<8 {
      crc = if (crc & 0x80000000U) != 0 {
        (crc << 1) ^ 0x04C11DB7U
      } else {
        crc << 1
      }
    }
  }
  crc == ogg_u32(data[:], start + 22)
}
