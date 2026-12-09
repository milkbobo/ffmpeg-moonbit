///|
test "CENC auxiliary offset follows the senc box even if the DTS contains its tag" {
  let segment = fmp4_cenc_media_segment(
    1,
    1,
    0x73656e63L,
    [fmp4_sample(b"sample", 1024, true)],
    b"0123456789abcdef",
  ).unwrap()
  let mut moof = -1
  let mut senc = -1
  let mut saio = -1
  for i in 0..<(segment.length() - 4) {
    let tag = segment[i:i + 4]
    if tag == b"moof"[:] {
      moof = i - 4
    } else if tag == b"senc"[:] {
      senc = i
    } else if tag == b"saio"[:] {
      saio = i
    }
  }
  assert_true(moof >= 0 && senc > moof && saio > senc)
  let offset = (segment[saio + 12].to_int() << 24) |
    (segment[saio + 13].to_int() << 16) |
    (segment[saio + 14].to_int() << 8) |
    segment[saio + 15].to_int()
  assert_eq(offset, senc + 12 - moof)
}
