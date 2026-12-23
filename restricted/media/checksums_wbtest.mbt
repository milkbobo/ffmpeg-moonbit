///|
/// Checksum tests against RFC 1321 vectors and the CRC-32 check value.

///|
test "checksums: MD5 RFC 1321 test vectors" {
  assert_eq(md5_hex(b""), "d41d8cd98f00b204e9800998ecf8427e")
  assert_eq(md5_hex(b"a"), "0cc175b9c0f1b6a831c399e269772661")
  assert_eq(md5_hex(b"abc"), "900150983cd24fb0d6963f7d28e17f72")
  assert_eq(md5_hex(b"message digest"), "f96b697d7cb7938d525a2f31aaf161d0")
  assert_eq(
    md5_hex(b"abcdefghijklmnopqrstuvwxyz"),
    "c3fcd3d76192e4007dfb496cca67e13b",
  )
  assert_eq(
    md5_hex(b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"),
    "d174ab98d277d9f5a5611c2c9f419d9f",
  )
  assert_eq(
    md5_hex(
      b"12345678901234567890123456789012345678901234567890123456789012345678901234567890",
    ),
    "57edf4a22be3c955ac49da2e2107b67a",
  )

}

///|
test "checksums: CRC-32 check value and zero-length input" {
  // The standard check value for "123456789".
  assert_eq(
    crc32(b"123456789"),
    0xCBF43926U,
    msg="crc32 check value",
  )
  assert_eq(crc32_hex(b"123456789"), "cbf43926")
  assert_eq(crc32(b""), 0U)
  assert_eq(crc32_hex(b""), "00000000")
  assert_eq(crc32_hex(b"a"), "e8b7be43")
}
