///|
test "mpeg12 bit reader pads at extension boundary" {
  let ctx = m12_ctx_new()
  ctx.set_buf(b"\x12\xff\xff")
  ctx.gsize = 8
  assert_eq(ctx.peek(16), 0x1200)
  ctx.skip(8)
  assert_eq(ctx.peek(8), 0)
}

///|
test "mpeg12 truncated extensions cannot consume the next start code" {
  let ctx = m12_ctx_new()
  let frames : Array[Mpeg12Frame] = []
  // The sequence extension needs six bytes; the next code is not its payload.
  ignore(ctx.decode_chunks(b"\x00\x00\x01\xb5\x10\x00\x00\x00\x00\x00\x01\xb7", frames))
  assert_true(!ctx.is_mpeg2)
  assert_eq(ctx.pending_errors, 1)

  let picture = m12_ctx_new()
  picture.width = 16
  picture.height = 16
  // The picture coding extension is also cut short before a sequence end.
  ignore(picture.decode_chunks(b"\x00\x00\x01\x00\x00\x0f\xff\xf8\x00\x00\x01\xb5\x8f\xff\x00\x00\x01\xb7", frames))
  assert_eq(picture.pending_errors, 1)
  assert_true(picture.picture_had_error)

  let sequence = b"\x00\x00\x01\xb3\x01\x00\x10\x12\xff\xff\xe0\x18\x00\x00\x01\xb5\x10\x00\x00\x00\x00\x00\x01\xb7"
  assert_eq(sequence_dimensions(sequence), Some((16, 16, false)))
}

///|
test "mpeg12 truncated sequence headers do not consume the next start code" {
  let cases = [
    b"\x00\x00\x01\xb3\x01\x00\x10\x12\xff\xff\xe0\x00\x00\x01\xb7",
    // Intra matrix is signalled but absent.
    b"\x00\x00\x01\xb3\x01\x00\x10\x12\xff\xff\xe0\x1a\x00\x00\x01\xb7",
    // Inter matrix is signalled but absent.
    b"\x00\x00\x01\xb3\x01\x00\x10\x12\xff\xff\xe0\x19\x00\x00\x01\xb7",
  ]
  for data in cases {
    assert_true(sequence_dimensions(data) is None)
    let ctx = m12_ctx_new()
    let frames : Array[Mpeg12Frame] = []
    ignore(ctx.decode_chunks(data, frames))
    assert_eq(ctx.pending_errors, 1)
    assert_eq(ctx.width, 0)
    assert_true(!ctx.sync)
  }
}
